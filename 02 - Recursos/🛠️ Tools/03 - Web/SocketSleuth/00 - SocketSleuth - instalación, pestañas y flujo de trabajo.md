---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - WebSockets
  - Tipo/Introduccion
Descripción: "La extensión de Burp que cubre el hueco de Intruder con WebSockets: cómo compilarla, qué hace cada pestaña y los dos flujos que la justifican"
Fecha de actualización: 2026-12-29
Nota previa:
Nota siguiente:
Area: "[[SocketSleuth.base|SocketSleuth]]"
---

El hueco real de [[01 - Análisis de WebSockets en Burp|Burp]] con WebSockets no es ver los mensajes —eso lo hace— sino que <mark style="background: #FF5582A6;">**Intruder no puede apuntar a un mensaje de WebSocket**</mark>. Sin eso, enumerar métodos de una API JSON-RPC o fuzzear un campo obliga a repetir el mensaje a mano, uno por uno. `SocketSleuth` es la extensión que cubre eso, y existe porque la **Montoya API** (oct-2022) fue la primera en dar a las extensiones acceso a los WebSockets de Burp.

# Instalación: hay que compilarla

<mark style="background: #FFB8EBA6;">No está en la BApp Store y el repositorio no publica *releases*</mark>, así que no hay JAR descargable: se construye. Requiere Burp Suite **2022.9.5 o superior** (Pro o Community) y Maven.

```shell-session
$ git clone https://github.com/snyk/socketsleuth.git
$ cd socketsleuth
$ mvn clean package
```

El artefacto queda en `SocketSleuth/target/SocketSleuth-<VERSION>-jar-with-dependencies.jar` y se carga desde `Extensions → Installed → Add`. <mark style="background: #ADCCFFA6;">Hay que coger el JAR `-jar-with-dependencies`</mark>, no el otro: el JAR delgado no lleva las dependencias y Burp lo rechaza al cargarlo.

> [!info]+ Estado del proyecto (comprobado el 2026-12-29)
> El README sigue describiéndola como *beta*, pero **el repositorio está vivo**: último commit el 20-oct-2026, 4 issues y 3 PRs abiertos, sin archivar. Es una situación distinta de la de **STEWS** (más abajo): aquí no hay bitrot, solo falta de empaquetado. Verificado directamente contra [github.com/snyk/socketsleuth](https://github.com/snyk/socketsleuth).

# Qué aporta cada pestaña, y cuándo usarla

| Herramienta | Qué hace | Para qué la usas de verdad |
| - | - | - |
| **Connection Manager** | Historial de handshakes con host, nº de mensajes y estado (vivo/cerrado); permite ver el handshake y el contenido crudo o como JSON | Es el *HTTP history* de los WebSockets. El primer paso de cualquier auditoría: saber **cuántos** sockets abre la app y a qué hosts |
| **Match & Replace** | Reglas de interceptación sobre el contenido de los mensajes, con cadena literal o expresión regular | Reescribir un `userId` o un `role` en **todos** los mensajes sin tocar cada uno. Equivale al match&replace de Proxy, que no cubre WebSockets |
| **AutoRepeater** | Toma socket origen, socket destino y dirección, y **reenvía** los mensajes del origen que casen por el destino | <mark style="background: #FFB86CA6;">La joya para autorización</mark>: ver abajo |
| **Intruder** | Dos ataques: *JSON RPC method discovery* y *Sniper* (posiciones de payload, con listas simples o numéricas) | Enumerar la superficie de una API JSON-RPC, e IDOR por fuerza bruta sobre identificadores |

# El patrón que justifica la herramienta: testeo de autorización

El `AutoRepeater` resuelve el problema más tedioso del tema. <mark style="background: #8000E1A6;">Abres **dos** sesiones del mismo socket con privilegios distintos</mark> —una de administrador y otra de usuario raso— y configuras el reenvío de la primera a la segunda. A partir de ahí, cada acción que haces como administrador en la interfaz se reproduce automáticamente por el canal del usuario raso, y comparas las respuestas:

- Si la sesión sin privilegios recibe los mismos datos → **fallo de autorización** en ese método.
- Si recibe un error → el control existe para ese método concreto.

Es exactamente el modelo de trabajo de `Autorize` y `AutoRepeater` en HTTP, llevado al socket. La diferencia frente a hacerlo a mano es de orden de magnitud: una aplicación de chat o un panel en tiempo real mueve decenas de tipos de mensaje, y probarlos uno a uno no es viable en un engagement con calendario.

# Enumeración de métodos JSON-RPC

El ataque *JSON RPC method discovery* ataca la convención del protocolo: el cliente manda `{"jsonrpc":"2.0","id":1,"method":"<nombre>","params":[]}` y el servidor distingue *"método no existe"* de *"método existe pero los parámetros están mal"* con códigos de error distintos (`-32601` frente a `-32602`). <mark style="background: #FF5582A6;">Esa diferencia es un oráculo</mark> que convierte una wordlist de nombres de método en un inventario de la API, incluidos los métodos que el front-end nunca llama.

Es justo la primitiva que hizo falta en el [[04 - Cross-Site WebSocket Hijacking (CSWH)|caso Gitpod]]: `getGitpodTokens`, `getOwnerToken` y `addSSHPublicKey` no estaban documentados — se encontraron enumerando la API JSON-RPC detrás del socket.


## Referencias

- [SocketSleuth](https://github.com/snyk/socketsleuth) — repositorio oficial y única vía de obtención (no hay *releases* ni BApp Store). **Verificado el 2026-12-29**: último commit el 20-oct-2026, 4 issues y 3 PRs abiertos, sin archivar
- Snyk Labs — [SocketSleuth: Improving security testing for WebSocket applications](https://labs.snyk.io/resources/socketsleuth-improving-security-testing-for-websocket-applications/) — el porqué de la herramienta y el recorrido por sus pestañas
- [JSON-RPC 2.0 — Error object](https://www.jsonrpc.org/specification#error_object) — `-32601` (*Method not found*) frente a `-32602` (*Invalid params*), los códigos que hacen de oráculo en la enumeración
- Burp Suite — [Montoya API](https://portswigger.github.io/burp-extensions-montoya-api/) — la API que hizo posible el acceso a WebSockets desde una extensión
- Contexto de uso en el tema: [[07 - Herramientas, detección y prevención de WebSockets]] y [[04 - Cross-Site WebSocket Hijacking (CSWH)]]
