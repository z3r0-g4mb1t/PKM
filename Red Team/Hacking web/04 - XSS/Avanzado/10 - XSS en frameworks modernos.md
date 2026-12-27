---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "Los frameworks escapan por defecto, así que el XSS vive en sus escotillas, en los esquemas de URL, en el estado serializado del SSR y en la inyección de plantillas"
Fecha de actualización: 2026-12-24
Nota previa: "[[09 - Prototype Pollution hacia XSS]]"
Nota siguiente: "[[11 - HTML Injection, Content Spoofing y Dangling Markup]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
La web moderna corre sobre React, Angular, Vue y Svelte, y los cuatro <mark style="background: #ADCCFFA6;">escapan la salida por defecto</mark>: interpolar `{{ dato }}` o `{dato}` produce texto, no HTML. Eso mata el XSS clásico por reflejo, y explica por qué en un objetivo serio el bug no está donde lo buscarías.

<mark style="background: #FFB86CA6;">El XSS en una aplicación con framework vive exactamente en cuatro sitios: las escotillas, los esquemas de URL, el estado serializado del render en servidor, y la inyección de plantillas</mark>. Esta nota es el mapa de esos cuatro.

# 1. Las escotillas

Cada framework tiene una API para insertar HTML crudo, y cada una está nombrada para que dé miedo usarla. Buscarlas es el primer paso de cualquier auditoría:

| Framework | Escotilla de HTML | Escotilla de URL/recurso |
| - | - | - |
| **React** | `dangerouslySetInnerHTML={{__html: x}}` | — |
| **Angular** | `[innerHTML]` (pasa por `DomSanitizer`), `bypassSecurityTrustHtml` | `bypassSecurityTrustResourceUrl`, `bypassSecurityTrustUrl` |
| **Vue** | `v-html="x"` | `:href`, `:src` |
| **Svelte** | `{@html x}` | — |

```shell-session
$ grep -rnE "dangerouslySetInnerHTML|v-html|\{@html|bypassSecurityTrust|\[innerHTML\]" src/
```

<mark style="background: #FFB8EBA6;">`[innerHTML]` de Angular es el único de la lista que **sanea** por defecto</mark> (su `DomSanitizer` es sensible al contexto), así que no es un sink directo; los `bypassSecurityTrust*` sí, porque su función literal es desactivar ese saneado. Confundirlos lleva a reportar falsos positivos en Angular y a pasar por alto los `bypass`.

> [!important]+ Donde se concentran de verdad las escotillas
> No están repartidas al azar. Cuatro superficies acumulan la mayoría:
> - **Editores de texto rico** y vistas que renderizan su salida.
> - **Renderizadores de Markdown**, que permiten HTML inline por diseño.
> - <mark style="background: #FF5582A6;">**Cadenas de internacionalización**</mark>. Los ficheros de traducción contienen HTML (negritas, enlaces), así que los equipos renderizan las traducciones con `v-html`/`dangerouslySetInnerHTML` *"porque son datos nuestros, no del usuario"*. Si existe cualquier vía para que un dato de usuario llegue a una cadena interpolada en una traducción, hay XSS — y nadie audita los ficheros de i18n.
> - **Contenido de un CMS** headless, que el equipo trata como confiable aunque lo editen decenas de personas.

# 2. Esquemas de URL

Un `href` controlado por el usuario acepta `javascript:alert(1)` salvo que el framework lo impida. El estado real, que ha cambiado:

