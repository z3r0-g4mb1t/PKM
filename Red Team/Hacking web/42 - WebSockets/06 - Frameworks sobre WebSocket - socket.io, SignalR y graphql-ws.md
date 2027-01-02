---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
Descripción: "Casi ningún objetivo real habla WebSocket crudo: habla socket.io, SignalR o graphql-ws, y cada uno trae su framing, su handshake HTTP y su fallback explotable"
Fecha de actualización: 2026-12-21
Nota previa: "[[05 - Autenticación y autorización en WebSockets]]"
Nota siguiente: "[[07 - Herramientas, detección y prevención de WebSockets]]"
Area: "[[WebSockets.base|WebSockets]]"
---

Las notas anteriores trabajan sobre `ws://` crudo, que es como se enseña el protocolo y <mark style="background: #FFB8EBA6;">casi nunca como se encuentra en producción</mark>. Un objetivo real habla **socket.io** (Node), **SignalR** (.NET), **graphql-ws** (suscripciones GraphQL) o **Phoenix Channels** (Elixir): capas que añaden reconexión, salas, multiplexado y RPC sobre el transporte. Reconocerlas y entender su framing es la diferencia entre ver "un blob raro en el WebSocket history" y tener un mapa de la API.

Y una de ellas trae un regalo que cambia toda la metodología, así que empiezo por ahí.

# La idea que lo cambia todo: el fallback HTTP

Estas librerías se diseñaron cuando los WebSockets no estaban garantizados (proxies corporativos, redes que los cortan), así que **negocian el transporte** y casi todas conservan un camino sobre HTTP plano: *long polling* o *Server-Sent Events*.

<mark style="background: #FF5582A6;">Si consigues forzar el fallback, el problema deja de ser "ninguna herramienta habla WebSocket" y pasa a ser una API HTTP normal</mark> — con Repeater, Intruder, Autorize, `ffuf`, `sqlmap` y el scanner funcionando con normalidad. Es la jugada de mayor retorno de todo este sub-tema y se reduce a cambiar un parámetro de la URL.

| Framework | Cómo se fuerza el transporte HTTP |
| - | - |
| **socket.io** | `?EIO=4&transport=polling` en lugar de `transport=websocket` |
| **SignalR** | Elegir `LongPolling` o `ServerSentEvents` de `availableTransports` en la respuesta del `negotiate` |
| **graphql-ws** | No tiene fallback propio, pero la misma API suele estar expuesta por `POST /graphql` |

# socket.io / Engine.IO

Dos capas apiladas, y entender eso es entender el framing. **Engine.IO** es el transporte; **Socket.IO** es el protocolo de eventos que viaja dentro.

**Tipos de paquete de Engine.IO** (`EIO=4`): `0` open · `1` close · `2` ping · `3` pong · `4` message · `5` upgrade · `6` noop.

**Tipos de paquete de Socket.IO** (protocolo v5): `0` CONNECT · `1` DISCONNECT · `2` EVENT · `3` ACK · `4` CONNECT_ERROR · `5` BINARY_EVENT · `6` BINARY_ACK.

El formato de codificación, tal cual lo publica la spec:

```text
<packet type>[<# of binary attachments>-][<namespace>,][<acknowledgment id>][JSON-stringified payload without binary]
```

Y cada paquete de Socket.IO viaja dentro de un `message` de Engine.IO, o sea **prefijado por `4`**. De ahí que los frames reales se lean así:

```text
42["hello",1]            → Engine.IO message (4) + EVENT (2), evento "hello" con argumento 1
40/admin,                → CONNECT (0) al namespace /admin
42/admin,1["tellme"]     → EVENT en /admin, con id de ACK 1
4212["foo"]              → EVENT con id de ACK 12
451-["baz",{"_placeholder":true,"num":0}]  → BINARY_EVENT, 1 adjunto binario en frame aparte
2 / 3                    → ping / pong de Engine.IO, a pelo
```

<mark style="background: #ADCCFFA6;">Leer `42[...]` como "evento de aplicación con estos argumentos" convierte el tráfico ilegible en una lista de endpoints RPC</mark>. El primer elemento del array es el nombre del evento; el resto, sus parámetros. Eso es la API.

El handshake tiene su propia secuencia observable:

```http
GET /socket.io/?EIO=4&transport=polling HTTP/1.1
```

```text
0{"sid":"lv_VI97HAXpY6yYWAAAC","upgrades":["websocket"],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}
```

Luego el cliente reconecta con `transport=websocket&sid=<sid>` y negocia la subida con `2probe` → `3probe` → `5`.

**Qué atacar aquí:**

