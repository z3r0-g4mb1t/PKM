---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
  - Tipo/Arsenal
Descripción: "Qué hace cada fuzzer que los demás no hacen: recursión por defecto, Simhash contra soft-404, colección dinámica de wordlist y auto-tune"
Fecha de actualización: 2026-12-15
Nota previa: "[[15 - Introducción al web fuzzing]]"
Nota siguiente: "[[17 - Fuzzing de directorios y archivos]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Todas las herramientas de *content discovery* envían peticiones y leen respuestas. <mark style="background: #ADCCFFA6;">Lo que las diferencia es qué hacen con el [[15 - Introducción al web fuzzing|problema del oráculo]] y con la recursión</mark>, y eso sí decide cuál usar en cada objetivo.

# La diferencia que importa: recursión

| | `ffuf` | `feroxbuster` |
| - | - | - |
| Recursión | **Desactivada** por defecto (`-recursion`) | **Activada** por defecto (`-n` para apagarla) |
| Requisito | La URL (`-u`) **debe terminar** en `FUZZ` | Ninguno |
| Profundidad | `-recursion-depth` (por defecto `0`) | `-d/--depth`, por defecto **4**; `0` = infinita |
| Estrategia | `default` (basada en **redirecciones**) o `greedy` (recurre en **todos** los aciertos) | Basada en descubrimiento; además extrae enlaces del cuerpo (`--dont-extract-links` lo apaga) |

<mark style="background: #FF5582A6;">El matiz de `-recursion-strategy default` es el que pilla a todo el mundo</mark>: `ffuf` por defecto solo recurre donde ve una **redirección**, así que un directorio que devuelve `200` con listado no genera recursión. Si quieres que baje por todo lo que encuentre, hace falta `-recursion-strategy greedy` explícitamente.

```shell-session
# ffuf recursivo de verdad
$ ffuf -u "https://target/FUZZ" -w raft-medium-directories.txt \
       -recursion -recursion-depth 2 -recursion-strategy greedy -ac

# feroxbuster: lo mismo es el comportamiento por defecto
$ feroxbuster -u https://target -w raft-medium-directories.txt -d 2
```

# Lo que solo tiene `feroxbuster`

Tres funciones que no existen en `ffuf` y que resuelven problemas reales del bloque anterior.

**`--filter-similar-to` — el antídoto del soft-404 variable.** Le pasas una URL que sabes que no existe, descarga esa página y filtra todo lo que se le parezca. El detalle técnico importa: la documentación dice que *"Version 2.8.0 updated the underlying algorithm from SSDeep to Simhash"*, hashea el cuerpo con **Simhash** y considera coincidencia *"a hamming distance <= 3"*.

```shell-session
$ feroxbuster -u https://target -w lista.txt \
    --filter-similar-to https://target/zzz-no-existe-zzz
```

<mark style="background: #FFB86CA6;">Esto es lo que resuelve el caso que derrota a la autocalibración de `ffuf`</mark>: una página de error con *timestamp* o token cambia de tamaño en cada respuesta, así que ningún filtro exacto la caza, pero su Simhash apenas se mueve. Es la razón principal para tener `feroxbuster` instalado aunque `ffuf` sea tu herramienta base.

**Colección dinámica — la *wordlist* crece sola.**

| Flag | Qué hace, según la documentación |
| - | - |
| `-g, --collect-words` | *"each valid response's html is parsed, and words considered **important** are added to the wordlist"*. La importancia la decide *"a Natural Language Processing model"* |
| `-E, --collect-extensions` | *"Automatically discover extensions and add them to `--extensions`"*. Toda URL encontrada con extensión la añade para las siguientes peticiones |
| `-B, --collect-backups` | Por cada fichero encontrado, pide variantes de copia de seguridad. Extensiones por defecto: `~`, `.bak`, `.bak2`, `.old`, `.1` |

<mark style="background: #8000E1A6;">`--collect-words` es [[30 - Wordlists a medida|la wordlist a medida]] hecha en caliente</mark>: en vez de generar la lista del objetivo antes de empezar, la construye mientras escanea. Y `--collect-extensions` es lo que evita la pasada manual de "ahora todo otra vez con `-e .php`": si el sitio es PHP, lo descubre solo en el primer acierto.

