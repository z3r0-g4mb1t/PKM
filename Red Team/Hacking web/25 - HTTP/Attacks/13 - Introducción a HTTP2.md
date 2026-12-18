---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/H2
  - Tipo/Introduccion
Descripción: "HTTP/2 (2015) reduce latencia y mejora rendimiento, y —clave para este bloque— cierra de raíz el request smuggling cuando se usa bien"
Fecha de actualización: 2026-12-18
Nota previa: "[[12 - Herramientas y prevención de Request Smuggling]]"
Nota siguiente: "[[14 - HTTP2 Downgrading]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

[[HTTP]]/2 (2015) reduce latencia y mejora rendimiento, y —clave para este bloque— <mark style="background: #FFB86CA6;">**cierra de raíz el [[06 - Introducción a HTTP Request Smuggling|request smuggling]]**</mark> cuando se usa bien. El problema, que veremos en la siguiente nota, es cuando se **degrada** a HTTP/1.1 por detrás. Primero hay que entender por qué HTTP/2 es inmune al smuggling.

# Qué cambia en HTTP/2

Es **totalmente compatible** con HTTP/1.1 a nivel conceptual: siguen existiendo métodos, cabeceras y rutas. Lo que cambia es **cómo viajan los datos**:

- <mark style="background: #ADCCFFA6;">HTTP/1.1 es un protocolo **basado en texto**; HTTP/2 es **binario**</mark> (como TCP), no legible por humanos. Por eso en Burp no notas diferencia — Burp te muestra las peticiones HTTP/2 en formato HTTP/1.1 por comodidad.
- **Multiplexación**: varios streams sobre una conexión sin bloqueo *head-of-line* de HTTP/1.1.
- **Compresión de cabeceras** (`HPACK`).
- **Server push** (el servidor manda recursos estáticos sin que el cliente los pida). *Nota moderna: Chrome lo **deprecó y retiró** en 2022 por poco útil.*

## Los frames, que es lo que de verdad viaja

Todo en HTTP/2 son **frames** con una cabecera binaria de 9 bytes (longitud, tipo, flags, stream ID). Conocer los tipos no es trivia: <mark style="background: #ADCCFFA6;">cada uno de los ataques de este bloque y del de DoS es el abuso de un frame concreto</mark>.

| Frame | Tipo | Para qué | Dónde se abusa |
| - | - | - | - |
| `DATA` | `0x00` | El cuerpo. **Lleva su propia longitud** | La razón de que no haga falta `Content-Length` |
| `HEADERS` | `0x01` | Las cabeceras, comprimidas con HPACK | [[15 - Más vulnerabilidades HTTP2\|inyección de CRLF en valores]] |
| `PRIORITY` | `0x02` | Prioridad de stream (deprecado en RFC 9113) | Frames inválidos que provocan reset del servidor |
| `RST_STREAM` | `0x03` | Cancelar un stream | <mark style="background: #FFB86CA6;">[[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset\|Rapid Reset y MadeYouReset]]</mark> |
| `SETTINGS` | `0x04` | Parámetros de la conexión | `SETTINGS_MAX_CONCURRENT_STREAMS` es el único límite defensivo |
| `WINDOW_UPDATE` | `0x08` | Control de flujo | Errores de flow control que fuerzan resets |
| `CONTINUATION` | `0x09` | Continuación de un bloque de cabeceras | [[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset\|CONTINUATION Flood]] |

El flag que hay que retener: <mark style="background: #FFB8EBA6;">**`END_HEADERS`**</mark>. Un bloque de cabeceras no está completo —y por tanto la petición no se despacha **ni se registra en el log**— hasta que llega un frame con ese flag puesto. Es la propiedad que hace invisible al CONTINUATION Flood.

## HPACK en una frase

`HPACK` comprime las cabeceras con una **tabla estática** de 61 entradas (pares nombre-valor comunes: `:method GET`, `content-type`…) y una **tabla dinámica** por conexión donde se insertan las que se repiten. Una cabecera repetida pasa a costar **un byte**. Esa asimetría —un byte en el cable, bytes reales en memoria— es la base de los ataques de amplificación, que en HTTP/3 (con su sucesor `QPACK`) llegan a ratios de [[03 - QPACK - Header Accordions y agotamiento de recursos|4064:1]].

