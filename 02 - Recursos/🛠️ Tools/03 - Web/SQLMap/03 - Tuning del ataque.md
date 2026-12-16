---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Qué controlan de verdad --level y --risk (con los recuentos reales del repositorio), boundaries manuales, anclaje del oráculo y las técnicas timeless y multi-bit"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - SQLMap sobre peticiones HTTP]]"
Nota siguiente: "[[04 - El motor de detección de SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

Todo payload que sqlmap envía se compone de dos piezas: el <mark style="background: #ADCCFFA6;">**vector** (el SQL útil, p. ej. `UNION ALL SELECT NULL,@@version,NULL`) y el **boundary** (el prefijo y sufijo que lo encajan en la consulta vulnerable, p. ej. `'` … `-- -`)</mark>. Afinar el ataque es decidir qué vectores y qué boundaries se prueban, y cómo se interpreta la respuesta. Nada más.

# `--level` y `--risk`: los números reales

La explicación habitual ("level amplía las pruebas") se queda corta. Son **dos filtros independientes sobre el mismo catálogo declarativo** ([[04 - El motor de detección de SQLMap|los XML de payloads]]), y conviene ver el tamaño de cada escalón. Contando los `<test>` y `<boundary>` del repositorio en `1.10.12.28`:

| Valor | `<test>` con ese `<level>` | Acumulado | `<boundary>` con ese `<level>` | Acumulado |
| - | - | - | - | - |
| 1 | 28 | 28 | 5 | 5 |
| 2 | 55 | 83 | 7 | 12 |
| 3 | 87 | 170 | 10 | 22 |
| 4 | 87 | 257 | 13 | 35 |
| 5 | 109 | 366 | 18 | 53 |

<mark style="background: #FFB86CA6;">El coste no es la suma, es el producto</mark>: cada test se prueba con cada boundary compatible. De `--level 1` (28 × 5 compatibles) a `--level 5` (366 × 53) hay dos órdenes de magnitud. Por eso subir el nivel a ciegas no es "probar un poco más": es multiplicar las peticiones, el tiempo y la huella en los logs del cliente.

Por `--risk` el reparto es: **218** tests de riesgo 1, **65** de riesgo 2 y **83** de riesgo 3.

> [!info]+ Fuente
> Recuentos obtenidos sobre `data/xml/payloads/*.xml` y `data/xml/boundaries.xml` del repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) en `VERSION = "1.10.12.28"`, consultado el 2026-12-14. Un `<test>` de `boolean_blind.xml` no declara `<level>` explícito, de ahí que el acumulado llegue a 366 de 367 tests.

## Lo que casi nadie explica: `--level` decide *dónde* se busca

Además de cuántos payloads, el nivel abre **sitios de inyección**. Las condiciones están codificadas en `lib/controller/controller.py`:

| Desde | Sitio que empieza a probarse |
| - | - |
| `--level 1` | Query string, cuerpo (`POST`), URI y puntos marcados con `*` |
| `--level 2` | <mark style="background: #FF5582A6;">Cabecera `Cookie`</mark> |
| `--level 3` | Cabeceras `User-Agent` y `Referer` |
| `--level 5` | Cabecera `Host` |

<mark style="background: #8000E1A6;">Si tu sospecha es una SQLi en una cookie o en el `User-Agent` —típico en tablas de logging y analítica— con el nivel por defecto **nunca** se probará</mark>, por muchas horas que lo dejes corriendo. Es la causa silenciosa de falsos negativos más común. Alternativa quirúrgica, sin subir el nivel global: marcar el punto con `*` (`--cookie="id=1*"`) o nombrarlo con `-p`, que fuerza el sitio sin ampliar el resto.

El orden de prueba también está fijado: primero los puntos personalizados (`(custom) POST`, `(custom) HEADER`), luego URI, luego `POST`, luego `GET`. Si solo quieres uno, `--param-filter=POST` evita gastar peticiones en el resto.

## El riesgo real de `--risk 3`

> [!danger]+
> `--risk 3` habilita los vectores basados en `OR`. Sobre un `SELECT` son inofensivos, pero <mark style="background: #FFB86CA6;">si la consulta vulnerable es un `UPDATE` o un `DELETE`, un `OR 1=1` afecta a **todas las filas de la tabla**</mark>. Hay casos documentados de tablas de usuarios machacadas así en producción. El `OR` hace falta para el bypass de login clásico, pero ahí se usa dirigido (`--technique=B -p password --risk 3`) y sobre un entorno donde sabes qué query hay detrás, nunca en un barrido.

# Boundaries manuales: `--prefix` / `--suffix`

Cuando la consulta tiene una estructura que ningún `<boundary>` del catálogo cubre, se fija a mano. Con el código delante:

```php
$query = "SELECT * FROM products WHERE name LIKE (('" . $_GET['q'] . "%')) ORDER BY id";
```

Hay que cerrar `(('` y comentar el resto:

```shell-session
$ sqlmap -u "http://host/?q=test" --prefix="%'))" --suffix="-- -" --technique=U -v 3
[PAYLOAD] test%')) UNION ALL SELECT NULL,CONCAT(0x71,...),NULL-- -
```

