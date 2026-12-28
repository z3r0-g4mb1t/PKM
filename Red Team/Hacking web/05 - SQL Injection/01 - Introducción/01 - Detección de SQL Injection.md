---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
  - Tipo/Deteccion
Descripción: "Metodología de descubrimiento: dónde buscar el sink, cómo determinar el contexto de inyección y cómo distinguir una señal real del ruido del WAF"
Fecha de actualización: 2026-12-28
Nota previa: "[[00 - Introducción a SQL Injection]]"
Nota siguiente: "[[02 - Subvertir la lógica de consulta]]"
Area: "[[SQL Injection.base|SQL Injection]]"
---
<mark style="background: #FF5582A6;">En 2026 la SQL injection es escasa pero no extinta</mark>: el reto profesional ya no es explotarla en un laboratorio limpio, sino **detectarla donde sobrevive entre defensas modernas**. Esta nota sistematiza el descubrimiento, porque una detección rigurosa es lo que separa encontrar el bug de pasarlo por alto. HTB lo trata de pasada dentro de [[02 - Subvertir la lógica de consulta|subvertir la lógica]]; aquí lo elevamos a metodología.

# Identificar los puntos de inyección

<mark style="background: #ADCCFFA6;">Cualquier dato del cliente que termine en una consulta SQL es un punto de inyección potencial</mark>, no solo los campos de formulario. La superficie real incluye:

- Parámetros **GET** y **POST** (los clásicos).
- Claves y valores en cuerpos **JSON** y **XML** de APIs. No solo los valores: en un `WHERE` construido a partir de un filtro JSON, la **clave** acaba como nombre de columna.
- **Cabeceras HTTP** reflejadas en consultas de logging o analítica: `User-Agent`, `Referer`, `X-Forwarded-For`.
- **Cookies** usadas en consultas de sesión o preferencias.
- Parámetros que alimentan `ORDER BY`, `LIMIT` o nombres de columna —los que [[00 - Inyección en identificadores y cláusulas no parametrizables|sobreviven a prepared statements]].

> [!important]+
> No basta con probar el parámetro obvio. <mark style="background: #FF5582A6;">Muchos SQLi modernos viven en parámetros secundarios</mark> (un `sort=`, un `filter=`, un campo JSON anidado) que el desarrollador parametrizó mal porque "no parecían peligrosos". Mapea **todos** los puntos de entrada con un proxy ([[02 - Interceptación de peticiones|Burp/caido]]) antes de fuzzear; el [[19 - Fuzzing de parámetros y valores|fuzzing de parámetros]] ayuda a descubrir los que la aplicación acepta pero no documenta.

# El contexto de inyección

Antes de explotar hay que saber **cómo** se inserta la entrada en la consulta. El contexto determina qué carácter rompe la query:

| **Contexto**               | **Consulta típica**     | **Cómo romperlo**                       |
| -------------------------- | ----------------------- | --------------------------------------- |
| Numérico                   | `... WHERE id = 1`      | Sin comillas: `1 AND 1=1`               |
| String (comilla simple)    | `... WHERE user = '$x'` | `'`                                     |
| String (comilla doble)     | `... WHERE user = "$x"` | `"`                                     |
| Dentro de `LIKE`           | `... LIKE '%$x%'`       | `%' `                                   |
| Entre paréntesis           | `... WHERE (id = $x)`   | `)` o `')`                              |
| Identificador (`ORDER BY`) | `... ORDER BY $x`       | número de columna; no necesita comillas |

## Distinguir numérico de string sin provocar un error

El error de sintaxis es cómodo pero ruidoso, y muchas aplicaciones lo capturan. La forma silenciosa de resolver el contexto es la **aritmética**, que solo tiene efecto si el valor llega al motor como número:

- `id=3-2` devuelve lo mismo que `id=1` → el parámetro es **numérico** y se concatena sin comillas.
- `id=3-2` devuelve lo mismo que `id=3-2` literal (nada, o error de conversión) → está **entre comillas**: el motor recibe la cadena `'3-2'`.

