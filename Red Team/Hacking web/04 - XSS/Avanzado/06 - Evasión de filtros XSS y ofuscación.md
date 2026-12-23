---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "Por qué el mutation XSS funciona a nivel de especificación, cómo se rompen los sanitizadores de DOM y cómo se diferencia un WAF comercial"
Fecha de actualización: 2026-12-21
Nota previa: "[[05 - Bypass de CSP]]"
Nota siguiente: "[[07 - Herramientas para XSS]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
Los fundamentos de evasión —contextos, bypass de blacklists, codificaciones, strings sin comillas, *execution sinks*, polyglots— están en [[07 - Evasión y ofuscación de XSS]]. Esta nota asume eso y entra en lo que se encuentra en producción: <mark style="background: #FFB86CA6;">WAFs comerciales y sanitizadores de DOM</mark>, donde el payload de manual no basta porque la defensa no es una lista de palabras.

# Mutation XSS: el mecanismo exacto

El `mXSS` es la clase de bug más relevante contra sanitizadores modernos, y casi todo el material lo explica con payloads sin explicar la causa. La causa es concreta y está en la especificación.

<mark style="background: #ADCCFFA6;">Un sanitizador no inspecciona texto: parsea el HTML a un árbol, elimina lo peligroso del árbol, y lo **serializa** de vuelta a texto. Después, el navegador **re-parsea** ese texto al insertarlo en el DOM</mark>. El bug existe porque esa ida y vuelta no es la identidad:

```mermaid
flowchart LR
    A["HTML del atacante"] --> B["parse #1<br>(sanitizador)"]
    B --> C["árbol limpio"]
    C --> D["serializar"]
    D --> E["parse #2<br>(DOM real)"]
    E --> F["árbol distinto<br>→ ejecuta"]
```

Hay dos razones estructurales por las que `parse(serialize(parse(x)))` puede no ser igual a `parse(x)`.

## Razón 1: el serializador no escapa `<` ni `>` en atributos

El algoritmo de serialización de HTML escapa, en el valor de un atributo, solo `&`, el espacio duro y la comilla doble. En un nodo de **texto** escapa `&`, el espacio duro, `<` y `>`. Es decir: un `<` dentro de un valor de atributo sobrevive la serialización tal cual.

