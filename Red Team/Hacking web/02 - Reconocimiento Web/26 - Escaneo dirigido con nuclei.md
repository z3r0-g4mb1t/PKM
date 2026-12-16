---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
  - Tipo/Arsenal
Descripción: "Los dos niveles de condición de un template son OR por defecto, y de ahí salen casi todos los falsos positivos que se le achacan a nuclei"
Fecha de actualización: 2026-12-15
Nota previa: "[[25 - Cloud asset recon]]"
Nota siguiente: "[[27 - Evasión en recon y fuzzing]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

<mark style="background: #ADCCFFA6;">`nuclei` es un motor que ejecuta peticiones descritas en plantillas `YAML` y reporta las que casan</mark>. El motor es simple; el valor está en la biblioteca comunitaria de templates y, sobre todo, en entender **cómo decide un template que algo casa** — porque ahí está el origen de su mala fama en falsos positivos.

Verificado contra la API de GitHub el 2026-12-15: el motor va por la **v3.11.1 (2026-08-08)** y las plantillas por la **v10.5.4 (2026-12-04)**. <mark style="background: #FFB8EBA6;">Esa diferencia de ritmo es el dato operativo</mark>: el binario cambia cada pocos meses, las plantillas cada pocos días. Actualizar `nuclei` no actualiza los templates, y es lo segundo lo que te da cobertura de un CVE reciente.

# Uso esencial

```shell-session
$ nuclei -u https://target.htb
$ nuclei -l hosts_vivos.txt -severity critical,high -rl 50 -c 10
```

| Selector | Ejemplo | Para qué |
| - | - | - |
| Por tags | `-tags cve,rce,exposure` | Clases de bug concretas |
| Por carpeta | `-t http/cves/ -t http/exposures/` | CVEs, ficheros expuestos |
| Por severidad | `-severity critical,high` | Quitar el ruido informativo |
| Exclusión | `-es info -eid <id>` | Apagar una categoría o un template concreto |
| Escaneo auto | `-as` | *Fingerprint* de tecnología → solo templates relevantes |
| Salida máquina | `-jsonl -o out.jsonl` | Para encadenar con `jq` |

Escanear con **todo** es ruidoso e improductivo. <mark style="background: #FFB8EBA6;">`exposures/` es la categoría más rentable</mark>: `.git`, `.env`, paneles, claves y backups — el mismo terreno que el [[17 - Fuzzing de directorios y archivos|content discovery]], pero con verificación del contenido en lugar de solo del código de respuesta.

# Cómo decide un template, y por qué falla

Un template tiene **matchers** (deciden si hay hallazgo) y **extractors** (sacan datos de la respuesta). Siete tipos de matcher, según la documentación:

| Tipo | Qué compara |
| - | - |
| `status` | *"Integer Comparisons of Part"* — el código de respuesta |
| `size` | *"Content Length of Part"* |
| `word` | Cadenas literales en la parte elegida |
| `regex` | Expresión regular |
| `binary` | Cadenas hexadecimales (admite `encoding: hex`) |
| `dsl` | Expresiones con funciones de ayuda: *"allow building more elaborate expressions with helper functions"* |
| `xpath` | Consultas XPath sobre XML/HTML: *"If the XPath query returns any results, it's considered a match"* |

> [!warning]+ El dato que explica los falsos positivos: **todo es OR por defecto**
> Hay **dos** niveles de condición, y los dos son permisivos si no los tocas:
>
> 1. **Entre matchers** (`matchers-condition`): *"While using multiple matchers the default condition is to follow OR operation in between all the matchers"*. <mark style="background: #FF5582A6;">Un template con un matcher de `status` y otro de `word` reporta si casa **cualquiera** de los dos</mark>. Basta un `200` para cantar el hallazgo, aunque la palabra clave no aparezca.
> 2. **Dentro de un matcher** (`condition`): *"When no condition is specified, **OR** is used as the default"*. Un matcher con cinco palabras reporta si encuentra **una**.
>
> Y un tercero que descoloca: `part` *"default matched part is `body` if not defined"*. <mark style="background: #FFB86CA6;">Un matcher que buscaba algo en una cabecera y no declara `part: header` está buscando en el cuerpo</mark>, y casará casi nunca o casi siempre, pero por el motivo equivocado.
>
> La consecuencia es directa: cuando un template de la comunidad te dé un falso positivo, ábrelo y mira si lleva `matchers-condition: and`. Casi nunca es un fallo del motor.

