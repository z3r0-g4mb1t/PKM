---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "La inyección ocurre entera en el cliente: un source que toma la entrada y un sink que la escribe en el DOM, sin que el servidor vea nada"
Fecha de actualización: 2026-12-11
Nota previa: "[[02 - XSS Reflejado]]"
Nota siguiente: "[[04 - Contextos de inyección y el parser HTML]]"
Area: "[[XSS.base|XSS]]"
---
En el `DOM-based XSS` <mark style="background: #ADCCFFA6;">la inyección ocurre entera en el cliente</mark>: el JavaScript de la página lee un dato que tú controlas y lo escribe en el DOM sin codificarlo. El HTML que envía el servidor es perfectamente correcto; el bug está en lo que el navegador hace con él después.

Esa diferencia tiene consecuencias que van mucho más allá de la clasificación, y son la razón por la que merece un tratamiento aparte.

# Por qué cambia las reglas del juego

| Implicación | Detalle |
| - | - |
| El servidor no ve el payload | Si viaja en el **fragmento** (`#...`), <mark style="background: #FF5582A6;">no se envía nunca al servidor</mark>: ni un WAF, ni los logs, ni un IDS de red lo registran |
| No aparece en el HTML de respuesta | Los escáneres que buscan el reflejo del payload en el cuerpo de la respuesta dan **cero** |
| No lo arregla el back-end | La codificación de salida del servidor es irrelevante: el dato nunca pasó por allí |
| Sobrevive a la migración a SPA | Al mover el render del servidor al cliente, datos que estaban "seguros" vuelven a ser peligrosos |

> [!important]+ El fragmento es el canal sin telemetría
> Que `#task=<payload>` no se envíe al servidor no es un detalle académico: significa que <mark style="background: #FFB86CA6;">la explotación no deja rastro en ningún log del lado servidor</mark>. Para el atacante es el canal más silencioso del tema; para el defensor, la razón por la que la única telemetría útil de DOM XSS es del lado cliente (informes de CSP, instrumentación del front) — ver [[12 - Detección y telemetría de XSS]].

# Source y sink

Los dos conceptos que definen la clase:

- <mark style="background: #ADCCFFA6;">El **source** es el punto por el que entra un dato que el atacante controla</mark>.
- <mark style="background: #ADCCFFA6;">El **sink** es la función o propiedad que lo convierte en código ejecutable o en markup</mark>.

Hay DOM XSS cuando existe un flujo de datos de un source a un sink sin sanitización en medio. Encontrar el flujo es todo el trabajo.

## Sources

Más amplios de lo que la gente supone — no son solo los parámetros de URL:

```javascript
location.href · location.search · location.hash · location.pathname
document.URL · document.documentURI · document.baseURI
document.referrer          // lo controla quien enlaza a la página
window.name                // persiste entre navegaciones: source cross-origin
document.cookie            // controlable vía cookie tossing desde un subdominio
localStorage · sessionStorage · IndexedDB   // contaminables por otro XSS previo
postMessage (event.data)   // ver 12 - XSS vía postMessage
fetch()/XHR response       // si la API devuelve datos de otro usuario → DOM XSS almacenado
```

<mark style="background: #FFB8EBA6;">`window.name` y `document.referrer` son los olvidados</mark>, y los dos los controla un atacante desde su propia página: abres la víctima con `window.open`, fijas `name` al payload y el JS de la víctima lo lee. No requieren que la URL contenga nada sospechoso.

## Sinks

La distinción operativa clave: <mark style="background: #8000E1A6;">hay sinks que interpretan **HTML** y sinks que ejecutan **JavaScript** directamente</mark>, y el payload que necesita cada familia es distinto.

