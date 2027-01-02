---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
Descripción: "Las extensiones del IDE levantan servidores HTTP y WebSocket en localhost que una página web cualquiera puede alcanzar, y el estado de esa superficie tras Local Network Access"
Fecha de actualización: 2026-12-29
Nota previa: "[[07 - Repo jacking - reclamación de namespaces abandonados]]"
Nota siguiente: "[[09 - Playbook de supply chain web]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

Las tres capas de [[00 - Introducción a la supply chain web|la introducción]] —dependencias, pipeline, infraestructura— dejan fuera una cuarta que es la más directa de todas: <mark style="background: #ADCCFFA6;">el puesto del desarrollador</mark>. Quien ejecuta código en la máquina de un mantenedor no necesita secuestrar ningún namespace ni envenenar ningún artefacto: firma y empuja commits con sus credenciales.

El vector concreto de esta nota es una propiedad poco conocida del tooling moderno: **las extensiones del IDE levantan servidores HTTP y WebSocket en `localhost`**, para previsualizar PDF, servir Markdown renderizado o recibir ficheros. Esos servidores no se diseñan como superficie expuesta porque «solo escuchan en local» — y sin embargo <mark style="background: #FFB86CA6;">cualquier página web que el desarrollador visite puede hablarles</mark>.

# El modelo de ataque

```mermaid
flowchart LR
    A["El dev abre un .tex / .md<br/>→ la extensión se activa"] --> B["Servidor HTTP o WS<br/>en 127.0.0.1:PUERTO"]
    C["El dev visita una web<br/>del atacante"] --> D["JS descubre el puerto"]
    D --> E["Habla con el servidor local"]
    B --> E
    E --> F["Lectura de ficheros,<br/>escritura o ejecución"]
```

Hacen falta dos condiciones, y la segunda es la que la gente olvida al evaluar el riesgo: el servidor local tiene un bug, **y** el navegador del desarrollador llega hasta él. No es una cadena que se dispare sola por abrir un repositorio: requiere que la víctima navegue a una página controlada por el atacante mientras el IDE está abierto. El precedente famoso de la clase es `CVE-2019-13567`, el servidor local de ZoomOpener.

# Los tres bugs y lo que enseña cada uno

Los hallazgos concretos son de 2021 y las versiones están obsoletas; lo que no envejece es **el tipo de fallo y la técnica de descubrimiento**, que es lo que se reutiliza.

## 1 · Inyección de comandos vía WebSocket — LaTeX Workshop

Abrir un `.tex` arrancaba un servidor HTTP y uno WebSocket en un **puerto aleatorio**, para la previsualización del PDF. La extensión pasaba sin sanear un campo del mensaje WebSocket a la API `openExternal` de VS Code:

```javascript
ws.send(JSON.stringify({ type: 'external_link', url: 'file:///ruta/a/un/ejecutable' }));
```

El problema del atacante no era el payload: era **encontrar el puerto**. Y la solución es la parte que merece robarse.

