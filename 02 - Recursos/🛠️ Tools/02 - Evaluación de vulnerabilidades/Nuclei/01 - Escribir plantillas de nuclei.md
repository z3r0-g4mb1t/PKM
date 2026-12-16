---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Herramientas
Descripción: "Anatomía de una plantilla, encadenado con extractores internos, y las plantillas DAST de fuzzing con los analizadores sqli_error y time_delay"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Introducción a nuclei y el modelo de plantillas]]"
Nota siguiente: "[[02 - Operación a escala y evasión con nuclei]]"
Area: "[[Nuclei.base|Nuclei]]"
---

Usar las plantillas públicas es la parte fácil. <mark style="background: #FF5582A6;">El valor profesional de nuclei está en escribir las propias</mark>: detectar el endpoint concreto de una aplicación a medida, la versión de un producto que nadie ha etiquetado, o el patrón de un hallazgo que ya confirmaste a mano y quieres comprobar en los otros 300 subdominios del programa.

# Anatomía mínima

```yaml
id: acme-debug-endpoint

info:
  name: ACME Portal - endpoint de depuración expuesto
  author: z3r0
  severity: high
  description: El endpoint /__debug__/vars expone variables de entorno y rutas internas
  reference:
    - https://ejemplo.interno/ticket/1234
  tags: acme,exposure,config
  metadata:
    verified: true

http:
  - method: GET
    path:
      - "{{BaseURL}}/__debug__/vars"

    matchers-condition: and
    matchers:
      - type: status
        status:
          - 200
      - type: word
        part: body
        words:
          - '"cmdline"'
          - '"memstats"'
        condition: and

    extractors:
      - type: regex
        part: body
        name: secret_env
        regex:
          - '"(AWS_SECRET[^"]*|DATABASE_URL)":\s*"[^"]+"'
```

Lo que importa de este esqueleto:

- **`id`** debe ser único y en kebab-case: es la clave con la que se filtra (`-id`) y con la que aparece en la salida.
- **`severity`** no es decorativa: gobierna `-severity` y, en un informe, la priorización. Un `info` mal puesto hace que el hallazgo se pierda entre miles de líneas.
- **`tags`** es cómo se selecciona el conjunto; reutilizar las etiquetas del catálogo oficial (`sqli`, `rce`, `exposure`, `tech`, `dast`) hace que tus plantillas se integren con los filtros que ya usas.
- **`matchers-condition: and`** exige que **todos** los matchers acierten. <mark style="background: #FFB86CA6;">Omitirlo deja el `or` por defecto, y es la causa número uno de plantillas con falsos positivos masivos</mark>: un `status: 200` suelto acierta en cualquier sitio.
- **`{{BaseURL}}`** es una de las variables integradas, junto a `{{Hostname}}`, `{{Host}}`, `{{Port}}`, `{{Path}}`, `{{Scheme}}` y `{{RootURL}}`.

# El DSL: donde empieza la detección de verdad

Un matcher `dsl` evalúa una expresión con acceso a `status_code`, `body`, `header`, `duration`, `content_length`, `all_headers` y a las funciones del lenguaje de nuclei:

```yaml
    matchers:
      - type: dsl
        dsl:
          - 'duration >= 6 && status_code == 200'
          - 'contains(tolower(body), "sql syntax") && !contains(body_1, "sql syntax")'
          - 'len(body) > 1000 && !contains(body, "error")'
        condition: and
```

<mark style="background: #ADCCFFA6;">La segunda línea es el patrón que separa una plantilla seria de un `grep`</mark>: comprueba que el mensaje de error aparece **ahora** y **no aparecía** en la respuesta de referencia (`body_1`). Sin esa comparación contra una línea base, cualquier página que ya mostrara "SQL syntax" en un texto cualquiera produce un positivo.

# Encadenar peticiones

Con `extractors` marcados `internal: true`, el valor extraído de una respuesta alimenta la petición siguiente:

