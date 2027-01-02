---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
  - Tipo/Playbook
Descripción: "El procedimiento contra un endpoint WebSocket: identificar la pila, buscar el fallback HTTP, mapear el vocabulario y atacar la autorización por mensaje"
Fecha de actualización: 2027-01-02
Nota previa: "[[07 - Herramientas, detección y prevención de WebSockets]]"
Nota siguiente:
Area: "[[WebSockets.base|WebSockets]]"
---

Este playbook cubre el canal entero: desde reconocer que hay un WebSocket —cosa que no es trivial sobre HTTP/2— hasta cerrar el hallazgo. Las vulnerabilidades que encuentras dentro no son nuevas: son [[02 - Explotación de XSS vía WebSockets|XSS]], [[03 - Explotación de SQLi vía WebSockets|SQLi]], IDOR y [[01 - Fundamentos y defensas de CSRF|CSRF]] reapareciendo en un canal donde las defensas escasean. Lo propio del protocolo es uno solo, el [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]], y lo rentable de verdad es otra cosa: la [[05 - Autenticación y autorización en WebSockets|autorización por mensaje]], que casi nadie ha probado porque ninguna herramienta llega ahí.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Busca el fallback HTTP antes que nada.** Casi ningún objetivo habla `ws://` crudo: habla socket.io, SignalR o graphql-ws, y casi todos conservan un camino sobre HTTP plano por diseño. <mark style="background: #FF5582A6;">Forzarlo convierte «ninguna herramienta habla WebSocket» en una API HTTP normal</mark>, con Repeater, Intruder, Autorize, `ffuf` y `sqlmap` funcionando. Cuesta cambiar un parámetro de la URL y ahorra el 80 % del trabajo manual.
>
> **2 · El vocabulario del protocolo es la superficie, y lo da el bundle.** Los nombres de evento, acción, método o `target` que el cliente sabe mandar son la lista de endpoints no documentados del backend. Ningún crawler la produce, ningún escáner la recorre. Extraerla del JavaScript es el paso que decide si la auditoría tiene objetivos o da palos de ciego.
>
> **3 · El hallazgo probable no está en el handshake: está en el mensaje 40.** Autenticar al abrir la conexión y tratar el canal como un túnel de confianza es el patrón por defecto. <mark style="background: #8000E1A6;">Cada `action` del protocolo es un endpoint sin su middleware de autorización</mark> — y esa es una API entera que nunca ha sido probada, por razones puramente de tooling.

