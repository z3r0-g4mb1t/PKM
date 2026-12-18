---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El mecanismo real de la NoSQLi es la confusión de tipos, no el escapado: qué framework convierte la entrada en un objeto y cuál no, y la taxonomía de la inyección"
Fecha de actualización: 2026-12-17
Nota previa: "[[00 - Introducción a NoSQL y MongoDB]]"
Nota siguiente: "[[02 - Detección de NoSQL injection]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

<mark style="background: #ADCCFFA6;">La NoSQL injection ocurre cuando la entrada del usuario llega a una consulta NoSQL conservando la capacidad de cambiar la **estructura** de esa consulta</mark>, no solo su contenido. El atacante subvierte la lógica del filtro y fuerza al servidor a devolver datos, modificarlos o ejecutar código no previsto.

Dicho así suena a SQLi. No lo es, y confundirlas hace perder horas probando payloads que nunca van a funcionar.

# El mecanismo: inyección de operadores vs. inyección de sintaxis

Hay dos clases de NoSQLi, y la distinción determina qué payloads tienen sentido:

| Clase | Qué se inyecta | Analogía SQL | Dónde aparece |
| - | - | - | - |
| **Inyección de operadores** | Un **objeto** (`{"$ne": null}`) donde se esperaba un escalar | No tiene análogo en SQL | El 90 % de la NoSQLi de MongoDB |
| **Inyección de sintaxis** | Caracteres que rompen una **cadena** que el motor interpreta | `'` para romper una cadena SQL | `$where`, CQL, Cypher, Redis |

<mark style="background: #8000E1A6;">La inyección de operadores no rompe nada: aprovecha que el lenguaje de consulta es estructurado y que el atacante controla la estructura</mark>. Por eso las defensas pensadas para SQLi —escapar comillas, filtrar `--`, usar consultas parametrizadas— no hacen absolutamente nada contra ella. Un `addslashes()` perfecto deja intacta una inyección de operadores, porque el payload no contiene ni una comilla.

La inyección de sintaxis sí se parece a la SQLi clásica, pero en MongoDB solo aplica cuando la aplicación concatena texto dentro de un `$where` ([[07 - Server-Side JavaScript Injection|SSJI]]). En otros motores —[[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)|CQL y Cypher]]— es la clase dominante.

# El escenario canónico: Node.js / Express / MongoDB

Un endpoint que busca un usuario por nombre:

```javascript
// POST /api/v1/getUser  — Input JSON: {"username": <username>}
const cursor = con.db("example").collection("users")
    .find({ username: req.body['username'] });   // ← el valor entra crudo en el filtro
```

Uso legítimo, un usuario:

```shell-session
$ curl -s -X POST http://target:3000/api/v1/getUser \
    -H 'Content-Type: application/json' -d '{"username": "gerald1992"}'
[{"username":"gerald1992","password":"$2b$10$...","role":0}]
```

<mark style="background: #FFB86CA6;">El fallo: `req.body['username']` puede ser cualquier cosa que quepa en JSON — incluido un objeto</mark>. Si en lugar de un string enviamos `{"$regex": ".*"}`, el filtro pasa a ser `{username: {$regex: ".*"}}` y devuelve **todos** los documentos:

```shell-session
$ curl -s -X POST http://target:3000/api/v1/getUser \
    -H 'Content-Type: application/json' -d '{"username": {"$regex": ".*"}}'
[{"username":"bmdyy","password":"f25a...","role":1},{"username":"gerald1992",...}]
```

> [!important]+ Por qué funciona exactamente
> El driver de MongoDB recibe un objeto JavaScript y lo serializa a BSON. <mark style="background: #ADCCFFA6;">Cuando encuentra una clave que empieza por `$` en posición de valor, la serializa como **operador**, no como el nombre literal de un campo</mark>. El driver no tiene forma de saber que ese objeto vino del cliente: para él es indistinguible de uno que el desarrollador escribiera a mano. <mark style="background: #8000E1A6;">Ese cambio de tipo (string → objeto) es la raíz de casi toda la NoSQLi</mark>, y por eso la defensa correcta es forzar el tipo, no filtrar caracteres.

# Qué framework te regala el objeto: el dato que casi nadie explica

El payload de arriba necesita que el cuerpo sea JSON. Pero la mayoría de formularios web mandan `application/x-www-form-urlencoded`, donde todo es texto plano. <mark style="background: #FF5582A6;">Que un parámetro `user[$ne]=x` se convierta en un objeto o se quede en una cadena literal depende del framework y, en Express, de un flag de configuración</mark>. Esta tabla es la que decide si un login clásico es atacable:

| Stack | ¿`user[$ne]=x` se convierte en objeto? | Detalle |
| - | - | - |
| **PHP** (nativo) | ✅ Siempre | `$_POST`/`$_GET` parsean corchetes a array sin configuración posible. Es el caso más explotable |
| **Express + `express.urlencoded({extended: true})`** | ✅ | Usa la librería `qs`, que parsea corchetes a objetos anidados |
| **Express + `express.urlencoded({extended: false})`** | ❌ | Usa `querystring` del core: `user[$ne]` queda como **nombre de clave literal**, no anida |
| **Express + `express.json()`** | ✅ | Un cuerpo JSON da objetos anidados gratis, sin corchetes |
| **Flask** `request.form` | ❌ | Es un `MultiDict` plano; no interpreta corchetes. Necesitas cuerpo JSON (`request.get_json()`) |
| **FastAPI / Pydantic** | ❌ (normalmente) | Valida contra un modelo tipado: un objeto donde se declaró `str` da `422` |
| **Spring / ASP.NET Core** | Parcial | Bindean a DTO tipado; el riesgo aparece si el DTO declara `Object`/`Map` |

