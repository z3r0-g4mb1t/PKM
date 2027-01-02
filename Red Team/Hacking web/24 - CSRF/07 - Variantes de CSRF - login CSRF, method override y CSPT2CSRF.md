---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - CSRF
Descripción: "Tres clases que no encajan en el molde clásico: forzar un login ajeno, revivir un POST desde un GET con method override, y el CSPT2CSRF que atraviesa todas las defensas"
Fecha de actualización: 2026-12-17
Nota previa: "[[06 - Tokens CSRF débiles y CSRF con JSON]]"
Nota siguiente: "[[08 - Clickjacking]]"
Area: "[[CSRF.base|CSRF]]"
---

Las notas anteriores cubren el CSRF canónico: forzar una acción en la cuenta **de la víctima**. Hay tres clases que rompen ese molde y que se pasan por alto sistemáticamente en los tests — una invierte quién es la víctima, otra resucita el `POST` desde un `GET`, y la tercera atraviesa todas las defensas de la [[01 - Fundamentos y defensas de CSRF|nota 01]] sin excepción.

# Login CSRF: el ataque al revés

<mark style="background: #ADCCFFA6;">En un login CSRF el atacante no fuerza una acción en la cuenta de la víctima: fuerza a la víctima a iniciar sesión **en la cuenta del atacante**</mark>. El payload es un formulario de login autoenviado con credenciales que el atacante controla.

```html
<form action="https://target.htb/login" method="POST" id="f">
  <input name="username" value="attacker">
  <input name="password" value="Attacker123!">
</form>
<script>document.getElementById('f').submit()</script>
```

La pregunta obvia es por qué eso es un bug si la víctima acaba en una cuenta que no es suya. El impacto está en **lo que la víctima hace después sin darse cuenta**:

| Escenario | Qué consigue el atacante |
| - | - |
| La víctima añade una tarjeta de pago | <mark style="background: #FFB86CA6;">Método de pago de la víctima en la cuenta del atacante</mark> |
| La víctima sube documentos o escribe notas | Datos de la víctima en una cuenta que el atacante lee |
| El servicio registra el historial (búsquedas, ubicaciones, media) | Historial de la víctima bajo control del atacante |
| La víctima vincula su cuenta de Google/GitHub al perfil | <mark style="background: #FF5582A6;">Toma de control permanente: el atacante entra con ese SSO a los datos de la víctima</mark> |
| La aplicación es un servicio de almacenamiento | Todo lo que suba la víctima acaba en el *drive* del atacante |

La última fila es la que convierte un login CSRF de *low* a *high* en un programa serio: si la aplicación permite vincular un proveedor de identidad desde el perfil, la cadena login-CSRF → la víctima vincula su Google → el atacante entra con ese Google es una **toma de control de cuenta completa**.