<mark style="background: #8000E1A6;">La misma prueba discrimina entre inyección real y validación del lado servidor</mark>: si la aplicación responde 400 "id must be an integer", hay un `int()` antes de la consulta y ese parámetro está muerto, por mucho que acepte una comilla.

# El set canónico de sondas

Una secuencia de cuatro peticiones resuelve el 90 % de los casos. La clave es que **cada payload tiene una respuesta esperada**: si la respuesta no es la esperada, no es que "no haya SQLi", es que has aprendido algo del filtro.

| Sonda | Qué esperamos si hay SQLi | Qué significa otra respuesta |
| - | - | - |
| `'` | Error, 500 o respuesta distinta | 403 → WAF; respuesta idéntica → escapado o no vulnerable |
| `''` | Vuelve a la respuesta **normal** | Si sigue roto, el `'` no entró en la consulta |
| `' AND '1'='1` | Respuesta normal | - |
| `' AND '1'='2` | Respuesta **distinta** (sin filas) | Idéntica a la anterior → sin oráculo booleano por este canal |

<mark style="background: #FFB8EBA6;">El par `'` / `''` es el que de verdad confirma</mark>: una comilla rompe la sintaxis, dos la reparan. Si ambas dan el mismo error, el error no venía de SQL.

# Distinguir las tres fuentes de un "cambio de respuesta"

Aquí es donde se pierden más horas. Un cambio en la respuesta puede venir de tres sitios con implicaciones opuestas:

| Origen | Firma típica | Qué hacer |
| - | - | - |
| **Error del motor** | 500, o 200 con texto `SQLSTATE`, `ORA-`, `syntax error near` | Explotar; posible [[06 - SQL Injection basada en errores\|error-based]] |
| **Error de la aplicación** | 200 con mensaje genérico, o 400 de validación | Revisar si el dato llega al SQL; puede ser *dead end* |
| **Bloqueo del WAF** | 403/406/429, cuerpo del CDN, latencia distinta, o `Server` cambiado | No es ausencia de bug: es [[02 - Evasión de filtros y WAF a fondo\|evasión]] |

<mark style="background: #FF5582A6;">Confundir un 403 del WAF con "no vulnerable" es el falso negativo más caro del pentesting web</mark>. La comprobación barata: envía el payload a un parámetro que no existe o a una ruta inexistente. Si también da 403, el bloqueo es del perímetro y es independiente del parámetro.

# Técnicas de detección, de más a menos evidente

## Basada en error

Enviar `'` y `"`. Si la respuesta cambia, da un error de base de datos o un 500, el parámetro es candidato. Confirmar con `''`.

## Diferencial booleano

Cuando no hay error visible, se compara una condición verdadera frente a una falsa:

```sql
' AND '1'='1      -- verdadero: respuesta normal
' AND '1'='2      -- falso: respuesta distinta (sin resultados)
```

Para contexto numérico: `1 AND 1=1` vs `1 AND 1=2`. Una variante robusta usa operaciones que un WAF no reconoce como payload: `id=2-1` debería devolver lo mismo que `id=1`.

> [!warning]+
> `OR` y `AND` no son intercambiables para **detectar**. Un `' OR '1'='1` sobre un `WHERE id='...'` hace que la consulta devuelva **todas** las filas, lo cual cambia la respuesta de forma muy visible —pero <mark style="background: #FFB8EBA6;">también la cambia si el parámetro simplemente no existe en la tabla</mark>. `AND` es el operador de detección correcto: parte de una respuesta válida conocida y solo la altera si la condición se evalúa de verdad. `OR` se reserva para el bypass, no para el diagnóstico.

## Basada en tiempo

Si no hay reflexión ni error (caso ciego), se fuerza un retardo condicional. La sintaxis depende del motor —de ahí la importancia del `fingerprinting`:

```sql
' OR SLEEP(5)-- -            -- MySQL
'; WAITFOR DELAY '0:0:5'--   -- MSSQL
'; SELECT pg_sleep(5)--      -- PostgreSQL
```

La detección por tiempo es la más fiable contra defensas que ocultan errores, pero también la más frágil. Protocolo mínimo para no engañarte:

