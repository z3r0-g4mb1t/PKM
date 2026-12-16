---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Las tres opciones que no tiene sqlmap: --fetch-using para cambiar el operador de extracción, --safe-chars para el encoding y --confirm para revalidar"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Introducción a Ghauri]]"
Nota siguiente: "[[02 - Ghauri frente a SQLMap - criterio de elección]]"
Area: "[[Ghauri.base|Ghauri]]"
---

Las opciones que ghauri comparte con sqlmap funcionan igual y no merecen nota aparte. <mark style="background: #ADCCFFA6;">Lo que justifica tenerlo instalado son tres opciones propias y un algoritmo de extracción distinto</mark>, y son justo las que resuelven los casos en los que sqlmap se queda a medias.

# El algoritmo: dos estrategias de búsqueda

Toda extracción a ciegas es una búsqueda sobre el espacio de caracteres: preguntas `¿el código del carácter N es mayor que X?` y vas acotando. <mark style="background: #FFB8EBA6;">El operador que uses para preguntar es una decisión de diseño, y es también una superficie de filtrado</mark>.

Ghauri implementa dos modos, visibles en su código (`ghauri/core/extract.py`):

| Modo | Operador | Forma de la condición |
| - | - | - |
| `binary_search` (por defecto) | `>` | `ORD(MID(<consulta>,1,1))>64` |
| `between_based_search` | `BETWEEN` | `ORD(MID(<consulta>,1,1)) BETWEEN 65 AND 90` |

Y se eligen con:

```shell-session
$ ghauri -r req.txt --fetch-using=between --batch
$ ghauri -r req.txt --fetch-using=in --batch
```

> [!important]+
> Esto resuelve un problema muy concreto y muy real: <mark style="background: #FF5582A6;">hay filtros y WAFs que bloquean `>` y `<` pero no `BETWEEN`</mark>, porque las reglas se escriben contra los operadores de comparación obvios. En sqlmap, el equivalente es el tamper `between` — con la diferencia de que allí es una transformación aplicada *a posteriori* sobre el payload generado, mientras que aquí es el algoritmo de extracción el que trabaja nativamente con `BETWEEN`, sin reescrituras que puedan romper el payload.
>
> Cuando una inyección boolean confirmada a mano no extrae nada con sqlmap y los tampers de operadores no ayudan, `--fetch-using=between` es el primer intento con ghauri. Es un cambio de una sola palabra que a veces desbloquea una extracción entera.

# `--safe-chars`: el encoding que rompe el payload

```shell-session
$ ghauri -r req.txt --safe-chars="[]" --batch
$ ghauri -r req.txt --safe-chars="[]{}" --skip-urlencode --batch
```

Por defecto, las herramientas URL-codifican el payload. Hay backends que **decodifican dos veces**, o frameworks que tratan `[` y `]` como sintaxis estructural de parámetros (`filtro[campo]=valor` en PHP, Rails o Express), y entonces codificarlos cambia el significado de la petición en lugar de transportarlo.

<mark style="background: #8000E1A6;">`--safe-chars` permite excluir caracteres concretos del encoding sin desactivarlo del todo</mark>, que es lo que haría `--skip-urlencode`. Es más fino, y es exactamente lo que hace falta en APIs que usan notación de corchetes:

```http
POST /api/search HTTP/1.1
Content-Type: application/x-www-form-urlencoded

filters[name]=test&filters[status]=active
```

Aquí el punto de inyección es el **valor**, pero los corchetes del nombre del parámetro deben llegar literales. Con el encoding completo, el backend ve un parámetro llamado `filters%5Bname%5D` y la petición deja de tener sentido.

# `--confirm`: revalidar antes de extraer

```shell-session
$ ghauri -r req.txt --confirm --batch
```

Revalida cada payload inyectado antes de darlo por bueno. Es el equivalente conceptual de [[12 - OPSEC, verificación y falsos positivos|`--proof` de sqlmap]], aunque mucho más simple: no produce un informe, solo reduce los falsos positivos de la fase de detección.

