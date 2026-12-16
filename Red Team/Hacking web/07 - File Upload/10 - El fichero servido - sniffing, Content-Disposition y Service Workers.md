---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
Descripción: "Subir el fichero es media vulnerabilidad: la otra media la decide la respuesta que lo devuelve —su origen, su Content-Type y su Content-Disposition"
Fecha de actualización: 2026-12-15
Nota previa: "[[09 - Nombre de fichero y race conditions]]"
Nota siguiente: "[[11 - Subida directa a almacenamiento - presigned, POST policy, SAS y tus]]"
Area: "[[File Upload.base|File Upload]]"
---

Colar el fichero es media vulnerabilidad. <mark style="background: #ADCCFFA6;">La otra media la decide la **respuesta** que lo devuelve, y se reduce a tres variables: desde qué **origen** se sirve, con qué **`Content-Type`** y con qué **`Content-Disposition`**</mark>. Las mismas tres variables explican por qué un SVG es RCE-equivalente en una app y basura inerte en otra, y por qué hay programas de bug bounty que pagan cuatro cifras por un `.html` subido.

Este es el eje que falta en casi todo el material de file upload: se enseña a saltarse el validador y luego se asume que el fichero "simplemente se sirve".

# Las tres variables

```mermaid
flowchart TD
    F["Fichero subido"] --> O{"¿Mismo origen<br/>que la app?"}
    O -->|"No: dominio sandbox<br/>sin cookies"| X1["XSS sin valor<br/>(no hay sesión que robar)"]
    O -->|"Sí"| D{"¿Content-Disposition<br/>attachment?"}
    D -->|"Sí"| X2["Se descarga, no se renderiza"]
    D -->|"inline / ausente"| T{"¿Content-Type<br/>ejecutable?"}
    T -->|"text/plain · application/octet-stream"| X3["Inerte"]
    T -->|"text/html · image/svg+xml<br/>application/xhtml+xml · text/xml"| X4["XSS almacenado<br/>en el origen de la app"]
    X4 --> SW["Si además es JS MIME<br/>→ Service Worker"]
```

<mark style="background: #8000E1A6;">Las tres tienen que alinearse a tu favor</mark>. Por eso lo primero que haces tras una subida exitosa no es celebrarla, sino pedir el fichero y mirar las cabeceras de la respuesta:

```shell-session
$ curl -sI "https://target.com/uploads/abc123.svg"
HTTP/2 200
content-type: image/svg+xml
cache-control: public, max-age=31536000
```

Aquí no hay `Content-Disposition`, el tipo es `image/svg+xml` y el host es el de la app: XSS almacenado confirmado antes de escribir un solo payload.

# Qué `Content-Type` ejecuta de verdad

La tabla que conviene memorizar, para una **navegación de primer nivel** (abrir la URL directamente, que es lo que hace la víctima al pinchar un enlace):

| `Content-Type` | ¿Ejecuta script en el origen? | Nota |
| - | :-: | - |
| `text/html`, `application/xhtml+xml` | ✅ | El caso ideal. Subir `.html` suele estar permitido en "documentos" |
| `image/svg+xml` | ✅ | Solo abierto directo o en `<object>`/`<iframe>`; **no** dentro de `<img src>` |
| `text/xml`, `application/xml` | ✅ | Vía `<?xml-stylesheet?>` con XSLT, o un XHTML embebido |
| `text/xsl` | ✅ | Hoja XSLT: ejecuta en el origen en navegadores que aún la soportan |
| `application/javascript`, `text/javascript` | ⚠️ | No ejecuta al navegar, pero habilita **Service Worker** e `importScripts` |
| `application/pdf` | ⚠️ | Depende del visor: con PDF.js vulnerable, sí (ver abajo) |
| `text/plain`, `application/octet-stream` | ❌ | Inerte según la spec de sniffing |
| `image/png`, `image/jpeg`, `image/gif` | ❌ | El contenido no se interpreta como marcado |