1. **Línea base**: 5–10 peticiones sin payload. Quédate con la **mediana**, no la media (un único pico de red destroza la media).
2. **Escalado**: prueba `SLEEP(0)`, `SLEEP(2)` y `SLEEP(6)`. <mark style="background: #ADCCFFA6;">La firma de un verdadero `time-based` es que el retardo crece de forma proporcional al parámetro</mark>; una red lenta o un `rate limit` no obedecen a tu número.
3. **Repetición**: 3 medidas por payload. Si la desviación entre ellas es del orden del retardo, el canal no sirve.

> [!danger]+
> `SLEEP` ocupa una conexión del *pool* durante todo el retardo. Un `--technique=T` con `--threads=10` y `--time-sec=5` puede agotar el *pool* y tirar la aplicación. En un engagement con alcance de producción, baja el retardo a 2 s y los hilos a 1–2, y avisa al cliente antes.

## Out-of-band (OOB)

Cuando ni la salida ni el tiempo son fiables, se fuerza al servidor a iniciar una conexión externa ([[DNS]]/[[HTTP]]) a un dominio controlado. Recibir esa petición confirma la ejecución. Es la última carta, pero la única que funciona en inyecciones totalmente ciegas tras un WAF — el detalle de la técnica está en [[09 - Exfiltración Out-of-Band por DNS]].

> [!warning]+
> Los **límites del DNS** acotan cuánto se puede exfiltrar de una vez: **63 bytes por etiqueta** y **253 bytes** de nombre completo, con charset `A-Za-z0-9-`. Cualquier dato con otros caracteres hay que codificarlo (hex o base32, no base64: distingue mayúsculas). Y un detalle de licencia que sorprende a muchos: el **Collaborator público de PortSwigger prohíbe su uso para exfiltrar datos**; para eso hay que desplegar un servidor privado. `interactsh` no tiene esa restricción.

# Fingerprinting del DBMS

Confirmada la inyección, identificar el motor decide toda la explotación posterior. Consultas directas de versión:

```sql
SELECT VERSION();        -- MySQL / MariaDB / PostgreSQL
SELECT @@version;        -- MSSQL / MySQL
SELECT banner FROM v$version;   -- Oracle
SELECT sqlite_version();        -- SQLite
```

Cuando no hay salida visible, el motor se deduce por **lo que acepta** sin romperse. Esta tabla es el *fingerprint* ciego:

| Sonda | MySQL/MariaDB | PostgreSQL | MSSQL | Oracle | SQLite |
| - | - | - | - | - | - |
| Concatenar | `CONCAT(a,b)` o `a b` | `a||b` | `a+b` | `a||b` | `a||b` |
| Comentario `#` | Sí | No | No | No | No |
| `SELECT` sin `FROM` | Sí | Sí | Sí | **No** (`FROM dual`) | Sí |
| Retardo | `SLEEP()` | `pg_sleep()` | `WAITFOR DELAY` | `DBMS_PIPE.RECEIVE_MESSAGE` | `randomblob()` |
| Catálogo | `information_schema` | `information_schema` / `pg_catalog` | `information_schema` / `sys.` | `all_tables` | `sqlite_master` |

<mark style="background: #FFB86CA6;">La prueba más rápida es el operador de concatenación</mark>: `'a'||'b'` devolviendo `ab` descarta MySQL y MSSQL de un golpe; `'a'+'b'` devolviendo `ab` apunta a MSSQL.

# Automatización: cuándo y con qué

- **[[SQLMap.base|SQLMap]]** sigue siendo el estándar. Las dos opciones que hay que entender —y que casi nadie entiende— son `--level` y `--risk`. No son un dial de "agresividad" genérico, tienen semántica exacta:

| Opción | Qué controla exactamente |
| - | - |
| `--level` (1–5, def. 1) | Dónde busca **y** cuántos payloads prueba. Nivel ≥2 añade la cabecera `Cookie`; ≥3 añade `User-Agent` y `Referer`; **5** añade `Host`. Además filtra los `boundaries` y `tests` del XML de payloads por su atributo `<level>` |
| `--risk` (1–3, def. 1) | Qué **clase** de payload se permite. 2 añade las `time-based` de consulta pesada; 3 añade las basadas en `OR` |

