---
tags:
  - Redes
  - Protocolos
  - HTTP
  - Web
Descripción: "HTTP/3 lleva la semántica de HTTP sobre QUIC (UDP + TLS 1.3 integrado) en vez de TCP+TLS, y cifra casi todo el transporte"
Fecha de actualización: 2026-12-18
Area: "[[Protocolos de red.base|Protocolos de red]]"
---

**HTTP/3** ([RFC 9114](https://www.rfc-editor.org/rfc/rfc9114), 2022) es la tercera versión del protocolo. Mantiene la **semántica** de [[HTTP]] —los mismos métodos, códigos de estado y cabeceras de [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110)— pero cambia por completo el transporte: <mark style="background: #ADCCFFA6;">abandona `TCP`+`TLS` y se apoya en **QUIC** ([RFC 9000](https://www.rfc-editor.org/rfc/rfc9000)), un transporte sobre **UDP** con `TLS 1.3` integrado en el propio protocolo</mark>.

Para el pentester la consecuencia inmediata no es el rendimiento: es que <mark style="background: #FFB86CA6;">el tráfico deja de ser inspeccionable por los middleboxes y las herramientas de siempre</mark>. Un proxy de intercepción que habla TCP no ve nada de una conexión HTTP/3, y `nmap` —verificado contra su índice completo de 619 scripts NSE— **no tiene ningún script de QUIC ni de HTTP/3**.

# QUIC: el transporte que lo cambia todo

QUIC no es "UDP a secas". Reimplementa sobre UDP lo que TCP daba (fiabilidad, orden, control de congestión) y añade la criptografía como parte del protocolo, no como una capa encima.

| Capa | HTTP/1.1 y HTTP/2 | HTTP/3 |
| - | - | - |
| Transporte | `TCP` | **QUIC** sobre `UDP` |
| Cifrado | `TLS` **encima** del transporte | `TLS 1.3` **dentro** del transporte |
| Puerto por defecto | `TCP 443` | **`UDP 443`** |
| Handshake | TCP (1 RTT) + TLS (1-2 RTT) | **1 RTT** combinado · **0 RTT** al reanudar |
| Identidad de conexión | 4-tupla IP:puerto | **Connection ID** |
| Multiplexación | Streams (solo HTTP/2) | Streams **nativos del transporte** |
| Token `ALPN` | `http/1.1`, `h2` | **`h3`** |

## Streams: el fin del head-of-line blocking real

HTTP/2 ya multiplexaba streams, pero los metía todos en **una** conexión TCP. Si se perdía un segmento, TCP retenía **todos** los bytes posteriores hasta retransmitirlo — aunque pertenecieran a streams distintos. Eso es el `head-of-line blocking` **de transporte**, y HTTP/2 nunca lo resolvió: solo lo movió de la capa de aplicación a la de transporte.

<mark style="background: #8000E1A6;">QUIC gestiona los streams **él mismo**, con control de flujo y recuperación de pérdidas independientes por stream</mark>: un paquete perdido en el stream 4 no detiene al stream 8. Hay dos clases, y cada una se numera por iniciador:

```text
Stream ID (varint)    bits bajos = tipo
  0x00  cliente, bidireccional   → peticiones HTTP/3 (una por petición)
  0x01  servidor, bidireccional
  0x02  cliente, unidireccional  → control, QPACK encoder, QPACK decoder
  0x03  servidor, unidireccional
```

Cada petición HTTP/3 ocupa **un stream bidireccional propio** que se abre y se cierra con ella. No hay `keep-alive` ni cola de peticiones compartida al estilo HTTP/1.1.

## Connection ID y migración

TCP identifica una conexión por la 4-tupla `IP origen:puerto ← → IP destino:puerto`. Cambiar de red (WiFi → 4G, o un `NAT rebinding`) mata la conexión. QUIC usa en su lugar un **Connection ID** opaco que viaja en los paquetes, así que <mark style="background: #FFB8EBA6;">la conexión **sobrevive** a un cambio de IP o de puerto</mark>: es la *connection migration* ([RFC 9000 §9](https://www.rfc-editor.org/rfc/rfc9000#section-9)).

> [!warning] Lo que la migración rompe en defensa
> Cualquier control que asuma "una sesión = una IP" deja de funcionar: rate limits por IP, listas de bloqueo, correlación de logs y la propia atribución forense. Para evitar que eso se convierta en un vector de *address spoofing*, QUIC obliga a **validar la nueva ruta** con un intercambio `PATH_CHALLENGE`/`PATH_RESPONSE` antes de enviar tráfico pesado por ella.

## Cifrado del propio transporte

Esta es la diferencia que más afecta al trabajo ofensivo y defensivo. En TCP+TLS, las cabeceras TCP (puertos, números de secuencia, flags, ACKs) viajan **en claro**; solo el payload va cifrado. En QUIC, <mark style="background: #FFB86CA6;">casi todo va cifrado, incluidos los ACK, los números de paquete y la mayor parte de la cabecera</mark> — el mecanismo se llama *header protection* ([RFC 9001 §5.4](https://www.rfc-editor.org/rfc/rfc9001#section-5.4)).

Lo único legible por un observador es la cabecera larga de los paquetes `Initial` del handshake (versión, Connection IDs y, si no hay [[02 - Handshake TLS 1.2 y 1.3|ECH]], el `SNI` del `ClientHello`). Esto se hizo a propósito: la **osificación** —middleboxes que asumen un formato concreto y rompen cualquier evolución— fue lo que congeló TCP durante treinta años.

# HTTP/3 sobre QUIC: framing y QPACK

Sobre cada stream, HTTP/3 define sus propios **frames** binarios con formato `tipo (varint) · longitud (varint) · payload`:

| Frame | Tipo | Uso |
| - | - | - |
| `DATA` | `0x00` | Cuerpo del mensaje |
| `HEADERS` | `0x01` | Sección de campos (cabeceras), comprimida con QPACK |
| `SETTINGS` | `0x04` | Parámetros de la conexión (solo en el control stream) |
| `GOAWAY` | `0x07` | Cierre ordenado |
| `MAX_PUSH_ID` | `0x0d` | Límite del server push |

<mark style="background: #ADCCFFA6;">**No existe `Transfer-Encoding` en HTTP/3**: el RFC 9114 §4.1 lo prohíbe explícitamente</mark>. La longitud del cuerpo la determina el framing (`DATA` lleva su propia longitud, y el stream se cierra al terminar). `Content-Length` se admite, pero debe ser **exacto**. Igual que en HTTP/2, la línea de petición se sustituye por **pseudo-headers**: `:method`, `:scheme`, `:authority` (el antiguo `Host`) y `:path`.

## QPACK: compresión de cabeceras sin orden garantizado

HTTP/2 comprimía cabeceras con `HPACK`, que asume que los bloques llegan **en orden**. En QUIC los streams son independientes y pueden llegar desordenados, así que HTTP/3 usa **QPACK** ([RFC 9204](https://www.rfc-editor.org/rfc/rfc9204)):

- Una **tabla estática** de **99 entradas** (índices 0–98) con las cabeceras más comunes, frente a las 61 de HPACK.
- Una **tabla dinámica** por conexión, alimentada desde un *encoder stream* unidireccional y confirmada por un *decoder stream*. Su capacidad la anuncia el receptor con `SETTINGS_QPACK_MAX_TABLE_CAPACITY`, cuyo <mark style="background: #FFB8EBA6;">**valor por defecto es 0**</mark> (tabla dinámica desactivada).
- **Blocked streams**: si un `HEADERS` referencia una entrada que aún no llegó por el encoder stream, el stream queda *bloqueado* esperándola. El límite lo fija `SETTINGS_QPACK_BLOCKED_STREAMS`.

> [!important] La regla de los 32 bytes
> El tamaño de una sección de campos **no** es el número de bytes que viajan por el cable. El [RFC 9114 §4.2.2](https://www.rfc-editor.org/rfc/rfc9114#section-4.2.2) lo define como la suma, para cada campo, de `len(nombre) + len(valor) + 32 bytes de overhead`. Ese `+32` por campo es justo lo que varias implementaciones **olvidaron** contabilizar, y es la raíz de los ataques de amplificación de QPACK — ver [[03 - QPACK - Header Accordions y agotamiento de recursos]].

# Cómo se descubre y se negocia HTTP/3

Un navegador no puede "intentar UDP 443" a ciegas en cada visita. Hay tres caminos, y conocerlos **es** la fase de recon:

1. **`Alt-Svc`** ([RFC 7838](https://www.rfc-editor.org/rfc/rfc7838)): el servidor responde por HTTP/1.1 o HTTP/2 con una cabecera que anuncia un servicio alternativo. El cliente la cachea y usa HTTP/3 **a partir de la siguiente** petición.
   ```http
   Alt-Svc: h3=":443"; ma=86400
   ```
   `ma` es el `max-age` en segundos que el cliente recuerda el anuncio.
2. **Registro DNS `HTTPS`** ([RFC 9460](https://www.rfc-editor.org/rfc/rfc9460)): publica el soporte en el propio DNS, así el cliente va directo a HTTP/3 **desde la primera conexión**, sin el viaje previo por HTTP/2.
   ```shell-session
   $ dig +short HTTPS cloudflare.com
   1 . alpn="h3,h2" ipv4hint=104.16.132.229,104.16.133.229
   ```
3. **Conocimiento previo**: el cliente fuerza `h3` por configuración, que es lo que hace `curl --http3-only`.

> [!info]+ Cobertura real de cada señal
> El estudio *It's Over 9000: Analyzing Early QUIC Deployments* ([ACM IMC 2021](https://dl.acm.org/doi/pdf/10.1145/3487552.3487826)) midió ambas señales a escala de Internet y encontró que **`Alt-Svc` cubre muchos más hosts** que el barrido de registros `HTTPS` en DNS, cuyo ratio de acierto era bajo. Traducido a metodología: en recon, leer `Alt-Svc` primero y usar el DNS como complemento, nunca al revés.

# Qué pasa en la realidad del despliegue

HTTP/3 es hoy mayoritario en los grandes CDN (Cloudflare, Google, Akamai, Fastly), pero <mark style="background: #FF5582A6;">casi siempre solo en el **borde**</mark>: el CDN habla HTTP/3 con el navegador y **reescribe** a HTTP/1.1 o HTTP/2 hacia el origen. Esa conversión es exactamente el mismo patrón que convirtió a HTTP/2 en un vector de smuggling, y es donde viven los bugs de HTTP/3 — ver [[02 - Downgrade de HTTP-3 y smuggling en la conversión]].

Además, muchas redes corporativas **bloquean UDP 443** por política (no pueden inspeccionarlo), lo que fuerza el *fallback* a HTTP/2 y da pie a confusiones de protocolo explotables.

# Ver también

- [[HTTP]] — estructura de petición/respuesta, métodos, cabeceras y versiones anteriores.
- [[HTTPS]] — HTTP sobre `TLS` clásico; [[02 - Handshake TLS 1.2 y 1.3]] para el handshake que QUIC integra.
- [[00 - Introducción al hacking de HTTP-3|Hacking de HTTP/3]] — el bloque ofensivo completo.
- [[13 - Introducción a HTTP2|HTTP/2]] — el antecedente directo: binario, streams y `HPACK`.

## Referencias

- [RFC 9114 — HTTP/3](https://www.rfc-editor.org/rfc/rfc9114) · [RFC 9000 — QUIC Transport](https://www.rfc-editor.org/rfc/rfc9000) · [RFC 9001 — Using TLS to Secure QUIC](https://www.rfc-editor.org/rfc/rfc9001)
- [RFC 9204 — QPACK](https://www.rfc-editor.org/rfc/rfc9204) · [RFC 7838 — Alt-Svc](https://www.rfc-editor.org/rfc/rfc7838) · [RFC 9460 — SVCB y HTTPS RR](https://www.rfc-editor.org/rfc/rfc9460)
- [HTTP/3 explained (Daniel Stenberg)](https://http3-explained.haxx.se/) — libro libre del autor de `curl`
