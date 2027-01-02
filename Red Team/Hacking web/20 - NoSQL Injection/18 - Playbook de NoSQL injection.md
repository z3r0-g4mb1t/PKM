---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de la inyección NoSQL - fingerprint del motor, qué sink alcanza tu entrada, la rama del pipeline y qué hacer cuando el casting mata el operador"
Fecha de actualización: 2027-01-02
Nota previa: "[[17 - Prevención de NoSQL injection]]"
Nota siguiente: ""
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Este es el procedimiento completo del sub-tema: qué se prueba, en qué orden, qué decide cada rama y cuándo se abandona. Las notas `00`–`17` explican cada técnica; esta dice **cuál toca** con lo que tienes delante.

La diferencia con la [[10 - Playbook de SQL Injection|SQLi]] no es cosmética. Allí hay un lenguaje común y una herramienta que lo cubre; aquí <mark style="background: #8000E1A6;">cada motor tiene su parser y no existe herramienta dedicada viva</mark>, así que el trabajo se organiza al revés: primero se averigua contra qué se juega, y solo después se elige el payload.

> [!important]+ Las tres reglas que gobiernan todo lo demás
> **1 · El sink decide la severidad, no el payload.** El mismo `{"$gt":""}` vale *medium* en un `find()` y *critical* en un `aggregate()`. Antes de refinar un payload, averigua **dónde** cae tu entrada: filtro, cadena de `$where` o array de etapas. Es la primera pregunta del test y la que más tiempo ahorra.
>
> **2 · El formato de la petición es parte del payload.** El mismo endpoint puede ser inmune en `x-www-form-urlencoded` y vulnerable en JSON, y al revés. <mark style="background: #FF5582A6;">Descartar un campo sin haber probado los dos formatos es el falso negativo número uno</mark> de la NoSQLi.
>
> **3 · Contra el casting no se ofusca: se cambia de sink.** Si el valor se castea correctamente, la inyección de operadores está muerta en ese campo y ningún encoding la resucita. Hay cinco sitios a los que ir, y ninguno es "el mismo campo con más comillas".

```mermaid
flowchart TD
    S[Superficie que llega a una consulta NoSQL] --> FP{Fingerprint<br/>del motor}
    FP -->|No hay app: puerto abierto| D[Rama D · el motor expuesto<br/>9200 · 5984 · 6379 · 27017]
    FP -->|No es MongoDB| E[Rama E · otros motores<br/>ES · CouchDB · Firebase · CQL · Cypher]
    FP -->|MongoDB / Mango| SINK{¿Qué sink<br/>alcanza tu entrada?}

    SINK -->|Filtro de find / update| A[Rama A · inyección de operadores]
    SINK -->|Cadena de $where| C[Rama C · SSJI]
    SINK -->|Array de etapas| B[Rama B · aggregation pipeline]
    SINK -->|Nada cuela| F[Rama F · clasificar la barrera]

    A --> A1[Bypass de auth / flujo hermano]
    A --> A2[¿Refleja? → in-band]
    A --> A3[¿No refleja? → oráculo + binaria]
    B --> B1[$lookup / $unionWith: leer]
    B --> B2[$merge: escribir]
    C --> C1[Object.keys: enumerar esquema]

    F -->|CastError / Array literal| F2[Capa 2 → cambiar de sink] --> SINK
    F -->|403 sin tocar la app| F3[Capa 3 → formato y Content-Type] --> SINK
    F -->|Normal pero sin efecto| F1[Capa 1 → u0024, anidar, operador alterno] --> SINK

    A1 --> R[Triaje y reporte]
    A2 --> R
    A3 --> R
    B1 --> R
    B2 --> R
    C1 --> R
    D --> R
    E --> R
```

# Señales

