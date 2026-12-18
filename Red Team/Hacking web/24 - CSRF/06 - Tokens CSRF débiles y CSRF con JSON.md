---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
Descripción: "El token cuando es débil o no está atado a la sesión, el double-submit cookie que se rompe por cookie tossing, y el CSRF con cuerpo JSON vía enctype=text/plain"
Fecha de actualización: 2026-12-17
Nota previa: "[[05 - Bypass de SameSite y defensas de cabecera]]"
Nota siguiente: "[[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF]]"
Area: "[[CSRF.base|CSRF]]"
---

Las dos últimas familias de bypass atacan el [[01 - Fundamentos y defensas de CSRF|token]] cuando es débil, y el formato del cuerpo cuando la aplicación espera JSON y cree que eso la protege.

# Tokens CSRF débiles

Un token solo protege si es impredecible **y** está correctamente atado a la sesión. Fallar cualquiera de las dos cosas lo rompe.

## Token no atado a la sesión

<mark style="background: #FF5582A6;">Si el backend valida que el token sea "uno válido" pero no que pertenezca a la sesión que envía la petición, el atacante usa el suyo propio</mark>: pide un token válido desde su cuenta y lo incrusta en la petición cross-site dirigida a la víctima. El backend lo acepta porque es un token válido, sin notar que se generó para otra sesión. Detéctalo así: captura dos peticiones de dos sesiones distintas e intercambia sus tokens; si ambas se aceptan, el token no está atado a la sesión.

## Token predecible