| Familia | Sinks | Payload necesario |
| - | - | - |
| **Inyectan HTML** | `innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, `document.writeln`, `setHTMLUnsafe`, `Document.parseHTMLUnsafe`, `iframe.srcdoc`, `Range.createContextualFragment` | Etiqueta con evento: `<img src=x onerror=...>` |
| **Ejecutan JS** | `eval`, `Function()`, `setTimeout`/`setInterval`/`setImmediate` **con string**, `execScript` | Código JS a secas: `alert(1)` |
| **URL** | `location`/`location.href`/`assign`/`replace`, `a.href`, `script.src`, `iframe.src`, `form.action` | `javascript:alert(1)` (o `data:` según navegador) |
| **Atributo** | `element.setAttribute()`, `element.style` (CSS injection) | Depende del atributo; `on*` ejecuta |
| **jQuery** | `$(x)`, `.html()`, `.append()`, `.before()`, `.after()`, `.wrap()`, `.replaceWith()` | HTML |

> [!warning]+ El selector de jQuery es un sink
> `$(location.hash)` parece una lectura inocente, pero <mark style="background: #FF5582A6;">el selector de jQuery interpreta como HTML cualquier cadena que empiece por `<`</mark>. Con `#<img src=x onerror=alert(1)>` en la URL, ese selector construye el elemento y ejecuta. jQuery lo endureció a partir de la 3.0 (exige que la cadena empiece exactamente por `<`), pero sigue vivo en la enorme cantidad de código que usa versiones anteriores — y `$.parseHTML()`, `.html()` y compañía siguen siendo sinks en cualquier versión.

Ejemplo del flujo completo. El source es el fragmento:

```javascript
var pos = document.URL.indexOf("task=");
var task = document.URL.substring(pos + 5, document.URL.length);
```

Y el sink lo escribe sin codificar:

```javascript
document.getElementById("todo").innerHTML = "<b>Next Task:</b> " + decodeURIComponent(task);
```

<mark style="background: #FF5582A6;">Entrada controlada + salida sin codificar = vulnerable</mark>.

# Por qué `<script>` no ejecuta en `innerHTML` (y por qué no es una defensa)

Este es el detalle que casi todo el material explica mal. Inyectar `<script>alert(1)</script>` vía `innerHTML` **no** ejecuta, y la razón es normativa, no de seguridad.

`innerHTML` (y `outerHTML`, `insertAdjacentHTML`, `setHTMLUnsafe`, `parseHTMLUnsafe`) no usan el parser normal: usan el <mark style="background: #ADCCFFA6;">**algoritmo de parseo de fragmentos**</mark>, que marca los elementos `script` resultantes con la bandera `already started`. Y el procesamiento de un script empieza, literalmente, así:

> *"If el's already started is true, then return."* — [WHATWG HTML § prepare the script element](https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element), paso 1

La spec lo dice sin rodeos al describir el algoritmo de fragmentos: un `script` que venga de ahí *"is never executed, even if runScripts is true"*. No hay comprobación de seguridad; hay una bandera que apaga la ejecución.

> [!important]+ La consecuencia práctica
> <mark style="background: #FFB86CA6;">La bandera solo afecta a los elementos `<script>`. Los manejadores de evento no se ven afectados en absoluto</mark>, porque no son scripts: son atributos cuyo valor se compila cuando el evento se dispara. De ahí que el payload canónico para un sink de HTML sea un evento y no una etiqueta `script`:
> ```html
> <img src=x onerror=alert(window.origin)>
> <svg onload=alert(window.origin)>
> ```
> `innerHTML` <mark style="background: #FF5582A6;">sigue siendo un sink plenamente explotable</mark>. Creer lo contrario —"he probado con `<script>` y no ejecuta, no es vulnerable"— es uno de los falsos negativos más frecuentes.

