---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - GraphQL
Descripción: "Siete vías para recuperar el esquema con la introspección cerrada: field suggestions, errores de coerción, tokens ignorados y el bundle del front"
Fecha de actualización: 2026-12-23
Nota previa: "[[02 - Introspección y fuga de esquema]]"
Nota siguiente: "[[04 - Apollo Federation y subgrafos]]"
Area: "[[GraphQL.base|GraphQL]]"
---

Con la introspección desactivada, el instinto es declarar el objetivo opaco y pasar a otra cosa. Es un error: <mark style="background: #FFB86CA6;">el esquema no es secreto, es *derivable*</mark>, porque el validador tiene que seguir diciéndote si cada campo existe para poder hacer su trabajo. Esta nota recorre las siete vías, de la más barata a la más costosa.

El orden importa: las tres primeras cuestan menos de diez peticiones y resuelven la mayoría de los casos reales.

# 1. El filtro, antes que nada: tokens ignorados

Muchas implementaciones de "introspección deshabilitada" no son una opción del motor, sino <mark style="background: #FF5582A6;">una regex en un middleware o en el WAF que busca la cadena `__schema{`</mark>. La spec de GraphQL define como *ignored tokens* los espacios, los saltos de línea, los retornos de carro y **las comas**: el lexer los descarta antes de parsear. El filtro, en cambio, los cuenta como caracteres.

```http
POST /graphql HTTP/1.1
Content-Type: application/json

{"query":"query{__schema\n{queryType{name}}}"}
```

Y la variante por GET, donde el salto de línea va como `%0A`:

```text
GET /graphql?query=query%7B__schema%0A%7BqueryType%7Bname%7D%7D%7D
```