> [!warning]+ Por qué se cuela en los tests
> <mark style="background: #8000E1A6;">Muchas aplicaciones excluyen el endpoint de login de la protección CSRF a propósito</mark>, con el razonamiento de que "aún no hay sesión que proteger". Es la justificación de la [[01 - Fundamentos y defensas de CSRF#La ventana "Lax+POST" de Chrome — con el matiz que lo cambia todo|propia excepción Lax+POST de Chrome]]. El resultado es que el login es, con frecuencia, el **único** endpoint de la aplicación sin token — y por tanto el único CSRF que queda vivo.
>
> La defensa correcta es un token *pre-sesión*: generar un token anónimo al servir el formulario de login, guardarlo en una cookie de sesión temporal y validarlo al recibir el `POST`.

Un indicio rápido en una auditoría: si el formulario de login no trae campo oculto de token y el resto de formularios sí, hay login CSRF casi seguro. Y conviene comprobar también el **logout CSRF** (molesto más que grave) y el `POST /password/reset` que inicia el flujo de recuperación.

# Method override: revivir el `POST` desde un `GET`

Muchos frameworks aceptan que una petición declare un método distinto del que usa de verdad. Nació para que los formularios HTML —que solo saben `GET` y `POST`— pudieran hacer `PUT` y `DELETE`, y se convirtió en un bypass de CSRF de primer orden.

| Mecanismo | Frameworks que lo implementan |
| - | - |
| Parámetro `_method` en el cuerpo | Rails, Laravel, Symfony (`_method`), Express con `method-override` |
| Cabecera `X-HTTP-Method-Override` | Express (`method-override`), muchas APIs y gateways |
| Cabecera `X-HTTP-Method` / `X-Method-Override` | Variantes de la anterior en gateways y en OData |
| Parámetro `_method` en la **query string** | Configuración opcional de `method-override` en Express |

<mark style="background: #FF5582A6;">La variante que importa para CSRF es el `_method` en la query string</mark>, porque convierte un `GET` —navegable, sin preflight, enviable con `SameSite=Lax`— en un `DELETE` o un `PUT`:

```html
<!-- Un GET que el backend procesa como DELETE -->
<img src="https://target.htb/api/account?_method=DELETE">

<!-- Sin la query string: un POST de formulario que llega como PUT -->
<form action="https://target.htb/api/profile" method="POST">
  <input name="_method" value="PUT">
  <input name="email" value="attacker@evil.htb">
</form>
<script>document.forms[0].submit()</script>
```

Esto rompe dos defensas a la vez:

1. **`SameSite=Lax`**: la cookie viaja en navegaciones top-level con método "seguro". Con `_method` en la query, el navegador ve un `GET` y envía la cookie; el backend ejecuta un `DELETE`.
2. **Reglas de WAF o de routing por método**: una regla que exige token "solo en `POST`/`PUT`/`DELETE`" no se dispara, porque el método real de la petición HTTP es `GET`.

En Express, el riesgo depende literalmente de cómo se registre el middleware:

```javascript
// Peligroso: acepta el override desde la query string, navegable con <img>
app.use(methodOverride('_method'));

// Más contenido: solo por cabecera, que un formulario HTML no puede fijar
app.use(methodOverride('X-HTTP-Method-Override'));
```

<mark style="background: #FFB8EBA6;">La variante por **cabecera** es mucho menos explotable</mark>: un formulario HTML no puede añadir cabeceras, y hacerlo desde `fetch` convierte la petición en no-simple, lo que dispara un **preflight** `OPTIONS` que CORS bloquea. Por eso la prueba a hacer es siempre la de la query string primero.

La comprobación en Repeater, en dos peticiones:

```http
GET /api/account?_method=DELETE HTTP/1.1
Host: target.htb
Cookie: session=...
```

Si responde `200`/`204` en vez de `405 Method Not Allowed`, el override está activo. Compáralo con `GET /api/account` a secas: si uno borra y el otro lee, tienes el hallazgo.

# CSPT2CSRF: la petición la emite la propia aplicación

La clase más interesante y la única ante la que **ninguna** defensa de la nota 01 sirve. La describió Maxence Schmitt (Doyensec) en julio de 2024.

<mark style="background: #ADCCFFA6;">El [[14 - Client-Side Path Traversal (CSPT)|Client-Side Path Traversal]] ocurre cuando el front-end construye la ruta de sus llamadas a la API concatenando datos que el atacante controla</mark>. Inyectando `../` se reencamina la petición a un endpoint distinto del previsto:

```javascript
// El front-end construye la URL con un identificador que viene de la URL o de la API
const id = new URLSearchParams(location.search).get('id');
await fetch(`/api/v1/runs/${id}/telemetry`, { method: 'POST', body: '{}' });
```

Con `?id=../../../../api/v1/account/delete`, la petición que sale del navegador ya no es la prevista. Y aquí está la clave:

> [!important]+ Por qué atraviesa token, `SameSite`, `Origin` y cabeceras personalizadas
> Las cuatro defensas comparten una premisa: que la petición maliciosa **venga de otro sitio**. En CSPT2CSRF no viene de otro sitio. <mark style="background: #FF5582A6;">La emite el propio front-end del objetivo, desde su propio origen, con su propio `fetch`</mark>, así que lleva el token CSRF que la aplicación le pone, su `Origin` es el legítimo, su `Sec-Fetch-Site` es `same-origin` y la cookie `SameSite=Strict` viaja con normalidad. No hay nada que saltarse: la petición es, a todos los efectos, de la aplicación.
>
> *(Este razonamiento es la derivación del mecanismo; el post de Doyensec plantea la pregunta y presenta el modelo fuente/sink, pero no desarrolla esta explicación.)*

## El modelo fuente / sink, en una línea

Doyensec estructura cada CSPT2CSRF como un par **fuente** (dónde entra el dato que se inyecta en la ruta: fragmento, query, parámetro de ruta o dato guardado en base) y **sink** (el endpoint al que acaba llegando la petición reencaminada). <mark style="background: #FFB8EBA6;">El atacante **no** controla el método, las cabeceras ni el cuerpo</mark> — los fija el código del front-end que hace la llamada, así que encontrar el *gadget* consiste en cruzar los endpoints de la API con el método del sink.

> [!info]+ La mecánica completa vive en otra nota
> Source/sink, el gadget y su restricción de método, los tres resultados posibles (CSRF, exfiltración, XSS), cómo inventariar los sinks en el bundle y la defensa están desarrollados en [[14 - Client-Side Path Traversal (CSPT)]], que es la nota de referencia de esta clase. Aquí se queda **lo que es específico de CSRF**: por qué ninguna defensa anti-CSRF aplica, el encadenamiento que lo hace explotable y los casos reales.

## Encadenar dos primitivas: el patrón que lo hace explotable

Cuando el sink útil es un `POST` cuyo `id` no controlas, el patrón de Doyensec es encadenar:

1. **Primitiva GET**: una fuente en la query reencamina un `GET` hacia un endpoint que devuelve **contenido que el atacante controla**. El gadget más común es un **endpoint de subida/descarga de ficheros**: el atacante sube un JSON con el `id` manipulado.
2. **Primitiva POST**: el front-end lee ese JSON, saca el `id` de ahí y lanza la petición de cambio de estado contra el endpoint que el atacante eligió.

<mark style="background: #8000E1A6;">La subida de ficheros deja de ser "solo" un vector de XSS o RCE y pasa a ser el gadget que arma un CSRF contra una aplicación perfectamente protegida</mark>.

## Casos reales verificados

| CVE | Producto | Qué era |
| - | - | - |
| [`CVE-2023-6458`](https://github.com/advisories/GHSA-7664-hcp7-f497) | Mattermost (webapp) | No valida los parámetros de ruta en `/<TEAM_NAME>/channels/<CHANNEL_NAME>` → CSPT. *High*, 2023-12-06 |
| [`CVE-2023-45316`](https://github.com/advisories/GHSA-2pgg-h82p-8cpr) | Mattermost (playbooks) | No valida si se pasa una ruta relativa como `telem_run_id` en `/plugins/playbooks/api/v0/telemetry/run/<telem_run_id>` → **sink `POST`**. *High*, 2023-12-12 |
| [`CVE-2023-5123`](https://github.com/advisories/GHSA-xg2r-m5g9-vr82) | Grafana — plugin JSON datasource | Saneado insuficiente del parámetro de ruta suministrado por el dashboard. *High*, 2024-02-14 |

Doyensec también documentó un CSPT2CSRF **de un clic** en Rocket.Chat. Y el precedente conceptual es anterior: un reporte de Philippe Harewood en Facebook y un *1-click CSRF* en GitLab reportado por Johan Carlsson.

La defensa, en una línea: <mark style="background: #FF5582A6;">validar el identificador **antes** de meterlo en la URL</mark> —que sea un UUID, un entero— o pasarlo por `encodeURIComponent`, que convierte `/` en `%2F` y mata el traversal. Reforzar el anti-CSRF no hace absolutamente nada.

Cuándo toca probar cada una de estas tres clases dentro de un engagement, en el [[12 - Playbook de CSRF y CORS|playbook]].

El ataque hermano, que no falsifica la petición sino el clic que la origina: [[08 - Clickjacking]].

> [!info]+ Fuentes
> - [Doyensec — *Exploiting Client-Side Path Traversal to Perform CSRF: Introducing CSPT2CSRF*](https://blog.doyensec.com/2024/07/02/cspt2csrf.html) (Maxence Schmitt, 02-jul-2024): modelo fuente/sink, el encadenamiento GET→POST y el gadget de subida de ficheros. El post **no** contiene código ni payloads concretos ni asigna CVEs; los ejemplos de código de esta nota son propios. [Whitepaper](https://www.doyensec.com/resources/Doyensec_CSPT2CSRF_Whitepaper.pdf) · [CSPTBurpExtension](https://github.com/doyensec/CSPTBurpExtension)
> - CVEs verificados contra la API de advisories de GitHub el 2026-12-17 (severidad y fecha de publicación de cada GHSA).
> - [OWASP — CSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html) (login CSRF y el token pre-sesión)
> - [`method-override` de Express](https://github.com/expressjs/method-override) (modos por query y por cabecera) · [Rails — `_method`](https://guides.rubyonrails.org/form_helpers.html#how-do-forms-with-patch-put-or-delete-methods-work)
