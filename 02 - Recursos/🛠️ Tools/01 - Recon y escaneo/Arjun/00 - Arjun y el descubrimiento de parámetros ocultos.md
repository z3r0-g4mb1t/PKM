---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
  - Tipo/Introduccion
Descripción: "Cómo encuentra Arjun parámetros no enlazados: fingerprint de la respuesta base con nueve factores, troceado en bloques de 250 y fuentes pasivas"
Fecha de actualización: 2026-12-14
Nota previa:
Nota siguiente: "[[01 - Arjun frente a param-miner y x8]]"
Area: "[[Arjun.base|Arjun]]"
---

<mark style="background: #ADCCFFA6;">Un parámetro que la aplicación procesa pero que no aparece en ningún enlace, formulario ni fichero JavaScript es superficie de ataque invisible</mark> para cualquier crawler. Son los restos de funcionalidad antigua, las banderas de depuración (`debug=1`, `admin=true`), los parámetros de ordenación que nadie documentó y los que solo usa la app móvil. Y por definición nunca se han revisado con el mismo cuidado que los visibles.

[`arjun`](https://github.com/s0md3v/Arjun) (versión **2.2.7**, Python) es la herramienta estándar para encontrarlos. Importa aquí porque <mark style="background: #FFB86CA6;">una SQLi en un parámetro olvidado es un hallazgo frecuente y de alta severidad</mark>: la validación que sí tiene el buscador principal no la tiene el `order_by` que quedó de la versión de 2019.

# El problema y por qué no es fuerza bruta ingenua

Probar 25.000 nombres de parámetro una petición cada uno son 25.000 peticiones por endpoint. Inviable. Arjun resuelve esto con dos ideas combinadas.

## 1. Fingerprint de la respuesta "no pasa nada"

Antes de probar nada, Arjun hace **dos peticiones de control** con un parámetro inventado y compara las respuestas entre sí para construir un conjunto de **factores de estabilidad** (`arjun/core/anomaly.py`):

| Factor | Qué registra |
| - | - |
| `same_code` | El código HTTP es el mismo |
| `same_headers` | El conjunto de cabeceras coincide |
| `same_redirect` | La redirección (o su ausencia) es idéntica |
| `same_body` | El cuerpo es byte a byte igual |
| `same_plaintext` | El cuerpo difiere pero coincide al quitar el HTML |
| `lines_num` | El número de líneas coincide |
| `lines_diff` | Qué líneas concretas coinciden |
| `param_missing` | El nombre del parámetro no se refleja en la respuesta |
| `value_missing` | El valor del parámetro no se refleja |

<mark style="background: #8000E1A6;">Ese conjunto es la definición operativa de "la aplicación ignoró mi parámetro"</mark>. Después, cualquier respuesta que rompa alguno de esos factores es una anomalía, y por tanto un indicio de que **algo** de lo enviado sí se procesó.

Los dos últimos factores son los más finos: si el valor enviado aparece reflejado en la respuesta, no solo el parámetro existe — además está llegando a la salida, que es el primer paso de un [[00 - Introducción a XSS|XSS]].

## 2. Troceado con búsqueda por bisección

En lugar de una petición por nombre, Arjun envía **bloques de 250 parámetros a la vez** (`-c`, por defecto 250). Si el bloque no produce anomalía, los 250 quedan descartados con **una** petición. Si la produce, parte el bloque y repite sobre las mitades.

```text
25.889 nombres → 104 peticiones iniciales
bloque positivo → ~8 peticiones más para aislar el parámetro responsable
```

El coste pasa de decenas de miles de peticiones a unas pocas centenas. <mark style="background: #FFB8EBA6;">Es exactamente la misma bisección que se usa para extraer datos en una [[05 - Optimización de la extracción|SQLi a ciegas]]</mark>, aplicada a un espacio de nombres en lugar de a un espacio de caracteres.

> [!warning]+
> El troceado tiene un límite real: hay servidores que **rechazan o truncan** peticiones con 250 parámetros (límites de `max_input_vars` en PHP, del servidor web o de un WAF). Si Arjun devuelve ruido o errores constantes, baja el bloque (`-c 50`) — es el primer ajuste, antes que cualquier otro.

# Uso

```shell-session
$ arjun -u "https://target/api/search" -m GET
$ arjun -u "https://target/api/search" -m JSON --headers "Authorization: Bearer $TOKEN"
$ arjun -i urls.txt -m POST -t 10 -d 0.5 --rate-limit 20 -oJ params.json
$ arjun -u "https://target/search" --passive
```

| Opción | Por defecto | Qué hace |
| - | - | - |
| `-m` | `GET` | Método: `GET`, `POST`, `XML`, `JSON` |
| `-w` | `db/large.txt` | Diccionario. Los incluidos: `small.txt` (835), `medium.txt` (10.984), `large.txt` (**25.889**) |
| `-c` | 250 | Tamaño del bloque |
| `-t` | 5 | Hilos |
| `-d` | 0 | Retardo entre peticiones |
| `--rate-limit` | 9999 | Peticiones por segundo |
| `-T` | 15 s | Timeout |
| `--stable` | — | <mark style="background: #FF5582A6;">Prioriza fiabilidad sobre velocidad</mark> |
| `--include` | — | Datos que se añaden a **todas** las peticiones (token, CSRF, campos obligatorios) |
| `--casing` | — | Convención de nombres: `like_this`, `likeThis`, `likethis` |
| `-oB` | `127.0.0.1:8080` | Envía todo a Burp para inspeccionarlo |
| `--passive` | — | Recolecta nombres de fuentes pasivas |

Tres de estas cambian el resultado más de lo que parece:

- **`-m JSON`** es obligatorio en APIs modernas. Con `-m GET` contra un endpoint que solo lee JSON del cuerpo, Arjun no encontrará nada aunque haya veinte parámetros ocultos.
- **`--include`** resuelve los endpoints que exigen campos obligatorios: sin el `csrf_token` o el `id` requerido, la respuesta es un error constante y no hay anomalía que detectar.
- **`--casing`** importa porque los diccionarios están en `snake_case` y muchas APIs usan `camelCase`. Lanzar las tres convenciones triplica el coste pero cubre el espacio real.

## `--passive`: nombres que ya existieron

```shell-session
$ arjun -u "https://target/search" --passive
```

En lugar de adivinar, consulta **Wayback Machine, CommonCrawl y AlienVault OTX** para recuperar los parámetros que ese endpoint recibió en el pasado. <mark style="background: #FFB86CA6;">Es la fuente de mayor rendimiento y la más barata</mark>: cero peticiones al objetivo y nombres que de verdad se usaron, no nombres plausibles. Siempre primero, y el diccionario después.

# Integración con el flujo de SQLi

```shell-session
# 1. Parámetros ocultos de todos los endpoints descubiertos
$ cat endpoints.txt | while read u; do arjun -u "$u" --passive -oJ "params/$(echo $u|md5sum|cut -c1-8).json"; done

# 2. Los parámetros encontrados, al fuzzing de inyección
$ nuclei -l endpoints-con-params.txt -dast -tags sqli -fa medium

# 3. Confirmación manual del candidato y explotación
$ sqlmap -u "https://target/api/search?order_by=1" -p order_by --batch --technique=BEU
```

> [!important]+
> El orden importa y se invierte a menudo. <mark style="background: #8000E1A6;">Arjun descubre superficie; no busca vulnerabilidades</mark>. Un parámetro encontrado es una entrada más que probar, no un hallazgo. Lo que lo hace valioso es que esas entradas son justo las que nadie ha revisado: ni el desarrollador que las dejó, ni el escáner que solo ve lo enlazado, ni el pentester anterior.
>
> Los nombres que más rinden en la práctica: los de ordenación y filtrado (`order`, `order_by`, `sort`, `sort_by`, `filter`, `group_by`), que suelen acabar concatenados en un `ORDER BY` **no parametrizable** ([[00 - Inyección en identificadores y cláusulas no parametrizables|inyección en identificadores]]), y los de depuración (`debug`, `test`, `dev`, `verbose`, `trace`), que activan salidas con información interna.

La comparación con las otras dos herramientas del nicho, y cuándo usar cada una, en [[01 - Arjun frente a param-miner y x8]].

> [!info]+ Fuentes
> - Versión `2.2.7` en `arjun/__init__.py`; factores de detección de anomalías en `arjun/core/anomaly.py` (`define()`); opciones, valores por defecto y tamaño de bloque en `arjun/__main__.py`; tamaños de diccionario contados sobre `arjun/db/{small,medium,large}.txt`. Repositorio [s0md3v/Arjun](https://github.com/s0md3v/Arjun), consultado 2026-12-14.
