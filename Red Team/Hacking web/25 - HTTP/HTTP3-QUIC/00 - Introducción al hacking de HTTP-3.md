---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H3
  - Tipo/Introduccion
Descripción: "Por qué HTTP/3 abre superficie de ataque nueva en 2026 y qué cambia respecto a todo lo que sabes de HTTP/1.1 y HTTP/2"
Fecha de actualización: 2026-12-18
Nota previa: ""
Nota siguiente: "[[01 - Reconocimiento de HTTP-3 y endpoints h3-only]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Ningún material de certificación cubre HTTP/3, y no por descuido: cuando se escribieron los currículos de web hacking, HTTP/3 era un draft. Hoy lo hablan los cuatro grandes CDN y una fracción enorme del tráfico de Internet, y <mark style="background: #FF5582A6;">la mayoría de los pentesters lo ignoran por completo durante un engagement</mark>. Eso es exactamente lo que convierte a HTTP/3 en superficie rentable: *testeada por nadie, expuesta por todos*.

Los fundamentos del protocolo —QUIC, streams, QPACK, `Alt-Svc`— viven en [[HTTP3 (QUIC)]]. Esta nota establece el **modelo mental ofensivo**: qué ataques se trasladan, cuáles mueren y cuáles nacen.

# La tesis: HTTP/3 no es "HTTP/2 pero más rápido"

Es tentador tratarlo como una optimización de transporte transparente. Para el atacante es otra cosa: <mark style="background: #ADCCFFA6;">HTTP/3 introduce **un parser nuevo, una pila de red nueva y un conjunto de librerías nuevo** en el camino de cada petición</mark>. Código nuevo, escrito deprisa, con menos años de fuzzing encima que `nginx` o `http.sys`. Y una pila completamente aparte de la que vigila el WAF.

Tres consecuencias prácticas que ordenan todo el bloque:

**1. La vieja superficie sigue ahí, detrás.** Casi nadie habla HTTP/3 extremo a extremo. El CDN lo termina en el borde y **reescribe** a HTTP/1.1 o HTTP/2 hacia el origen. <mark style="background: #FFB86CA6;">Esa reescritura es el mismo patrón que hizo del [[14 - HTTP2 Downgrading|HTTP/2 downgrading]] un vector de smuggling</mark>, con la diferencia de que esta vez el borde y el origen hablan protocolos **con familias de framing incompatibles** — ver [[02 - Downgrade de HTTP-3 y smuggling en la conversión]].

**2. Hay superficie que solo existe en h3.** Algunos hosts sirven **solo** HTTP/3, o exponen por h3 rutas que no exponen por h2. Como la mayoría del tooling no habla h3, esa superficie <mark style="background: #FF5582A6;">nunca ha sido escaneada por nadie</mark> — ver [[01 - Reconocimiento de HTTP-3 y endpoints h3-only]].

**3. QUIC trae clases de bug propias.** Agotamiento de memoria por QPACK, replay de 0-RTT, abuso de la migración de conexión, amplificación en el handshake. Nada de esto tiene análogo en TCP.

# Qué se traslada, qué muere y qué nace

| Ataque | Estado en HTTP/3 | Por qué |
| - | - | - |
| `CL`/`TE` desync clásico | **Muerto** en la conexión h3 | No existe `Transfer-Encoding` (RFC 9114 §4.1) y el framing lleva su propia longitud |
| Smuggling por **downgrade** | <mark style="background: #FFB86CA6;">**Vivo y poco explorado**</mark> | El borde traduce h3 → h1/h2 y puede arrastrar valores imposibles en h1 |
| [[01 - Introducción a CRLF Injection\|CRLF injection]] en cabeceras | **Vivo**, igual que en h2 | h3 es binario: `\r\n` en un valor no significa nada… hasta que se degrada a h1 |
| [[01 - Introducción a Web Cache Poisoning\|Cache poisoning]] / [[18 - Web Cache Deception\|deception]] | **Vivo**, con matices | La lógica de cache key es de capa 7, no de transporte; pero el CDN puede normalizar distinto por protocolo |
| [[07 - Bypass de autenticación por Host Header\|Host header attacks]] | **Vivo** vía `:authority` | El pseudo-header sustituye al `Host` y hereda sus problemas |
| [[00 - Fundamentos de Race Conditions (TOCTOU)\|Race conditions]] | **Mejor que nunca** | Nuevas técnicas de agrupación más precisas que el single-packet attack |
| DoS por recursos | **Nuevo y severo** | QPACK, handshake flood, amplificación |
| Replay de peticiones | **Nuevo** | 0-RTT es replayable por diseño |

# El problema del tooling (y por qué importa tanto)

