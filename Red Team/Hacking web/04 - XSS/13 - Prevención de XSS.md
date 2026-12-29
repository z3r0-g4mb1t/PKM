---
tags:
  - Web/Red-Team
  - Pentesting/Reporting
  - XSS
  - Tipo/Defensa
Descripción: "La jerarquía real de defensas contra XSS, ordenada por eficacia, y qué controles populares no sirven para nada"
Fecha de actualización: 2026-12-11
Nota previa: "[[12 - Detección y telemetría de XSS]]"
Area: "[[XSS.base|XSS]]"
Nota siguiente: "[[14 - Playbook de XSS]]"
---
Casi todo el material sobre prevención de XSS enumera medidas como si fueran equivalentes: validar, sanitizar, codificar, poner CSP, poner WAF. No lo son. <mark style="background: #ADCCFFA6;">Hay dos defensas que eliminan la clase de bug y cinco que reducen el daño cuando las dos primeras fallan</mark>, y confundir unas con otras es lo que produce aplicaciones con un WAF carísimo y un `innerHTML` sin sanear detrás.

Para el pentester esta nota es un mapa de dónde buscar el hueco: cada capa ausente o mal puesta es un vector.

# La jerarquía, por eficacia real

| # | Defensa | Qué elimina | Coste de implantación |
| - | - | - | - |
| 1 | **Escape automático por contexto del framework** | El XSS por reflejo e inyección en plantilla | Gratis si se usa el framework como es debido |
| 2 | **Trusted Types** | <mark style="background: #FFB86CA6;">El DOM XSS por sink, de raíz</mark> | Medio: hay que refactorizar los sinks |
| 3 | **Codificación de salida por contexto** | El XSS en todo lo que queda fuera del framework | Bajo, pero exige acertar el contexto |
| 4 | **Sanitización** (solo si hay que permitir HTML) | Reduce, no elimina: los sanitizadores tienen bypasses | Bajo |
| 5 | **CSP estricta** (nonce + `strict-dynamic`) | Neutraliza la explotación aunque la inyección exista | Alto: exige eliminar todo el JS inline |
| 6 | **Flags de cookie** (`HttpOnly`, `Secure`, `__Host-`) | El robo de cookie; no el abuso de sesión | Trivial |
| 7 | **WAF** | Intentos conocidos. <mark style="background: #FF5582A6;">Evadible por diseño</mark> | Variable |

<mark style="background: #8000E1A6;">Las capas 1-3 eliminan vulnerabilidades; las 5-7 limitan el impacto de las que queden</mark>. Un equipo que empieza por la 7 está construyendo el tejado antes de los cimientos — y es exactamente el patrón que encuentras en auditoría.

# 1 y 3. Codificación por contexto: el verdadero arreglo

<mark style="background: #ADCCFFA6;">La defensa central contra XSS es codificar la salida en función del contexto donde aterriza el dato</mark>, no filtrar la entrada. Y "según el contexto" es literal: cada uno exige una codificación distinta, como se ve en [[04 - Contextos de inyección y el parser HTML|el modelo de contextos]].

| Contexto de salida | Codificación correcta |
| - | - |
| Cuerpo HTML | Entidades HTML: `& < > " '` |
| Valor de atributo | Entidades HTML **y** comillas obligatorias alrededor del valor |
| Dentro de `<script>` | Escapes de JavaScript (`\xHH`) **incluyendo `<` y `/`** para que `</script>` no rompa el bloque |
| URL / `href` | Percent-encoding **y** validación del esquema (solo `http`/`https`) |
| CSS | Escapes CSS; mejor: no meter datos de usuario en CSS |
| JSON embebido en HTML | Escapar `<`, `>`, `&` y `U+2028`/`U+2029` además del JSON normal |

> [!important]+ El caso que casi todo el mundo codifica mal
> El contexto `<script>`. Aplicar codificación de entidades HTML ahí **no sirve** (el *script data state* no las decodifica) y aplicar solo escape de comillas deja abierto el bypass de `</script>` que se vio en [[04 - Contextos de inyección y el parser HTML|contextos]]. <mark style="background: #FF5582A6;">La regla: no metas datos de usuario dentro de un bloque `<script>`</mark>. Pásalos por un atributo `data-*` y léelos con `dataset`, o serialízalos con `JSON.stringify` escapando además `<`, `>`, `&`. Es la recomendación del [OWASP XSS Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross_Site_Scripting_Prevention_Cheat_Sheet.html) y el error que más XSS produce en aplicaciones por lo demás bien escritas.

Los frameworks modernos hacen esto correctamente **por defecto** y por eso son hoy la defensa de base: interpolar `{dato}` en React/JSX, `{{ dato }}` en Angular/Vue o `{dato}` en Svelte produce texto. Los agujeros aparecen solo en las escotillas, y auditarlas es buscar siete cadenas en el repositorio:

```shell-session
$ grep -rnE "dangerouslySetInnerHTML|v-html|bypassSecurityTrust|\{@html|\|safe\b|\{\{\{|raw\(" src/
```

