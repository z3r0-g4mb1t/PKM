---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
  - Tipo/Defensa
Descripción: "Cuando no hay una CORS misconfiguration que explotar, quedan varias vías para sortear las defensas CSRF 'modernas'"
Fecha de actualización: 2026-12-17
Nota previa: "[[04 - Bypass de tokens CSRF vía CORS]]"
Nota siguiente: "[[06 - Tokens CSRF débiles y CSRF con JSON]]"
Area: "[[CSRF.base|CSRF]]"
---

Cuando no hay una [[03 - CORS Misconfigurations|CORS misconfiguration]] que explotar, quedan varias vías para sortear las defensas CSRF "modernas". Casi todas explotan un detalle: <mark style="background: #ADCCFFA6;">`SameSite` razona en términos de **site**, no de **origin**</mark>, y esa diferencia abre huecos.

# `site` ≠ `origin`

La [[02 - Same-Origin Policy y CORS|Same-Origin Policy]] distingue orígenes por scheme + host + **puerto**. `SameSite`, en cambio, razona por *site*, y <mark style="background: #FFB8EBA6;">el puerto y el subdominio **no** forman parte del site</mark>:

| Par de URLs | ¿Same-site? |
| - | - |
| `https://vuln.htb` y `https://sub.vuln.htb` | Sí (subdominio no cuenta) |
| `https://vuln.htb` y `https://vuln.htb:9001` | Sí (puerto no cuenta) |
| `http://vuln.htb` y `https://vuln.htb` | **No** (distinto scheme) |
| `https://vuln.htb` y `https://exploitserver.htb` | **No** (distinto site) |

<mark style="background: #8000E1A6;">Esto significa que un subdominio cuenta como same-site</mark>, y una petición desde él lleva las cookies aunque sea cross-origin — la base de dos de los bypass siguientes.

