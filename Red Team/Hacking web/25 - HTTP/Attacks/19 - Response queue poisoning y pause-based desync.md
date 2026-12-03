---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
Descripción: "Dos gadgets senior del desync: desincronizar la cola de respuestas para servir a cada usuario la respuesta de otro, y el desync inducido por pausas de temporización"
Fecha de actualización: 2026-12-03
Nota previa: "[[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]]"
Nota siguiente: ""
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---
---

Un desync no sólo sirve para anteponer un prefijo. Dos técnicas lo convierten en algo más grave y más difícil de detectar: el **response queue poisoning** (desincronizar la correspondencia petición↔respuesta) y el **pause-based desync** (inducir la desincronización con la temporización, no con las cabeceras). Ambas viven en la investigación de PortSwigger posterior al smuggling clásico y cierran el bloque de desyncs modernos.

# Response queue poisoning — robar respuestas, no peticiones

En HTTP/1.1 sobre una conexión keep-alive, el cliente asume que <mark style="background: #ADCCFFA6;">la respuesta *n*-ésima corresponde a la petición *n*-ésima</mark>: no hay identificadores, sólo **orden**. Si consigues que el back-end genere **una respuesta de más** (o de menos) respecto a lo que el front-end espera, la cola se desalinea: a partir de ahí, <mark style="background: #FFB86CA6;">cada usuario recibe la respuesta destinada al usuario **anterior**</mark>.

El gadget típico: un desync que cuela una petición completa extra ("smuggled") hacia el back-end. El back-end produce **dos** respuestas para lo que el front-end contó como **una** petición de víctima; la respuesta sobrante queda en cola y se sirve a la siguiente persona.

```mermaid
sequenceDiagram
    participant V as Víctima
    participant F as Front-end
    participant B as Back-end
    V->>F: GET /cuenta (autenticado)
    F->>B: GET /cuenta  + petición smuggled oculta
    B-->>F: Respuesta A (tu smuggled)
    B-->>F: Respuesta B (/cuenta de la víctima)
    F-->>V: Respuesta A  ← desalineado
    Note over F,V: La respuesta B (datos de la víctima)<br/>queda en cola para el ATACANTE
```

<mark style="background: #FFB86CA6;">El impacto es demoledor</mark>: abres una conexión, mandas peticiones vacías y vas recogiendo, una tras otra, <mark style="background: #FFB86CA6;">las respuestas autenticadas de otros usuarios</mark> —páginas de perfil, tokens CSRF, cookies en `Set-Cookie`— sin tocar sus sesiones. Es robo pasivo y continuo mientras la conexión siga envenenada. <mark style="background: #8000E1A6;">A diferencia del prefijo clásico, aquí no inyectas nada en la víctima: le robas lo que el servidor le iba a devolver.</mark>

# Pause-based desync — la frontera la marca el reloj

El **pause-based desync** no depende de un conflicto CL/TE en el texto, sino de **cuándo** llegan los bytes. Muchos servidores aplican *timeouts* parciales: si envías las cabeceras y **pausas** antes del cuerpo, algunos front-ends deciden que la petición ya terminó y la reenvían, mientras el back-end sigue esperando el cuerpo. Cuando reanudas el envío, esos bytes se interpretan como una **nueva** petición en el back-end.

```text
1) Envías:  POST /x HTTP/1.1 ⏎ Host: ... ⏎ Content-Length: 50 ⏎⏎
2) PAUSA ~ varios segundos  → el front-end reenvía/da por cerrada la petición
3) Reanudas: GET /admin HTTP/1.1 ...  → el back-end lo ve como petición independiente
```

Es especialmente útil contra **servidores sin front-end** (igual que el [[17 - Client-side desync y browser-powered desync|CSD]]) y contra configuraciones donde el conflicto de cabeceras ya está parcheado pero la gestión de *read timeouts* sigue siendo divergente. <mark style="background: #FF5582A6;">La temporización es un canal que los WAFs y normalizadores de cabeceras no inspeccionan.</mark>

# El ángulo HTTP/2: H2.CL y H2.TE

HTTP/2 es binario y delimita la longitud **por frame**, así que es inmune al CL/TE... hasta que el front-end **degrada a HTTP/1.1** para hablar con el back-end (ver [[14 - HTTP2 Downgrading|HTTP/2 downgrading]] y [[15 - Más vulnerabilidades HTTP2|más vulnerabilidades HTTP/2]]). En ese momento reaparecen:

| Vector | Qué inyectas en la petición HTTP/2 | Qué pasa al degradar a HTTP/1.1 |
| - | - | - |
| **H2.CL** | un `content-length` que **miente** respecto al tamaño real del frame | el back-end honra ese CL falso → desync |
| **H2.TE** | un `transfer-encoding: chunked` | el back-end reintroduce el parsing chunked → desync |
| **CRLF en valores** | `\r\n` dentro de un valor/nombre de cabecera h2 (h2 no usa CRLF como separador) | al reescribir a h1 se convierte en **división de cabeceras** → request splitting |

<mark style="background: #FFB86CA6;">La defensa correcta es que el front-end **rechace** peticiones h2 con `content-length`/`transfer-encoding` o CRLF en los valores, no que intente "arreglarlas"</mark>.

> [!warning]+ Detección y ética
> El response queue poisoning se confirma pidiendo repetidamente un recurso neutro y observando respuestas **que no te corresponden**; en cuanto veas datos ajenos, **para** y reporta — seguir recolectando sesiones reales es acceso no autorizado. El pause-based necesita control fino del socket (la extensión `HTTP Request Smuggler` y `turbo intruder` lo soportan). Igual que con [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|0.CL/CL.0]]: sin gadget demostrado, es ruido.

> [!info]+ Fuentes
> - [PortSwigger — Response queue poisoning](https://portswigger.net/web-security/request-smuggling/advanced/response-queue-poisoning)
> - [James Kettle — HTTP/2: The Sequel is Always Worse (2021)](https://portswigger.net/research/http2)
> - [James Kettle — HTTP/1.1 Must Die (2025)](https://portswigger.net/research/http1-must-die)
