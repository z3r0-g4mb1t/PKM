---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - XSS
  - Tipo/Deteccion
Descripción: "Qué rastro deja explotar un XSS, por qué el servidor es estructuralmente ciego, y cómo se reduce la huella desde el lado ofensivo"
Fecha de actualización: 2026-12-11
Nota previa: "[[11 - Robo de sesión]]"
Nota siguiente: "[[13 - Prevención de XSS]]"
Area: "[[XSS.base|XSS]]"
---
Todo el recorrido anterior asume que explotar un XSS es silencioso. No lo es — pero el rastro que deja está en sitios poco intuitivos, y entenderlo sirve a los dos lados: al defensor le dice **dónde instrumentar**, y al operador le dice <mark style="background: #ADCCFFA6;">qué parte de su payload se registra en el SIEM del cliente y qué parte no</mark>.

# La asimetría estructural: el servidor no ve la explotación

El punto de partida que lo explica todo: <mark style="background: #FFB86CA6;">un XSS se **inyecta** en el servidor pero se **ejecuta** en el navegador de la víctima</mark>. Esa frontera parte la telemetría en dos mitades muy desiguales.

| Fase | ¿Deja rastro en el servidor? | Qué se ve |
| - | - | - |
| Inyección del payload | **Sí** | La petición HTTP con el payload: logs del servidor web, WAF, logs de aplicación |
| Almacenamiento (stored) | **Sí** | El payload queda en la base de datos |
| Entrega del payload a la víctima | Sí, pero indistinguible | Una respuesta `200` normal sirviendo contenido |
| **Ejecución** | <mark style="background: #FF5582A6;">**No**</mark> | Ocurre en el cliente; el servidor no participa |
| **Exfiltración** | <mark style="background: #FF5582A6;">**No**</mark> | La petición va del navegador de la víctima al servidor del atacante |

<mark style="background: #8000E1A6;">Las dos fases que constituyen el daño real son invisibles desde el servidor</mark>. Un equipo que solo mira logs de servidor y alertas de WAF detecta *intentos de inyección* y no detecta *explotación*. Por eso la detección útil de XSS vive en dos sitios que casi nadie instrumenta.

# Señal 1: los informes de violación de CSP

Es la telemetría de XSS con mejor relación señal-ruido que existe, y la gran mayoría de organizaciones la tienen apagada o la vuelcan a un endpoint que nadie lee.

Cuando una [[04 - Content Security Policy (CSP)|CSP]] bloquea un script, el navegador **envía un informe** al endpoint configurado. La clave: <mark style="background: #FF5582A6;">ese informe no se dispara por un patrón sospechoso en una petición, sino por un intento real de ejecución que el navegador ha impedido</mark>. El falso positivo es casi inexistente, al contrario que en un WAF.

```http
Reporting-Endpoints: csp-endpoint="https://telemetria.inlanefreight.com/csp"
Content-Security-Policy: script-src 'nonce-r4nd0m' 'strict-dynamic'; object-src 'none'; base-uri 'none'; report-to csp-endpoint
```

El informe que llega incluye el documento afectado, la directiva violada y —lo que convierte esto en inteligencia— un fragmento del script bloqueado:

```json
{
  "type": "csp-violation",
  "url": "https://app.inlanefreight.com/perfil",
  "body": {
    "documentURL": "https://app.inlanefreight.com/perfil",
    "effectiveDirective": "script-src-elem",
    "blockedURL": "https://xss.atacante.com/s/profile-lastname",
    "disposition": "enforce",
    "sample": "<script src=\"https://xss.atacante.com/s/pro..."
  }
}
```

> [!important]+ Para el operador: cada payload fallido se archiva con tu infraestructura dentro
> Léelo del revés. <mark style="background: #FFB86CA6;">Si el objetivo tiene CSP con reporting activo, cada intento que el navegador bloquea manda al defensor tu dominio de callback, la directiva que intentaste violar y una muestra de tu payload</mark>. Pulverizar 200 variantes contra una aplicación con CSP equivale a entregarle tu metodología, tu infraestructura y tu cronología de ataque en formato JSON estructurado. Dos consecuencias operativas: **(1)** comprueba si hay `report-to`/`report-uri` en las cabeceras *antes* de iterar payloads, y **(2)** si lo hay, quema un dominio de callback desechable y no el que reutilizas entre objetivos.

