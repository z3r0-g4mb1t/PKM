---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
  - CSP
  - Tipo/Playbook
Descripción: "El procedimiento cuando ya hay ejecución o cuando está bloqueada - presupuesto de vida útil, ráfaga de recon, barreras y los vectores sin campo reflejado"
Fecha de actualización: 2027-01-01
Nota previa: "[[17 - Renderers de contenido - Markdown, matemáticas y diagramas]]"
Nota siguiente: ""
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---

El [[14 - Playbook de XSS|playbook básico]] responde a «¿hay XSS aquí?». Este responde a las otras dos preguntas, que son las que aparecen en un objetivo serio: <mark style="background: #ADCCFFA6;">**tengo ejecución, ¿qué hago con los tres segundos que me quedan?**</mark> y <mark style="background: #ADCCFFA6;">**no ejecuta, ¿por qué exactamente y qué cambio?**</mark>.

Tres reglas gobiernan todo. <mark style="background: #FF5582A6;">**El presupuesto de vida útil se decide antes de escribir el payload**</mark>, no después: tu código vive exactamente lo que vive la página. <mark style="background: #8000E1A6;">**Nunca se inyecta el exploit, se inyecta un cargador**</mark>, porque en un almacenado cada iteración deja basura en producción. Y **el bloqueo se clasifica antes de combatirlo**: blacklist, sanitizador y WAF son tres defensas distintas que exigen tres ataques distintos, y confundirlas es pulverizar listas de payloads contra el muro equivocado.

# El flujo

```mermaid
flowchart TD
    A["Inyección confirmada"] --> B{"¿Ejecuta JavaScript?"}
    B -->|"Sí"| C["0 · Presupuesto de vida útil"]
    B -->|"No: bloqueado"| D{"¿Qué lo bloquea?"}
    B -->|"Solo en MI sesión"| E["Rama E · Escalado de Self-XSS"]
    B -->|"No hay campo reflejado<br>ni almacenado"| F["Rama F · Los vectores<br>que no inyectan HTML"]
    D -->|"Consola: Refused to execute…"| D1["Rama B · CSP"]
    D -->|"El payload llega transformado"| D2["Rama C · Sanitizador → mXSS"]
    D -->|"La petición no llega"| D3["Rama C · WAF → aislar la firma"]
    D -->|"Etiquetas sí, scripts no"| D4["Rama D · Sin JavaScript"]
    C --> G["1 · Ráfaga de recon<br>desde el otro lado"]
    G --> H{"¿Qué vio la víctima<br>que yo no?"}
    H -->|"Endpoint privilegiado"| I["2 · Sesión: persistencia<br>+ encadenar al panel"]
    H -->|"API o host interno"| J["3 · Pivote: LNA → SOP → oráculos"]
    I --> K["4 · Reporte: la cadena"]
    J --> K
    D1 --> B
    D2 --> B
    D3 --> B
    D4 --> K
    E --> C
    F --> C
```

<mark style="background: #FFB86CA6;">Las ramas B, C, E y F vuelven al principio</mark>: no son finales, son formas de conseguir la ejecución que la rama A da por hecha. La D es la única que termina en reporte sin ejecutar nada, y aun así paga.

# Señales

| Lo que ves | Qué significa | Rama |
| - | - | - |
| `InvalidCharacterError` al llamar `btoa` | <mark style="background: #FF5582A6;">Tu exfiltración no llega</mark>: `btoa` solo acepta Latin-1 y muere con cualquier acento. Usa `btoa(unescape(encodeURIComponent(x)))` | Todas |
| `TypeError: Failed to fetch` | CORS **o** red: no se distinguen por el texto, solo por la latencia. Sin `try`/`catch`, aborta el resto del payload | A |
| `r.type === 'cors'` | La lectura está permitida: enumeración completa disponible | A |
| `r.type === 'opaque'` | La respuesta llegó y **no** la puedes leer. `r.status` es `0`: no distingues un 200 de un 404 | A |
| `r.type === 'basic'` | Era same-origin | A |
| Un `fetch` a tu receptor que **no llega y no da error visible** | Certificado autofirmado. El fallo es silencioso: no hay prompt que la víctima pueda aceptar | A |
| `Refused to execute inline script because it violates…` | La consola **te dice la directiva exacta** que lo bloqueó. Léela antes de probar nada | B |
| `Content-Security-Policy-Report-Only` en la respuesta | <mark style="background: #FF5582A6;">No bloquea nada</mark>. Tu XSS ejecuta, y el equipo cree que tiene CSP | B |
| `'unsafe-inline'` en `script-src` sin nonce ni hash | Has terminado: la política no protege | B |
| `'strict-dynamic'` | Olvídate de la allowlist de hosts: busca un *script gadget* | B |
| El **mismo nonce** en dos respuestas | Nonce estático, tan inútil como no tenerlo | B |
| `49` tras enviar `{{7*7}}` | Evaluación de plantillas: CSTI, y contra AngularJS además es bypass de CSP | F |
| `[object HTMLInputElement]` en el sink | Tu clobber devolvió un elemento, no un string → necesitas `<a id=x href=…>`, cuyo `toString` da la URL absoluta | F |
| `GADGET leyó: innerHTML` con su `console.trace()` | El getter en `Object.prototype` te ha dado el gadget con su pila de llamadas | F |
| `curl: (6) Could not resolve host:` en la respuesta exfiltrada | Command injection en la app interna, y te dice el motor | A |
| `HTTP 500 - SQL Error` en la respuesta exfiltrada | SQLi en la app interna — pero solo explota bien si es `UNION` o por error | A |
| Un `</script>` literal dentro de `__NEXT_DATA__` o `window.__NUXT__` | Inyección en el estado serializado del SSR: el parser está en *script data state* | F |
| `dangerouslySetInnerHTML` · `v-html` · `{@html` · `bypassSecurityTrust` en el bundle | Las escotillas del framework. `[innerHTML]` de Angular **no** cuenta: sanea | F |
| El endpoint de descarga **sin** `X-Content-Type-Options: nosniff` | `<script src="/uploads/x.jpg">` ejecuta → bypass de `script-src 'self'` **y** Service Worker viable | B · A |
| `sw=err&e=…` en tu log | El error del registro del worker. Es la única forma de distinguir ámbito, MIME, CSP o contexto inseguro | A |
| `securityLevel: 'loose'` en un `mermaid.initialize()` | Click callbacks activos. Y `sandbox`/`antiscript` ya **no** hacen nada en v13: se resuelven a `strict` | F |
| Un prompt de permiso al tocar `192.168.x.x` o `127.0.0.1` | Local Network Access: el escaneo silencioso de intranet se acabó | A |

