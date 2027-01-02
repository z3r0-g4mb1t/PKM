---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
  - Tipo/Deteccion
Descripción: "Clientes CLI, fingerprinting de la implementación del servidor y las defensas que de verdad cierran el canal WebSocket"
Fecha de actualización: 2026-12-29
Nota previa: "[[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws]]"
Nota siguiente: "[[08 - Playbook de WebSockets]]"
Area: "[[WebSockets.base|WebSockets]]"
---

Cierre del sub-tema: herramientas CLI para interactuar y automatizar, un fingerprinter/detector, y las defensas.

# Interactuar por CLI

Además de [[01 - Análisis de WebSockets en Burp|Burp]], hay clientes de línea de comandos que funcionan como `netcat`/`curl` para `ws://`: <mark style="background: #ADCCFFA6;">`wscat` y `websocat`</mark>. Son ideales para scripting, PoCs rápidas y pipelines.

```shell-session
$ chmod +x websocat_max.x86_64-unknown-linux-musl
$ ./websocat ws://172.17.0.2/echo
Hello EchoServer!
Hello EchoServer!
```

`websocat --help=long` expone modos avanzados (servidor, proxy, puentes). Es también la base para montar el [[03 - Explotación de SQLi vía WebSockets|middleware que puentea sqlmap]] u otras herramientas HTTP.

Dos herramientas dedicadas generalizan ese trabajo manual:
- <mark style="background: #ADCCFFA6;">**`wsrepl`**</mark> (Doyensec, 2023): un REPL interactivo en Python para WebSockets orientado a *pentesting* — interopera con los argumentos de `curl`, soporta plugins y automatiza el envío/recepción sin escribir un cliente a mano.
- <mark style="background: #ADCCFFA6;">**`ws-harness`**</mark> (VDA-Labs): puente HTTP↔WebSocket con marcador `[FUZZ]` que expone un WebSocket como si fuera un endpoint HTTP — permite lanzar `sqlmap`/`ffuf`/Burp contra él **sin** reconstruir a mano el middleware Flask de la [[03 - Explotación de SQLi vía WebSockets|nota de SQLi vía WebSocket]].

# SocketSleuth: el Intruder que a Burp le falta

El hueco real de [[01 - Análisis de WebSockets en Burp|Burp]] con WebSockets no es ver los mensajes —eso lo hace— sino que <mark style="background: #FF5582A6;">**Intruder no puede apuntar a un mensaje de WebSocket**</mark>. Sin eso, enumerar métodos de una API JSON-RPC o fuzzear un campo obliga a repetir el mensaje a mano, uno por uno.

`SocketSleuth` es la extensión que lo cubre, y existe porque la **Montoya API** (oct-2022) fue la primera en dar a las extensiones acceso a los WebSockets de Burp. Aporta cuatro pestañas —*Connection Manager*, *Match & Replace*, *AutoRepeater* e *Intruder*— y dos flujos que justifican instalarla: el **testeo de autorización** reenviando entre dos sesiones con privilegios distintos, y la **enumeración de métodos JSON-RPC** usando los códigos de error como oráculo.

> [!important]+ Tratamiento completo en su propio set
> <mark style="background: #FFB8EBA6;">No está en la BApp Store y el repositorio no publica *releases*</mark>, así que hay que compilarla con Maven. La instalación paso a paso, qué hace exactamente cada pestaña y los dos flujos de trabajo desarrollados están en [[00 - SocketSleuth - instalación, pestañas y flujo de trabajo]], dentro de [[SocketSleuth.base|su set de herramienta]].

# Fingerprint y detección: STEWS, con una advertencia grande