```mermaid
flowchart TD
    A["Hay tráfico en tiempo real<br/>o el JS abre un socket"] --> B{"¿Se ve<br/>Upgrade: websocket?"}
    B -->|"No"| C["Comprobar CONNECT extendido<br/>RFC 8441 / 9220 sobre H2/H3"]
    B -->|"Sí"| D["Las tres preguntas:<br/>subprotocolo, ruta, primer frame"]
    C --> D
    D --> E{"¿Qué pila es?"}
    E -->|"socket.io"| F["transport=polling"]
    E -->|"SignalR"| G["LongPolling de<br/>availableTransports"]
    E -->|"graphql-ws"| H["POST /graphql"]
    E -->|"ws crudo o<br/>a medida"| I["Sin fallback:<br/>middleware HTTP↔ws"]
    F --> J["Auditar sobre HTTP<br/>con el arsenal de siempre"]
    G --> J
    H --> J
    I --> K["Mapear vocabulario<br/>desde el bundle"]
    J --> K
    K --> L{"¿Dónde viaja<br/>el token?"}
    L -->|"Cookie"| M["CSWH: clonar handshake,<br/>cambiar Origin"]
    L -->|"Query string"| N["Buscar el token en logs,<br/>APM, bundle, reportes"]
    L -->|"Sec-WebSocket-Protocol"| O["¿El 101 repite el token?<br/>¿Se acepta sin subprotocolo?"]
    L -->|"Primer mensaje"| P["Máquina de estados:<br/>operar antes del auth"]
    M --> Q["Autorización por mensaje:<br/>cada action con rol bajo"]
    N --> Q
    O --> Q
    P --> Q
    Q --> R["Inyección en cada campo<br/>de cada mensaje"]
    R --> S["Triaje: impacto en el<br/>contexto de la víctima"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `HTTP/1.1 101 Switching Protocols` | Handshake clásico aceptado | Comparar con lo que pediste: ¿aceptó tu `Origin` manipulado? |
| **No** hay `101` ni `Upgrade`, pero hay tiempo real | <mark style="background: #FF5582A6;">CONNECT extendido sobre HTTP/2 o HTTP/3</mark> | No concluyas «no hay WebSockets»: los controles que buscan `Upgrade` son ciegos a este transporte |
| `501 Not Implemented` a un CONNECT con `:protocol` inventado | El servidor soporta CONNECT extendido pero no ese protocolo | Oráculo de qué protocolos acepta el endpoint |
| Error de stream al mandar CONNECT extendido | Falta `SETTINGS_ENABLE_CONNECT_PROTOCOL` (`0x08`) | El servidor no lo anuncia; el transporte va por otra vía |
| `Sec-WebSocket-Protocol: graphql-transport-ws` | graphql-ws, identificación inmediata | Ir directo a `connection_init` y a los límites que solo aplican al HTTP |
| `GET /socket.io/?EIO=4&transport=polling` | socket.io sobre Engine.IO | <mark style="background: #FF5582A6;">El fallback ya está servido</mark>: audita por ahí |
| `POST /chathub/negotiate?negotiateVersion=1` | SignalR | La negociación es HTTP puro: pruébala sin cookie |
| Frames que empiezan por un dígito pegado a un array JSON (`42["x",1]`) | socket.io: Engine.IO `message` + `EVENT` | El primer elemento del array es el nombre del evento: esa es la API |
| JSON terminado en un byte invisible | SignalR: terminador `0x1E` (*record separator*) | Sin saberlo, los mensajes parecen corruptos |
| `{"type":"connection_init"}` | graphql-ws | El `payload` no tiene semántica definida por la spec: la auth es código propio |
| `0{"sid":"...","upgrades":["websocket"]}` | Respuesta de handshake de Engine.IO | El `sid` viaja en query string: ¿se reutiliza desde otra IP? ¿caduca? |
| `40/admin,{"sid":...}` en vez de `CONNECT_ERROR` | **Namespace de socket.io abierto** | Has entrado en un espacio que ningún crawler descubre |
| `"connectionToken":"..."` devuelto a un anónimo | El hub de SignalR está abierto | La spec dice que ese valor *debe mantenerse secreto*, y viaja como `id=` en la URL |
| `availableTransports` incluye `LongPolling` | Fallback en bandeja | Elige ese y audita el hub entero sobre HTTP |
| Omitir `negotiateVersion` funciona | El servidor trata la versión como **0** | En la v0 no hay `connectionToken`: el `connectionId` es identificador y credencial a la vez |
| `{"type":1,"target":"Send","arguments":[...]}` | Invocación de SignalR; `target` es **case-sensitive** | Cada método público del hub es un endpoint; uno sin `[Authorize]` lo invoca cualquiera |
| Invocación sin `invocationId` | Es *non-blocking*: la spec dice que el servidor no debe responder | Útil para disparar una acción sin dejar la respuesta en el historial |
| Código de cierre `4401` | **No** es «token malo»: es «operaste antes del `connection_ack`» | Confundirlo con `4403` lleva a conclusiones falsas sobre la auth |
| Código de cierre `4403` | La autenticación fue **rechazada** | Ahí sí hay un *gate* real |
| `subscribe` sin `connection_init` y **no** llega `4401` | El *gate* de autenticación no existe | El canal admite operaciones anónimas |
| `connection_init` sin `payload` responde `connection_ack` | El canal admite anónimos | Toda la auth de graphql-ws es código propio del servidor |
| La consulta anidada que `POST /graphql` rechaza pasa por `subscribe` | <mark style="background: #8000E1A6;">Los límites viven en el middleware HTTP</mark> | Profundidad, *cost analysis*, rate limiting, persisted queries e introspección se saltan por el transporte WS |
| El `101` repite el token en `Sec-WebSocket-Protocol` | Fuga del secreto en la **respuesta** del handshake | La negociación es un eco; la implementación correcta devuelve el marcador, no el token |
| La conexión se acepta **sin** subprotocolo | Autenticación opcional → bypass | Una sola petición lo prueba |
| El mismo token pasa en Node pero no en el navegador (o al revés) | Discrepancia de parseo de la lista separada por comas (falta un `trim()`) | Señal de que nadie ha mirado ese código: busca más cerca |
| `Origin` manipulado y la conexión devuelve datos | **CSWH confirmado** | Comprobar el `SameSite` de la cookie: decide si hace falta un origen same-**site** |
| La cookie es `Lax` pero el producto reparte subdominios a los usuarios | <mark style="background: #FF5582A6;">El caso Gitpod: `SameSite` no distingue subdominios</mark> | No es un bug, es el diseño. `CVE-2023-0957`, CWE-1385, CVSS 9.6 |
| Un endpoint del propio sitio devuelve HTML controlable | La pregunta deja de ser «¿dónde alojo el payload?» | Cualquier reflejo con `Content-Type` equivocado convierte cross-site en same-site |
| Un segundo `auth` a mitad de conexión cambia la identidad | Re-autenticación sin invalidar estado | Cambio de contexto a voluntad |
| El usuario es expulsado y la conexión abierta sigue funcionando | JWT validado una vez gobierna una conexión de horas | Los `ping` mantienen viva una sesión cuyo token ya caducó |
| `get_x` existe en el bundle | Por simetría, prueba `set_x` y `delete_x` | Acciones que el cliente nunca manda pero el servidor acepta |
| `<script>alert(1)</script>` se inserta pero no ejecuta | Sink `innerHTML`: la spec HTML5 no ejecuta `script` insertado así | Cambiar a un event handler: `<img src=x onerror=...>` |
| El WAF bloquea el payload en `POST` pero no por `ws` | Inspección solo del handshake, no de los mensajes | Es el vector limpio; si además hay inspección en el canal, **fragmenta el frame** |
| Un inspector ve `<img src=x on` y `error=alert(1)>` por separado | Fragmentación (`0x1` con `FIN=0` + `0x0` de continuación) | El navegador reensambla; la firma del WAF no casa. Evasión que casi nadie contempla |

> [!danger]+ Control de alcance
> Dos cosas de este playbook actúan sobre terceros. La primera: el PoC de **CSWH exfiltra datos reales de la víctima** —mensajes, tokens, en el caso Gitpod hasta claves SSH—, así que la demostración se hace entre dos cuentas propias y el destino OOB es tuyo. La segunda: enumerar el vocabulario con un rol bajo **ejecuta las acciones que prueba**; `delete_user` no tiene modo simulación. Antes de barrer el *dispatcher*, separa lo que lee de lo que escribe y deja lo destructivo para el final, sobre datos propios. Y `STEWS` incluye pruebas de DoS (`CVE-2020-27813`, desbordamiento de entero en Gorilla): <mark style="background: #FF5582A6;">esas quedan fuera de cualquier engagement salvo autorización explícita por escrito</mark>.

# Fase 1 · Reconocer que hay un canal, y cuál

Las tres preguntas de reconocimiento, en este orden, y ninguna cuesta una petición nueva:

**¿Qué dice `Sec-WebSocket-Protocol`?** `graphql-transport-ws` canta GraphQL. Un valor propio canta protocolo a medida y te dice que vas a tener que leer el cliente.

**¿Qué pinta tiene la URL del handshake?** `/socket.io/?EIO=4` es socket.io. `/negotiate` es SignalR. `/live`, `/cable` y `/socket` apuntan a Phoenix LiveView, ActionCable y Phoenix.

**¿Cómo empiezan los frames?** Un dígito pegado a un array JSON, socket.io. Un JSON terminado en `0x1E`, SignalR. `{"type":"connection_init"}`, graphql-ws.

Antes de esas tres hay una pregunta previa que se salta casi siempre: **¿seguro que estás viendo el tráfico?** Si el objetivo está tras un CDN que negocia HTTP/2 o HTTP/3, el WebSocket puede ir por CONNECT extendido (`RFC 8441` para H2, `RFC 9220` para H3) y entonces no hay `101`, no hay `Connection: Upgrade`, y `Sec-WebSocket-Key` y `Sec-WebSocket-Accept` sencillamente no existen. <mark style="background: #FFB86CA6;">Un WebSocket multiplexado dentro de HTTP/2 no se parece a un WebSocket</mark> para cualquier herramienta que busque el patrón `Upgrade`.

Para Phoenix y cualquier pila que no reconozcas, el método es el de siempre: leer el cliente oficial de la librería para deducir el framing. Siempre está publicado y es la fuente más fiable.

# Fase 2 · El fallback HTTP

Es la jugada de mayor retorno del sub-tema y va aquí, antes de cualquier prueba manual, porque si prospera el resto del playbook sobra.

| Pila | Cómo se fuerza el transporte HTTP |
| - | - |
| socket.io | `?EIO=4&transport=polling` en lugar de `transport=websocket` |
| SignalR | `LongPolling` o `ServerSentEvents` de `availableTransports` |
| graphql-ws | No tiene fallback propio, pero la misma API suele estar en `POST /graphql` |

Estas librerías lo conservan por diseño —nacieron cuando los WebSockets no estaban garantizados tras proxies corporativos—, así que no es un descuido que vayan a quitar. Con el fallback activo, el hub o el namespace entero se audita con Intruder, Autorize, `ffuf` y el escáner funcionando con normalidad.

El `negotiate` de SignalR merece tres pruebas propias aunque no uses el fallback: si responde con `connectionToken` a un anónimo, el hub está abierto; si acepta que omitas `negotiateVersion`, vuelves a un modelo más débil donde el `connectionId` es identificador y credencial; y el `connectionToken` viaja como `id=` en la URL, o sea en los logs.

Cuando no hay fallback —`ws` crudo o protocolo a medida— la alternativa es construirlo: un **middleware** local que recibe el payload por un parámetro HTTP, abre la conexión y lo reenvía. `ws-harness` lo hace con un marcador `[FUZZ]` sin escribir código, y `wsrepl` cubre el trabajo interactivo. Ese patrón es lo que permite apuntar `sqlmap` a un endpoint que no habla `ws://`, y da además control total sobre el handshake: cabeceras, `Origin`, cookies, el formato JSON exacto.