> [!danger]+ Sin control, no hay oráculo
> Seis piezas de infraestructura que deciden si el exploit funciona, y que el material de laboratorio omite todas:
> - <mark style="background: #FF5582A6;">**Certificado válido, no autofirmado.**</mark> Un `fetch` hacia un TLS no confiable falla **en silencio**. Dominio propio + Let's Encrypt, o un colaborador.
> - **`Access-Control-Allow-Origin: *` en tu receptor.** No necesitas leer la respuesta, pero el navegador comprueba la política igual: sin esa cabecera el `await` lanza y mata el resto del payload. Alternativa sin CORS: `sendBeacon` o `new Image().src`.
> - **Responder al `OPTIONS`** si exfiltras con `Content-Type: application/json`, porque hay preflight.
> - **`try`/`catch` en cada `fetch`**, y exfiltrar `r.status`, `r.type` y el tiempo. Depuras a ciegas: el error **es** el dato.
> - **Cargador mínimo + stage 2** servido desde tu infra. Con él, cada visita de la víctima ejecuta la versión actual del exploit: tienes una consola remota en vez de una inyección congelada.
> - **`fetch` con `async`/`await`, nunca XHR síncrono.** Está deprecado y congela la interfaz, que es exactamente lo que hace que la víctima cierre la pestaña y mate tu payload.

# 0 · El presupuesto de vida útil

Esta es la decisión que separa un exploit de una demo. <mark style="background: #ADCCFFA6;">Tu payload vive lo que vive la página</mark>: en cuanto la víctima navega, cierra la pestaña o la app redirige, el contexto se destruye y el estado se pierde. Tres preguntas **antes** de escribir una línea:

1. **¿Cuánto tiempo necesito?** Cuenta peticiones, no segundos.
2. **¿Qué me llevo si solo tengo tres segundos?** Eso es la ráfaga del paso 1, y va siempre, pase lo que pase después.
3. **¿Cómo retengo la sesión si necesito más?**

| Técnica | Cómo funciona | Coste |
| - | - | - |
| **Ráfaga** (`Promise.all`) | Todo en paralelo en los primeros 2-3 s | Trivial, y es el suelo de cualquier exploit |
| **`iframe` contenedor** | Reescribir la página como un iframe a pantalla completa con la app dentro: la víctima navega **dentro** y tu documento padre sobrevive | <mark style="background: #FFB8EBA6;">Medio; se nota si la app rompe en iframe</mark> |
| **Secuestro de navegación** | Interceptar clics y `history.pushState` para que no se recargue el documento | Medio |
| **`Service Worker`** | Persiste a navegaciones, recargas y cierre de pestaña | Alto, ruidoso, y con tres requisitos duros |

El iframe a pantalla completa es el equilibrio habitual y cabe en una línea. <mark style="background: #FF5582A6;">Un exploit que asume cien peticiones secuenciales sin plan de persistencia no es un exploit</mark>.

# 1 · La ráfaga de recon: mapear desde el otro lado

La víctima casi siempre tiene más privilegios que tu cuenta, así que lo primero **no es atacar**: es exfiltrar lo que ella ve y compararlo con lo que ves tú. Un enlace a `/admin.php` que aparece en su navegación y no en la tuya es el mapa del tesoro.

