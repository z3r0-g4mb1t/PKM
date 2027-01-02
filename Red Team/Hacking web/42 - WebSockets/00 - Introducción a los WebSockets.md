---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
  - WebSockets
  - Tipo/Introduccion
Descripción: "Handshake, cabeceras y modelo de conexión de los WebSockets, y por qué salir del ciclo petición/respuesta deja ciegas a las defensas HTTP"
Fecha de actualización: 2026-12-21
Nota previa: ""
Nota siguiente: "[[01 - Análisis de WebSockets en Burp]]"
Area: "[[WebSockets.base|WebSockets]]"
---

<mark style="background: #ADCCFFA6;">Los `WebSockets` son un protocolo de capa de aplicación que permite comunicación **bidireccional** (full-duplex) entre cliente y servidor</mark>. A diferencia de HTTP (petición → respuesta), la conexión WebSocket queda **abierta** y ambos extremos envían datos en cualquier momento, sin que el otro los pida. Entender su funcionamiento revela dónde reaparecen vulnerabilidades clásicas fuera del modelo HTTP.

# Por qué existen

En HTTP/1.1 el servidor solo responde a peticiones; no puede "empujar" datos. En un chat entre Alice y Bob, el navegador de Bob tendría que hacer **polling** periódico para ver mensajes nuevos — ineficiente y con latencia. Con WebSockets, ambos abren una conexión al loguearse y los mensajes fluyen <mark style="background: #FFB86CA6;">en tiempo real, en cualquier dirección, sin polling</mark>. Ideal para chat, notificaciones, trading, dashboards en vivo, juegos.

Esquemas:
- `ws://` — WebSocket sobre HTTP **sin cifrar** (inseguro).
- `wss://` — WebSocket sobre HTTPS **cifrado** (el que debe usarse).

# El handshake

La conexión empieza con un **upgrade** desde HTTP. Desde JavaScript:

```javascript
const socket = new WebSocket('ws://websockets.htb/echo');
```

Esto lanza una petición HTTP de handshake:

```http
GET /echo HTTP/1.1
Host: websockets.htb
Connection: Upgrade
Upgrade: websocket
Sec-WebSocket-Version: 13
Sec-WebSocket-Key: 7QpTshdCiQfiv3tH7myJ1g==
Origin: http://websockets.htb
```

Cabeceras clave:

| Cabecera | Significado |
| - | - |
| `Connection: Upgrade` + `Upgrade: websocket` | Intención de cambiar a WebSocket |
| `Sec-WebSocket-Version: 13` | Versión del protocolo (13 es la actual) |
| `Sec-WebSocket-Key` | Valor único que confirma la intención; <mark style="background: #FFB8EBA6;">**no** aporta seguridad</mark> (no es un token de autenticación) |
| `Origin` | El origin de la petición; **sí** se usa para seguridad (control de acceso cross-origin) |

El servidor responde con `101 Switching Protocols`:

```http
HTTP/1.1 101 Switching Protocols
Connection: Upgrade
Upgrade: websocket
Sec-WebSocket-Accept: QU/gD/2y41z9ygrOaGWgaC+Pm2M=
```

`Sec-WebSocket-Accept` se deriva del `Sec-WebSocket-Key` del cliente y confirma que el servidor acepta. Tras esto, la conexión está establecida y se intercambian mensajes libremente.

> [!info]+ Para qué sirve de verdad el `Sec-WebSocket-Key`
> Decir que "no aporta seguridad" se queda corto: **sí** protege algo, solo que no al cliente. Su función es que el servidor <mark style="background: #FFB8EBA6;">demuestre que entendió un handshake de WebSocket</mark>, de modo que un atacante no pueda engañar a un servidor que *no* habla WebSocket para que acepte una conexión. El RFC 6455 explica en §1.6 por qué el prefijo `Sec-` es el que hace el trabajo: *"fields starting with |Sec-| cannot be set by an attacker from a web browser using only HTML and JavaScript APIs"*. Es decir, es una defensa contra que una página maliciosa fabrique handshakes con `XMLHttpRequest`/`fetch` — un mecanismo anti-abuso del navegador, no una autenticación. Por eso el [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]] funciona: el atacante no necesita falsificar cabeceras, usa la API `WebSocket` legítima.

# La capa que casi nadie mira: los frames

Tras el `101`, los mensajes no van en texto plano por el socket: van en **frames** con cabecera binaria propia (RFC 6455 §5). Entender esta capa es lo que permite atacar la implementación y no solo la aplicación.

| Opcode | Tipo de frame |
| - | - |
| `0x0` | continuación (fragmento) |
| `0x1` | texto (UTF-8) |
| `0x2` | binario |
| `0x8` | close |
| `0x9` | ping |
| `0xA` | pong |

Tres propiedades con consecuencias ofensivas directas:

**Enmascarado (*masking*).** <mark style="background: #ADCCFFA6;">Los frames de cliente a servidor **deben** ir enmascarados con una clave de 32 bits; los de servidor a cliente **no**</mark>. No es cifrado —la clave viaja en el propio frame— y no protege la confidencialidad en absoluto. Su propósito, que el RFC desarrolla en su sección de ataques a la infraestructura, es impedir que un atacante controle los bytes que un proxy intermedio ve en el cable, lo que permitía envenenar cachés haciendo que el proxy interpretase parte del payload como una petición HTTP. Es, en esencia, una mitigación de *request smuggling* anterior a que se llamara así ([[06 - Introducción a HTTP Request Smuggling|smuggling]]).

