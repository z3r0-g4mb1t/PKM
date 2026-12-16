---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Leer el log de sqlmap fase por fase, qué significa cada mensaje, y cómo funcionan de verdad la sesión SQLite, los artefactos de salida y la verbosidad"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Introducción a SQLMap]]"
Nota siguiente: "[[02 - SQLMap sobre peticiones HTTP]]"
Area: "[[SQLMap.base|SQLMap]]"
---

El log de sqlmap no es ruido: es la **traza de decisiones** del motor. Cada línea dice qué ha descartado, qué ha asumido y por qué va a probar lo siguiente. Leerlo mal es la causa de los dos errores más caros con esta herramienta: dar por bueno un falso positivo y abandonar un objetivo que sí era explotable.

Los mensajes aparecen siempre en el mismo orden porque corresponden a las fases del controlador (`lib/controller/`). Reconocer la fase es reconocer qué interruptor toca mover.

# Fase 1 — Validación del objetivo

- **`target URL content is stable`** — dos peticiones idénticas devuelven lo mismo. <mark style="background: #ADCCFFA6;">La estabilidad es la base de toda comparación booleana</mark>: si el contenido varía solo (timestamps, CSRF, anuncios), sqlmap tiene que aplicar filtros de ruido y la detección se degrada.
- **`target URL content is not stable`** — aquí es donde empieza el trabajo real: toca anclar la comparación a mano con `--string`, `--not-string`, `--code`, `--titles` o `--text-only` ([[03 - Tuning del ataque|tuning]]).
- **`parameter 'id' appears to be dynamic`** — cambiar el valor cambia la respuesta, señal de que el parámetro llega al backend. Un **`does not appear to be dynamic`** no descarta la inyección (puede ser un parámetro de `INSERT`/`UPDATE` cuyo resultado no se refleja, o una [[07 - SQL Injection de segundo orden|inyección de segundo orden]]), pero sí baja la prioridad.

# Fase 2 — Heurística y huella

- **`heuristic (basic) test shows that parameter 'id' might be injectable (possible DBMS: 'MySQL')`** — sqlmap ha enviado un valor deliberadamente roto (una ristra de comillas y paréntesis) y ha reconocido un mensaje de error del motor en la respuesta, comparándolo contra las firmas de `data/xml/errors.xml`. <mark style="background: #FFB86CA6;">No es prueba de SQLi: es prueba de que un error del DBMS llega al cliente</mark>, que es otra cosa (y, de por sí, ya es un hallazgo reportable de *information disclosure*).
- **`heuristic (XSS) test shows that parameter 'id' might be vulnerable to XSS`** — comprobación gratuita de reflejo. Útil en barridos: si no hay SQLi, a veces te llevas un [[00 - Introducción a XSS|XSS]].
- **`parameter 'id' appears to be 'MySQL >= 5.0 AND error-based - WHERE...' injectable`** — ya no es heurística; un `<test>` concreto ha pasado su comparación.

> [!warning]+
> `--skip-heuristics` existe por una razón operativa: <mark style="background: #FF5582A6;">la sonda heurística envía basura sintáctica evidente y es la petición que más limpia queda en los logs del WAF</mark>. En un engagement sigiloso o contra un objetivo con alerting, saltársela y acotar a los `<test>` que te interesan con `--test-filter` reduce la huella a una fracción.

# Fase 3 — Preguntas que importan

- **`it looks like the back-end DBMS is 'MySQL'. Do you want to skip test payloads specific for other DBMSes?`** — decir `Y` recorta drásticamente las peticiones. Equivale a `--dbms=MySQL`.
- **`do you want to include all tests for 'MySQL' extending provided level (1) and risk (1)?`** — ofrece saltarse el filtro de `--level`/`--risk` **solo** para el motor identificado. Normalmente sí: es barato y amplía mucho la cobertura.
- **`reflective value(s) found and filtering out`** — parte del payload vuelve reflejada en la respuesta. sqlmap la recorta antes de comparar para que la propia inyección no contamine la señal.
- **`parameter 'id' appears to be ... injectable (with --string="luther")`** — <mark style="background: #FF5582A6;">el mensaje más valioso de todo el log</mark>: sqlmap ha encontrado una cadena constante presente solo en las respuestas verdaderas. Anótala y pásasela explícitamente en las siguientes ejecuciones: convierte un oráculo difuso en uno determinista.

# Fase 4 — Detección por técnica

