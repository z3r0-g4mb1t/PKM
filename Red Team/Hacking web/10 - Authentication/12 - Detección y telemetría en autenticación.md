---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Authentication
  - Tipo/Deteccion
Descripción: "La metodología por flujos y la telemetría real: qué campo de qué log delata cada ataque, qué no deja rastro y cómo se reduce la huella"
Fecha de actualización: 2026-12-17
Nota previa: "[[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta]]"
Nota siguiente: "[[13 - Arsenal de herramientas para autenticación]]"
Area: "[[Authentication.base|Authentication]]"
---

Las notas anteriores son técnicas sueltas. Esta es el **método**: cómo recorrer toda la superficie de autenticación de una app de forma sistemática para no dejarte ningún vector, y qué señales delatan estos ataques desde el lado defensor. Es la guía que sigues con cada login que auditas, alineada con [OWASP WSTG — Authentication Testing](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/04-Authentication_Testing/).

# Mapear la superficie

<mark style="background: #ADCCFFA6;">Antes de atacar, enumera todos los flujos donde se ejerce o se confía la identidad.</mark> Casi nunca es solo `/login`:

- **Login** — formulario principal, ¿y APIs (`/api/login`), endpoint móvil, SSO?
- **Registro** — fuga de usuarios, mass assignment de `role`.
- **Password reset** — el flujo más rico en bugs de lógica.
- **2FA/MFA** — setup, verificación, códigos de backup, "recordar dispositivo".
- **Gestión de sesión** — emisión del token, logout, timeout, "recordarme".
- **Cambio de email/contraseña** estando logueado — re-autenticación, confirmación.

# Checklist de testing

Recórrela por flujo. Cada ítem enlaza con su nota:

| Flujo | Qué probar |
| - | - |
| Login | [[01 - Enumeración de usuarios\|Enum de usuarios]] (mensaje/timing/longitud); [[02 - Fuerza bruta de contraseñas en el login\|fuerza bruta y spraying]]; [[06 - Credenciales por defecto\|credenciales por defecto]] |
| Protección | [[05 - Bypass de protecciones anti-fuerza-bruta\|rate limit por cabecera, CAPTCHA roto]] |
| Reset | [[03 - Fuerza bruta de tokens de reset\|token débil/predecible]]; [[07 - Reset de contraseña vulnerable\|host header, fuga por Referer, manipulación de usuario]] |
| 2FA | [[04 - Fuerza bruta de códigos 2FA y MFA\|brute force de OTP, forced browsing, MFA fatigue]] |
| Bypass | [[08 - Bypass de autenticación - acceso directo\|acceso directo]]; [[09 - Bypass de autenticación - modificación de parámetros\|modificación de parámetros]] |
| Sesión | [[10 - Ataques a tokens de sesión\|entropía del token, fixation, flags de cookie, timeout]] |

<mark style="background: #FF5582A6;">El orden importa</mark>: enumerar usuarios primero acota todo lo demás; probar las protecciones antes de la fuerza bruta evita perder el tiempo (o descubre el bug del bypass de rate limit, que vale por sí solo).

# Análisis del token: la prueba que casi nadie hace

Capturar **varios** tokens y analizarlos es de las acciones de mayor ROI:

- ¿Es decodificable (base64/hex/URL)? → forja directa.
- ¿Qué parte cambia entre capturas? → la entropía real.
- ¿Es incremental o temporal? → predecible.
- `Burp Sequencer` mide la aleatoriedad estadística de cientos de tokens automáticamente — el camino rápido para fundamentar "entropía insuficiente" en un informe.

# Dónde se ve: los puntos de observación

Saber qué deja huella es saber qué ruido evitar, y como Blue Team, dónde mirar. Lo genérico ("muchos 401") no sirve: lo que sirve es el **campo concreto del log concreto**.

## 1 · El proveedor de identidad, no la aplicación

