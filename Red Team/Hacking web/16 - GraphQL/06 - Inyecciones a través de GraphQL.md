---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
Descripción: "El sistema de tipos como filtro accidental: literal frente a variable, los escalares que no validan nada y cómo paralelizar un oráculo ciego con alias"
Fecha de actualización: 2026-12-23
Nota previa: "[[05 - BOLA e IDOR en GraphQL]]"
Nota siguiente: "[[07 - Abuso de coste - aliasing, batching y DoS]]"
Area: "[[GraphQL.base|GraphQL]]"
---

GraphQL no ejecuta nada: <mark style="background: #ADCCFFA6;">delega en resolvers que, por debajo, construyen SQL, comandos, plantillas o peticiones HTTP</mark>. Si esa construcción concatena el argumento, la inyección clásica está intacta. Lo que cambia —y lo que decide si tu payload llega al *sink* o muere en la validación— es el **sistema de tipos**.

Esta nota cubre lo propio de GraphQL. Los matices de transporte de la SQLi sobre API y JSON (el comentario que se rompe, el doble escapado, la clave inyectable) están tratados en [[12 - SQLi en APIs, JSON y GraphQL]]; no los repito.

# El inventario de puntos de inyección

Enumerar bien la superficie es la mitad del trabajo, y casi nadie pasa de los argumentos de la query raíz:

| Punto | Ejemplo | Nota |
| - | - | - |
| Argumento de query/mutation | `user(username: "x")` | El obvio |
| Campo de un `input` | `createPost(input: {title: "x"})` | <mark style="background: #FFB8EBA6;">Los campos anidados del input se inspeccionan **mucho** peor por los WAF</mark> |
| Argumento de un campo anidado | `posts { comments(filter: "x") { … } }` | Resolver secundario, revisado por nadie |
| Escalar custom | `metadata: JSON`, `filter: JSONObject` | **El mejor**: no valida nada (ver abajo) |
| Argumento de directiva | `@include(if: …)`, `@auth(role: "x")` | Raro, pero existe |
| Valor de `_Any` en federación | `_entities(representations: [{…}])` | La clave acaba en un `WHERE` ([[04 - Apollo Federation y subgrafos]]) |
| Cabeceras que el resolver lee | `x-tenant-id`, `accept-language` | No son GraphQL, pero el resolver las concatena igual |

> [!tip]+ Descubrir qué argumento espera una query sin introspección
> Mándala **sin argumentos**: el error te lo dice (`Field "postByAuthor" argument "author" of type "String!" is required, but it was not provided.`). Y si necesitas el **tipo**, declara una variable con el tipo equivocado y lee la queja de coerción — la técnica de [[03 - Reconstruir el esquema sin introspección]].

# El sistema de tipos como filtro accidental

Este es el concepto que separa una sesión productiva de una tarde perdida. El mismo payload, en el mismo argumento, se comporta distinto según cómo lo mandes:

**Como literal en el documento** — el payload atraviesa el parser GraphQL:

```graphql
{ user(username: "x' OR 1=1-- -") { username } }
```

**Como variable** — el payload viaja en el JSON de `variables` y se **coerciona** al tipo declarado antes de llegar al resolver:

```http
POST /graphql HTTP/1.1
Content-Type: application/json

{"query":"query($u:String!){ user(username:$u){ username } }",
 "variables":{"u":"x' OR 1=1-- -"}}
```

<mark style="background: #FFB86CA6;">Las dos formas tienen ventajas opuestas, y hay que probar las dos siempre</mark>:

- Si el argumento es `Int`, el **literal** falla en validación (`422`) pero la **variable** puede colar: algunos motores coercionan `"1 OR 1=1"` a entero y otros lo rechazan; y si el esquema declara `ID`, el spec permite que acepte **tanto string como entero**, así que `ID` es el tipo más permisivo que te vas a encontrar.
- Si hay un WAF inspeccionando el documento, la **variable** lo esquiva: el payload no está en `query`, está en `variables`, y muchos filtros solo miran la primera clave.
- Si el motor valida los literales contra un patrón, el **literal** se rompe y la variable no.

## Los escalares custom son el agujero

Un `scalar JSON` (el de `graphql-type-json`, omnipresente) o cualquier escalar definido por la aplicación <mark style="background: #FF5582A6;">se pasa al resolver **sin validar**: su función de parseo suele ser la identidad</mark>. Eso convierte cualquier argumento de ese tipo en una entrada arbitraria y estructurada, que es exactamente lo que necesita una inyección NoSQL:

```http
{"query":"query($f:JSON!){ users(filter:$f){ username email } }",
 "variables":{"f":{"username":{"$ne":null},"role":"admin"}}}
```

Si el resolver pasa ese objeto a un `find()` de MongoDB, el operador `$ne` entra entero. Es el mismo bug que en [[02 - Detección de NoSQL injection|NoSQLi sobre REST]], pero aquí **el esquema te dice dónde buscar**: todo campo de tipo `JSON`, `JSONObject`, `Map`, `Any` o un escalar con nombre de dominio (`FilterInput`, `Metadata`) es candidato prioritario. Búscalos en el SDL con `grep -nE 'scalar (JSON|Any|Object|Map)'`.

# SQL Injection: lo que GraphQL añade

El flujo es el conocido: comilla → error → determinar columnas → `UNION`. Con dos matices propios:

```graphql
{ user(username: "x'") { username } }
```

```json
{"errors":[{"message":"SQLITE_ERROR: unrecognized token: \"'x''\"","extensions":{"code":"INTERNAL_SERVER_ERROR"}}]}
```

