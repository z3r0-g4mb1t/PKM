---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
Descripción: "El desync que no necesita proxy intermedio: la desincronización ocurre en la conexión del propio navegador de la víctima, disparada desde una web atacante"
Fecha de actualización: 2026-12-03
Nota previa: "[[16 - Herramientas y prevención de HTTP2 Downgrading]]"
Nota siguiente: "[[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---
---

El [[06 - Introducción a HTTP Request Smuggling|smuggling clásico]] (CL.TE/TE.CL) tiene un requisito que lo limita: necesita una **conexión keep-alive compartida** entre un front-end y un back-end, y que las peticiones de varias víctimas viajen por ese mismo socket. Sin proxy intermedio —un servidor que habla HTTP directamente con el cliente— no hay socket compartido y el ataque "no aplica". <mark style="background: #ADCCFFA6;">El **client-side desync (CSD)** rompe esa limitación: la desincronización se provoca en la conexión entre el **navegador de la víctima** y el servidor, no entre dos servidores</mark>. Es la contribución de James Kettle en *Browser-Powered Desync Attacks* (2022) y es lo que convierte el smuggling de un bug de infraestructura en un bug entregable desde una página web.

# El cambio de modelo mental

En el smuggling servidor-a-servidor, tú (atacante) envías la petición envenenadora y rezas para que la víctima caiga en el mismo socket back-end. No controlas **cuándo** ni **a quién** golpeas.

En el CSD, el actor que emite las dos peticiones —la envenenadora y la "víctima"— es <mark style="background: #FFB86CA6;">el propio navegador de la víctima</mark>, al que diriges con JavaScript desde una web que tú controlas. La conexión que se desincroniza es la del navegador con el sitio objetivo, reutilizada por `keep-alive`. Ya no dependes de un proxy: <mark style="background: #8000E1A6;">un servidor único y aislado, sin front-end delante, puede ser vulnerable</mark>, lo que amplía enormemente la superficie atacable.

# El primitivo: una petición que el servidor no lee entera

El CSD nace cuando el servidor **recibe** una petición con cuerpo pero **no consume** ese cuerpo antes de pasar a la siguiente del socket. El caso típico es un endpoint que descarta el cuerpo (una redirección, un `GET` con `Content-Length`, un recurso estático servido sin leer el body). Lo que dejas en el cuerpo queda huérfano en el stream TCP y <mark style="background: #FFB86CA6;">se antepone a la **siguiente** petición que el navegador mande por esa conexión</mark>.

```http
POST /redirect HTTP/1.1
Host: vulnerable.htb
Content-Length: 61
Connection: keep-alive

GET /anything HTTP/1.1
Host: psres.net
Content-Length: 5

x=
```

Si el servidor responde a `/redirect` sin leer los 61 bytes, el bloque `GET /anything...` queda en el búfer y contamina la próxima petición del navegador. El reto es que el navegador **reutilice** esa conexión para la petición siguiente — por eso se entrega con `fetch`.

# La entrega: JavaScript en la web atacante

La víctima visita tu página; tu JS fuerza las dos peticiones sobre la misma conexión:

```javascript
fetch('https://vulnerable.htb/redirect', {
  method: 'POST',
  body: 'GET /anything HTTP/1.1\r\nHost: psres.net\r\nContent-Length: 5\r\n\r\nx=',
  mode: 'no-cors',
  credentials: 'include'   // viaja con las cookies de la víctima
}).then(() => {
  // segunda petición por la MISMA conexión keep-alive → recibe el prefijo huérfano
  fetch('https://vulnerable.htb/', { mode: 'no-cors', credentials: 'include' });
});
```

`credentials: 'include'` hace que todo salga <mark style="background: #FFB86CA6;">con la sesión autenticada de la víctima</mark>; `mode: 'no-cors'` permite emitir la petición aunque no puedas leer la respuesta (no la necesitas: el daño ocurre en el servidor). El navegador, por eficiencia, reutiliza el socket para el segundo `fetch`, que hereda el prefijo.

```mermaid
graph LR
    A["Web atacante<br/>(JS en el navegador víctima)"] -->|"fetch #1: cuerpo con petición oculta"| S[Servidor objetivo]
    A -->|"fetch #2: misma conexión keep-alive"| S
    S -.->|"el prefijo huérfano del #1<br/>se antepone al #2"| P["Petición de la víctima<br/>contaminada y autenticada"]
```

# Qué consigues (y por qué paga tanto)

- **Robo de la petición de la víctima**: rediriges su `GET /` hacia un endpoint que refleja la petición completa (un formulario de búsqueda, un error verboso) y capturas sus **cookies y cabeceras** de la segunda petición.
- **XSS almacenado sin almacenamiento**: inyectas una respuesta con JS que el navegador de la víctima ejecuta en el origen objetivo.
- **Envenenamiento de la caché del propio navegador** o de una caché compartida, encadenable con [[01 - Introducción a Web Cache Poisoning|cache poisoning]].

> [!important]+ Browser-powered desync: la variante que llega al navegador
> Kettle demostró que incluso vectores que parecían sólo servidor-a-servidor se pueden **disparar desde el navegador** si consigues que el cliente reutilice la conexión. La clave operativa: <mark style="background: #FF5582A6;">el ataque funciona contra sitios **sin** proxy inverso</mark>, que el smuggling clásico descartaba. Esto es, literalmente, la razón del lema "HTTP/1.1 must die".

> [!warning]+ Requisitos y detección
> El navegador sólo reutiliza la conexión si el servidor no la cierra (`Connection: close` lo mata) y si el origen y el puerto coinciden. Detección: la herramienta `HTTP Request Smuggler` (extensión de Burp) trae sondas de *connection-state*; manualmente, se mide la discrepancia de tiempos y de respuesta entre la primera y la segunda petición. No confundir con el [[02 - El single-packet attack (modernización 2023)|single-packet attack]], que ataca race conditions, no fronteras de petición.

> [!info]+ Fuentes
> - [James Kettle — Browser-Powered Desync Attacks (2022)](https://portswigger.net/research/browser-powered-desync-attacks)
> - [PortSwigger — Client-side desync](https://portswigger.net/web-security/request-smuggling/browser/client-side-desync)