```javascript
await Promise.all([
  fetch('/').then(r => r.text()),                   // navegación y enlaces privilegiados
  fetch('/api/me').then(r => r.text()),             // rol, permisos, tenant
  fetch('/api/users?limit=1').then(r => r.text())   // ¿ve datos de otros?
]);
// y gratis: Object.keys(localStorage) · document.cookie · performance.getEntriesByType('resource')
```

<mark style="background: #8000E1A6;">`performance.getEntriesByType('resource')` lista todas las URLs que la página ha pedido</mark>, incluidas las de APIs internas que tu cuenta nunca invoca. Es reconocimiento gratuito y casi nadie lo usa.

# 2 · Rama A-1: la sesión de la víctima

**El token CSRF no te frena, y conviene tener el argumento listo** porque es la primera objeción que recibe un informe de XSS: el token protege contra peticiones **de otro origen**, y tu payload ejecuta en el mismo origen. Lo lees igual que lo lee el JavaScript legítimo, ya venga en un campo oculto, en un `<meta>` o —el caso más cómodo— en una cookie *double-submit*, que por diseño **nunca** es `HttpOnly` porque el front tiene que copiarla a la cabecera.

La jerarquía de acciones, que es el contenido senior de esta rama. <mark style="background: #FF5582A6;">Cambiar la contraseña es el **peor** vector de la lista</mark>: la víctima pierde el acceso, lo nota en minutos y llama a soporte.

| Vector | Sobrevive al cambio de contraseña | Detectabilidad |
| - | - | - |
| Cambiar la contraseña | — | <mark style="background: #FF5582A6;">Inmediata</mark> |
| Robar la cookie de sesión | Casi nunca | Baja |
| **Email o teléfono de recuperación** | **Sí** | Baja — nadie revisa esa pantalla |
| **API key / PAT** | **Sí** | Muy baja: una cuenta paralela que nadie audita |
| **Clave SSH / deploy key** | **Sí** | Muy baja |
| **Autenticador MFA propio** | **Sí** | Media |
| **Webhook hacia tu infraestructura** | **Sí** | <mark style="background: #FFB8EBA6;">Muy baja, y exfiltra en continuo</mark> |

El que más gente olvida es el **email de recuperación**: no da acceso hoy, da la capacidad de recuperar la cuenta mañana y el mes que viene.

Y el paso que convierte la PoC en prueba: <mark style="background: #ADCCFFA6;">**exfiltrar la página *después* de la acción**</mark>. Sin él no sabes si el cambio se aplicó, si pidió confirmación por email o si falló en silencio.

**Encadenar**, que es donde se multiplica el pago. Un LFI o un SQLi en un panel solo accesible como administrador se tría como riesgo bajo —*«requiere privilegios de admin»*—; <mark style="background: #FFB86CA6;">un XSS que un administrador dispare elimina ese requisito</mark>. La superficie del panel privilegiado, por rentabilidad: `?view=`/`?page=`/`?template=` (LFI) · `?file=`/`?path=` (traversal, a veces escritura) · `?url=`/`?callback=`/`?webhook=` (SSRF) · `?format=`/`?export=` (plantilla, CSV) · `?cmd=`/`?action=`/`?host=` (command injection). <mark style="background: #8000E1A6;">No mandes dos informes de `medium`: manda uno que demuestre `XSS → panel admin → LFI → credenciales` con las respuestas exfiltradas</mark>.

# 3 · Rama A-2: el pivote a la red interna

Es la capacidad que convierte un XSS en un hallazgo de infraestructura, y tiene **tres barreras encadenadas**. Saber en cuál estás antes de escribir payload ahorra la tarde entera.

**Barrera 1 — ¿sale la petición?** Chrome introdujo **Local Network Access**, que interpone un prompt cuando una página pública contacta la red local o `localhost`. Gatea *"any request from the public network to a local network or loopback destination"*, solo en contextos seguros, y el prompt llega en Chrome 142. <mark style="background: #FF5582A6;">Eso mata el escaneo silencioso de intranet</mark>. Lo que **sigue** funcionando sin prompt: un host interno con **DNS público pero firewall por IP**, porque no se cruza el límite público→privado. Comprobar en cuál de los dos casos estás es el primer paso.

**Barrera 2 — ¿puedes leer la respuesta?** La API es otro origen, así que la SOP oculta el cuerpo salvo CORS. La regla es <mark style="background: #ADCCFFA6;">replicar **exactamente** la configuración del código legítimo</mark>, que has visto en el JS exfiltrado. Los dos errores que cuestan horas:

- **Poner credenciales cuando el código legítimo no las pone.** Sin `Access-Control-Allow-Credentials: true`, un `credentials: 'include'` falla aunque la misma petición sin credenciales funcione. Copia la configuración, no la mejores.
- <mark style="background: #FFB8EBA6;">**Añadir una cabecera personalizada sin pensar.**</mark> Un `Authorization` o un `Content-Type: application/json` saca la petición de las *simple requests* y <mark style="background: #8000E1A6;">fuerza un preflight `OPTIONS`</mark>. Si la API no lo contesta bien, el navegador **nunca envía la petición real**. Es la causa número uno de «mi payload no hace nada» en este terreno.

