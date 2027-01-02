---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
  - Tipo/Defensa
Descripción: "Las dos arquitecturas de saneado de HTML: cadena de texto con doble parseo (DOMPurify) frente a saneado durante el parseo (Sanitizer API nativa)"
Fecha de actualización: 2026-12-29
Nota previa: "[[15 - Persistencia post-XSS con Service Workers]]"
Nota siguiente: "[[17 - Renderers de contenido - Markdown, matemáticas y diagramas]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
Cuando la funcionalidad exige HTML de usuario —un editor de texto rico, comentarios con formato, contenido de un CMS—, escapar no es opción y hay que **sanear**. Es el único escenario en que un sanitizador es la respuesta correcta, y la arquitectura que se elija determina qué clase de bugs quedan abiertos.

<mark style="background: #ADCCFFA6;">Hay dos arquitecturas, y la diferencia entre ellas explica por qué el `mXSS` existe</mark>.

| | **Cadena → cadena** | **Saneado durante el parseo** |
| - | - | - |
| Implementación | `DOMPurify.sanitize(x)` → string → `innerHTML` | `Element.setHTML(x)` |
| Pasadas del parser | <mark style="background: #FF5582A6;">Dos: sanear y re-parsear</mark> | Una |
| Vulnerable a mXSS | **Sí**, estructuralmente | **No**: no hay segunda pasada |
| Soporte | Universal (es una librería) | Parcial (ver abajo) |

Como se vio en [[06 - Evasión de filtros XSS y ofuscación|la nota de evasión]], el `mXSS` nace de que `parse(serialize(parse(x)))` no siempre es `parse(x)`. <mark style="background: #8000E1A6;">Si no hay serialización intermedia, la familia completa desaparece</mark>. Eso es lo que resuelve la Sanitizer API, y es un cambio de diseño, no una mejora incremental.

# La Sanitizer API

Cinco métodos, divididos en seguros e inseguros:

```javascript
elemento.setHTML(entrada);                 // sanea; siempre XSS-safe
elemento.setHTMLUnsafe(entrada);           // NO sanea por defecto
Document.parseHTML(entrada);               // igual, creando un documento
Document.parseHTMLUnsafe(entrada);
shadowRoot.setHTML(entrada);               // y su variante Unsafe
```

La propiedad que hay que entender bien es la garantía de `setHTML()`. MDN lo dice sin ambigüedad sobre su ejemplo: <mark style="background: #FFB86CA6;">*"in both cases the `<script>` element and `onclick` handler are removed, **even if explicitly allowed by the sanitizer**"*</mark>, y de forma general: *"If a custom sanitizer is passed to these methods, any XSS-unsafe elements and attributes allowed by the sanitizer would also be removed."*

Es decir: **no puedes configurar `setHTML()` para que sea insegura**. Si necesitas permitir `<script>` o un `on*`, tienes que usar explícitamente `setHTMLUnsafe()`, y entonces el nombre del método deja constancia de la decisión en el propio código. Para auditar, eso convierte la búsqueda en un `grep` de una palabra.

## Configurar

```javascript
// Configuración por diccionario
elemento.setHTML(entrada, {sanitizer: {removeElements: ['i', 'table']}});
elemento.setHTML(entrada, {sanitizer: {elements: ['div', 'p', 'b', 'a']}});

// O un objeto Sanitizer reutilizable, construido con sus métodos
const s = new Sanitizer({elements: ['div', 'p', 'a']});
s.allowAttribute('href');
s.removeElement('style');
s.replaceElementWithChildren('span');
s.setComments(false);
s.removeUnsafe();                  // reaplica la línea base XSS-safe sobre la config
elemento.setHTML(entrada, {sanitizer: s});
```

El parámetro `sanitizer` acepta un objeto `Sanitizer`, un diccionario `SanitizerConfig` o la cadena `"default"`. Y `s.get()` devuelve la configuración resultante, que es la forma rápida de comprobar qué está permitido de verdad:

```javascript
new Sanitizer({}).get()    // → {"comments": true, "removeAttributes": [], "removeElements": []}
```

> [!warning]+ Todavía no se puede dar por hecho
> MDN marca tanto `Sanitizer` como `Element.setHTML()` con el badge <mark style="background: #FF5582A6;">**"Limited availability"**</mark> y la fórmula explícita: *"This feature is not Baseline because it does not work in some of the most widely-used browsers"* (páginas revisadas el 8 y el 3 de diciembre de 2026). Falta Safari.
>
> La consecuencia práctica, para los dos lados: el defensor necesita **detección de características** con `DOMPurify` como respaldo, no sustituir uno por otro. Y el atacante tiene un dato que explotar — <mark style="background: #FFB8EBA6;">si la aplicación usa `setHTML()` con `DOMPurify` de fallback, el navegador que no soporta la API nativa recibe el camino de código viejo</mark>, con toda su superficie de mXSS. Probar el mismo payload en los distintos motores deja de ser una formalidad.

```javascript
// El patrón correcto de despliegue, y lo que hay que buscar al auditar
if (typeof Element.prototype.setHTML === 'function') {
  nodo.setHTML(entrada);
} else {
  nodo.innerHTML = DOMPurify.sanitize(entrada);   // ← la rama a atacar
}
```

# `DOMPurify` en la práctica

Sigue siendo el estándar de facto y lo seguirá siendo mientras falte soporte nativo. Lo que hay que mirar, por orden de rentabilidad para el atacante:

1. <mark style="background: #ADCCFFA6;">**La versión**</mark>. `DOMPurify.version` en consola, o el `package.json`. Una desactualizada tiene PoC públicas (CVE-2024-47875, CVE-2024-45801, CVE-2025-26791) y no hay que investigar nada.
2. **La configuración**, que en aplicaciones reales falla más que la librería:
   ```javascript
   DOMPurify.sanitize(x, {
     ADD_TAGS: ['iframe'],            // iframe con srcdoc, o javascript: en src
     ADD_ATTR: ['onclick'],           // ← cualquier on* añadido lo rompe todo
     ALLOW_UNKNOWN_PROTOCOLS: true,   // ← javascript: deja de filtrarse
     SANITIZE_NAMED_PROPS: false      // ← [[08 - DOM Clobbering|DOM clobbering]] disponible
   });
   ```
3. **Si devuelve string o nodo.** Con `RETURN_DOM_FRAGMENT: true` no hay segunda pasada y la familia mXSS se cierra — es la forma de obtener la garantía de la Sanitizer API con una librería.
4. **Si hay [[09 - Prototype Pollution hacia XSS|prototype pollution]] en la página**, porque el objeto de opciones hereda de `Object.prototype` y se puede reconfigurar el sanitizador desde fuera.

```javascript
// La configuración defensiva razonable
DOMPurify.sanitize(entrada, {
  ALLOWED_TAGS: ['b','i','em','strong','a','p','ul','ol','li','code','pre'],
  ALLOWED_ATTR: ['href','title'],
  ALLOWED_URI_REGEXP: /^(?:https?|mailto):/i,
  SANITIZE_NAMED_PROPS: true,
  RETURN_DOM_FRAGMENT: true
});
```

<mark style="background: #FFB86CA6;">`ALLOWED_TAGS` (allowlist) y no `FORBID_TAGS` (blocklist)</mark>: la segunda hereda todos los problemas de enumerar lo malo que se vieron en [[07 - Evasión y ofuscación de XSS|la nota de evasión]].

# Qué elegir, y la capa que de verdad lo cierra

| Situación | Elección |
| - | - |
| No hace falta HTML de usuario | <mark style="background: #FF5582A6;">`textContent`. No usar sanitizador</mark> |
| HTML de usuario, soporte nativo disponible | `setHTML()` con configuración restrictiva |
| HTML de usuario, soporte universal necesario | `DOMPurify` con `RETURN_DOM_FRAGMENT` y allowlist |
| Contenido de terceros no confiable | Iframe *sandbox* en un **origen distinto**, no sanear |

La última fila es la que más se infravalora: <mark style="background: #8000E1A6;">si el contenido viene de fuera y es realmente arbitrario, la respuesta correcta no es sanearlo sino aislarlo</mark> en un iframe con `sandbox` servido desde otro origen, donde un XSS no alcanza nada de valor. Es la decisión de arquitectura que hace innecesaria toda esta nota.

Y la capa que cierra el conjunto: **Trusted Types**. Un sanitizador reparte el saneado por cientos de llamadas y cada una puede estar mal configurada; con `require-trusted-types-for 'script'` los sinks dejan de aceptar strings y todo el saneado de la aplicación pasa por una política única y auditable ([[04 - Content Security Policy (CSP)]]). <mark style="background: #ADCCFFA6;">Sanitizador y Trusted Types se configuran por separado, así que desplegar uno no implica el otro</mark>: hay que comprobar los dos.

---

Con esto cierra XSS avanzado: el modelo del XSS como agente remoto ([[00 - Introducción a la explotación XSS avanzada|00]]), la explotación de la sesión ([[01 - Ataques desde la sesión de la víctima|01]]), el pivote a la red interna ([[02 - Enumeración de APIs internas|02]], [[03 - Pivote a aplicaciones internas|03]]), las barreras ([[04 - Content Security Policy (CSP)|CSP]], [[05 - Bypass de CSP|su bypass]], [[06 - Evasión de filtros XSS y ofuscación|filtros y mXSS]]), el [[07 - Herramientas para XSS|arsenal]], los vectores a través de las abstracciones ([[08 - DOM Clobbering|clobbering]], [[09 - Prototype Pollution hacia XSS|prototipo]], [[10 - XSS en frameworks modernos|frameworks]], [[11 - HTML Injection, Content Spoofing y Dangling Markup|markup]], [[12 - XSS vía postMessage|postMessage]], [[13 - Escalado de Self-XSS|Self-XSS]], [[14 - Client-Side Path Traversal (CSPT)|CSPT]]), la [[15 - Persistencia post-XSS con Service Workers|persistencia]] y la defensa de esta nota. El procedimiento que encadena todo eso durante un engagement está en [[18 - Playbook de XSS avanzado]].

> [!info]+ Fuentes de referencia
> - [MDN — `Sanitizer`](https://developer.mozilla.org/en-US/docs/Web/API/Sanitizer) y [`Element.setHTML()`](https://developer.mozilla.org/en-US/docs/Web/API/Element/setHTML) — métodos, configuración y estado de soporte.
> - [WICG — HTML Sanitizer API](https://wicg.github.io/sanitizer-api/) — la especificación.
> - [cure53/DOMPurify](https://github.com/cure53/DOMPurify) — opciones de configuración.
> - [PortSwigger Research — Bypassing DOMPurify again with mutation XSS](https://portswigger.net/research/bypassing-dompurify-again-with-mutation-xss)
