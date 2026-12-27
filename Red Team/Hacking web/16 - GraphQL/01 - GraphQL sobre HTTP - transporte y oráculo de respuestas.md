---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - GraphQL
Descripción: "Qué permite y qué prohíbe la spec GraphQL-over-HTTP, y cómo los códigos 400, 405, 406, 415, 422 y 294 revelan el motor y la fase en la que falló cada sonda"
Fecha de actualización: 2026-12-23
Nota previa: "[[00 - Introducción a GraphQL]]"
Nota siguiente: "[[02 - Introspección y fuga de esquema]]"
Area: "[[GraphQL.base|GraphQL]]"
---

GraphQL no define su transporte: eso lo hace una spec aparte, **GraphQL-over-HTTP**, y es la capa que casi todo el material de formación se salta. Merece su propia nota porque <mark style="background: #FFB86CA6;">es donde se deciden tres cosas a la vez</mark>: qué formas de petición acepta el servidor (y por tanto qué filtros puedes esquivar), si el CSRF es viable, y qué significa exactamente cada código de respuesta. Sin ese mapa, el recon de GraphQL es a ciegas.

# Las cuatro piezas de una petición

Una petición GraphQL, por cualquier método, transporta como mucho cuatro parámetros:

| Parámetro | Tipo | Para qué |
| - | - | - |
| `query` | String (obligatorio) | El documento: la operación en texto |
| `operationName` | String | Cuál de las operaciones del documento ejecutar |
| `variables` | Map | Los valores de las variables declaradas |
| `extensions` | Map | <mark style="background: #FFB8EBA6;">Reservado a implementadores</mark>: es por donde viajan las *persisted queries*, el tracing y las extensiones propietarias |

La spec es tajante sobre el resto: en el cuerpo JSON, *"Implementers MUST NOT add other properties"*, y el servidor **debe ignorar** las que no entienda. Ese "debe ignorar" es relevante: inyectar claves extra en el cuerpo no suele romper nada, así que <mark style="background: #FF5582A6;">`extensions` es el sitio donde probar comportamientos no documentados del motor</mark>.

# POST es obligatorio, GET es opcional

> *"A server MUST support GraphQL-over-HTTP request via POST, and MAY support ... via other HTTP methods, such as GET."* — §4

**POST** lleva el cuerpo en JSON UTF-8 con `Content-Type: application/json`, y si falta el `Content-Type` el servidor *SHOULD* rechazar con 4xx.

```http
POST /graphql HTTP/1.1
Content-Type: application/json
Accept: application/graphql-response+json

{"query":"query Perfil($u:String!){ user(username:$u){ id role } }",
 "operationName":"Perfil",
 "variables":{"u":"admin"}}
```

**GET** mete los parámetros en la query string, codificados como `application/x-www-form-urlencoded`, y aquí está el detalle que más se falla a mano: <mark style="background: #ADCCFFA6;">`variables` y `extensions` van como **cadenas JSON**</mark>, no como parámetros anidados. Es decir, se serializan a JSON *y luego* se URL-encodean enteras:

```shell-session
$ curl -sG 'https://target/graphql' \
    --data-urlencode 'query=query Perfil($u:String!){ user(username:$u){ id role } }' \
    --data-urlencode 'operationName=Perfil' \
    --data-urlencode 'variables={"u":"admin"}' \
    -H 'Accept: application/graphql-response+json'
```

## Mutations por GET: prohibido, y por eso es un oráculo

> *"GET requests MUST NOT be used for executing mutation operations. If the values of query and operationName indicate that a mutation operation is to be executed, the server MUST respond with an appropriate 4xx status code and halt execution; status code 405 (Method Not Allowed) is RECOMMENDED."* — §4.3

Mandar una mutation por GET es, por tanto, una **sonda gratuita de conformidad**: un `405` dice que el servidor implementa la spec moderna; un `200` que ejecuta la mutation dice que no la implementa y que <mark style="background: #FF5582A6;">tienes un CSRF con efectos de escritura</mark> ([[09 - CSRF y confusión de content-type en GraphQL]]). Apollo Server, por ejemplo, cumple: no ejecuta mutations por `GET`, solo queries.

# Los dos media types, y por qué importa cuál te devuelven

La spec reconoce exactamente dos: `application/json` (peticiones) y <mark style="background: #ADCCFFA6;">`application/graphql-response+json` (respuestas)</mark>. No existe `application/graphql` en ninguna parte de la spec — si una guía lo menciona como content-type de petición, está desfasada.

