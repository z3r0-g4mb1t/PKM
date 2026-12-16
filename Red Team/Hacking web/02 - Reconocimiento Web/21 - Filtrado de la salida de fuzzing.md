---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "Match, filter y autocalibración: las seis dimensiones de una respuesta HTTP sobre las que se decide, y qué hace cada flag de verdad"
Fecha de actualización: 2026-12-15
Nota previa: "[[20 - Fuzzing de vhosts y subdominios]]"
Nota siguiente: "[[22 - Validación de hallazgos]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Filtrar no es cosmética: es la operación que convierte 440.000 respuestas en una lista de diez. <mark style="background: #ADCCFFA6;">Todo el filtrado se reduce a dos operaciones opuestas sobre seis dimensiones de la respuesta</mark>, y una vez lo ves así deja de haber flags que memorizar.

# El modelo

- **Match** (`-m*`) es una lista blanca: muestra **solo** lo que cumple el criterio.
- **Filter** (`-f*`) es una lista negra: oculta lo que lo cumple.

Las dimensiones son las mismas para las dos, y en `ffuf` los dos conjuntos son simétricos:

| Dimensión | Match | Filter | Cuándo es la buena |
| - | - | - | - |
| Código de estado | `-mc` | `-fc` | Primera pasada, siempre |
| Tamaño en bytes | `-ms` | `-fs` | Soft-404 **de tamaño fijo** |
| Nº de palabras | `-mw` | `-fw` | El tamaño varía pero el texto no (p. ej. cambia un ID numérico) |
| Nº de líneas | `-ml` | `-fl` | Igual que palabras, grano más grueso |
| Regex del cuerpo | `-mr` | `-fr` | Soft-404 **de tamaño variable** — la única que funciona ahí |
| Tiempo al primer byte | `-mt` | `-ft` | Endpoints que procesan de más: inyección ciega, timeouts |

Se combinan con `-mmode` y `-fmode`, que aceptan `and` u `or` (**`or` por defecto**). Eso importa: con dos filtros y el modo por defecto, basta que se cumpla **uno** para descartar la respuesta.

```shell-session
# Solo 200, descartando el soft-404 de 427 palabras, y nada por debajo de 500 bytes
$ ffuf -u https://target/FUZZ -w lista.txt -mc 200 -fw 427 -ms 500-999999

# Soft-404 de tamaño variable: filtra por una cadena fija del cuerpo de error
$ ffuf -u https://target/FUZZ -w lista.txt -fr 'No se ha encontrado la página'

# Dos condiciones que deben cumplirse AMBAS para descartar
$ ffuf -u https://target/FUZZ -w lista.txt -fc 404 -fs 1234 -fmode and
```

<mark style="background: #FF5582A6;">La fila de regex es la que más se infravalora</mark>: cuando la página de error lleva un *timestamp*, un token CSRF o un identificador de petición, el tamaño baila en cada respuesta y **ningún filtro numérico sirve**. Una cadena fija del cuerpo (`-fr`) es la única salida, y la alternativa es el filtro por similitud de `feroxbuster`.

# El `-mc` por defecto, con el valor correcto

`ffuf` filtra aunque no se lo pidas. El valor por defecto, según el README del proyecto:

```text
-mc    Match HTTP status codes, or "all" for everything.
       (default: 200-299,301,302,307,401,403,405,500)
```

> [!warning]+ Dos fuentes del mismo proyecto dan valores distintos
> La wiki de `ffuf` sigue publicando la lista antigua (`200,204,301,302,307,401,403,405,500`), que es la que se repite en guías y apuntes. <mark style="background: #FF5582A6;">Gana el README, que es la ayuda del binario</mark>, y la diferencia es real: `200-299` es un **rango** e incluye `206`, `207`, `226`… mientras que la lista vieja solo tenía `200` y `204`.
>
> Además, la ayuda incrustada en el README se identifica como **v2.1.0** cuando la última versión publicada es la **v2.3.0**. Regla práctica: el valor por defecto se consulta con `ffuf -h` del binario instalado, no en una guía.

Con `-mc all` la salida se inunda de `404`, y solo tiene sentido para una cosa: **medir el ruido** antes de decidir el filtro.

# Autocalibración: qué hace cada flag de verdad

Es la función que resuelve el soft-404 sin calcular nada a mano, y la que peor se documenta de segunda mano.

| Flag | Qué hace, según el README | Nota |
| - | - | - |
| `-ac` | *"Automatically calibrate filtering options"* | Por defecto `false` |
| `-acc` | *"Custom auto-calibration string. Can be used multiple times. Implies `-ac`"* | Tú pones las sondas |
| `-acs` | *"Custom auto-calibration strategies. Can be used multiple times. Implies `-ac`"* | `basic` o `advanced` |
| `-ach` | *"Per host autocalibration"* | Por defecto `false` |
| `-ack` | *"Autocalibration keyword"* | Por defecto `FUZZ` |