- **El `sid` en la URL.** Es el identificador de sesión del transporte y viaja en el *query string*, con todo lo que eso implica (logs, `Referer`). ¿Se puede reutilizar desde otra IP o *User-Agent*? ¿Caduca?
- **Enumeración de *namespaces*.** Un namespace es un espacio de nombres de la aplicación (`/admin`, `/internal`, `/metrics`) y se solicita con `40/<namespace>,`. Fuzzéalos: es descubrimiento de superficie que ningún crawler hace. Si el servidor responde `40/admin,{"sid":…}` en vez de un `CONNECT_ERROR`, has entrado. La spec añade un detalle útil: el namespace **no puede contener una coma**, porque la coma es el delimitador.
- **Enumeración de eventos.** Saca del bundle de JS todos los `socket.on('…')` y `socket.emit('…')`: tienes el vocabulario completo del lado cliente. Los del lado servidor se adivinan por simetría y se prueban.
- **Autorización por evento**, que es el fallo de [[05 - Autenticación y autorización en WebSockets|la nota anterior]] aplicado aquí: cada `emit` es un endpoint y casi ninguno comprueba el rol.

# SignalR (.NET)

El patrón de SignalR regala un paso previo que es oro: **la negociación es HTTP puro**.

```http
POST /chathub/negotiate?negotiateVersion=1 HTTP/1.1
```

```json
{
  "connectionToken":"05265228-1e2c-46c5-82a1-6a5bcc3f0143",
  "connectionId":"807809a5-31bf-470d-9e23-afaee35d8a0d",
  "negotiateVersion":1,
  "availableTransports":[
    {"transport":"WebSockets","transferFormats":["Text","Binary"]},
    {"transport":"ServerSentEvents","transferFormats":["Text"]},
    {"transport":"LongPolling","transferFormats":["Text","Binary"]}
  ]
}
```

Tres cosas que sacas de ahí sin tocar un WebSocket:

1. **¿El `negotiate` exige autenticación?** Es un `POST` normal: pruébalo sin cookie y sin token. Si responde con un `connectionToken` a un anónimo, el hub está abierto.
2. **`connectionToken` es un secreto que viaja por la URL.** La propia spec dice que *"This value should be kept secret"*, y acto seguido el transporte lo usa como parámetro `id=` en la petición de conexión. Secreto en el *query string* otra vez → logs, `Referer`, APM ([[05 - Autenticación y autorización en WebSockets|detalle de la fuga]]).
3. **`availableTransports` te da el fallback en bandeja**: elige `LongPolling` y audita el hub entero sobre HTTP.

> [!warning]+ `negotiateVersion` y la versión 0
> Si omites el parámetro, *"the server treats the version as zero"*. En la versión 0 **no hay `connectionToken`**: el `connectionId` hace de identificador y de credencial a la vez. Forzar `negotiateVersion=0` en un servidor que lo soporte puede devolverte a un modelo más débil — merece la prueba, es un parámetro.

El handshake del protocolo de hub va ya dentro del transporte, siempre en JSON aunque la conexión siga en MessagePack, y <mark style="background: #FFB86CA6;">**terminado por el byte `0x1E`** (record separator)</mark> — que es el detalle que hace que los mensajes parezcan corruptos si no lo sabes:

```text
{"protocol":"json","version":1}<0x1E>
```

Tipos de mensaje: `1` Invocation · `2` StreamItem · `3` Completion · `4` StreamInvocation · `5` CancelInvocation · `6` Ping · `7` Close · `8` Ack · `9` Sequence.

Una invocación real en el cable (compactada, más el `0x1E` final):

```json
{"type":1,"invocationId":"123","target":"Send","arguments":[42,"Test Message"]}
```

**`target` es el nombre de un método del hub y la spec avisa de que es *case-sensitive*.** Eso lo convierte en el punto de ataque principal: <mark style="background: #FF5582A6;">cada método público del hub es un endpoint invocable, y la autorización se declara con atributos por método</mark> (`[Authorize]`). Un método sin el atributo es invocable por cualquiera que llegue al hub. Saca los nombres del JS cliente, y en caja blanca o con los ensamblados a mano, de la clase del hub directamente ([[09 - Serialización en .NET - formatters y decompilación|decompilación de .NET]]).

Detalle operativo: una invocación **sin `invocationId`** es *non-blocking* y la spec dice que el servidor no debe responder. Útil cuando quieras disparar una acción sin dejar la respuesta en el historial.

# graphql-ws (suscripciones GraphQL)

El subprotocolo es exactamente `graphql-transport-ws`, y lo verás en el `Sec-WebSocket-Protocol` del handshake — con lo que identificarlo es inmediato. Mensajes: `connection_init`, `connection_ack`, `ping`, `pong`, `subscribe`, `next`, `error`, `complete`.

```json
{"type":"connection_init","payload":{"Authorization":"Bearer eyJ…"}}
```

