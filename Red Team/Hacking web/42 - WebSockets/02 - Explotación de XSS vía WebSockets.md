---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
Descripción: "El sink innerHTML en el cliente de chat, por qué el payload con script no se ejecuta ahí y qué event handler usar en su lugar"
Fecha de actualización: 2026-12-21
Nota previa: "[[01 - Análisis de WebSockets en Burp]]"
Nota siguiente: "[[03 - Explotación de SQLi vía WebSockets]]"
Area: "[[WebSockets.base|WebSockets]]"
---

Un mensaje de WebSocket es entrada de usuario como cualquier otra. Si se embebe en el DOM sin sanear, hay [[00 - Introducción a XSS|XSS]] — y como el canal `ws` suele escapar a los WAF, es un vector muy limpio.

# La vulnerabilidad

Una app de chat sobre WebSockets: los mensajes que enviamos al admin se muestran en **su** navegador. El backend (Flask + `flask-sock`) tiene dos endpoints (`/userws`, `/adminws`) con colas que reenvían los mensajes entre user y admin — sin tocar el contenido. La sanitización, si existe, estaría en el cliente. Miramos el JS de `index.html`:

```javascript
const socket = new WebSocket('ws://' + location.host + '/userws');
socket.addEventListener('message', ev => { log('Admin', ev.data); });

function log(user, msg){
  // ...
  document.getElementById('chat').innerHTML +=
    `<div ...><p>${msg}</p></div>`;   // ← msg va a innerHTML SIN sanear
}
```

<mark style="background: #FF5582A6;">El mensaje recibido se inserta en el DOM vía `innerHTML` sin ningún saneo</mark> → XSS almacenado/reflejado en el navegador del admin. Un mensaje que enviamos como user se ejecuta en el contexto del admin.

# Explotación

## Confirmar la inyección

Un tag HTML benigno confirma la falta de saneo:

```html
<strike>PoC</strike>
```

Se renderiza tachado en el chat del admin → se inyecta HTML.

## El gotcha del `<script>` en innerHTML

El payload clásico **no** funciona:

```html
<script>alert(1)</script>
```

> [!warning]+ `innerHTML` no ejecuta `<script>`
> Según la especificación HTML5, <mark style="background: #FFB8EBA6;">*"los elementos `script` insertados con `innerHTML` no se ejecutan"*</mark>. Por eso el `<script>` aparece como un mensaje vacío (invisible) pero sin `alert`. Es un error muy común al probar XSS en sinks basados en `innerHTML`.

## Payload con event handler

La solución: payloads que no dependen de `<script>`, sino de **manejadores de eventos** que sí se disparan al insertarse en el DOM:

```html
<img src='x' onerror='alert(1)'>
```

El `<img>` con `src` inválido dispara `onerror` → ejecuta el JS en el navegador del admin. <mark style="background: #8000E1A6;">XSS confirmado</mark>. A partir de aquí, cualquier payload de [[07 - Evasión y ofuscación de XSS|XSS]] aplica: robo de sesión, keylogging, acciones como el admin. [PayloadsAllTheThings](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/XSS%20Injection) tiene un catálogo de variantes con event handlers (`onload`, `onmouseover`, `onfocus`+`autofocus`…).

> [!tip]+ Por qué el XSS por WebSocket es cómodo
> Muchos WAF y filtros inspeccionan peticiones HTTP, no los **mensajes** de una conexión `ws` ya abierta. Un payload que un WAF bloquearía en un `POST` puede pasar limpio por el WebSocket. Además, el chat es un canal **usuario→usuario** (como el [[01 - XSS Almacenado|stored XSS]]): tu payload golpea a otra persona (el admin), no a ti.

# Prevención

- **Sanear/escapar en el punto de renderizado**: usar `textContent` en vez de `innerHTML`, o una librería de sanitización (`DOMPurify`) si se necesita HTML.
- **CSP** estricta para limitar la ejecución de scripts inline y `img onerror` (`script-src`, `require-trusted-types-for 'script'`).
- Tratar los mensajes de WebSocket con la **misma** disciplina anti-XSS que cualquier entrada HTTP. Ver [[08 - Herramientas para XSS|prevención de XSS]].

Las mismas técnicas llevan a otras inyecciones sobre WebSockets. Siguiente: [[03 - Explotación de SQLi vía WebSockets|SQLi vía WebSockets]].

## Referencias

- PortSwigger — [Cross-site scripting via WebSockets](https://portswigger.net/web-security/websockets)
- HTB Academy — *Cross-Site Scripting (XSS)* ([[00 - Introducción a XSS|base]])
- MDN — [innerHTML y scripts](https://developer.mozilla.org/en-US/docs/Web/API/Element/innerHTML#security_considerations)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