- **`time-based comparison requires a larger statistical model, please wait`** — sqlmap está muestreando latencias para construir una media y desviación típica con las que decidir si un retardo es deliberado. Por eso el time-based necesita calentamiento y por eso una red inestable lo arruina.
- **`automatically extending ranges for UNION query injection technique tests`** — la detección UNION es cara (hay que tantear el número de columnas); si otra técnica ya confirmó la inyección, sqlmap se permite ampliar el rango de columnas que prueba.
- **`'ORDER BY' technique appears to be usable`** — atajo: en vez de probar `UNION SELECT NULL,NULL,...` incrementalmente, usa `ORDER BY n` para encontrar el número de columnas por bisección. Mucho más barato.
- **`target URL appears to have 3 columns in query`** — el resultado de lo anterior.

# Fase 5 — Resultado y artefactos

```text
sqlmap identified the following injection point(s) with a total of 84 HTTP(s) requests:
---
Parameter: id (GET)
    Type: boolean-based blind
    Title: AND boolean-based blind - WHERE or HAVING clause
    Payload: id=1 AND 8814=8814
---
[INFO] the back-end DBMS is MySQL
web application technology: Nginx 1.25.3, PHP 8.3.2
back-end DBMS: MySQL >= 5.6
```

<mark style="background: #8000E1A6;">sqlmap solo lista lo que ha probado explotable, no sospechas</mark> — pero "explotable" significa "la comparación pasó", y eso admite falsos positivos en respuestas ruidosas. La verificación formal es el tema de [[12 - OPSEC, verificación y falsos positivos]].

# Dónde escribe sqlmap y qué guarda

El directorio base depende del sistema operativo (`setPaths()` en `lib/core/common.py`):

| Sistema | Ruta base |
| - | - |
| Linux/macOS | `~/.sqlmap/` si ya existe; si no, `$XDG_DATA_HOME/sqlmap` o `~/.local/share/sqlmap` |
| Windows | `%LOCALAPPDATA%\sqlmap` |

Dentro, `output/<host>/` contiene:

| Artefacto | Contenido |
| - | - |
| `log` | El log completo de la ejecución, en texto |
| `session.sqlite` | **Base SQLite** con todo lo aprendido: puntos de inyección, huella del DBMS, datos ya extraídos |
| `dump/<db>/<tabla>.csv` | Los volcados |
| `files/` | Ficheros descargados con `--file-read` |
| `proof.txt` | Demostración reproducible, solo con `--proof` |

> [!important]+
> <mark style="background: #ADCCFFA6;">`session.sqlite` no es un log: es la caché que hace a sqlmap reanudable</mark>. Al relanzar contra el mismo objetivo, reutiliza los puntos de inyección y los datos ya extraídos, y puede reducir una ejecución de media hora a segundos. Eso tiene dos caras:
> - **A favor**: una extracción blind interrumpida **continúa** donde iba. En una tabla de 10.000 filas a ciegas, esto es la diferencia entre entregar o no.
> - **En contra**: si el objetivo cambió (nuevo deploy, WAF nuevo, parámetro corregido), sqlmap sigue creyendo lo viejo. Ahí toca `--flush-session`; `--purge` borra todo el directorio de salida, y `--fresh-queries` ignora las consultas cacheadas sin tirar los puntos de inyección.

# Verbosidad y depuración

`-v` acepta de `0` a `6` (por defecto `1`):

| Nivel | Qué añade |
| - | - |
| `0` | Solo errores críticos |
| `1` | Por defecto: info y warnings |
| `2` | Mensajes de debug |
| `3` | **Los payloads inyectados** — el nivel de trabajo real al afinar evasión |
| `4` | Las peticiones HTTP |
| `5` | Las cabeceras de respuesta |
| `6` | El cuerpo completo de las respuestas |

<mark style="background: #FFB8EBA6;">`-v 3` es el que se usa el 90 % del tiempo</mark>: muestra cada `[PAYLOAD]` que sale, que es lo que necesitas para entender qué bloquea un filtro. Para una traza persistente, `--har traffic.har` vuelca **todo** el tráfico a un HAR que luego se abre en Burp o en las DevTools, y `-t fichero.txt` hace lo propio en texto plano. `--parse-errors` muestra los mensajes de error del DBMS que sqlmap extrae de las respuestas — imprescindible para ver *por qué* falla un payload en vez de solo que falla.

Con la salida bajo control, el paso siguiente es construir la petición correctamente: en un objetivo real casi nunca es una URL `GET` suelta ([[02 - SQLMap sobre peticiones HTTP]]).

> [!info]+ Fuentes
> - Rutas de salida y nombre del fichero de sesión: `setPaths()` en `lib/core/common.py` y `SESSION_SQLITE_FILE` en `lib/core/settings.py`, repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28` (consultado 2026-12-14).
> - Niveles de verbosidad y opciones de traza: `lib/parse/cmdline.py` (`-v`, `--har`, `-t`, `--parse-errors`).