**Barrera 3 — enumerar sin poder leer**, que es el caso habitual en un objetivo real y el que el material de laboratorio se salta. No te deja sin nada: te deja con oráculos.

| Oráculo | Qué distingue |
| - | - |
| **Timing** con `mode:'no-cors'` | <mark style="background: #FFB86CA6;">Host vivo (ms) vs puerto cerrado (RST inmediato) vs host inexistente (timeout de segundos)</mark> |
| `<script>` `onload`/`onerror` | Si la respuesta parsea como JS: distingue 200-JSONP de 404 |
| `<img>` / `<link rel=stylesheet>` | Existencia del recurso, y si el `Content-Type` es el esperado |
| Resource Timing | Duración incluso de respuestas opacas |

> [!important]+ Sin lectura sigues teniendo escritura
> El punto que más se olvida: <mark style="background: #FF5582A6;">la SOP impide **leer** la respuesta, no impide que la petición se envíe y surta efecto</mark>. Con `mode: 'no-cors'` lanzas `POST` contra una API interna —crear un usuario, disparar un webhook, reiniciar un servicio— sin ver nunca el resultado. Es un CSRF a ciegas contra la intranet desde el navegador de alguien que sí tiene acceso. Para la PoC, encadénalo con un efecto observable desde fuera.
>
> `no-cors` solo admite métodos y cabeceras simples, así que un `PUT`/`DELETE` o un cuerpo JSON vuelven a estar bloqueados — aunque con `Content-Type: text/plain` muchos frameworks siguen parseando el JSON, y vale la pena probarlo.

**Qué atacar en la intranet, y qué no.** El software interno es el peor parcheado de la organización, pero no todo cabe en el presupuesto de vida útil:

| Objetivo | Viabilidad | Por qué |
| - | - | - |
| **RCE conocido por CVE** (una petición) | <mark style="background: #FFB86CA6;">Excelente</mark> | El resultado llega por conexión inversa; no necesita CORS |
| **Command injection** | Excelente | Ídem: el oráculo es tu servidor, no la respuesta HTTP |
| **SQLi con `UNION` o por error** | Buena | Una o pocas peticiones; necesita leer |
| **Panel sin autenticación** | Buena | Suele bastar un `POST` |
| **SQLi a ciegas** · fuerza bruta | <mark style="background: #FF5582A6;">Mala</mark> | Miles de peticiones, y la víctima no va a estar |

<mark style="background: #8000E1A6;">La regla: desde un XSS se explota bien lo que cabe en pocas peticiones y mal lo que necesita iteración</mark>. Un informe que dice «SQLi confirmado por error, extracción no ejecutada por limitación de tiempo de sesión» es honesto y se paga; uno que promete un dump y no lo entrega, no.

# 4 · Rama B: la CSP

**Leerla en un minuto**, en este orden de rentabilidad:

1. ¿`'unsafe-inline'` en `script-src` **y** sin nonce ni hash? Has terminado.
2. ¿Está en `Report-Only`? Has terminado.
3. ¿Hay `'strict-dynamic'`? Olvida la allowlist y busca un gadget.
4. Si no: cada host de la allowlist es un objetivo.
5. ¿Falta `base-uri`? ¿`object-src`? ¿`form-action`? Cada ausencia es un vector.
6. ¿`'unsafe-eval'` o `'unsafe-hashes'`? Hay gadget.
7. ¿El **mismo nonce** en dos respuestas?
8. ¿`connect-src` restringido? Entonces el problema no es ejecutar, es **exfiltrar**.

> [!warning]+ El fallback que todo el mundo da por hecho y no existe
> `default-src` es el fallback **únicamente de las directivas de fetch**. <mark style="background: #FF5582A6;">**No** cubre `base-uri`, `form-action`, `frame-ancestors`, `sandbox` ni `report-to`</mark>. Una política que parece cerradísima —`default-src 'none'`— deja `<base href>` y el envío de formularios completamente abiertos salvo que las declare. Es uno de los huecos más frecuentes, porque quien la escribió creyó que `'none'` cubría todo.
>
> Y la CSP <mark style="background: #ADCCFFA6;">se lee **por endpoint**, no por aplicación</mark>: es normal que la de `/api/` sea distinta de la de `/` y que una página legacy no la lleve. Esa página es tu objetivo.

**Las familias de bypass**, y cuál aplica a cada política:

| Si la política… | Bypass |
| - | - |
| Permite un host de terceros | Gadget **JSONP** en ese host (`CSPBypass` mantiene la lista viva), proxy de recursos del propio fabricante, o <mark style="background: #FFB86CA6;">un dominio **caducado** que sigue en la allowlist</mark> — en `ForcedLeak` lo recompraron por 5 $ |
| Es `script-src 'self'` y hay **uploads** | `<script src="/uploads/avatar.jpg">`. No hace falta que la extensión sea `.js`: el tipo MIME solo importa si el servidor manda `nosniff` |
| Restringe por **ruta** | Un redirector abierto en el host permitido: cuando la carga pasa por una redirección, el matching de CSP **ignora la parte de ruta** |
| Usa **nonces** | Robarlo del HTML crudo (dangling markup, o CSS carácter a carácter). Chrome lo oculta del DOM serializado, así que hay que recuperar el HTML original |
| Tiene `'strict-dynamic'` | **Script gadget**: si un script ya confiado carga otros a partir de datos del DOM, controlar el DOM es controlar qué se carga. Busca `createElement('script')`, `appendChild`, `eval`, `new Function`, `setAttribute('src'`, `import(` |
| No declara `form-action` | Está **abierta**, no se hereda de `default-src` |
| Declara `form-action 'self'` y hay HTML injection | <mark style="background: #8000E1A6;">Robo de credenciales sin ejecutar nada</mark>: formulario **sin** `action` (envía a la propia página, que `'self'` permite) cuyo reflejo devuelve `<meta name=referrer content=unsafe-url>` y un meta refresh a tu servidor. Las credenciales viajan en la query y aparecen en el `Referer` |

**Cuando `script-src` es inexpugnable pero otras no**, el objetivo cambia de ejecutar a filtrar: `base-uri` secuestra rutas relativas · `form-action` reescribe el destino de un formulario existente · `object-src` admite `data:text/html` · `img-src` permite dangling markup · y si nada de eso, queda la **navegación** y el **DNS prefetch**, que ninguna directiva de fetch cubre. <mark style="background: #ADCCFFA6;">Una resolución DNS atraviesa una CSP que bloquea `connect-src` e `img-src`</mark>, y por eso `interactsh` con canal DNS es el canario que funciona contra política restrictiva.

> [!important]+ Reportar un bypass de CSP solo
> Un bypass sin una inyección que explotarlo **no es una vulnerabilidad**: es configuración, y se cierra como *informational*. Al revés, si tienes XSS **y** has saltado la CSP, dilo explícitamente: <mark style="background: #8000E1A6;">has derrotado el control compensatorio en el que el equipo confiaba</mark>, y eso sube la severidad.

# 5 · Rama C: filtros, sanitizadores y WAF

**Primero clasifica**, porque son tres cosas distintas:

| Síntoma | Qué es | Qué se ataca |
| - | - | - |
| El payload llega **recortado** o con tokens fuera | **Blacklist** | Ofuscación, codificación por capas, vectores poco firmados |
| El payload llega **transformado** (árbol distinto) | **Sanitizador** | `mXSS` y, antes, su **configuración** |
| La petición **no llega** al servidor | **WAF** | Diferenciales de parser |

**Contra un sanitizador, dos preguntas antes de buscar un mXSS nuevo:**

1. <mark style="background: #ADCCFFA6;">**¿Qué versión?**</mark> `DOMPurify.version` en consola o el `package.json`. Una desactualizada tiene PoC públicas (`CVE-2024-47875`, `CVE-2024-45801`, `CVE-2025-26791`) y no hay que investigar nada.
2. **¿Cómo está configurado?** <mark style="background: #FF5582A6;">En aplicaciones reales esto falla más que la librería</mark>: un `ADD_ATTR` con un `on*`, un `ALLOW_UNKNOWN_PROTOCOLS: true`, un `ADD_TAGS: ['iframe']` o un `SANITIZE_NAMED_PROPS: false` convierten el sanitizador mejor auditado del ecosistema en decorativo.

Y una tercera que ahorra trabajo: **¿devuelve string o nodo?** Con `RETURN_DOM_FRAGMENT` no hay segunda pasada y la familia mXSS desaparece entera. Lo mismo con `setHTML()` nativo — aunque ahí está el dato que explotar: <mark style="background: #FFB8EBA6;">si la app usa `setHTML()` con `DOMPurify` de fallback, el navegador sin soporte nativo recibe el camino de código viejo</mark> con toda su superficie. Probar el mismo payload en los cuatro motores deja de ser una formalidad.

**Para construir un mXSS nuevo**, la pregunta no es qué payload probar sino: <mark style="background: #FF5582A6;">¿puedo construir HTML cuyo significado cambie entre un parser con scripting **desactivado** —el del sanitizador— y uno con scripting **activo** —el del DOM—, o entre dos namespaces?</mark> Las dos razones estructurales: el serializador **no escapa `<` ni `>` dentro de un valor de atributo** (solo en nodos de texto), y el modelo de contenido depende del contexto (`<noscript>` es RAWTEXT con scripting activo y markup sin él; `<style>` dentro de SVG/MathML no cambia el tokenizador como sí lo hace en HTML).

Y el atajo que evita todo lo anterior: <mark style="background: #8000E1A6;">si la página tiene prototype pollution en cualquier sitio, reconfiguras el sanitizador desde fuera</mark> contaminando `ADD_ATTR` o `ALLOWED_TAGS`, porque el objeto de opciones hereda. No hace falta encontrar un mXSS: basta apagar la comprobación.

