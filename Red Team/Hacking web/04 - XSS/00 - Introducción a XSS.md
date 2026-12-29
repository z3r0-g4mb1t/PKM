---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
  - Tipo/Introduccion
Descripción: "El XSS ejecuta JavaScript arbitrario dentro del origen de la víctima, así que hereda todo lo que ese origen puede hacer — de ahí sale su impacto real"
Fecha de actualización: 2026-12-29
Nota previa:
Nota siguiente: "[[01 - XSS Almacenado]]"
Area: "[[XSS.base|XSS]]"
---
<mark style="background: #ADCCFFA6;">El `Cross-Site Scripting` (XSS) permite a un atacante ejecutar JavaScript arbitrario dentro del origen de una aplicación web, en el navegador de otro usuario</mark>. Esa frase —y no "inyectar un `<script>`"— es la definición que hay que interiorizar, porque de ella se deduce todo lo demás: el impacto, los límites y por qué dos XSS en la misma aplicación pueden valer `low` y `critical`.

# La clave: el XSS hereda el origen

El navegador aísla las aplicaciones con la [[02 - Same-Origin Policy y CORS|Same-Origin Policy]] (*SOP*): el código de `https://banco.com` no puede leer el DOM, las cookies ni las respuestas de `https://otro.com`. Ese aislamiento es el pilar de la seguridad web, y <mark style="background: #FFB86CA6;">un XSS no lo rompe: lo hereda</mark>. Tu código no se salta la SOP — pasa a estar *dentro* del origen vulnerable, con exactamente sus privilegios.

De ahí se deriva, sin necesidad de memorizar nada, qué puede hacer tu payload:

- **Leer** cualquier dato que ese origen pueda leer: el DOM completo, `localStorage`, `sessionStorage`, `IndexedDB`, y las cookies que no sean `HttpOnly`.
- **Escribir** peticiones autenticadas a ese origen, <mark style="background: #FFB8EBA6;">con las cookies de sesión adjuntas automáticamente y con capacidad de leer la respuesta</mark> — lo que anula de raíz los tokens [[CSRF.base|CSRF]], porque puedes leer el token de la página antes de usarlo.
- **Actuar** sobre la interfaz: modificar lo que la víctima ve, interceptar lo que escribe, disparar cualquier funcionalidad de la aplicación en su nombre.

> [!important]+ Por eso la severidad no es una propiedad del XSS
> <mark style="background: #FF5582A6;">Un XSS vale lo que valga el origen en el que ejecuta</mark>. El mismo bug técnico es `low` en un microsite de marketing sin sesiones y `critical` en el panel de administración de un banco. Al triar o reportar, la pregunta no es "¿hay XSS?" sino "¿qué puede hacer una sesión en este origen y quién la tiene?". Esto es también lo que convierte el [[06 - Blind XSS|blind XSS]] en el vector mejor pagado: ejecuta en el origen de una aplicación interna, con la sesión de un empleado.

# Lo que un XSS no puede hacer

Conviene tener claros los límites para no sobrevender un hallazgo:

- <mark style="background: #FFB8EBA6;">No da ejecución de código en el sistema operativo</mark>. Corre dentro del *sandbox* del motor JavaScript (V8 en Chrome/Edge, SpiderMonkey en Firefox, JavaScriptCore en Safari).
- No alcanza **otros** orígenes: no puedes leer el Gmail de la víctima desde un XSS en otra web, salvo que medie un fallo adicional (una [[03 - CORS Misconfigurations|misconfig de CORS]], un `postMessage` mal validado, un *subdomain takeover* que te ponga en el mismo sitio).
- No lee cookies `HttpOnly`. Pero eso frena el **robo** de la sesión, no su **abuso**: el navegador sigue adjuntando esa cookie a las peticiones que lance tu payload. Es la idea que abre la [[00 - Introducción a la explotación XSS avanzada|explotación avanzada]].

> [!info]+ El techo: encadenar con un fallo del navegador
> El límite del sandbox es real pero no absoluto. Si se encadena con una vulnerabilidad de memoria en el propio navegador, el XSS se convierte en el vehículo que **entrega** el exploit que escapa del sandbox y ejecuta código nativo. Es la cadena que usan las campañas de spyware comercial, y la razón por la que un XSS en un sitio de mucho tráfico tiene valor estratégico más allá del robo de sesiones.