La tabla que convierte una respuesta en una decisión. La columna de la izquierda es literal: cópiala y búscala.

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `MongoError` · `MongoServerError` · `BSONTypeError` | MongoDB con driver Node, y tu objeto **llegó al driver** | Hay estructura controlada: sigue con operadores |
| `unknown operator: $` | Driver de PHP | La notación de corchetes funciona seguro |
| `CastError: Cast to string failed` · `Cast to ObjectId failed` | Mongoose **con casting activo en ese campo** | No ofusques: rama F2, cambia de sink |
| El valor se compara contra el literal `Array` | `strval()` de PHP sobre tu array | Ídem: casting, cambia de sink |
| `422` con detalle de validación | Pydantic/FastAPI o DTO tipado | Busca el campo `Mixed`/`Object`, o otro endpoint |
| `user[$ne]` aparece como **nombre de clave literal** | Express con `extended: false` | Reenvía como JSON: misma app, otra superficie |
| `Unrecognized pipeline stage name: '<lo que mandaste>'` | <mark style="background: #FF5582A6;">Pipeline confirmado **y sin allow-list**</mark> | Rama B directa, es el hallazgo caro |
| `A pipeline stage specification object must contain exactly one field` · `PlanExecutor error` | Pipeline confirmado | Rama B |
| El front envía un **array de objetos** con `$match`/`$group`/`$project` | La app delega el pipeline en el cliente | Rama B antes que nada |
| `"removed": {}` en la respuesta pese a mandar un `$_internal*` | El saneador no miró: `fail-open` de la heurística de sub-pipelines | Envenena el `$facet` y pasa el `$lookup` prohibido |
| `$2b$10$…` al principio del valor extraído | bcrypt: tu `$regex` casa contra el **hash** | Deja el login: ve al flujo de reset/2FA/sesión |
| El comodín devuelve exactamente 10, 20, 25 o 50 documentos | Es el `limit()` de la aplicación, **no** el tamaño de la colección | Busca `skip`/`limit` antes de escribir "expone 20 usuarios" |
| `json_parse_exception` · `parsing_exception` · `search_phase_execution_exception` | Elasticsearch / OpenSearch | Rama E: `query_string` y `_exists_:` |
| `{"couchdb":"Welcome","version":"3.x"` | CouchDB ≥ 3.0 → hay administrador obligatorio | Mango por `_find`, no esperes *admin party* |
| `{"error":"not_found","reason":"missing"}` | CouchDB | Ídem |
| `WRONGTYPE Operation against a key` · `-ERR unknown command` | Redis | Rama E: inyección de claves, no de consulta |
| `ERR CONFIG SET failed - can't set immutable config` | Redis ≥ 7 por defecto | La webshell por RDB está muerta: ve a sesiones y deserialización |
| `no viable alternative at input` | Cassandra (CQL) | Inyección de sintaxis; `ALLOW FILTERING` es la palanca |
| `Neo.ClientError.Statement.SyntaxError` | Neo4j (Cypher) | <mark style="background: #FFB86CA6;">Prioridad máxima de la rama E</mark>: OOB + esquema + escritura |
| `PERMISSION_DENIED: Missing or insufficient permissions` | Firestore **con** reglas | Rama E: prueba el registro anónimo, no des por cerrado |
| `GET /.json` devuelve datos en vez de `{"error":"Permission denied"}` | RTDB abierta a internet | Hallazgo cerrado: `shallow=true` y a reportar |
| `{"idToken":"eyJhbGciOi…` tras `accounts:signUp` | Registro anónimo habilitado | Ya cumples `request.auth != null`: reintenta todo autenticado |
| `registered: true` / `false` en `accounts:createAuthUri` | Enumeración de usuarios del proyecto | Apúntalo aparte, es hallazgo propio |
| `503` o *timeout* tras un término con comodín inicial (`*foo`) | Lucene recorriendo el índice de términos | Sirve de oráculo temporal; **no** lo lances a ciegas en producción |
| En los logs del objetivo: `planSummary: COLLSCAN` con `docsExamined` alto y `nreturned` 0/1 | Lo que el defensor ve de tu oráculo | Pasa a `$gt:""`/`$exists` y a binaria |

