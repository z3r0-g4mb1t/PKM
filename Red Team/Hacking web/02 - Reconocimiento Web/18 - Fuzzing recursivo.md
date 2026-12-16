---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "Por qué ffuf no recurre en un directorio que devuelve 200 y feroxbuster sí, y cómo acotar una explosión combinatoria que multiplica por cada acierto"
Fecha de actualización: 2026-12-15
Nota previa: "[[17 - Fuzzing de directorios y archivos]]"
Nota siguiente: "[[19 - Fuzzing de parámetros y valores]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

El [[17 - Fuzzing de directorios y archivos|fuzzing de un nivel]] encuentra `/admin`. <mark style="background: #ADCCFFA6;">El recursivo convierte cada acierto en un nuevo objetivo</mark> y baja solo: `/admin/FUZZ`, luego `/admin/panel/FUZZ`, y así hasta el límite que fijes.

Suena a "poner un flag", y es donde más tiempo se pierde por dos motivos que nadie explica: **`ffuf` no recurre donde crees** y **el coste crece de forma multiplicativa**.

# El motivo por el que `ffuf -recursion` parece no funcionar

```text
-recursion-strategy    "default" for a redirect based, and "greedy" to recurse on
                       all matches (default: default)
```

<mark style="background: #FF5582A6;">La estrategia por defecto solo encola trabajo cuando ve una **redirección**</mark>. Es lo que pasa con un `301 → /admin/`, el caso típico de Apache con `DirectorySlash`. Pero un directorio que responde `200` directamente —un router de framework, un Nginx con `index` configurado, una SPA— **no genera recursión** con la configuración por defecto, aunque aparezca en la lista de resultados.

El síntoma es inconfundible: `ffuf` encuentra diez directorios y el contador de trabajos se queda en `Job [1/1]`.

```shell-session
# Lo que casi todo el mundo escribe (y recurre poco o nada)
$ ffuf -u https://target/FUZZ -w raft-medium-directories.txt -recursion

# Lo que de verdad baja por todo lo que encuentra
$ ffuf -u https://target/FUZZ -w raft-medium-directories.txt \
       -recursion -recursion-strategy greedy -recursion-depth 2 -ac -acs advanced
```

Dos requisitos más del README que conviene no olvidar: *"Only FUZZ keyword is supported, and URL (-u) has to end in it"*. <mark style="background: #FFB8EBA6;">Si la URL no termina en `FUZZ`, el flag se ignora sin avisar</mark>; y si usas una palabra clave propia (`-w lista:DIR`), la recursión no funciona.

| | `ffuf` | `feroxbuster` |
| - | - | - |
| Recursión | Opt-in (`-recursion`) | **Activa por defecto** (`-n` la apaga) |
| Disparador | Redirección (`default`) o cualquier acierto (`greedy`) | Descubrimiento; además extrae enlaces del cuerpo |
| Profundidad | `-recursion-depth`, por defecto `0` | `-d/--depth`, por defecto **4**; `0` = infinita |
| URL | Debe terminar en `FUZZ` | Sin requisito |

Para mapear una estructura completa, `feroxbuster` es la opción cómoda: recurre, extrae enlaces y filtra comodines sin configurar nada.

```shell-session
$ feroxbuster -u https://target -w raft-medium-directories.txt -d 3 \
    --filter-similar-to https://target/zzz-no-existe-zzz -E -B
```

# La explosión, con números

La cuenta no es lineal y conviene hacerla **antes** de lanzar, no durante:

```text
peticiones ≈ |lista| × (1 + d₁ + d₁·d₂ + …)

donde dₙ = directorios encontrados en el nivel n
```

Con `directory-list-2.3-medium.txt` (≈220.000 entradas) y 8 directorios por nivel:

| Profundidad | Peticiones | A 200 req/s |
| - | - | - |
| 1 (sin recursión) | 220.000 | ~18 min |
| 2 | 1,98 M | ~2,7 h |
| 3 | 16 M | ~22 h |
| 4 | 127 M | ~7 días |