# Fase 3 · El vocabulario

Del bundle salen los nombres, y los nombres son los endpoints.

- **socket.io**: todos los `socket.on('…')` y `socket.emit('…')`. Los del lado servidor se adivinan por simetría y se prueban. Los **namespaces** se fuzzean con `40/<namespace>,` — y un detalle de la spec ayuda: el namespace no puede contener una coma, porque la coma es el delimitador.
- **SignalR**: los `target` de las invocaciones. En caja blanca o con los ensamblados a mano, directamente de la clase del hub.
- **graphql-ws**: el esquema, si la introspección está abierta por el canal `ws` aunque esté cerrada por HTTP.
- **Protocolo a medida**: todos los valores posibles de `type`/`action`/`event`/`op` del cliente.

Lo que buscas después son **las acciones que el cliente nunca manda pero el servidor acepta**: restos de depuración, acciones de admin que el front-end oculta. Con código es un `grep` por el *dispatcher*; en caja negra, simetría.

# Fase 4 · Dónde viaja el token

La API `WebSocket` del navegador no deja poner cabeceras —solo URL y lista de subprotocolos—, y de esa limitación nacen los cuatro patrones que vas a encontrar. Cada uno tiene su fuga, y saber cuál usa el objetivo determina qué ataques aplican.

**Cookie** → es el camino por defecto y lo que habilita el CSWH. Comprobar el atributo `SameSite` y si el servidor valida el `Origin`.

