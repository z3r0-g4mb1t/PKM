---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H3
Descripción: "HTTP/3 no arregla las race conditions: las hace más explotables, con dos técnicas de agrupación que superan al single-packet attack y ~100.000 RPS desde un portátil"
Fecha de actualización: 2026-12-18
Nota previa: "[[04 - 0-RTT, replay y migración de conexión]]"
Nota siguiente: "[[06 - Evasión de WAF y CDN vía HTTP-3]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Explotar una race condition remota es un problema de **agrupación**: hay que conseguir que N peticiones lleguen al servidor dentro de la ventana en la que el estado todavía no se ha actualizado. La respuesta canónica a ese problema es el [[02 - El single-packet attack (modernización 2023)|single-packet attack]] de James Kettle: meter el final de 20-30 peticiones HTTP/2 en **un solo paquete TCP**, eliminando el jitter de red. <mark style="background: #ADCCFFA6;">HTTP/3 permite hacerlo mejor</mark>, y el nombre de la investigación que lo demostró lo resume: *HTTP/3 won't save you from TOCTOU vulnerabilities*.

Los fundamentos (qué es un TOCTOU, qué patrones de aplicación son vulnerables, cómo se detectan) están en [[00 - Fundamentos de Race Conditions (TOCTOU)]]. Esta nota cubre **solo** lo que cambia al llevarlo a HTTP/3.

# Por qué HTTP/3 mejora la agrupación

El single-packet attack sobre HTTP/2 depende de que los `frames` finales de todas las peticiones quepan en un paquete TCP y salgan juntos. Funciona muy bien, pero arrastra dos limitaciones de TCP:

1. **Head-of-line blocking de transporte**: si se pierde un segmento, TCP retiene todo lo posterior. En una race eso no solo retrasa: **desordena** el grupo.
2. **El cuello del MTU**: cabe lo que cabe en un segmento, y HTTP/2 gasta bytes en HPACK y en el framing.

QUIC ataca ambas. Los streams son independientes a nivel de transporte, así que una pérdida no reordena el grupo entero, y <mark style="background: #FFB8EBA6;">el control del datagrama es más fino</mark>. De ahí salen las dos técnicas nuevas.

## Técnica 1 — Single Datagram Attack

La traslación directa del single-packet attack a QUIC: empaquetar las peticiones de modo que lleguen **en un único datagrama UDP**. Como cada petición HTTP/3 vive en su propio stream y QUIC permite meter frames de varios streams en un mismo datagrama, el servidor recibe todo el grupo <mark style="background: #FFB86CA6;">en una sola lectura del socket</mark> — no hay forma de que la red los separe.

Procede del paper *QUIC-er Races: HTTP/3 won't save you from TOCTOU vulnerabilities* ([Springer, International Journal of Information Security](https://link.springer.com/article/10.1007/s10207-026-01258-6)).

## Técnica 2 — Orquestación server-side vía QPACK blocked streams

La más ingeniosa, porque usa un mecanismo del protocolo **en contra de sí mismo**. Recuerda de [[HTTP3 (QUIC)|QPACK]] que un stream queda **bloqueado** si su `HEADERS` referencia una entrada de la tabla dinámica que aún no ha llegado por el *encoder stream*.

El abuso: <mark style="background: #8000E1A6;">mandas N peticiones que referencian una entrada que todavía no has insertado, el servidor las deja a todas **bloqueadas y en espera**, y luego envías la inserción que las desbloquea de golpe</mark>. El propio servidor agrupa las peticiones por ti, y las libera en el mismo instante.