1. **El número de columnas no se deduce del esquema.** Que `UserObject` tenga 6 campos no implica 6 columnas: el resolver puede hacer `SELECT *` sobre una tabla con más, o exponer campos calculados. <mark style="background: #FFB8EBA6;">Determínalo siempre con el método estándar</mark> (`ORDER BY N` incremental, o padding con `NULL`), nunca contando campos GraphQL.
2. **Qué columna se refleja lo decide el campo que pides.** Si `username` es la tercera columna del `SELECT` del resolver, la tercera posición del `UNION` es la que verás. Y como un resolver de objeto único devuelve **una fila**, se concatena: `GROUP_CONCAT` en MySQL/SQLite, `string_agg` en Postgres.

```graphql
{
  user(username: "x' UNION SELECT 1,2,GROUP_CONCAT(name),4,5,6 FROM sqlite_master WHERE type='table'-- -") {
    username
  }
}
```

<mark style="background: #8000E1A6;">La base de datos contiene datos que la API GraphQL no expone</mark>: tablas que ningún tipo del esquema refleja. Por eso una SQLi en un resolver vale más que el esquema completo.

## Paralelizar un oráculo ciego con alias

Cuando no hay salida ni error y hay que ir bit a bit, la [[01 - Introducción a Blind SQL Injection|blind SQLi]] normal es 1 petición = 1 bit. Con alias, una sola petición resuelve N bits a la vez:

```graphql
{
  c1: user(username: "x' AND SUBSTR((SELECT password FROM user LIMIT 1),1,1)='a'-- -") { username }
  c2: user(username: "x' AND SUBSTR((SELECT password FROM user LIMIT 1),2,1)='a'-- -") { username }
  c3: user(username: "x' AND SUBSTR((SELECT password FROM user LIMIT 1),3,1)='a'-- -") { username }
}
```

Cada alias devuelve `null` o el objeto, y la respuesta trae el resultado de los tres. Con 26 alias por posición y una petición por posición, un hash de 32 caracteres sale en 32 peticiones en vez de 832. <mark style="background: #FF5582A6;">Es la mejor razón práctica para conocer los alias</mark>, por encima del bypass de rate-limit: convierten un ataque inviable en uno de minutos. Ojo con el límite de alias (`graphql-armor` → 15 por defecto) y con que el motor ejecuta los alias de una **query** en paralelo, pero los de una **mutation** en serie.

# Las demás inyecciones

El principio es idéntico; cambia el *sink*:

- **[[00 - Introducción a Command Injection|Command injection]]**: resolvers que invocan binarios (conversión de imágenes, `ping`, generación de PDF). Busca argumentos con nombre de fichero, de host o de formato.
- **[[00 - Introducción a los ataques server-side|SSRF]]**: cualquier argumento que sea una URL (`imageUrl`, `webhookUrl`, `callbackUrl`, `source`). GraphQL los concentra porque las mutations de integración suelen vivir todas en el mismo esquema.
- **[[00 - Motores de plantillas e introducción a SSTI|SSTI]]**: argumentos que acaban en plantillas de email o de informes.
- **Path traversal**: resolvers que sirven ficheros por nombre (`document(name: "../../etc/passwd")`).
- **Inyección en logs y en el SIEM**: el `operationName` y los nombres de alias los controlas tú y acaban escritos tal cual en el log de operaciones ([[12 - Detección y telemetría de ataques a GraphQL]]).

# XSS: casi siempre un falso positivo

Mandar un payload donde se espera un entero lo refleja en el mensaje de error:

```graphql
{ post(id: "<script>alert(1)</script>") { title } }
```

<mark style="background: #FFB8EBA6;">Que se refleje en el JSON **no es XSS**</mark>: el `Content-Type` es `application/json` (o `application/graphql-response+json`) y el navegador no ejecuta nada. Para que sea real hace falta una de estas tres condiciones, y hay que **demostrarla**:

1. El front pinta el `errors[].message` en el DOM sin escapar (es lo más común: los toasts de error).
2. El servidor devuelve la respuesta con `Content-Type: text/html` en algún camino (por ejemplo, el *landing page* de GraphiQL o una ruta de error del framework).
3. El valor se persiste y se renderiza en otra vista ([[00 - Introducción a XSS|XSS almacenado]] por la vía de la API).

Verificar el *sink* final antes de reportar no es un formalismo: un "XSS en GraphQL" sin sink es la causa nº1 de triage rechazado en esta categoría.

Siguiente: los ataques que no explotan el resolver sino el propio motor — [[07 - Abuso de coste - aliasing, batching y DoS]].

## Fuentes

- [GraphQL Specification — §3.5.5 ID](https://spec.graphql.org/October2021/#sec-ID) (acepta string y entero) y [§6.1 Coercing Variable Values](https://spec.graphql.org/October2021/#sec-Coercing-Variable-Values)
- [graphql-type-json](https://github.com/taion/graphql-type-json) — el escalar `JSON` cuyo `parseValue` es la identidad
- OWASP — [GraphQL Cheat Sheet — Injection](https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html) · [WSTG — Testing GraphQL](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/12-API_Testing/01-Testing_GraphQL)
- PortSwigger — [GraphQL API vulnerabilities](https://portswigger.net/web-security/graphql)
- Límite de alias por defecto: [GraphQL Armor — max-aliases](https://escape.tech/graphql-armor/docs/plugins/max-aliases/) (`n: 15`) — consultada el 2026-12-23
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)