<mark style="background: #ADCCFFA6;">Esto es lo que convierte una SQLi "no detectable" en explotable</mark>: sqlmap prueba 53 boundaries, pero el espacio de contextos posibles es infinito. En cualquier assessment con acceso al código, o cuando un mensaje de error revela el fragmento de consulta, fijar el boundary a mano es el primer movimiento, no el último.

Opciones hermanas que controlan cómo se invalida el valor original (necesario para que el `FALSE` sea realmente falso):

| Opción | Cómo invalida |
| - | - |
| `--invalid-bignum` | Sustituye el valor por un número enorme |
| `--invalid-logical` | Lo sustituye por una operación lógica (`1 AND 0`) |
| `--invalid-string` | Lo sustituye por una cadena aleatoria |

Útiles cuando la aplicación rechaza el valor negativo que sqlmap usa por defecto para la técnica `UNION` (los `<test>` con `<where>2`).

# Anclar el oráculo booleano

Si la respuesta tiene contenido dinámico, la comparación difusa falla. Hay que decirle a sqlmap **qué mirar**:

| Opción | Cuándo |
| - | - |
| `--string="Welcome back"` | Existe una cadena presente **solo** en respuestas verdaderas. La más fiable |
| `--not-string="No results"` | Existe una cadena presente solo en las falsas |
| `--code=200` | La diferencia está en el código HTTP (200 vs 500) |
| `--titles` | La diferencia está en el `<title>` |
| `--text-only` | Hay mucho `<script>`/`<style>`: compara solo texto visible |
| `--regexp="id=\d+"` | La señal es un patrón, no una cadena fija |

<mark style="background: #FF5582A6;">`--string` elimina los falsos positivos de raíz</mark>, porque sustituye una heurística estadística por una comprobación determinista. Cuando sqlmap te lo ofrece en el log (`injectable (with --string="luther")`), guárdalo para las siguientes ejecuciones.

# Afinar `UNION` y las técnicas ciegas

```shell-session
$ sqlmap -r req.txt --union-cols=17 --union-char='a' --union-from=users
$ sqlmap -r req.txt --technique=T --time-sec=2 --threads=1
$ sqlmap -r req.txt --technique=B --threads=10
```

- `--union-cols` fija el número de columnas si ya lo sabes por `ORDER BY`; `--union-char` cambia el relleno cuando `NULL` no encaja con los tipos; `--union-from` añade el `FROM` obligatorio en Oracle (`FROM DUAL`) o en motores que no admiten `SELECT` sin tabla.
- `--time-sec` (por defecto **5**) es el retardo del time-based. Bajarlo acelera pero aumenta los falsos positivos con jitter de red; subirlo es lo correcto en redes inestables.
- `--threads` (por defecto **1**, máximo **10**) paraleliza la extracción. En boolean es una ganancia casi lineal; <mark style="background: #FFB8EBA6;">en time-based la concurrencia corrompe las mediciones</mark> y hay que dejarlo en 1 salvo que hayas comprobado que el servidor no encola. El sufijo `!` (`--threads 20!`) salta el límite de 10 — úsalo solo sabiendo lo que haces.

## Dos técnicas modernas que cambian el cálculo

| Opción | Qué hace |
| - | - |
| `--multi-bit` | Lee **varios bits por petición** aprovechando las filas renderizadas en la respuesta, en lugar de uno. Reduce drásticamente las peticiones en boolean-based |
| `--timeless` | Usa *timeless timing* sobre **HTTP/2**: en lugar de medir latencia absoluta, compara el orden de llegada de dos peticiones multiplexadas en la misma conexión. <mark style="background: #FFB86CA6;">Elimina el retardo y el ruido de red del time-based</mark> |

`--timeless` requiere `--http2` y es la aplicación práctica de los *timeless timing attacks* publicados por Van Goethem et al. (USENIX Security 2020): como ambas peticiones viajan en la misma conexión TCP, la latencia de red es idéntica para las dos y se cancela. Donde un time-based clásico necesita 5 segundos por bit y falla con jitter, el timeless resuelve en el tiempo de una petición normal.

> [!important]+
> Regla de trabajo: **empieza por los valores por defecto**. Sube `--level`/`--risk`, fija boundaries o ancla el oráculo solo cuando ya tienes un indicio concreto (detección manual, error del motor, código fuente) de que hay inyección y sqlmap no la confirma. Afinar a ciegas con los máximos es lento, ruidoso y dispara las defensas antes de llegar a nada.

Para entender *qué* está filtrando `--level`, toca abrir el catálogo: [[04 - El motor de detección de SQLMap]].

> [!info]+ Fuentes
> - Umbrales por nivel: comentarios y condiciones en `lib/controller/controller.py`; valores por defecto en `lib/core/defaults.py` (`threads: 1`, `timeSec: 5`, `level: 1`, `risk: 1`) y `MAX_NUMBER_OF_THREADS = 10` en `lib/core/settings.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
> - Timeless timing: Van Goethem, Pöpper, Joosen, Vanhoef, [*Timeless Timing Attacks: Exploiting Concurrency to Leak Secrets over Remote Connections*](https://www.usenix.org/conference/usenixsecurity20/presentation/van-goethem), USENIX Security 2020.