<mark style="background: #FFB86CA6;">La profundidad 3 con una lista grande ya no es un escaneo, es una campaña</mark>. Y con un comodín sin filtrar —donde cada palabra parece un directorio válido— el crecimiento es con `dₙ = |lista|`, es decir, no termina nunca.

> [!danger]+ La recursión sin filtro de comodín es un DoS accidental
> Si el servidor devuelve `200` a cualquier ruta y la estrategia es `greedy`, **cada palabra de la lista se encola como un directorio nuevo**. 220.000 trabajos de 220.000 peticiones cada uno. <mark style="background: #FF5582A6;">Eso tumba objetivos pequeños y te saca del programa</mark>.
>
> Regla innegociable: la línea base y el filtro **van antes** que `-recursion`. Nunca al revés.

# La estrategia que funciona en objetivos reales

El error de base es usar la misma lista en todos los niveles. Los nombres de primer nivel (`admin`, `api`, `static`, `backup`) no son los de tercer nivel.

```text
Nivel 0 — lista ancha, sin recursión:   raft-medium-directories.txt (≈30k)
          → sale el mapa: /admin, /api, /static, /uploads
Nivel 1+ — lista estrecha y dirigida sobre cada acierto:
          /admin  → wordlists de paneles y de su tecnología
          /api    → nombres de recurso y versiones (v1, v2, graphql, swagger)
          /static → extensiones y nombres de build (.map, .bak, bundle)
          + los nombres propios extraídos del JS y del HTML del propio objetivo
```

<mark style="background: #8000E1A6;">Dos pasadas dirigidas encuentran más que una recursiva ciega, y en una fracción del tiempo</mark>. Es el mismo principio de [[30 - Wordlists a medida]]: la lista del objetivo bate a la lista genérica, y en el nivel 2 en adelante la diferencia es brutal porque los nombres dejan de ser convencionales y pasan a ser del proyecto.

`feroxbuster` automatiza justo esa realimentación: `--collect-words` *"each valid response's html is parsed, and words considered important are added to the wordlist"*, y `--collect-extensions` añade al vuelo las extensiones que va viendo.

# Controles de ritmo

| Flag | Herramienta | Para qué |
| - | - | - |
| `-rate N` | `ffuf` | Peticiones por segundo. En un objetivo de producción, el primer flag que se pone |
| `-timeout N` | `ffuf` | Evita colgarse en hosts lentos; sin esto la recursión se atasca |
| `--auto-tune` | `feroxbuster` | Baja el ritmo solo al detectar errores; se reajusta cada `timeout/2` s |
| `--auto-bail` | `feroxbuster` | Aborta el escaneo de ese directorio |
| `--dont-scan` | `feroxbuster` | Excluye rutas de la recursión (un `/static/` enorme, un CDN) |

Los disparadores de `--auto-tune`/`--auto-bail` están documentados y vale la pena saberlos porque son un **diagnóstico**: se aplican tras al menos 50 peticiones, y saltan si los errores superan la mitad de los hilos (mínimo 25), si el **90 % de las respuestas son `403`** o si el **30 % son `429`**.

<mark style="background: #FFB8EBA6;">Si frena por el 90 % de `403`, el problema ya no es el fuzzing</mark>: el objetivo está denegando casi todo y el trabajo pasa a ser [[31 - Bypass de 403 y 401|bypass de 403]]. Si frena por los `429`, es rate limiting y toca bajar `-rate` o repartir el origen.

> [!info]+ Fuentes
> - [ffuf — README](https://github.com/ffuf/ffuf) (`-recursion`, `-recursion-depth`, `-recursion-strategy` y el requisito de que la URL termine en `FUZZ`)
> - [feroxbuster — Command line](https://epi052.github.io/feroxbuster-docs/configuration/command-line/) (`-d` por defecto 4, `-n`, `--dont-extract-links`), [Dynamic collections](https://epi052.github.io/feroxbuster-docs/examples/dynamic-collections/) y [Auto-tune](https://epi052.github.io/feroxbuster-docs/examples/auto-tune/) (criterios de disparo)

Hasta aquí se ha fuzzeado la **ruta**. La siguiente posición es lo que la aplicación procesa por debajo: [[19 - Fuzzing de parámetros y valores]].