> [!warning]+ Codificar en entrada es la trampa cómoda
> Escapar al **guardar** parece eficiente: lo haces una vez. Es un error, porque <mark style="background: #FFB86CA6;">en el momento de guardar no sabes en qué contextos se va a renderizar el dato después</mark> (HTML, atributo, JSON, CSV, asunto de email, PDF). Produce doble escape en unos sitios y escape insuficiente en otros, y es lo que explota la metodología de "se guarda una vez, se renderiza en muchos sitios" de [[01 - XSS Almacenado]]. Se codifica **en salida**, en cada salida.

# 2. Trusted Types: el cambio estructural

Es la defensa más importante de los últimos años y ya no hay excusa de compatibilidad. En lugar de confiar en que el desarrollador sanee, <mark style="background: #ADCCFFA6;">obliga a que los sinks peligrosos (`innerHTML`, `outerHTML`, `document.write`, `eval`, `script.src`…) rechacen strings crudos y solo acepten objetos `TrustedHTML`/`TrustedScript` producidos por una política explícita</mark>. El DOM XSS por sink deja de ser posible: no es que se filtre mejor, es que la API ya no acepta texto.

```http
Content-Security-Policy: require-trusted-types-for 'script'; trusted-types mi-politica
```

```javascript
const politica = trustedTypes.createPolicy('mi-politica', {
  createHTML: (entrada) => DOMPurify.sanitize(entrada)   // único punto de saneado de la app
});
elemento.innerHTML = politica.createHTML(datosDelUsuario);   // cualquier otra vía lanza excepción
```

<mark style="background: #8000E1A6;">La ventaja de arquitectura: concentra todo el saneado de la aplicación en una función auditable</mark>, en lugar de repartirlo por cientos de llamadas.