> [!important]+ Corrección: `-ach` no tiene nada que ver con las cabeceras
> Circula —y estaba en una versión anterior de esta nota— que `-ach` calibra "usando también las cabeceras de la respuesta falsa". <mark style="background: #FF5582A6;">Es falso</mark>. La ayuda del binario dice *"Per host autocalibration"*: calibra **cada host por separado**, y sirve cuando escaneas varios hosts en una misma ejecución (con `FUZZ` en el dominio o con una lista de URLs), porque cada uno tiene su propia página de error.
>
> El flag que falta en casi todas las guías es `-acs`, el de **estrategias**. `ffuf` trae dos, guardadas como JSON en `$XDG_CONFIG_HOME/ffuf/autocalibration/`:
> - **`basic`** (la que se usa si no dices nada): cadenas aleatorias, un `admin` inventado y un `.htaccess` falso.
> - **`advanced`**: todo lo anterior **más rutas de directorio** falsas.
>
> La diferencia no es menor: Apache e IIS tratan distinto un fichero inexistente y un directorio inexistente, así que con `basic` la calibración puede quedarse con el filtro de una sola de las dos clases. <mark style="background: #8000E1A6;">En un objetivo real, `-acs advanced` es el valor sensato por defecto</mark>, y se pueden encadenar varias estrategias repitiendo el flag.

## Cómo decide, por dentro

1. Lanza sondas a rutas que casi con seguridad no existen.
2. Compara las respuestas en este orden: **tamaño → palabras → líneas**.
3. *"The first attribute that is identical across the probes becomes an automatic filter"*.
4. Si nada coincide entre las sondas, informa de que **no pudo calibrar** y sigue **sin filtro**.

Y el límite que cuesta hallazgos: la calibración *"only applies to responses your matchers would have accepted anyway"*. <mark style="background: #FFB8EBA6;">Si el servidor contesta a lo inexistente con un código que tu `-mc` no incluye, esas respuestas ni entran en el cálculo</mark>.

```shell-session
$ ffuf -u https://target/FUZZ -w lista.txt -ac -acs advanced
$ ffuf -u https://target/ -H "Host: FUZZ.target.htb" -w subs.txt -ac   # vhosts
```

# Equivalentes en las otras herramientas

| Dimensión | `gobuster` | `feroxbuster` |
| - | - | - |
| Mostrar códigos | `-s 200,301` (solo `dir`) | `-s 200,301` |
| Ocultar códigos | `-b 404` (solo `dir`) | `-C 404,500` |
| Tamaño | `--exclude-length 0,404` | `-S 1024` |
| Palabras | — | `-W 0-10` |
| Líneas | — | `-N 50-` |
| Regex / texto | — | `-X "Access Denied"` |
| Similitud difusa | — | `--filter-similar-to <url>` |
| Wildcard automático | — | Activo por defecto (`-D` lo desactiva) |

Las dos últimas filas son la razón de tener `feroxbuster` a mano. <mark style="background: #FFB86CA6;">`--filter-similar-to` hashea el cuerpo con **Simhash** y descarta lo que quede a *"a hamming distance <= 3"*</mark> de la página de referencia — que es precisamente el soft-404 variable que derrota a toda la columna numérica de `ffuf`. El cambio de algoritmo está fechado: *"Version 2.8.0 updated the underlying algorithm from SSDeep to Simhash"*.

Y el `-D, --dont-filter` ("Don't auto-filter wildcard responses") revela por implicación que el filtrado de respuestas comodín está **activo por defecto** en `feroxbuster`. El mecanismo concreto no está documentado en sus páginas, así que conviene verificarlo contra la línea base propia y no confiarse.

# El flujo, en orden

```text
1. -mc all sobre 200 palabras  → mide el ruido, no busques nada todavía
2. Mira la distribución        → ¿todos 4242 bytes? ¿todos 427 palabras? ¿varía?
3. Fijo      → -fs / -fw
   Variable  → -fr '<cadena del error>'  o  feroxbuster --filter-similar-to
   Ni idea   → -ac -acs advanced
4. Repite con la lista completa
5. Lo que sobreviva, a validar a mano (nota 22)
```

> [!info]+ Fuentes
> - [ffuf — README](https://github.com/ffuf/ffuf) (matchers, filtros, `-mc` por defecto, `-ach` = per host) y [Autocalibration](https://github.com/ffuf/ffuf/wiki/Autocalibration) (orden de comparación, estrategias, límite de los matchers)
> - [feroxbuster — Command line](https://epi052.github.io/feroxbuster-docs/configuration/command-line/) y [Filter similar](https://epi052.github.io/feroxbuster-docs/examples/filter-similar/) (Simhash, distancia de Hamming ≤ 3)
> - [gobuster](https://github.com/OJ/gobuster)
> - Referencia profunda en Tools: [[05 - Matching y filtrado de resultados]]

Filtrar reduce el ruido; no convierte lo que queda en un hallazgo. Lo que sobrevive hay que probarlo: [[22 - Validación de hallazgos]].
