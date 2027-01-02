---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
Descripción: "Por qué la API del navegador obliga a meter el token donde no debe ir, y el fallo estructural de autenticar el handshake pero no cada mensaje"
Fecha de actualización: 2026-12-21
Nota previa: "[[04 - Cross-Site WebSocket Hijacking (CSWH)]]"
Nota siguiente: "[[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws]]"
Area: "[[WebSockets.base|WebSockets]]"
---

El [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]] es el síntoma; la causa está un nivel más abajo. <mark style="background: #ADCCFFA6;">La API `WebSocket` del navegador **no permite poner cabeceras**</mark>: el constructor acepta una URL y, opcionalmente, una lista de subprotocolos. Nada más. No hay `Authorization`, no hay cabecera personalizada, no hay forma de firmar la petición de handshake desde JavaScript.

```javascript
// Esto es TODO lo que el navegador te deja controlar
const socket = new WebSocket('wss://target.tld/ws', ['token.eyJhbGci…']);
//                            ^ URL                  ^ lista de subprotocolos
```

De esa limitación nacen todos los patrones de autenticación que vas a encontrar, **y cada uno tiene su fuga**. Saber cuál usa el objetivo es lo primero que se mira, porque determina qué ataques aplican.

# Patrón 1: la cookie (y por qué duele)

Es el camino por defecto: el handshake es una petición HTTP, el navegador adjunta las cookies del dominio, el servidor valida la sesión. Cero código.

Y es exactamente lo que habilita el [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]]: una conexión abierta desde el sitio del atacante también lleva la cookie. El freno moderno es `SameSite=Lax` por defecto, no el diseño. <mark style="background: #FFB86CA6;">Si ves autenticación por cookie, lo primero que compruebas es el atributo `SameSite` de la cookie de sesión y si el servidor valida el `Origin`</mark>.

# Patrón 2: el token en el `query string`

```
wss://target.tld/ws?token=eyJhbGciOiJIUzI1NiIs…
```

Funciona en cualquier cliente y es trivial de implementar. También es la peor opción desde el punto de vista de exposición, por una razón que no tiene nada que ver con el cifrado: <mark style="background: #FFB86CA6;">la URL se registra en sitios donde el cuerpo de una petición no se registra</mark>.

Dónde buscar el token filtrado, en orden de acierto:

- **Logs de acceso** del servidor, del balanceador y del CDN — la línea de log lleva la URL completa con el token.
- **Logs de APM / trazas** (Datadog, New Relic, Sentry): el `breadcrumb` de la conexión WebSocket incluye la URL.
- **El propio bundle de JavaScript**, si el token es de larga vida y está incrustado.
- **Capturas y PoCs ajenas** publicadas en reportes de bug bounty del mismo programa.
- El **historial del navegador** y, en entornos corporativos, el proxy de inspección TLS.

En un engagement con acceso a logs (caja gris, o un SSRF que alcance un endpoint de logs) esto es una vía directa a suplantación. Y si además el token no caduca, un token encontrado en un log de hace meses sigue valiendo.

# Patrón 3: el token en `Sec-WebSocket-Protocol`

El truco que usa media industria, precisamente porque es lo único que el navegador deja controlar aparte de la URL. El segundo argumento del constructor acaba en la cabecera `Sec-WebSocket-Protocol` del handshake:

```http
GET /ws HTTP/1.1
Host: target.tld
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==
Sec-WebSocket-Version: 13
Sec-WebSocket-Protocol: access_token, eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9…
```

El servidor lee la cabecera, extrae el segundo valor y lo valida como token. Y aquí está el problema de diseño, que viene del propio RFC 6455: el campo existe para **negociar un subprotocolo de aplicación**, y la negociación es un eco. En palabras de la spec:

> [!info]+ RFC 6455 §1.3
> *"The server selects one or none of the acceptable protocols and echoes that value in its handshake to indicate that it has selected that protocol."*
>
> Y §1.3 añade: *"WebSocket clients verify that the server included one of the values that was specified in the WebSocket client's handshake."* El cliente **rechaza** la conexión si el servidor devuelve un subprotocolo que no ofreció.

La consecuencia operativa: <mark style="background: #FF5582A6;">el servidor tiene que responder con uno de los valores que mandó el cliente, y una implementación ingenua devuelve el token</mark>. Es decir, el secreto aparece también en la **respuesta** del handshake — un sitio más donde se registra, se cachea y se ve en cualquier captura de red. La implementación correcta responde con el marcador (`access_token`), nunca con el token.

Qué comprobar en el objetivo:

| Comprobación | Qué indica |
| - | - |
| ¿La respuesta `101` repite el token en `Sec-WebSocket-Protocol`? | Fuga del secreto en la respuesta |
| ¿Se acepta la conexión **sin** subprotocolo? | Autenticación opcional → bypass |
| ¿Se acepta un subprotocolo con el token de otro usuario? | Falta de vinculación sesión↔conexión |
| ¿Cómo parsea la lista separada por comas? | Chrome y la librería `ws` formatean los espacios distinto; un parser que no hace `trim()` acepta o rechaza según el cliente — inconsistencia explotable |