```yaml
http:
  - raw:
      - |
        POST /login HTTP/1.1
        Host: {{Hostname}}
        Content-Type: application/x-www-form-urlencoded

        user=admin&pass=admin
      - |
        GET /api/me HTTP/1.1
        Host: {{Hostname}}
        Authorization: Bearer {{token}}

    cookie-reuse: true
    extractors:
      - type: json
        name: token
        internal: true
        json:
          - '.access_token'

    matchers:
      - type: word
        part: body_2
        words:
          - '"role":"admin"'
```

El bloque `raw` permite escribir la petición HTTP literal —imprescindible para cuerpos exactos, cabeceras raras o *request smuggling*—, `cookie-reuse: true` mantiene la sesión entre peticiones, y `body_2` referencia la respuesta de la **segunda** petición. <mark style="background: #8000E1A6;">Con esto una plantilla deja de ser una sonda y pasa a ser un flujo de ataque completo</mark>: autenticarse, extraer el token, usarlo y comprobar el privilegio.

# Plantillas DAST: fuzzing de parámetros

Esta es la capacidad que convierte a nuclei en algo más que un comprobador de rutas conocidas. Una plantilla con bloque `fuzzing` **no apunta a una ruta fija**: toma las peticiones que le des (de un HAR, de un crawl, del proxy) e inyecta en sus parámetros.

```yaml
id: sqli-error-generico

info:
  name: SQLi basada en errores por fuzzing de parámetros
  author: z3r0
  severity: high
  tags: dast,sqli,injection

http:
  - pre-condition:
      - type: dsl
        dsl:
          - 'method == "GET" || method == "POST"'

    payloads:
      seed:
        - "'"
        - "\""
        - "')"

    fuzzing:
      - part: query
        type: postfix
        mode: single
        fuzz:
          - "{{seed}}"

    matchers:
      - type: word
        part: body
        words:
          - "You have an error in your SQL syntax"
          - "ORA-01756"
          - "Unclosed quotation mark"
        condition: or
```

Los campos del bloque `fuzzing`:

| Campo | Valores | Significado |
| - | - | - |
| `part` | `query`, `body`, `header`, `cookie`, `path`, `request` | Qué componente se fuzzea |
| `type` | `replace`, `prefix`, `postfix`, `infix` | <mark style="background: #FFB8EBA6;">Cómo se combina el payload con el valor original</mark> |
| `mode` | `single`, `multiple` | Un parámetro por petición, o todos a la vez |
| `keys` / `keys-regex` / `values` | — | Acotar a parámetros concretos por nombre o por valor |

`type: postfix` conserva el valor legítimo y añade el payload detrás (`?id=42'`), que es lo correcto para SQLi: mantiene la consulta funcional hasta el punto de ruptura. `type: replace` lo sustituye entero, lo que suele romper la lógica de la aplicación antes de llegar a la base de datos.

# Analizadores: el salto cualitativo

nuclei incorpora **analizadores**, una capa de decisión por encima de los matchers que implementa la lógica completa de confirmación de una familia de vulnerabilidad. Se invocan con el bloque `analyzer`:

```yaml
    analyzer:
      name: sqli_error
    matchers:
      - type: dsl
        dsl:
          - "analyzer == true"
```

Hay once registrados (`pkg/fuzz/analyzers/`):

| Analizador | Familia |
| - | - |
| `sqli_error` | SQLi basada en errores |
| `time_delay` | <mark style="background: #FFB86CA6;">Cualquier inyección con retardo</mark> (SQLi ciega, cmdi, SSTI) |
| `cmdi` | Inyección de comandos |
| `ssti` | Server-side template injection |
| `ssrf` | Server-side request forgery |
| `lfi` | Local file inclusion |
| `xss_context` | XSS, con análisis del contexto de reflejo |
| `crlf` | CRLF injection |
| `cors` | Mala configuración de CORS |
| `host_header_injection` | Inyección por cabecera `Host` |
| `open_redirect` | Redirección abierta |

## Cómo funcionan los dos que importan para SQLi