> [!danger]+ Control antes de lanzar nada automatizado
> - **Dos respuestas de referencia medidas** (tamaño, código y tiempo) de un caso conocido-verdadero y uno conocido-falso. Sin eso no hay oráculo, hay ruido.
> - **Los dos `assert`** del script: `oracle(".*") is True` y `oracle("^zzzzzzzz") is False`. Un oráculo mal calibrado no falla: extrae basura en silencio durante media hora.
> - **`re.escape()` en el prefijo acumulado y en el candidato.** Con hex o dígitos no se nota nunca; con emails, rutas y contraseñas rompe la extracción y "confirma" caracteres que no están.
> - **`$limit: 1` en todo `$lookup`.** Sin él adjuntas la colección entera a cada documento y revientas el límite de 16 MB, que aborta la consulta.
> - **`whenNotMatched: "fail"` y `$match` por igualdad exacta** en todo `$merge`. Un `$match` laxo le cambia la contraseña a la base entera; eso es un incidente, no una PoC.
> - **Nunca `$out` contra una colección existente** (la reemplaza entera) ni `while(true){}` dentro de un `$where` (bloquea un hilo por documento evaluado).
> - **Un hilo y jitter** contra endpoints de autenticación. Los diez hilos que bajan el volcado de 20 s a 3 s son la firma más obvia que existe.

# 0 · Resolver el contexto antes de probar

Tres preguntas, en este orden. Las tres se responden en menos de cinco minutos y cada una descarta media rama.

