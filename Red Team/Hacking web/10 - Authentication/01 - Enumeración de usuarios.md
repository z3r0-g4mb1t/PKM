---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Authentication
Descripción: "Hay enumeración de usuarios cuando la app responde de forma distinta ante un usuario válido y uno inválido"
Fecha de actualización: 2026-12-17
Nota previa: "[[00 - Introducción a la autenticación]]"
Nota siguiente: "[[02 - Fuerza bruta de contraseñas en el login]]"
Area: "[[Authentication.base|Authentication]]"
---

<mark style="background: #ADCCFFA6;">Hay enumeración de usuarios cuando la app responde de forma distinta ante un usuario válido y uno inválido.</mark> Conocer un usuario válido es la mitad del trabajo: convierte un brute force a ciegas en uno dirigido, habilita el [[02 - Fuerza bruta de contraseñas en el login|password spraying]] y permite ataques de OSINT contra esa persona. Por eso es el **primer** paso del flujo de ataque a autenticación.

Los devs lo subestiman ("el usuario no es secreto"), pero si el username es el identificador primario de login —y la gente lo reutiliza en FTP, RDP, SSH—, filtrarlo es un hallazgo real.

# Dónde se filtra: los tres vectores

| Vector | Cómo se delata |
| - | - |
| `Login` | "Usuario desconocido" vs "Contraseña incorrecta" |
| `Registro` | "Ese usuario/email ya existe" |
| `Password reset` | "Te hemos enviado un correo" vs "No existe esa cuenta" |

<mark style="background: #FFB8EBA6;">El reset de contraseña es el vector más olvidado</mark>: aunque el login devuelva un error genérico, el formulario de "olvidé mi contraseña" suele confirmar si el email existe. Probar los tres es obligatorio.

# Vía mensajes de error

El caso de libro: el login distingue "Unknown user" de "Invalid credentials". Se enumera con `ffuf` filtrando la respuesta de usuario inexistente:

```shell-session
$ ffuf -w xato-net-10-million-usernames.txt -u http://target/index.php -X POST \
    -H "Content-Type: application/x-www-form-urlencoded" \
    -d "username=FUZZ&password=invalid" -fr "Unknown user"
[Status: 200, Size: 3271, Words: 754] FUZZ: consuelo
```

`-fr "Unknown user"` oculta los fallos; lo que queda son usuarios válidos. El usuario hallado pasa directo a [[02 - Fuerza bruta de contraseñas en el login|fuerza bruta de contraseña]].

# Vía canales laterales (cuando el mensaje es genérico)

La defensa moderna unifica el mensaje a "Invalid credentials" siempre. Pero la diferencia se cuela por otros canales que el dev no controló:

- <mark style="background: #FFB86CA6;">**Timing**</mark>: si la app solo verifica el hash de la contraseña cuando el usuario existe, un usuario válido tarda **más** (bcrypt es lento a propósito) que uno inválido (que ni llega a comparar). Mides el delta de tiempo y enumeras aunque la respuesta sea idéntica. Es un oráculo silencioso y muy fiable. <mark style="background: #FFB8EBA6;">Para que no lo ahogue el jitter de red, mide **muchas repeticiones** por usuario y compara medianas/percentiles, no medias</mark> — en Burp Intruder por la columna de tiempo de respuesta, o `ffuf -o json` post-procesando el campo `duration`.
- **Longitud / código / redirección**: respuestas de igual texto pero distinto `Content-Length`, distinto status, o un `Set-Cookie`/redirect que solo aparece para uno de los casos.
- **Rate limit selectivo**: si el lockout o el `429` solo se dispara con usuarios válidos, el propio control de seguridad se convierte en el oráculo de enumeración.

> [!warning]+ La protección mal hecha filtra igual
> Una app puede mostrar el mismo error pero **bloquear la cuenta** solo si el usuario existe (PortSwigger: *username enumeration via account lock*). El atacante no necesita el mensaje: el cambio de comportamiento —tiempo, bloqueo, longitud— basta. Por eso la única defensa robusta es que **todos** los caminos (mensaje, tiempo, estado) sean indistinguibles, algo difícil de garantizar.

# El vector de 2026: el proveedor de identidad

Los tres vectores anteriores son los de la app. Pero <mark style="background: #ADCCFFA6;">cuando la organización usa SSO, el oráculo de enumeración no está en la aplicación: está en el IdP</mark>, y el IdP responde igual para **todas** las aplicaciones del tenant. Un solo endpoint enumera la plantilla entera.

