---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
  - Tipo/Introduccion
Descripción: "El HTTP Request Smuggling explota que front-end y back-end discrepen sobre dónde termina una petición, y por qué el RFC endureció sus reglas sin arreglarlo"
Fecha de actualización: 2026-12-18
Nota previa: "[[05 - Prevención y herramientas de CRLF]]"
Nota siguiente: "[[07 - CL.TE]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

El **HTTP Request Smuggling** (o **Desync Attack**) explota una <mark style="background: #ADCCFFA6;">discrepancia entre un **front-end** (proxy inverso, caché, WAF) y un **back-end** (servidor web) al parsear la **misma** petición HTTP</mark>. Es el ataque más potente del módulo: permite comprometer a **otros usuarios** y saltar WAFs. Exige entender bien `TCP` y [[HTTP]], porque el bug no vive en la aplicación — vive en cómo cada sistema decide **dónde termina** una petición.

# El stream TCP y las fronteras de petición

`TCP` es orientado a **stream**: transmite un flujo continuo de bytes; la capa de aplicación no ve "paquetes", ve datos crudos. Desde HTTP/1.1, una misma conexión TCP se **reutiliza** (`keep-alive`) para varias parejas petición-respuesta. Las peticiones viajan **pegadas, sin separador**:

```http
POST / HTTP/1.1
Host: clte.htb
Content-Length: 5

HELLOGET / HTTP/1.1
Host: clte.htb
```

El cuerpo del `POST` es `HELLO` (5 bytes); el `GET` empieza **inmediatamente después**. No hay ningún byte que diga "aquí acaba una petición y empieza otra": <mark style="background: #ADCCFFA6;">la frontera es puramente **una decisión del parser**, derivada de las cabeceras de longitud</mark>. Si dos parsers derivan fronteras distintas de los mismos bytes, hay desync.

## El detalle que lo hace explotable contra terceros

La pieza que suele contarse mal: la reutilización que importa **no es la tuya con el front-end**, es la del **front-end con el back-end**. Un proxy inverso no abre un socket nuevo por cada visitante; mantiene un **pool de conexiones persistentes** hacia el origen y **multiplexa** por ellas el tráfico de todos los usuarios.

```mermaid
graph LR
    A[Atacante] -->|conexión propia| P[Front-end]
    V1[Víctima 1] -->|conexión propia| P
    V2[Víctima 2] -->|conexión propia| P
    P -->|"pool de sockets<br/>keep-alive compartidos"| B[Back-end]
```

<mark style="background: #FFB86CA6;">Ese socket compartido es el canal del ataque</mark>: los bytes que dejas huérfanos en él se anteponen a lo que llegue después, y lo que llega después es la petición de otra persona. Por eso el impacto es sobre terceros y no sobre ti.

De ahí sale también la propiedad operativa más incómoda del smuggling: es **probabilístico**. El pool tiene varios sockets, el front-end reparte por criterios que no controlas, y tu prefijo y la víctima pueden caer en conexiones distintas. En la práctica <mark style="background: #FFB8EBA6;">hay que repetir el envío (≈1/segundo) hasta acertar la ventana</mark>, y eso tiene implicaciones éticas y de ruido que conviene asumir antes de empezar.

# Content-Length vs Transfer-Encoding

Hay dos formas de declarar la longitud del cuerpo, y su convivencia es toda la munición.

**`Content-Length` (CL)** — longitud exacta en bytes:

```http
POST / HTTP/1.1
Content-Length: 29

param1=HelloWorld&param2=Test
```

**`Transfer-Encoding: chunked` (TE)** — el cuerpo llega en trozos, cada uno precedido por su tamaño en **hex**, terminando en un chunk de tamaño `0`:

```http
POST / HTTP/1.1
Transfer-Encoding: chunked

1d
param1=HelloWorld&param2=Test
0

```

`0x1d` = 29. Con los CRLF visibles: `1d\r\nparam1=HelloWorld&param2=Test\r\n0\r\n\r\n`. Fíjate en que el CRLF final **después** del `0` es obligatorio: omitirlo es, por sí solo, la base del [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|0.CL]].

