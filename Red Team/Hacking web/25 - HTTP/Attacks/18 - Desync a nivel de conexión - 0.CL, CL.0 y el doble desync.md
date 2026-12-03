---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
Descripción: "La frontera 2025 del smuggling: desyncs que no dependen del conflicto CL/TE sino de que un extremo ignore el cuerpo por completo, y el doble desync que hace explotable el 0.CL"
Fecha de actualización: 2026-12-03
Nota previa: "[[17 - Client-side desync y browser-powered desync]]"
Nota siguiente: "[[19 - Response queue poisoning y pause-based desync]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---
---

La taxonomía clásica ([[07 - CL.TE|CL.TE]], [[09 - TE.CL|TE.CL]], [[08 - TE.TE|TE.TE]]) asume que **ambos** extremos intentan leer un cuerpo, y el bug está en *cómo* calculan su longitud. La familia **0.CL / CL.0** rompe esa premisa: <mark style="background: #ADCCFFA6;">uno de los extremos decide que la petición **no tiene cuerpo** (longitud 0) mientras el otro sí lo lee</mark>. Es el núcleo de *HTTP/1.1 Must Die: The Desync Endgame* (Kettle, Black Hat USA y DEF CON 2025), y resucita como explotables vectores que se daban por muertos.

# CL.0 — el back-end ignora el Content-Length

En **CL.0**, el front-end respeta tu `Content-Length`, pero el back-end lo trata como `0` y asume que la petición termina en las cabeceras. Tu cuerpo queda huérfano y se convierte en el **principio de la siguiente** petición.

```http
POST /static/image.png HTTP/1.1
Host: victim.htb
Content-Length: 34

GET /admin HTTP/1.1
Host: victim.htb

```

Ocurre en rutas donde el back-end **no espera cuerpo**: ficheros estáticos, endpoints que redirigen antes de leer el body, servidores que para ciertos métodos o paths descartan el `Content-Length`. <mark style="background: #FFB86CA6;">La clave operativa es encontrar el endpoint "ciego al cuerpo"</mark>: no todas las rutas del mismo host se comportan igual, y ahí está el arte.

# 0.CL — el front-end ignora el cuerpo

El inverso: el **front-end** no ve cuerpo (longitud 0) y reenvía sólo las cabeceras, pero el **back-end** espera leer un `Content-Length`. El back-end se queda esperando bytes que el front-end nunca manda → <mark style="background: #FFB86CA6;">la conexión upstream se bloquea (deadlock)</mark>. Por eso el 0.CL se consideró **inexplotable** durante años: cuelga el socket en vez de contaminar peticiones.

# El doble desync — lo que lo cambió todo (2025)

La aportación de 2025 de Kettle fue convertir el 0.CL inútil en un CL.0 explotable mediante un **doble desync** encadenado en dos peticiones:

1. La **primera** petición induce el estado 0.CL y deja la conexión en un punto controlado.
2. La **segunda** se construye para que, sobre esa conexión ya desincronizada, el patrón se reinterprete como un **CL.0** — que sí permite anteponer un prefijo a la víctima.

<mark style="background: #8000E1A6;">Es decir: no atacas una petición, atacas la **máquina de estados de la conexión**, moviéndola entre estados hasta uno explotable.</mark>

> [!important]+ El truco del header Expect
> Kettle descubrió que enviar un `Expect: 100-continue` válido dispara un **0.CL** en una cantidad sorprendente de servidores y CDNs, porque muchos mal gestionan el flujo `100 Continue`. En el *endgame* aparecen casos reales con `Expect` en **T-Mobile, GitLab, Netlify (CDN) y Akamai (CDN)**. <mark style="background: #FF5582A6;">Probar `Expect: 100-continue` es hoy una de las sondas de desync de mayor ratio señal/ruido.</mark>

```http
POST / HTTP/1.1
Host: victim.htb
Expect: 100-continue
Content-Length: 39

GET /robots.txt HTTP/1.1
Host: victim.htb

```

# Por qué esta familia importa tanto

- <mark style="background: #FFB86CA6;">No depende del conflicto CL/TE</mark>, así que sobrevive a los parches y WAFs que ya normalizan `Transfer-Encoding`.
- Es **connection-level**: combina con [[17 - Client-side desync y browser-powered desync|client-side desync]] para entregarse desde el navegador.
- La tesis de Kettle es estructural: HTTP/1.1 tiene fronteras de petición **ambiguas por diseño** y no se puede parchear bug a bug; <mark style="background: #FFB86CA6;">la mitigación de fondo es mover las conexiones upstream a HTTP/2 extremo a extremo</mark>, donde la longitud es explícita por frame.

> [!warning]+ Metodología y tooling
> Esto **no** se caza a mano con fiabilidad. La extensión `HTTP Request Smuggler` (Burp, de PortSwigger) incorporó las sondas 0.CL/CL.0 y el `Expect` tras la publicación de 2025; los labs del *Desync Endgame* están en la Web Security Academy. Confirma siempre el impacto con un *gadget* real (robo de petición, bypass de control de acceso a `/admin`) antes de reportar — un desync "detectado" sin gadget es ruido.

> [!info]+ Fuentes
> - [James Kettle — HTTP/1.1 Must Die: The Desync Endgame (2025)](https://portswigger.net/research/http1-must-die)
> - [Whitepaper Black Hat USA 2025 (PDF)](https://portswigger.net/kb/papers/dzmxreq/http1-must-die.pdf)
> - [PortSwigger blog — What this means for AppSec leadership](https://portswigger.net/blog/http-1-1-must-die-what-this-means-for-appsec-leadership)
