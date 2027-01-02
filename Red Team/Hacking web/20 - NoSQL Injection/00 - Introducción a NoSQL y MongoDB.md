---
tags:
  - Web/Red-Team
  - NoSQLi
  - Tipo/Introduccion
Descripción: "Las cuatro familias NoSQL, el modelo documental de MongoDB y por qué el sistema de tipos de BSON es la raíz de toda la inyección NoSQL"
Fecha de actualización: 2026-12-17
Nota previa: ""
Nota siguiente: "[[01 - Introducción a la NoSQL injection]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

<mark style="background: #ADCCFFA6;">NoSQL ("Not only SQL") agrupa las bases de datos que renuncian al modelo relacional</mark>: en lugar de tablas con esquema fijo, filas y columnas, guardan los datos en estructuras flexibles y renuncian a parte de las garantías ACID a cambio de escalado horizontal. No es un motor ni un lenguaje: es una etiqueta para cuatro familias con modelos de datos incompatibles entre sí.

Esa falta de estándar es justo lo que hace la NoSQL injection distinta de la [[00 - Introducción a SQL Injection|SQLi]]. <mark style="background: #8000E1A6;">No existe un "SQL de NoSQL": cada motor tiene su propio lenguaje de consulta, su propio parser y sus propios sinks</mark>, así que no hay un payload universal ni una herramienta que lo cubra todo. Lo que sí se transfiere entre motores es el **mecanismo**, y eso es lo que hay que interiorizar.

# Las cuatro familias y qué significa cada una para el atacante

| Familia | Motores | Modelo | Superficie de inyección característica |
| - | - | - | - |
| Documental | MongoDB, CouchDB, Firestore, DocumentDB | Documentos JSON/BSON anidados | Inyección de **operadores** en el filtro de consulta |
| Clave-valor | [[09 - Redis - inyección de comandos y abuso del protocolo\|Redis]], Memcached, DynamoDB | `clave → valor` opaco | Inyección de **comandos** vía CRLF en el protocolo |
| Wide-column | Cassandra, ScyllaDB, HBase | Filas con familias de columnas dinámicas | [[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)\|CQL injection]], muy parecida a SQLi |
| Grafo | Neo4j, ArangoDB, Neptune | Nodos y aristas | [[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)\|Cypher injection]], por concatenación de cadenas |

<mark style="background: #FFB8EBA6;">MongoDB, documental, es con diferencia la más atacada</mark> y la que concentra el grueso de este sub-tema: es el motor por defecto del stack Node (MEAN/MERN), es el que aparece en la práctica totalidad de CTF y labs, y es el único con un operador que evalúa JavaScript del lado servidor. Pero quedarse solo en MongoDB es el error que comete casi todo el material formativo: en bug bounty real, un [[12 - Firebase y Firestore\|Firestore con reglas abiertas]] o un [[10 - Elasticsearch y OpenSearch\|Elasticsearch expuesto]] aparecen más veces que un `$where` explotable.

# MongoDB: el modelo de datos

Los datos viven en **colecciones** (el análogo de una tabla, pero sin esquema impuesto) de **documentos**. Un documento se serializa en `BSON` — *Binary JSON*, una extensión binaria de JSON con tipos propios (`ObjectId`, `Date`, `Decimal128`, `BinData`) y con límite de 16 MB por documento. El campo `_id` es la clave primaria y, si la aplicación no lo fija, MongoDB genera un `ObjectId` de 12 bytes:

```javascript
{ "_id": ObjectId("63651456d18bf6c01b8eeae9"), "type": "Granny Smith", "price": 0.65 }
```