Durante años, "probar HTTP/3" significó escribir código contra `quiche` o `nghttp3` a mano. Ese coste de entrada es la razón real de que la superficie esté sin tocar. El estado a diciembre de 2026:

- <mark style="background: #FF5582A6;">`nmap` **no tiene ni un solo script NSE de QUIC o HTTP/3**</mark> — verificado contra su índice completo de 619 scripts. Tampoco hay sonda de servicio para UDP 443. Tu escaneo de siempre es **ciego** a h3.
- **Burp Suite** llega a HTTP/3 a través de una extensión, el **HTTP/3 Adapter**, que traduce el tráfico h1/h2 de todo Burp a h3 y revierte las respuestas.
- **Turbo Intruder** incorpora un motor `HTTP3` nativo, con técnicas de race condition específicas de h3.
- `curl` con backend **ngtcp2** es el cliente de línea de comandos de referencia.

> [!info]+ Fuente del estado del tooling
> [HTTP/3 in Burp Suite — it's time to find a bigger wordlist](https://portswigger.net/research/http3-in-burp-suite) (Tom Stacey, PortSwigger, 23-sep-2026, actualizado 11-nov-2026). Es la publicación que cambió el panorama: antes de ella, el h3 testing era artesanal. El detalle operativo de cada herramienta está en [[07 - Detección, herramientas y hardening de HTTP-3]].

# Un cambio de mentalidad: el protocolo es un eje de testeo

La lección transversal del bloque, y lo que conviene interiorizar antes de seguir: <mark style="background: #8000E1A6;">la versión del protocolo es una **dimensión de testeo** igual que lo son el método, la ruta o el content-type</mark>. La misma petición enviada por HTTP/1.1, HTTP/2 y HTTP/3 puede:

- Llegar a **back-ends distintos** (enrutamiento por protocolo en el CDN).
- Ser **normalizada distinto** antes de aplicar reglas de caché o de WAF.
- Atravesar **validaciones distintas** (lo que el borde rechaza en h1 puede pasar en h3).

```shell-session
# El reflejo que deberías tener ante cualquier hallazgo o cualquier bloqueo
$ curl -sS -D- -o /dev/null --http1.1    https://target.htb/endpoint
$ curl -sS -D- -o /dev/null --http2      https://target.htb/endpoint
$ curl -sS -D- -o /dev/null --http3-only https://target.htb/endpoint
```

Tres respuestas distintas a la misma petición son, por sí solas, <mark style="background: #FF5582A6;">un hallazgo que merece perseguirse</mark>: significa que hay más de un parser o más de una ruta en juego.

# Hoja de ruta del bloque

| Nota | Qué cubre |
| - | - |
| [[01 - Reconocimiento de HTTP-3 y endpoints h3-only\|01]] | Detectar h3, `Alt-Svc`, registros `HTTPS`, fingerprinting QUIC, hosts h3-only |
| [[02 - Downgrade de HTTP-3 y smuggling en la conversión\|02]] | h3 → h1/h2: inyección de cabeceras, pseudo-headers, kettled requests |
| [[03 - QPACK - Header Accordions y agotamiento de recursos\|03]] | Amplificación de QPACK: 4064:1 contra implementaciones reales |
| [[04 - 0-RTT, replay y migración de conexión\|04]] | Replay de early data, abuso de la migración, amplificación del handshake |
| [[05 - Race conditions sobre HTTP-3\|05]] | Single datagram attack y orquestación vía blocked streams |
| [[06 - Evasión de WAF y CDN vía HTTP-3\|06]] | Saltar filtros usando la pila que el WAF no inspecciona |
| [[07 - Detección, herramientas y hardening de HTTP-3\|07]] | Arsenal completo y configuración defendible |

> [!warning]+ Nota de alcance y legalidad
> Buena parte de lo que sigue (QPACK accordions, handshake floods, amplificación) **degrada o tumba el servicio**. Son técnicas de disponibilidad: fuera de un laboratorio propio, <mark style="background: #FF5582A6;">requieren autorización escrita y explícita de DoS</mark>, que casi ningún programa de bug bounty concede. Se documentan aquí porque entender el mecanismo es lo que permite **detectar la versión vulnerable y reportarla** sin dispararla — que es el entregable real.

## Fuentes

- [RFC 9114 — HTTP/3](https://www.rfc-editor.org/rfc/rfc9114) y [RFC 9000 — QUIC](https://www.rfc-editor.org/rfc/rfc9000) (semántica y framing)
- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (2026) — estado del tooling
- Índice NSE de `nmap` ([nmap.org/nsedoc/scripts](https://nmap.org/nsedoc/scripts/)) — verificación de la ausencia de scripts QUIC/h3