> [!info]+ El matiz de la *eTLD+1* y la Public Suffix List
> "Site" no significa "dominio registrable" de forma intuitiva: significa **eTLD+1**, y qué cuenta como eTLD lo decide la [Public Suffix List](https://publicsuffix.org/). <mark style="background: #FFB8EBA6;">Por eso `usuario1.github.io` y `usuario2.github.io` **no** son same-site</mark> —`github.io` está en la lista como sufijo público— mientras que `a.empresa.com` y `b.empresa.com` sí lo son. Importa en dos direcciones: si el objetivo está alojado bajo un sufijo público, el bypass por subdominio no existe; y si tú controlas un subdominio de un dominio corporativo (por *takeover*), sí lo tienes.


# Bypass de `Lax`: endpoints `GET` state-changing

`SameSite=Lax` (el valor por defecto) sí envía la cookie en navegaciones top-level seguras, es decir, peticiones `GET`. <mark style="background: #FF5582A6;">Si la aplicación tiene un endpoint que cambia estado por `GET` —o acepta `GET` en uno que debería ser `POST`— la protección `Lax` es inútil</mark>. Basta una navegación o un formulario `GET` auto-enviado para disparar la acción con la sesión de la víctima.

## El default no es `Lax`: es `Lax` con excepción

<mark style="background: #FF5582A6;">Precisión que decide si el ataque existe</mark>: Chromium no aplica `SameSite=Lax` a las cookies sin atributo — aplica un modo propio, *Lax-by-default*, que se comporta como `Lax` **salvo** por la [[01 - Fundamentos y defensas de CSRF#La ventana "Lax+POST" de Chrome — con el matiz que lo cambia todo|ventana de 2 minutos]] en la que sí envía la cookie en `POST` top-level cross-site. Una cookie con `SameSite=Lax` escrito explícitamente **no** tiene esa ventana.

| Lo que declara el objetivo | `POST` cross-site top-level |
| - | - |
| Nada (`Lax-by-default` de Chromium) | <mark style="background: #FFB86CA6;">**Sí, durante 2 minutos tras emitirla**</mark> |
| `SameSite=Lax` explícito | No, nunca |
| `SameSite=Strict` | No, nunca |
| `SameSite=None; Secure` | Siempre |

Lo primero que hay que mirar en una auditoría es, por tanto, el `Set-Cookie` crudo: no "¿es Lax?", sino "¿lo dice o se lo asigna el navegador?".

## Bypass de `Lax` por refresco de cookie

La consecuencia operativa de lo anterior, y la que casi nadie explota. Si la cookie es *Lax-by-default*, la ventana de 2 minutos se puede **provocar** en vez de esperar: basta con forzar que la aplicación vuelva a emitir la cookie justo antes del payload.

> [!info]+ El valor sale del fuente de Chromium, y hay un flag que lo acorta a 10 s
> Los dos minutos no son folclore: `net/cookies/cookie_constants.cc` define `kLaxAllowUnsafeMaxAge = base::Minutes(2)`. En el mismo fichero está `kShortLaxAllowUnsafeMaxAge = base::Seconds(10)`, gobernado por el *feature flag* `kShortLaxAllowUnsafeThreshold`, que <mark style="background: #FFB8EBA6;">hoy está `FEATURE_DISABLED_BY_DEFAULT`</mark>.
>
> Importa para la vigencia de esta técnica: si Chromium llega a activar ese flag, <mark style="background: #FF5582A6;">la ventana pasa de 120 a 10 segundos</mark> y el ataque deja de ser practicable salvo con el reencadenado automático de arriba. Merece una comprobación antes de darlo por válido en un objetivo moderno; el valor vive en `net/base/features.cc`.

<mark style="background: #8000E1A6;">Los flujos que reemiten la cookie de sesión son predecibles</mark>: cualquier retorno de SSO (`/oauth/callback`, `/saml/acs`), un *refresh* de sesión, o un endpoint de "recordarme" que renueva la cookie. El encadenamiento:

```html
<!-- 1. Abrir el flujo que reemite la cookie -->
<iframe src="https://target.htb/oauth/callback?..." onload="setTimeout(csrf, 2000)"></iframe>
<!-- 2. Ya dentro de la ventana de 2 min, lanzar el POST top-level -->
<script>
function csrf() { document.getElementById('f').submit(); }
</script>
<form id="f" action="https://target.htb/account/email" method="POST">
  <input name="email" value="attacker@evil.htb">
</form>
```

Es el test `S4` de [[11 - Herramientas para CSRF y CORS|XSRFProbe]] (*"SameSite=Lax bypass via cookie-refresh / OAuth flow"*), y requiere navegador headless para comprobarse porque depende de la política real del navegador.

# Bypass de `Strict`: redirección client-side

`SameSite=Strict` no envía la cookie en **ninguna** petición cross-site, así que los trucos anteriores fallan. La vía es encadenar con una **redirección del lado cliente** en el propio sitio objetivo: como el redirect lo inicia el target site, la petición resultante se considera same-site y la cookie viaja.

Si la aplicación redirige con una etiqueta `meta` (client-side) y copia un parámetro controlable en la URL de destino, podemos inyectar parámetros extra. El `%26` es un `&` codificado que añade un segundo parámetro a la URL del redirect:

```html
<!-- Ojo con dónde corre esto: este redirect se ejecuta YA DENTRO de vulnerablesite.htb
     (la víctima ha llegado antes a una página del propio sitio, p. ej. vía un open redirect).
     Por eso la navegación a admin.php es same-site y la cookie SameSite=Strict SÍ viaja.
     Si lanzas el mismo document.location desde el exploit server del atacante (cross-site),
     la cookie Strict NO viaja y no funciona. Ese es el "salto" que hace falta. -->
<script>
document.location = "https://vulnerablesite.htb/admin.php?user=htb-stdnt%26promote=htb-stdnt";
</script>
```

> [!warning]+ Lo decisivo: quién origina la navegación
> El matiz real no es client-side vs server-side, sino que la petición al endpoint sensible la origine el **propio target site**. El caso habitual es un redirect del lado cliente (una etiqueta `<meta http-equiv="refresh">` o `document.location` en el HTML del target), pero también sirve un open-redirect del propio target que la víctima alcanza por navegación top-level: el redirect lo emite el target → la petición se considera same-site → la cookie `Strict` viaja. Lo que **no** sirve es un redirect alojado en el sitio del atacante. Detéctalo en el código fuente de la respuesta del target.

# Bypass vía XSS en un subdominio

Como los subdominios son same-site, <mark style="background: #FFB86CA6;">un XSS en cualquier subdominio (`guestbook.vulnerablesite.htb`) permite lanzar peticiones same-site contra el dominio principal</mark>, con la cookie de la víctima incluida — incluso con `SameSite=Strict`. Primero se enumeran subdominios:

```shell-session
$ gobuster vhost -k -u https://vulnerablesite.htb -w /path/to/SecLists/Discovery/DNS/subdomains-top1million-20000.txt
Found: guestbook.vulnerablesite.htb (Status: 200) [Size: 2317]
```

Y desde el XSS en el subdominio se dispara el CSRF contra el dominio padre:

```html
<script>
    var csrf_req = new XMLHttpRequest();
    csrf_req.open('POST', 'https://vulnerablesite.htb/profile.php', false);
    csrf_req.setRequestHeader('Content-type', 'application/x-www-form-urlencoded');
    csrf_req.withCredentials = true;
    csrf_req.send('promote=htb-stdnt');
</script>
```

Es el primer ejemplo de cómo un XSS reactiva ataques que las defensas modernas habían cerrado — el tema central del nivel [[00 - Introducción a la explotación XSS avanzada|XSS avanzado]].

# Bypass de validación de `Referer` / `Origin`

Cuando la defensa es comprobar la cabecera `Referer`, el fallo habitual es validar por **subcadena** en vez de por origen exacto. Si la app solo comprueba que `Referer` *contenga* `vulnerablesite.htb`, alojas el payload en una URL que incluya esa cadena:

```text
https://exploitserver.htb/vulnerablesite.htb/exploit
https://vulnerablesite.htb.exploitserver.htb/exploit
```

<mark style="background: #FF5582A6;">El mismo error que en la [[03 - CORS Misconfigurations|whitelist de CORS]]: comprobar prefijo/sufijo/subcadena en lugar del valor completo</mark>. Detéctalo manipulando el `Referer` en Repeater y observando hasta dónde afloja la validación.

## La vía más simple: que la cabecera no exista

<mark style="background: #FF5582A6;">Antes de buscar un bypass de regex, prueba a **quitar** la cabecera</mark>. Muchas implementaciones hacen `if (referer && !referer.startsWith(mine)) reject()` — es decir, si no hay `Referer`, no rechazan nada. Y el atacante **sí** controla si el navegador la envía:

```html
<!-- Suprime el Referer en todas las peticiones que salgan de esta página -->
<meta name="referrer" content="no-referrer">
```

```html
<!-- O por petición, en el propio fetch -->
<script>fetch('https://target.htb/account/email', {
  method: 'POST', credentials: 'include', referrerPolicy: 'no-referrer',
  headers: {'Content-Type':'application/x-www-form-urlencoded'},
  body: 'email=attacker@evil.htb'
});</script>
```

La misma política tiene el efecto inverso y también sirve: <mark style="background: #FFB8EBA6;">`unsafe-url` fuerza a enviar la **URL completa**, con query string incluida</mark>, lo que es lo que necesitas para el bypass "objetivo en la query" (`https://evil.htb/?x=https://target.htb`) contra una validación por subcadena que mire la URL entera y no solo el origen.

```html
<meta name="referrer" content="unsafe-url">
```

Con `Origin` no hay equivalente: el navegador decide y JavaScript no lo toca. Pero hay dos casos en que **el navegador mismo lo omite**, y una validación que trate "sin `Origin`" como "de confianza" los acepta:

- Una navegación top-level con método seguro (`GET` por enlace o formulario `GET`) no lleva `Origin`.
- Un `POST` de formulario cross-site **sí** lo lleva en los navegadores actuales, pero con `Referrer-Policy: no-referrer` el `Origin` puede quedar como `null` en algunos flujos de redirección.

## La matriz de pruebas

El orden en que hay que probarlo en Repeater, de menos a más esfuerzo:

| # | Prueba | Qué revela si pasa |
| - | - | - |
| 1 | Quitar `Referer` del todo | La validación es condicional (`if (referer)`) |
| 2 | Quitar `Origin` del todo | Lo mismo con `Origin`; en Go sería el fallback documentado |
| 3 | `Referer: https://target.htb.evil.htb` | Validación por **prefijo** |
| 4 | `Referer: https://evil.htb/target.htb/` | Validación por **sufijo o subcadena en la ruta** |
| 5 | `Referer: https://evil.htb/?r=https://target.htb` | Subcadena mirando la URL completa |
| 6 | `Referer: https://sub.target.htb` | Acepta cualquier subdominio → busca un XSS o un *takeover* ahí |
| 7 | `Origin: null` | Acepta `null` → explotable desde un `iframe` con `sandbox` |

<mark style="background: #8000E1A6;">Las pruebas 1 y 2 son las que más veces funcionan y las que menos se hacen</mark>, porque la intuición lleva a atacar la lógica de comparación en vez de su existencia. Son los tests `R1` y `O3` de XSRFProbe.

Cuál de estas ramas aplica lo decide el `Set-Cookie` crudo, no la intuición: el criterio está en el [[12 - Playbook de CSRF y CORS|playbook]].

Otra familia de bypass ataca el token en sí cuando es débil, o el formato del cuerpo cuando la app espera JSON: [[06 - Tokens CSRF débiles y CSRF con JSON]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — Bypassing SameSite Restrictions](https://portswigger.net/web-security/csrf/bypassing-samesite-restrictions)
> - [web.dev — SameSite cookies explained](https://web.dev/articles/samesite-cookies-explained) · [Public Suffix List](https://publicsuffix.org/)
> - [MDN — `Referrer-Policy`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Referrer-Policy) y [`<meta name="referrer">`](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name#referrer) (control del `Referer` desde la página del atacante)
> - Los identificadores de test (`S4`, `R1`, `O3`) son los de [XSRFProbe v3.0.0](https://github.com/0xInfection/XSRFProbe), consultados el 2026-12-17