El cliente conforme **debe** pedir el tipo nuevo en `Accept`, y si no sabe si el servidor lo soporta, la spec recomienda literalmente `application/graphql-response+json, application/json;q=0.9`. Del lado servidor: *"A server MUST support responses using the `application/graphql-response+json` media type"* y **debe respetar** el `Accept`, devolviendo `406` si no puede satisfacerlo.

La consecuencia práctica es de fingerprint puro:

| Respuesta a `Accept: application/graphql-response+json` | Lectura |
| - | - |
| `Content-Type: application/graphql-response+json` | Servidor conforme a la spec moderna |
| `Content-Type: application/json` | Modo legacy: el servidor trata la petición como si pidieras `application/json` |
| `406 Not Acceptable` | Conforme, pero sin soporte del tipo nuevo |
| Ignora el `Accept` y responde JSON | Implementación propia o antigua |

# El oráculo de códigos de estado

Esta es la tabla que convierte el fuzzing de GraphQL en algo dirigido. Cada código mapea a una fase del [[00 - Introducción a GraphQL|pipeline]]:

| Código | Causa según §5.4 | Qué te dice |
| - | - | - |
| `200` | Operación ejecutada sin *request error* | <mark style="background: #FFB8EBA6;">Incluso con errores de ejecución en `errors[]`</mark>: el campo existe y el resolver falló |
| `294` | Hay `data` (aunque sea `null`) **y** `errors` | *Partial Success*, código que la spec se inventa; ver el aviso de abajo |
| `400` | Documento **no parseable** | Fallo sintáctico: no llegó a mirar el esquema |
| `422` | Fallo de **validación**, operación indeterminable o variables no coercionables | El documento es sintácticamente válido y el esquema lo rechazó → aquí viven las *field suggestions* |
| `405` | Mutation por `GET` | Servidor conforme |
| `415` | `Content-Type` no soportado | Marca qué tipos acepta → superficie de CSRF |
| `406` | `Accept` no satisfacible | Negociación estricta |
| `413` | Cuerpo demasiado grande | Hay límite de tamaño → ajusta los ataques de coste |
| `503` | Fallo del lado servidor | Posible señal de que el ataque de coste está funcionando |