> [!success]+ Ya tiene soporte en los cuatro motores
> Fue durante años "solo Chrome/Edge" (desde Chrome 83), lo que daba un bypass trivial: abrirlo en Firefox. <mark style="background: #FF5582A6;">Eso terminó</mark>: MDN marca la Trusted Types API como **Baseline 2026 · Newly available**, *"Since February 2026, this feature works across the latest devices and browser versions"*. Según caniuse, Firefox la soporta desde la **148** (estaba tras flag en 145-147) y Safari desde la **26.0**. Consecuencia para el pentester: ante una aplicación con `require-trusted-types-for 'script'` bien implementada, el DOM XSS por sink está cerrado en todos los navegadores actuales y hay que atacar otra cosa (la propia política, si es permisiva, o un sink no cubierto). Fuentes: [MDN — Trusted Types API](https://developer.mozilla.org/en-US/docs/Web/API/Trusted_Types_API) · [caniuse](https://caniuse.com/trusted-types).

# 4. Sanitización, solo cuando hay que permitir HTML

Si la funcionalidad exige HTML de usuario (un editor de texto rico), hay que sanear. Dos opciones, y el estado de cada una importa:

- <mark style="background: #ADCCFFA6;">**`DOMPurify`**</mark>: el estándar de facto, maduro y mantenido. Con dos condiciones: **versión al día** (acumula bypasses de `mXSS` y de *prototype pollution* año tras año) y configuración restrictiva, incluyendo `SANITIZE_NAMED_PROPS` para cerrar el [[08 - DOM Clobbering|DOM clobbering]].
- **Sanitizer API nativa** (`Element.setHTML()`): la solución del navegador, que sanea **durante** el parseo y elimina siempre `script`, atributos de evento y URLs `javascript:` aunque la configuración los permita.

> [!warning]+ `setHTML()` todavía no se puede dar por hecho
> MDN marca `Element.setHTML()` y la Sanitizer API como **"Limited availability"**, con la fórmula explícita: *"This feature is not Baseline because it does not work in some of the most widely-used browsers"* (página revisada el 3 de diciembre de 2026) — falta Safari. <mark style="background: #FFB86CA6;">La recomendación práctica es detección de características con `DOMPurify` como respaldo</mark>, no sustituir uno por otro. Y un detalle que importa al auditar: el sanitizador y Trusted Types **se configuran por separado**, así que desplegar uno no implica el otro. Detalle completo y vectores de ataque en [[16 - Sanitizadores de HTML y la Sanitizer API]]. Fuente: [MDN — Element.setHTML()](https://developer.mozilla.org/en-US/docs/Web/API/Element/setHTML).

# 5. CSP estricta

Una buena CSP <mark style="background: #FFB86CA6;">neutraliza la mayoría de XSS aunque la inyección exista</mark>, porque el navegador se niega a ejecutar lo que la política no autoriza. La forma correcta en 2026 es nonce + `strict-dynamic`, no listas de hosts:

```http
Content-Security-Policy: script-src 'nonce-R4nd0mPorPeticion' 'strict-dynamic'; object-src 'none'; base-uri 'none'; form-action 'self'; require-trusted-types-for 'script'; report-to csp
```

Las cuatro directivas que las políticas reales olvidan y que abren bypass aunque `script-src` sea impecable:

- `object-src 'none'` — si falta, `<object data="data:text/html,...">` sigue siendo vector.
- <mark style="background: #FF5582A6;">`base-uri 'none'`</mark> — si falta, un `<base href>` inyectado secuestra todas las rutas relativas de scripts.
- `form-action 'self'` — si falta, el formulario de [[10 - Phishing|phishing inyectado]] puede enviar credenciales a cualquier sitio.
- `report-to` — sin reporting, la CSP bloquea en silencio y nadie se entera de que están atacando ([[12 - Detección y telemetría de XSS]]).

El funcionamiento, el porqué de `strict-dynamic` y los bypasses están en [[04 - Content Security Policy (CSP)]] y [[05 - Bypass de CSP]]. Y la herramienta de verificación es el [CSP Evaluator](https://csp-evaluator.withgoogle.com/) de Google: una CSP es tan fuerte como su directiva más débil.

# Lo que no funciona (y aparece en todos los informes)

- <mark style="background: #FF5582A6;">**Validación de entrada como defensa anti-XSS**</mark>. Validar el formato (que un email parezca un email) es buena práctica y filtra basura, pero no es una defensa de XSS: la mayoría de los campos legítimamente aceptan texto libre. Y la validación de **front-end** no es ninguna defensa: se salta enviando la petición con `curl`.
- **Blocklists de caracteres o de etiquetas.** Enumerar lo malo es imposible; todo [[07 - Evasión y ofuscación de XSS|el repertorio de evasión]] existe por esto.
- **`addslashes()` en PHP.** Lo sugiere el material de HTB y <mark style="background: #FF5582A6;">no previene XSS</mark>: escapa comillas y barra invertida, no toca `<`, `>` ni `&`, así que un `<script>` pasa intacto. Lo correcto es `htmlspecialchars($x, ENT_QUOTES, 'UTF-8')` en salida.
- **`X-XSS-Protection`.** Cabecera no estándar y deprecada; los navegadores actuales la ignoran (ver [[02 - XSS Reflejado]]). Encontrarla indica cabeceras sin revisar, no protección.
- **`HttpOnly` como arreglo del XSS.** Impide leer la cookie; no impide actuar en la sesión ([[11 - Robo de sesión]]). Rebajar la severidad de un XSS porque la cookie es `HttpOnly` es un error de triaje y conviene rebatirlo con una PoC que actúe en vez de robar.
- **El WAF como control único.** Es la última capa, no la primera.

> [!important]+ El modelo mental
> <mark style="background: #ADCCFFA6;">Eliminar la clase de bug (framework + Trusted Types + codificación por contexto) y asumir que algo se escapará (CSP estricta + reporting + flags de cookie)</mark>. Como pentester, tu trabajo es encontrar el hueco entre esas dos mitades: el componente que quedó fuera del framework, el sink que no cubre la política, la directiva que falta. Como defensor, no confiar en una sola capa — y sobre todo, no confiar en la capa 7.

---

Con esto se cierra XSS básico: qué es y por qué su impacto lo define el origen ([[00 - Introducción a XSS|introducción]]), los tres tipos ([[01 - XSS Almacenado|almacenado]], [[02 - XSS Reflejado|reflejado]], [[03 - XSS basado en DOM|DOM]]), el modelo de [[04 - Contextos de inyección y el parser HTML|contextos]], el [[05 - Descubrimiento de XSS|descubrimiento]] y el caso [[06 - Blind XSS|ciego]], la [[07 - Evasión y ofuscación de XSS|evasión]], el [[08 - Herramientas para XSS|arsenal]], la explotación ([[09 - Defacing|PoC]], [[10 - Phishing|phishing]], [[11 - Robo de sesión|sesión]]), la [[12 - Detección y telemetría de XSS|detección]] y la prevención. El primitivo —ejecución de JavaScript en el origen de la víctima— es simple; su explotación encadenada llega al *account takeover* y al [[00 - Introducción a la explotación XSS avanzada|pivote a la red interna]]. La lectura de payloads ofuscados se apoya en la [[00 - Introducción y código fuente|desofuscación de JavaScript]].

> [!info]+ Fuentes de referencia
> - [OWASP — XSS Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross_Site_Scripting_Prevention_Cheat_Sheet.html) — la codificación correcta por contexto.
> - [OWASP — DOM based XSS Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/DOM_based_XSS_Prevention_Cheat_Sheet.html)
> - [MDN — Trusted Types API](https://developer.mozilla.org/en-US/docs/Web/API/Trusted_Types_API) · [MDN — Element.setHTML()](https://developer.mozilla.org/en-US/docs/Web/API/Element/setHTML)
> - [web.dev — Strict CSP](https://web.dev/articles/strict-csp) · [CSP Evaluator](https://csp-evaluator.withgoogle.com/)