| Plataforma | Endpoint | Qué diferencia |
| - | - | - |
| **Entra ID** | `POST /common/GetCredentialType` | <mark style="background: #FF5582A6;">`IfExistsResult`: `0` = la cuenta existe, `1` = no existe</mark> — un campo JSON explícito, sin ambigüedad |
| **Okta** | `POST /api/v1/authn` | El `errorCode` y el `status` difieren entre usuario conocido y desconocido |
| **Firebase** | `accounts:createAuthUri` | Devuelve `registered: true/false` y los proveedores asociados |
| **Genérico OIDC** | La pantalla de login en dos pasos | Si pide la contraseña **solo** después de validar el correo, el paso intermedio es el oráculo |

La última fila es la más extendida y la menos reconocida como fallo: <mark style="background: #8000E1A6;">cualquier login partido en dos pantallas ("introduce tu correo" → "introduce tu contraseña") es un oráculo de enumeración por diseño</mark>, porque la transición entre pantallas solo ocurre si la cuenta existe. Es el patrón de Google, Microsoft y media industria, y se asume como coste aceptable para poder derivar al IdP correcto. En un informe se reporta como *informativo* salvo que se encadene.

```shell-session
# Entra ID: el campo IfExistsResult decide
$ curl -s https://login.microsoftonline.com/common/GetCredentialType \
    -H 'Content-Type: application/json' \
    -d '{"Username":"victima@empresa.com"}' | jq '.IfExistsResult'
0
```

> [!warning]+ Enumerar en un tenant real tiene consecuencias
> Estas peticiones **no** son intentos de login y no incrementan el contador de bloqueo, pero sí quedan registradas, y un barrido de miles de correos contra un tenant es ruidoso y detectable. Microsoft ha ido endureciendo el comportamiento de `GetCredentialType` y existe la opción de *Desktop SSO* que altera la respuesta, así que <mark style="background: #FFB8EBA6;">verifica el comportamiento con una cuenta que controles antes de interpretar resultados masivos</mark>. En bug bounty, la enumeración contra la infraestructura del IdP suele estar **fuera de alcance**: el objetivo es el tenant del cliente, no Microsoft.

## Cómo se mide el timing en serio

El canal lateral de tiempo del bloque anterior merece método, porque hecho mal produce falsos positivos constantes. Lo que funciona:

1. **Muestrear en paralelo, no en serie**: alternar usuario conocido-válido y usuario conocido-inválido en la misma ventana temporal, para que la deriva de carga del servidor afecte a ambos por igual.
2. **≥ 30 repeticiones por candidato** y comparar la **mediana** o el percentil 10, no la media: una sola petición lenta por *garbage collection* desplaza la media y no la mediana.
3. **Buscar un delta coherente con el coste del hash**: bcrypt con `cost=12` tarda del orden de 250–300 ms. <mark style="background: #FFB86CA6;">Un delta de ~250 ms es un oráculo; uno de 15 ms es jitter de red</mark>.
4. **Confirmar con una contraseña absurdamente larga**: si la app hashea solo cuando el usuario existe, enviar una contraseña de 100 KB amplifica el delta — con la precaución de que algunas implementaciones truncan y otras se caen.

# Casos reales: enumeración en CMS

WordPress enumera usuarios por defecto por múltiples vías, útiles en cualquier bug bounty con WP:

```shell-session
$ curl -s "http://wordpress.htb/wp-json/wp/v2/users" | jq '.[].slug'   # REST API
$ curl -s "http://wordpress.htb/?author=1"                              # redirige a /author/<login>
```

La REST API (`/wp-json/wp/v2/users`) lista logins y slugs sin autenticación salvo que se haya endurecido; `?author=N` redirige revelando el `nicename`. Se automatiza con `wpscan --enumerate u`.

<mark style="background: #8000E1A6;">Salida de esta fase: una lista de usuarios confirmados.</mark> Con ella, el ataque deja de ser fuerza bruta a ciegas y pasa a ser dirigido. Generación de variantes de usuario y esquema corporativo, en [[02 - Generación de wordlists|Brute Forcing]].

> [!info]+ Fuentes
> - [PortSwigger — Username enumeration](https://portswigger.net/web-security/authentication/securing#preventing-username-enumeration) · [via response timing](https://portswigger.net/web-security/authentication/password-based)
> - [OWASP WSTG — Testing for Account Enumeration](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/03-Identity_Management_Testing/04-Testing_for_Account_Enumeration_and_Guessable_User_Account)
> - [Microsoft — Entra ID y la enumeración de usuarios](https://learn.microsoft.com/entra/identity/authentication/howto-password-smart-lockout) · [Okta — Authentication API](https://developer.okta.com/docs/reference/api/authn/) · [Firebase — Auth REST API](https://firebase.google.com/docs/reference/rest/auth)
> - [SecLists — Usernames](https://github.com/danielmiessler/SecLists/tree/master/Usernames)