<mark style="background: #FF5582A6;">En cualquier organización con SSO, el log que importa no es el de la aplicación: es el del IdP</mark>, porque ahí convergen todos los intentos de todas las aplicaciones y ahí vive la correlación.

| Plataforma | Dónde | Qué campo |
| - | - | - |
| **Microsoft Entra ID** | *Sign-in logs* (Monitoring & Health) | `resultType` con el código `AADSTS*`, más `ipAddress`, `userAgent`, `conditionalAccessStatus`, `riskLevelDuringSignIn` |
| **Okta** | *System Log* (API `/api/v1/logs`) | `eventType` (`user.session.start`, `user.authentication.auth_via_mfa`), `outcome.result`, `outcome.reason`, `securityContext` |
| **Auth0** | *Logs* | `type` con códigos cortos: `s` login correcto, `f` fallo de login, `fu` email/usuario inválido, `fp` contraseña incorrecta |
| **Keycloak** | *Events* | `type` = `LOGIN_ERROR` con `error` = `invalid_user_credentials` |

> [!warning]+ Dos trampas de los nombres de evento de Okta
> La propia documentación de Okta avisa de ambas, y las dos hacen que un defensor lea mal su log:
>
> - <mark style="background: #FFB8EBA6;">`user.session.start` registra el **intento** de autenticar o establecer sesión</mark>, no que se creara una sesión usable. Contar estos eventos como "sesiones iniciadas" infla la cifra y oculta los fallos.
> - `INVALID_CREDENTIALS` **no significa necesariamente contraseña incorrecta**. Si construyes la detección de fuerza bruta solo sobre esa razón, mezclas casos que no son intentos de contraseña.
>
> Y un matiz de versión: `user.authentication.auth_via_mfa` se emite en los *orgs* Classic **solo** para verificaciones de segundo factor, mientras que en Identity Engine se emite también para el factor primario. La misma consulta cuenta cosas distintas según la generación del tenant.

El código que conviene conocer de memoria es <mark style="background: #FFB86CA6;">**`AADSTS50053`** (*IdsLocked*)</mark>. Conviene ser preciso con lo que la documentación afirma de él, porque es fácil atribuirle de más: Microsoft dice que sus **protecciones por defecto** —las basadas en tráfico de IP y anomalías— bloquean los inicios de sesión maliciosos y devuelven `AADSTS50053` <mark style="background: #FFB8EBA6;">*"regardless of the password validity"*</mark>. Esa frase está referida a esas protecciones, **no** al contador del *smart lockout*; para el contador, la documentación no precisa si una contraseña correcta recibe un trato distinto una vez bloqueada la cuenta.

En la práctica, para quien está probando credenciales, la consecuencia es la misma y son dos caras opuestas:

- Para el defensor, es la señal inequívoca de un ataque de credenciales en curso.
- Para el operador, es la señal de que has cruzado el umbral y <mark style="background: #8000E1A6;">a partir de ahí los resultados dejan de ser interpretables</mark>: no puedes distinguir un acierto de un fallo mientras dure el bloqueo, así que seguir probando solo acumula bloqueos.