<mark style="background: #ADCCFFA6;">El `payload` del `connection_init` es opcional y la spec **no define ninguna semántica de autenticación** para él</mark>: dice solo *"optionally providing a payload as agreed with the server"*. Toda la autenticación es, por tanto, código propio del servidor — que es justo donde se rompe.

Los códigos de cierre son el mejor oráculo que tienes, porque te dicen en qué estado cree el servidor que estás:

| Código | Significado (spec) | Qué te dice |
| - | - | - |
| `4400` | mensaje o tipo inválido | tu framing está mal |
| `4401` | `Unauthorized` | mandaste operaciones **antes** del `connection_ack` |
| `4403` | `Forbidden` | la autenticación fue rechazada (es el código *recomendado* para eso) |
| `4408` | timeout de inicialización | tardaste en mandar `connection_init` |
| `4409` | ya existe suscriptor para ese id | reutilizaste un id de operación activa |
| `4429` | *Too many initialisation requests* | mandaste más de un `connection_init` |

Ojo con el matiz, porque es contraintuitivo: **`4401` no es "tu token es malo"**, es "has operado antes de que te acepten". Un token rechazado da `4403`. Confundirlos lleva a conclusiones falsas sobre si la autenticación funciona.

**Qué atacar:**

- **`subscribe` sin `connection_init`.** Si no recibes `4401`, el *gate* de autenticación no existe.
- **`connection_init` sin `payload`.** ¿Acepta y manda `connection_ack`? Entonces el canal admite anónimos.
- <mark style="background: #8000E1A6;">**Los límites que solo se aplican al HTTP.**</mark> Es el hallazgo característico de GraphQL sobre WebSocket: la profundidad máxima de consulta, el *cost analysis*, el rate limiting, las *persisted queries* y hasta la desactivación de la introspección se suelen implementar en el middleware de `POST /graphql`. El transporte WebSocket entra por otra ruta y **se salta todo eso**. Prueba por `subscribe` la consulta anidada que el endpoint HTTP rechaza, y la introspección que allí está cerrada (ver [[02 - Introspección y fuga de esquema|information disclosure en GraphQL]] y [[07 - Abuso de coste - aliasing, batching y DoS|DoS y batching]]).
- **Subscripciones como canal de IDOR**: `subscribe` a un `topic`/`channel`/`id` ajeno. Suscribirse a los eventos de otro usuario es lectura continua de sus datos, no un acceso puntual.

# Phoenix Channels y los demás

Elixir/Phoenix sigue el mismo esquema conceptual —*topics*, `join`, *refs* de correlación— con su propio formato de frame. No reproduzco aquí su estructura exacta porque no la he verificado contra su documentación; cuando te lo encuentres, el método es el de siempre: <mark style="background: #FFB86CA6;">leer el cliente oficial de la librería para deducir el framing</mark>, que es la fuente más fiable y siempre está publicada.

> [!important]+ El reconocimiento en tres preguntas
> Ante un WebSocket desconocido: **(1) ¿Qué dice `Sec-WebSocket-Protocol`?** `graphql-transport-ws` canta GraphQL; un valor propio canta protocolo a medida. **(2) ¿Qué pinta tiene la URL del handshake?** `/socket.io/?EIO=4` canta socket.io; `/negotiate` canta SignalR; `/live`, `/cable` y `/socket` apuntan a Phoenix LiveView, ActionCable y Phoenix. **(3) ¿Cómo empiezan los frames?** Un dígito pegado a un array JSON es socket.io; un JSON terminado en `0x1E` es SignalR; `{"type":"connection_init"}` es graphql-ws. El recorrido entero, con estas tres preguntas como fase 1, está en el [[08 - Playbook de WebSockets|playbook]]. Con eso identificado, **busca el fallback HTTP antes que nada** y audita por ahí: es el mismo backend con todas tus herramientas disponibles.

> [!info]+ Fuentes
> - [Socket.IO protocol v5](https://socket.io/docs/v4/socket-io-protocol/) y [Engine.IO protocol](https://github.com/socketio/engine.io-protocol) — tipos de paquete, cadena de formato y frames de ejemplo citados verbatim
> - [SignalR Hub Protocol](https://github.com/dotnet/aspnetcore/blob/main/src/SignalR/docs/specs/HubProtocol.md) (terminador `0x1E`, tipos, invocación) y [Transport Protocols](https://github.com/dotnet/aspnetcore/blob/main/src/SignalR/docs/specs/TransportProtocols.md) (`negotiate`, `connectionToken`, `negotiateVersion`, transportes)
> - [graphql-ws PROTOCOL.md](https://github.com/enisdenjo/graphql-ws/blob/master/PROTOCOL.md) — subprotocolo, tipos de mensaje y códigos de cierre
> - Todas consultadas el 2026-12-21
