---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Dónde vive la SQLi en 2026: endpoints de API REST, cuerpos JSON y resolvers de GraphQL, con el matiz de transporte que rompe los payloads de formulario"
Fecha de actualización: 2026-12-10
Nota previa: "[[11 - Inyección en ORMs]]"
Nota siguiente: "[[13 - Dialectos menos comunes - SQLite y Oracle]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---
La SQLi clásica asume un parámetro `GET`/`POST` de formulario. <mark style="background: #ADCCFFA6;">En 2026 la mayoría de la superficie es una API: REST con cuerpos JSON, o GraphQL</mark>. El *sink* es el mismo —entrada concatenada en una consulta— pero el **transporte** cambia, y con él varios de los reflejos aprendidos: el comentario que usabas, dónde pones la comilla y qué se decodifica dejan de funcionar igual. Esta nota recoge esos matices, que son donde la gente pierde el tiempo.

# Por qué la API es terreno fértil

Tres razones estructurales, más allá de que "todo es API ahora":

- <mark style="background: #FFB8EBA6;">El contrato de la API (OpenAPI/Swagger, el esquema de GraphQL, el `.proto` de gRPC) te regala los nombres y tipos exactos de cada parámetro</mark>, incluidos los que la UI no usa. No hay que adivinar la superficie: está documentada.
- Las APIs multiplican los parámetros por endpoint (filtros, orden, paginación, proyección de campos), y muchos acaban en cláusulas no parametrizables.
- Los errores de API suelen ser **más verbosos** que los de una web: un `stack trace` JSON o un `errors[].message` de GraphQL filtra el motor y a menudo la consulta.

# El gotcha de transporte nº 1: el comentario

Es el error que más se repite al portar un payload de un write-up a una API. En una query string, `--+` funciona porque el `+` decodifica a espacio. <mark style="background: #FF5582A6;">En un cuerpo JSON **no hay** URL-decoding: el `+` es un `+` literal, así que `--+` queda `--+` sin espacio y MySQL lo lee como resta</mark>.

```json
{ "username": "admin'--+" }        // ROTO en MySQL: el comentario no abre
{ "username": "admin'-- -" }       // CORRECTO: el espacio va literal
{ "username": "admin'#" }          // también vale en MySQL dentro de JSON
```

Regla: en JSON y en cabeceras, usa **`-- -`** (espacio literal) o `#`/`%23` codificado como `\u0023`, nunca `--+`.

# El gotcha nº 2: el escapado de JSON

JSON tiene sus propios caracteres especiales, y el serializador puede alterar tu payload antes de que llegue al backend:

- La comilla **doble** hay que escaparla como `\"` dentro de una cadena JSON; la comilla **simple** de SQL va tal cual.
- Una barra invertida en el payload (`\`) se interpreta como escape JSON: `\x27` en el JSON no llega como `\x27` al SQL.
- Algunos backends decodifican **secuencias Unicode** `\u0027` a `'` *después* de pasar el WAF — una vía de evasión: el WAF ve `\u0027`, el parser JSON lo convierte en comilla ya dentro de la app.

```json
{ "sort": "name\u0027; DROP TABLE x-- -" }   // el WAF no ve la comilla; el backend sí
```

# El gotcha nº 3: la clave es inyectable, no solo el valor

En un filtro construido dinámicamente desde JSON, <mark style="background: #8000E1A6;">el nombre del campo puede acabar como nombre de columna</mark> en la consulta:

```json
{ "filter": { "email": "a@b.c" } }      // -> WHERE email = 'a@b.c'
{ "filter": { "email)--": "x" } }       // -> WHERE email)-- = 'x'   (la CLAVE rompe la query)
{ "orderBy": "name; DROP TABLE users--" }
```

Es el mismo problema de los [[00 - Inyección en identificadores y cláusulas no parametrizables|identificadores no parametrizables]], agravado porque los `object-to-filter mappers` convierten claves arbitrarias en SQL sin validarlas contra una allowlist.

# GraphQL: dónde está realmente la inyección

GraphQL no es una base de datos; es una capa sobre *resolvers* que, por debajo, consultan SQL. <mark style="background: #ADCCFFA6;">La SQLi vive en los **argumentos** que un resolver concatena en su consulta</mark>, exactamente igual que un parámetro REST:

```graphql
query {
  users(filter: "name = 'x'") { id email }        # filtro como string -> concatenación
  product(id: "1 OR 1=1") { name price }           # id no numérico que llega a SQL
  posts(orderBy: "created_at; DROP TABLE x--") { id }
}
```

Particularidades que GraphQL añade:

- **Introspección**: `__schema`/`__type` te da el esquema completo —todos los argumentos a probar— si no está desactivada. Es el equivalente a leer el OpenAPI.
- **Batching y alias**: puedes mandar muchas consultas en una petición usando alias (`a: login(...) b: login(...)`), lo que ayuda a <mark style="background: #FFB86CA6;">evadir el `rate limiting` por petición</mark> en una extracción a ciegas — un multiplicador que no existe en REST.
- **Errores ricos**: el array `errors` de la respuesta GraphQL suele llevar el mensaje del motor íntegro, lo que hace cómoda la [[06 - SQL Injection basada en errores|error-based]].

# Metodología y herramientas

1. **Consigue el contrato**: Swagger/OpenAPI (`/swagger.json`, `/openapi.json`, `/api-docs`), introspección de GraphQL, o el `.proto`. Enumera **todos** los parámetros, no solo los de la UI.
2. **Fuzzea cada parámetro**, clave y valor, con el set canónico de [[01 - Detección de SQL Injection|detección]] adaptado al transporte (`-- -`, no `--+`).
3. **Lee los errores**: en API filtran más que en web.
4. **Herramientas**: Burp con la extensión *InQL* para GraphQL; `sqlmap` acepta JSON marcando el punto con `*` y `--data` (o guardando la petición con `-r req.txt`); para GraphQL conviene envolver con un proxy que inserte el payload en el argumento correcto.

```shell-session
$ sqlmap -r request.json -p "filter.email" --batch        # inyección en una clave anidada
$ sqlmap -u https://api/graphql --data '{"query":"..."}' --technique=BT
```

> [!warning]+
> <mark style="background: #FF5582A6;">No asumas que un `id` numérico está parametrizado</mark>. Muchas APIs reciben el `id` como string en JSON (`"id":"5"`) y lo concatenan sin castear, precisamente porque "es un id, no puede ser peligroso". Ese es el patrón de SQLi en API más común que se ve en bug bounty.

El transporte cambia; el motor también puede cambiar. Los dos que quedan por cubrir —y que rompen payloads por no tener `information_schema` o por no permitir `SELECT` suelto— son SQLite y Oracle: [[13 - Dialectos menos comunes - SQLite y Oracle]].

> [!info]+ Fuentes
> - [PortSwigger — GraphQL API vulnerabilities](https://portswigger.net/web-security/graphql) (introspección, batching, SQLi en resolvers)
> - [OWASP API Security Top 10 (2023)](https://owasp.org/API-Security/editions/2023/en/0x11-t10/) · [OWASP WSTG — Testing GraphQL](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/12-API_Testing/01-Testing_GraphQL)
> - [sqlmap — Usage (`-r`, JSON, punto de inyección con `*`)](https://github.com/sqlmapproject/sqlmap/wiki/Usage)