> [!info]+ El `ObjectId` no es aleatorio — y eso importa
> Un `ObjectId` son 12 bytes con estructura conocida: **4 bytes de timestamp Unix** + 5 bytes de valor aleatorio por proceso + 3 bytes de contador incremental. <mark style="background: #FFB86CA6;">Si una aplicación usa el `_id` como identificador público de un recurso, los primeros 8 hex-dígitos te dicen **cuándo** se creó y los últimos 6 son un contador predecible</mark> — material directo para enumerar documentos vecinos en un [[06 - Introducción a IDOR|IDOR]]. Dos documentos creados en el mismo segundo por el mismo proceso se diferencian solo en el contador. Fuente: [MongoDB — ObjectId](https://www.mongodb.com/docs/manual/reference/bson-types/#objectid).

Desde la CLI moderna (`mongosh`, que sustituyó al viejo `mongo` en la versión 5.0) la sesión se abre contra la URI del servidor:

```shell-session
$ mongosh "mongodb://127.0.0.1:27017"
test> show dbs
test> use academy
academy> show collections
academy> db.apples.find({type: "Granny Smith"})
academy> db.apples.findOne()          // un documento de muestra = el esquema real
```

<mark style="background: #FF5582A6;">`db.<colección>.findOne()` es el primer comando que se lanza al conseguir acceso</mark>: como no hay esquema declarado, la única forma de saber qué campos existe es mirar un documento real. Después, `db.getUsers()` para los usuarios del propio MongoDB y `db.adminCommand({getParameter: '*'})` para la configuración del servidor.

# Los operadores de consulta: los ladrillos de la inyección

<mark style="background: #8000E1A6;">Una consulta MongoDB no es una cadena de texto: es un **documento** cuyos campos especiales empiezan por `$`</mark>. Esa diferencia estructural es toda la NoSQL injection. Donde en SQL el atacante rompe una cadena con una comilla, aquí sustituye un valor por un objeto.

| Categoría | Operadores | Qué hace el que importa |
| - | - | - |
| Comparación | `$eq` `$ne` `$gt` `$gte` `$lt` `$lte` `$in` `$nin` | Comparan contra un valor; `$ne`/`$gt` sirven de comodín |
| Lógicos | `$and` `$or` `$not` `$nor` | Combinan condiciones; `$or` permite anidar y evadir filtros |
| Elemento | `$exists` `$type` | Preguntan por la presencia o el tipo BSON de un campo |
| Evaluación | `$regex` `$where` `$expr` `$mod` `$jsonSchema` | `$regex` da coincidencia parcial; `$where` evalúa JavaScript |
| Array | `$all` `$elemMatch` `$size` | Entran en subdocumentos |

> [!warning]+ Los dos operadores que definen el sub-tema
> <mark style="background: #FFB86CA6;">`$regex` permite coincidencia parcial</mark> (`^p`, `.*`): es la base del [[03 - Bypass de autenticación|bypass de login]] y de la [[05 - Extracción de datos ciega y automatización|extracción ciega]] carácter a carácter, porque convierte una consulta de igualdad en un oráculo. Y <mark style="background: #FF5582A6;">`$where` recibe una cadena de **JavaScript** que el servidor evalúa documento a documento</mark> — un vector directo a [[07 - Server-Side JavaScript Injection|Server-Side JavaScript Injection]]. Memorizar estos dos es media inyección NoSQL; el otro medio es saber que el tercer sink, [[06 - Inyección en el aggregation pipeline|el aggregation pipeline]], es aún más potente que ambos.

## `$expr`, el operador que casi nadie conoce

`$expr` permite usar **expresiones de agregación** dentro del lenguaje de consulta ordinario. Es la vía oficial para comparar dos campos del mismo documento sin recurrir a JavaScript, y por eso es el reemplazo que MongoDB recomienda para `$where`:

```javascript
// "productos cuyo precio de venta es menor que su coste"
db.products.find({ $expr: { $lt: ["$price", "$cost"] } })
```

Importa a nivel defensivo porque es lo que permite [[17 - Prevención de NoSQL injection|eliminar `$where`]] sin perder funcionalidad, y a nivel ofensivo porque `$expr` abre la puerta a los operadores de agregación (`$function` incluido) dentro de un `find()` corriente.

# Los tres sinks de MongoDB

Esta es la clasificación que de verdad organiza el resto del sub-tema. La entrada del usuario puede acabar en tres sitios distintos, y cada uno habilita técnicas diferentes:

1. **El filtro de un `find()`/`findOne()`/`updateOne()`** — el caso clásico. Inyectas operadores de comparación y evaluación. Techo: leer o modificar documentos de **esa** colección.
2. **Una cadena de `$where` concatenada** — inyectas JavaScript. Techo: lógica arbitraria sobre los campos del documento, en un sandbox sin acceso al sistema operativo.
3. <mark style="background: #FF5582A6;">**El array de etapas de un `aggregate()`**</mark> — el más grave y el peor documentado. Inyectas **etapas de pipeline**, no operadores. Techo: leer **cualquier** colección (`$lookup`, `$unionWith`) y **escribir** en ella (`$merge`). Se desarrolla en [[06 - Inyección en el aggregation pipeline]].

# Operaciones CRUD y dónde entra el input

```javascript
db.users.find({username: "x"})                       // leer   → sink 1
db.users.insertOne({username: "x", role: "user"})    // crear
db.users.updateOne({_id: id}, {$set: {role: "x"}})   // modificar → sink 1 en el filtro
db.users.deleteMany({active: false})                 // borrar  → sink 1
db.users.aggregate([{$match: {...}}, {$group: {...}}])  // agregar → sink 3
```

<mark style="background: #FFB8EBA6;">El operando de filtro de todas estas operaciones es un documento</mark>, y ahí es exactamente donde encajan los operadores de la tabla de arriba. Si la aplicación construye ese documento con datos que vienen del cliente, hay inyección — no porque falte escapar nada, sino porque el cliente puede decidir la **forma** del objeto, no solo su contenido.

# Realidad de despliegue en 2026

Tres datos que cambian lo que puedes esperar en un objetivo real:

- **MongoDB Atlas** (el servicio gestionado) es hoy el despliegue mayoritario, y **deshabilita la evaluación de JavaScript del lado servidor**. Contra Atlas, `$where`, `$function` y `$accumulator` simplemente no existen. Si el objetivo es Atlas, la SSJI está descartada de entrada y el esfuerzo va a los sinks 1 y 3.
- Desde **MongoDB 8.0** los tres operadores de JavaScript server-side (`$where`, `$function`, `$accumulator`) están **deprecados** y el servidor registra un warning al usarlos ([docs 8.0 — `$where`](https://www.mongodb.com/docs/v8.0/reference/operator/query/where/)). Siguen funcionando, pero son código heredado con fecha de caducidad.
- En self-hosted, el interruptor es `security.javascriptEnabled: false` en `mongod.conf`. Comprobar su estado es la primera pregunta antes de invertir tiempo en SSJI.

> [!important]+ Lo que hay que llevarse de esta nota
> MongoDB es *strongly typed*: distingue un string de un objeto, de un array y de un booleano. <mark style="background: #8000E1A6;">La NoSQL injection no es un fallo de escapado, es un fallo de **tipado**</mark>: ocurre cuando la aplicación deja que el cliente decida si lo que manda es un string o un operador. Todas las defensas que funcionan ([[17 - Prevención de NoSQL injection|casting, allow-list de operadores, schemas tipados]]) atacan ese punto, y todas las que fallan (filtrar el carácter `$`) atacan el síntoma.

Con los fundamentos claros, el mecanismo exacto por el que se rompe la lógica de estas consultas: [[01 - Introducción a la NoSQL injection]]. Y si lo que tienes delante es un objetivo real y no una sesión de estudio, el orden en que se decide todo esto —qué motor, qué sink, qué rama y cuándo parar— está en [[18 - Playbook de NoSQL injection]].

> [!info]+ Fuentes
> - [MongoDB Manual — Query operators](https://www.mongodb.com/docs/manual/reference/operator/query/) · [BSON types](https://www.mongodb.com/docs/manual/reference/bson-types/) · [`$where` (v8.0, deprecado)](https://www.mongodb.com/docs/v8.0/reference/operator/query/where/)
> - [OWASP WSTG — Testing for NoSQL Injection](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/05.6-Testing_for_NoSQL_Injection)
