---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/H3
  - Tipo/Defensa
Descripción: "El arsenal real para trabajar con HTTP/3 en 2026, cómo usar cada pieza, y la configuración defendible que cierra el bloque"
Fecha de actualización: 2026-12-18
Nota previa: "[[06 - Evasión de WAF y CDN vía HTTP-3]]"
Nota siguiente: ""
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Cierre del bloque. El obstáculo real de HTTP/3 nunca fue conceptual: era que <mark style="background: #FF5582A6;">no había con qué trabajar</mark>. Hasta 2026, probar h3 significaba escribir código contra `quiche` o `ngtcp2`. Esta nota recoge lo que hay hoy, cómo se usa cada pieza, y qué configuración se recomienda en el informe.

# Arsenal

| Herramienta | Tipo | Qué resuelve de verdad |
| - | - | - |
| **curl** (backend ngtcp2) | CLI | La sonda. `--http3-only` es el único veredicto fiable de "habla h3" |
| **HTTP/3 Adapter** | Extensión Burp | <mark style="background: #ADCCFFA6;">Traduce todo el tráfico de Burp a h3</mark>: Repeater, Intruder y Scanner llegan a objetivos h3-only |
| **Turbo Intruder** (`Engine.HTTP3`) | Extensión Burp | Desyncs con sintaxis *kettled*, races con `gateMode`, y ~100.000 RPS |
| **Wireshark** (`quic`, `http3`) | Análisis | Leer `SETTINGS`, versiones y frames. Requiere `SSLKEYLOGFILE` para descifrar |
| **JA4Scan-QUIC** (FoxIO) | Fingerprinting | Identifica **software y versión** de la pila QUIC desde su respuesta |
| **aioquic** / **ngtcp2** / **quiche** | Librerías | Lo que no hace nada de lo anterior: PoC a medida, 0-RTT, migración |
| **mitmproxy** | Proxy | Soporta h3; `--set http3=false` lo desactiva (y es su mitigación de QPACK) |
| `nmap` | — | <mark style="background: #FF5582A6;">**No sirve**: cero scripts NSE de QUIC/h3, cero sondas para UDP 443</mark> |

## curl: la sonda, bien usada

El 90 % del recon de h3 cabe en estos comandos. Lo que hay que tener claro es la diferencia entre los dos flags, porque es la fuente de casi todos los falsos negativos:

```shell-session
# Verificar PRIMERO que tu curl habla h3. Sin esto, todo lo demás miente.
$ curl --version | grep -o HTTP3
HTTP3

# Veredicto: falla si el handshake QUIC falla. No negocia h1/h2 por su cuenta.
$ curl -sS -o /dev/null -w '%{http_version} %{http_code}\n' --http3-only https://target.htb/
3 200

# Qué anuncia el servidor (la señal pasiva con más cobertura)
$ curl -sS -o /dev/null -D- https://target.htb/ | grep -i '^alt-svc'

# Caché de Alt-Svc en fichero: ver cómo evoluciona el anuncio entre peticiones
$ curl --alt-svc altsvc.cache https://target.htb/ && cat altsvc.cache

# Ajustar el eyeballing cuando la red es lenta y h3 "pierde" la carrera
$ curl --http3 --happy-eyeballs-timeout-ms 2000 https://target.htb/
```

| Flag | Semántica exacta (manpage 8.24.1) |
| - | - |
| `--http3` | *"Attempt HTTP/3 ... but fallback to earlier HTTP versions if the HTTP/3 connection establishment fails or is slow"* (desde 7.66.0) |
| `--http3-only` | *"with no fallback to earlier HTTP versions"*; **falla** si no hay QUIC (desde 7.88.0) |
| `--alt-svc <fichero>` | Activa el parser de `Alt-Svc` y cachea en fichero (`""` = solo en memoria) |
| `--proxy-http3` | Negocia h3 con un proxy HTTPS (desde 8.21.0). <mark style="background: #FFB8EBA6;">Marcado **experimental**</mark> |

