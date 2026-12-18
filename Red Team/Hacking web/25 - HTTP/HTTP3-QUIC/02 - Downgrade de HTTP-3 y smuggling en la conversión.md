---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H3
  - HTTP/Request-Smuggling
Descripción: "El borde habla HTTP/3 y el origen HTTP/1.1: en esa traducción reaparecen la inyección de cabeceras y el desync que h3 había eliminado"
Fecha de actualización: 2026-12-18
Nota previa: "[[01 - Reconocimiento de HTTP-3 y endpoints h3-only]]"
Nota siguiente: "[[03 - QPACK - Header Accordions y agotamiento de recursos]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Es la misma historia que con [[14 - HTTP2 Downgrading|HTTP/2]], un escalón más arriba. HTTP/3 es inmune al desync clásico porque <mark style="background: #ADCCFFA6;">no tiene `Transfer-Encoding` (RFC 9114 §4.1 lo prohíbe) y la longitud del cuerpo la lleva el framing binario de los `DATA` frames</mark>. No hay dos formas de declararla, luego no hay discrepancia posible. Pero casi nadie habla h3 extremo a extremo: el CDN lo termina en el borde y **reescribe** a HTTP/1.1 o HTTP/2 hacia el origen. <mark style="background: #FFB86CA6;">En esa traducción el atacante recupera todo lo que h3 le había quitado</mark>.

# Por qué la conversión h3 → h1 es más frágil que la de h2 → h1

Un traductor h2 → h1 ya era delicado. El de h3 lo es más, por tres razones acumulativas:

1. **Más código nuevo.** La pila QUIC + QPACK + HTTP/3 del borde es, en la mayoría de productos, el componente **más joven** del camino de la petición. Menos años de fuzzing que el parser HTTP/1.1 de `nginx`.
2. **Dos saltos de representación.** Muchos despliegues hacen h3 → h2 → h1, o h3 → h1 pasando por un normalizador intermedio. <mark style="background: #FFB8EBA6;">Cada salto es una oportunidad de que alguien valide algo que el siguiente reinterpreta</mark>.
3. **El mismo pecado original de h2.** HTTP/3 es binario, así que un valor de cabecera **puede contener `\r\n`** sin que signifique nada. El RFC 9114 §4.2.1 obliga a rechazar esos campos, exactamente igual que el [RFC 9113 §8.2.1](https://www.rfc-editor.org/rfc/rfc9113#section-8.2.1) obliga en HTTP/2. Y exactamente igual que en HTTP/2, **hay implementaciones que no lo hacen**.

<mark style="background: #8000E1A6;">La consecuencia es que los tres vectores de [[15 - Más vulnerabilidades HTTP2|H2.TE por inyección de CRLF]] —en el valor de la cabecera, en el nombre y en los pseudo-headers— se trasladan tal cual a HTTP/3</mark>. Lo que cambia es el tooling, porque escribir esos bytes por el cable exige hablar QUIC.

# H3.TE y H3.CL: los dos moldes

Si el borde arrastra a HTTP/1.1 una cabecera que en h3 no debería existir o no debería tener ese valor, el patrón es idéntico a los de siempre:

| Vector | Qué cuelas en la petición h3 | Qué pasa al degradar |
| - | - | - |
| **H3.TE** | Un `transfer-encoding: chunked` (prohibido en h3) o un `\r\nTransfer-Encoding: chunked` dentro de un valor | El origen, en h1, da precedencia al `TE` → la petición termina en el chunk `0` y lo que sigue es una petición nueva |
| **H3.CL** | Un `content-length` que **miente** sobre el tamaño real de los `DATA` frames | El borde arrastra el CL falso y el origen lo honra → frontera desplazada |
| **CRLF en pseudo-header** | `\r\n` dentro de `:method`, `:path` o `:authority` | Al reconstruir la request line, el `\r\n` **parte** el bloque de cabeceras → inyección arbitraria |

Ese tercer caso merece subrayarse: <mark style="background: #FF5582A6;">los pseudo-headers suelen seguir un camino de validación distinto al de las cabeceras normales</mark>, y es donde la comprobación de CRLF falta más a menudo. Si inyectas en `:authority` no solo abres smuggling — también envenenas enrutamiento y [[09 - Web Cache Poisoning por Host Header|cache key]], porque `:authority` **es** el `Host`.

# Cómo se escribe eso: Turbo Intruder y la sintaxis *kettled*

Aquí es donde la teoría se vuelve ejecutable. Turbo Intruder incorpora un motor `HTTP3` que acepta la **sintaxis kettled**: escribes la petición en formato HTTP/1.1 legible y el motor la traduce a frames h3, respetando los bytes raros que tú marques.

```python
# turbo-intruder: desync probe sobre HTTP/3
def queueRequests(target, wordlists):
    engine = RequestEngine(endpoint=target.endpoint,
                           concurrentConnections=1,
                           engine=Engine.HTTP3)
    engine.queue(target.req, kettled=True)

def handleResponse(req, interesting):
    table.add(req)
```

La traducción implícita que hace el motor, y que **tienes que tener en la cabeza** para no equivocarte:

| Pseudo-header | De dónde sale |
| - | - |
| `:method` y `:path` | De la **request line** estilo HTTP/1.1 que escribes |
| `:authority` y `:scheme` | Del **target** de la petición, no del texto |

Por eso <mark style="background: #FFB8EBA6;">la cabecera `Host` se puede **omitir** con el motor `HTTP3`</mark>: el `:authority` ya viene implícito. Y para **sobrescribir** un pseudo-header, se escribe como si fuera una cabecera más:

```http
GET / HTTP/1.1
:scheme: httpx
:authority: intranet.example.com
```

Ese `:authority: intranet.example.com` es la sonda de bypass de enrutamiento: hace que el borde reciba un `:authority` distinto del SNI de la conexión QUIC.

## Los escapes: cómo se cuela un `\r\n` por una conexión binaria

El problema práctico de inyectar CRLF en h3 es que no puedes "escribir `\r\n`" en un editor: QUIC no usa CRLF como separador, así que necesitas una forma de pedir **el byte exacto**. La sintaxis kettled lo resuelve con escapes:

| Carácter | Escape |
| - | - |
| `CRLF` | `^~` |
| Espacio | `^s` |
| `CR` | `^r` |
| `LF` | `^n` |
| `NUL` | `^0` |
| Byte hex arbitrario (ej. `0x02`) | `^x02` |
| Un `^` literal | `^^` |

Con eso, la sonda canónica de inyección de cabecera en el downgrade queda así:

```http
GET / HTTP/1.1
foo: bar^~Transfer-Encoding:^schunked
```

Léelo byte a byte: la cabecera `foo` lleva el valor `bar`, luego un **CRLF real** (`^~`), luego el texto `Transfer-Encoding:`, luego un **espacio real** (`^s`), luego `chunked`. Para HTTP/3 eso es **un solo campo** con un valor que contiene bytes de control — legal en el cable, ilegal según el RFC. <mark style="background: #FFB86CA6;">Si el borde no valida y reescribe tal cual, el origen recibe dos cabeceras y una de ellas es un `Transfer-Encoding: chunked` que tú pusiste de la nada</mark> → H3.TE.

> [!warning]+ Qué está demostrado y qué no
> La investigación que publica esta sintaxis presenta el ejemplo como **un intento de inyección**, no como un exploit confirmado contra un objetivo concreto: no nombra productos vulnerables ni CVEs. Es una **primitiva de testeo**, no una vulnerabilidad conocida. Dicho de otro modo: <mark style="background: #FF5582A6;">el campo está abierto y sin arar</mark> — la sintaxis existe, el patrón es el mismo que funcionó en h2, y nadie ha publicado un barrido sistemático. Eso es precisamente lo interesante para bug bounty, y también la razón de no afirmar impacto sin haberlo visto.
> Fuente: [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey (PortSwigger), 23-sep-2026.

# Metodología de caza

1. **Confirma que hay downgrade.** Si el objetivo responde por h3 pero el `Server`, el comportamiento de `TRACE` o los tiempos cambian respecto a h2, hay traducción. Señal directa: una cabecera de proxy (`Via`, `X-Forwarded-*`) que aparece solo por un protocolo.
2. **Prueba la validación de bytes de control.** Manda `foo: bar^~X-Probe:^s1` y mira si el origen refleja `X-Probe` como cabecera real (un endpoint de eco, un error verboso, un `Via` que la copie). Es la versión inofensiva del test.
3. **Escala a `Transfer-Encoding` y `Content-Length`.** Solo si el paso 2 confirma que el CRLF sobrevive.
4. **Prueba los pseudo-headers aparte.** `:method`, `:path` y `:authority` por separado: validan por caminos distintos.
5. **Confirma con un gadget**, nunca con la sola detección. Un desync "detectado" sin robo de petición, bypass de control de acceso o envenenamiento de caché es ruido — la misma regla que en [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|0.CL/CL.0]].

> [!danger]+ No uses el motor AUTO para desyncs
> Turbo Intruder trae también un motor `AUTO` que elige la versión más alta disponible y auto-ajusta parámetros. Para ataques de desync **está contraindicado**: la recomendación es usar el motor `BURP`, que habla HTTP/1.1 **con reutilización de conexión desactivada**. Un desync necesita control exacto de qué viaja por qué socket; un motor que reordena y multiplexa por ti <mark style="background: #FF5582A6;">destruye la premisa del ataque</mark> y te da falsos negativos. El `AUTO` tampoco soporta pipelining de HTTP/1.1, así que para fuerza bruta sobre h1 el motor `THREADED` con `pipeline=True` suele dar más RPS.

# El ángulo de disponibilidad: CDN Tsunami

Un efecto colateral de la conversión que no es smuggling sino **amplificación**. HTTP/3 permite al cliente abrir muchos streams concurrentes muy baratos sobre una sola conexión UDP; si el borde traduce cada uno a una conexión o petición HTTP/1.1 **separada** hacia el origen, <mark style="background: #FFB86CA6;">el atacante convierte poco tráfico en mucho trabajo para el origen</mark>, usando al CDN como multiplicador. El trabajo *CDN Tsunami: Exploiting HTTP/3-HTTP/1.1 Conversion for DoS Attacks* ([arXiv 2607.26589](https://arxiv.org/pdf/2607.26589), preprint 2026) documenta el patrón contra cadenas CDN reales.

Es la misma familia de razonamiento que el [[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset|DoS de HTTP/2]]: el coste de crear trabajo es asimétrico entre cliente y servidor. Para un pentest, el entregable **no** es lanzarlo: es documentar que la cadena convierte sin límite de concurrencia por conexión.

# Defensa

- <mark style="background: #FF5582A6;">**HTTP/3 o HTTP/2 extremo a extremo**</mark>. La recomendación de fondo no cambia desde *HTTP/1.1 Must Die*: el problema es tener HTTP/1.1 **upstream**, no tener h3 delante.
- Si el downgrade es inevitable, el borde debe **validar estrictamente** y **rechazar** —no "arreglar"— toda petición h3 con `CR`, `LF` o `NUL` en nombres o valores de campo, con `transfer-encoding` presente, o con un `content-length` que no case con los `DATA` frames.
- **Limitar streams concurrentes por conexión** y la tasa de conversión h3 → h1 en el borde (mitiga el CDN Tsunami).
- Verificar que la validación cubre **los pseudo-headers**, no solo las cabeceras normales. Es el hueco recurrente.

## Fuentes

- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (2026) — motor `HTTP3`, sintaxis kettled, tabla de escapes y la advertencia sobre `AUTO`
- [RFC 9114 §4.1 y §4.2.1 — HTTP/3 message framing y field validity](https://www.rfc-editor.org/rfc/rfc9114#section-4.1) — prohibición de `Transfer-Encoding` y de bytes de control en campos
- [CDN Tsunami: Exploiting HTTP/3-HTTP/1.1 Conversion for DoS Attacks](https://arxiv.org/pdf/2607.26589) — preprint 2026 — amplificación por conversión de protocolo
- [James Kettle — HTTP/1.1 Must Die](https://portswigger.net/research/http1-must-die) (2025) — la tesis de fondo sobre el upstream