> [!info]+ Donde sí se convirtió en control de seguridad
> La bandera nació por compatibilidad (los navegadores ya se comportaban así, copiando a IE, y los sitios dependían de ello), pero se ha ido endureciendo como mitigación. PortSwigger documentó un bypass en el que **clonar** un elemento `script` de SVG creado por `innerHTML` sí conseguía ejecución, porque el clon no heredaba la bandera; <mark style="background: #FFB8EBA6;">Chromium se cambió para marcar también `already started` en los elementos SVG creados vía `innerHTML`</mark>, cerrando la técnica. Es un buen recordatorio de que estas garantías son implementación, no diseño: conviene probarlas en el navegador objetivo. Fuente: [PortSwigger Research — Achieving the impossible: XSS in innerHTML without equals](https://portswigger.net/research/achieving-the-impossible-xss-in-innerhtml-without-equals).

# Reconocerlo en una aplicación real

El laboratorio clásico es cómodo porque no genera tráfico al añadir un ítem. Una SPA real sí lo genera, así que el criterio no es "no hay peticiones":

- <mark style="background: #ADCCFFA6;">Lo definitorio es que **tu entrada** no llega al servidor, no que no haya peticiones</mark>. Comprueba en el proxy si el valor que controlas aparece en alguna petición saliente.
- Tu payload **no está** en el HTML de respuesta (`CTRL+U`) pero **sí** en el DOM renderizado (inspector, `CTRL+SHIFT+C`). Esa discrepancia es la firma de la clase.
- Un parámetro tras `#` que cambia la página sin recargarla apunta directamente a procesamiento en cliente.

Para encontrar el flujo, la revisión estática del bundle es tediosa y la dinámica es lo que funciona:

- <mark style="background: #FFB86CA6;">**DOM Invader**</mark> (integrado en el navegador de [[Burp Suite]]) instrumenta los sources y sinks del navegador y te dice qué entrada llega a qué sink, con la pila de llamadas. Es la herramienta decisiva del tema. Desde la **v3** (dic-2026) además confirma si el hallazgo ejecuta de verdad y da un veredicto de qué defensa lo bloquea: [[05 - DOM Invader v3|qué trae la reescritura]].
- **Eval Villain** (extensión de Firefox) hace algo equivalente: engancha sinks y avisa cuando reciben datos que tú controlas, con buena visibilidad de `eval` y de las transformaciones intermedias.
- Para revisión estática, recupera los *sourcemaps* si están publicados (el bundle minificado es ilegible) y busca los nombres de los sinks de la tabla.

> [!important]+ El caso que se les escapa a las dos mitades
> El `DOM-based XSS almacenado`: la API guarda el dato, el front lo recupera con `fetch` y lo pinta con `innerHTML`. <mark style="background: #FF5582A6;">El escáner de reflejos no lo ve (el payload no está en la respuesta HTML) y el análisis de sources de URL tampoco (el source es la respuesta de la API)</mark>. Cuando audites una API, no concluyas "devuelve JSON, no hay XSS": rastrea **dónde pinta el front** cada campo de esa respuesta. Las migraciones de render servidor→cliente reexponen sistemáticamente datos que se creían inocuos.

> [!info]+ El `Content-Type` no te salva solo
> Una respuesta `application/json` no ejecuta script por sí misma. Pero el XSS reaparece si (a) el endpoint devuelve `text/html` o se carga directamente en el navegador, o (b) un cliente renderiza el valor con `innerHTML` en vez de `textContent`. Fuente: [Rapid7 — XSS in JSON](https://www.rapid7.com/blog/post/2022/05/04/xss-in-json-old-school-attacks-for-modern-applications/).

# La defensa estructural

Como el bug es "un string del atacante llega a un sink", la mitigación correcta no es filtrar el string: es <mark style="background: #8000E1A6;">impedir que los sinks acepten strings</mark>. Eso es exactamente lo que hacen las **Trusted Types**, que obligan a los sinks peligrosos a recibir objetos validados por una política en lugar de texto crudo, y la **Sanitizer API** nativa para el caso en que haya que insertar HTML de verdad. Ambas en [[16 - Sanitizadores de HTML y la Sanitizer API]] y [[04 - Content Security Policy (CSP)]].

Conocidos los tres tipos, el paso que convierte el "probar payloads de una lista" en método es entender **dónde** aterriza la entrada: [[04 - Contextos de inyección y el parser HTML]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — DOM-based XSS](https://portswigger.net/web-security/cross-site-scripting/dom-based) y su [lista de sources y sinks](https://portswigger.net/web-security/dom-based)
> - [WHATWG HTML — HTML fragment parsing algorithm](https://html.spec.whatwg.org/multipage/parsing.html#html-fragment-parsing-algorithm) y [prepare the script element](https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element)
> - [Eval Villain](https://github.com/doyensec/eval_villain) (Doyensec) — instrumentación de sinks en Firefox.
