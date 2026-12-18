---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
Descripción: "Las tres capas que frenan una NoSQLi y cómo se sortea cada una: cambio de formato, escapes Unicode en las claves, anidamiento y diferencias entre parsers JSON"
Fecha de actualización: 2026-12-17
Nota previa: "[[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)]]"
Nota siguiente: "[[15 - Arsenal de herramientas para NoSQL]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Igual que en el resto de inyecciones, lo que separa al profesional es explotar **a pesar de los filtros**. En NoSQLi hay tres capas distintas, y cada una se rompe de forma diferente. Confundirlas es perder el tiempo: ofuscar un operador no sirve de nada contra un *casting* de tipo, y castear no sirve de nada contra un `$where`.

| Capa | Qué hace | Cómo se rompe |
| - | - | - |
| **1 · Sanitizador de aplicación** | Elimina claves con `$`/`.` del input | Cambio de formato, escapes Unicode, anidamiento, prototype pollution |
| **2 · Casting de tipo** | Fuerza el tipo esperado antes de consultar | No se rompe: se cambia de **sink** |
| **3 · WAF** | Busca firmas de payload en la petición | Diferencias entre parsers, encoding, `Content-Type` |

# Capa 1 · Saltarse el sanitizador de aplicación

El arquetipo es `express-mongo-sanitize`: recorre `req.body`, `req.query` y `req.params` y borra toda clave que empiece por `$` o contenga `.`. Ya está [[08 - NoSQLi en Mongoose y el stack Node#El middleware que ya no sirve: `express-mongo-sanitize`|abandonado y roto en Express 5]], pero el **patrón** —filtrar el carácter `$`— sigue copiándose en sanitizadores caseros, y estas vías lo evaden.

## Cambio de formato

Si el sanitizador o el WAF inspecciona un formato y la aplicación acepta otro, el payload pasa por el hueco:

```http
Content-Type: application/json
{"email": {"$ne": null}}

Content-Type: application/x-www-form-urlencoded
email[$ne]=

Content-Type: multipart/form-data
------x\r\nContent-Disposition: form-data; name="email[$ne]"\r\n\r\n\r\n------x--
```

<mark style="background: #FFB86CA6;">Probar siempre los tres</mark>. La asimetría es más frecuente de lo que parece porque cada formato lo parsea un middleware distinto, y los sanitizadores suelen registrarse después de solo uno de ellos.

## Escape Unicode de la clave

La más limpia y la que casi nadie contempla. <mark style="background: #ADCCFFA6;">El estándar JSON permite escapes `\uXXXX` también en los **nombres de clave**</mark>, y el parser los resuelve antes de que la aplicación vea el objeto. `\u0024` es el signo de dólar:

```json
{"email": {"\u0024ne": null}}
```

Comprobado: ese documento parsea a un objeto cuya clave es literalmente `$ne`.

```powershell
PS> ('{"user":{"\u0024ne":null}}' | ConvertFrom-Json).user.PSObject.Properties.Name
$ne
```

<mark style="background: #FF5582A6;">Un filtro que busque la cadena `$ne` o que compruebe `key.startsWith('$')` **sobre el texto crudo** no ve nada</mark>; uno que compruebe las claves **después** del parseo sí. La distinción es exactamente dónde se sitúa el filtro en la cadena de procesamiento, y es la misma lección de [[11 - CouchDB#CVE-2017-12635: dos parsers JSON, dos verdades|CVE-2017-12635]]: valida quien ve lo mismo que ejecuta.

Variantes del mismo truco: `\u002e` para el punto (si el filtro bloquea `.` por la notación de ruta), y escapar también el resto del operador (`\u0024\u006ee`), que sortea un filtro que busque la secuencia completa.

## Anidamiento

Muchos sanitizadores solo limpian el **primer nivel** de claves. Si el objeto tiene profundidad, el operador anidado sobrevive:

```json
{"filter": {"email": {"$ne": null}}}
{"$or": [{"email": {"$ne": null}}]}
{"email": {"$not": {"$eq": "nope"}}}
```

Es el mismo fallo que corrigió el segundo CVE de Mongoose ([[08 - NoSQLi en Mongoose y el stack Node|CVE-2025-23061]]): el primer parche miraba un nivel, el segundo hizo la comprobación recursiva. Prueba siempre la versión anidada bajo `$or` o `$and` cuando la plana falle.

## Operadores alternativos

Las blacklists son listas cortas. Si `$ne` y `$gt` están bloqueados, quedan muchos:

| Bloqueado | Equivalente funcional |
| - | - |
| `$ne` | `$not: {$eq: …}` · `$nin: […]` · `$gt: ""` |
| `$gt` / `$gte` | `$lt: "~"` · `$lte: "~"` |
| `$regex` | `$not: {$eq: …}` para el comodín; `$gt`/`$lt` para la extracción por rangos |
| `$where` | `$expr` con `$function` · `$accumulator` en `$group` · `mapReduce` |
| `$lookup` | `$unionWith` · `$lookup` dentro de un `$facet` |

<mark style="background: #FFB8EBA6;">`$type` y `$exists` son los que menos aparecen en las listas</mark>, y `$type: 2` ("es un string") funciona igual de bien que `$ne: null` como comodín.

## Prototype pollution: inyectar sin tocar el parámetro

La evasión definitiva del sanitizador de entrada, porque el payload **no viaja en el parámetro filtrado**. Si la aplicación tiene [[00 - Introducción a Prototype Pollution|prototype pollution]], se contamina `Object.prototype` desde otro endpoint y todos los objetos de filtro heredan el operador:

```json
{"__proto__": {"$ne": null}}
```

A partir de ahí, una petición de login perfectamente limpia lleva el operador heredado. Ningún sanitizador de entrada ni ningún WAF lo detecta, porque en la petición de ataque no hay nada que detectar. Detalle en [[08 - NoSQLi en Mongoose y el stack Node#Prototype pollution → NoSQLi]].

# Capa 2 · Contra el casting, cambiar de sink

> [!warning]+ El casting correcto no se evade: se rodea
> Si la app hace `strval()`, o Mongoose castea por esquema, <mark style="background: #FF5582A6;">la inyección de **operadores** muere en ese campo y no hay truco de encoding que la resucite</mark>: un `[$ne]` pasa a ser la cadena literal `"Array"` o lanza un `CastError`. No pierdas tiempo ofuscando.
>
> Lo que queda es cambiar de sink:
> - **`$where` concatenado** → [[07 - Server-Side JavaScript Injection|SSJI]]. El casting no protege: una cadena casteada a cadena sigue siendo la misma cadena.
> - **`aggregate()`** → [[06 - Inyección en el aggregation pipeline|pipeline]]. No hay casting en absoluto.
> - **`populate({match})`** → [[08 - NoSQLi en Mongoose y el stack Node|CVE-2024-53900/23061]].
> - **Opciones de consulta** (`sort`, `select`, `limit`) → no pasan por el esquema.
> - **Campos `Mixed`/`Object`/`Array`** del esquema → aceptan estructura por definición.
> - **Otro endpoint** del mismo flujo que olvidara el casting.

# Capa 3 · Evasión de WAF

Los WAF modernos detectan razonablemente bien `$ne`, `$gt`, `$regex` y `$where` en cuerpos JSON. Donde fallan es en todo lo que les obliga a parsear como lo hace la aplicación.

## Diferencias entre parsers JSON

El WAF y la aplicación usan librerías JSON distintas, y el estándar deja margen:

```json
// Claves duplicadas: ¿se queda con la primera o con la última?
{"email": "benigno@x.com", "email": {"$ne": null}}

// Espacios, tabuladores y saltos entre tokens: legales y rompen firmas con regex
{"email"  :  {  "$ne"  :  null  }}

// Escapes Unicode (ver arriba)
{"email": {"\u0024ne": null}}

// Anidamiento profundo: muchos WAF dejan de inspeccionar a cierta profundidad
{"a":{"b":{"c":{"d":{"e":{"email":{"$ne":null}}}}}}}

// Payload grande antes del operador: algunos WAF solo inspeccionan los primeros N KB
{"padding": "AAAA…(64 KB)…", "email": {"$ne": null}}
```

<mark style="background: #8000E1A6;">La clave duplicada es la más potente</mark> porque convierte el desacuerdo entre dos parsers en un bypass completo: el WAF inspecciona el valor benigno y la aplicación usa el malicioso (o al revés, según qué librería se quede con cuál).

## `Content-Type` y charset

```http
Content-Type: application/json
Content-Type: application/json; charset=utf-8
Content-Type: application/json;charset=utf-7
Content-Type: text/plain                 ← la app puede seguir parseando JSON
Content-Type: application/x-www-form-urlencoded
Content-Type:  application/json          ← espacio doble; algunos WAF no normalizan
```

Si el WAF decide **si inspeccionar** en función del `Content-Type` y la aplicación parsea el cuerpo pase lo que pase (`express.json({type: '*/*'})` es un clásico), declarar `text/plain` basta para saltárselo. Y un charset exótico puede hacer que el WAF decodifique el cuerpo de forma distinta a la aplicación.

## Encoding y el null byte

```text
# URL-encoding y doble encoding en form-encoded
email%5B%24ne%5D=            → email[$ne]=
email%255B%2524ne%255D=      → doble encoding

# Null byte: SOLO contra filtros escritos en C
email[$ne]=x%00
```

> [!important]+ El null byte: qué hace de verdad
> <mark style="background: #FFB86CA6;">El `%00` **no** trunca nada del lado de MongoDB</mark> — ni las cadenas de SpiderMonkey ni las de BSON son *null-terminated*. Su único uso real es evadir un **WAF o sanitizador escrito en C** que trate el `\0` como fin de cadena y deje de inspeccionar a partir de ahí. Es una técnica contra la capa 3, no contra el motor. En los payloads que circulan (`' && this.password.match(/.*/)//+%00`), lo que de verdad hace el trabajo es el `//`, que comenta lo que el backend concatene detrás.

## Las etapas de pipeline son el punto ciego

<mark style="background: #FF5582A6;">Prácticamente ninguna firma de WAF contempla `$lookup`, `$unionWith`, `$merge` o `$facet`</mark>. No parecen un ataque: son operadores legítimos de agregación que cualquier dashboard usa. Si el objetivo tiene un WAF que bloquea `$ne` en el login, prueba el pipeline en el endpoint de informes — es muy probable que pase limpio. Es, a día de hoy, el camino de menor resistencia contra un objetivo con WAF.

# Metodología de evasión

1. **Identificar qué capa te está frenando.** Un `CastError` o un `"Array"` literal = capa 2. Un `403`/`406` inmediato sin tocar la app = capa 3. Un comportamiento normal pero sin efecto = capa 1.
2. **Contra capa 3**: cambiar formato y `Content-Type` antes que ofuscar. Es más barato y más efectivo.
3. **Contra capa 1**: escape Unicode, anidamiento, operador alternativo.
4. **Contra capa 2**: cambiar de sink, no insistir.
5. **Siempre**: probar el endpoint de agregación/informes, que suele estar fuera de las reglas.

> [!important]+ Principio de evasión
> El blacklist es finito; las representaciones equivalentes, prácticamente infinitas. <mark style="background: #8000E1A6;">Contra un WAF por firmas cambia el **formato** o el **encoding**, no ofusques el operador conocido</mark>; contra un sanitizador de claves, cambia la **representación** de la clave; contra un casting correcto, cambia de **sink**. Misma regla que en [[06 - Evasión de filtros y WAF en XPath|XPath]], [[04 - Evasión de filtros en LDAP Injection|LDAP]] y [[05 - Bypass de caracteres comunes|SQLi]].

El instrumental para automatizar la detección y la explotación: [[15 - Arsenal de herramientas para NoSQL]].

> [!info]+ Fuentes
> - [RFC 8259 — JSON (escapes `\uXXXX` en claves, claves duplicadas)](https://datatracker.ietf.org/doc/html/rfc8259#section-7)
> - [HackTricks — NoSQL injection (bypasses)](https://book.hacktricks.wiki/en/pentesting-web/nosql-injection.html) · [PayloadsAllTheThings — NoSQL Injection](https://swisskyrepo.github.io/PayloadsAllTheThings/NoSQL%20Injection/)
> - Wordlists: `seclists/Fuzzing/Databases/NoSQL.txt`