> [!warning]+ React 19 ya **bloquea** `javascript:`, no solo avisa
> El material anterior a 2025 dice que React se limita a emitir un aviso en desarrollo. Eso dejó de ser cierto: la guía de actualización de React 19 lo lista entre los cambios incompatibles como <mark style="background: #FFB86CA6;">*"react-dom: Error for javascript URLs in `src` and `href`"*</mark>. En React 16.9–18 era un aviso solo en desarrollo, que **no** bloqueaba nada (es lo que motivó la regla `react/jsx-no-script-url` de ESLint).
>
> Y el límite que sigue abierto en **todas** las versiones: la protección cubre atributos que **React renderiza**. <mark style="background: #FF5582A6;">Un valor que la aplicación pasa a una API del navegador —`window.location = url`, `window.open(url)`, `router.push(url)`— es un sink de DOM XSS corriente y React no interviene</mark>. Fuente: [React 19 upgrade guide, changelog](https://react.dev/blog/2024/04/25/react-19-upgrade-guide) · [react/jsx-no-script-url](https://github.com/jsx-eslint/eslint-plugin-react/blob/master/docs/rules/jsx-no-script-url.md).

La prueba, en cualquier framework, sobre toda URL que provenga de datos:

```text
javascript:alert(document.domain)
javascript&colon;alert(1)
data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==
```

> [!danger]+ `CVE-2026-154810` — el `href` que ejecuta **sin clic**, por prefetch del router
> [`GHSA-v7pf-f7p7-pj9g`](https://github.com/advisories/GHSA-v7pf-f7p7-pj9g), **medium**, CWE-79, publicado el 2026-12-15. Afecta a Next.js `>= 16.0.0, <= 16.5.1` (parche **16.5.2**) y `>= 15.2.1, <= 15.5.29` (parche **15.5.31**).
>
> Rompe la suposición de la que vive el payload de arriba: aquí **no hace falta que la víctima pulse**. Si la página renderiza un `<Link>` cuyo `href` sale de entrada controlada por el atacante, <mark style="background: #FFB86CA6;">el router de cliente del App Router carga y ejecuta script del atacante en el origen de la aplicación sin ninguna interacción</mark> — el advisory dice literalmente *"A victim only needs to view the page; no click is required"*. El impacto que declara es lectura de datos autenticados, como respuestas de API respaldadas por la sesión.
>
> <mark style="background: #FF5582A6;">Consecuencia para el testing: un `href` reflejado deja de ser un hallazgo de baja prioridad «si consigues que pulsen»</mark>. Basta con que la página se vea, así que un `href` inyectado en un listado, un comentario o un perfil es XSS almacenado sin cadena de interacción.
>
> Dos matices del advisory: CORS y CSP **afectan a la explotabilidad** (no la eliminan), y en la rama 15 solo están afectadas las aplicaciones que habilitan `experimental.clientSegmentCache`. El workaround es validar todo `href` de origen externo contra las rutas propias de la aplicación.

# 3. El estado serializado del SSR

Los frameworks con render en servidor (Next.js, Nuxt, SvelteKit, Remix) incrustan el estado inicial como JSON dentro de la página para "hidratar" el cliente. <mark style="background: #FFB86CA6;">Ese JSON vive dentro de un `<script>`, y ahí el parser está en *script data state*</mark>:

```html
<script id="__NEXT_DATA__" type="application/json">{"props":{"nombre":"</script><img src=x onerror=alert(1)>"}}</script>
```

Como se vio en [[04 - Contextos de inyección y el parser HTML|contextos]], dentro de *script data* no hay decodificación de entidades y la secuencia `</script` cierra el bloque **incluso dentro de un string de JSON**. `JSON.stringify` no escapa `<` ni `/`, así que un framework que serialice sin un escape adicional es vulnerable a cualquier dato de usuario que acabe en el estado.

El escape correcto, que es lo que los frameworks hacen bien y las serializaciones caseras olvidan:

```javascript
JSON.stringify(estado)
  .replace(/</g, '\\u003c')      // mata </script
  .replace(/>/g, '\\u003e')
  .replace(/ /g, '\\u2028') // separadores de línea válidos en JSON, ilegales en JS
  .replace(/ /g, '\\u2029');
```

<mark style="background: #8000E1A6;">La sonda es directa: busca tu canario dentro del `__NEXT_DATA__` / `window.__NUXT__` del HTML y comprueba si un `</script>` llega literal</mark>. Es un sitio que casi nadie mira y que recibe datos de medio backend.

# 4. Client-Side Template Injection

El caso más jugoso: si el usuario controla parte de la **plantilla** y no solo los datos, el framework evalúa su expresión. La sonda universal es `{{7*7}}` — si la página muestra `49`, hay evaluación.

```html
{{constructor.constructor('alert(document.domain)')()}}
```

En `AngularJS` (1.x) había un *sandbox* de expresiones que se fue rompiendo versión a versión hasta que <mark style="background: #FF5582A6;">lo eliminaron en la 1.6 por considerarlo una falsa sensación de seguridad</mark>: hoy una expresión en una plantilla controlada es ejecución directa, sin bypass. En Angular moderno (2+), Vue y Svelte la CSTI requiere que la aplicación **compile** plantillas con entrada del usuario — un anti-patrón que aparece sistemáticamente en CMS, *page builders* y motores de email marketing.

> [!warning]+ CSTI + CSP: la combinación que sigue funcionando
> La CSTI de AngularJS fue históricamente la forma estrella de [[05 - Bypass de CSP|saltarse una CSP]], y lo sigue siendo: <mark style="background: #FFB86CA6;">el JavaScript se ejecuta a través del propio Angular, que la política ya autoriza, sin inyectar ningún `<script>` propio</mark>. Es un *script gadget* de libro. Si ves AngularJS **y** una CSP, la CSTI es lo primero que hay que probar: el hallazgo vale doble porque derrota el control compensatorio.

# El framework no te salva de lo anterior

Un detalle que conviene tener claro al auditar: <mark style="background: #ADCCFFA6;">React, Vue y Svelte escapan la **interpolación**, pero no protegen de [[08 - DOM Clobbering|DOM clobbering]] ni de [[09 - Prototype Pollution hacia XSS|prototype pollution]]</mark>. Al contrario: una SPA tiene mucho más estado de configuración en objetos JavaScript, lo que multiplica los gadgets disponibles. El escape automático cierra un vector y los otros siguen abiertos.

Y la defensa que sí es estructural aquí: **Trusted Types**. Con `require-trusted-types-for 'script'`, incluso `dangerouslySetInnerHTML` tiene que pasar por una política, lo que convierte las cuatro escotillas de la tabla en un único punto auditable ([[04 - Content Security Policy (CSP)]]).

# Detección y defensa

**Detección**, en orden:

1. **Identificar framework y versión** —Wappalyzer, la huella del bundle, `window.__VUE__`, `React.version` en consola—. Las versiones viejas tienen bypasses públicos y menos protecciones de serie.
2. **Recuperar los sourcemaps** si están publicados y buscar las escotillas con el `grep` de arriba. Sobre un bundle minificado, las escotillas conservan su nombre en el JSX compilado (`dangerouslySetInnerHTML` aparece literal), así que el `grep` funciona igual.
3. **Probar `javascript:`** en cada URL que venga de datos, y **`{{7*7}}`** donde sospeches compilación de plantillas.
4. **Buscar el canario en el estado serializado** del HTML.

**Defensa**: no pasar datos de usuario a las escotillas; si hay que renderizar HTML, sanearlo con [[16 - Sanitizadores de HTML y la Sanitizer API|un sanitizador]] y activar Trusted Types; validar el esquema de las URLs con una allowlist (`http`, `https`, `mailto`); **nunca** compilar plantillas con entrada del usuario; y auditar los ficheros de i18n como si fueran entrada de usuario, porque lo acaban siendo.

> [!info]+ Fuentes de referencia
> - [React 19 upgrade guide](https://react.dev/blog/2024/04/25/react-19-upgrade-guide) — *"Error for javascript URLs in `src` and `href`"*.
> - [Angular — Security](https://angular.dev/best-practices/security) — `DomSanitizer` y los `bypassSecurityTrust*`.
> - [Vue — Security](https://vuejs.org/guide/best-practices/security) · [Svelte — `{@html}`](https://svelte.dev/docs/svelte/basic-markup)
> - [PortSwigger Research — XSS without HTML: CSTI with AngularJS](https://portswigger.net/research/xss-without-html-client-side-template-injection-with-angularjs) (Gareth Heyes)

El último vector del sub-tema es el que funciona cuando no puedes ejecutar JavaScript en absoluto: [[11 - HTML Injection, Content Spoofing y Dangling Markup]].