Eso significa que un sanitizador puede aprobar un árbol perfectamente inocente —un `<p>` con un atributo `title` que contiene texto— y al serializarlo producir una cadena en la que ese `<` vuelve a ser sintaxis para el siguiente parser. Fuente: [WHATWG HTML — serializing HTML fragments, "escaping a string"](https://html.spec.whatwg.org/multipage/parsing.html#escapingString).

## Razón 2: el modelo de contenido depende del contexto

El mismo nombre de etiqueta se parsea de forma distinta según dónde esté y según cómo esté configurado el parser:

| Elemento     | En un parser con scripting **activo**                 | En un parser con scripting **desactivado** |
| ------------ | ----------------------------------------------------- | ------------------------------------------ |
| `<noscript>` | Su contenido es **RAWTEXT**: no se parsea como markup | Su contenido **sí** se parsea como markup  |

<mark style="background: #8000E1A6;">Y los sanitizadores parsean con scripting desactivado</mark> (usan `DOMParser` o `createHTMLDocument`, donde no hay ejecución), mientras el DOM de la página lo tiene activo. Las dos pasadas no coinciden por definición:

```html
<noscript><p title="</noscript><img src=x onerror=alert(1)>">
```

En el **sanitizador** (scripting off): `<noscript>` contiene markup, se encuentra un `<p>` cuyo atributo `title` vale `</noscript><img src=x onerror=alert(1)>`. Todo inocente — un párrafo con un atributo de texto. Se aprueba y se serializa, y por la razón 1 el `<` del atributo no se escapa.

En el **DOM** (scripting on): `<noscript>` es RAWTEXT, así que el primer `</noscript>` que aparece lo cierra — incluido el que estaba "dentro" del atributo. Lo que venía detrás deja de ser texto y pasa a ser markup real. El `<img onerror>` existe y ejecuta.

El segundo mecanismo es el **contenido extranjero** (SVG y MathML). Dentro de esos namespaces, elementos como `<style>` no cambian el tokenizador a RAWTEXT como sí lo hacen en el namespace HTML. <mark style="background: #FFB8EBA6;">Si una mutación mueve un nodo de un namespace a otro entre las dos pasadas, su contenido pasa de "texto" a "markup"</mark>, y ahí nace el payload:

```html
<svg></p><style><a id="</style><img src=x onerror=alert(1)>">
<math><mtext><table><mglyph><style><![CDATA[</style><img src=x onerror=alert(1)>]]>
```

> [!warning]+ Estos payloads son ilustrativos, no universales
> El vector concreto que funciona depende de la **versión exacta** del sanitizador y del navegador: cada bypass publicado se parchea. Lo que no caduca es el mecanismo. <mark style="background: #FF5582A6;">Para buscar un mXSS nuevo, la pregunta es siempre: ¿puedo construir HTML cuyo significado cambie entre un parser con scripting desactivado y uno con scripting activo, o entre dos namespaces?</mark>

# Romper `DOMPurify`

[`DOMPurify`](https://github.com/cure53/DOMPurify) es el sanitizador de referencia, está bien escrito, y <mark style="background: #FFB86CA6;">acumula bypasses año tras año</mark> — prueba de que sanear HTML de forma infalible es un problema abierto.

| CVE / técnica | Mecanismo |
| - | - |
| **CVE-2024-47875** | mXSS por **anidamiento**, sorteando la comprobación de profundidad |
| **CVE-2024-45801** | mXSS por anidamiento apoyado en *prototype pollution* para alterar la configuración |
| **CVE-2025-26791** | Regex defectuosa de *template literals* con `SAFE_FOR_TEMPLATES` |
| *Prototype pollution gadgets* | Contaminar `Object.prototype` para que el parser de configuración de DOMPurify lea opciones que el desarrollador no puso |

Esa última familia es la más interesante y la que conviene probar primero, porque no requiere encontrar un mXSS nuevo: <mark style="background: #8000E1A6;">si la página tiene [[09 - Prototype Pollution hacia XSS|prototype pollution]] en cualquier sitio, puedes reconfigurar el sanitizador desde fuera</mark>.

Y además de los bugs, hay **configuración**: muchos bypasses reales no explotan un fallo de DOMPurify sino una configuración permisiva del desarrollador. Lo que hay que mirar en el código:

```javascript
DOMPurify.sanitize(x, {
  ADD_TAGS: ['iframe'],            // ← iframe con srcdoc o javascript: en src
  ADD_ATTR: ['target','onclick'],  // ← cualquier on* añadido rompe todo
  ALLOW_UNKNOWN_PROTOCOLS: true,   // ← javascript: deja de filtrarse
  SANITIZE_NAMED_PROPS: false      // ← [[08 - DOM Clobbering|DOM clobbering]] disponible
});
DOMPurify.sanitize(x, {RETURN_DOM_FRAGMENT: true});  // ← devolver nodos evita el re-parseo: más seguro
```

> [!important]+ Las dos preguntas ante un sanitizador
> 1. **¿Qué versión?** Mírala en el `package.json`, en el bundle (`DOMPurify.version`) o pídela desde la consola. Una desactualizada tiene PoC públicas y no hace falta investigar nada.
> 2. **¿Cómo está configurado?** Un `ADD_ATTR` con un manejador de evento o un `ALLOW_UNKNOWN_PROTOCOLS` convierte el sanitizador mejor auditado del ecosistema en decorativo. <mark style="background: #FF5582A6;">En aplicaciones reales esto es más frecuente que un mXSS nuevo</mark>.
>
> Y una tercera que ahorra trabajo: ¿devuelve un **string** (que se re-parseará) o un **nodo**? Con `RETURN_DOM_FRAGMENT` no hay segunda pasada, así que la familia mXSS completa desaparece.

# `<selectedcontent>`: ejecutar un script metido por `innerHTML`

Regla conocida: <mark style="background: #ADCCFFA6;">un `<script>` asignado vía `innerHTML` **no se ejecuta**</mark>. Es la base de media docena de defensas y de la intuición de "aquí no hay XSS". Masato Kinugawa publicó en noviembre de 2026 el vector que la rompe.

La pieza es `<selectedcontent>`, un elemento reciente que **clona los nodos hijos de la `<option>` seleccionada** con semántica de `cloneNode(true)`. Dos condiciones tienen que darse a la vez:

1. El script debe estar en el **namespace SVG** (no HTML).
2. Debe llegar ahí **clonado** por `<selectedcontent>`, no insertado directamente.

El clon crea un script nuevo que no arrastra la marca de "ya iniciado" que impide la ejecución, y con namespace SVG escapa de la comprobación que sí tenían los scripts HTML.

```html
<select><selectedcontent></selectedcontent><option><svg><script>alert(1)</script>
```

Y la variante que resuelve el reto original —XSS en `innerHTML` **sin usar `=`**—, que además no necesita etiquetas de cierre:

```html
<select><button><selectedcontent><button><option><script>alert(1)
```

<mark style="background: #FFB86CA6;">Ese vector no usa espacios, ni `/`, ni `=`</mark>, lo que lo hace útil contra filtros que se apoyan en esos caracteres. Si te sobra contenido después del payload y no quieres que pase a ser JavaScript, el envoltorio SVG lo contiene:

```html
<svg><script>alert(1)<foo>
```

> [!warning]+ El estado en Chrome es contradictorio en la propia fuente
> El artículo dice que el payload de `innerHTML` **dejó de funcionar en Chrome 153** (el arreglo marca los scripts SVG creados vía `innerHTML` con el flag *already started*, que los scripts HTML ya tenían), y a la vez que el vector SVG independiente **funciona en Chrome 157**. <mark style="background: #FF5582A6;">Las dos afirmaciones conviven en el texto, así que el estado en Chrome hay que verificarlo en el navegador del objetivo</mark>, no darlo por cerrado en ninguno de los dos sentidos. En **Safari 27.2** —la versión más reciente que el artículo probó— funciona.
>
> El origen del vector es un bypass de DOMPurify de mayo de 2026 (`GHSA-87xg-pxx2-7hvx`, de Kabir Acharya), lo que lo conecta directamente con el apartado de [[#Romper `DOMPurify`|arriba]]: `<selectedcontent>` es exactamente la clase de elemento nuevo que un sanitizador con allowlist desactualizada deja pasar.

# Diferenciar un WAF comercial

Un WAF (Cloudflare, Akamai, Imperva, AWS WAF) combina firmas, puntuación acumulativa y a veces clasificación estadística. Pero sigue inspeccionando **bytes**, y <mark style="background: #ADCCFFA6;">su modelo del HTML nunca coincide con el del navegador</mark>. Las tres palancas:

- **Diferenciales de parser.** Etiquetas malformadas, separadores raros (`/`, `%0c`, backtick), atributos sin comillas, comentarios que el navegador tolera y la firma no entiende.
- **Vectores poco firmados.** Las firmas se escribieron para `onerror`/`onload` con espacio. Eventos y etiquetas modernas las esquivan.
- **Codificación en la capa que el WAF no decodifica** pero el navegador sí — el modelo de capas de [[07 - Evasión y ofuscación de XSS|la nota básica]].

La metodología, que es lo que de verdad hay que interiorizar:

1. **Aísla la firma**, enviando **un** cambio por petición: `<`, luego `<a`, luego `<a b`, luego `<a onx`, luego `<a onerror`. En cuanto bloquea, sabes exactamente qué token lo dispara.
2. **Clasifica el bloqueo**: ¿bloquea el token, el carácter ` = `, la palabra `alert`, o es puntuación acumulativa (tres cosas sospechosas a la vez)? La puntuación se derrota repartiendo el payload o reduciendo su "sospechosidad".
3. **Construye el equivalente** sin ese token.

```html
<svg/onload=alert(1)>
<details ontoggle=alert(1) open>
<input autofocus onfocus=alert(1)>
<body onbeforetoggle=alert(1) style="display:block">
```

> [!warning]+ El coste de iterar contra un WAF
> Cada variante que pruebas es una petición bloqueada registrada con tu IP. <mark style="background: #FF5582A6;">Pulverizar listas de payloads gana rate limits, baneos y un expediente en el SIEM del cliente</mark> — y si la aplicación tiene CSP con reporting, además les entregas tu metodología en JSON estructurado ([[12 - Detección y telemetría de XSS]]). Aísla la firma con el mínimo número de peticiones y construye **un** payload, no cincuenta.

# El método, resumido

<mark style="background: #FF5582A6;">El bypass real nunca es un payload de una lista: es un proceso de diferenciación</mark>:

1. ¿Qué se filtra? Enviar construcciones de una en una y observar.
2. ¿Es **blacklist** (bloquea tokens → ofuscación), **sanitizado** (transforma el árbol → mXSS y configuración) o **WAF** (bloquea la petición → diferenciales)?
3. Construir lo que respeta la defensa y sigue siendo válido para el navegador.

Cuando los paréntesis o las comillas están vetados: [XSS without Parentheses](https://github.com/RenwaX23/XSS-Payloads/blob/master/Without-Parentheses.md) y el [HTML5 Security Cheatsheet](https://html5sec.org/).

El instrumental que automatiza todo esto cierra la parte de evasión: [[07 - Herramientas para XSS]].

> [!info]+ Fuentes de referencia
> - [WHATWG HTML — serializing HTML fragments](https://html.spec.whatwg.org/multipage/parsing.html#serialising-html-fragments) — el escape asimétrico de atributos, raíz del mXSS.
> - [PortSwigger Research — Bypassing DOMPurify again with mutation XSS](https://portswigger.net/research/bypassing-dompurify-again-with-mutation-xss) (Gareth Heyes)
> - [Kévin Mizu — Exploring the DOMPurify library: bypasses and fixes](https://mizu.re/post/exploring-the-dompurify-library-bypasses-and-fixes)
> - [cure53/DOMPurify — opciones de configuración](https://github.com/cure53/DOMPurify#can-i-configure-dompurify) · [html5sec.org](https://html5sec.org/)
> - [PortSwigger Research — Achieving the impossible: XSS in innerHTML without equals](https://portswigger.net/research/achieving-the-impossible-xss-in-innerhtml-without-equals) (Masato Kinugawa, 18-nov-2026) — el vector `<selectedcontent>`, las dos condiciones (namespace SVG + clonado), los payloads verbatim y las versiones de navegador. Consultado el 2026-12-21
