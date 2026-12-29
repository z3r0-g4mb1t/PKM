---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
Descripción: "Dónde vive el tráfico WebSocket en Burp y cómo clonar el handshake, que es la pieza sin la cual no se prueban Origin ni cookies"
Fecha de actualización: 2026-12-29
Nota previa: "[[00 - Introducción a los WebSockets]]"
Nota siguiente: "[[02 - Explotación de XSS vía WebSockets]]"
Area: "[[WebSockets.base|WebSockets]]"
---

Antes de explotar, hay que **ver y manipular** el tráfico WebSocket. [[01 - Instalación y configuración del proxy|Burp]] lo soporta de forma nativa, aunque en pestañas distintas de las de HTTP. Este es el toolkit para trabajar sobre `ws://`/`wss://`.

# Inspeccionar mensajes

Los mensajes WebSocket aparecen en <mark style="background: #ADCCFFA6;">**Proxy → WebSockets history**</mark> (pestaña separada del HTTP history). Como en HTTP, hay filtro para acotar. La lista muestra los mensajes arriba y el contenido del seleccionado abajo, con su **dirección** (cliente→servidor o servidor→cliente).

# Manipular, inyectar y reenviar

## Intercept

<mark style="background: #FFB86CA6;">Burp **Intercept** funciona sobre mensajes WebSocket igual que sobre peticiones HTTP</mark>, en **ambas direcciones**. Con Intercept activo, cada mensaje enviado por la conexión se puede editar al vuelo. En un servidor echo, esto permite falsear el mensaje que el servidor "devuelve" al navegador.

## Repeater

Enviamos un mensaje WebSocket a **Repeater**. Ahí podemos:

- Elegir la **dirección** (`To server` o `To client`).
- **Reenviar**, **editar** y mandar mensajes a medida.
- <mark style="background: #8000E1A6;">**Inyectar mensajes del servidor al cliente** sin un mensaje previo del cliente</mark> — clave para simular respuestas maliciosas del servidor.

> [!warning]+ Lo que Burp **no** hace: Intruder sobre WebSockets
> Repeater cubre el mensaje a mensaje, pero <mark style="background: #FF5582A6;">**Intruder no acepta mensajes de WebSocket como objetivo**</mark>. En cuanto haga falta iterar —enumerar métodos de una API JSON-RPC, fuzzear un campo, probar cien identificadores— el flujo manual deja de escalar. La extensión que cubre ese hueco, con su instalación y su patrón de testeo de autorización con dos sockets, está en [[07 - Herramientas, detección y prevención de WebSockets|SocketSleuth]].

## Manipular el handshake

Enviando cualquier mensaje a Repeater, podemos también:

- **Desconectar** la conexión existente y **reconectar** (mismo icono).
- Con el icono del **lápiz**, ver todas las conexiones WebSocket pasadas y su meta-información. Seleccionar otra conexión y **Attach** para mandar el mensaje por ella.
- **Clone**: establecer una **nueva** conexión al mismo servidor, lo que permite <mark style="background: #FF5582A6;">manipular el handshake</mark> — inyectar o cambiar cabeceras HTTP (crítico para [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]], donde manipulamos `Origin` y cookies).
- **New WebSocket**: abrir una conexión a un servidor nuevo.

> [!tip]+ Por qué manipular el handshake importa
> El handshake es una **petición HTTP** normal, y ahí viajan la cookie de sesión, el `Origin` y cualquier token. Poder clonar/editar el handshake permite probar: ¿valida el servidor el `Origin`? ¿exige un token anti-CSRF? ¿acepta la conexión con la cookie de la víctima desde otro origin? De esas respuestas depende el [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]].

# Enfoque metodológico

> [!important]+ Estático + dinámico
> Combina el análisis **estático** del JavaScript cliente (cómo se abre la conexión, qué se hace con `ev.data`, si va a `innerHTML`/`eval`/una query) con el **dinámico** en Burp (interceptar, inyectar, observar el DOM/respuestas). Corriendo la app en local (cuando tienes el código) puedes abrir ambos lados del chat y ver el efecto de cada payload en tiempo real.

Otras herramientas más allá de Burp (`wsrepl`, `ws-harness`, la consola del navegador) están en [[07 - Herramientas, detección y prevención de WebSockets|la nota de cierre]]. Con el tráfico bajo control, empezamos a explotar: [[02 - Explotación de XSS vía WebSockets|XSS vía WebSockets]].

## Referencias

- PortSwigger — [Manipulating WebSocket traffic](https://portswigger.net/web-security/websockets#manipulating-websocket-traffic)
- PortSwigger — [Working with WebSockets in Burp](https://portswigger.net/burp/documentation/desktop/testing-workflow/session-management/websockets)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