Prueba con espacio, `\n`, `\r\n` y coma, en esa posición y en todas las demás del documento. Y prueba los **tres transportes**: PortSwigger lo señala explícitamente — *"introspection may only be disabled over POST. Try a GET request, or a POST request with a content-type of `x-www-form-urlencoded`"*. El filtro suele estar enganchado a un único camino de entrada ([[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]).

> [!important]+ Por qué funciona, en términos del spec
> PortSwigger lo explica como *"ignored by GraphQL but not by flawed regex"*. La razón formal está en la spec, §2.1.7 **Ignored Tokens**: `UnicodeBOM`, `WhiteSpace`, `LineTerminator`, `Comment` y `Comma` *"are ignored"* entre tokens léxicos. <mark style="background: #8000E1A6;">Una coma entre `__schema` y `{` es sintácticamente equivalente a nada</mark>, así que `__schema,{queryType{name}}` es un documento perfectamente válido que ninguna regex ingenua reconoce.

# 2. Field suggestions: el validador como oráculo

Es la vía principal. Cuando pides un campo que no existe, el validador compara tu nombre con los reales y te devuelve los más parecidos:

```json
{"errors":[{"message":"Cannot query field \"passwrd\" on type \"UserObject\". Did you mean \"password\"?"}]}
```

Esto **no** es un bug exótico: es el comportamiento por defecto. En Apollo Server la opción que lo apaga es `hideSchemaDetailsFromClientErrors`, y su valor por defecto es `false` — la propia documentación lo admite: *"Apollo recommends enabling this option in production to avoid leaking information about your schema"*. Traducción operativa: <mark style="background: #FFB8EBA6;">en el servidor GraphQL dominante, las sugerencias están activas salvo que alguien haya leído esa línea</mark>.

`clairvoyance` automatiza el ciclo: manda nombres de una wordlist, recoge las sugerencias de cada error, las añade al esquema que va construyendo y repite por cada tipo nuevo que descubre.

```shell-session
$ pip install clairvoyance
$ clairvoyance https://target/graphql \
    -o schema.json \
    -H 'Authorization: Bearer eyJ…' \
    -w /opt/graphql-wordlist/graphql-wordlist.txt \
    -c 10 -x http://127.0.0.1:8080
```

Lo que de verdad cambia el resultado:

- **`-w` y la wordlist.** Sin `-w` usa la que trae empaquetada, que es genérica. Las tres fuentes que recomienda el autor: las [wordlists de Escape](https://github.com/Escape-Technologies/graphql-wordlist), un diccionario de inglés común (`google-10000-english`), o —la mejor con diferencia— <mark style="background: #FF5582A6;">una wordlist extraída del propio objetivo</mark>: todos los identificadores GraphQL válidos del tráfico y de los bundles JS, con el regex de nombres del spec, `[_A-Za-z][_0-9A-Za-z]*`.
- **`-d` (document), el flag decisivo y el que nadie usa.** Su valor por defecto es `query { FUZZ }`, es decir: *solo fuzzea la raíz*. `FUZZ` es un marcador que puedes colocar **en cualquier punto del árbol**, y ahí es donde la herramienta deja de ser un enumerador de raíz y pasa a reconstruir tipos anidados:
  ```shell-session
  $ clairvoyance https://target/graphql -d 'query { user(username:"admin") { FUZZ } }' -o user.json
  $ clairvoyance https://target/graphql -d 'mutation { FUZZ }' -o mutations.json
  ```
  <mark style="background: #FF5582A6;">Sin esto te pierdes las mutations enteras</mark>, porque el documento por defecto es una `query`.
- **`-p slow` frente al `fast` por defecto.** El perfil rápido *"will set lot of workers"*; contra un objetivo con rate-limit es justo lo que no quieres. `-p slow` es el freno de mano, y `-c`, `-m` y `-b` (concurrencia, reintentos y *backoff* exponencial, `0.5 * backoff**retries` segundos) el ajuste fino. Este ataque son miles de peticiones de error: sin regularlo, o tiras el servicio o te bloquean a mitad del esquema.
- **`-wv` (validate)**: comprueba que cada entrada de la wordlist casa con el regex de nombres de GraphQL. Es el complemento exacto de extraer la wordlist del objetivo — filtra la basura que el `grep` arrastra antes de gastar peticiones en ella.
- **`-x` (proxy)** y `-k` (sin verificar TLS): pasarlo por Burp deja el histórico completo, que luego sirve para revisar a mano los errores que la herramienta descartó.
- **`-i` (input schema)**: reanuda sobre un esquema parcial. Un esquema grande se recupera en varias sesiones, no en una, y encadena bien con el `-d` por tipos.

El techo del método es el límite de sugerencias: **5** por error, tanto en `graphql-js` como en `graphql-core`. Un tipo con 40 campos necesita varias rondas.

# 3. Fuerza bruta pura, sin sugerencias

Si las sugerencias están apagadas, el error sigue discriminando: `Cannot query field "x" on type "Query"` (el campo no existe) frente a cualquier otra respuesta (existe, y el fallo es de argumentos, de tipo o de autorización). <mark style="background: #ADCCFFA6;">Eso basta para un ataque de diccionario binario</mark>, solo que sin el multiplicador de las sugerencias.

El multiplicador aquí son los **alias**: una sola petición prueba decenas de candidatos y el servidor devuelve un error por cada uno que falla.

```graphql
{
  a1: users { id }
  a2: accounts { id }
  a3: customers { id }
  a4: admins { id }
  a5: invoices { id }
}
```

La respuesta trae `errors[]` con una entrada por candidato inexistente; los que no aparecen en `errors` son los que existen. Ojo con el límite de alias si hay `graphql-armor` delante (por defecto, 15).

# 4. Errores de coerción: el tipo de cada argumento

Descubrir que existe `user(username: …)` no dice de qué tipo es el argumento. Ahí entra el oráculo más fino: declarar una variable con un tipo deliberadamente equivocado y leer la queja.

```graphql
query ($x: Int!) { user(username: $x) { id } }
```

```json
{"errors":[{"message":"Variable \"$x\" of type \"Int!\" used in position expecting type \"String\"."}]}
```

<mark style="background: #FF5582A6;">El mensaje te entrega el tipo real</mark>, incluida la no-nulabilidad. Repetido sobre cada argumento, reconstruye firmas completas sin tocar un solo dato. Funciona igual con tipos de entrada complejos: pasar un `String` donde se espera un `RegisterUserInput` hace que el error nombre el input type, y a partir de ahí se enumeran sus campos con la misma técnica.

> [!success]+ Esta vía sobrevive a la defensa de la vía 2 (en Apollo Server 5)
> Es la razón por la que merece probarse siempre, incluso cuando las *field suggestions* están apagadas. El changelog de Apollo Server 6 lo deja por escrito al describir la opción nueva: <mark style="background: #FFB8EBA6;">*"previously `hideSchemaDetailsFromClientErrors` only removed suggestions from validation errors ... but `hideSuggestions` also removes them from variable coercion errors"*</mark>.
>
> Es decir: un Apollo Server 5 con `hideSchemaDetailsFromClientErrors: true` —la configuración "endurecida" que recomienda la propia documentación— **sigue filtrando** por los errores de coerción de variables, incluidos los nombres mal escritos de campos de un `input` y los valores de un `enum`. Solo la `validationOptions: { hideSuggestions: true }` de la v6 cierra las dos vías a la vez. Comprueba la versión del servidor antes de dar por cerrado este camino ([[11 - Defensas de GraphQL y cómo se evaden]]).
>
> Hay un tope que sí lo acota: `executionOptions.maxCoercionErrors`. Al superarlo, el servidor responde *"Too many errors processing variables"*, que desde la v6 llega con código `BAD_USER_INPUT` y status `400` en lugar de `INTERNAL_SERVER_ERROR`. Si paralelizas el sondeo con muchas variables en un solo documento, ese mensaje es la señal de que has pasado el límite y de que debes repartir el ataque.

# 5. `_service { sdl }` en arquitecturas federadas

Si el objetivo es un **subgrafo** de Apollo Federation, la introspección desactivada no protege nada: el campo `_service { sdl }` devuelve el esquema completo en texto. Es el atajo más rentable de todos cuando aplica, y tiene nota propia: [[04 - Apollo Federation y subgrafos]].

# 6. El cliente lleva el esquema encima

Las queries del front **están en el bundle**, porque el cliente tiene que mandarlas. Es la vía más silenciosa: cero peticiones al endpoint.

```shell-session
$ curl -s https://target/static/js/main.a1b2c3.js \
  | grep -oE '(query|mutation|subscription)[[:space:]]+[A-Za-z_]+[[:space:]]*(\([^)]*\))?[[:space:]]*\{' \
  | sort -u
```

Dónde mirar, por orden de rendimiento:

- **Bundles y *source maps***. Un `.js.map` reconstruye los `.graphql`/`.ts` originales con las operaciones enteras y sus tipos generados. Ver [[02 - Fuga de datos en el payload RSC|fugas en el payload de frameworks modernos]].
- **Manifiestos de persisted queries.** Si el cliente usa *trusted documents*, el build genera un manifiesto (`persisted-query-manifest.json` con Apollo) que mapea hash → documento completo. <mark style="background: #FFB86CA6;">Si ese fichero se publica junto al bundle, te entrega el catálogo exacto de operaciones autorizadas</mark> — y de paso los hashes con los que invocarlas.
- **Apps móviles**: el `.apk`/`.ipa` lleva las mismas queries, a menudo sin ofuscar y con operaciones que la web no usa.
- **Repos públicos y Postman**: busca por el nombre de las operaciones que ya conozcas; los esquemas se filtran con frecuencia en repos de SDK.

# 7. Lo que el propio esquema delata al ejecutarse

Último recurso cuando todo lo anterior falla: `__typename` sigue vivo (ver [[02 - Introspección y fuga de esquema]]) y revela el tipo concreto de cualquier punto del árbol. Combinado con **fragmentos inline** se prueba la existencia de un tipo sin preguntar por él:

```graphql
{ node(id: "VXNlcjox") { __typename ... on AdminUser { __typename } } }
```

Si `AdminUser` no existe, el error lo dice. Si existe, confirmas un tipo que la introspección no te iba a dar, y de paso tienes el punto de partida de los [[05 - BOLA e IDOR en GraphQL|global IDs de Relay]].

# Metodología, en orden

```mermaid
flowchart TD
    A["Introspección bloqueada"] --> B{"¿Filtro o motor?"}
    B -->|"Tokens ignorados<br>+ GET + urlencoded"| C["Introspección completa"]
    B -->|Motor| D{"¿Field suggestions?"}
    D -->|Sí| E["clairvoyance<br>+ wordlist del objetivo"]
    D -->|No| F["Alias + diccionario<br>(oráculo de errores)"]
    E --> G["Coerción de tipos<br>para firmas y argumentos"]
    F --> G
    A --> H["Bundle, source maps,<br>manifiesto de PQ"]
    A --> I["¿Federado?<br>_service { sdl }"]
    H --> J["Esquema reconstruido"]
    G --> J
    I --> J
    C --> J
```

Con el esquema —completo o parcial— en la mano, empieza la explotación. El primer vector, y el más rentable: [[05 - BOLA e IDOR en GraphQL]].

## Fuentes

- [GraphQL Specification — §2.1.7 Ignored Tokens](https://spec.graphql.org/October2021/#sec-Language.Source-Text.Ignored-Tokens) y [§2.1.9 Names](https://spec.graphql.org/October2021/#sec-Names) (regex `[_A-Za-z][_0-9A-Za-z]*`)
- PortSwigger — [Bypassing introspection defences](https://portswigger.net/web-security/graphql) (payload con `%0A`, y *"try a GET request, or a POST request with a content-type of `x-www-form-urlencoded`"*)
- [Apollo Server — options](https://www.apollographql.com/docs/apollo-server/api/apollo-server): `hideSchemaDetailsFromClientErrors` → *"The default value is `false`"* — consultada el 2026-12-23. La cobertura añadida de los errores de coerción por `validationOptions: { hideSuggestions: true }` y el cambio de `maxCoercionErrors` a `BAD_USER_INPUT`/`400`, verificados en el [CHANGELOG de `@apollo/server`](https://github.com/apollographql/apollo-server/blob/main/packages/server/CHANGELOG.md) (entrada 6.0.0) el 2026-12-23
- [clairvoyance](https://github.com/nikitastupin/clairvoyance) v2.5.5 (2025-12-05) — los 12 flags verificados contra `clairvoyance/utils.py` el 2026-12-23 (`-d` por defecto `query { FUZZ }`; `-p` por defecto `fast`; backoff `0.5 * backoff**retries`); wordlists recomendadas en su `README.md` · [graphql-wordlist](https://github.com/Escape-Technologies/graphql-wordlist)
- Límite de 5 sugerencias verificado en el código fuente: [`didYouMean.ts`](https://github.com/graphql/graphql-js/blob/v16.9.0/src/jsutils/didYouMean.ts) · [`did_you_mean.py`](https://github.com/graphql-python/graphql-core/blob/main/src/graphql/pyutils/did_you_mean.py)