Un matiz que importa en los dos sentidos: <mark style="background: #FFB8EBA6;">`Content-Security-Policy-Report-Only` reporta sin bloquear</mark>. Para el defensor es la forma correcta de desplegar una CSP sin romper nada y, de paso, un detector de inyección puro. Para el atacante es un regalo envenenado: el payload **sí** ejecuta, pero su intento queda igualmente registrado.

> [!info]+ Fuente y estado de las directivas
> `report-uri` está **deprecada** en favor de `report-to`, que se apoya en la cabecera `Reporting-Endpoints` de la Reporting API. En la práctica se envían **las dos**: los navegadores que entienden `report-to` ignoran `report-uri` cuando ambas están presentes, así que el fallback no duplica informes. Gotcha de despliegue: si el nombre del grupo en `report-to` no coincide con uno declarado en `Reporting-Endpoints`, **no** se cae al `report-uri` — simplemente no llega nada. Fuente: [MDN — CSP `report-to`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/report-to) y [MDN — Reporting API](https://developer.mozilla.org/en-US/docs/Web/API/Reporting_API).

La misma señal está disponible en el propio cliente sin servidor de informes, lo que usan los equipos con instrumentación propia en el front:

```javascript
document.addEventListener('securitypolicyviolation', (e) => {
  telemetria.enviar({
    directiva: e.effectiveDirective,
    bloqueado: e.blockedURI,
    linea: e.lineNumber,
    muestra: e.sample
  });
});
```

# Señal 2: el egress de la red corporativa

Es la que caza los [[06 - Blind XSS|blind XSS]], y por una razón bonita: <mark style="background: #ADCCFFA6;">el payload ejecuta en el navegador de un empleado, dentro de la red de la empresa</mark>. Ahí el tráfico saliente **sí** está vigilado, aunque el servidor de la aplicación no vea nada:

- <mark style="background: #FFB86CA6;">**Logs DNS del resolver corporativo**</mark>: el navegador del empleado resuelve `xss.atacante.com`. Un dominio recién registrado, sin reputación y consultado una sola vez desde un único host es exactamente lo que buscan las reglas de *newly observed domain*. Esta es la razón por la que el canal DNS, que en otros contextos es el sigiloso, aquí es el **más** delatador.
- **Proxy de salida / SWG**: la petición del `<script src>` y la del beacon de exfiltración pasan por el proxy con el `Referer` de la aplicación interna — una correlación muy legible: *"el panel de soporte cargó un script de un dominio externo"*.
- **EDR en el endpoint**: el proceso del navegador contactando un dominio no categorizado, y el patrón de una petición con un volumen anómalo de datos en la query string.
- **DLP**: los patrones de exfiltración clásicos (`?c=` seguido de algo con forma de cookie o de JWT) están en las firmas de cualquier DLP decente.

> [!warning]+ El flag `HttpOnly` también es telemetría
> Si la cookie de sesión es `HttpOnly`, un `document.cookie` no devuelve nada — pero el intento de exfiltrar una cadena vacía sigue generando la petición saliente y el log DNS. <mark style="background: #FF5582A6;">Fallar en robar la cookie no te hace invisible</mark>; te hace visible sin beneficio.

# Señal 3: el contenido almacenado

Para el XSS almacenado hay una detección que no depende del navegador: <mark style="background: #ADCCFFA6;">escanear lo que ya está en la base de datos</mark>. Buscar `<script`, `onerror=`, `javascript:` o `<svg` en campos de texto libre encuentra payloads sembrados hace meses que todavía no han disparado. Es la contramedida directa contra la siembra de blind XSS y una de las pocas que trabaja a favor del defensor con el tiempo.

El equivalente en el ciclo de desarrollo es el análisis estático de los *sinks*: buscar `innerHTML`, `dangerouslySetInnerHTML`, `v-html`, `bypassSecurityTrustHtml` y `eval` en el repositorio detecta la clase de bug antes de que exista. Los frameworks lo facilitan: ESLint con `eslint-plugin-no-unsanitized` falla el build ante una asignación a `innerHTML` sin sanitizar.

# Reducir la huella desde el lado ofensivo

El orden importa: de menos a más ruidoso.

1. <mark style="background: #8000E1A6;">**Exfiltrar al mismo origen si es posible**</mark>. Si la aplicación tiene cualquier funcionalidad donde puedas escribir y luego leer (tu propio perfil, un borrador, un comentario), el payload escribe ahí los datos y tú los recoges después navegando con tu cuenta. Cero tráfico a dominio externo, cero log DNS, cero violación de `connect-src`. Es la técnica de exfiltración más limpia y la que casi nadie usa.
2. **Un payload por contexto, no un polyglot.** Un polyglot es ruidoso por diseño: dispara varias firmas de WAF a la vez y, si hay CSP, genera varios informes. Sirve de sonda inicial; no de payload final.
3. **No sembrar a ciegas sobre aplicaciones con CSP activa.** Comprueba las cabeceras primero; es una petición.
4. **Dominio y certificado creíbles.** Un dominio con antigüedad y categorizado levanta muchísimo menos que uno registrado ayer. Un certificado autofirmado hace fallar el `<script src>` en silencio y deja el intento registrado igual: lo peor de los dos mundos.
5. **Volumen y ritmo.** La enumeración de endpoints desde dentro del payload ([[02 - Enumeración de APIs internas|como en la explotación avanzada]]) genera un patrón de peticiones muy distinto del de un humano usando la aplicación. Si el objetivo tiene monitorización de comportamiento, trocea y espacia.

> [!important]+ La tensión que hay que documentar en el informe
> Igual que en [[07 - Ofuscación avanzada de comandos|command injection]], aquí hay un intercambio real: <mark style="background: #FFB86CA6;">la técnica que evade el control de la capa web es a veces la que enciende la alerta en la capa de red</mark>. Un `<script src>` externo pasa el filtro de entrada y aparece en el log DNS; una exfiltración al mismo origen no toca el DNS pero exige una funcionalidad de escritura-lectura que quizá no exista. En un red team esa decisión es parte del plan; en un informe de pentest, señalar **qué** detectó el cliente y qué no es de las aportaciones más valiosas que puedes hacer.

# Para el defensor: por dónde empezar

Priorizado por retorno:

1. **CSP con reporting, aunque sea `Report-Only`** — y alguien que lea los informes. Es la única señal de ejecución real.
2. **Correlación de logs DNS/proxy con los orígenes de las aplicaciones internas**: una app interna cargando un script externo es un incidente, no una anomalía.
3. **Escaneo periódico del contenido almacenado** en busca de payloads sembrados.
4. **Análisis estático de sinks** en CI, que elimina la clase de bug en origen.
5. **WAF** al final de la lista, no al principio: detecta intentos, es [[07 - Evasión y ofuscación de XSS|evadible]] y genera el ruido que entierra las señales anteriores.

Con la detección cubierta, cierra el sub-tema la prevención: cómo se elimina la clase de bug en lugar de vigilarla. [[13 - Prevención de XSS]].

> [!info]+ Fuentes de referencia
> - [MDN — Reporting API](https://developer.mozilla.org/en-US/docs/Web/API/Reporting_API) y [`SecurityPolicyViolationEvent`](https://developer.mozilla.org/en-US/docs/Web/API/SecurityPolicyViolationEvent)
> - [MDN — `Content-Security-Policy-Report-Only`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy-Report-Only)
> - [web.dev — Content security policy](https://web.dev/articles/csp) — despliegue de CSP estricta con reporting.
> - [`eslint-plugin-no-unsanitized`](https://github.com/mozilla/eslint-plugin-no-unsanitized) (Mozilla) — detección de sinks en CI.