```yaml
id: panel-interno-expuesto
info:
  name: Panel interno expuesto
  severity: medium
http:
  - method: GET
    path:
      - "{{BaseURL}}/internal/admin"
    matchers-condition: and        # ← sin esta línea, basta con que casa UNO
    matchers:
      - type: status
        status:
          - 200
      - type: word
        part: body                 # ← explícito, aunque sea el valor por defecto
        condition: and             # ← exige las DOS palabras, no una
        words:
          - "Internal Dashboard"
          - "Sign out"
      - type: word
        part: header
        negative: true             # ← y que NO sea la página de login del WAF
        words:
          - "cf-mitigated"
```

Tres piezas más que convierten un template ingenuo en uno fiable:

- **`negative: true`**: *"mostly useful when you look for a match with an exclusions"*. Es cómo se descarta la página de bloqueo del WAF o el soft-404 que mimetiza un `200` válido.
- **`internal: true`** en un matcher *"will skip printing this event/result"*, y en un extractor sirve para *"use extractor as a dynamic variable […] to avoid printing extracted values in the terminal"*. Es el mecanismo de los templates multi-petición: extraes un token en la primera y lo usas en la segunda.
- **`global-matchers: true`** no se aplica solo: hay que arrancar con `-enable-global-matchers` (`-egm`).

Los cinco extractores, con la descripción de la documentación: `regex` (*"Extract data from response based on a Regular Expression"*), `kval` (*"Extract `key: value`/`key=value` formatted data from Response Header/Cookie"*), `json` (*"in JQ like syntax"*), `xpath` y `dsl`.

# El pipeline

```shell-session
$ subfinder -d target.htb -silent \
  | dnsx -silent \
  | httpx -silent \
  | nuclei -tags cve,exposure -severity high,critical -rl 50 -jsonl -o hallazgos.jsonl
```

<mark style="background: #8000E1A6;">`httpx` filtra a los que responden HTTP antes de que `nuclei` gaste un solo template en hosts muertos</mark>, que es la diferencia entre un escaneo de minutos y uno de horas. La salida `-jsonl` se filtra después con `jq` por severidad, host o nombre del template.

# Variant analysis: el uso que de verdad paga

> [!important]+ De un bug único a toda la superficie del programa
> El caso de mayor retorno no es lanzar templates ajenos, es escribir el tuyo. Encuentras **un** bug a mano —un endpoint, una cabecera reveladora, un parámetro inyectable—, escribes el template que lo detecta y lo lanzas contra **todos** los hosts del programa. <mark style="background: #FF5582A6;">Un hallazgo puntual se convierte en una serie</mark>.
>
> Para que funcione, el template tiene que ser **específico**: con los `OR` por defecto, un template laxo te devuelve cien hosts de los que ninguno es vulnerable, y ese informe quema el programa. `matchers-condition: and` más un `negative` para la página de error es el mínimo.

> [!warning]+ `nuclei` es ruidoso por diseño
> Lanza muchas peticiones con un `User-Agent` reconocible que los WAF tienen fichado y los SOC registran. Tres consecuencias:
> - Controla el ritmo (`-rl`, `-c`) o te ganarás el baneo — ver [[27 - Evasión en recon y fuzzing]].
> - <mark style="background: #FFB86CA6;">Verifica a mano antes de reportar</mark>, por todo lo dicho sobre los `OR`. La [[22 - Validación de hallazgos|validación]] no es opcional.
> - Un barrido masivo no es sigiloso. Si el encargo exige discreción, dirige plantillas concretas en lugar de barrer categorías enteras.

> [!info]+ Fuentes
> - [nuclei](https://github.com/projectdiscovery/nuclei) y [nuclei-templates](https://github.com/projectdiscovery/nuclei-templates) — versiones y fechas vía la API de GitHub, consultada el 2026-12-15
> - [Matchers](https://docs.projectdiscovery.io/templates/reference/matchers) (los 7 tipos, `matchers-condition`, `condition`, `part`, `negative`, `global-matchers`) y [Extractors](https://docs.projectdiscovery.io/templates/reference/extractors) (los 5 tipos, `internal`)

Escanear a escala dispara defensas. Cómo recon y fuzzing esquivan WAFs, rate limits y baneos: [[27 - Evasión en recon y fuzzing]].
