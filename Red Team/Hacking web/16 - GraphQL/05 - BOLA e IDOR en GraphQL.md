---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
  - IDOR
Descripción: "Por qué la autorización por campo falla en los caminos anidados, cómo se abusan los global IDs de Relay y la paginación, y cómo se prueba con dos cuentas a escala"
Fecha de actualización: 2026-12-23
Nota previa: "[[04 - Apollo Federation y subgrafos]]"
Nota siguiente: "[[06 - Inyecciones a través de GraphQL]]"
Area: "[[GraphQL.base|GraphQL]]"
---

La autorización rota es el hallazgo nº1 de cualquier API, y GraphQL la agrava por diseño. En [[01 - Broken Object Level Authorization (API1)|REST]] un endpoint es una unidad: le pones un middleware de authz y cubres todo lo que devuelve. En GraphQL <mark style="background: #FFB86CA6;">cada campo tiene su propio resolver, así que cada campo es un endpoint</mark>, y el atacante no entra por la puerta principal: recorre las relaciones hasta dar con el resolver que nadie anotó.

# Las cuatro arquitecturas de autorización, y por dónde se rompe cada una

Antes de buscar el fallo conviene saber **dónde debería estar el control**, porque eso determina qué buscar:

| Modelo | Cómo se implementa | Por dónde falla |
| - | - | - |
| **En el resolver** | `if (ctx.user.id !== parent.ownerId) throw` en cada resolver | Lo más común y lo más frágil: basta un resolver nuevo sin la línea. Es imposible auditar 400 campos a ojo |
| **Directiva de esquema** | `email: String @auth(requires: OWNER)` | Mejor: es declarativo y grepeable. Falla en el **campo sin anotar** → el SDL te lo canta ([[02 - Introspección y fuga de esquema]]) |
| **Field middleware** | Un interceptor global por campo | Falla en las **excepciones** que alguien añadió a la allowlist |
| **En la capa de datos** | RLS en Postgres, políticas en el ORM | El más robusto. Se rompe cuando un resolver usa una conexión con rol elevado (service account) en vez de la del usuario |

<mark style="background: #8000E1A6;">El primer modelo es el que te vas a encontrar</mark>, y es el que justifica toda la metodología que sigue: hay que probar campo a campo porque no hay nada que garantice la cobertura.

# El ataque base: el mismo argumento, otro valor

El punto de partida es el de siempre. La app, al abrir tu perfil, lanza:

```graphql
{ user(username: "htb-stdnt") { id username } }
```

Y la pregunta es si el resolver comprueba que ese `username` es el tuyo:

```graphql
{ user(username: "admin") { id username } }
```

> [!warning]+ Escapar comillas dentro del JSON
> En Burp o `curl` la query va dentro de un JSON, así que las comillas internas se escapan: `{"query":"{ user(username: \"admin\") { id username } }"}`. GraphiQL y la pestaña GraphQL de Burp aceptan la query cruda. Este detalle rompe más pruebas que ningún otro.

Si responde, es <mark style="background: #FF5582A6;">BOLA confirmado</mark>. Pero el hallazgo interesante no es ese: es el siguiente paso, que no existe en REST.

# La amplificación: pedir campos que la UI no pide

Con el esquema en la mano sabes qué campos tiene `UserObject`, y nada te obliga a pedir solo los que pide el front:

```graphql
{
  user(username: "admin") {
    username
    email
    passwordHash
    apiToken
    internalNotes
  }
}
```

<mark style="background: #8000E1A6;">Son dos bugs encadenados</mark>: falta de autorización a nivel de objeto (BOLA) **más** exposición de propiedades que nunca deberían ser consultables, que en el catálogo de APIs es [[03 - Broken Object Property Level Authorization (API3)|BOPLA]]. Repórtalos juntos: el impacto de la cadena es mucho mayor que el de cualquiera por separado.

# Global IDs de Relay: el IDOR que parece opaco

Muchos esquemas siguen la convención de **Global Object Identification** de Relay: un campo `node(id: ID!)` que devuelve cualquier objeto del grafo por un identificador global aparentemente opaco.

```graphql
{ node(id: "VXNlcjox") { ... on User { email role } } }
```

Ese `VXNlcjox` parece un token. No lo es. El helper de referencia (`graphql-relay-js`) lo construye así:

```javascript
export function toGlobalId(type: string, id: string | number): string {
  return base64([type, GraphQLID.serialize(id)].join(':'));
}
```

Es decir, <mark style="background: #FF5582A6;">`base64("User:1")`</mark>. Y `fromGlobalId` simplemente parte por el primer `:`. La consecuencia operativa:

```shell-session
$ echo -n 'VXNlcjox' | base64 -d
User:1
$ for i in $(seq 1 50); do echo -n "User:$i" | base64 -w0; echo; done
```

El patrón de ataque, en orden:

1. **Decodifica cualquier `id`** que te devuelva la API. Si sale `Tipo:valor`, tienes el esquema de identificadores de todo el grafo.
2. **Enumera** reencodeando con otros valores. Un `id` entero bajo es enumerable; un UUID no, pero el **nombre del tipo** sigue siendo oro.
3. **Pivota de tipo**: `base64("AdminUser:1")`, `base64("ApiKey:1")`, `base64("Invoice:1")`. El resolver de `node` suele ser genérico y despachar por el tipo que le des, de modo que alcanzas tipos que ninguna query raíz expone.
4. **`nodes(ids: [...])`**, si existe, acepta una **lista**: enumeración masiva en una sola petición, sin alias.