> [!warning]+ Consecuencia operativa
> Antes de concluir que un endpoint no es vulnerable porque `user[$ne]=x` no hizo nada, **prueba el mismo payload como JSON**. Y al revés. <mark style="background: #FFB8EBA6;">El mismo endpoint puede ser inmune en form-encoded y vulnerable en JSON por culpa de un `extended: false`</mark>, y esa asimetría también es la base de varias [[14 - Evasión de filtros y WAF en NoSQL|evasiones de WAF]]: el filtro inspecciona un formato y la aplicación acepta el otro.

Comprobar el formato aceptado es barato: cambia el `Content-Type` a `application/json` y reescribe el cuerpo. Si la aplicación responde igual, parsea ambos — y tienes dos superficies por el precio de una.

# La notación de corchetes en PHP, con detalle

PHP convierte `email[$ne]=test` en `$_POST['email'] = ['$ne' => 'test']` de forma incondicional. El driver de MongoDB para PHP recibe ese array asociativo y lo serializa como operador:

```http
POST /index.php HTTP/1.1
Content-Type: application/x-www-form-urlencoded

email[$ne]=test@test.com&password[$ne]=test
```

```php
// Lo que acaba ejecutándose:
$collection->find(['email' => ['$ne' => 'test@test.com'],
                   'password' => ['$ne' => 'test']]);
```

También se puede forzar un **array** en vez de un objeto con `email[]=a&email[]=b`, útil contra operadores que esperan listas (`$in`, `$all`) y contra validadores que comprueban `strlen()` sobre algo que ya no es una cadena.

# Taxonomía de la inyección

Las mismas clases que en SQLi, con un matiz propio en cada una:

| Tipo | Cómo se recupera el dato | Nota del sub-tema |
| - | - | - |
| **In-band** | La respuesta refleja los documentos | [[04 - Extracción de datos in-band]] |
| **Blind — boolean** | Se infiere por la diferencia entre dos respuestas | [[05 - Extracción de datos ciega y automatización]] |
| **Blind — time-based** | Se infiere por el retardo que fuerza el payload | Requiere `$where` ([[07 - Server-Side JavaScript Injection]]) |
| **Out-of-band** | El motor emite una conexión saliente | Raro en MongoDB; típico en [[10 - Elasticsearch y OpenSearch\|Elasticsearch]] y [[11 - CouchDB\|CouchDB]] |
| **Escritura** | No se extrae: se **modifica** la base | Exclusivo del [[06 - Inyección en el aggregation pipeline\|pipeline]] (`$merge`) |

<mark style="background: #FFB86CA6;">La última fila es la que falta en todo el material formativo</mark>: la NoSQLi no es solo un problema de confidencialidad. Si el input alcanza un `aggregate()`, el atacante puede **insertar y actualizar documentos** en colecciones arbitrarias, lo que convierte un buscador de productos en un endpoint de creación de administradores.

# Por qué el time-based es distinto aquí

En SQLi, `SLEEP(5)` es una función del motor. MongoDB **no tiene** una función de espera invocable desde una consulta. El retardo se fuerza de dos maneras:

- Dentro de un `$where`, con un bucle ocupado: `while(true){}` o un bucle con un contador alto. Es cómputo real, no una espera, así que consume CPU del servidor — hay que medir la dosis.
- Con un `$regex` **catastrófico** sobre un campo largo: un patrón con backtracking exponencial (`^(a+)+$`) convierte la evaluación en un [[00 - Introducción a ReDoS|ReDoS]] y produce un retardo observable sin tocar JavaScript. Funciona también donde `$where` está deshabilitado.

> [!danger]+ El time-based con bucle ocupado es un DoS
> Un `while(true){}` dentro de un `$where` bloquea un hilo del motor por cada documento evaluado. <mark style="background: #FF5582A6;">En una colección grande esto tumba la base de datos</mark>. En bug bounty está fuera de alcance salvo permiso explícito; en un engagement, se acota con un contador finito y se prueba primero sobre una consulta que devuelva un único documento.

Antes de explotar nada, la metodología para reconocer el motor y confirmar la inyección: [[02 - Detección de NoSQL injection]].

> [!info]+ Fuentes
> - [PortSwigger — NoSQL injection](https://portswigger.net/web-security/nosql-injection) (taxonomía operador vs. sintaxis)
> - [Express — `urlencoded` y la opción `extended`](https://expressjs.com/en/api.html#express.urlencoded) · [librería `qs`](https://github.com/ljharb/qs)
> - [PHP — Variables externas y arrays](https://www.php.net/manual/en/language.variables.external.php)
> - [HackTricks — NoSQL injection](https://book.hacktricks.wiki/en/pentesting-web/nosql-injection.html)
