---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
Descripción: "Dos gadgets senior del desync: desincronizar la cola de respuestas para servir a cada usuario la respuesta de otro, y el desync inducido por pausas de temporización"
Fecha de actualización: 2026-12-24
Nota previa: "[[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]]"
Nota siguiente: "[[20 - CRLF-Powered Desync - de header injection a desync]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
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

# Cómo se llega al RQP desde otros protocolos

El response queue poisoning es un **impacto**, no un vector: lo único que necesita es un desacuerdo de frontera de petición, venga de donde venga. Los tres caminos que llevan hasta aquí, cada uno desarrollado en su nota:

| Camino | Dónde se explica |
| - | - |
| Degradación de HTTP/2 a HTTP/1.1 (**H2.CL**, **H2.TE**, CRLF en valores de cabecera) | [[14 - HTTP2 Downgrading]] y [[15 - Más vulnerabilidades HTTP2]] |
| Desacuerdo a nivel de conexión (**0.CL**, **CL.0**, doble desync) | [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]] |
| Inyección de CRLF en la petición **upstream** | [[20 - CRLF-Powered Desync - de header injection a desync]] |
| **Framing de la respuesta que el backend reenvía sin tocar** (`CVE-2026-119348`) | Abajo |

> [!info]+ El cuarto camino: la aplicación reenvía una respuesta ajena sin revisar su framing
> [`GHSA-pc58-hwjq-p385`](https://github.com/advisories/GHSA-pc58-hwjq-p385) (`CVE-2026-119348`, **medium**, CVSS 4.0 de **6.3**, nov 2026) es un ejemplo limpio de que el desacuerdo no tiene por qué nacer en la **petición**. Afecta a Next.js self-hosted `>= 16.0.0, <= 16.4.4` (parche 16.4.5) y `<= 15.5.28` (parche 15.5.29).
>
> El patrón: un *route handler* del App Router —o la caché de `fetch`— que devuelve **tal cual** una respuesta obtenida de un upstream puede emitir una respuesta cuyo *"declared framing does not match the body actually sent"*. Si esa aplicación está detrás de un proxy inverso HTTP/1.1 que permite encolado de respuestas, <mark style="background: #8000E1A6;">una respuesta upstream manipulada desincroniza las respuestas **entre clientes**</mark>: inyección de respuesta y divulgación de las respuestas de otros usuarios. Que es exactamente el impacto de esta nota, alcanzado por el otro extremo.
>
> Lo aprovechable en una auditoría: <mark style="background: #FF5582A6;">todo endpoint que haga de proxy hacia un tercero es candidato</mark> —un `/api/proxy?url=`, un webhook que reenvía, un agregador—, y la primitiva para manipular el upstream suele ser una [[01 - Introducción a SSRF|SSRF]] que ya tengas descartada por «no leo la respuesta». Aquí no hace falta leerla: basta con controlar su framing.

El último es el más relevante para el RQP: la investigación de 2026 demostró que <mark style="background: #FFB86CA6;">un simple `%0d%0a%0d%0a` en la URL basta para colar una petición entera en la cola</mark>, y que el payload se puede entregar **desde un navegador**. La variante que resuelve el *stacked-response problem* sin necesitar volumen —el **dangling byte**— está en [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator]].

<mark style="background: #FF5582A6;">La defensa correcta es siempre la misma: que el front-end **rechace** la petición ambigua, no que intente "arreglarla"</mark> — normalizar y reenviar es lo que crea la discrepancia.

> [!warning]+ Detección y ética
> El response queue poisoning se confirma pidiendo repetidamente un recurso neutro y observando respuestas **que no te corresponden**; en cuanto veas datos ajenos, **para** y reporta — seguir recolectando sesiones reales es acceso no autorizado. El pause-based necesita control fino del socket (la extensión `HTTP Request Smuggler` y `turbo intruder` lo soportan). Igual que con [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|0.CL/CL.0]]: sin gadget demostrado, es ruido.

> [!info]+ Fuentes
> - [PortSwigger — Response queue poisoning](https://portswigger.net/web-security/request-smuggling/advanced/response-queue-poisoning)
> - [James Kettle — HTTP/2: The Sequel is Always Worse (2021)](https://portswigger.net/research/http2)
> - [James Kettle — HTTP/1.1 Must Die (2025)](https://portswigger.net/research/http1-must-die)
