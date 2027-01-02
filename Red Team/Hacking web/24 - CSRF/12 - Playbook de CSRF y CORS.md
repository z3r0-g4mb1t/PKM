---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
  - CORS
  - Tipo/Playbook
Descripción: "El procedimiento de principio a fin contra CSRF, CORS y clickjacking: la matriz de siete peticiones que decide la rama y qué queda vivo en un backend de 2026"
Fecha de actualización: 2027-01-02
Nota previa: "[[11 - Herramientas para CSRF y CORS]]"
Nota siguiente:
Area: "[[CSRF.base|CSRF]]"
---

Este playbook cubre la familia entera que vive en el mismo sub-tema porque comparte la misma pregunta: **¿puede el atacante conseguir que una acción se ejecute con la sesión de la víctima, o que una respuesta autenticada acabe en sus manos?** Eso abarca el [[01 - Fundamentos y defensas de CSRF|CSRF]] clásico, las [[03 - CORS Misconfigurations|misconfiguraciones de CORS]] que lo convierten en fuga de datos, el [[08 - Clickjacking|clickjacking]] que ataca la interfaz en vez de la petición, y el [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF|CSPT2CSRF]], que no ataca ninguna defensa porque no las necesita. La parte de arquitectura defensiva —por qué hoy se diseña sin tokens— está en [[09 - Fetch Metadata y el diseño anti-CSRF de 2026]] y aquí solo se consulta para saber qué rama seguir.