**Query string** → el token se registra donde un cuerpo no se registra. Buscarlo, en orden de acierto: logs de acceso del servidor, del balanceador y del CDN; trazas de APM (el *breadcrumb* de la conexión lleva la URL); el propio bundle si es de larga vida; capturas y PoCs publicadas en reportes del mismo programa; historial del navegador y proxy de inspección TLS corporativo. <mark style="background: #FFB86CA6;">Si además no caduca, un token de un log de hace meses sigue valiendo</mark>.

**`Sec-WebSocket-Protocol`** → el truco que usa media industria porque es lo único que el navegador deja controlar aparte de la URL. El problema es de diseño: el campo existe para negociar un subprotocolo, y la negociación es un **eco**. El servidor tiene que responder con uno de los valores que mandó el cliente, y una implementación ingenua devuelve el token — que aparece entonces también en la respuesta del handshake.

**Primer mensaje** → conceptualmente el más limpio, pero mueve el problema a la máquina de estados. Las tres preguntas: ¿qué puede hacer la conexión antes de autenticarse (abre y manda directamente el mensaje interesante), se puede re-autenticar a mitad de conexión, y caduca algo alguna vez?

# Fase 5 · CSWH

El ataque propio del protocolo, y la razón de que sea más grave que un CSRF: una vez establecida la conexión cross-origin, el atacante tiene **lectura y escritura** completas sobre el canal. Es un CSRF con respuesta legible, y permite encadenar varios mensajes reaccionando a lo que llega.