```graphql
{ nodes(ids: ["VXNlcjox","VXNlcjoy","VXNlcjoz"]) { ... on User { email role } } }
```

> [!important]+ No es un requisito del spec
> La codificación `base64("Type:id")` es la del **helper de referencia**, no una obligación de la especificación de Relay — que solo exige que el `id` sea único en todo el esquema. Hay implementaciones que firman el ID, que usan UUID opacos o que cifran. Comprueba antes de asumir: decodifica, y si no sale texto legible, no pierdas el tiempo reencodeando.

# Caminos anidados: donde de verdad está el fallo

Proteger `Query.user` no protege nada si existe este camino:

```graphql
{
  posts {
    comments {
      author {
        email
        privateProfile { phone address }
      }
    }
  }
}
```

Cada salto es un resolver distinto. <mark style="background: #FFB8EBA6;">La query raíz `posts` es pública y nadie revisa `Comment.author.privateProfile`</mark>. La forma sistemática de atacar esto es enumerar **todos los caminos** desde un tipo accesible hasta un tipo sensible, y probarlos uno a uno. En un esquema mediano son cientos, así que se automatiza:

```shell-session
$ graphql-path-enum -i ./schema.json -t Token
```

La herramienta (`dee-see/graphql-path-enum`, GitLab, última actividad **2024-08-31**) toma el JSON de la introspección y lista los caminos hasta un tipo objetivo. Está parada desde 2024, pero el formato de entrada es el JSON de introspección, que no ha cambiado; si no funciona, el mismo recorrido se hace con un script sobre el SDL.

# Paginación y cursores

Las *connections* de Relay (`edges`/`node`/`pageInfo`) traen dos vectores propios:

- **Límites inexistentes**: `posts(first: 1000000)`. Si el resolver no acota, es a la vez exfiltración masiva y [[07 - Abuso de coste - aliasing, batching y DoS|ataque de coste]]. Prueba también `last:`, valores negativos y `first: 0`.
- **Cursores que no son opacos**: decodifica el `endCursor`. Con frecuencia es `base64("arrayconnection:19")` o directamente el ID del último registro, lo que permite saltar a posiciones arbitrarias del conjunto — incluidas las que el filtro de autorización pretendía dejar fuera.

# Mutations: el IDOR de escritura

Lo mismo, pero con efectos. Una `updateUser` que no valida **a quién** modificas vale más que cualquier lectura:

```graphql
mutation { updateUser(username: "admin", input: {email: "yo@atacante.tld"}) { username email } }
```

Cambiar el email de otra cuenta encadena con el flujo de recuperación de contraseña → *account takeover* completo ([[11 - Encadenamiento de IDOR]]). Enumera **todas** las mutations de modificación y prueba cada una con un identificador ajeno ([[08 - Mutations y escalada de privilegios]]).

# Metodología de dos cuentas sobre GraphQL

La prueba es la misma que en el [[12 - Detección, evasión y prevención de IDOR|IDOR web]] —repetir las peticiones de A con la sesión de B— pero las herramientas necesitan ajuste, porque <mark style="background: #FF5582A6;">Autorize y Auth Analyzer discriminan por URL y en GraphQL todas las peticiones tienen la misma</mark>.

Qué hay que configurar para que sirvan de algo:

1. **InQL primero**: genera a partir de la introspección una petición por cada query y mutation del esquema. Eso te da el inventario que Autorize va a reproducir — sin él, solo pruebas lo que la UI te deja navegar.
2. **Agrupar por `operationName`**: manda siempre operaciones con nombre (`query GetUser { … }`) para que el histórico sea legible y para poder correlacionar petición y respuesta. Es la diferencia entre un informe con 200 líneas idénticas y uno navegable.
3. **Filtrar el ruido**: Autorize marca como "bypassed" cualquier `200`, y GraphQL responde `200` con `"errors":[{"message":"Forbidden"}]`. Configura la detección **por el cuerpo** (presencia de `errors`), nunca por el código ([[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]).
4. **Tres identidades, no dos**: víctima, atacante autenticado y **anónimo**. El resolver que exige "estar logueado" pero no "ser el dueño" solo aparece comparando las tres.

> [!success]+ El atajo que más hallazgos da
> Dos cuentas del **mismo tenant** encuentran IDOR; dos cuentas de **tenants distintos** encuentran fallos de aislamiento, que valen mucho más y se reportan como críticos. Si el objetivo es SaaS, crea dos organizaciones antes de nada: [[11b - Aislamiento multi-tenant e IDOR en SaaS]].

Siguiente: cuando el argumento no solo identifica un objeto, sino que acaba dentro de una consulta — [[06 - Inyecciones a través de GraphQL]].

## Fuentes

- [graphql-relay-js — `toGlobalId`/`fromGlobalId`](https://github.com/graphql/graphql-relay-js/blob/main/src/node/node.ts) — codificación verificada en el código fuente el 2026-12-23 · [Relay — Global Object Identification](https://relay.dev/graphql/objectidentification.htm)
- PortSwigger — [Bypassing GraphQL authorization](https://portswigger.net/web-security/graphql)
- OWASP — [API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/) · [GraphQL Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html)
- [graphql-path-enum](https://gitlab.com/dee-see/graphql-path-enum) — última actividad 2024-08-31, verificada contra la API de GitLab el 2026-12-23
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)