> [!danger]+ STEWS lleva cinco años sin tocarse — úsalo sabiendo qué esperas de él
> Verificado el **2026-12-21** contra el repositorio: <mark style="background: #FF5582A6;">último commit el **10 de enero de 2022**, 17 commits en total y ninguna release publicada</mark>. El `README` no declara el proyecto archivado ni deprecado, simplemente está parado. Las consecuencias concretas:
>
> - **Sus comprobaciones de CVE son arqueología.** `CVE-2021-32640`, `CVE-2020-7662`, `CVE-2020-7663` y `CVE-2020-27813` están parcheadas desde hace años en cualquier dependencia con mantenimiento. Un resultado negativo no significa "el objetivo es seguro", significa "el objetivo no corre una versión de 2020".
> - **Su base de fingerprints no conoce** nada posterior a 2021: ni las versiones actuales de las librerías, ni los frameworks de [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws|la nota anterior]].
> - **Sigue siendo útil para una cosa**: la prueba automatizada de variaciones de `Origin`, que es tediosa a mano. Úsalo para eso y no como "el escáner de WebSockets".
>
> En 2026 el fingerprinting que de verdad informa es **leer el handshake y el framing** ([[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws|las tres preguntas de reconocimiento]]): el subprotocolo, la ruta del handshake y la forma del primer frame te dicen la librería con más fiabilidad que una batería de opcodes raros, y además te dan el vocabulario de la API.

<mark style="background: #FFB86CA6;">**STEWS** (Security Testing and Enumeration of WebSockets)</mark> tiene dos módulos:

## Fingerprinting

Identifica la **implementación** del servidor WebSocket (Gorilla, Tornado, `ws` de Node, Spring Boot, `flask_sock`…) analizando su comportamiento ante opcodes, RSV bits, versiones, extensiones y subprotocolos. Conocer la librería permite ataques dirigidos y buscar CVEs conocidas:

```shell-session
$ python3 STEWS-fingerprint.py -u websockets.htb/messages -n -a
>>>Most likely server: Faye, Gorilla, Python websockets, Python Tornado -- % match: 100.0
```

(La URL va **sin** esquema. Distintas series de tests, `-1` a `-7`, o `-a` para todas.)

## Detección de vulnerabilidades

Prueba CSWH y CVEs públicas de implementaciones concretas:

```shell-session
$ python3 STEWS-vuln-detect.py -n -u websockets.htb/messages -1
>>>Note: allowed http or https for origin
>>>Note: allowed null origin
>>>VANILLA CSWSH DETECTED: likely vulnerable to vanilla CSWSH (any origin)
```

Los flags de detección, verbatim de su `README`: `-1` CSWSH genérico · `-2` `CVE-2021-32640` (`ws`, ReDoS en `Sec-Websocket-Protocol`) · `-3` `CVE-2020-7662` y `CVE-2020-7663` (faye, ReDoS en `Sec-WebSocket-Extensions`) · `-4` `CVE-2020-27813` (Gorilla, DoS por desbordamiento de entero).