> [!warning]+ Discrepancia en la documentación de `--collect-backups`
> La referencia de línea de comandos da como extensiones por defecto `~, .bak, .bak2, .old, .1`, pero la página de ejemplos lista **esas cinco más `.swp`** (y su salida de ejemplo incluye un `.index.php.swp`). <mark style="background: #FFB8EBA6;">Las dos páginas se contradicen</mark>, así que si `.swp` te importa —y en un objetivo con editores dejados a medias, importa— pásalo explícito: `--collect-backups .bak .old .swp .save`.

**`--auto-tune` y `--auto-bail` — convivir con el rate limiting.** No son "ir más despacio": tienen criterios concretos, y conocerlos sirve para saber por qué se dispararon.

```text
Ambas políticas se aplican solo tras ≥50 peticiones (o el número de hilos, si es mayor).
Disparadores, por directorio escaneado:
  · errores generales (timeouts, etc.) por encima de la mitad de los hilos, mínimo 25
  · el 90 % de las respuestas son 403
  · el 30 % de las respuestas son 429
--auto-tune: impone un límite de ritmo al escaneo de ESE directorio y lo reajusta cada
             (timeout / 2) segundos; tras tres subidas consecutivas sin errores, lo retira.
--auto-bail: aborta el escaneo de ese directorio.
```

<mark style="background: #FF5582A6;">El disparador del 90 % de `403` es el más útil de leer al revés</mark>: si `feroxbuster` frena por eso, el objetivo está devolviendo `403` a casi todo, y el trabajo deja de ser fuzzing y pasa a ser [[31 - Bypass de 403 y 401|bypass de 403]].

# Lo que solo tiene `ffuf`

**Posición libre del marcador.** El resto de herramientas fuzzean la ruta; `ffuf` pone `FUZZ` donde quieras:

```shell-session
$ ffuf -u "https://target/FUZZ" -w rutas.txt                        # ruta
$ ffuf -u "https://target/?FUZZ=1" -w params.txt                    # nombre de parámetro
$ ffuf -u "https://target/" -H "Host: FUZZ.target" -w subs.txt      # vhost
$ ffuf -u "https://target/api/v1/users/FUZZ" -w ids.txt             # segmento de ruta
$ ffuf -request peticion.txt -request-proto https -w lista.txt      # petición exportada de Burp
```

**Modos multi-lista**, con `-w lista:PALABRA` para nombrar cada posición y `-mode` para combinarlas (por defecto `clusterbomb`):

| Modo | Combinación | Peticiones con listas de 100 y 50 |
| - | - | - |
| `clusterbomb` | Producto cartesiano: todas con todas | 5.000 |
| `pitchfork` | En paralelo, *"in lockstep"*: 1.ª con 1.ª, 2.ª con 2.ª | 100 (se para en la más corta) |
| `sniper` | Una lista, una posición `§` cada vez, como trabajos en cola | 100 × nº de posiciones |

<mark style="background: #FFB8EBA6;">`pitchfork` es el modo para pares ya emparejados</mark> (usuario+contraseña de una filtración, endpoint+método), y usar `clusterbomb` ahí multiplica las peticiones por nada.

**Matchers y filtros completos.** Los dos conjuntos son simétricos y se combinan con `-mmode`/`-fmode` (`or` por defecto):

| Criterio | Matcher | Filtro |
| - | - | - |
| Código de estado | `-mc` | `-fc` |
| Tamaño | `-ms` | `-fs` |
| Palabras | `-mw` | `-fw` |
| Líneas | `-ml` | `-fl` |
| Expresión regular | `-mr` | `-fr` |
| Tiempo al primer byte | `-mt` | `-ft` |

> [!important]+ El `-mc` por defecto no es el que dice la wiki
> El README de `ffuf` da como valor por defecto `200-299,301,302,307,401,403,405,500`. <mark style="background: #FF5582A6;">La wiki del mismo proyecto dice otra cosa</mark> (`200,204,301,302,307,401,403,405,500`), que es la lista antigua y la que se repite en las guías. Gana el README, que es la ayuda del binario.
>
> La diferencia es práctica: el rango `200-299` incluye `204`, `206` y compañía, mientras que la lista vieja solo tenía `200` y `204`. Si has aprendido que `ffuf` "solo casa 200 y 204", en una versión actual vas a ver resultados que no esperabas — y no es un fallo.
>
> Un apunte más: la ayuda incrustada en el propio README se identifica como **v2.1.0** mientras que la última versión publicada es la **v2.3.0**. No des por bueno un valor por defecto sin contrastarlo con `ffuf -h` del binario que tengas instalado.