<mark style="background: #FFB86CA6;">Cuesta peticiones y merece la pena siempre que la respuesta no sea perfectamente estable</mark>. En un objetivo con contenido dinámico, lanzar sin `--confirm` es cómo se acaba volcando basura durante media hora.

# El flujo completo

```shell-session
# 1. Detección acotada, con el contexto que ya conoces de la confirmación manual
$ ghauri -r req.txt -p id --dbms=MySQL --prefix="'" --suffix="-- -" --confirm --batch

# 2. Reconocimiento
$ ghauri -r req.txt -p id --banner --current-db --current-user --batch

# 3. Estructura
$ ghauri -r req.txt -p id --dbs --batch
$ ghauri -r req.txt -p id -D shopdb --tables --batch
$ ghauri -r req.txt -p id -D shopdb -T users --columns --batch

# 4. Volcado acotado
$ ghauri -r req.txt -p id -D shopdb -T users -C email,password --start=1 --stop=3 --dump --batch
```

Pasarle `--dbms`, `--prefix` y `--suffix` desde el principio no es opcional si ya tienes esa información: <mark style="background: #ADCCFFA6;">ghauri tiene un espacio de detección mucho más pequeño que sqlmap</mark> (`--level` solo llega a 3), así que darle el contexto resuelto es la diferencia entre que encuentre la inyección o no.

# Anclaje del oráculo y rendimiento

Comparte con sqlmap el juego completo de anclaje, y por los mismos motivos:

| Opción | Cuándo |
| - | - |
| `--string="Welcome"` / `--not-string="error"` | Hay una cadena discriminante estable |
| `--code=200` | La señal es el código HTTP |
| `--text-only` | Hay mucho `<script>`/`<style>` que ensucia la comparación |
| `--technique=T --time-sec=3` | Forzar time-based y ajustar el retardo |
| `--threads=N` | Paralelizar (por defecto **1**) |
| `--delay` / `--retries` / `--timeout` | Ritmo y tolerancia a fallos |
| `--ignore-code=401` | No abortar por un código concreto |

> [!warning]+
> La advertencia de la paralelización es idéntica a la de sqlmap y hay que repetirla: <mark style="background: #FF5582A6;">en time-based, `--threads` por encima de 1 corrompe las mediciones</mark>. En boolean la ganancia es casi lineal; en temporal, cada petición concurrente añade ruido a la única señal que tienes. Si necesitas paralelizar un time-based, antes hay que comprobar que el servidor no encola las peticiones ([[07 - Diseño del oráculo temporal|test de paralelización]]).

# Dónde encaja en el arsenal

```mermaid
flowchart TD
    A[Blind confirmada a mano] --> B[sqlmap acotado<br/>-p / --test-filter / --technique]
    B --> C{¿Extrae bien?}
    C -- Sí --> D[Volcar lo mínimo]
    C -- No: falsos positivos<br/>o datos corruptos --> E[ghauri --confirm]
    C -- No: filtro de operadores --> F["ghauri --fetch-using=between"]
    C -- No: encoding rompe la petición --> G["ghauri --safe-chars"]
    E --> H{¿Funciona?}
    F --> H
    G --> H
    H -- No --> I[Oráculo propio en Python]
```

Lo que **no** hay que hacer es empezar por ghauri: tiene menos cobertura de contextos, menos motores y ninguna evasión por tampers. Es el segundo intento, con un criterio concreto para cada una de sus tres opciones propias.

El criterio completo de elección entre las dos, con los casos de uso detallados, está en [[02 - Ghauri frente a SQLMap - criterio de elección]].

> [!info]+ Fuentes
> - Estrategias de búsqueda `binary_search` / `between_based_search` y su selección por `--fetch-using`: `ghauri/core/extract.py`. Textos de ayuda de `--safe-chars`, `--confirm`, `--level` y `--technique`: `ghauri/scripts/ghauri.py`. Repositorio [r0oth3x49/ghauri](https://github.com/r0oth3x49/ghauri) `1.4.3`, consultado 2026-12-14.