> [!important]+ Las tres reglas de este procedimiento
> **1 · La postura decide si el ataque existe, antes de escribir una línea de HTML.** El `Set-Cookie` crudo y el `Sec-Fetch-Site` de una petición normal se leen **primero**. La pregunta no es «¿es `Lax`?» sino «¿lo declara la aplicación o se lo asigna el navegador?» — porque de esa diferencia depende la [[01 - Fundamentos y defensas de CSRF#La ventana "Lax+POST" de Chrome — con el matiz que lo cambia todo|ventana de dos minutos]], y con ella la mitad de los CSRF `POST` que quedan vivos.
>
> **2 · Enviar no es leer.** Un CSRF solo necesita que la petición **llegue**; exfiltrar necesita además **leer la respuesta**, y eso solo lo concede CORS o un XSS. Confundir los dos permisos es el error que hace perder horas persiguiendo un `fetch` que el navegador nunca iba a dejar leer, o descartando un CSRF porque «la respuesta no se ve».
>
> **3 · El PoC ejecuta la acción.** No existe modo «solo detectar»: si funciona, el email ya está cambiado. El endpoint de la demostración se elige por **impacto reversible**, no por espectacularidad, y la cuenta es propia. Es la diferencia entre un hallazgo y un incidente.

```mermaid
flowchart TD
    A["Endpoint que cambia estado,<br/>sesión por cookie"] --> B["Leer el Set-Cookie crudo<br/>y el Sec-Fetch-Site"]
    B --> C{"¿Llega 403 al quitar<br/>Sec-Fetch-Site y Origin?"}
    C -->|"No: sin middleware"| D["Matriz de 7 peticiones<br/>en Repeater"]
    C -->|"Sí: Fetch Metadata activo"| E["Huecos del middleware:<br/>same-site, GET, rutas bypass"]
    E --> D
    D --> F{"¿Qué defensa actúa<br/>de verdad?"}
    F -->|"Ninguna"| G["PoC directo:<br/>formulario autoenviado"]
    F -->|"Token"| H{"¿Es débil,<br/>no atado o<br/>double-submit?"}
    F -->|"SameSite"| I{"¿Declarado<br/>o por defecto?"}
    F -->|"Referer / Origin"| J["Matriz de 7 bypass:<br/>empezar por omitir"]
    H -->|"Sí"| G
    H -->|"No: bien hecho"| K{"¿Hay CORS que<br/>deje leer la respuesta?"}
    I -->|"Por defecto"| L["Ventana Lax+POST:<br/>forzar reemisión de cookie"]
    I -->|"Strict explícito"| M["Redirect del propio sitio<br/>o XSS en subdominio"]
    K -->|"Sí, con credenciales"| N["Leer el token de la sesión<br/>y reenviarlo"]
    K -->|"No"| O{"¿El front-end construye<br/>rutas con datos tuyos?"}
    O -->|"Sí"| P["CSPT2CSRF:<br/>ninguna defensa aplica"]
    O -->|"No"| Q{"¿Es enmarcable y<br/>la cookie viaja en iframe?"}
    Q -->|"Sí"| R["Clickjacking clásico"]
    Q -->|"No"| S["DoubleClickjacking:<br/>sin iframe, sobre OAuth"]
    G --> T["Triaje: impacto, reversibilidad,<br/>entrega"]
    L --> T
    M --> T
    N --> T
    P --> T
    R --> T
    S --> T
```

# Señales

La tabla que convierte una respuesta concreta en la siguiente acción. La columna central es lo que significa de verdad, no lo que parece.

| Señal literal | Qué significa | Acción |
| - | - | - |
| `Set-Cookie: session=...; Secure; HttpOnly` sin `SameSite` | **`Lax-by-default` de Chromium**, no `Lax` | Hay ventana de 2 min para `POST` top-level: ir a la rama de reemisión de cookie |
| `Set-Cookie: ...; SameSite=Lax` explícito | No hay ventana de gracia, nunca | Descartar `POST` cross-site; buscar `GET` state-changing o `_method` |
| `Set-Cookie: ...; SameSite=None; Secure` | La cookie viaja en subrecursos | <mark style="background: #FF5582A6;">Es el escenario más permisivo que queda</mark>: habilita CORS-to-CSRF, clickjacking y `fetch` cross-site |
| Cookie del token **sin** prefijo `__Host-` en un double-submit | *Cookie tossing* viable desde cualquier subdominio | Hallazgo por sí solo, aunque no tengas todavía el subdominio |
| La petición sin `Sec-Fetch-Site` ni `Origin` se acepta | Fallback documentado del middleware de Fetch Metadata | No es bug del navegador: solo explotable desde SSRF, app móvil o posición de red |
| `403` cross-site pero `200` en otro endpoint | **Middleware no registrado globalmente** | Enumerar routers; el endpoint olvidado es el hallazgo |
| `Access-Control-Allow-Origin: <tu origen inventado>` | Reflejo arbitrario del `Origin` | Comprobar `Access-Control-Allow-Credentials`: sin él solo sirve contra APIs internas |
| `ACAO` reflejado y **sin** `Vary: Origin` | Envenenamiento de caché de CORS | Segunda petición sin `Origin`; si sigue tu dominio, el impacto sube de categoría |
| `Age: 247` en esa segunda respuesta | Confirma que viene de caché, no del backend | Es lo que separa «reflejo» de «afecta a todos los usuarios» en el informe |
| `ACAO: *` **y** `ACAC: true` a la vez | El navegador **rechaza** la combinación, aunque el servidor la envíe | No es explotable con cookies; solo contra APIs sin autenticación |
| `ACAO: null` | Alguien malinterpretó el *null origin* | Explotable desde `<iframe sandbox>` con `data:` URI, sin registrar nada |
| `ACAO` con el origen de un **subdominio** reflejado | Whitelist por sufijo o por subdominio | Buscar XSS o *subdomain takeover* ahí; también sirve para el bypass de `Referer` |
| El token aparece en `chrome-service-worker.js` o en cualquier `.js` | <mark style="background: #FF5582A6;">CORS no restringe `<script src>`</mark> | El caso Badoo: cargar el fichero y parsear el token, sin misconfig de CORS |
| `X-CSRF-Token` en la respuesta pero no en `Access-Control-Expose-Headers` | JavaScript no puede leerlo aunque CORS esté roto | Buscar el token en HTML, `<meta>` o un endpoint de la API |
| `/api/csrf`, `/session` o `/api/me` devuelven el token en JSON | La vía más rentable y la que más se pasa por alto | Basta con que **ese** endpoint tenga la misconfig; la CORS rara vez es uniforme |
| Dos sesiones distintas aceptan el token de la otra | Token **no atado a la sesión** (`T4`) | Pedir un token desde tu cuenta e incrustarlo en el payload contra la víctima |
| `csrfToken=AAAA` + `X-CSRF-Token: AAAA` se acepta | Double-submit sin binding (`T6`) | <mark style="background: #FF5582A6;">El patrón entero es decorativo</mark>: el ataque cuesta una petición |
| Omitir la cabecera del token y pasa | `if (header) validate()` (`T8`) | La comprobación es condicional, no existe |
| Tokens que crecen de forma monótona o coinciden con la hora | Timestamp o contador | Ataque a ciegas con el valor estimado; viable pero de un intento |
| Token que decodifica en `base64`/`hex` a algo con estructura | Hash de un dato conocido o contador envuelto | Comparar con `MD5`/`SHA1` del usuario, del user-id y de la hora |
| `GET /api/account?_method=DELETE` responde `204` en vez de `405` | **Method override por query string** activo | Navegable con `<img>`: rompe `SameSite=Lax` y las reglas de WAF por método a la vez |
| `X-HTTP-Method-Override` funciona pero `_method` no | Variante por cabecera | Mucho menos explotable: un formulario no fija cabeceras y `fetch` dispara preflight |
| `419` en el log de Laravel | `TokenMismatchException` | Código exclusivo de este fallo: para el defensor es la alerta más barata |
| `Forbidden (CSRF token missing or incorrect)` | Logger `django.security.csrf` | Cada prueba tuya escribe una línea aquí; calibra el ruido antes de barrer |
| El formulario de **login** no trae campo oculto de token y el resto sí | Login CSRF casi seguro | Comprobar también `logout` y `POST /password/reset` |
| La app permite vincular Google/GitHub desde el perfil | Eleva el login CSRF de *low* a **toma de control completa** | Es la cadena que justifica la severidad en el informe |
| `..` o `%2e%2e` dentro de un segmento de ruta de `/api/` | Rastro de CSPT | La única familia del sub-tema con payload reconocible en el log |
| `fetch(\`/api/v1/runs/${id}/telemetry\`)` en el bundle | Sink de CSPT2CSRF | <mark style="background: #FF5582A6;">Ninguna defensa anti-CSRF aplica</mark>: la petición la emite la propia aplicación |
| Endpoint de subida/descarga de ficheros en una app con CSPT | El gadget que arma la primitiva `POST` | Subir un JSON con el `id` manipulado y dejar que el front lo lea |
| Sin `X-Frame-Options` ni `frame-ancestors` | Enmarcable | Necesario pero no suficiente: sin cookie en el iframe no hay sesión que abusar |
| Enmarcable **y** `SameSite=None` | Las dos condiciones del clickjacking | Ahora sí: montar el PoC con Clickbandit y medir cuántos clics cuesta la acción |
| Pantalla de autorización OAuth alcanzable por navegación directa | Vector de DoubleClickjacking | Un gesto concede el *scope* pedido en la URL; no hay cabecera que lo frene |
| `Sec-Fetch-Site: same-origin` en una petición maliciosa | CSPT2CSRF o DoubleClickjacking | La petición es genuinamente de la aplicación: deja de buscar bypass |
| El gateway no propaga `Sec-Fetch-*` al backend | El middleware nunca ve la cabecera → permite todo | Verificar con un endpoint de echo antes de dar por buena la defensa |

> [!danger]+ Control de alcance antes de tocar nada
> Tres cosas de este playbook **ejecutan acciones irreversibles** y no tienen marcha atrás: el PoC de CSRF, `xsrfprobe` sin `--skip-poc --no-form-submit` (envía los formularios que encuentra al rastrear, incluidos los que no elegiste) y `--auto-validate-poc`. Antes de la primera pasada: `--exclude "/logout,/delete"`, cuentas propias para las dos puntas del ataque, y el endpoint de demostración elegido por reversibilidad — cambiar el nombre visible prueba la misma clase que borrar la cuenta. Y una misconfiguración de CORS **no se reporta sin demostrar la exfiltración desde una página**: fuera del navegador no es un hallazgo, y un escáner que la marque no ha probado nada.

# Fase 1 · Postura, no payload

Antes de cualquier prueba activa, tres lecturas sobre tráfico que ya tienes capturado.

**El `Set-Cookie` crudo del login.** No el panel de cookies procesado: la cabecera literal. Lo que se busca es si `SameSite` está **declarado** o ausente, si hay prefijo `__Host-`/`__Secure-`, y si la cookie es `HttpOnly`. Esa línea sola descarta o habilita tres ramas enteras del diagrama.

**El `Sec-Fetch-Site` de una petición normal.** Si llega al backend, hay middleware potencial. La prueba definitiva es de dos peticiones en Repeater: la misma acción con la cabecera y sin ella. Si quitarla y quitar `Origin` devuelve `200`, la defensa está en el fallback documentado y no protege contra nada que no salga de un navegador.

**El inventario de endpoints state-changing y de dónde vive el token.** El token se expone por más vías de las que parece —campo oculto, `<meta name="csrf-token">`, endpoint dedicado, cabecera de respuesta— y <mark style="background: #FFB86CA6;">basta con que **una** esté cubierta por la misconfiguración</mark>. La configuración de CORS rara vez es uniforme en toda la aplicación: lo habitual es que la página principal esté bien y que el endpoint auxiliar que consulta la SPA al arrancar refleje el origen.

La enumeración de subdominios entra aquí y no después, porque alimenta tres ramas distintas (bypass de `Referer` por subdominio, *cookie tossing*, XSS same-site). Matiz que decide si esa rama existe: *site* significa **eTLD+1** según la [Public Suffix List](https://publicsuffix.org/), así que bajo un sufijo público —`usuario.github.io`— el bypass por subdominio sencillamente no hay.

# Fase 2 · La matriz de siete peticiones

Es la puerta del playbook y cuesta siete peticiones en Repeater. Su objetivo no es explotar: es averiguar **cuál de las defensas actúa de verdad**, porque hasta saberlo cualquier payload es un disparo a ciegas.

```text
1. La petición tal cual, con token válido     → línea base
2. Sin el token                                → ¿no hay validación?
3. Token con UN carácter cambiado              → ¿lo valida o solo comprueba que exista?
4. Sin cabecera Referer                        → ¿la validación es condicional?
5. Sin cabecera Origin                         → lo mismo; es el fallback de Go
6. Token de otra sesión propia                 → ¿está atado a la sesión?
7. Sin Sec-Fetch-Site y sin Origin             → ¿hay Fetch Metadata y cuál es su fallback?
```

<mark style="background: #8000E1A6;">Las pruebas 4 y 5 son las que más veces funcionan y las que menos se hacen</mark>, porque la intuición lleva a atacar la lógica de comparación en vez de su existencia. El patrón real es `if (referer && !referer.startsWith(mine)) reject()`: sin cabecera, no rechaza nada. Y el atacante **sí** controla si el navegador la envía, con `<meta name="referrer" content="no-referrer">`.

La prueba 3 merece su propio comentario operativo: cambiar un carácter en vez de borrar el token distingue «lo valida» de «lo valida bien» con el mismo número de peticiones y generando muchas menos excepciones no controladas en el log del objetivo.

# Fase 3 · Rama token

Si la matriz señala que el token es la defensa efectiva, el orden es de menos a más esfuerzo: no atado a la sesión (prueba 6 ya lo dijo) → double-submit sin binding → predecible.

El **double-submit cookie** es el patrón más desplegado después del token en sesión, porque no requiere estado en el servidor, y sus cuatro roturas están ordenadas por frecuencia en la [[06 - Tokens CSRF débiles y CSRF con JSON#El patrón *double-submit cookie* y cómo se rompe|nota 06]]. El paso decisivo cuesta una petición: poner el mismo valor inventado en la cookie y en la cabecera. Si pasa, no hay nada que romper.

El *cookie tossing* es **una escritura, no una petición cross-site**, así que `SameSite` no interviene en absoluto: lo corta únicamente el prefijo `__Host-`, porque el navegador rechaza cualquier `Set-Cookie` con ese nombre que lleve atributo `Domain`. Por eso un *subdomain takeover* de severidad media se convierte aquí en un CSRF universal sobre el dominio principal.

Si el cuerpo es JSON y la aplicación solo comprueba que el cuerpo **sea** JSON válido, el vector es el `enctype=text/plain` con la clave basura: un formulario inserta un `=` entre `name` y `value`, y el truco consiste en partir el JSON de modo que ese `=` caiga dentro de una clave que el backend ignore. Muere si la aplicación valida estrictamente `Content-Type: application/json` — que es, de hecho, la mitigación correcta.

# Fase 4 · Rama SameSite

Lo que se hace aquí depende por completo de la lectura de la fase 1.

**Sin atributo declarado** → la ventana Lax+POST se puede **provocar** en vez de esperar: basta forzar que la aplicación reemita la cookie justo antes del payload. Los flujos que la reemiten son predecibles —`/oauth/callback`, `/saml/acs`, un *refresh* de sesión, un «recordarme»—, así que el encadenamiento es un `iframe` hacia ese flujo con un `setTimeout` que dispara el formulario dentro de la ventana. <mark style="background: #FFB8EBA6;">Comprobación previa obligatoria</mark>: el valor vive en `net/cookies/cookie_constants.cc` como `kLaxAllowUnsafeMaxAge = base::Minutes(2)`, y en el mismo fichero está `kShortLaxAllowUnsafeMaxAge = base::Seconds(10)` tras un *feature flag* hoy desactivado. Si alguna vez se activa, la ventana pasa de 120 a 10 segundos y la técnica deja de ser practicable a mano.

**`Lax` explícito** → no hay ventana. Quedan los `GET` state-changing y el [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Method override: revivir el `POST` desde un `GET`|method override por query string]], que es el mismo vector por otra puerta: el navegador ve un `GET`, envía la cookie, y el backend ejecuta un `DELETE`.

**`Strict`** → la única vía es que la petición al endpoint sensible la **origine el propio sitio objetivo**. Lo decisivo no es client-side vs server-side, sino quién emite la navegación: un redirect del lado cliente en el HTML del target sirve, y un open-redirect del propio target alcanzado por navegación top-level también. Un redirect alojado en el servidor del atacante, no — ese es el salto que hay que conseguir.

**Cualquier valor** → un XSS en cualquier subdominio lanza peticiones same-site contra el dominio padre, con la cookie incluida, incluso con `Strict`. Es el primer ejemplo de cómo un XSS reactiva ataques que las defensas modernas habían cerrado, y conecta con el nivel [[00 - Introducción a la explotación XSS avanzada|XSS avanzado]].

# Fase 5 · Rama CORS

El [[03 - CORS Misconfigurations#Detección: el test base|test base]] es una petición: cambiar el `Origin` por un valor inventado y mirar si se refleja con `Access-Control-Allow-Credentials: true`. Las cinco variantes —reflejo arbitrario, whitelist por prefijo/sufijo, confianza en `null`, red interna, falta de `Vary: Origin`— no cambian el payload de exfiltración; cambian **el origen desde el que hay que alojarlo**.

Dos cosas que separan esta rama de lo que hace un escáner. La primera: el salto de severidad real está en la **falta de `Vary: Origin`**, que ninguna herramienta de la lista comprueba y que convierte un reflejo en un ataque sin víctima que engañar —se envenena la caché y se espera—. La segunda: <mark style="background: #FF5582A6;">el ataque a la red interna ya no es silencioso</mark>. Lo que era `Private Network Access` es hoy `Local Network Access`, lanzado en **Chrome 142** (oct 2025) y extendido a WebSocket/WebTransport en la 147: cualquier petición de un sitio público a una IP privada, *loopback* o dominio `.local` dispara un prompt de permiso que la víctima debe aceptar. Contra Chrome moderno, asume interacción o un permiso ya concedido; la técnica sigue viva contra navegadores antiguos y apps Electron desactualizadas.

Si la misconfig permite leer respuestas autenticadas, el [[04 - Bypass de tokens CSRF vía CORS|token deja de haber que adivinarlo]]: se lee de la sesión de la víctima con `DOMParser` y se reenvía. Requiere además `SameSite=None`, y esa es exactamente la razón por la que la técnica, devastadora cuando se da, es poco frecuente.

# Fase 6 · Rama same-origin: CSPT2CSRF

Cuando la matriz dice que todas las defensas están bien puestas, esta es la rama que queda, y la única ante la que <mark style="background: #FF5582A6;">ninguna de ellas aplica</mark>: la petición la emite el propio front-end del objetivo, desde su propio origen, con el token que la aplicación le puso. No hay nada que saltarse.

El trabajo es de inventario en el bundle: una variable sin validar dentro de un template literal de ruta. La extensión de Doyensec **marca** en Burp las peticiones cuyo path contiene un segmento que podría venir de entrada del usuario, que es el 90 % del trabajo. Lo que el atacante **no** controla es el método, las cabeceras ni el cuerpo —los fija el código del front-end—, así que encontrar el gadget consiste en cruzar los endpoints de la API con el método del sink. El patrón que lo hace explotable cuando el sink es un `POST` con un `id` que no controlas es encadenar dos primitivas, y el gadget habitual es un endpoint de subida de ficheros: <mark style="background: #8000E1A6;">deja de ser «solo» un vector de XSS y pasa a armar un CSRF contra una aplicación perfectamente protegida</mark>.

La mecánica completa —source/sink, los tres resultados posibles, la defensa— vive en [[14 - Client-Side Path Traversal (CSPT)]]. El hermano de canal es el [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]]: el handshake de un WebSocket es una petición HTTP cross-origin como cualquier otra y casi nadie le aplica el anti-CSRF de la API; a diferencia del CSRF clásico, si prospera el atacante **lee** la respuesta. Y sobre GraphQL el impacto se multiplica, porque un solo origen reflejado permite pedir en una operación exactamente los campos que el atacante elija — [[09 - CSRF y confusión de content-type en GraphQL]].

# Fase 7 · Rama interfaz

Cuando no hay petición que falsificar, queda el clic. El clickjacking exige **las dos** condiciones —enmarcable y cookie que viaje dentro del iframe— y hoy la segunda implica en la práctica `SameSite=None`, el mismo factor que limita el CSRF moderno. Con `Lax` por defecto la víctima aparece deslogueada en el iframe y no hay acción sensible que forzar: por eso tantos triajes lo rebajan a *informational*.

El **DoubleClickjacking** (Paulos Yibelo, enero 2025) invalida las dos condiciones: no hay iframe, no hay petición cross-site, y por tanto `X-Frame-Options`, `frame-ancestors` y `SameSite` no gobiernan nada de lo que hace. La primitiva es la ventana de 200–500 ms entre el `mousedown` del primer clic y el `mouseup` del segundo, durante la cual el atacante cambia qué hay bajo el cursor. El vector de más impacto es la pantalla de autorización de OAuth, porque un clic concede el *scope* que el atacante pidió en la URL — una [[08 - Robo de tokens de acceso OAuth|toma de control por consentimiento]] con un gesto. Lo único que lo frena es del lado cliente: botones críticos deshabilitados hasta detectar un gesto real sobre la página ya visible, más reautenticación en lo verdaderamente crítico.

# Fase 8 · Triaje e informe

Tres preguntas deciden si lo que tienes se reporta y con qué severidad.

**¿Qué acción se consigue y cuántos clics cuesta?** Un *like* es *low*; cambiar el email a uno tuyo o borrar la cuenta es *high*. En clickjacking y DoubleClickjacking la severidad vive entera en esta pregunta.

**¿Se demostró desde un navegador, contra una sesión real?** Para CORS es obligatorio: un reflejo sin exfiltración demostrada no es un hallazgo. Un `curl`, un script o un SSRF ignoran las cabeceras CORS por completo, así que reportar «CORS permisivo» sin una página que lea datos es reportar nada.

**¿El impacto sube al encadenar?** Login CSRF + vinculación de SSRF → toma de control completa. Reflejo de `Origin` + falta de `Vary` → afecta a todos los usuarios, no al que visite tu página. *Subdomain takeover* + double-submit sin `__Host-` → CSRF universal. <mark style="background: #FF5582A6;">Las capas que faltan en prácticamente toda aplicación auditada son la 6, la 7 y la 8 del diseño de 2026</mark> —validar identificadores antes de meterlos en una URL, reautenticación en acciones críticas, token pre-sesión en el login—, incluso en las que tienen las cinco primeras impecables. Ahí es donde está el hallazgo.

## Límites de alcance

Este playbook **no** cubre la explotación de XSS una vez conseguido (el nivel [[00 - Introducción a la explotación XSS avanzada|XSS avanzado]] es su propio sub-tema), ni la mecánica interna del [[14 - Client-Side Path Traversal (CSPT)|CSPT]] fuera de su uso como CSRF, ni el [[01 - Introducción a Web Cache Poisoning|web cache poisoning]] más allá de la variante que nace de `ACAO` sin `Vary`. La configuración de [[04 - Content Security Policy (CSP)|CSP]] se toca solo en lo que afecta a `frame-ancestors`. La entrega del payload —que la víctima visite la página— queda fuera por diseño: es un problema de ingeniería social, no de esta clase.

# Criterio de abandono

Cuándo dejar de insistir, en orden de coste creciente de haberlo ignorado:

1. **La cookie declara `SameSite=Strict` y no hay redirect del propio sitio ni subdominio controlable.** Sin uno de los dos, no hay petición cross-site que lleve sesión. No hay payload que lo arregle.
2. **El middleware de Fetch Metadata devuelve `403` en todos los endpoints probados, acepta solo `same-origin` y no hay rutas con bypass.** La rama clásica está cerrada: salta a CSPT2CSRF o a la interfaz.
3. **El token es impredecible, está atado a la sesión, no hay double-submit y no hay CORS que deje leerlo por ninguna de las cinco vías.** Cinco vías enumeradas y ninguna abierta significa cerrado, no «probar más payloads».
4. **La aplicación valida estrictamente `Content-Type: application/json` y rechaza `text/plain`.** El vector de formulario contra API JSON muere ahí; sin CORS no hay alternativa.
5. **El endpoint no es enmarcable y la cookie no viaja en subrecursos.** El clickjacking clásico no existe; queda solo DoubleClickjacking, y solo si hay una pantalla de consentimiento que alcanzar.
6. **El objetivo está bajo un sufijo público de la PSL.** El bypass por subdominio y el *cookie tossing* no son posibles: no gastes tiempo enumerando subdominios hermanos.
7. **El monitor del cliente empieza a responder con `419`/`403` sistemáticos tras unas pocas pruebas.** Cada fallo de validación es una línea de log; si alguien está mirando, el escáner ya te delató. Vuelve a Repeater y a la matriz de siete.
8. **No hay ninguna acción sensible detrás del endpoint.** Es el criterio que más tiempo ahorra y el que menos se aplica: un CSRF sobre algo que no cambia nada que importe no se reporta, por limpio que sea el PoC.

> [!info]+ Las notas que sostienen cada fase
> **Primitivas y entorno**: [[00 - Primitivas y entorno de explotación]] · **Fundamentos y defensas**: [[01 - Fundamentos y defensas de CSRF]] · **SOP y CORS**: [[02 - Same-Origin Policy y CORS]] · **Misconfiguraciones**: [[03 - CORS Misconfigurations]] · **Leer el token**: [[04 - Bypass de tokens CSRF vía CORS]] · **SameSite y cabeceras**: [[05 - Bypass de SameSite y defensas de cabecera]] · **Tokens débiles y JSON**: [[06 - Tokens CSRF débiles y CSRF con JSON]] · **Variantes**: [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF]] · **Interfaz**: [[08 - Clickjacking]] · **Diseño de 2026**: [[09 - Fetch Metadata y el diseño anti-CSRF de 2026]] · **Telemetría**: [[10 - Detección y telemetría de CSRF]] · **Arsenal**: [[11 - Herramientas para CSRF y CORS]]
>
> **Transversales**: [[14 - Client-Side Path Traversal (CSPT)]] · [[04 - Cross-Site WebSocket Hijacking (CSWH)]] · [[09 - CSRF y confusión de content-type en GraphQL]] · [[08 - Robo de tokens de acceso OAuth]] · [[01 - Introducción a Web Cache Poisoning]] · [[04 - Content Security Policy (CSP)]] · [[00 - Introducción a la explotación XSS avanzada]]