> [!warning]+ `nosniff` no hace lo que casi todo el mundo cree
> Se recomienda `X-Content-Type-Options: nosniff` como si fuera un cortafuegos general contra el *MIME sniffing*. No lo es. El [Fetch Standard §3.6.1](https://fetch.spec.whatwg.org/#should-response-to-request-be-blocked-due-to-nosniff?) solo bloquea la respuesta cuando el **destino de la petición** es *script-like* (tipo MIME no-JavaScript) o `style` (esencia distinta de `text/css`). La nota de la propia spec lo dice: *"Only request destinations that are script-like or `style` are considered as any exploits pertain to them"*, y añade que `image` se dejó fuera porque *"was not compatible with deployed content"*.
>
> <mark style="background: #FF5582A6;">Traducido: `nosniff` **no** impide que un `.html` subido y servido como `text/html` ejecute, ni afecta a la navegación de primer nivel</mark>. Sirve para que tu `.jpg` con contenido JS no se cargue como script desde un `<script src>`, que es un vector real pero distinto. La defensa contra el `.html` es `Content-Disposition: attachment`, un `Content-Type` inerte o un dominio aparte.

El reverso también es útil, y casi nadie lo cita: el [MIME Sniffing Standard §7.2](https://mimesniff.spec.whatwg.org/) obliga a que las reglas de texto-o-binario *"never determine the computed MIME type to be a scriptable MIME type"*, y el algoritmo solo entra a adivinar cuando el tipo suministrado falta o es desconocido (`unknown/unknown`, `application/unknown`, `*/*`). <mark style="background: #FFB8EBA6;">Un fichero servido explícitamente como `text/plain` no se convierte en HTML por mucho `<script>` que lleve dentro</mark>. Servir las subidas como `text/plain` es, por spec, una defensa sólida — y la señal de que el objetivo **no** la aplica es ver su tipo real en la respuesta.

# El PDF como vector de XSS: `CVE-2024-4367`

El caso que vuelve interesante un upload de PDF "seguro". <mark style="background: #ADCCFFA6;">PDF.js —el visor que Firefox trae de serie y que montones de aplicaciones embeben para previsualizar documentos— compila los comandos de trazado de cada glifo a un cuerpo de función JavaScript</mark> cuando la opción `isEvalSupported` está activa (el valor por defecto). El comando `transform` inserta los valores de `fontMatrix` en ese cuerpo **unidos por comas y sin entrecomillar**, asumiendo que son números.

El fallo es la comprobación de tipo que falta: para una fuente Type 1 sin `FontMatrix` interna, PDF.js conserva el valor que trae el **diccionario de la fuente del propio PDF** (`dict.getArray("FontMatrix")`). Si una de las posiciones de ese array es una cadena PDF —texto entre paréntesis— se inyecta tal cual como JavaScript, rompe la llamada y <mark style="background: #FFB86CA6;">ejecuta en el contexto de PDF.js, es decir, en el origen de la aplicación que embebe el visor</mark>.

| Dato | Valor |
| - | - |
| Descripción oficial | *"A type check was missing when handling fonts in PDF.js, which would allow arbitrary JavaScript execution in the PDF.js context"* |
| CWE / CVSS | CWE-754 · CVSS 3.1 **5.6** (`AV:N/AC:H/PR:N/UI:N/S:U/C:L/I:L/A:L`, vía CISA-ADP) |
| Afectado | Firefox < 126 · Firefox ESR < 115.11 · Thunderbird < 115.11 · **PDF.js < 4.2.67** |
| Mitigación | `isEvalSupported = false`, o una CSP sin `unsafe-eval` |

La puntuación 5.6 engaña: <mark style="background: #FF5582A6;">en una app que previsualiza documentos subidos con un PDF.js desactualizado, el impacto real es XSS almacenado en el origen de la aplicación</mark>, que es lo que se reporta. Y la lección general vale más que el CVE concreto: **todo visor de documentos embebido es superficie de XSS**, porque convierte un formato de datos en código. El caso de ownCloud oCIS / OpenCloud de diciembre de 2026 —el visor de PDF renderizando HTML como mismo origen— es la misma clase con otro visor.

# Secuestro de Service Worker

Es el escalón más alto de esta nota y el que convierte un XSS efímero en **persistencia dentro del navegador de la víctima**. Un Service Worker se interpone en todas las peticiones de su ámbito, así que controlarlo equivale a un *man-in-the-middle* en el origen que sobrevive a cerrar la pestaña.

Las restricciones son estrictas, y hay que conocerlas con precisión para saber si la cadena es viable. Según el [borrador del W3C](https://w3c.github.io/ServiceWorker/):

| Requisito | Qué dice la spec |
| - | - |
| **Tipo MIME** | El script debe servirse con un JavaScript MIME type. El algoritmo *Update* (paso 7) rechaza con `SecurityError` si *"this MIME type (ignoring parameters) is not a JavaScript MIME type"* |
| **Mismo origen** | *Register* paso 2 y 3: si el origen del script o del scope no es el del *referrer*, rechaza con `SecurityError` |
| **Ámbito por defecto** | *Start Register* paso 3: si no se pasa `scopeURL`, se resuelve `"./"` contra la URL del script → <mark style="background: #ADCCFFA6;">el ámbito es el **directorio** del script</mark> |
| **Ampliar el ámbito** | Solo con la cabecera `Service-Worker-Allowed`, que debe enviar **el servidor que sirve el script**. Sin ella, el ámbito máximo es el directorio del script |
| **Contexto** | Requiere origen *potentially trustworthy* (HTTPS o localhost). Y `Validate and Normalize` rechaza rutas con `%2f` o `%5c` |

> [!important]+ Subir el `.js` no basta: hace falta ejecutar `register()`
> Es el malentendido habitual. Un Service Worker no se activa por existir; alguien tiene que llamar a `navigator.serviceWorker.register()` **desde el origen**. <mark style="background: #8000E1A6;">Por eso el vector real es una **cadena**, no un bug suelto</mark>:
>
> 1. Subes un `sw.js` que se sirve con un JavaScript MIME type desde el origen de la app.
> 2. Consigues ejecución de script en ese origen — con el `.html`/`.svg` de arriba, con un XSS existente, o con el PDF.js vulnerable.
> 3. Desde ahí llamas a `register('/uploads/sw.js')`.
> 4. El worker queda registrado con ámbito `/uploads/` y persiste aunque borres el fichero del servidor (es el patrón que [Trend Micro documentó en la campaña Earth Wendigo](https://www.trendmicro.com/en_us/research/21/a/earth-wendigo-injects-javascript-backdoor-to-service-worker-for-.html): subir el worker, registrarlo y después borrarlo del disco).
>
> El ámbito limitado a `/uploads/` parece poca cosa, pero basta si por ahí pasa contenido que la víctima abre. <mark style="background: #FFB86CA6;">Y si el upload aterriza en la **raíz** del sitio —algo que ocurre en gestores de ficheros, temas y "static site hosting"— el ámbito es `/` y controlas la aplicación entera</mark>.

Qué probar, en orden: ¿se puede subir un fichero con extensión `.js`? ¿se sirve con un `Content-Type` de JavaScript o con `text/plain`? ¿a qué ruta va? ¿el servidor permite controlar cabeceras de respuesta (algunos gestores de ficheros y buckets lo permiten vía metadatos, y ahí entra `Service-Worker-Allowed`)?

# El dominio sandbox: por qué GitHub y Google no tienen este problema

La defensa estructural, y la que conviene saber reconocer para no perder tiempo: servir todo el contenido de usuario desde un **origen aislado y sin cookies** (`*.githubusercontent.com`, `*.googleusercontent.com`, `usercontent.example.net`). Un SVG o un HTML con XSS sigue ejecutando, pero en un origen donde no hay sesión que robar ni API que invocar.

<mark style="background: #FFB8EBA6;">Si ves que los uploads se sirven desde otro dominio, baja la prioridad del vector client-side</mark> y reorienta hacia server-side (procesamiento, traversal, SSRF). Pero antes comprueba dos cosas: que el dominio sandbox **no** comparta cookies por sufijo (`.example.com` como dominio de cookie lo arruina todo) y que no esté en la [Public Suffix List](https://publicsuffix.org/) por accidente al revés.

Las cabeceras que completan el patrón, para la nota de [[14 - Prevención de File Upload Attacks|prevención]]:

```http
Content-Type: text/plain; charset=utf-8
Content-Disposition: attachment; filename="documento.pdf"
X-Content-Type-Options: nosniff
Content-Security-Policy: sandbox; default-src 'none'
Cross-Origin-Resource-Policy: same-site
```

La `CSP: sandbox` sobre la respuesta del fichero es la pieza menos usada y de las más efectivas: mete el documento en un origen opaco, lo que neutraliza el XSS aunque el `Content-Type` sea `text/html`.

# Un efecto colateral: envenenar la caché

Si el fichero subido se sirve a través de un CDN con una clave de caché laxa, un upload puede convertirse en *web cache poisoning*: el atacante sube el contenido, lo solicita una vez para que el CDN lo almacene, y la siguiente víctima recibe la versión cacheada aunque el servidor ya haya borrado el fichero. Mira el `cache-control` y el `age` de la respuesta; un `public, max-age=31536000` sobre contenido de usuario es, como mínimo, una observación para el informe.

# Checklist tras una subida exitosa

```text
1. curl -sI <url del fichero>  → origen · Content-Type · Content-Disposition · cache-control
2. ¿Mismo origen que la app?           → si no, pivota a vectores server-side
3. ¿Content-Type controlable?          → ¿lo deriva de la extensión, del multipart o lo fija el servidor?
4. ¿Extensiones .html/.svg/.xml/.xsl?  → XSS almacenado en el origen
5. ¿Extensión .js con JS MIME?         → candidato a Service Worker (necesitas ejecución)
6. ¿PDF con visor embebido?            → versión de PDF.js (CVE-2024-4367 si < 4.2.67)
7. ¿Hay CSP en la respuesta?           → sandbox / default-src 'none' matan el vector
8. ¿Caché pública sobre user content?  → posible cache poisoning
```

> [!info]+ Fuentes
> - [Fetch Standard §3.6 — `X-Content-Type-Options`](https://fetch.spec.whatwg.org/#x-content-type-options-header) (alcance real de `nosniff`) · [MIME Sniffing Standard](https://mimesniff.spec.whatwg.org/) (§7.2: las reglas de texto nunca producen un tipo *scriptable*)
> - [W3C Service Workers](https://w3c.github.io/ServiceWorker/) (MIME type exigido, ámbito por defecto, `Service-Worker-Allowed`, mismo origen)
> - [CVE-2024-4367](https://cveawg.mitre.org/api/cve/CVE-2024-4367) (registro oficial) y el análisis de causa raíz de [Codean Labs](https://codeanlabs.com/blog/research/cve-2024-4367-arbitrary-js-execution-in-pdf-js/) (Thomas Rinsma)
> - [Trend Micro — Earth Wendigo](https://www.trendmicro.com/en_us/research/21/a/earth-wendigo-injects-javascript-backdoor-to-service-worker-for-.html) (Service Worker subido, registrado y borrado) · [Akamai — Abusing the Service Workers API](https://blogs.akamai.com/sitr/2020/01/abusing-the-service-workers-api.html)
> - [PortSwigger — File upload](https://portswigger.net/web-security/file-upload) · [OWASP — File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)

Queda el transporte que hoy domina las apps nuevas, y que mueve la validación de sitio: el cliente no sube al backend, sube directo al almacenamiento. [[11 - Subida directa a almacenamiento - presigned, POST policy, SAS y tus]].