**¿Qué motor?** Fuerza un error metiendo `{`, `"`, `\` o un array donde se espera un escalar, y cruza la respuesta con la tabla de señales. Si no hay error, mira el stack (`X-Powered-By: Express` + rutas `/api/v1` que hablan JSON → MongoDB), los puertos de un escaneo interno (`27017` · `6379` · `9200` · `5984` · `9042` · `7687`) y los dominios de terceros del front (`*.firebaseio.com`, `firestore.googleapis.com` significan que el cliente habla **directo** con la base y toda la autorización son reglas). Detalle en [[02 - Detección de NoSQL injection]].

**¿Qué formato acepta?** Cambia el `Content-Type` a `application/json` y reescribe el cuerpo. Si responde igual, parsea ambos y tienes dos superficies por el precio de una — y la asimetría es, de paso, la [[14 - Evasión de filtros y WAF en NoSQL|evasión de WAF]] más barata. La [[01 - Introducción a la NoSQL injection#Qué framework te regala el objeto: el dato que casi nadie explica|tabla de frameworks]] dice qué esperar: PHP siempre convierte corchetes en array, Express depende de `extended`, Flask y Pydantic no lo hacen nunca.

**¿Qué superficie?** Por orden de rentabilidad: login · buscadores y filtros de catálogo · endpoints de API con cuerpo JSON · <mark style="background: #FFB8EBA6;">parámetros de ordenación y proyección</mark> · flujos de reset. El cuarto es el más ignorado y el que más paga: un `?sort[password]=1` o un `?fields=+password` no parecen entrada peligrosa y en Mongoose acaban en opciones de consulta que deciden **qué se devuelve**.

# 1 · La matriz de sondas

Siempre por pares —una que deba casar y otra que no— y siempre en los dos formatos.

| Sonda | JSON | Form-encoded | Qué confirma |
| - | - | - | - |
| Operador básico | `{"u":{"$gt":""}}` | `u[$gt]=` | Inyección de operadores |
| Par booleano | `{"u":{"$gt":""}}` vs `{"u":{"$eq":"nope"}}` | ídem | Hay **oráculo** explotable |
| Existencia | `{"u":{"$exists":true}}` | `u[$exists]=true` | El campo existe con ese nombre |
| Tipo array | `{"u":["a"]}` | `u[]=a` | El parser acepta arrays |
| Romper el parser | `{`, `"`, `\` | ídem | Inyección de **sintaxis** o fuga de error |
| Pipeline | `[{"$match":{}}]` como cuerpo | — | El endpoint ejecuta tu `aggregate()` |

> [!warning]+ `$ne: null` no es la primera sonda, aunque todo el material lo diga
> `{"$ne": null}` casa con los documentos donde el campo **existe y no es null**. Si el campo falta en todos, no devuelve nada y el endpoint parece sano. <mark style="background: #FF5582A6;">`{"$gt": ""}` es más fiable</mark>: en el orden de comparación de BSON cualquier string es mayor que la cadena vacía, y de paso confirma que el campo es de tipo string. Si tampoco cuela, `{"$exists": true}` te dice si el problema es el operador o el **nombre** del campo.

Y una distinción que confunde a mucha gente: si un payload con **sintaxis de JavaScript** (`" || "a"=="a`) funciona pero `[$ne]` no, no estás ante inyección de operadores sino ante un `$where` concatenado. Cambia de rama: es la C, no la A.

# 2 · Rama A — el filtro de `find()`

## A-1 · Bypass de autenticación, y por qué casi nunca funciona ya

El bypass de libro exige una condición que el material formativo nunca explicita: <mark style="background: #8000E1A6;">email y contraseña tienen que viajar en **la misma consulta**</mark>.

| | Diseño A: `findOne({email, password})` | Diseño B: `findOne({email})` + `bcrypt.compare()` |
| - | - | - |
| Inyectar en `password` | ✅ Sesión | ❌ El operador se compara contra el hash |
| Inyectar en `email` | ✅ | ✅ Eliges el usuario, pero sin sesión |
| Resultado | Bypass completo | Oráculo de enumeración |

Contra el diseño B —el de cualquier aplicación moderna— el bypass falla y mucha gente concluye que no hay inyección. La hay: **cambia el objetivo a los flujos hermanos**, donde sí se compara un secreto contra la base.

```text
{"token": {"$ne": null}}            → el primer token de reset activo = ATO completo
{"twoFactorCode": {"$ne": null}}    → salta el 2FA
{"sid": {"$gt": ""}}                → devuelve una sesión ajena
```

<mark style="background: #FF5582A6;">Ese es el patrón que paga hoy</mark>, y no depende de cómo se guarde la contraseña: el token sí vive en la base y sí se compara contra ella. Catálogo completo de operadores y de cómo dirigir a quién suplantar, en [[03 - Bypass de autenticación]].

## A-2 · ¿Refleja el resultado?

**Sí** → [[04 - Extracción de datos in-band|in-band]]. Vuelca con `$gt:""` o `$exists:true` antes que con `$regex:".*"` (mismo resultado y sin `COLLSCAN`), y comprueba el volcado contra un filtro imposible para no confundir el `limit()` de la app con el tamaño real. Tres palancas adicionales si el endpoint pasa más de un parámetro al driver: **proyección** (`?fields=+password` revierte un `select:false`), **ordenación** (`?sort[password]=1` convierte la lista visible en un oráculo de orden sobre un campo que no ves) y **paginación**.

**No** → [[05 - Extracción de datos ciega y automatización|extracción ciega]], y en este orden exacto: **oráculo → longitud → charset → valor**. Saltarse los dos del medio es la diferencia entre 216 peticiones y 1.116 para el mismo dato.

| Charset | Lineal (media) | Binaria con clases de carácter | Mejora |
| - | - | - | - |
| `[0-9a-f]` (16) | 8 | 4 | 2× |
| `[a-z0-9]` (36) | 18 | 6 | 3× |
| `[A-Za-z0-9]` (62) | 31 | 6 | 5× |
| Imprimibles (95) | 48 | 7 | 7× |

La binaria con clases de carácter (`^32[0-7]`) no necesita JavaScript, así que <mark style="background: #FFB8EBA6;">funciona también contra Atlas</mark>, donde `$where` no existe. El formato del dato se infiere del contexto y acota el alfabeto gratis: un `ObjectId` es `[0-9a-f]{24}`, un UUIDv4 tiene guiones fijos, un JWT dos puntos.

# 3 · Rama B — el pipeline, donde está el dinero

Si el cuerpo es (o admite) un array de objetos, <mark style="background: #FF5582A6;">la severidad salta de *medium* a *critical*</mark>: dejas de inyectar operadores y pasas a inyectar **etapas**, que sí cambian de colección. Orden de trabajo de [[06 - Inyección en el aggregation pipeline]]:

1. **Confirmar** con `[{"$match":{}}]`. Si el error dice `Unrecognized pipeline stage name`, además no hay allow-list.
2. **Enumerar colecciones** con el oráculo de `$unionWith`: MongoDB trata una colección inexistente como vacía y sin error, así que "devuelve documentos / no devuelve nada" barre una wordlist (`users`, `sessions`, `tokens`, `password_reset`, `apikeys`).
3. **Leer**: `$unionWith` precedido de un `$match` imposible es más limpio que `$lookup` cuando solo quieres volcar. `$graphLookup` cuando los documentos se referencian entre sí — recorre la jerarquía entera saltándose el control de acceso nodo a nodo, y su `depthField` acredita en el informe cuántos niveles escalaste.
4. **Escribir** solo si el alcance lo permite: `$merge` con `whenNotMatched:"fail"`, `$match` exacto y `$limit: 1`. **Lee primero** con `$unionWith` y copia la forma exacta de un documento existente: adivinar el campo del rol es lo que de verdad cuesta.
5. **Si hay allow-list**, probar la anidación en `$facet` (un validador que mira un solo nivel ve una etapa permitida y no lo que lleva dentro). Y si la validación **sí** es recursiva, envenenarla: basta un elemento con una clave que no reconozca —`$_internalInhibitOptimization` y compañía— para que decida que el array no es un sub-pipeline y se salte la rama completa.

> [!important]+ La pregunta que generaliza esta rama
> Ante cualquier defensa que tenga que **clasificar** la entrada antes de limpiarla, la pregunta no es *«¿qué bloquea?»* sino <mark style="background: #8000E1A6;">*«¿qué hace cuando no entiende lo que ve?»*</mark>. Si la respuesta es dejarlo pasar, tienes el bypass. Mismo razonamiento que rompe un sanitizador de HTML, un JSON Schema con `additionalProperties` sin fijar y un WAF que decide si un cuerpo es JSON antes de parsearlo.

# 4 · Rama C — `$where` y SSJI

Es inyección de **sintaxis**, así que el casting no protege: una cadena casteada a cadena sigue siendo la misma cadena. El payload más robusto no equilibra comillas, las comenta: `" || true; //`.

Lo que aporta frente al `$regex`, y por lo que merece la pena aunque tengas oráculo:

```javascript
" || this.password.length == 12 || "              // longitud exacta en 1 petición
" || this.password.charCodeAt(0) > 64 || "        // binaria sin escapar metacaracteres
" || Object.keys(this).length == 7 || "           // ¿cuántos campos hay?
" || Object.keys(this)[3] == 'resetToken' || "    // enumerar los NOMBRES de los campos
```

<mark style="background: #FF5582A6;">`Object.keys(this)` es la primitiva que `$regex` no tiene</mark>: con operadores solo preguntas por campos cuyo nombre ya conoces; aquí descubres que existe un `apiKey` o un `internalNotes`. En una colección sin esquema declarado, eso vale más que volcar lo que ya veías.

Dos frenos antes de invertir tiempo: **no hay RCE** (SpiderMonkey en un scope sin `require`, `process`, `db` ni red; el techo es lógica y datos) y <mark style="background: #FFB8EBA6;">Atlas deshabilita el JavaScript server-side</mark>, con lo que en el despliegue mayoritario esta rama no existe. Desde MongoDB 8.0, además, los tres operadores están deprecados. Comprobar el tipo de despliegue es la pregunta previa, no la posterior. Detalle en [[07 - Server-Side JavaScript Injection]].

> [!danger]+ La excepción que sí es RCE: Mongoose `populate({match})`
> `CVE-2024-53900` y `CVE-2025-23061` no son SSJI de MongoDB. El filtro de `populate` lo evalúa **`sift` en el proceso Node** con `new Function("obj", "return " + params)`: runtime completo, sin sandbox. Busca parámetros `filter`, `where`, `populate`, `include` o `expand` que acepten JSON, y <mark style="background: #FF5582A6;">prueba siempre las dos formas</mark> — plana y anidada bajo `$or` —, porque entre 8.8.3 y 8.9.4 solo funciona la segunda. Repórtalo como RCE en el servidor de aplicación, no como fuga de datos ([[08 - NoSQLi en Mongoose y el stack Node]]).

# 5 · Rama D — el motor expuesto

El paso que más tiempo ahorra de todo el playbook, y el que casi nadie da primero: comprobar si el motor está directamente accesible **antes** de fuzzear la aplicación. Son dos minutos de `nuclei` que a veces cierran el test con un hallazgo mejor que cualquier inyección.

```shell-session
$ nuclei -l hosts.txt -tags mongodb,elasticsearch,couchdb,redis -silent
$ nuclei -l hosts.txt -t http/exposures/configs/ -tags firebase -silent
$ cat rtdb.txt | httpx -path '/.json' -mc 200 -silent
```

Si hay acceso, lo primero es siempre el esquema, no el volcado: `db.users.findOne()` en MongoDB (sin esquema declarado, un documento de muestra **es** el esquema), `_cat/indices` + `_mapping` en Elasticsearch, `_all_dbs` en CouchDB, `--scan` en Redis —nunca `KEYS *`, que es O(n) y bloquea el servidor—. Con eso el informe ya dice si el hallazgo es *informational* o una brecha, sin descargar gigabytes de PII que no deberías tener.

# 6 · Rama E — cuando no es MongoDB

Prioriza por rendimiento, no por orden alfabético:

| Motor | Lo primero que se prueba | Techo |
| - | - | - |
| **Neo4j (Cypher)** | `' RETURN u UNION CALL db.labels() …` y `LOAD CSV`/APOC | <mark style="background: #FF5582A6;">Esquema + escritura + **exfiltración OOB**</mark>, el único con salida de red |
| **Firebase / Firestore** | `GET /.json?shallow=true`, luego `accounts:signUp` anónimo | Base entera abierta, o mass assignment sobre el propio documento |
| **Elasticsearch** | `_exists_:<campo>` en `query_string`, `GET /` para la versión | Esquema, proyección por `_source`, agregaciones como canal limpio |
| **CouchDB** | `POST /_find` con selectores Mango (`$gt`, `$regex`) y `fields` | Idéntico a MongoDB, más `_changes` con los "borrados" |
| **DynamoDB** | Distinguir expresión nativa de **PartiQL** | PartiQL admite `INSERT`/`UPDATE`; el límite real es IAM |
| **Cassandra (CQL)** | `' … ALLOW FILTERING --` y `system_auth.roles` | Lo que menos rinde por payload: sin `UNION`, sin joins, sin apiladas |
| **Redis** | Parámetros que acaben formando parte de una **clave** (`:`, `*`) | Secuestro de sesión por colisión, evasión de rate limit, deserialización |

Dos avisos que evitan perder una tarde. En **Firebase**, la `apiKey` del bundle no es un secreto y reportarla como tal se cierra como *informational*: el hallazgo es lo que la clave te permite **hacer**. Y en **Redis**, la técnica del webshell por `CONFIG SET dir` lleva muerta por defecto desde la 7.0; lo que sigue funcionando es la sesión ajena, la caché envenenada y el gadget de [[01 - Deserialización insegura - de dato a ejecución de código|deserialización]] sobre un valor que la app vuelve a leer.

# 7 · Rama F — clasificar la barrera antes de combatirla

Tres capas, tres soluciones distintas. Diagnosticar mal es perder horas ofuscando contra algo que no se ofusca.

| Diagnóstico | Capa | Qué se hace |
| - | - | - |
| `CastError`, `422` o el literal `Array` | 2 · Casting de tipo | **No se evade**: cambiar de sink (`aggregate`, `$where`, `populate({match})`, opciones `sort`/`select`, campo `Mixed`, otro endpoint del flujo) |
| `403`/`406` inmediato sin que la app reaccione | 3 · WAF | Cambiar **formato** y `Content-Type` antes que ofuscar: `text/plain` con cuerpo JSON, clave duplicada, espacios entre tokens, padding de 64 KB |
| Comportamiento normal pero sin efecto | 1 · Sanitizador de la app | `{"\u0024ne": null}` (JSON permite escapes en los **nombres de clave**), anidar bajo `$or`, operador alternativo |

El catálogo de sustitutos vive en [[14 - Evasión de filtros y WAF en NoSQL]], y los dos que menos aparecen en las blacklists son `$type: 2` ("es un string", equivalente funcional de `$ne: null`) y `$not: {$eq: …}`. Por encima de todos ellos: <mark style="background: #FFB86CA6;">las etapas de pipeline son el punto ciego universal</mark>. Ninguna firma contempla `$lookup` o `$unionWith` porque no parecen un ataque. Si el WAF bloquea `$ne` en el login, prueba el endpoint de informes.

Y si nada de lo anterior entra: **prototype pollution**. Contaminar `Object.prototype` con `{"__proto__": {"$ne": null}}` desde otro endpoint hace que todos los objetos de filtro hereden el operador, así que la petición de ataque no contiene nada que detectar. Es la cadena que convierte una contaminación "de impacto bajo" en bypass de autenticación ([[00 - Introducción a Prototype Pollution|Prototype Pollution]]).

# 8 · Triaje y reporte

Antes de escribir nada, la pregunta de severidad: **¿qué sink era?**

| Primitiva demostrada | Severidad típica |
| - | - |
| Operadores en un `find()`, sin cruzar datos ajenos | Medium |
| Bypass de autenticación o ATO por el flujo de reset | High–Critical |
| `$lookup`/`$unionWith`/`$graphLookup`: lectura de otra colección | High–Critical |
| `$merge`: creación de cuentas privilegiadas o ATO dirigido | Critical |
| `populate({match})` en Mongoose vulnerable | Critical (RCE, no fuga) |
| `$out` | Critical — **no se demuestra** |

La PoC mínima y segura: un `$unionWith` contra una colección **no sensible** que acredite el cruce, más un `$merge`/`$out` contra una colección **nueva** creada por ti (`pentest_poc_<fecha>`). Con eso queda probada lectura y escritura arbitrarias sin tocar datos de producción. Para la inyección de operadores basta el par booleano con sus dos respuestas medidas y un único registro extraído — <mark style="background: #8000E1A6;">el informe no mejora por volcar 10.000 usuarios en vez de 3</mark>, y el impacto contractual de hacerlo sí cambia.

Dos hallazgos que merecen entrada propia y suelen quedarse dentro del principal: la **ausencia de separación de privilegios** en el usuario de base de datos (un rol `readWrite` sobre la base entera es lo que convierte un *high* en *critical*) y la **enumeración de usuarios** del proyecto Firebase. Y en el apartado de remediación, la frase que hay que escribir bien: <mark style="background: #ADCCFFA6;">en MongoDB no existen consultas parametrizadas</mark>, así que recomendar "usa consultas preparadas" delata que no se entendió el bug. La defensa es tipar, allow-list recursiva de operadores con límite de profundidad, pipeline construido en el servidor y privilegio mínimo ([[17 - Prevención de NoSQL injection]]).

## Límites de alcance

- `$out` sobre una colección existente y `$merge` con `$match` laxo son **destrucción de datos**. Fuera de alcance siempre, salvo autorización escrita y explícita.
- `$where` con bucle ocupado, `$regex` catastrófico y comodín inicial de Lucene son **DoS**: bloquean hilos del motor o recorren el índice entero. Fuera de alcance en bug bounty sin permiso.
- `ALLOW FILTERING` en Cassandra y `$lookup` sin índice degradan el cluster aunque no sea tu intención. Acótalos con `$limit` y `$match` en el sub-pipeline.
- La extracción se para en cuanto el impacto está acreditado, no en cuanto la colección se acaba.

# Criterio de abandono

Cierra la línea y documenta lo probado cuando se cumpla cualquiera de estas:

1. Los dos formatos (JSON y form-encoded) y las seis sondas del paso 1 no mueven **ninguno** de los tres canales (tamaño, código, tiempo).
2. Todo campo del endpoint devuelve `CastError` o `422`, y los cinco sinks alternativos de la rama F2 están comprobados y cerrados.
3. El despliegue es Atlas o tiene `javascriptEnabled: false`, y no hay ni pipeline ni `populate` con filtro del cliente: la rama C no existe y las A/B están agotadas.
4. Hay oráculo pero el dato objetivo resulta ser un hash bcrypt y no hay flujo hermano (reset, 2FA, sesión, invitación) que compare un secreto contra la base.
5. El presupuesto de extracción supera la ventana de prueba incluso con binaria y alfabeto acotado. Repórtala como inyección con PoC de un registro; no la vuelques entera.
6. Las reglas de Firestore devuelven `PERMISSION_DENIED` **también** con un `idToken` anónimo recién fabricado, y el bucket de Storage está cerrado.
7. El motor está expuesto pero autenticado, sin credenciales por ninguna otra vía, y su versión está parcheada.
8. Aparece un rate limit que corta por debajo del ritmo mínimo del oráculo. Antes de abandonar, prueba el mismo oráculo en otro endpoint del mismo flujo: el límite suele estar solo en el login.

> [!info]+ El sub-tema completo
> **Fundamentos y taxonomía** · [[00 - Introducción a NoSQL y MongoDB]] · [[01 - Introducción a la NoSQL injection]] · [[02 - Detección de NoSQL injection]]
> **MongoDB, por sink** · [[03 - Bypass de autenticación]] · [[04 - Extracción de datos in-band]] · [[05 - Extracción de datos ciega y automatización]] · [[06 - Inyección en el aggregation pipeline]] · [[07 - Server-Side JavaScript Injection]] · [[08 - NoSQLi en Mongoose y el stack Node]]
> **Los demás motores** · [[09 - Redis - inyección de comandos y abuso del protocolo]] · [[10 - Elasticsearch y OpenSearch]] · [[11 - CouchDB]] · [[12 - Firebase y Firestore]] · [[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)]]
> **Evasión, arsenal y las dos caras de la defensa** · [[14 - Evasión de filtros y WAF en NoSQL]] · [[15 - Arsenal de herramientas para NoSQL]] · [[16 - Detección y telemetría de NoSQLi]] · [[17 - Prevención de NoSQL injection]]
> **Transversales** · [[10 - Playbook de SQL Injection|Playbook de SQLi]] · [[00 - Introducción a Prototype Pollution|Prototype Pollution]] · [[02 - Identificación de SSRF|SSRF]] · [[00 - Introducción a ReDoS|ReDoS]] · [[01 - Deserialización insegura - de dato a ejecución de código|Deserialización]] · [[00 - Introducción a NoSQLMap|NoSQLMap]]