# Tabla de decisión

| Situación | Herramienta | Por qué |
| - | - | - |
| Pasada general de directorios | `feroxbuster` | Recursión y extracción de enlaces por defecto |
| Soft-404 de tamaño variable | `feroxbuster --filter-similar-to` | Simhash, no filtro exacto |
| Fuzzear algo que no sea la ruta | `ffuf` | Marcador en cualquier posición |
| Dos listas emparejadas | `ffuf -mode pitchfork` | Sin producto cartesiano |
| Reproducir una petición compleja de Burp | `ffuf -request` | Conserva cabeceras y cuerpo |
| Enumerar buckets S3/GCS o DNS | `gobuster` | Modos `s3`, `gcs`, `dns`, `tftp` |
| Fuzzing con lógica propia por respuesta | Turbo Intruder / script | Ninguna de las anteriores decide con código |

# Estado real del arsenal de descubrimiento de parámetros

Aquí hay que ser exacto, porque la recomendación habitual ("usa `x8` o `arjun` en vez del obsoleto `wfuzz`") ha envejecido:

| Herramienta | Última versión | Última actividad | Método de detección |
| - | - | - | - |
| `x8` | v4.3.0 (mayo 2023) | commit de **sep. 2024** | *"line-by-line comparison of pages, comparison of response codes, and reflections"*; `--learn-requests` por defecto **9** |
| `arjun` | 2.2.7 (nov. 2024) | commit de **feb. 2025** | Parte el diccionario en **25 bloques**, envía cada bloque en una petición y subdivide en dos los que cambian la respuesta, recursivamente |
| `wfuzz` / `wenum` | — | Sin mantenimiento | Legacy |

<mark style="background: #FFB86CA6;">Las dos vivas llevan entre uno y dos años sin commits</mark>, así que siguen siendo las mejores pero no son "proyectos activos". Merece la pena entender su algoritmo para reproducirlo con `ffuf` cuando fallen: el de `arjun` es búsqueda binaria sobre bloques, y se replica con una lista partida y `-mode pitchfork`.

Un detalle de precisión sobre `arjun`: su README dice que el diccionario tiene **25.890** nombres de parámetro y su wiki dice **25.980**. No son el mismo número, y es el tipo de dato que no conviene citar en un informe sin contarlo.

> [!info]+ Referencia profunda de ffuf
> Esta nota compara herramientas. La referencia exhaustiva de `ffuf` —todos los flags, rendimiento, proxies, evasión— vive en su sub-tema de Tools: [[00 - Introducción a ffuf|ffuf · referencia completa]] y [[05 - Matching y filtrado de resultados|matching y filtrado]].

> [!info]+ Fuentes
> - [ffuf — README](https://github.com/ffuf/ffuf) (matchers, filtros, `-mc` por defecto, modos, recursión) y [wiki](https://github.com/ffuf/ffuf/wiki) (la discrepancia del `-mc`)
> - [feroxbuster — Command line](https://epi052.github.io/feroxbuster-docs/configuration/command-line/), [Filter similar](https://epi052.github.io/feroxbuster-docs/examples/filter-similar/) (Simhash, distancia de Hamming ≤ 3), [Dynamic collections](https://epi052.github.io/feroxbuster-docs/examples/dynamic-collections/), [Auto-tune](https://epi052.github.io/feroxbuster-docs/examples/auto-tune/) (criterios de disparo)
> - [gobuster](https://github.com/OJ/gobuster) (modos `dir`, `dns`, `vhost`, `s3`, `gcs`, `tftp`, `fuzz`) · [x8](https://github.com/Sh1Yo/x8) · [Arjun](https://github.com/s0md3v/Arjun) y su [wiki de funcionamiento](https://github.com/s0md3v/Arjun/wiki/How-Arjun-works%3F)

Con la herramienta elegida y la línea base tomada, la primera técnica: [[17 - Fuzzing de directorios y archivos]].