> [!important]+ El truco de descubrimiento de puerto que sortea el *throttling*
> Fuerza bruta directa por WebSocket no funciona: Chrome estrangula los intentos tras una decena. Pero <mark style="background: #FF5582A6;">los servidores HTTP y WebSocket compartían el mismo puerto</mark>, así que el atacante detecta el puerto abierto **por HTTP** —cargando un favicon en un `<img>` y mirando si dispara `onload` u `onerror`— y solo entonces abre el WebSocket contra el puerto ya confirmado.
>
> ```javascript
> for (let p = 49152; p <= 65535; p++) {          // rango efímero: 13.383 puertos
>   const img = new Image();
>   img.onload  = () => abrirWS(p);               // el puerto responde
>   img.onerror = () => {};                       // cerrado o no es el servicio
>   img.src = `http://127.0.0.1:${p}/favicon.ico`;
> }
> ```
>
> El barrido completo del rango efímero llevaba unos 30 segundos en macOS. La lección general: **cuando un canal está limitado, busca otro canal contra el mismo recurso**. Es el mismo razonamiento que los oráculos de [[02 - Identificación de SSRF|identificación de SSRF]].

La corrección que señalan los propios investigadores es de una línea: **validar la cabecera `Origin`** en el servidor WebSocket. Es exactamente la misma defensa que en un [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]] clásico, porque es el mismo ataque — solo cambia que el servidor está en `localhost`.

## 2 · Path traversal más bypass de same-origin — Open In Default Browser

Servidor HTTP en un **puerto fijo** (`52330`) para previsualizar HTML, con un path traversal:

```text
http://127.0.0.1:52330/?/../../../../../../.ssh/id_rsa.pub
```

Aquí el obstáculo es distinto: la SOP impide **leer** la respuesta cross-origin. El encadenado para esquivarla es lo interesante, y es un patrón reutilizable:

1. La extensión sirve HTML, CSS y JS que le pasa el atacante → el atacante consigue **XSS en el propio origen** `127.0.0.1:52330`.
2. Fuerza la descarga del payload sin interacción: un `<a>` oculto con atributo `download` y una URL `data:`, pulsado desde script. El fichero cae en `Downloads`.
3. Abre iframes ocultos contra `localhost:52330` con hasta diez niveles de `../` hasta dar con el fichero descargado — no sabe la profundidad exacta, así que prueba todas.
4. Ya ejecutando **en el origen del servidor local**, el payload lee los ficheros que quiera y devuelve el resultado a la página del atacante por `postMessage`.

<mark style="background: #8000E1A6;">La SOP no se rompe: se cumple, haciendo que el código del atacante *sea* del mismo origen</mark>. El mismo bug estaba en Instant Markdown. Un apunte honesto sobre el impacto: la demo roba `id_rsa.pub`, la clave **pública** — el valor real está en poder leer rutas arbitrarias, no en ese fichero concreto.

## 3 · Zip Slip más ausencia de CSRF — Rainbow Fart

Servidor en el puerto `7777` con un endpoint `/import-voice-package` que descomprimía un ZIP subido sin validar las rutas de las entradas:

```shell-session
$ zipinfo malicioso.zip
../../../../../../../../home/dev/.bashrc
```

Dos fallos que se multiplican: el **Zip Slip** permite escribir fuera del directorio de trabajo (sobrescribir `.bashrc` es ejecución en la siguiente shell), y la **ausencia de protección CSRF** permite que una página del atacante envíe el ZIP sola con un formulario `multipart` auto-enviado. <mark style="background: #FFB86CA6;">Un `POST` con `enctype="multipart/form-data"` es una petición *simple* a efectos de CORS: no hay preflight que bloquearla</mark>, y el atacante no necesita leer la respuesta para que el fichero quede escrito.

# Qué queda en pie en 2026: Local Network Access

Aquí es donde el material original se queda corto, porque el navegador ha cambiado justo debajo de este ataque. <mark style="background: #ADCCFFA6;">Chrome sustituyó la difunta *Private Network Access* por **Local Network Access** (LNA), que interpone un prompt de permiso cuando una página pública contacta `localhost`</mark>. La barrera general —qué gatea, desde qué versión y qué cobertura tiene— está desarrollada en [[02 - Enumeración de APIs internas]], porque afecta igual a cualquier exploit que alcance la red interna desde el navegador. Aquí solo lo que es específico de un servidor de desarrollo.

LNA define tres espacios de direcciones y considera «petición de red local» a la que **cruza hacia uno más privado**:

| Espacio | Qué incluye |
| - | - |
| *loopback* | `127.0.0.0/8`, `::1`, `localhost` |
| *local* | RFC1918, `169.254.0.0/16`, `fc00::/7`, `fe80::/10`, nombres `.local` |
| *public* | todo lo demás |

Las transiciones gobernadas son `public → local`, `public → loopback` y `local → loopback`. <mark style="background: #FF5582A6;">`public → loopback` es exactamente nuestro ataque</mark>: una web pública hablando con `127.0.0.1`. El prompt dice *"Look for and connect to any device on your local network"*, el permiso se concede **por origen**, y solo lo pueden pedir documentos de nivel superior en contexto seguro (delegable a subframes con la Permissions Policy `local-network-access`).

> [!warning]+ Los tres huecos que deciden si el vector sigue vivo
> Verificado contra [la documentación de Chrome](https://developer.chrome.com/blog/local-network-access) el 2026-12-29:
> - <mark style="background: #FFB8EBA6;">En Chrome 138, **WebSocket, WebTransport y WebRTC no estaban cubiertos**</mark> (bugs `crbug.com/421156866`, `421216834`, `421223919`), con intención declarada de cubrirlos «pronto». Si siguen fuera, el vector del caso 1 —que es puramente WebSocket— sigue intacto tal cual, y el del caso 2 cae solo en su fase de descubrimiento por `<img>`.
> - **No está documentado si una petición denegada se distingue de un puerto cerrado**, así que no se puede afirmar que el *port scanning* quede derrotado. El propio explainer admite que un sitio con el permiso concedido *"has more power to probe and connect to devices on the local network"*.
> - **Firefox y Safari no están cubiertos** por ninguna fuente que pude leer. LNA es una propuesta del WICG, no un estándar adoptado.
>
> Traducción operativa: trata LNA como una **barrera de un solo navegador y de alcance parcial**, no como el cierre de la clase. La comprobación empírica en el engagement es un `<img>` contra un puerto conocido abierto y ver si llega el `onload`.

Un detalle de LNA que juega **a favor** del atacante y que no es evidente: el contenido mixto está exento. Una página HTTPS puede hablar con `http://127.0.0.1:PUERTO` sin que el bloqueo de *mixed content* la pare, siempre que use un literal de IP privada o un nombre `.local`. La exención **no** cubre un hostname público que resuelve a una IP privada.
# Defensa