> [!tip]+ El `294` como hueco en la infraestructura
> No es un código registrado en la IANA: la spec lo define ella misma porque ningún `2xx` existente encaja (`203` implica transformación, `206` exige `Range`, `207` es de WebDAV), y solo lo recomienda **junto al media type `application/graphql-response+json`**. De ahí salen dos cosas aprovechables, ambas escritas en la propia spec:
>
> - Como no está registrado, <mark style="background: #FFB8EBA6;">**no** figura en la lista de códigos cacheables heurísticamente</mark> de la [RFC 9110](https://httpwg.org/specs/rfc9110.html#overview.of.status.codes), mientras que el `200` sí. Un mismo resultado parcial se cachea o no según el código.
> - Y el aviso explícito: *"Infrastructure may apply specific behaviors based on a fixed list of status codes; because `294` is unlikely to appear in such lists by default, `294` might be handled differently from `200`"*. <mark style="background: #FF5582A6;">Traducido a ofensiva: un WAF, un proxy o un SIEM que decida por una lista cerrada de códigos puede no estar mirando las respuestas `294`</mark> — justo las que contienen errores. Y los clientes que no lo reconozcan deben tratarlo como `200` por la RFC 9110, así que la aplicación funciona igual mientras la telemetría se pierde el detalle.

> [!important]+ El error de lectura más caro
> <mark style="background: #8000E1A6;">Un `200` no significa éxito en GraphQL</mark>. La spec lo dice explícitamente: *"If the operation is executed and no GraphQL request error is raised, then the server SHOULD respond with a status code of 200 OK. This is the case even if a GraphQL execution error is raised."* Un escáner que filtre por código de estado ve `200` en una petición que devolvió `"errors":[{"message":"Unauthorized"}]` y la da por buena. **Siempre se filtra por el cuerpo**, nunca por el status — y en `ffuf`, con `-mr`/`-fr` sobre el texto de `errors`, no con `-mc`.

# El batching por array no está en la spec

El formato que todo el material presenta como "batching de GraphQL" —mandar un **array** JSON de operaciones— <mark style="background: #FF5582A6;">no aparece en la spec</mark>: el cuerpo definido es un objeto JSON, y el array es una extensión de implementación.

```http
POST /graphql HTTP/1.1
Content-Type: application/json

[{"query":"{ user(username:\"a\"){ id } }"},
 {"query":"{ user(username:\"b\"){ id } }"}]
```

Que sea una extensión tiene una implicación directa: **depende del motor y suele venir desactivado**. En Apollo Server la opción es `allowBatchedHttpRequests` y la documentación dice *"Defaults to `false`"*; con el valor por defecto, un array devuelve el error `Operation batching disabled`. Esa es una sonda de una sola petición que te dice si el vector existe antes de montar nada — y si no existe, el multiplicador que **siempre** funciona son los alias ([[07 - Abuso de coste - aliasing, batching y DoS]]).

# Persisted queries: el documento que no mandas

Las *Automatic Persisted Queries* (APQ) sustituyen el documento por su hash SHA-256, que viaja en `extensions`. El hash es del **texto exacto** del documento, sin normalizar — reproducible con `printf '{__typename}' | sha256sum`:

```shell-session
$ curl -sG https://target/graphql \
    -H 'content-type: application/json' \
    --data-urlencode 'extensions={"persistedQuery":{"version":1,"sha256Hash":"ecf4edb46db40b5132295c0291d62fb65d6759a9eedfa4d5d612dd5ec54a6b38"}}'
{"errors":[{"message":"PersistedQueryNotFound","extensions":{"code":"PERSISTED_QUERY_NOT_FOUND"}}]}
```

Ese `PERSISTED_QUERY_NOT_FOUND` es otra sonda de fingerprint de una línea: confirma Apollo (o un motor compatible) **y** confirma que APQ está activo, que en Apollo Server funciona *"without any additional configuration"*. El código complementario cierra el diagnóstico: si la respuesta es `PERSISTED_QUERY_NOT_SUPPORTED`, el servidor es Apollo pero tiene APQ **desactivado**. Tres respuestas, tres conclusiones distintas, una sola petición. <mark style="background: #FFB8EBA6;">Manda siempre un hash bien formado</mark>: desde la v6.0.1, *"a request whose `extensions.persistedQuery.sha256Hash` is not a 64-character hexadecimal string is now rejected with a 400 `BAD_REQUEST` error instead of being looked up in the persisted query cache"* — con un hash basura obtienes un `400` que no distingue APQ activo de APQ ausente, y pierdes la sonda. Esa diferencia de respuesta entre un hash válido-pero-desconocido y uno malformado es, de paso, un discriminante de versión. Lo decisivo es que <mark style="background: #FFB86CA6;">APQ no es una lista blanca</mark>: el cliente puede registrar cualquier documento mandando hash y query juntos. El control real se llama *trusted documents* y se trata en [[11 - Defensas de GraphQL y cómo se evaden]].

# Batería mínima de sondas

Seis peticiones que dejan el transporte mapeado antes de tocar el esquema:

```shell-session
$ Q='{__typename}'
$ curl -si -X POST -H 'Content-Type: application/json' -d "{\"query\":\"$Q\"}"           https://target/graphql | head -1
$ curl -siG --data-urlencode "query=$Q"                                                 https://target/graphql | head -1
$ curl -si -X POST -H 'Content-Type: application/x-www-form-urlencoded' -d "query=$Q"   https://target/graphql | head -1
$ curl -si -X POST -H 'Content-Type: text/plain' -d "{\"query\":\"$Q\"}"                https://target/graphql | head -1
$ curl -siG --data-urlencode 'query=mutation{__typename}'                               https://target/graphql | head -1
$ curl -si -X POST -H 'Content-Type: application/json' -d "[{\"query\":\"$Q\"}]"        https://target/graphql | head -1
```

`{__typename}` es el documento válido más corto que existe (devuelve `"Query"`), así que cualquier error que recibas viene del transporte y no del esquema. Lo que se mira de cada respuesta: el **código**, el `Content-Type` de salida y el texto de `errors`.

Con el transporte claro, el siguiente paso es el esquema: [[02 - Introspección y fuga de esquema]].

## Fuentes

- [GraphQL over HTTP — draft](https://graphql.github.io/graphql-over-http/draft/) — §3.1 media types · §4 métodos y parámetros · §4.2 `Accept` · §4.3 GET y mutations · §4.4 POST · §5.1 negociación · §5.4 códigos de estado · §6.2.3 aviso de CSRF con `multipart/form-data` y `x-www-form-urlencoded`
- [Apollo Server — options](https://www.apollographql.com/docs/apollo-server/api/apollo-server) (`allowBatchedHttpRequests` → *"Defaults to `false`"*) y [APQ](https://www.apollographql.com/docs/apollo-server/performance/apq) — consultadas el 2026-12-23. El rechazo con `400 BAD_REQUEST` de los `sha256Hash` que no son 64 caracteres hexadecimales, verificado en el [CHANGELOG](https://github.com/apollographql/apollo-server/blob/main/packages/server/CHANGELOG.md) (entrada 6.0.1, PR #8336)
- PortSwigger — [GraphQL API vulnerabilities](https://portswigger.net/web-security/graphql)