# La taxonomía, bien planteada

Casi todo el material clásico enumera "tres tipos de XSS" como si fueran categorías excluyentes. <mark style="background: #ADCCFFA6;">En realidad son dos ejes independientes</mark>, y entenderlo evita discusiones estériles en el triaje:

|                                      | **Dónde se procesa la inyección**         |                                                                        |
| ------------------------------------ | ----------------------------------------- | ---------------------------------------------------------------------- |
| **Persistencia del payload**         | *Servidor* (el HTML llega ya contaminado) | *Cliente* (lo inserta el JS en el DOM)                                 |
| *No persiste* (viaja en la petición) | `Reflected XSS`                           | `DOM-based XSS` reflejado                                              |
| *Persiste* (queda almacenado)        | `Stored XSS`                              | <mark style="background: #FFB8EBA6;">`DOM-based XSS` almacenado</mark> |

La casilla de abajo a la derecha es la que la taxonomía de tres cajones no sabe nombrar, y es cada vez más común: una API guarda tu payload, el front-end de una SPA lo recupera por `fetch` y lo pinta con `innerHTML`. <mark style="background: #FF5582A6;">Es almacenado y basado en DOM a la vez</mark>, y se le escapa tanto al escáner de reflejos como al que solo mira el JS del cliente.

Sobre ese mapa se colocan dos casos que no son "tipos" sino situaciones:

- **Blind XSS**: un <mark style="background: #ADCCFFA6;">almacenado cuyo punto de ejecución no puedes observar</mark> (ver [[06 - Blind XSS]]).
- **Self-XSS**: solo <mark style="background: #ADCCFFA6;">ejecuta en tu propio navegador porque el payload requiere que la víctima lo pegue a mano</mark>. Se cierra como `informational` por defecto — salvo que se encadene para que dispare en otro usuario, que es un hallazgo legítimo y frecuentemente infravalorado (ver [[13 - Escalado de Self-XSS]]).

El recorrido de este sub-tema sigue el orden clásico por claridad: [[01 - XSS Almacenado|almacenado]], [[02 - XSS Reflejado|reflejado]] y [[03 - XSS basado en DOM|basado en DOM]].

![[xss_risk_chart_1.jpg]]

> [!warning]+ El "riesgo medio" de HTB es una visión de hace una década
> HTB clasifica el XSS como riesgo medio (`bajo impacto + alta probabilidad`). <mark style="background: #FF5582A6;">Esa valoración no sobrevive al diseño de las aplicaciones actuales</mark>: con SPAs que guardan el `JWT` en `localStorage`, un XSS equivale a un *account takeover* completo porque el token es legible por JavaScript; sin tokens en `localStorage`, el XSS sigue permitiendo cambiar el email de recuperación o generar una API key dentro de la sesión. En bug bounty, un XSS bien orientado se paga como `high`/`critical`. Trátalo como un primitivo de control total sobre el origen, no como "una alerta que salta".

# Dónde vive el XSS en 2026

Esto es lo que más ha cambiado respecto al material clásico, y lo que decide dónde inviertes el tiempo. <mark style="background: #FFB86CA6;">React, Angular, Vue y Svelte escapan la salida por contexto por defecto</mark>: interpolar `{dato}` o `{{ dato }}` produce texto, nunca markup. El XSS por reflejo ingenuo —meter `<script>` en un parámetro y verlo renderizar— <mark style="background: #FF5582A6;">está prácticamente extinguido en cualquier aplicación escrita en la última década</mark>.

Lo que queda, y donde de verdad se encuentran bugs hoy:

| **Superficie**                 | **Qué buscar**                                                                                                                                                                                    |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| *Escape hatches del framework* | `dangerouslySetInnerHTML`, `v-html`, `bypassSecurityTrustHtml`, `{@html}` de Svelte ([[10 - XSS en frameworks modernos]])                                                                         |
| *Sinks del DOM*                | `innerHTML`, `document.write`, `eval`, `setTimeout` con string ([[03 - XSS basado en DOM]])                                                                                                       |
| *Sanitizadores*                | Versión de `DOMPurify`, `mXSS`, configuración permisiva ([[16 - Sanitizadores de HTML y la Sanitizer API]])                                                                                       |
| *Abstracciones del cliente*    | [[08 - DOM Clobbering\|DOM clobbering]], [[09 - Prototype Pollution hacia XSS\|prototype pollution]], [[12 - XSS vía postMessage\|postMessage]], [[14 - Client-Side Path Traversal (CSPT)\|CSPT]] |
| *Esquemas de URL*              | `javascript:` en cualquier `href`/`src` construido con entrada del usuario                                                                                                                        |
| *Código fuera del framework*   | Plantillas de email, PDFs generados, SVG, widgets legacy, páginas de error del servidor                                                                                                           |
| *Superficie interna*           | Paneles de admin y visores de logs, vía [[06 - Blind XSS\|blind XSS]]                                                                                                                             |

El patrón: el XSS se ha desplazado del servidor al cliente y de la plantilla a la escotilla. Buscarlo con la metodología de 2012 —payloads de lista en campos de formulario— devuelve casi siempre cero.

> [!info]+ Posición normativa y volumen
> Es `CWE-79`, encuadrado en [`A05:2025 – Injection`](https://owasp.org/Top10/2025/) del OWASP Top 10. Perspectiva del volumen: OWASP mapea más de 62.000 CVE a esa categoría, de los cuales <mark style="background: #FFB8EBA6;">más de 30.000 son XSS</mark> — la clase de vulnerabilidad con más CVE registrados de todo el Top 10. Que la categoría haya bajado del puesto 1 (2017) al 3 (2021) y al 5 (2025) no refleja que sea rara, sino que los frameworks la mitigan por defecto mejor que antes.

> [!info]+ Dos décadas de estragos
> El [Samy Worm](https://en.wikipedia.org/wiki/Samy_(computer_worm)) (MySpace, 2005) fue un XSS almacenado autorreplicante: en un día infectó más de un millón de perfiles y forzó el cierre temporal del sitio. En 2014 un XSS en TweetDeck generó un tuit que se auto-retuiteaba y alcanzó decenas de miles de propagaciones en minutos. El patrón común —y lo que diferencia al XSS de casi cualquier otra clase— es que <mark style="background: #FFB86CA6;">el payload puede convertir a cada víctima en un nuevo punto de inyección</mark>: un XSS almacenado en una red social es, estructuralmente, un gusano.

> [!info]+ El primo sin JavaScript
> Cuando el sitio permite inyectar HTML pero no ejecutar JS (sanea `<script>` y los `on*`, pero no el markup), estás ante [[11 - HTML Injection, Content Spoofing y Dangling Markup|HTML injection / content spoofing]] — útil para phishing y, con *dangling markup*, para exfiltrar tokens cuando el XSS está bloqueado.

> [!info]+ Variante moderna — XSS desde la salida de un LLM
> Si una aplicación inserta en el DOM el texto que genera un modelo de lenguaje sin codificarlo, el XSS lo escribe el modelo. La particularidad: el <mark style="background: #FF5582A6;">payload puede llegar almacenado en un documento que el bot recupera</mark>, de modo que la página que lo sirve está perfectamente saneada y el bug aparece igual. Ver [[01 - XSS desde la salida del modelo]].

Empezamos por el tipo de mayor impacto, el que afecta a todo el que visite la página: [[01 - XSS Almacenado]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — Cross-site scripting](https://portswigger.net/web-security/cross-site-scripting) — la taxonomía de dos ejes y los laboratorios de referencia.
> - [OWASP Top 10:2025](https://owasp.org/Top10/2025/) — encuadre de `CWE-79` en `A05:2025 – Injection`.
> - [MDN — Same-origin policy](https://developer.mozilla.org/en-US/docs/Web/Security/Same-origin_policy) — el límite que el XSS hereda.

> [!info]+ El procedimiento completo
> Para operar —qué contexto de inyección tienes, qué payload toca y cuándo abandonar— el procedimiento ordenado está en [[14 - Playbook de XSS]].