Es un salto cualitativo sobre el single-packet attack: ya no dependes de la red para la sincronización, sino del *scheduler* del servidor. Por eso la investigación la presenta como la que da **mejor agrupación para ventanas de race más pequeñas**. Procede de la charla *Chaos by Design* (Black Hat USA 2026, [slides](https://i.blackhat.com/BH-USA-26/Presentations/BHUS26-Chatzoglou-Chaos-by-Design-Slides.pdf)); el trabajo académico relacionado es *Orchestrated Chaos: Transforming Stochastic Race Conditions into Deterministic Exploits* ([arXiv 2612.14634](https://arxiv.org/pdf/2612.14634)).

> [!warning]+ Requisito que condiciona todo
> La técnica 2 **solo funciona si el servidor soporta la tabla dinámica de QPACK**. Recuerda que `SETTINGS_QPACK_MAX_TABLE_CAPACITY` tiene <mark style="background: #FFB8EBA6;">**valor por defecto 0**</mark>, es decir, tabla dinámica desactivada. Antes de intentarlo, lee los `SETTINGS` del servidor: si anuncia capacidad 0, esta técnica no aplica y toca caer a la 1. Turbo Intruder hace esta comprobación por ti y la usa *"only if the server supports it"*.

# Cómo se ejecuta: Turbo Intruder con el motor HTTP3

Ambas técnicas vienen integradas en el **sistema de gates** que ya conoces de Turbo Intruder, y el motor **elige la técnica automáticamente**. El script de referencia:

```python
# race-http3.py — estructura del ejemplo oficial
def queueRequests(target, wordlists):
    engine = RequestEngine(endpoint=target.endpoint,
                           concurrentConnections=1,
                           engine=Engine.HTTP3,
                           gateMode='auto')   # selecciona la técnica correcta

    for i in range(20):
        engine.queue(target.req, gate='race1')

    engine.openGate('race1')

def handleResponse(req, interesting):
    table.add(req)
```

Las piezas que importan y por qué:

| Parámetro | Para qué |
| - | - |
| `engine=Engine.HTTP3` | <mark style="background: #FF5582A6;">Obligatorio: las dos técnicas **solo** existen en este motor</mark> |
| `gateMode='auto'` | Deja que elija entre single-datagram y QPACK blocked streams. Ponle un valor explícito para **forzar** una |
| `concurrentConnections=1` | Una race necesita que todo viaje por la **misma** conexión |
| `gate='race1'` + `openGate()` | El patrón de siempre: encolar sin enviar, y liberar todo de golpe |

El flujo operativo es idéntico al de HTTP/2: identificas el endpoint con estado compartido, encolas 20-30 copias, abres la puerta y buscas en `table` dos respuestas que **no deberían coexistir** (dos `200` donde solo cabía un uso del cupón, dos confirmaciones del mismo token).

# El otro uso: fuerza bruta a velocidad absurda

La misma pila sirve para lo contrario de una race: **volumen**. Las cifras que reporta la investigación, medidas:

| Escenario | RPS |
| - | - |
| HTTP/1.1 (del trabajo *Embracing the Billion Request Attack*) | ~30.000 |
| HTTP/3 desde un **portátil por WiFi** | <mark style="background: #FFB86CA6;">~100.000</mark> |
| HTTP/3 desde una instancia cloud en la misma región que el objetivo | ~180.000 |

Un millón de peticiones en diez segundos, por WiFi. Eso cambia el cálculo de qué es forzable: espacios de clave que descartabas por inviables ([[13 - Session IDs débiles|session IDs cortos]], OTP de 6 dígitos, tokens de reset) vuelven a estar sobre la mesa.

```python
# Truco de rendimiento del propio autor: minimizar el tamaño de la respuesta
# (menos bytes de vuelta = más RPS). Dos vías:
#   1) usar HEAD en vez de GET
#   2) pedir un solo byte con Range
```
```http
GET / HTTP/1.1
Range: bytes=-1
```

> [!danger]+ 100.000 RPS es una denegación de servicio
> Esto no es una advertencia formal. <mark style="background: #FF5582A6;">A 100.000 RPS tumbas la mayoría de los objetivos</mark>, y en bug bounty eso te saca del programa y puede tener consecuencias legales. Para una race condition **no necesitas volumen**: necesitas 20-30 peticiones bien agrupadas. Usa `concurrentConnections=1` y encola decenas, no millones. El modo de alto RPS es para laboratorio propio o para engagements con autorización explícita de carga.

# Qué buscar en el objetivo

Las race conditions de HTTP/3 no son bugs nuevos de la aplicación: son **los mismos** bugs, ahora alcanzables. La lista de candidatos no cambia:

- Canje de cupones, códigos promocionales y saldos.
- Límites de uso ("3 intentos", "1 voto", "un envío").
- Flujos multi-paso donde una comprobación y su efecto no son atómicos ([[14 - Variables de sesión compartidas - bypass de autenticación|session puzzling]] tiene el mismo olor).
- Operaciones de transferencia o retirada de fondos.
- Invitaciones, registros con el mismo email, reservas del mismo recurso.

<mark style="background: #FF5582A6;">Lo que cambia es que si antes probaste una race por HTTP/2 y no entró, merece reintentarla por HTTP/3</mark>: una ventana demasiado estrecha para el single-packet attack puede ser alcanzable con la orquestación por QPACK.

# Defensa

La mitigación de una race condition sigue siendo de aplicación, no de transporte ([[03 - Detección, prevención y arsenal de Race Conditions|ver prevención]]): transacciones atómicas, bloqueos a nivel de base de datos, idempotencia por clave. <mark style="background: #8000E1A6;">Ninguna mitigación de red arregla un TOCTOU</mark> — y esa es exactamente la tesis del paper: HTTP/3 no te salva, solo hace más evidente que nunca te salvó el transporte.

Lo que sí ayuda en el borde: limitar streams concurrentes por conexión, y limitar los *blocked streams* de QPACK (`SETTINGS_QPACK_BLOCKED_STREAMS`), que es lo que habilita la técnica 2.

## Fuentes

- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (23-sep-2026) — motor `HTTP3`, `gateMode`, script `race-http3.py` y las cifras de RPS
- [QUIC-er Races: HTTP/3 won't save you from TOCTOU vulnerabilities](https://link.springer.com/article/10.1007/s10207-026-01258-6) — *Int. J. Inf. Secur.* — origen del Single Datagram Attack
- [Chaos by Design](https://i.blackhat.com/BH-USA-26/Presentations/BHUS26-Chatzoglou-Chaos-by-Design-Slides.pdf) — Black Hat USA 2026 — orquestación vía QPACK blocked streams · [Orchestrated Chaos (arXiv 2612.14634)](https://arxiv.org/pdf/2612.14634)
- [The Single-Packet Attack](https://portswigger.net/research/the-single-packet-attack-making-remote-race-conditions-local) y [Embracing the Billion Request Attack](https://portswigger.net/research/turbo-intruder-embracing-the-billion-request-attack) — James Kettle, PortSwigger — la línea base que estas técnicas superan