> [!danger]+
> <mark style="background: #FF5582A6;">`--risk=3` puede destruir datos</mark>. Los payloads `OR`-based sobre un parámetro que alimenta un `UPDATE` o un `DELETE` hacen que la condición se cumpla para **todas** las filas: `UPDATE users SET ... WHERE id=1 OR 1=1`. Nunca lo lances a ciegas contra producción.

- **`ghauri`** es una alternativa más rápida y con mejor evasión por defecto en blind boolean/time, útil cuando SQLMap se atasca.
- **`nuclei`** con plantillas de SQLi sirve para barridos masivos en bug bounty (detección, no explotación).
- **Burp Scanner / caido** detectan SQLi durante el *crawling* autenticado.

El arsenal completo, con el criterio de cuándo usar cada cosa, está en [[04 - Arsenal de herramientas para SQL injection]].

> [!important]+
> <mark style="background: #8000E1A6;">La detección manual sigue siendo imprescindible</mark>: las herramientas automáticas fallan ante contextos raros (JSON anidado, parámetros que requieren encoding doble, inyección de segundo orden) y generan ruido que dispara WAFs y *rate limits*. Detecta a mano, confirma el contexto, y solo entonces lanza la herramienta afinada al punto exacto.

# El hueco que ningún escáner cubre

Toda la metodología anterior asume que **la respuesta a tu petición** contiene la señal. La [[07 - SQL Injection de segundo orden|inyección de segundo orden]] rompe ese supuesto: el payload se guarda en la base de datos y detona en una consulta **posterior**, lanzada por otra petición (un panel de administración, un informe nocturno, un `cron`). El escáner envía la sonda, mira la respuesta inmediata, no ve nada y marca el parámetro como limpio.

Detectarla exige un protocolo distinto: inyectar un payload **persistente y autoidentificable** (que incluya un marcador OOB único por campo), y después **recorrer la aplicación entera** buscando donde se refleje o donde el marcador dispare el callback. Es trabajo manual, y por eso es rentable en bug bounty.

Con un punto de inyección confirmado y el contexto claro, el primer uso práctico es alterar la consulta a nuestro favor: [[02 - Subvertir la lógica de consulta]].

> [!important]+ SQLi en APIs y web services
> Las APIs sufren [[SQLi Blind.base|SQLi]] igual que un formulario; cambia el **envoltorio** (JSON, XML, SOAP), no el *sink*. Ventaja para el atacante: el **WSDL/OpenAPI** entrega los nombres y tipos de parámetro exactos a atacar, y los errores de API (un `<soap:Fault>` verboso, un *stack trace* JSON) suelen filtrar más que una web. Caso real: [SQLi en un WSDL del DoD (HackerOne #390359)](https://hackerone.com/reports/390359). Fuzzea **todo** parámetro identificado, incluso los que no parecen tocar la base de datos. Detalle en [[12 - SQLi en APIs, JSON y GraphQL]].

> [!example]+ Proyecto del catálogo
> El [[16 - Explotador unificado de inyección SQL y NoSQL]] hace esta detección sobre toda la superficie HTTP a la vez y fingerprintea el datastore de cada sink antes de decidir si lo que toca es SQL o NoSQL.

> [!info]+ Fuentes
> - [sqlmap — Usage wiki](https://github.com/sqlmapproject/sqlmap/wiki/Usage) (semántica exacta de `--level` por cabecera y de `--risk`) y `lib/controller/checks.py` del repo, donde `if boundary.level > conf.level: continue` y `if test.risk > conf.risk` confirman el filtrado de boundaries y payloads
> - [PortSwigger — Confirming the database version](https://portswigger.net/web-security/sql-injection/examining-the-database) (fingerprinting por motor)
> - [PortSwigger — Collaborator security and licensing](https://portswigger.net/burp/documentation/collaborator/server/security) (restricción de exfiltración del servidor público)
> - [RFC 1035 §2.3.4](https://datatracker.ietf.org/doc/html/rfc1035#section-2.3.4) (límites de 63 y 255 bytes del DNS)