> [!warning]+ El coste de iterar contra un WAF
> La metodología es **aislar la firma**, enviando **un** cambio por petición: `<`, luego `<a`, luego `<a b`, luego `<a onx`, luego `<a onerror`. En cuanto bloquea, sabes qué token lo dispara. Después clasifica el bloqueo (¿el token, el `=`, la palabra `alert`, o puntuación acumulativa?) y construye **un** equivalente.
>
> <mark style="background: #FF5582A6;">Pulverizar listas de payloads gana rate limits, baneos y un expediente en el SIEM del cliente</mark> — y si la aplicación tiene CSP con reporting, además les entregas tu metodología en JSON estructurado.

# 6 · Rama D: sin JavaScript

Cuando el sanitizador permite etiquetas pero nada ejecutable, queda más de lo que parece:

- **Formulario falso** apuntando a tu servidor: phishing *in-domain* completo, con dominio, TLS y ruta auténticos, sin una línea de JS. Y si tu inyección cae **dentro** de un formulario existente, un `<button formaction="https://x.yz/">` tuyo **cambia el destino del formulario legítimo** sin crear uno nuevo.
- **Dangling markup**: una etiqueta con la comilla sin cerrar deja el tokenizador consumiendo el documento como valor de atributo hasta la siguiente comilla del mismo tipo. Todo lo que haya en medio —un token CSRF, un email— viaja a tu servidor. <mark style="background: #FFB86CA6;">Lo que sobrevive hoy es la exfiltración por **navegación** (`<meta http-equiv=refresh>`)</mark>, porque `navigate-to` se retiró de la especificación de CSP; los vectores que cargan recursos (`<img>`, `<link>`) los corta una política estricta.
- **Exfiltrar con CSS** cuando solo dejan estilos: los selectores de atributo son un oráculo carácter a carácter, porque cada regla que casa provoca una petición. Sirve también para robar un nonce.
- **Bypass por codificación**: un filtro que quita `<` y `>` pero **decodifica entidades después** de filtrar cae con `&#60;h1&#62;`. Prueba siempre plano **y** codificado.

La mitigación específica del dangling markup, que casi nunca se aplica por este motivo: <mark style="background: #FF5582A6;">servir el token CSRF en una **cabecera**, no en un campo oculto</mark>, para que un markup colgante no tenga nada que capturar.

# 7 · Rama E: «es solo Self-XSS»

**Paso 0, antes de montar cadena alguna: comprobar que lo es.** Un porcentaje alto de los «Self-XSS» no lo son. ¿El campo aparece en un perfil público, un listado de admin, menciones, exportaciones o logs? ¿Lo ve **soporte** (entonces es blind XSS, que sí se paga)? ¿Aparece en un email generado por la app, en un informe, en un PDF? ¿Hay multi-tenant?

Si lo es, la pregunta correcta no es «¿ejecuta solo en mi sesión?» sino <mark style="background: #FFB86CA6;">«¿puedo conseguir que el payload esté presente cuando la víctima cargue la página?»</mark>. Cuatro vectores, en orden:

1. **CSRF sobre el campo vulnerable.** El más limpio y el más desaprovechado: si el endpoint de guardado no valida CSRF, <mark style="background: #8000E1A6;">lo inyectas tú en la cuenta de la víctima</mark> y deja de ser Self-XSS por completo. Comprobarlo es lo **primero**, y casi nadie lo hace.
2. **Login CSRF**: autenticar a la víctima en tu cuenta, donde el payload ya está guardado. Lo que consigues con ello y donde el razonamiento suele quedarse corto: tienes ejecución en el origen objetivo dentro del navegador de la víctima, así que desde ahí fuerzas un logout y presentas un login falso **en el dominio real**, o registras un Service Worker que sobrevive al cambio de sesión.
3. **Cookie tossing** desde cualquier subdominio, que es *same-site* y por tanto el que funciona cuando `SameSite=Lax` bloquea los dos anteriores.
4. **Convertirlo en reflejado**: comprueba si el formulario acepta sus valores por `GET`.

Antes de montar 1 o 2, mira el `SameSite` de las cookies implicadas: `Lax` —el defecto de Chrome— no las manda en un `POST` cross-site. Y lo que **no** cuenta como escalado: convencer a la víctima de pegar algo en la consola de DevTools.

# 8 · Rama F: los vectores que no inyectan HTML

Cuando no hay campo reflejado ni almacenado, hay seis superficies más, y en una SPA moderna son **las productivas**:

| Vector | La pregunta que lo encuentra |
| - | - |
| **`postMessage`** | ¿Hay un `message` listener, y cómo valida el origen? `getEventListeners(window).message` en DevTools, o DOM Invader. <mark style="background: #FF5582A6;">La única comprobación correcta es la igualdad estricta</mark>: `indexOf`, `startsWith`, `endsWith`, regex sin anclas y `e.source === window.parent` fallan todas |
| **DOM Clobbering** | ¿Hay un global leído con `x \|\| {}`, `if (window.x)` o `window.x?.y`? <mark style="background: #FFB86CA6;">Es obligatorio probarlo contra cualquier sanitizador que permita HTML rico</mark>: DOMPurify permite `<a>`, `<form>`, `<img>` e `<input>` con `id` y `name` por defecto |
| **Prototype pollution** | ¿Hay un merge recursivo o un parser de query a objeto? Prueba `__proto__[x]=y` **y** `constructor[prototype][x]=y`, porque muchas defensas filtran solo la primera cadena |
| **Estado serializado del SSR** | ¿Llega un `</script>` literal a `__NEXT_DATA__`? `JSON.stringify` no escapa `<` ni `/`, y dentro de *script data state* no hay decodificación de entidades |
| **Escotillas del framework** | `grep -rnE "dangerouslySetInnerHTML\|v-html\|\{@html\|bypassSecurityTrust"`. Se concentran en editores de texto rico, renderers de Markdown, contenido de CMS y <mark style="background: #FF5582A6;">ficheros de **i18n**</mark>, que llevan HTML por diseño y nadie audita |
| **Renderers de contenido** | ¿Markdown, LaTeX o diagramas? Todos sus bypasses son el mismo bug: **validar antes de normalizar** |
| **CSPT** | ¿Un dato mío entra en la **ruta** de una petición que emite el front? Confírmalo en la pestaña Network: la petición tiene que salir con la ruta alterada |

Dos notas de ejecución que deciden si el vector se confirma o se descarta por error:

- **En `postMessage`**, los dos fallos clásicos son **enviar antes de que el handler exista** (el `onload` del iframe dispara antes de que se registre un listener diferido: manda el mensaje en bucle cada 100 ms) y **el formato del dato** (unos handlers esperan string JSON y hacen `JSON.parse`, otros el objeto ya parseado: prueba las dos formas).
- **En clobbering**, la asimetría que diagnostica mal casi todo el mundo: <mark style="background: #8000E1A6;">`window.cfg` funciona con **cualquier** elemento que lleve `id="cfg"`, pero `document.cfg` por `id` solo lo consiguen `<object>` y `<img>`</mark> (y el `img` necesita además un `name` no vacío). Si el gadget lee `document.cfg`, el vector es `<img id=cfg name=cfg>`, no `<a id=cfg>`.

Y la caza de gadgets de prototype pollution, que es la técnica que cambia el juego: en vez de buscar a mano qué propiedad lee un bundle minificado, <mark style="background: #ADCCFFA6;">pon un *getter* en `Object.prototype` y deja que la aplicación te diga qué lee</mark>. Cada `console.trace()` es un gadget candidato con su pila de llamadas: de «buscar una aguja en un pajar» pasa a «leer una lista».

**El CSPT merece su propio párrafo** porque es la única clase del sub-tema que derrota **todas** las defensas anti-CSRF a la vez: la petición la lanza el código legítimo, desde su origen, con un token válido que pone el propio front. La restricción que define el ataque y que la gente ignora: el gadget tiene que ser **compatible con el método y el cuerpo** que el sink envía, así que buscarlo consiste en cruzar la lista de endpoints de la API con el método del sink. Y su source más valioso es un **dato de una respuesta de API**: un campo que puedes guardar y que el front usa luego para construir una ruta es un CSPT almacenado, sin enlace ni clic.

# 9 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| La **cadena completa**, no el `alert` | `XSS → panel admin → LFI → credenciales de base de datos` vale mucho más que dos informes de `medium` |
| Las **respuestas exfiltradas** como evidencia | Son la prueba de que la acción surtió efecto, no de que la lanzaste |
| Si **además** saltaste la CSP, dicho explícitamente | Derrotar el control compensatorio sube la severidad |
| En Self-XSS, una PoC **unificada** | Un solo HTML que, abierto por una víctima autenticada, produzca la ejecución. Sin ese paso se cierra como `N/A` en minutos |
| Lo que **no** ejecutaste y por qué | «SQLi confirmado por error, extracción no ejecutada por límite de sesión» es honesto y se paga |
| El **rastro** que deja | Peticiones a hosts internos en el proxy corporativo, conexión saliente del host interno a tu dominio (que un EDR lee como C2), y el `Origin` del origen vulnerable en los logs de la app interna — <mark style="background: #8000E1A6;">que es la pista que lleva al analista directamente al XSS y a ti</mark> |
| Corrección | Reautenticación en **cada** operación sensible por separado · CSP estricta con nonce + `strict-dynamic` + `base-uri` + `form-action` + Trusted Types · sanitizador con allowlist y `RETURN_DOM_FRAGMENT` · `__Host-` en la cookie · **servir contenido de usuario desde otro origen** |

La última es la medida de arquitectura que más vale: un dominio *sandbox* separado elimina de un golpe el bypass de `script-src 'self'`, el registro de Service Workers y media rama F.