Para el desarrollador de la extensión, en orden:

1. **Validar `Origin`** en todo servidor WebSocket local, y rechazar lo que no sea el origen propio. Es la defensa de mayor retorno y la que los propios autores dicen que *"can completely eliminate"* el ataque.
2. **Token de sesión en la URL o en una cabecera propia**, generado al arrancar y conocido solo por el cliente legítimo. Convierte el descubrimiento de puerto en inútil, porque el puerto deja de ser el secreto.
3. **Protección CSRF** en cualquier endpoint que cambie estado, incluido el de subida de ficheros.
4. **Librerías contrastadas** para servir estático y para descomprimir, en vez de implementación propia: `send` y `extract-zip` son las que recomiendan los autores. Un Zip Slip es un bug resuelto desde hace una década en las librerías mantenidas.
5. **Puerto efímero y escucha en `127.0.0.1`**, nunca `0.0.0.0` ni un puerto fijo documentado.

Para la organización: el puesto del desarrollador es un activo de la cadena de suministro, así que la pregunta de inventario es **qué extensiones están instaladas y qué puertos abren**. `lsof -i -P -n | grep LISTEN` (o `netstat -ano` en Windows) sobre una máquina de desarrollo típica suele dar resultados que sorprenden a quien la administra.

> [!info]+ Fuentes
> - Snyk Labs — [Deep dive into Visual Studio Code extension security vulnerabilities](https://labs.snyk.io/resources/visual-studio-code-extension-security-vulnerabilities-deep-dive/) (Raul Onitza-Klugman y Kirill Efimov, 26-may-2021) — los tres bugs, el truco del favicon para descubrir el puerto sorteando el *throttling* de WebSocket, la cadena de XSS en el origen local para esquivar la SOP y el Zip Slip con CSRF. <mark style="background: #FFB8EBA6;">Las versiones que cita (LaTeX Workshop 8.17.0, Open In Default Browser 2.1.3, Instant Markdown 1.4.6, Rainbow Fart 1.4.0) están obsoletas</mark> y el artículo no documenta si se reportaron ni se parchearon; no se asignó CVE a ninguno
> - [Chrome — Local Network Access](https://developer.chrome.com/blog/local-network-access) (9-jun-2025, actualizado 29-sep-2025) — la sustitución de PNA por LNA, los tres espacios de direcciones, las transiciones cubiertas, el texto del prompt, el flag de Chrome 138, la lista de huecos (WebSocket, WebTransport, WebRTC) y el anuncio del prompt en Chrome 142. Verificado el 2026-12-29
> - [WICG — Local Network Access explainer](https://github.com/WICG/local-network-access/blob/main/explainer.md) — la definición normativa de petición de red local, la restricción a documentos de nivel superior en contexto seguro, la delegación por Permissions Policy y la exención de contenido mixto. El propio documento se describe como *"early design sketch"* que *"has not been approved to ship in Chrome"*
> - **No verificado**: el estado de LNA en Firefox y Safari, y si Chrome cubre hoy las conexiones WebSocket. La página de MDN sobre Private Network Access devuelve 404 a 2026-12-29