Si el token no es realmente aleatorio, se adivina. El caso de libro es un token que resulta ser un [Unix timestamp](https://www.unixtimestamp.com/) del momento de generación. <mark style="background: #FFB8EBA6;">Recoge varios tokens seguidos; si crecen de forma monótona o coinciden con la hora, son predecibles</mark>. No puedes leer el token para reintentar: aunque la cookie viajara, la [[02 - Same-Origin Policy y CORS|Same-Origin Policy]] bloquea leer la respuesta cross-origin sin una CORS misconfig. El ataque es a ciegas —se hardcodea el valor estimado en un formulario auto-enviado y se ajusta por intento— y por eso solo es viable si el token es predecible:

```html
<form method="GET" action="https://vulnerablesite.htb/profile.php">
  <input type="hidden" name="promote" value="htb-stdnt" />
  <input type="hidden" name="csrf" value="1692981700" />
</form>
<script>document.forms[0].submit();</script>
```

El reto es acertar el instante exacto en que la víctima accedió por última vez al endpoint que genera el token. Reduce la probabilidad de éxito, pero un token predecible sigue siendo explotable.

El timestamp es solo el caso más obvio. Otros patrones de token débil que conviene probar al recoger varias muestras: un **hash de un dato conocido** (`MD5`/`SHA1` del username, el user-id o la hora — compáralo con el hash de esos valores), un **contador incremental** (cada token es el anterior +N, a veces envuelto en `base64`/`hex`), o **entropía insuficiente** (token corto o de charset limitado que cabe en un espacio brute-forceable). <mark style="background: #FF5582A6;">La detección es siempre la misma: recoge un puñado de tokens, decodifícalos (`base64`, `hex`), mide longitud y charset, y busca estructura o correlación con datos conocidos</mark>. Un token verdaderamente aleatorio no muestra ninguna.

## El patrón *double-submit cookie* y cómo se rompe

El patrón más desplegado después del token en sesión, porque **no requiere estado en el servidor**: la aplicación pone el mismo valor en una cookie y en el cuerpo (o en una cabecera), y el backend solo comprueba que coincidan.

```http
POST /account/email HTTP/1.1
Cookie: session=abc; csrfToken=9f3a1b...
X-CSRF-Token: 9f3a1b...        ← el backend solo valida que cookie == cabecera
```

<mark style="background: #ADCCFFA6;">La premisa es que el atacante no puede leer ni escribir la cookie</mark>. Leerla, es cierto. Escribirla, no siempre — y ahí está el fallo. Tres roturas, de más a menos frecuente:

| Rotura | Qué la permite | Test de XSRFProbe |
| - | - | - |
| **Cookie tossing desde subdominio** | Un subdominio controlado (XSS, *takeover*, hosting compartido) escribe `csrfToken=X; Domain=.target.htb` y el atacante envía `X` en la cabecera: coinciden | — |
| <mark style="background: #FF5582A6;">**Comparación ingenua sin binding**</mark> | El backend solo compara los dos valores, sin verificar que el token se generó para **esa sesión** ni que está firmado | `T6` |
| **Atado a una cookie que no es la de sesión** | El token se valida contra `csrfKey` en vez de contra `session`, así que basta fijar ambas al valor del atacante | `T5` |
| **El token en cabecera se puede omitir** | `if (header) validate()` — sin la cabecera, no se valida nada | `T8` |

La primera es la que convierte un *subdomain takeover* de severidad media en un CSRF universal sobre el dominio principal. El atacante no necesita leer nada: escribe la cookie con el valor que él eligió y lo repite en la cabecera.

> [!important]+ Por qué `__Host-` lo cierra y `SameSite` no
> <mark style="background: #8000E1A6;">El *cookie tossing* es una escritura, no una petición cross-site</mark>, así que `SameSite` —que gobierna cuándo se **envía** una cookie— no interviene. Lo que lo corta es el [[01 - Fundamentos y defensas de CSRF#Prefijos de cookie: `__Host-` y `__Secure-`|prefijo `__Host-`]]: el navegador rechaza cualquier `Set-Cookie` con ese nombre que lleve atributo `Domain`, y sin `Domain` un subdominio no puede escribir en el padre. Si auditas una aplicación con *double-submit* y la cookie del token no lleva el prefijo, eso es un hallazgo por sí solo, aunque no tengas todavía el subdominio.

La versión correcta del patrón es el **double-submit firmado**: el valor de la cookie es `HMAC(secreto_servidor, session_id)` en lugar de un aleatorio suelto, de modo que el backend puede verificar que el token pertenece a esa sesión sin guardar estado. Un token inventado por el atacante no supera la verificación de la firma aunque lo ponga en los dos sitios.

```text
# Lo que hay que probar, en orden
1. Cambiar cookie y cabecera al MISMO valor inventado  → si pasa: T6, sin binding
2. Omitir la cabecera dejando la cookie                → si pasa: T8
3. Intercambiar tokens entre dos sesiones propias      → si pasa: T4, no atado a sesión
4. Mirar si la cookie del token lleva prefijo __Host-  → si no: cookie tossing viable
```

El paso 1 es el decisivo y cuesta una petición: <mark style="background: #FFB86CA6;">si el backend acepta `csrfToken=AAAA` + `X-CSRF-Token: AAAA`, el patrón entero es decorativo</mark>.

# CSRF con cuerpo JSON

Muchas APIs modernas esperan el cuerpo del `POST` en formato JSON. Esto **parece** proteger contra CSRF, porque un formulario HTML no puede enviar `Content-Type: application/json` de forma nativa. Hay dos formas de saltárselo.

## Vía CORS

Si la aplicación tiene una [[03 - CORS Misconfigurations|CORS misconfiguration]] que permite especificar el `Content-Type`, basta enviar el JSON desde JavaScript con la cabecera correcta. Requiere la misconfig adicional, pero entonces es trivial.

## Vía `enctype=text/plain`

Sin CORS, el truco está en que un formulario HTML **sí** puede fijar tres `Content-Type` con el atributo `enctype`: `application/x-www-form-urlencoded`, `multipart/form-data` y `text/plain`. <mark style="background: #8000E1A6;">Si la aplicación no valida el `Content-Type` y solo mira si el cuerpo es JSON válido, podemos forjar JSON con un formulario `text/plain`</mark>:

```html
<form method="POST" action="https://vulnerablesite.htb/profile.php" enctype="text/plain">
  <input type="hidden" name='{"promote": "htb-stdnt", "dummykey' value='": "dummyvalue"}' />
</form>
<script>document.forms[0].submit();</script>
```

Esto produce el siguiente cuerpo, que es JSON válido:

```http
POST /profile.php HTTP/1.1
Content-Type: text/plain

{"promote": "htb-stdnt", "dummykey=": "dummyvalue"}
```

> [!important]+ El truco de la dummy key
> Un formulario `text/plain` inserta un `=` entre el `name` y el `value` de cada campo. Si metiéramos todo el JSON en `name`, ese `=` aparecería en mitad de nuestra estructura y la rompería. La solución es partir el JSON entre `name` y `value` de modo que el `=` caiga dentro de una **clave basura** (`dummykey=`) que el backend ignora, dejando intactos los datos reales (`promote`). Es la pieza que hace explotable un endpoint JSON que solo se fía de la sintaxis del cuerpo.

> [!warning]+ Cuándo NO funciona
> Si la aplicación valida estrictamente `Content-Type: application/json` y rechaza cualquier otro, este vector muere — el formulario no puede producir esa cabecera. La validación del `Content-Type` es, de hecho, la mitigación correcta contra el CSRF en JSON.

Con esto se cierra el CSRF canónico. Quedan tres clases que no encajan en este molde: forzar un login ajeno, revivir el `POST` desde un `GET`, y el CSPT2CSRF que atraviesa todas las defensas — [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — CSRF tokens y validación](https://portswigger.net/web-security/csrf)
> - [PayloadsAllTheThings — CSRF (JSON, text/plain)](https://github.com/swisskyrepo/PayloadsAllTheThings/blob/master/CSRF%20Injection/README.md)
> - [OWASP — CSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html) (double-submit ingenuo vs firmado con HMAC)
> - Identificadores `T4`/`T5`/`T6`/`T8` de [XSRFProbe v3.0.0](https://github.com/0xInfection/XSRFProbe), consultados el 2026-12-17