**Fragmentación.** Un mensaje lógico puede partirse en varios frames (`0x1` inicial con `FIN=0`, luego `0x0` de continuación). <mark style="background: #FFB86CA6;">Es el vector de evasión que casi ningún inspector contempla</mark>: un WAF o un IDS que inspeccione frame a frame ve `<img src=x on` y `error=alert(1)>` por separado, y ninguno de los dos casa su firma; el navegador, en cambio, reensambla el mensaje completo antes de entregarlo a la aplicación. Si el objetivo tiene inspección en el canal `ws`, fragmentar el payload es lo primero que se prueba.

**Frames de control.** `ping`/`pong`/`close` van en su propio opcode y **no pueden fragmentarse**. Un `close` inyectado desde una posición privilegiada corta la conexión, y los `ping` son el mecanismo de *keep-alive* que mantiene viva una sesión cuyo token ya debería haber caducado ([[05 - Autenticación y autorización en WebSockets|autorización por mensaje]]).

# WebSocket sobre HTTP/2 y HTTP/3

El handshake de arriba es el de HTTP/1.1, y es el único que se enseña. Pero sobre HTTP/2 y HTTP/3 el mecanismo **es otro**, y si no lo sabes no reconocerás el tráfico.

<mark style="background: #8000E1A6;">El `RFC 8441` (2018) sustituye el `Upgrade` por un **CONNECT extendido**</mark>: en lugar de `Connection: Upgrade`, la petición lleva un pseudo-encabezado `:protocol` con el valor `websocket`, sobre un stream HTTP/2 normal que queda multiplexado con el resto. El `RFC 9220` (junio de 2022) hace lo mismo para HTTP/3.

Las diferencias que importan al mirar tráfico:

- **No hay `101 Switching Protocols`.** El CONNECT extendido se responde con un `2xx`.
- **`Connection` y `Upgrade` no se usan** — el RFC dice que **no deben** incluirse en ese CONNECT.
- **`Sec-WebSocket-Key` y `Sec-WebSocket-Accept` desaparecen**: ese procesamiento no se aplica, porque la prueba de que el servidor habla WebSocket la da el propio mecanismo de negociación.
- **Es opt-in del servidor.** El cliente solo puede mandar el CONNECT extendido después de que el servidor anuncie `SETTINGS_ENABLE_CONNECT_PROTOCOL` (identificador `0x08`) con valor 1. Mandarlo sin ese anuncio produce un error de stream.
- Si el servidor soporta CONNECT extendido pero el `:protocol` que pides es desconocido, debe responder `501 Not Implemented` — <mark style="background: #FF5582A6;">lo que convierte ese `501` en un oráculo de qué protocolos acepta el endpoint</mark>.

> [!warning]+ Por qué esto importa en la práctica
> Un WebSocket multiplexado dentro de una conexión HTTP/2 **no se parece a un WebSocket** en las herramientas que buscan el patrón `Upgrade: websocket`. Si auditas un objetivo moderno tras un CDN que negocia HTTP/2 o HTTP/3 y "no hay WebSockets", comprueba si el tráfico está yendo por CONNECT extendido antes de concluirlo. Y en la dirección defensiva: los controles que detectan WebSockets buscando `Upgrade` son ciegos a este transporte — incluida, según el aviso de la propia [[03 - DNS Rebinding para bypass de Same-Origin Policy|Local Network Access]], parte de la cobertura del navegador.

# Por qué importan en seguridad

> [!important]+ El cambio de modelo rompe suposiciones defensivas
> Al salir del ciclo petición/respuesta de HTTP, muchas defensas **no cubren** el canal WebSocket:
> - <mark style="background: #FFB86CA6;">**WAF ciego**</mark>: los WAF y filtros suelen inspeccionar peticiones HTTP, no los **mensajes** que viajan por una conexión `ws` ya establecida. [[00 - Introducción a XSS|XSS]] y [[00 - Introducción a SQL Injection|SQLi]] pasan si el mensaje no se sanea.
> - **Tokens anti-CSRF ausentes**: el handshake es una petición cross-origin gobernada por el `Origin`, pero muchas apps **no** validan el `Origin` ni usan tokens → [[04 - Cross-Site WebSocket Hijacking (CSWH)|Cross-Site WebSocket Hijacking]].
> - **No hay SOP sobre los datos** de la conexión una vez abierta de la forma en que la hay en `fetch`/XHR.
> - **Autenticación heredada del handshake**: si la sesión se valida solo al abrir la conexión (por cookie), un CSWH la secuestra.

Las vulnerabilidades no son nuevas — son [[00 - Introducción a XSS|XSS]], [[00 - Introducción a SQL Injection|SQLi]] y [[01 - Fundamentos y defensas de CSRF|CSRF]] reapareciendo en un canal donde las defensas escasean. El procedimiento completo, de principio a fin, está en el [[08 - Playbook de WebSockets|playbook del sub-tema]]. Primero necesitamos **verlas y manipularlas**: [[01 - Análisis de WebSockets en Burp|análisis de WebSockets en Burp]].

## Referencias

- MDN — [The WebSocket API](https://developer.mozilla.org/en-US/docs/Web/API/WebSockets_API)
- PortSwigger — [WebSockets security](https://portswigger.net/web-security/websockets)
- [WebSocket handbook (Ably)](https://ably.com/topic/websockets)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