> [!warning]+ Errata: el RFC ya no dice "MUST be ignored"
> El material de HTB (y casi todo el contenido de smuggling anterior a 2022) afirma que el RFC manda **ignorar** el `Content-Length` cuando llegan ambas cabeceras. <mark style="background: #FF5582A6;">Eso era el **RFC 7230**, derogado</mark>. El vigente es el **[RFC 9112](https://www.rfc-editor.org/rfc/rfc9112#section-6.3)**, y su lenguaje es bastante más duro:
>
> - **§6.3, punto 3**: *"If a message is received with both a Transfer-Encoding and a Content-Length header field, the Transfer-Encoding overrides the Content-Length"*… y, crucialmente, *"Such a message might indicate an attempt to perform request smuggling (Section 11.2) or response splitting (Section 11.1) and ought to be handled as an error."*
> - **§6.3, punto 3** para intermediarios: *"An intermediary that chooses to forward the message **MUST** first remove the received Content-Length field"*.
> - **§6.1**: *"A server MAY reject a request that contains both Content-Length and Transfer-Encoding or process such a request in accordance with the Transfer-Encoding alone. Regardless, the server **MUST close the connection** after responding to such a request to avoid the potential attacks."*
>
> La diferencia práctica importa mucho: "ignorar el CL" deja la conexión viva y la desync intacta; <mark style="background: #8000E1A6;">**cerrar la conexión** es lo que mata el ataque</mark>, porque sin socket compartido no hay víctima a la que contaminar. Que un objetivo acepte la petición y **mantenga** la conexión abierta ya es, en sí, un incumplimiento reportable.

## La regla de HTTP/1.0 que nadie implementa

Un rincón del mismo §6.1 que conviene memorizar, porque es la base de vectores de 2026:

> *"A server or client that receives an HTTP/1.0 message containing a Transfer-Encoding header field **MUST** treat the message as if the framing is faulty, even if a Content-Length is present, and close the connection after processing the message."*

<mark style="background: #FFB86CA6;">Un `Transfer-Encoding` sobre una petición `HTTP/1.0` debe tratarse como framing roto, siempre</mark>. El [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]] convirtió exactamente esta frase en vectores funcionales (`Transfer-Encoding: gzip` + `HTTP/1.0`), contra objetivos reales incluido un sitio del gobierno de EE. UU. Es el mejor ejemplo de la tesis de aquella investigación: **el espacio de vectores de desync está escrito en los RFC**.

Y el §6.1 explica también el porqué histórico: *"Early implementations of Transfer-Encoding would occasionally send both a chunked transfer coding for message framing and an estimated Content-Length header field"*. La ambigüedad no es un descuido de diseño — es deuda técnica de los noventa que nunca se pudo retirar.

# La desincronización, paso a paso

Cuando proxy y servidor discrepan, parte de tu petición queda huérfana en el stream: un sistema la ve como el final de tu petición, el otro como el **principio de la siguiente**.

```mermaid
graph TB
    A["Atacante envía 1 petición<br/>con CL y TE conflictivos"] --> P[Front-end]
    P -->|"reenvía por el socket keep-alive"| S[Back-end]
    S -->|"deja bytes sobrantes en el stream"| Q["Prefijo huérfano<br/>en cola del socket"]
    V["Víctima: su petición<br/>llega por el MISMO socket"] --> P
    P --> S
    Q -.se antepone a.-> R["La petición de la víctima<br/>queda contaminada"]
```

<mark style="background: #FFB86CA6;">El prefijo que dejaste se **antepone** a la petición del siguiente usuario</mark>. Controlas el principio de la petición **de otra persona**: rompes la propiedad más básica de HTTP, que las peticiones son independientes entre sí.

# Taxonomía completa

Las tres variantes clásicas, según quién usa qué:

| Variante | Front-end usa | Back-end usa | Nota |
| - | - | - | - |
| [[07 - CL.TE\|CL.TE]] | `Content-Length` | `Transfer-Encoding` | La más común |
| [[09 - TE.CL\|TE.CL]] | `Transfer-Encoding` | `Content-Length` | |
| [[08 - TE.TE\|TE.TE]] | ambos soportan TE, pero a uno se le **induce a ignorarlo** ofuscando la cabecera | | Se reduce a una de las dos anteriores |

Y las variantes que el material de HTB no cubre porque son posteriores:

