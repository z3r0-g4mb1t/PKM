---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Enumeracion
  - Tipo/Deteccion
Descripción: "Fingerprintear el motor NoSQL por errores, puertos y comportamiento, y confirmar la inyección con una matriz de sondas que distingue operador, sintaxis y pipeline"
Fecha de actualización: 2026-12-17
Nota previa: "[[01 - Introducción a la NoSQL injection]]"
Nota siguiente: "[[03 - Bypass de autenticación]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Antes de explotar hay que <mark style="background: #ADCCFFA6;">identificar **qué** motor hay detrás y **cuál** de los sinks alcanza tu entrada</mark>. Saltarse este paso es la causa número uno de perder una hora lanzando payloads de MongoDB contra un Elasticsearch. Sistematizamos igual que en la [[01 - Detección de XPath Injection|detección de XPath]] y [[01 - Detección de LDAP Injection|LDAP]].

# Paso 1: fingerprintear el motor

## Por mensaje de error

El error es la señal más barata y más fiable. Fuerza uno metiendo un carácter que rompa el parser (`{`, `"`, `\`, un array donde se espera un escalar) y lee lo que vuelve:

| Cadena en la respuesta | Motor |
| - | - |
| `MongoError`, `MongoServerError`, `BSONTypeError`, `E11000 duplicate key` | MongoDB (driver Node) |
| `CastError: Cast to ObjectId failed`, `ValidationError`, `StrictModeError` | MongoDB vía [[08 - NoSQLi en Mongoose y el stack Node\|Mongoose]] |
| `MongoDB\Driver\Exception`, `unknown operator: $` | MongoDB vía PHP |
| `json_parse_exception`, `parsing_exception`, `search_phase_execution_exception` | [[10 - Elasticsearch y OpenSearch\|Elasticsearch / OpenSearch]] |
| `{"error":"bad_request"}`, `{"error":"not_found","reason":"missing"}` | [[11 - CouchDB\|CouchDB]] |
| `WRONGTYPE Operation against a key`, `-ERR unknown command` | [[09 - Redis - inyección de comandos y abuso del protocolo\|Redis]] |
| `SyntaxError: line N:M no viable alternative at input` | Cassandra (CQL) |
| `Neo.ClientError.Statement.SyntaxError` | Neo4j (Cypher) |
| `PERMISSION_DENIED: Missing or insufficient permissions` | [[12 - Firebase y Firestore\|Firestore]] |

<mark style="background: #FF5582A6;">`CastError: Cast to ObjectId failed` merece atención especial</mark>: delata Mongoose **y** te dice que hay *schema casting* activo en ese campo, lo que normalmente cierra la inyección de operadores ahí… pero no en los campos declarados como `Mixed`, `Object` o `Array`, ni en un `$where`. Es información que orienta dónde seguir probando.

## Por stack y comportamiento

- **MEAN/MERN** (`X-Powered-By: Express`, bundles de React/Angular, rutas `/api/v1/...` que hablan JSON) → MongoDB por defecto.
- **Puertos** en un escaneo interno: `27017` MongoDB · `6379` Redis · `9200`/`9300` Elasticsearch · `5984` CouchDB · `9042` Cassandra · `7474`/`7687` Neo4j · `8529` ArangoDB.
- **Peticiones del front-end**: si en el tráfico ves un cuerpo que ya es un **array de objetos** con claves `$match`, `$group` o `$project`, la aplicación está pasando un pipeline — y eso es el [[06 - Inyección en el aggregation pipeline|sink 3]], el más jugoso.
- **Dominios de terceros**: una petición del front a `*.firebaseio.com` o `firestore.googleapis.com` significa que el cliente habla **directamente** con la base de datos, y entonces toda la autorización vive en las reglas de seguridad. Caso aparte: [[12 - Firebase y Firestore]].

# Paso 2: localizar la superficie

Cualquier valor que llegue a un filtro de consulta. Por orden de rentabilidad:

1. **Login** (`email`/`username` + `password`) — el objetivo clásico, y el que da impacto inmediato.
2. **Buscadores y filtros** de catálogo (`q`, `search`, `category`, `sort`, `order`) — aquí es donde aparece el pipeline.
3. **Endpoints de API con cuerpo JSON** — mass assignment y operadores conviven.
4. **Parámetros de paginación y ordenación** (`sort=-createdAt`) — en Mongoose, `sort` y `select` aceptan objetos y permiten [[08 - NoSQLi en Mongoose y el stack Node|proyectar campos que la app oculta]], como el hash de contraseña.
5. **Flujos de reset de contraseña** — `{"token": {"$ne": null}}` es un clásico que devuelve el primer token activo de cualquier usuario.

<mark style="background: #FFB8EBA6;">El punto 4 es el más ignorado</mark>: un `?sort[$where]=...` o un `?select=password` no parecen entrada peligrosa, pero en Mongoose acaban en opciones de consulta que controlan qué se devuelve.

# Paso 3: la matriz de sondas

La prueba definitiva es meter un **operador** donde se espera un valor y ver si cambia el comportamiento. Lanza siempre las sondas por pares (una que deba casar y otra que no):

| Sonda | JSON | URL-encoded | Qué confirma |
| - | - | - | - |
| Operador básico | `{"u": {"$ne": null}}` | `u[$ne]=` | Inyección de operadores |
| Par booleano | `{"u":{"$gt":""}}` vs `{"u":{"$eq":"nope"}}` | `u[$gt]=` vs `u[$eq]=nope` | Existe un **oráculo** explotable |
| Comodín regex | `{"u": {"$regex": ".*"}}` | `u[$regex]=.*` | `$regex` no está filtrado |
| Tipo array | `{"u": ["a"]}` | `u[]=a` | El parser acepta arrays (útil para evasión) |
| Existencia | `{"u": {"$exists": true}}` | `u[$exists]=true` | El campo existe con ese nombre |
| Romper el parser | `{`, `"`, `\`, `'` | idem | Inyección de **sintaxis** / fuga de error |
| Pipeline | `[{"$match":{}}]` como cuerpo | — | El endpoint acepta un `aggregate()` |

<mark style="background: #FFB86CA6;">Si `u[$ne]=x` autentica, devuelve más resultados o cambia el tamaño de la respuesta frente a `u=x`, hay NoSQLi</mark>. Un `MongoError`/`BSONTypeError` al meter `{` o `"` confirma el motor aunque el operador no haya colado.

> [!warning]+ `$ne: null` no siempre es la mejor primera sonda
> `{"$ne": null}` casa con cualquier documento donde el campo **exista y no sea null**. Si el campo falta en todos los documentos, no devuelve nada y parece que no hay inyección. <mark style="background: #FF5582A6;">`{"$gt": ""}` es más fiable como primera sonda</mark>: cualquier string es "mayor" que la cadena vacía en el orden de comparación BSON, y además confirma de paso que el campo es de tipo string. Si tampoco funciona, `{"$exists": true}` te dice si el problema es el operador o el nombre del campo.

# Paso 4: distinguir NoSQLi de SQLi

Un endpoint que se comporta raro con una comilla no es automáticamente SQLi. La diferencia esencial es qué **clase** de inyección admite:

| Prueba | SQLi | NoSQLi (MongoDB) |
| - | - | - |
| `'` produce error de sintaxis | ✅ | A veces (error de BSON o del parser JSON) |
| `-- `, `/*`, `UNION SELECT` cambian algo | ✅ | ❌ |
| `' OR '1'='1` autentica | ✅ | ❌ (salvo [[07 - Server-Side JavaScript Injection\|SSJI]], y ahí la sintaxis es JS, no SQL) |
| `param[$ne]=` cambia el resultado | ❌ | ✅ |
| `{"$gt":""}` como valor cambia el resultado | ❌ | ✅ |
| `' || 'a'=='a` autentica | ❌ | ✅ → es **SSJI**, no inyección de operadores |

La última fila es la que más confunde: <mark style="background: #8000E1A6;">si un payload con sintaxis de JavaScript funciona pero `[$ne]` no, no estás ante una inyección de operadores sino ante un `$where` concatenado</mark>, y toda la explotación cambia de nota.

# Medir bien la diferencia

El oráculo de la [[05 - Extracción de datos ciega y automatización|extracción ciega]] se construye sobre una diferencia observable. Antes de automatizar, cuantifícala:

```shell-session
$ curl -s -o /dev/null -w '%{size_download} %{http_code} %{time_total}\n' \
    -X POST http://target/api/login -H 'Content-Type: application/json' \
    -d '{"user":{"$gt":""},"pass":{"$gt":""}}'
1247 200 0.081
$ curl -s -o /dev/null -w '%{size_download} %{http_code} %{time_total}\n' \
    -X POST http://target/api/login -H 'Content-Type: application/json' \
    -d '{"user":"nope","pass":"nope"}'
312 401 0.074
```

Tamaño, código y tiempo: tres canales. Basta con que **uno** sea consistente para tener oráculo. Guarda los dos valores de referencia — son los `assert` que validarán el script antes de volcar nada.

> [!info]+ Estado del arte y WAF en 2026
> <mark style="background: #8000E1A6;">Los WAF modernos detectan `$ne`/`$gt`/`$where` en cuerpos JSON</mark> con reglas razonablemente buenas, pero fallan en tres sitios: la notación de corchetes en form-encoded, el anidamiento profundo de operadores, y las **etapas de pipeline** (`$lookup`, `$unionWith`), que casi ninguna firma contempla porque no parecen un ataque. Los frameworks con *schema casting* (Mongoose, Pydantic, DTO tipados) mitigan de verdad la inyección de operadores, pero no cubren `$where` ni el pipeline. Sigue siendo un bug muy vivo en APIs Node/Express: ver [[14 - Evasión de filtros y WAF en NoSQL|evasión]].

Confirmada la inyección, el primer objetivo práctico es el [[03 - Bypass de autenticación|bypass de autenticación]]. La tabla de errores y sondas de esta nota está condensada, con su lectura operativa al lado, en la sección de señales de [[18 - Playbook de NoSQL injection]].

> [!info]+ Fuentes
> - [PortSwigger — Detecting NoSQL injection](https://portswigger.net/web-security/nosql-injection) · [OWASP WSTG — Testing for NoSQL Injection](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/05.6-Testing_for_NoSQL_Injection)
> - [MongoDB — Comparison/Sort Order de BSON](https://www.mongodb.com/docs/manual/reference/bson-type-comparison-order/) (por qué `$gt: ""` casa cualquier string)
> - [HackTricks — NoSQL injection](https://book.hacktricks.wiki/en/pentesting-web/nosql-injection.html) · [PayloadsAllTheThings — NoSQL Injection](https://swisskyrepo.github.io/PayloadsAllTheThings/NoSQL%20Injection/)