Ese último punto es sutil y real: hay implementaciones donde un cliente de Node pasa la autenticación y el navegador no (o al revés) con el mismo token, por cómo se recorta la lista. Una discrepancia de parseo entre clientes es siempre una señal de que nadie ha mirado ese código con atención.

# Patrón 4: autenticación en el primer mensaje

```javascript
socket.onopen = () => socket.send(JSON.stringify({type:'auth', token: jwt}));
```

Conceptualmente el más limpio: el handshake se abre anónimo y la sesión se autentica dentro del canal, así que el token no toca ni la URL ni las cabeceras. <mark style="background: #8000E1A6;">Pero mueve el problema a la máquina de estados</mark>, y ahí es donde se rompe:

- **¿Qué puede hacer la conexión *antes* de autenticarse?** Si el servidor acepta mensajes de suscripción, de consulta o de escritura antes del `auth`, la autenticación es decorativa. Pruébalo: abre la conexión y manda directamente el mensaje interesante, **sin** el `auth`.
- **¿Se puede re-autenticar?** Mandar un segundo `auth` con otro token a mitad de conexión; si el servidor cambia la identidad de la sesión sin más, tienes cambio de contexto a voluntad.
- **¿Expira?** Un JWT validado una vez al abrir la conexión sigue gobernando una conexión que puede durar horas. Si el usuario es expulsado, degradado o su token revocado, <mark style="background: #FFB8EBA6;">la conexión abierta conserva los privilegios viejos</mark>.

# El fallo estructural: autorizar el handshake, no el mensaje

Y aquí está el hallazgo que de verdad distingue una auditoría seria de WebSockets, porque es independiente del patrón de autenticación elegido.

En HTTP, cada petición se autoriza por separado: el middleware mira la sesión, el rol y el recurso en **cada** `GET` y `POST`. En WebSocket es cómodo hacerlo una sola vez, al abrir, y a partir de ahí tratar el canal como un túnel de confianza. El resultado es un servidor que valida *quién eres* y nunca vuelve a preguntar *si puedes hacer esto*:

```python
@sock.route('/ws')
def ws(sock):
    if not session.get('logged_in'):     # ← autenticación: una vez
        return
    while True:
        msg = json.loads(sock.receive())
        if msg['action'] == 'get_order':
            send(fetch_order(msg['order_id']))     # ← ninguna comprobación de dueño
        elif msg['action'] == 'delete_user':
            delete_user(msg['user_id'])            # ← ninguna comprobación de rol
```

<mark style="background: #FF5582A6;">Cada `action` del protocolo es un endpoint sin su middleware de autorización.</mark> Lo que buscas, entonces:

1. **Enumera el vocabulario del protocolo.** Lee el JS cliente y extrae todos los valores posibles de `type`/`action`/`event`/`op`. Lo que el cliente sabe mandar es la lista de endpoints no documentados.
2. **Prueba cada uno con un rol bajo.** Es [[07 - Lógica multi-tenant y de organización|BFLA]] sobre un canal donde ninguna herramienta de autorización automática (Autorize incluida) llega, porque no habla WebSocket.
3. **Prueba IDOR en los identificadores** de cada mensaje: `order_id`, `user_id`, `room_id`, `channel`. Las salas y canales son especialmente productivos — suscribirse a un canal ajeno es la versión WebSocket del IDOR, y suele valer con pedirlo.
4. **Busca acciones que el cliente *nunca* manda** pero el servidor acepta: restos de depuración, acciones de admin que el front-end oculta. Si tienes el código, es un `grep` por el *dispatcher*; en caja negra, se adivinan por simetría (`get_x` sugiere `set_x`, `delete_x`).

El orden en que se prueba todo esto, y cuándo dejar de insistir, en el [[08 - Playbook de WebSockets|playbook]].

> [!warning]+ Por qué esto se escapa de casi todas las auditorías
> Tres razones acumuladas: <mark style="background: #FFB86CA6;">los escáneres DAST no hablan WebSocket</mark>, las extensiones de autorización de Burp operan sobre peticiones HTTP y no sobre mensajes, y los WAF inspeccionan el handshake pero no los mensajes de una conexión ya establecida. Resultado: una API entera —a veces la API *principal* de la aplicación, en chats, *trading*, colaboración en vivo o dashboards— que nunca ha sido probada por ninguna herramienta. Es de los sitios con mejor relación hallazgo/esfuerzo que quedan en 2026, y la razón es puramente de tooling, no de dificultad.

> [!info]+ Fuentes
> - [RFC 6455 — The WebSocket Protocol](https://www.rfc-editor.org/rfc/rfc6455), §1.3 (negociación y eco del subprotocolo) — citado verbatim, consultado 2026-12-21
> - [MDN — WebSocket() constructor](https://developer.mozilla.org/en-US/docs/Web/API/WebSocket/WebSocket) para la firma de la API y la ausencia de cabeceras
> - [PortSwigger — WebSockets security](https://portswigger.net/web-security/websockets)
