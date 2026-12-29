---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - OAuth
Descripción: "El state es el token anti-CSRF del flujo OAuth y falla en tres grados distintos: ausente, predecible o no ligado a la sesión que inició el flujo"
Fecha de actualización: 2026-12-29
Nota previa: "[[08 - Robo de tokens de acceso OAuth]]"
Nota siguiente: "[[10 - Vulnerabilidades adicionales y prevención OAuth]]"
Area: "[[Authentication Avanzado.base|Authentication Avanzado]]"
---

El parámetro [[07 - Introducción a OAuth 2.0|`state`]] es opcional en OAuth pero crítico: es el token anti-[[01 - Fundamentos y defensas de CSRF|CSRF]] del flujo. <mark style="background: #ADCCFFA6;">Si falta, es predecible o no está atado a la sesión que inició el flujo, el OAuth es vulnerable a CSRF</mark>, y el ataque más directo es el **Login CSRF**: forzar a la víctima a iniciar sesión en la cuenta del **atacante**.

La norma que lo exige es [RFC 6749 §10.12](https://datatracker.ietf.org/doc/html/rfc6749#section-10.12), y es una sola frase: *"The binding value used for CSRF protection MUST contain a non-guessable value"*. La palabra que casi todo el mundo ignora al implementarlo es **binding**.

# El ataque: Login CSRF

Cuando no hay `state`, nada ata la autorización al usuario que la inició. El atacante mete a la víctima en su propia sesión:

1. El atacante obtiene un `authorization code` **para su propia cuenta** autenticándose en hubgit:

```http
POST /authorization/signin HTTP/1.1
Host: hubgit.htb

username=attacker&password=attacker&client_id=0e8f12335b0bf225&redirect_uri=%2Fclient%2Fcallback
```

2. Con ese código construye la URL del callback y se la entrega a la víctima (igual que un CSRF normal):

```text
http://hubgit.htb/client/callback?code=Z0FBQUFBQm1...
```

3. La víctima hace clic; su navegador completa el flujo y canjea el código del **atacante** por un access token. <mark style="background: #FFB86CA6;">La víctima queda logueada en la cuenta del atacante sin saberlo.</mark>

El código caduca en 10 minutos según la RFC, así que la entrega tiene que ser razonablemente inmediata — un correo que la víctima abre al día siguiente no sirve.

# Por qué importa un "Login CSRF"

Parece inofensivo —¿qué daño hay en loguear a alguien en *otra* cuenta?— pero el impacto puede ser severo:

- <mark style="background: #FFB86CA6;">**Robo de datos por confusión**</mark>: la víctima, creyendo que es su cuenta, introduce datos sensibles (tarjeta de pago, documentos, mensajes). Todo va a parar a la cuenta del atacante, que luego los lee.
- **Historial y actividad**: búsquedas, ubicaciones, archivos subidos quedan registrados en la cuenta del atacante.
- <mark style="background: #8000E1A6;">**Account linking takeover**</mark>: la variante grave. Si el flujo OAuth **vincula** una cuenta social a una cuenta existente del cliente, un CSRF puede atar la cuenta del **atacante** (en el IdP) a la cuenta de la **víctima** (en el cliente) → el atacante entra a la cuenta de la víctima con su propio login social. Esto es account takeover completo.

> [!important]+ El `linkAccount` es el sink que convierte el CSRF en ATO
> La rama peligrosa es siempre la misma en todas las librerías: el callback recibe una identidad del proveedor, no encuentra ninguna cuenta local asociada, **detecta que hay una sesión activa** y decide vincular esa identidad al usuario de la sesión. <mark style="background: #FF5582A6;">Si la petición del callback la provocó el atacante, el usuario de la sesión es la víctima y la identidad es la del atacante</mark>. Al auditar, el patrón a buscar en el código es exactamente ese: una rama de *"link to current session user"* alcanzable desde el callback. En Langfuse ocurría **aunque `allowDangerousEmailAccountLinking` estuviese desactivado**, porque esa bandera gobierna otra decisión distinta (vincular por email coincidente), no esta.

# Los tres requisitos del `state`

Auditar el `state` como un booleano —«¿está o no está?»— deja fuera dos tercios de los fallos reales. <mark style="background: #ADCCFFA6;">El `state` tiene que cumplir tres cosas a la vez: estar presente, ser impredecible y estar **ligado a la sesión** que inició el flujo</mark>. Cada requisito tiene su propia familia de CVEs recientes.

```mermaid
flowchart TD
    A["¿Hay parámetro state?"] -->|No| F1["1 · Ausente<br/>Login CSRF directo"]
    A -->|Sí| B["¿Tiene entropía por petición?"]
    B -->|No| F2["2 · Predecible<br/>el atacante replica el valor"]
    B -->|Sí| C["¿Se compara contra algo<br/>guardado en LA sesión del navegador?"]
    C -->|No| F3["3 · Sin binding<br/>vale el state de cualquiera"]
    C -->|Sí| OK["Correcto"]
```

## 1 · Presente

El fallo más común no es olvidar el `state`, es **desactivarlo por configuración sin querer**. Langfuse (`CVE-2025-65107`) pasaba la variable de entorno directamente a NextAuth:

```typescript
checks: env.AUTH_CUSTOM_CHECKS   // ← undefined si el operador no la define
```

`AUTH_<PROVIDER>_CHECKS` acepta `nonce`, `none`, `pkce` y `state` separados por comas, y **no tiene valor por defecto**. Al llegar `undefined`, NextAuth no aplicaba sus `checks` por defecto (que sí incluyen `state` y `pkce`): no creaba la cookie de `state` ni añadía el parámetro a la URL de autorización. <mark style="background: #FF5582A6;">Una instancia con SSO configurado y sin esa variable quedaba explotable, sin que nada en la interfaz lo indicara</mark>. El parche es la forma canónica de pasar un opcional sin pisar los defaults:

```typescript
...(env.AUTH_CUSTOM_CHECKS ? { checks: env.AUTH_CUSTOM_CHECKS } : {})
```

> [!warning]+ Errata de NVD en el nombre de la variable
> La descripción de NVD para `CVE-2025-65107` escribe la variable en singular, `AUTH_<PROVIDER>_CHECK`. <mark style="background: #FFB8EBA6;">El nombre real es **plural**: `AUTH_<PROVIDER>_CHECKS`</mark>, tal y como aparece en la documentación de self-hosting de Langfuse (ejemplo oficial: `AUTH_OKTA_CHECKS=pkce,state`) y en el esquema de `web/src/env.mjs`. Verificado el 2026-12-29 contra la documentación del proyecto, que es la fuente que manda aquí. Si copias la variable de NVD a un informe o a un `.env`, no funciona.

La otra variante del requisito 1 es más sutil: **generar el `state` y no compararlo nunca**. `fastapi-sso` (`CVE-2025-14546`, corregido en 0.19.0) lo hacía literalmente — `get_login_url` ponía un valor aleatorio en la URL, y el callback lo leía (`self._state = request.query_params.get("state")`) para no volver a mirarlo. <mark style="background: #8000E1A6;">Un `state` que viaja pero no se verifica es decoración</mark>, y en una auditoría de caja negra se ve igual que uno correcto: hay que probar a enviar un valor inventado y comprobar que el callback lo acepta.

## 2 · Impredecible

`fastapi-users` (`CVE-2025-68481`, corregido en 15.0.2) generaba el `state` como un JWT, lo cual suena robusto hasta que se mira qué lleva dentro: `generate_state_token()` se invocaba **siempre con un diccionario vacío**, así que el token solo contenía una audiencia fija (`fastapi-users:oauth-state`) y una expiración. Sin claim aleatorio, sin cookie de correlación, sin caché en servidor.

El resultado es un `state` que <mark style="background: #FFB86CA6;">verifica correctamente la firma y vale para cualquier cliente durante ~1 hora</mark>. El atacante pide uno a `/authorize`, completa el flujo con su propia cuenta de proveedor, y entrega a la víctima:

```text
https://victima.example/auth/callback?code=<code_atacante>&state=<state_atacante>
```

El parche es el patrón correcto: un `csrf_token = secrets.token_urlsafe(32)` embebido como claim **y** puesto como cookie, comparados en el callback con `secrets.compare_digest` (comparación en tiempo constante). Si falta cualquiera de los dos o no coinciden, HTTP 400.

## 3 · Ligado a la sesión

El requisito que más se incumple, porque el código «parece» correcto: hay un `state` aleatorio, se guarda, y se compara. El problema es **dónde** se guarda.

`Authlib` (`CVE-2025-68158`, versiones 1.0.0 a 1.6.5, corregido en 1.6.6) guardaba el estado en la caché cuando se le suministraba una: `FrameworkIntegration.set_state_data` escribe el blob entero bajo la clave `_state_{app}_{state}`, y `get_state_data` <mark style="background: #FF5582A6;">ignora por completo la sesión del llamante</mark>. La consecuencia es exacta: el `state` se valida contra un almacén **global**, así que cualquier `state` emitido por el servidor es válido en el navegador de cualquiera.

```text
Correcto:   state recibido  ==  state guardado en LA cookie/sesión de ESTE navegador
Vulnerable: state recibido  ∈   {states que el servidor ha emitido alguna vez}
```

La prueba de caja negra que distingue los dos casos en 30 segundos: inicia el flujo en el navegador A, cópiate el `state`, y úsalo para completar el callback desde el navegador B (sesión distinta, sin la cookie de A). <mark style="background: #8000E1A6;">Si el callback lo acepta, no hay binding</mark>, por mucha entropía que tenga el valor.

# El punto ciego: flujos de dispositivo y CLI

Los tres requisitos asumen que el navegador que inicia el flujo es el que lo termina. En un flujo de CLI eso deja de ser cierto, y es donde aparecen los diseños caseros.

El patrón que se repite: la herramienta imprime un enlace en el terminal, el enlace lleva una clave que **genera el cliente**, y el servidor la usa tal cual como `state`:

```text
GET /sso/key/generate?source=mi-cli&key=sk-ATTACKERPOC
      ↓ el servidor arranca el flujo con  state = "<prefijo>:sk-ATTACKERPOC"
GET /sso/callback?...&state=<prefijo>:sk-ATTACKERPOC
      ↓ el handler solo comprueba que el state empiece por el prefijo
      ↓ y cachea la sesión autenticada bajo una clave derivada de  sk-ATTACKERPOC
GET /sso/cli/poll/sk-ATTACKERPOC   →   JWT de la víctima
```

<mark style="background: #FF5582A6;">El atacante elige la clave, convence a la víctima de abrir el primer enlace, y luego hace polling del endpoint que entrega el token</mark>. No hace falta romper nada criptográfico: el `state` nunca fue un secreto del servidor, era un parámetro del atacante.

Las tres mitigaciones que aplican a un flujo cross-device, en orden de solidez:

1. **Código de usuario mostrado en el terminal** que la persona debe teclear en el navegador, como hace la [OAuth 2.0 Device Authorization Grant (RFC 8628)](https://datatracker.ietf.org/doc/html/rfc8628). Es la única que ata de verdad los dos extremos, porque el secreto lo genera el servidor y viaja por un canal que el atacante no controla.
2. **Paso de confirmación explícito** tras el callback (*"¿estás autorizando el acceso de la CLI que se está ejecutando en este equipo?"*).
3. **`prompt=consent`** en la URL de autorización, que fuerza la pantalla de consentimiento aunque la app ya estuviera autorizada. Es el más débil —solo añade un clic— pero quita el carácter silencioso al ataque.

> [!warning]+ Por qué el PoC usa una ventana emergente y no un iframe
> En los write-ups de esta familia verás que la entrega es siempre un `window.open`, nunca un `<iframe>`. No es casualidad: los IdP modernos envían `X-Frame-Options` o `CSP: frame-ancestors 'none'` en la pantalla de autorización, así que el flujo no se puede embeber. <mark style="background: #FFB8EBA6;">Una ventana emergente es una navegación top-level, así que `SameSite=Lax` **sí** manda las cookies</mark> y el flujo se completa. Al diseñar la PoC, cuenta con eso; al defender, recuerda que `frame-ancestors` no cubre este vector.

# Cómo protege el `state`

El `state` es un nonce impredecible que el cliente genera y guarda (normalmente en cookie) al iniciar el flujo, y verifica al recibir el callback. Si el atacante prepara el flujo con su `state`, no coincidirá con el de la cookie de la víctima → **mismatch** y rechazo:

```http
GET /client/callback?code=...&state=1337 HTTP/1.1
→ HTTP/1.1 500  "Invalid state"
```

## Defensa en profundidad, y sus límites

Ninguna de estas sustituye al `state`, pero suben el coste:

| Control | Qué aporta | Por qué no basta |
| - | - | - |
| `CSP: frame-ancestors 'none'` | Impide embeber el flujo | No frena ventanas emergentes ni navegación top-level |
| `SameSite=Lax` (por defecto) | Corta el POST cross-site | Permite GET top-level, que es justo la forma del callback |
| **CHIPS** (`Partitioned`) | Particiona la cookie por sitio incrustador | <mark style="background: #FFB8EBA6;">Es opt-in</mark>: hay que declararlo explícitamente |
| Total Cookie Protection (Firefox) | Particiona cookies en modo estándar | Solo Firefox, y no cubre top-level |

```http
Set-Cookie: __Host-example=34d8g; SameSite=None; Secure; Path=/; Partitioned;
```

El detalle de los prefijos de cookie, el *cookie tossing* y la fijación de sesión está en [[18 - Gestión de sesión y cookies modernas]] — y conviene leerlo junto a esta nota, porque <mark style="background: #8000E1A6;">un XSS que permita fijar cookies convierte un simple login CSRF en captura de credenciales</mark>: la cadena documentada por Snyk Labs usa un XSS en un renderer de diagramas ([[17 - Renderers de contenido - Markdown, matemáticas y diagramas]]) para poner la cookie del atacante **solo en las rutas que guardan secretos** (`/api/ai-provider/new`, `/api/mcp-server/new`), de modo que la víctima siga logueada en el resto de la aplicación y no note nada mientras sus claves de API se guardan en la cuenta del atacante.

> [!warning]+ El `state` no cubre el ataque a la pantalla de consentimiento
> <mark style="background: #8000E1A6;">El `state` protege el **callback**, no el **clic de autorización**</mark>. El [[08 - Clickjacking#DoubleClickjacking: el ataque que no usa iframe|DoubleClickjacking]] ataca justo la otra mitad: lleva a la víctima a `/oauth/authorize?client_id=ATACANTE&scope=...` en una ventana real y le roba el segundo clic de un doble clic, así que la autorización se concede de verdad —con un `state` perfectamente válido que genera el propio servidor—. No lo frenan `X-Frame-Options`, `CSP frame-ancestors` ni `SameSite`, porque no hay iframe ni petición cross-site.
>
> Al auditar un servidor de autorización, el `state` es la mitad de la lista: la otra es si la pantalla de consentimiento exige un gesto real (botón deshabilitado hasta `mousemove`/`keydown`) o reautenticación antes de conceder *scopes* sensibles.

# Checklist de auditoría

1. ¿Existe el parámetro `state` en la URL de `/authorize`? Si no, mira si la librería lo desactiva por configuración (variables tipo `CHECKS`, `pkce`, `state`).
2. Envía un `state` inventado al callback. Si lo acepta → no se valida.
3. Mira la entropía: ¿cambia entre dos flujos consecutivos? Un JWT no es garantía de nada si su payload es fijo.
4. **Cruza navegadores**: `state` emitido en el navegador A, callback completado desde el B. Si pasa → no hay binding.
5. ¿La aplicación **vincula** identidades cuando hay sesión activa? Si sí, el login CSRF es account takeover, no una curiosidad.
6. Si hay flujo de CLI o dispositivo: ¿quién genera el identificador que correlaciona ambos extremos, el servidor o el cliente?

> [!info]+ Fuentes
> - [PortSwigger — Flawed CSRF protection in OAuth](https://portswigger.net/web-security/oauth#flawed-csrf-protection) — el laboratorio y el flujo base
> - [RFC 6749 §10.12 — CSRF](https://datatracker.ietf.org/doc/html/rfc6749#section-10.12) · [OAuth Security BCP (RFC 9700)](https://datatracker.ietf.org/doc/html/rfc9700) · [RFC 8628 — Device Authorization Grant](https://datatracker.ietf.org/doc/html/rfc8628)
> - Snyk Labs — [1 Click, Zero Permission: How a Small OAuth Mistake Leads to Total Account Takeover](https://labs.snyk.io/resources/OAuth-mistake-takeover-part-one/) **parte 1** y [parte 2](https://labs.snyk.io/resources/OAuth-mistake-takeover-part-two/) (David Bors, 26-mar-2026) — **la taxonomía de los tres requisitos**, los cuatro casos de librería, el flujo de CLI con `state` elegido por el cliente, la cadena XSS → cookie tossing → captura de claves, y el razonamiento sobre ventana emergente frente a iframe
> - **CVEs verificados contra NVD el 2026-12-29**: [CVE-2025-65107](https://nvd.nist.gov/vuln/detail/CVE-2025-65107) (Langfuse, afecta 2.95.0–2.95.12 y 3.17.0–3.131.0) · [CVE-2025-68158](https://nvd.nist.gov/vuln/detail/CVE-2025-68158) (Authlib 1.0.0–1.6.5; NVD aporta el detalle de `set_state_data`/`get_state_data` que el artículo no da) · [CVE-2025-14546](https://nvd.nist.gov/vuln/detail/CVE-2025-14546) (fastapi-sso < 0.19.0) · [CVE-2025-68481](https://nvd.nist.gov/vuln/detail/CVE-2025-68481) (fastapi-users < 15.0.2)
> - [Langfuse — Authentication and SSO](https://langfuse.com/self-hosting/authentication-and-sso) — fuente que acredita el nombre real de `AUTH_<PROVIDER>_CHECKS` frente a la errata de NVD