La confirmación es un `Clone` del handshake en Burp cambiando el `Origin` y manteniendo la cookie. Si el servidor responde con datos, es CSWH.

El error de triaje está en el `SameSite`, y es el matiz que convierte esto en un hallazgo crítico y no en una curiosidad histórica: <mark style="background: #FF5582A6;">`SameSite` se define sobre el *site*, no sobre el *origin*, así que no distingue subdominios en absoluto</mark>, ni siquiera en `Strict`. Hay tres vías habituales para servir JavaScript desde el mismo dominio registrable: un *subdomain takeover*, un XSS en cualquier subdominio por irrelevante que sea, y —la que se pasa por alto porque no es un bug— **una feature del producto que reparte subdominios a los usuarios**. Gitpod daba un workspace con capacidad de servir contenido a cada usuario; el resto fue encadenar JSON-RPC hasta `addSSHPublicKey` y tener acceso SSH a los workspaces de la víctima.

El detalle de tradecraft que conviene robar de ahí: cuando `SameSite` te bloquea, la pregunta no es «¿dónde alojo mi payload?» sino **«¿qué endpoint dentro del sitio puedo hacer que devuelva HTML?»**. Un reflejo con el `Content-Type` equivocado, un subidor que sirve desde el mismo dominio, una página de error configurable — cualquiera convierte un atacante cross-site en uno same-site y tumba toda la familia de defensas basadas en `SameSite`.

Y la nota operativa para 2026: el handshake lleva `Sec-Fetch-Site` como cualquier petición HTTP, así que un middleware de [[09 - Fetch Metadata y el diseño anti-CSRF de 2026|Fetch Metadata]] cierra el CSWH sin tokens ni validación manual. Si lo ves activo y solo admite `same-origin`, esta rama está cerrada y toca pasar a la siguiente.

# Fase 6 · Autorización por mensaje

La fase que justifica el sub-tema. Es independiente del patrón de autenticación: el servidor valida *quién eres* al abrir y nunca vuelve a preguntar *si puedes hacer esto*.

1. **Enumera el vocabulario** (fase 3). Lo que el cliente sabe mandar es la lista de endpoints no documentados.
2. **Prueba cada uno con el rol más bajo.** Es BFLA sobre un canal donde ninguna herramienta de autorización automática llega, Autorize incluida, porque no hablan WebSocket. `SocketSleuth` cubre justo ese hueco con su flujo de dos sockets de privilegio distinto.
3. **IDOR en los identificadores** de cada mensaje: `order_id`, `user_id`, `room_id`, `channel`, `topic`. Las salas y los canales son especialmente productivos — suscribirse a un canal ajeno es lectura continua de datos ajenos, no un acceso puntual, y suele bastar con pedirlo.
4. **Acciones que el cliente nunca manda.**

<mark style="background: #FFB86CA6;">Tres razones acumuladas explican por qué esto se escapa de casi todas las auditorías</mark>: los escáneres DAST no hablan WebSocket, las extensiones de autorización de Burp operan sobre peticiones HTTP y no sobre mensajes, y los WAF inspeccionan el handshake pero no los mensajes de una conexión establecida. El resultado es una API entera —a veces la API principal de la aplicación, en chats, *trading*, colaboración en vivo o dashboards— sin probar por nadie. La razón es de tooling, no de dificultad.

# Fase 7 · Inyección y triaje

Cada campo de cada mensaje es un punto de entrada de primer nivel: XSS, SQLi, command injection, LFI, SSTI. Dos gotchas que cuestan tiempo si no se saben: en un sink `innerHTML` el `<script>` no se ejecuta (hay que usar un event handler), y `sqlmap` no habla `ws://` (middleware o `ws-harness`).

Si hay inspección en el canal, **fragmenta**. Un mensaje lógico puede partirse en un `0x1` con `FIN=0` más frames `0x0` de continuación, y un inspector que mire frame a frame no casa la firma mientras el navegador reensambla el mensaje completo. Los frames de control (`ping`/`pong`/`close`) no se fragmentan, y los `ping` son además el mecanismo que mantiene viva una sesión cuyo token ya debería haber caducado.