<mark style="background: #FFB8EBA6;">Dos limitaciones, no una</mark>. La conocida: STEWS solo juega con variaciones del `Origin`, así que detecta el CSWH "vainilla" pero no los que no dependen de esa cabecera. Y la que importa más: <mark style="background: #FF5582A6;">las cuatro CVE son de 2020-2021</mark>, así que el módulo de vulnerabilidades no cubre nada de los últimos cinco años. Para CVE actuales de una implementación concreta, el camino es identificar la librería y su versión y consultar su advisory —[GitHub Advisory Database](https://github.com/advisories), [NVD](https://nvd.nist.gov/) o el propio `CHANGELOG`—, no esperar que una herramienta parada en 2022 lo sepa.

# Prevención

## CSWH

Cortar el CSRF sobre el handshake (validar `Origin`, tokens anti-CSRF en el handshake, `SameSite=Lax`/`Strict`) neutraliza el CSWH. El detalle está en [[04 - Cross-Site WebSocket Hijacking (CSWH)#Prevención|su propia nota]].

## General para WebSockets

- <mark style="background: #8000E1A6;">**Siempre `wss://`**</mark> sobre `ws://`, por el cifrado TLS.
- **Sanear los datos** recibidos por WebSocket según su uso (query SQL → parametrizar; DOM → escapar/`textContent` para evitar [[02 - Explotación de XSS vía WebSockets|XSS]]), <mark style="background: #FF5582A6;">en **ambas** direcciones</mark>: el servidor no confía en el cliente **ni** el cliente en el servidor (un [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]] o un servidor comprometido puede enviar payloads maliciosos al cliente).

> [!tip]+ Flujo recomendado para WebSockets
> Versión operativa completa, con señales y criterio de abandono: [[08 - Playbook de WebSockets]].
>
> 1. **Identificar la pila, no solo el socket.** Localiza `ws://`/`wss://` en el tráfico y el JS, y responde a las [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws|tres preguntas de reconocimiento]]: subprotocolo, ruta del handshake, forma del primer frame. Comprueba también si el transporte va por CONNECT extendido sobre HTTP/2 ([[00 - Introducción a los WebSockets|RFC 8441]]), porque entonces no verás ningún `Upgrade`.
> 2. **Buscar el fallback HTTP antes que nada.** `transport=polling` en socket.io, `LongPolling` en SignalR, `POST /graphql` en graphql-ws. Si lo encuentras, <mark style="background: #FF5582A6;">el resto de la auditoría se hace con tus herramientas de siempre</mark> y este flujo sobra.
> 3. **Mapear el vocabulario.** Extrae del bundle todos los nombres de evento/acción/método. Esa lista **es** la superficie de la API, y no la produce ningún crawler.
> 4. **Analizar**: [[01 - Análisis de WebSockets en Burp|Burp]] WebSockets history + Repeater, y lectura del JS cliente (dónde acaba `ev.data`).
> 5. **Autenticación y autorización**, que es donde está el hallazgo probable: [[05 - Autenticación y autorización en WebSockets|¿dónde viaja el token, y se comprueba el permiso en cada mensaje o solo al abrir?]] Prueba cada acción con el rol más bajo.
> 6. **Inyección** en cada campo de cada mensaje: [[02 - Explotación de XSS vía WebSockets|XSS]] (event handlers, no `<script>`), [[03 - Explotación de SQLi vía WebSockets|SQLi]] (middleware + sqlmap), command injection, LFI. Si hay inspección en el canal, fragmenta el frame.
> 7. **CSWH**: validación de `Origin`/token anti-CSRF en el handshake, con el matiz de `SameSite` ([[04 - Cross-Site WebSocket Hijacking (CSWH)|detalle]]).
> 8. **Reportar** con el impacto en el contexto de la víctima.

Con esto cerramos el sub-tema. Los WebSockets comparten tesis con sus dos vecinos de origen —[[00 - Introducción a DNS Rebinding|DNS rebinding]] y los [[00 - Introducción a los ataques de segundo orden|ataques de segundo orden]]—: los tres <mark style="background: #ADCCFFA6;">explotan **suposiciones** de las defensas</mark>, no fallos de parseo. Que el DNS no cambia entre dos resoluciones; que el input solo importa donde entra; que lo que protege el HTTP protege todo canal. Cuando busques una vía en un objetivo endurecido, esa es la pregunta productiva: **¿qué está dando por sentado el filtro?**

## Referencias

- [websocat](https://github.com/vi/websocat) · [wscat](https://github.com/websockets/wscat) · [STEWS](https://github.com/PalindromeLabs/STEWS) · [wsrepl](https://github.com/doyensec/wsrepl) · ws-harness (VDA-Labs)
- [SocketSleuth](https://github.com/snyk/socketsleuth) — repositorio oficial. **Verificado el 2026-12-29**: último commit 20-oct-2026, sin *releases* (hay que compilar con Maven), no está en la BApp Store, requiere Burp ≥ 2022.9.5
- Snyk Labs — [SocketSleuth: Improving security testing for WebSocket applications](https://labs.snyk.io/resources/socketsleuth-improving-security-testing-for-websocket-applications/) (Elliot Ward, 6-sep-2023) — el anuncio con el desglose de las cuatro herramientas y el patrón de testeo de autorización con dos sockets
- [JSON-RPC 2.0 — Error object](https://www.jsonrpc.org/specification#error_object) — los códigos que hacen de oráculo en la enumeración de métodos: `-32601` *Method not found* frente a `-32602` *Invalid params*. Verificado el 2026-12-29
- PortSwigger — [WebSockets security](https://portswigger.net/web-security/websockets)
- OWASP — [WebSocket security cheat sheet / testing](https://owasp.org/www-project-web-security-testing-guide/)
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