> [!danger]+ Límites de alcance
> Este sub-tema describe acciones **en la cuenta y la red de otra persona**, y aquí la línea no es teórica.
> - **Cambiar datos de un usuario real o leer su información** está fuera del alcance de cualquier programa salvo autorización explícita y por escrito. Demuestra la **capacidad** con una cuenta de prueba propia; no ejecutes el daño.
> - <mark style="background: #FF5582A6;">**Explotar un host interno es acceso no autorizado a infraestructura**</mark>, no «probar una web». En bug bounty está fuera de alcance en la práctica totalidad de los programas **aunque el XSS sí lo esté**. Se reporta «desde este XSS alcanzo `http://10.0.0.5:8080`, que responde con el panel de Jenkins versión X», y ahí se para.
> - **Registrar un Service Worker en el navegador de un usuario real es instalar un implante** que sobrevive al cierre del navegador e intercepta todo su tráfico con ese sitio, credenciales incluidas. Regístralo en **tu** navegador con **tu** cuenta y aporta la captura de `chrome://serviceworker-internals`. En un pentest autorizado, documenta cada origen y ámbito y desregístralos al cerrar — el botón de emergencia es `Clear-Site-Data: "storage"`.
> - **Un worker que sirva un login falso captura credenciales de personas reales.** Eso no se demuestra, se describe.

# Criterio de abandono

- <mark style="background: #FF5582A6;">La consola dice `Refused to execute…` y has recorrido los ocho puntos de lectura de la CSP sin hueco</mark> → deja de buscar ejecución y cambia de objetivo: `form-action` con HTML injection, dangling markup, o exfiltración por navegación y DNS. La rama D paga.
- <mark style="background: #FF5582A6;">El sanitizador está al día y bien configurado</mark> → no busques un mXSS nuevo. Comprueba primero si hay prototype pollution en la página, que lo reconfigura desde fuera; si tampoco, pasa a clobbering, que es HTML legítimo y el sanitizador lo permite por defecto.
- <mark style="background: #FF5582A6;">Llevas más de diez peticiones bloqueadas por el WAF</mark> → para. Vuelve a aislar la firma con un cambio por petición, o acepta que el vector está cerrado. Cada variante adicional es una entrada en el SIEM del cliente y no acerca el hallazgo.
- <mark style="background: #FF5582A6;">El payload no exfiltra y no hay error en consola</mark> → no es el payload: es tu receptor. Certificado, `Access-Control-Allow-Origin` y respuesta al `OPTIONS`, en ese orden. Sospecha de tu infraestructura antes que del objetivo.
- <mark style="background: #FF5582A6;">La cadena interna necesita miles de peticiones</mark> (SQLi a ciegas, fuerza bruta) → **no la ejecutes**. Documenta la cadena y demuéstrala con una extracción parcial.
- <mark style="background: #FF5582A6;">El prompt de Local Network Access aparece</mark> → el escaneo de intranet se acabó por esa vía. Comprueba si hay hosts con DNS público y firewall por IP, que no cruzan el límite que LNA vigila; si no los hay, el pivote no es el camino.
- <mark style="background: #FF5582A6;">Es Self-XSS y el endpoint de guardado valida CSRF, el login también, y no controlas ningún subdominio</mark> → no hay cadena. Reporta el Self-XSS como informativo y sigue.
- <mark style="background: #FF5582A6;">Has conseguido ejecución y la ráfaga no devuelve nada privilegiado</mark> → el XSS vale lo que vale el usuario que lo dispara. Busca **a quién** se lo entregas: un blind XSS contra soporte o contra un administrador cambia el hallazgo entero.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a la explotación XSS avanzada|00 · el agente remoto y la vida útil]] · [[01 - Ataques desde la sesión de la víctima|01 · jerarquía por durabilidad y encadenado]] · [[02 - Enumeración de APIs internas|02 · las tres barreras y los oráculos]] · [[03 - Pivote a aplicaciones internas|03 · el catálogo del pivote]] · [[04 - Content Security Policy (CSP)|04 · leer una CSP]] · [[05 - Bypass de CSP|05 · las familias de bypass]] · [[06 - Evasión de filtros XSS y ofuscación|06 · mXSS y diferenciar un WAF]] · [[07 - Herramientas para XSS|07 · receptor, bloques de payload y Hackvertor]] · [[08 - DOM Clobbering|08 · la asimetría window/document]] · [[09 - Prototype Pollution hacia XSS|09 · la caza de gadgets con getters]] · [[10 - XSS en frameworks modernos|10 · escotillas, URL, SSR y CSTI]] · [[11 - HTML Injection, Content Spoofing y Dangling Markup|11 · sin JavaScript]] · [[12 - XSS vía postMessage|12 · validación de origen]] · [[13 - Escalado de Self-XSS|13 · los cuatro vectores de entrega]] · [[14 - Client-Side Path Traversal (CSPT)|14 · CSPT2CSRF]] · [[15 - Persistencia post-XSS con Service Workers|15 · persistencia y sus tres requisitos]] · [[16 - Sanitizadores de HTML y la Sanitizer API|16 · las dos arquitecturas de saneado]] · [[17 - Renderers de contenido - Markdown, matemáticas y diagramas|17 · validar antes de normalizar]].
>
> El descubrimiento —contextos, polyglots, `kxss`, Dalfox, blind XSS— es el sub-tema básico, con su propio procedimiento: [[14 - Playbook de XSS]].
