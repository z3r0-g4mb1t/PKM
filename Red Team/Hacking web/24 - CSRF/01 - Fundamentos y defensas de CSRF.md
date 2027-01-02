---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
  - Tipo/Defensa
Descripción: "El Cross-Site Request Forgery (CSRF) fuerza al navegador de la víctima a realizar, sin que ella lo sepa, acciones en una aplicación donde está autenticada"
Fecha de actualización: 2026-12-21
Nota previa: "[[00 - Primitivas y entorno de explotación]]"
Nota siguiente: "[[02 - Same-Origin Policy y CORS]]"
Area: "[[CSRF.base|CSRF]]"
---

<mark style="background: #ADCCFFA6;">El `Cross-Site Request Forgery` (CSRF) fuerza al navegador de la víctima a realizar, sin que ella lo sepa, acciones en una aplicación donde está autenticada</mark>. El payload vive en un sitio controlado por el atacante y lanza una petición *cross-origin* contra la aplicación vulnerable; el navegador adjunta automáticamente las cookies de sesión de la víctima, autenticando la petición. <mark style="background: #8000E1A6;">El atacante nunca ve la sesión ni roba la cookie: abusa de que el navegador la envía solo</mark>.

> [!example]+ Caso real — Badoo Full Account Takeover · $852 · [H1 #127703](https://hackerone.com/reports/127703)
> Badoo protegía las peticiones con un token `rt` por usuario (que CORS impedía leer del JSON)… pero Mahmoud Jamal vio que el `rt` **se reflejaba dentro de un fichero JavaScript** (`chrome-service-worker.js`). CORS no restringe cargar JS remoto con `<script src>`, así que una página maliciosa cargaba ese fichero, parseaba el `rt` y disparaba el endpoint de vincular-cuenta-Google → **secuestro de cuenta**. **Lección**: si el token CSRF aparece en cualquier otro sitio (JSON, ficheros JS), sigue cavando — revisa **todos** los recursos que carga la página.

# Anatomía de un ataque

El escenario canónico: la víctima es administradora de `https://vulnerablesite.htb` y tiene sesión iniciada. El atacante controla una cuenta sin privilegios y quiere promocionarla. La aplicación promociona usuarios con una petición a `/promote?user=<nombre>` y **no** está protegida contra CSRF.

El atacante aloja en `https://exploitserver.htb` un payload que dispara esa petición. Cuando la víctima visita el sitio del atacante, su navegador ejecuta el JavaScript, que emite la petición cross-origin a `https://vulnerablesite.htb/promote?user=attacker` **con las cookies de la víctima**. La aplicación, viendo una petición autenticada de una administradora, promociona la cuenta del atacante.

```html
<form method="POST" action="https://vulnerablesite.htb/promote">
  <input type="hidden" name="user" value="attacker" />
</form>
<script>document.forms[0].submit();</script>
```

<mark style="background: #FFB86CA6;">El requisito es que la víctima visite voluntariamente el payload</mark> (ingeniería social, un comentario con un enlace, una web comprometida). Por eso el CSRF se paga menos que un XSS: depende de la entrega. Generar el PoC se puede automatizar con el [CSRF PoC Generator](https://csrf-poc-generator.vercel.app/) o con el generador integrado de Burp Suite Pro.

# Detección: ¿es explotable este endpoint?

Antes de escribir un exploit, confirma que el endpoint reúne las condiciones. <mark style="background: #FF5582A6;">Un endpoint es candidato a CSRF cuando se cumplen las cuatro</mark>:

1. **Acción sensible**: cambia estado (promocionar, cambiar contraseña/email, transferir, borrar). Las peticiones de solo lectura no interesan.
2. **Depende solo de cookies**: la sesión se mantiene por cookie y la petición no exige ningún secreto que el atacante no pueda predecir (un token, una cabecera custom).
3. **Sin token CSRF válido o mal validado**: no hay token, o el backend no lo verifica, o no está atado a la sesión de la víctima (ver abajo).
4. **La cookie se envía cross-site**: `SameSite=None`, o `Lax`/ausente con un método que el navegador sí envía (un `GET` que cambia estado, por ejemplo).

> [!important]+ La prueba rápida en Burp
> Repite la petición state-changing eliminando el token CSRF (o con uno inválido) y borrando la cabecera `Referer`/`Origin`. Si la aplicación **sigue aceptándola**, no hay protección efectiva. Si la rechaza, toca analizar **cuál** de las defensas actúa y si es sorteable —el resto de este sub-tema.

En qué orden se prueban esas cuatro condiciones, y qué rama seguir con cada resultado, está en el [[12 - Playbook de CSRF y CORS|playbook del sub-tema]].

# Defensas contra CSRF

## Tokens CSRF

<mark style="background: #ADCCFFA6;">Un token CSRF es un valor único, aleatorio e impredecible que debe acompañar a toda petición que cambie estado</mark>, normalmente como campo oculto en el formulario. El backend lo verifica antes de ejecutar la acción. Como el atacante no puede adivinar el valor, no puede construir una petición cross-site que la aplicación acepte. Para ser efectivo, el token debe ser **impredecible**, estar **correctamente verificado** en el backend, **atado a la sesión** del usuario y **no viajar en una cookie** (si va en cookie, el navegador lo adjunta solo y la protección se desmorona). Es la defensa primaria recomendada. Frameworks como Django o Rails además **enmascaran** el token en cada respuesta (XOR con un valor aleatorio), de modo que su forma cambia en cada carga: así no se filtra por un canal lateral de compresión — ver [[06 - Ataques de compresión (CRIME y BREACH)|BREACH]].

## Validación de cabeceras: `Origin` y `Referer`

El navegador añade la cabecera [`Origin`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Origin) a las peticiones cross-origin, y el atacante **no puede falsificarla** desde JavaScript. La aplicación puede leerla y rechazar peticiones que no provengan de su propio origen. Lo mismo aplica a [`Referer`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Referer). Es una defensa de refuerzo: <mark style="background: #FFB8EBA6;">su talón de Aquiles es una comprobación mal implementada</mark> (buscar una subcadena en lugar de validar el origen exacto), que veremos cómo sortear.

## Cookies `SameSite`

El atributo [`SameSite`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Set-Cookie/SameSite) controla si la cookie se envía en peticiones cross-site:

| Valor | Comportamiento |
| - | - |
| `None` | Se envía con todas las peticiones cross-site (exige `Secure` → solo HTTPS) |
| `Lax` | Solo en navegaciones top-level con método seguro (clic en enlace, `GET` de barra). **No** se envía en subrecursos (`img`, `iframe`, `fetch`/XHR) aunque usen `GET`, **ni** en peticiones top-level con método no seguro (`POST`) |
| `Strict` | Nunca se envía en peticiones cross-site |

<mark style="background: #FFB86CA6;">Los navegadores basados en **Chromium** (Chrome, Edge, Opera) aplican `Lax` por defecto</mark> si no se fija el atributo. Esto neutraliza por sí solo la mayoría de CSRF basados en `POST`, dejando vivos sobre todo los `GET` state-changing. <mark style="background: #FF5582A6;">Firefox y Safari **no** comparten ese default</mark> (usan sus propios mecanismos anti-tracking — ETP/ITP): contra usuarios de esos navegadores, un CSRF `POST` "de libro" puede seguir vivo sin ningún bypass, así que pruébalo antes de asumir que hace falta CORS/XSS. Aun así, el CSRF clásico ha perdido mucho terreno y la explotación real suele pasar por combinarlo con CORS o XSS.

## La ventana "Lax+POST" de Chrome — con el matiz que lo cambia todo

> [!warning]+ Una excepción temporal y sin fecha de retirada
> Chrome aplica una excepción poco conocida: durante los **primeros 2 minutos** de vida, una cookie se envía en peticiones `POST` top-level cross-site. Pensada para no romper los flujos de login `POST`, abre una ventana real de CSRF si consigues que la víctima inicie sesión justo antes de disparar el payload.
>
> <mark style="background: #FF5582A6;">El matiz crítico: la excepción aplica **solo a cookies sin atributo `SameSite` explícito**</mark>. Una cookie con `SameSite=Lax` escrito a mano **no** tiene periodo de gracia; la que se beneficia es la que Chromium marca como *Lax-by-default* por no declarar nada. Es la diferencia entre "el objetivo olvidó poner el atributo" y "el objetivo puso `Lax`", y decide si el ataque existe.
>
> Chromium documenta la excepción como **temporal** ("will be phased out in future Chrome releases") **sin fecha de retirada**, y a finales de 2026 no hay nota de versión que confirme su eliminación. <mark style="background: #8000E1A6;">No lo asumas en ninguna dirección: compruébalo en el navegador del objetivo</mark> — en DevTools, pestaña *Network* → *Cookies*, mira si la cookie de sesión declara `SameSite` o lo deja vacío, y si lo deja vacío, lanza el PoC dentro de los 2 minutos siguientes al login. Firefox y Safari no implementan la excepción.

## Prefijos de cookie: `__Host-` y `__Secure-`

La pieza que falta en casi todas las guías de CSRF, y que cierra el bypass de subdominio. <mark style="background: #ADCCFFA6;">Los prefijos de nombre son una convención que el **navegador** hace cumplir</mark>: si una cookie se llama así pero no cumple las condiciones del prefijo, el navegador la rechaza al escribirla.

| Prefijo | Condiciones que el navegador exige | Qué cierra |
| - | - | - |
| `__Secure-` | `Secure` y origen HTTPS | Escritura desde HTTP |
| `__Host-` | `Secure`, origen HTTPS, `Path=/` y **sin `Domain`** | <mark style="background: #FF5582A6;">**Cookie tossing**: un subdominio comprometido ya no puede sobrescribir la cookie del dominio padre</mark> |

```http
Set-Cookie: __Host-session=abc123; Secure; Path=/; SameSite=Lax; HttpOnly
```

Importa aquí porque el [[05 - Bypass de SameSite y defensas de cabecera#Bypass vía XSS en un subdominio|bypass por subdominio]] tiene dos sabores: usar el subdominio como origen *same-site* desde el que lanzar la petición (que `__Host-` **no** impide), y **escribir** una cookie desde el subdominio para fijar el token CSRF del dominio padre (*cookie tossing*, que `__Host-` sí impide). Si el objetivo usa el patrón *double-submit cookie*, la ausencia de `__Host-` es un hallazgo por sí sola.

## La capa que falta en esta lista

Las cuatro defensas anteriores son las de los manuales. <mark style="background: #8000E1A6;">La que recomiendan hoy Google y OWASP para aplicaciones nuevas es distinta: **Fetch Metadata**</mark> — rechazar en un middleware toda petición cuyo `Sec-Fetch-Site` no sea `same-origin`/`same-site`, sin tokens ni estado. Está en [[09 - Fetch Metadata y el diseño anti-CSRF de 2026]].

> [!important]+ La vía que atraviesa **todas** estas defensas
> Token, `SameSite`, validación de `Origin` y cabeceras personalizadas comparten una premisa: que la petición maliciosa venga **de otro sitio**. <mark style="background: #FF5582A6;">El [[14 - Client-Side Path Traversal (CSPT)|Client-Side Path Traversal]] la rompe</mark>: si el front-end construye la ruta de sus peticiones con datos que controlas, inyectas `../` y es la **propia aplicación** la que emite la petición alterada — con su token válido, desde su propio origen y como *same-site*. Es el `CSPT2CSRF` de Doyensec, y ante él ninguna de las capas de esta nota aplica. La defensa es validar el identificador antes de meterlo en la URL, no reforzar el anti-CSRF.

La otra vía que se escapa de esta lista no rompe la premisa: cambia de **canal**. El handshake de un WebSocket es una petición HTTP cross-origin como cualquier otra, pero <mark style="background: #FFB86CA6;">casi nadie le aplica el anti-CSRF de la API</mark> — y a diferencia del CSRF clásico, si prospera el atacante **lee** la respuesta, porque la SOP no gobierna los datos de una conexión `ws` ya abierta. Es el [[04 - Cross-Site WebSocket Hijacking (CSWH)|Cross-Site WebSocket Hijacking]]. Hoy el `SameSite=Lax` por defecto lo frena en la mayoría de apps, pero la regla de 2026 es tratar el handshake como un endpoint más de la API: la misma política de aislamiento, no una excepción.

La recomendación defensiva es **tokens CSRF como medida primaria**, con `SameSite` y validación de cabeceras como capas de *defense-in-depth*. Para entender cómo se rompen esas capas —y por qué CORS es la pieza central— primero hay que dominar la [[02 - Same-Origin Policy y CORS|Same-Origin Policy y CORS]].

> [!info]+ Fuentes de referencia
> - [OWASP CSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html)
> - [PortSwigger — CSRF](https://portswigger.net/web-security/csrf) y [SameSite cookies](https://portswigger.net/web-security/csrf/bypassing-samesite-restrictions)
> - [MDN — SameSite cookies](https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Set-Cookie/SameSite) y [prefijos `__Host-`/`__Secure-`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Set-Cookie#cookie_prefixes)
> - La excepción Lax+POST y su carácter temporal, de [Chromium — Tips for testing and debugging SameSite-by-default cookies](https://www.chromium.org/updates/same-site/test-debug/); estado a 2026-12-17: sin nota de versión que confirme su retirada