| Variante | Qué discrepa | Nota |
| - | - | - |
| **H2.CL / H2.TE** | la reescritura HTTP/2 → HTTP/1.1 del borde | [[14 - HTTP2 Downgrading]] |
| **CL.0 / 0.CL** | el back-end **ignora** la cabecera de longitud (la trata como 0), o al revés | [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]] |
| **Client-side desync** | el navegador de la víctima entrega el payload | [[17 - Client-side desync y browser-powered desync]] |
| **Pause-based** | la frontera la marca un *read timeout*, no una cabecera | [[19 - Response queue poisoning y pause-based desync]] |
| **CRLF-powered** | un `%0d%0a` en la URL crea la frontera **upstream** | [[20 - CRLF-Powered Desync - de header injection a desync]] |
| **Shared-parser** | el servidor aplica a una petición una regla de **respuesta** | [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator]] |

> [!info]+ Lo más nuevo del estándar: RFC 9931 (marzo 2026)
> Mientras este campo avanzaba, el IETF publicó **[RFC 9931 — *Security Considerations for Optimistic Protocol Transitions in HTTP/1.1*](https://www.rfc-editor.org/rfc/rfc9931)** (Benjamin M. Schwartz, Proposed Standard), que **actualiza el RFC 9112**. Cubre una clase de desync distinta a las de esta nota: la que surge cuando <mark style="background: #ADCCFFA6;">un cliente envía datos **antes** de que el servidor confirme un `Upgrade` o un `CONNECT`</mark>. Si el proxy rechaza el `CONNECT` (p. ej. con un `504`) y **no cierra** la conexión, esos bytes optimistas se leen como una petición más — autenticada.
>
> Lo que manda, resumido: un proxy cliente que haga `CONNECT` por cuenta de clientes TCP no confiables **MUST** esperar un `2xx` antes de reenviar payload, o bien mandar `Connection: close`; y un proxy servidor que **rechaza** un `CONNECT` **MUST** cerrar la conexión sin procesar más peticiones en ella. Además prohíbe el envío optimista de datagramas en HTTP/1.x (`CONNECT-UDP`, RFC 9298). <mark style="background: #FFB8EBA6;">El propio RFC señala que HTTP/2 y HTTP/3 no son vulnerables a este ataque</mark> — otra vez la misma moraleja.

# Cómo se elige un objetivo

Lo que de verdad determina si merece la pena buscar un desync, antes de lanzar ninguna sonda:

- **¿Hay más de un escalón?** Sin front-end y back-end distintos no hay dos parsers. Señales: cabeceras `Via`, `X-Cache`, `CF-Ray`, `Server` que cambia según la ruta, o códigos de error con estilos distintos.
- **¿Se habla HTTP/1.1 upstream?** Es la precondición de casi todo. Un borde moderno que negocie HTTP/2 con el origen cierra la familia entera.
- **¿Se reutilizan las conexiones?** Si cada respuesta trae `Connection: close`, no hay socket que contaminar.
- **¿Qué métodos se aceptan?** La defensa más efectiva —allow-list de métodos que pueden llevar cuerpo— se detecta probando un `GET` con cuerpo.

# Impacto

Según la discrepancia: <mark style="background: #FFB86CA6;">robo de datos de otros usuarios, secuestro de sus peticiones, XSS masivo, envenenamiento de [[01 - Introducción a Web Cache Poisoning|caché]], y **bypass de WAF**</mark> (cuelas una petición prohibida escondida dentro de una permitida — ver [[23 - Evasión de WAF y filtros en ataques HTTP|evasión]]).

> [!danger]+ Antes de probar nada en un objetivo real
> Un desync que funciona **daña a usuarios reales**: les corrompe peticiones, les sirve respuestas ajenas o les tira la conexión. Las reglas mínimas: <mark style="background: #FF5582A6;">usa **detección por timing**, no el método de las dos peticiones</mark>; añade `Connection: close` mientras exploras; prueba en horas valle; y **para y reporta** en cuanto veas datos de otra persona. Seguir recolectando es acceso no autorizado, sin matices.

## Referencias

- [RFC 9112 §6 — HTTP/1.1 Message Body](https://www.rfc-editor.org/rfc/rfc9112#section-6) — las reglas normativas citadas arriba
- [RFC 9931 — Optimistic Protocol Transitions in HTTP/1.1](https://www.rfc-editor.org/rfc/rfc9931) (marzo 2026)
- [James Kettle — HTTP Desync Attacks (2019)](https://portswigger.net/research/http-desync-attacks-request-smuggling-reborn)
- [PortSwigger — HTTP request smuggling](https://portswigger.net/web-security/request-smuggling)