En el triaje, el impacto se mide **en el contexto de la víctima**: un XSS por WebSocket en un chat golpea al admin, no a ti, así que es stored a efectos prácticos. Un CSWH sobre un endpoint que devuelve mensajes es *medium*; el mismo sobre una API JSON-RPC con métodos de escritura es la cadena de Gitpod. Y una falta de autorización por mensaje se reporta **por acción**, no como «el WebSocket no valida permisos»: cada `action` sin comprobación es un hallazgo con su propio impacto.

## Límites de alcance

Quedan fuera: la explotación de las clases de inyección en sí (cada una tiene su sub-tema), la mecánica de GraphQL más allá de lo que cambia por ir sobre `ws` —[[02 - Introspección y fuga de esquema|introspección]] y [[07 - Abuso de coste - aliasing, batching y DoS|abuso de coste]] tienen su propio tratamiento—, los servidores WebSocket en `localhost` de las extensiones de IDE ([[08 - El puesto del desarrollador - servidores locales de las extensiones]]) y la instalación de `SocketSleuth`, que vive en [[00 - SocketSleuth - instalación, pestañas y flujo de trabajo]]. Las pruebas de DoS contra implementaciones concretas quedan fuera por política, no por alcance técnico.

# Criterio de abandono

1. **No hay `Upgrade` ni CONNECT extendido ni tráfico en tiempo real.** Antes de concluirlo, comprueba HTTP/2: es el falso negativo número uno de este sub-tema.
2. **El fallback HTTP funciona.** No es abandono: es que este playbook sobra y la auditoría sigue por el camino normal, que es mejor. Vuelve aquí solo si el fallback está deshabilitado.
3. **El middleware de Fetch Metadata rechaza el handshake cross-site en todos los endpoints.** La rama CSWH está cerrada; sigue por autorización por mensaje, que no depende del origen.
4. **La cookie es `Strict`, el objetivo está bajo un sufijo público de la PSL y no hay endpoint del sitio que devuelva HTML controlable.** Sin camino same-site, el CSWH no existe. No gastes más en esa rama.
5. **Cada `action` del vocabulario comprueba rol y propiedad, y los identificadores están vinculados a la sesión.** Enumeradas todas y ninguna falla significa cerrado. Es raro, pero pasa en backends que comparten el middleware con el de HTTP.
6. **El token va en el primer mensaje, la conexión no acepta nada antes del `auth`, no admite re-autenticación y caduca.** Los cuatro, no tres. Si los cuatro se cumplen, la máquina de estados está bien.
7. **`STEWS` no reporta nada.** Eso no es información: su base de fingerprints está parada en enero de 2022 y sus cuatro CVE son de 2020-2021. <mark style="background: #FF5582A6;">Un negativo significa «no corre una versión de 2020»</mark>, no «es seguro». Úsalo solo para automatizar las variaciones de `Origin` y saca el fingerprint del handshake y del framing, que además te da el vocabulario.
8. **El canal no transporta nada sensible ni ejecuta ninguna acción de estado.** Un WebSocket de telemetría o de *presence* sin datos ni escritura no merece las siete fases.

> [!info]+ Las notas que sostienen cada fase
> **Protocolo, frames y transporte**: [[00 - Introducción a los WebSockets]] · **Herramientas de análisis**: [[01 - Análisis de WebSockets en Burp]] · **XSS**: [[02 - Explotación de XSS vía WebSockets]] · **SQLi y el middleware**: [[03 - Explotación de SQLi vía WebSockets]] · **CSWH**: [[04 - Cross-Site WebSocket Hijacking (CSWH)]] · **Autenticación y autorización**: [[05 - Autenticación y autorización en WebSockets]] · **Frameworks y fallback**: [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws]] · **Arsenal y prevención**: [[07 - Herramientas, detección y prevención de WebSockets]]
>
> **Transversales**: [[01 - Fundamentos y defensas de CSRF]] · [[09 - Fetch Metadata y el diseño anti-CSRF de 2026]] · [[01 - Identificación y explotación de Subdomain Takeover]] · [[02 - Introspección y fuga de esquema]] · [[07 - Abuso de coste - aliasing, batching y DoS]] · [[07 - Lógica multi-tenant y de organización]] · [[00 - SocketSleuth - instalación, pestañas y flujo de trabajo]] · [[08 - El puesto del desarrollador - servidores locales de las extensiones]] · [[06 - Introducción a HTTP Request Smuggling]]