**`sqli_error`** — lee su propia documentación en el código: toma **una petición de referencia primero**, inyecta ocho tokens que rompen contextos SQL (`'`, `"`, `')`, `';`, `")`, `` ` ``, `'"`, `\`) y busca firmas de error de **siete motores** (MySQL, PostgreSQL, Microsoft SQL Server, SQLite, Oracle, IBM DB2, Sybase) que **no estaban** en la línea base. <mark style="background: #FF5582A6;">Ese control contra la respuesta original es lo que elimina los falsos positivos de páginas que ya mostraban errores</mark>.

**`time_delay`** — no mide "¿tardó más de N segundos?", que es como se hace mal. Correlaciona: envía varias peticiones con **distintos** valores de retardo y comprueba que el tiempo de respuesta sigue la pendiente esperada. Sus constantes por defecto:

| Constante | Valor | Papel |
| - | - | - |
| `DefaultSleepDuration` | 7 s | Retardo base solicitado |
| `DefaultRequestsLimit` | 4 | Peticiones de correlación |
| `DefaultTimeCorrelationErrorRange` | 0,15 | Margen de error de la correlación |
| `DefaultTimeSlopeErrorRange` | 0,30 | Margen de la pendiente |
| `DefaultLowSleepTimeSeconds` | 3 s | Retardo bajo de contraste |

<mark style="background: #8000E1A6;">Pedir 3 s y 7 s y verificar que la respuesta escala en consecuencia descarta de un plumazo la latencia de red, el *garbage collector* y los picos de carga</mark> — los tres generadores de falsos positivos del time-based ingenuo. Es el mismo razonamiento que el [[07 - Diseño del oráculo temporal|oráculo temporal bien construido]] a mano.

# Validar antes de lanzar

```shell-session
$ nuclei -t mi-plantilla.yaml -validate
$ nuclei -u https://lab.local -t mi-plantilla.yaml -debug -v
$ nuclei -u https://lab.local -t mi-plantilla.yaml -dfp
```

- `-validate` comprueba la sintaxis y el esquema sin enviar nada.
- `-debug` muestra petición y respuesta completas: la única forma de saber por qué un matcher no acierta.
- `-dfp` (`-display-fuzz-points`) imprime **qué puntos va a fuzzear** antes de hacerlo. En una plantilla DAST es la comprobación obligatoria: evita descubrir a posteriori que estabas inyectando en el token CSRF.

> [!warning]+
> Una plantilla propia sin validar contra un laboratorio es una fuente de falsos positivos a escala. <mark style="background: #FF5582A6;">Antes de lanzarla sobre 300 hosts, pruébala contra uno vulnerable y uno sano</mark>: debe acertar en el primero y callar en el segundo. Si no tienes el segundo, el `!contains(body_1, ...)` del DSL es tu línea base.

Siguiente: cómo operarla a escala sin tumbar al objetivo ni delatarse ([[02 - Operación a escala y evasión con nuclei]]).

> [!info]+ Fuentes
> - Campos de `fuzzing` y plantillas de ejemplo reales: `internal/tests/integration/testdata/fuzz/analyzer-body-sqli.yaml` y `analyzer-header-sqli.yaml`. Analizadores y sus nombres registrados: `pkg/fuzz/analyzers/*/analyzer.go`. Payloads y firmas del analizador de SQLi: `pkg/fuzz/analyzers/sqli/analyzer.go`. Constantes de correlación temporal: `pkg/fuzz/analyzers/time/analyzer.go`. Repositorio [projectdiscovery/nuclei](https://github.com/projectdiscovery/nuclei) `v3.11.1`, consultado 2026-12-14.
> - Referencia de sintaxis del proyecto: [`SYNTAX-REFERENCE.md`](https://github.com/projectdiscovery/nuclei/blob/main/SYNTAX-REFERENCE.md) y [nuclei-jsonschema.json](https://github.com/projectdiscovery/nuclei/blob/main/nuclei-jsonschema.json).