## Cómo ver el HTTP/2 real

Burp te muestra las peticiones HTTP/2 **con sintaxis HTTP/1.1** por comodidad, lo que oculta justo lo que importa en este bloque. Para trabajar de verdad:

- **Inspector → Request pseudo-headers**: edita `:method`, `:path`, `:authority`, `:scheme` por separado. Es donde se montan los ataques de [[15 - Más vulnerabilidades HTTP2]].
- **Repeater → `Enable HTTP/2`** y el botón de la esquina para forzar la versión: así compruebas si un payload se comporta distinto por h1 y por h2.
- **Wireshark** con el filtro `http2`, o `curl --http2 -v`, para ver los frames tal cual.

# Pseudo-headers

En HTTP/2, la línea de petición de HTTP/1.1 se sustituye por **pseudo-headers** (empiezan por `:`):

```http
# HTTP/1.1
GET /index.php HTTP/1.1
Host: http2.htb
```
```text
# HTTP/2 (equivalente)
:method   GET
:path     /index.php
:authority http2.htb
:scheme   http
```

| Pseudo-header | Equivale a |
| - | - |
| `:method` | El método HTTP |
| `:scheme` | El esquema (`http`/`https`) |
| `:authority` | La cabecera `Host` |
| `:path` | La ruta + query string |

En Burp Repeater, estos pseudo-headers se ven y editan en el **Inspector**. Poder manipularlos a bajo nivel es lo que habilita los ataques de la siguiente nota.

# Por qué HTTP/2 mata el smuggling

Dos cambios lo hacen inmune a la ambigüedad de longitud que explota el [[06 - Introducción a HTTP Request Smuggling|smuggling]]:

1. <mark style="background: #ADCCFFA6;">El **chunked encoding** (`Transfer-Encoding: chunked`) **NO** está permitido en HTTP/2</mark> (lo prohíbe el RFC).
2. El cuerpo viaja en **DATA frames binarios**, cada uno con un **campo de longitud incorporado**. No hace falta `Content-Length` para saber dónde acaba la petición.

<mark style="background: #8000E1A6;">Sin `CL` vs `TE` que puedan discrepar, no hay dos formas de interpretar la frontera de la petición</mark> → el smuggling es prácticamente imposible **si toda la cadena habla HTTP/2**.

> [!warning] El "si se usa correctamente" es la trampa
> HTTP/2 solo protege si se usa **extremo a extremo**. En cuanto un proxy inverso habla HTTP/2 con el cliente pero **reescribe a HTTP/1.1** hacia el servidor, la ambigüedad `CL`/`TE` **reaparece** durante esa reescritura. Ese es el [[14 - HTTP2 Downgrading|HTTP/2 Downgrading]], y es sorprendentemente común porque muchos back-ends aún no hablan HTTP/2. Además, HTTP/2 da al atacante una ventaja: puede enviar valores en los pseudo-headers y cabeceras que un cliente HTTP/1.1 **no podría** (bytes prohibidos, longitudes mentidas), y esa libertad se aprovecha al degradar.

> [!info] Estado actual
> HTTP/2 es hoy mayoritario en Internet, y su sucesor **HTTP/3** (sobre `QUIC`/UDP) ya está desplegado. Para el pentester, lo relevante es identificar **dónde ocurre la reescritura** HTTP/2→HTTP/1.1 en la cadena, porque ahí vive el bug.

> [!warning]+ Lo que HTTP/2 rompió además del framing
> Este bloque (notas 13-16) cubre lo que HTTP/2 hace a la **integridad** de las peticiones. La multiplexación abrió también una familia de ataques a la **disponibilidad** que no existe en HTTP/1.1 —<mark style="background: #FFB86CA6;">los DDoS más grandes de la historia, hasta 398 millones de rps</mark>— y que se cubre en [[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset]]. Para el salto al protocolo siguiente, la base está en [[HTTP3 (QUIC)]] y la ofensiva en [[00 - Introducción al hacking de HTTP-3]].

## Referencias

- [RFC 9113 — HTTP/2](https://www.rfc-editor.org/rfc/rfc9113)
- [PortSwigger — HTTP/2 (Kettle research)](https://portswigger.net/research/http2)