Los valores por defecto que determinan ese umbral: **10 intentos fallidos** en tenants de Azure Public (y los operados por 21Vianet), **3** en los de Azure US Government, y una duración inicial de **60 segundos** que *"increases"* si la cuenta se bloquea repetidamente. El detalle que importa al planificar una ventana de prueba es que <mark style="background: #FF5582A6;">Microsoft **no publica** el ritmo al que crece esa duración</mark> —lo dice explícitamente, para no dárselo al atacante—, de modo que no se puede calcular cuándo vuelve a estar limpia la cuenta: hay que medirlo. El resto de códigos `AADSTS` se consultan en la [tabla oficial de códigos de error](https://learn.microsoft.com/entra/identity-platform/reference-error-codes), no de memoria.

Hay un detalle de Auth0 que cierra el círculo con [[01 - Enumeración de usuarios|la enumeración]]: el log distingue `fu` (email/usuario inválido) de `fp` (contraseña incorrecta). <mark style="background: #8000E1A6;">Aunque la aplicación devuelva un mensaje HTTP idéntico en ambos casos, el IdP sí sabe cuál fue</mark> y lo escribe. Para el defensor es una detección de enumeración casi gratuita: **una ráfaga de `fu` desde una misma IP es un barrido de usuarios**, no un ataque de contraseña, y se distingue de un `fp` repetido contra una sola cuenta, que es lo contrario. Para el operador, el matiz inverso: que la respuesta HTTP sea uniforme no significa que el intento no quede clasificado al otro lado.

## 2 · El log de acceso del servidor web

Donde aparecen las técnicas que no llegan a ser un intento de login:

| Señal | Qué la produce |
| - | - |
| `x-middleware-subrequest` en una petición entrante | [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|CVE-2025-29927]] — <mark style="background: #FF5582A6;">cero falsos positivos: esa cabecera nunca viene de fuera</mark> |
| `X_Forwarded_For` con guion bajo | El bypass de normalización de cabecera |
| `..`, `%2e`, `//`, `;` o `%23` en una ruta de API | Confusión de ruta y de fragmento |
| Ráfaga de la misma ruta con decenas de variantes | `nomore403` o equivalente |
| `GET` sobre rutas que solo aceptan `POST` | Forced browsing / verb tampering |
| Peticiones a `/api/login` sin pasar por `/login` | Cliente automatizado, no navegador |

La primera fila es la regla que hay que escribir antes que ninguna otra en un entorno con Next.js: <mark style="background: #8000E1A6;">es una cabecera que ningún cliente legítimo envía</mark>, así que su presencia es un ataque, no una anomalía estadística.

## 3 · El rastro de la aplicación

- **Tasa de fallo por usuario frente a por IP**: distinguen fuerza bruta de *spraying*. Son dos consultas distintas y la mayoría de reglas solo implementa la primera.
- **Tokens de reset emitidos sin que nadie los consuma**: la firma de la [[03 - Fuerza bruta de tokens de reset|enumeración de tokens de reset]].
- **Un `Host` o `X-Forwarded-Host` distinto del canónico en una petición a `/reset`**: [[07 - Reset de contraseña vulnerable|host header poisoning]], y el enlace envenenado queda escrito en la cola de correo.
- **Códigos OTP verificados con más intentos de los permitidos**: delata que el contador no se incrementa, que es a la vez el bug y su propia detección.
- **Sesiones emitidas sin un login previo correlacionado**: fixation o forja de token.

## 4 · Lo que no deja rastro

| Técnica | Por qué es invisible |
| - | - |
| [[01 - Enumeración de usuarios\|Enumeración por timing]] | Son peticiones válidas con credenciales inválidas; nada las distingue salvo el volumen |
| Manipulación de un JWT con `alg:none` | Si el backend lo acepta, el log registra una sesión legítima |
| Robo de sesión con [[13 - Arsenal de herramientas para autenticación\|Evilginx]] | <mark style="background: #FF5582A6;">El login y el MFA son **reales**</mark>: la única señal es el cambio de IP/UA en una sesión ya establecida |
| Bypass de perímetro con éxito | Tras el bypass, la petición al backend es indistinguible de una autorizada |

La última fila explica por qué la defensa de la nota 11 es autorizar también en el backend: <mark style="background: #8000E1A6;">un bypass perimetral exitoso no genera ningún evento de autenticación fallida que alertar</mark>.

# Reducir la huella

Por orden de rentabilidad para un operador contra un entorno monitorizado:

1. **Enumerar antes que probar.** Acotar la lista de usuarios reduce los intentos en uno o dos órdenes de magnitud, y la enumeración es la fase que menos rastro deja.
2. **Conocer el umbral antes de cruzarlo.** Contra Entra ID son 10 intentos; <mark style="background: #FFB86CA6;">un *spraying* de **una** contraseña por usuario y hora no lo toca nunca</mark> y es la técnica estándar por esa razón exacta, no por velocidad.
3. **No seguir después de un `AADSTS50053`.** Los resultados ya no significan nada y cada intento extra prolonga el bloqueo, lo que además es impacto sobre el cliente.
4. **Una IP por objetivo, no una IP para todo.** El *credential stuffing* se detecta por el ratio bajo de éxito desde muchas IPs; lo que no se detecta bien es poco volumen desde una IP coherente.
5. **`User-Agent` y orden de cabeceras consistentes con un navegador real.** Un `python-requests` contra un login es un filtro de una línea para el defensor.
6. **Las siete cabeceras del [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|bypass perimetral]] primero, y a mano.** Son siete peticiones que no disparan ninguna regla de autenticación; `nomore403` con su matriz completa son cientos y sí la disparan.
7. **Nunca tumbar el servicio.** Un lockout masivo de cuentas reales es un incidente de disponibilidad imputable a ti, y en bug bounty, motivo de expulsión del programa.

# Para el lado defensor

```text
# 1 · Alta señal, cero falsos positivos
cabecera x-middleware-subrequest presente en tráfico de entrada
ruta de API contiene ".." o "%2e" o "//" o "%23" tras normalizar
cabecera X_Forwarded_* con guion bajo desde fuera del perímetro
AADSTS50053 (o equivalente de lockout del IdP) sobre cualquier cuenta

# 2 · Alta señal, requiere correlación
Misma contraseña (hash del intento) contra > N usuarios en una ventana   → spraying
Tokens de reset emitidos : consumidos con ratio muy alto                 → enum de tokens
Sesión activa que cambia de ASN o de User-Agent sin reautenticar         → robo de sesión
> N verificaciones de OTP para un mismo código                           → contador roto

# 3 · Requiere línea base
Tasa de fallo por endpoint y por usuario, N desviaciones sobre su media
Peticiones a endpoints de API sin la navegación previa que las precede
```

<mark style="background: #FF5582A6;">La detección de más valor del bloque 2 es la tercera</mark>, porque es la única que ve el robo de sesión vía AiTM — el ataque que ningún MFA basado en códigos detiene. Y la respuesta correcta a ella no es alertar, sino **invalidar la sesión y exigir reautenticación**, que es lo que hace el acceso condicional basado en riesgo.

> [!info]+ Fuentes
> - [OWASP WSTG — Authentication Testing](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/04-Authentication_Testing/) · [Session Management Testing](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/06-Session_Management_Testing/)
> - [OWASP ASVS — V2/V3 (Authentication & Session)](https://owasp.org/www-project-application-security-verification-standard/)
> - [Microsoft Entra — Smart lockout](https://learn.microsoft.com/entra/identity/authentication/howto-password-smart-lockout) (umbral por defecto de 10 intentos, 3 en US Gov, `AADSTS50053` devuelto con independencia de la validez de la contraseña) y la [tabla de códigos `AADSTS`](https://learn.microsoft.com/entra/identity-platform/reference-error-codes)
> - [Okta — System Log API](https://developer.okta.com/docs/reference/api/system-log/) y el [catálogo de Event Types](https://developer.okta.com/docs/reference/api/event-types/), de donde salen los dos avisos sobre `user.session.start` e `INVALID_CREDENTIALS` · [Auth0 — códigos de evento del log](https://auth0.com/docs/deploy-monitor/logs/log-event-type-codes) (la página publicada es un índice de búsqueda; los códigos literales están en [`log-event-type-codes.md`](https://github.com/auth0/docs/blob/master/articles/logs/references/log-event-type-codes.md) del repo de documentación) · [Keycloak — eventos](https://www.keycloak.org/docs/latest/server_admin/#configuring-auditing-to-track-events)