> [!warning]+ Dos límites que condicionan el flujo de trabajo
> 1. <mark style="background: #FF5582A6;">*"curl cannot do HTTP/3 over any proxy"*</mark> — no puedes encadenar `curl --http3` a través de Burp. Para interceptar h3 necesitas el HTTP/3 Adapter, no un proxy upstream. Es la razón de que la extensión exista.
> 2. HTTP/3 **solo funciona sobre URLs `https://`**. Con `http://`, `--http3-only` da error directamente.
>
> Y sobre los backends: `ngtcp2` (+`nghttp3`) es el **único no experimental**; el soporte vía `quiche` la propia documentación de curl lo marca como `EXPERIMENTAL`. Si compilas, compila contra ngtcp2.
> Fuente: [curl manpage](https://curl.se/docs/manpage.html) y [curl — HTTP/3](https://curl.se/docs/http3.html).

## HTTP/3 Adapter: cómo meter h3 en tu flujo de Burp

Es la pieza que convierte "HTTP/3 es interesante" en "HTTP/3 es testeable". Traduce el tráfico HTTP/1.1 o HTTP/2 de **todas** las herramientas de Burp a HTTP/3 y revierte las respuestas, así que Repeater, Intruder y Scanner funcionan contra un objetivo h3-only sin que tengas que cambiar nada de tu metodología.

| Modo | Cuándo usarlo |
| - | - |
| *Explicit HTTP/3 only* | Testeo quirúrgico: **solo** las peticiones con `X-Http3: 1` van por h3. Ideal para la **matriz de protocolo** de [[06 - Evasión de WAF y CDN vía HTTP-3\|evasión]], porque controlas petición a petición |
| *Always HTTP/3 where possible* | Barrido: toda petición intenta h3 y cae a su protocolo original si falla. Para recorrer un scope entero |

Dos opciones del panel que no son cosméticas:

- **Log exchange to output** — muestra la petición original junto a la convertida. <mark style="background: #FF5582A6;">Es como verificas que por el cable salió lo que crees</mark>. Sin esto, un hallazgo de h3 no es defendible: no sabes si la petición se degradó.
- **Show unsupported origins tab** — lista los dominios cuyo handshake h3 falla. En modo *always*, es tu lista de "qué quedó sin probar".

```http
GET /admin HTTP/1.1
Host: h3-edge.target.htb
X-Http3: 1
```

## Turbo Intruder: el motor HTTP3

Ya cubierto en detalle en [[02 - Downgrade de HTTP-3 y smuggling en la conversión|downgrade]] (sintaxis kettled y escapes) y en [[05 - Race conditions sobre HTTP-3|races]] (`gateMode`). El resumen de cuándo usar qué motor, que es donde más se falla:

| Objetivo | Motor | Por qué |
| - | - | - |
| Desync / smuggling | **`BURP`** | HTTP/1.1 con reutilización de conexión **desactivada**. <mark style="background: #FF5582A6;">`AUTO` está contraindicado</mark>: reordena y multiplexa, y destruye la premisa del ataque |
| Race condition en h3 | **`HTTP3`** | Es el único con single-datagram y orquestación por QPACK |
| Fuerza bruta masiva sobre h1 | `THREADED` con `pipeline=True` | Más RPS que `AUTO`, que no soporta pipelining |
| Fuerza bruta masiva sobre h3 | `HTTP3`, ajustando `concurrentConnections` | ~100.000 RPS desde un portátil |

En Burp Community **no hay motor `AUTO`**: se ajusta cada motor a mano, subiendo cada parámetro hasta que los RPS se estancan o aparecen fallos.

## Wireshark y el descifrado de QUIC

Para leer lo que de verdad viaja —`SETTINGS`, versiones de QUIC, frames `HEADERS`, instrucciones QPACK— hace falta descifrar. El mecanismo es el mismo que con TLS clásico:

```shell-session
$ SSLKEYLOGFILE=/tmp/quic.keys curl --http3-only https://target.htb/ -o /dev/null
# Wireshark → Preferences → Protocols → TLS → (Pre)-Master-Secret log filename → /tmp/quic.keys
# Filtros útiles: quic   ·   http3   ·   quic.frame_type   ·   http3.frame_type
```

> [!danger]+ Tu Wireshark es superficie de ataque
> El disector de Wireshark **decodifica QPACK**, y por eso aparece en la lista de software vulnerable a los [[03 - QPACK - Header Accordions y agotamiento de recursos|header accordions]]: `CVE-2025-13945`, corregido en **4.6.2** y **4.4.12**. <mark style="background: #FFB86CA6;">Abrir un `.pcap` malicioso con una versión anterior lo tumba</mark>. Actualiza antes de analizar capturas de un objetivo hostil.

# Checklist de auditoría de HTTP/3

Lo que se ejecuta en un engagement, en orden:

1. **¿Hay h3?** `grep -i alt-svc` sobre todas las respuestas ya capturadas · `dig HTTPS` sobre los subdominios · `curl --http3-only` sobre los hosts vivos **y sobre los que diste por muertos por TCP**.
2. **¿Qué pila?** `JA4Scan-QUIC` + `Server` + versiones aceptadas + tokens de draft en `Alt-Svc` (un `h3-29` delata pila vieja).
3. **¿`SETTINGS` sanos?** Capturar y leer `SETTINGS_QPACK_MAX_TABLE_CAPACITY`, `SETTINGS_QPACK_BLOCKED_STREAMS` y `SETTINGS_MAX_FIELD_SECTION_SIZE`. Recordar que **anunciar** un límite no es **aplicarlo**.
4. **¿Versión vulnerable a QPACK accordions?** Contrastar la build contra la tabla de [[03 - QPACK - Header Accordions y agotamiento de recursos]]. <mark style="background: #FF5582A6;">Sin disparar el ataque</mark>.
5. **¿Hay downgrade?** Sonda de bytes de control (`foo: bar^~X-Probe:^s1`) y, si sobrevive, escalar a `Transfer-Encoding`.
6. **¿Divergencia de filtrado?** La matriz de protocolo de [[06 - Evasión de WAF y CDN vía HTTP-3]].
7. **¿0-RTT activo?** ¿Se propaga `Early-Data: 1`? ¿Devuelve `425` en endpoints sensibles?
8. **¿Controles atados a IP?** Rate limits y bloqueos frente a [[04 - 0-RTT, replay y migración de conexión|migración de conexión]].
9. **¿Hosts h3-only sin testear?** Cargarlos en Burp con el Adapter y correr el flujo normal.

# Hardening: la configuración defendible

**Lo primero, la decisión de si tener h3.** No es automático que convenga: si el borde no puede inspeccionar UDP 443, HTTP/3 es un canal sin filtrar. La recomendación honesta es <mark style="background: #8000E1A6;">o se inspecciona de verdad, o se desactiva</mark>; servirlo sin inspección porque "es más rápido" es aceptar un agujero conocido.

**Si se tiene, la configuración mínima:**

| Área | Recomendación |
| - | - |
| **Librería** | Actualizada y **fijada por versión** (`quic-go` ≥ 0.57.0, `quiche` ≥ 0.29.3, `lsquic` ≥ 4.9.0, Bun ≥ 1.4.4). Recompilar los binarios que **empotren** el runtime |
| **QPACK** | `SETTINGS_MAX_FIELD_SECTION_SIZE` fijado **y aplicado** con total acumulado durante el decodificado, incluyendo los **32 bytes por campo** del RFC 9114 §4.2.2. Limitar `SETTINGS_QPACK_BLOCKED_STREAMS` |
| **Streams** | Tope de streams concurrentes **por conexión** (mitiga [[02 - Downgrade de HTTP-3 y smuggling en la conversión\|CDN Tsunami]] y la orquestación de races) |
| **Handshake** | Emitir `Retry` bajo carga; rate limiting por prefijo de red; respetar el límite 3× |
| **0-RTT** | **Desactivado** salvo necesidad medida. Si se usa: propagar `Early-Data: 1` al back-end y devolver `425` en todo lo no idempotente |
| **Upstream** | <mark style="background: #FF5582A6;">**HTTP/2 o HTTP/3 hacia el origen, nunca HTTP/1.1**</mark> |
| **WAF** | Un solo punto de normalización para h1, h2 y h3; paridad de reglas verificada como test de regresión |

> [!success]+ La recomendación que resume el bloque
> Es la misma que cierra [[16 - Herramientas y prevención de HTTP2 Downgrading|HTTP/2 downgrading]] y la misma que James Kettle repite desde *HTTP/1.1 Must Die*: <mark style="background: #FF5582A6;">**el problema no es qué protocolo hablas con el cliente, es cuál hablas con el origen**</mark>. Un borde HTTP/3 impecable delante de un upstream HTTP/1.1 conserva todos los desyncs y además añade una pila nueva que atacar. Homogeneizar el protocolo en **toda** la cadena es, a la vez, la defensa contra el smuggling clásico y contra el de h3.

# Cierre del bloque

El hilo conductor, en una frase: <mark style="background: #8000E1A6;">HTTP/3 elimina las ambigüedades **de framing** de HTTP/1.1 y, a cambio, introduce una pila nueva con bugs de **implementación** y una superficie que casi nadie inspecciona</mark>.

- [[01 - Reconocimiento de HTTP-3 y endpoints h3-only|Recon]] — la superficie que los escáneres TCP no ven.
- [[02 - Downgrade de HTTP-3 y smuggling en la conversión|Downgrade]] — la costura h3 → h1 donde vuelve el desync.
- [[03 - QPACK - Header Accordions y agotamiento de recursos|QPACK]] — 4064:1, la clase de bug más propia de h3.
- [[04 - 0-RTT, replay y migración de conexión|0-RTT y migración]] — comportamientos documentados que rompen controles que asumen TCP.
- [[05 - Race conditions sobre HTTP-3|Races]] — agrupación mejor que el single-packet attack.
- [[06 - Evasión de WAF y CDN vía HTTP-3|Evasión]] — el protocolo como eje de testeo.

Y el prerrequisito, siempre: [[HTTP3 (QUIC)]].

## Fuentes

- [curl — manpage 8.24.1](https://curl.se/docs/manpage.html) y [curl — HTTP/3](https://curl.se/docs/http3.html) — semántica de los flags, backends y limitaciones (proxy, `https://` only)
- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (2026) · [HTTP/3 Adapter](https://github.com/t0xodile-swig/HTTP3-Adapter) · [Turbo Intruder](https://github.com/portswigger/turbo-intruder)
- [FoxIO — Header Accordions](https://foxio.io/blog/header-accordions-qpack-amplification-attacks-against-http-3-servers) (2026) — JA4Scan-QUIC y las versiones corregidas
- [RFC 9114](https://www.rfc-editor.org/rfc/rfc9114) y [RFC 9204](https://www.rfc-editor.org/rfc/rfc9204) — los `SETTINGS` y la regla de los 32 bytes
- Índice NSE de `nmap` ([nmap.org/nsedoc/scripts](https://nmap.org/nsedoc/scripts/)) — verificación de la ausencia de soporte QUIC/h3
