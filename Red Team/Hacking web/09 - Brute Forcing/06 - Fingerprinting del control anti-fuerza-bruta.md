---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Brute-Forcing
Descripción: "Antes de lanzar la wordlist: identificar qué control protege el login (lockout, rate limit, CAPTCHA, shadow-throttle) para no quemar la cuenta ni sacar un falso negativo"
Fecha de actualización: 2026-12-10
Nota previa: "[[05 - ffuf y Burp Intruder para login]]"
Nota siguiente: "[[07 - Defensas anti-fuerza-bruta]]"
Area: "[[Brute Forcing.base|Brute Forcing]]"
---
Lanzar una wordlist sin saber qué protege el login es el error de novato que arruina engagements: bloqueas la cuenta objetivo, disparas la alerta del SOC, o concluyes "no es vulnerable" cuando en realidad un *shadow throttle* silencioso estaba descartando tus intentos. <mark style="background: #ADCCFFA6;">Antes de atacar hay que **caracterizar el control**: unos pocos intentos controlados que revelan qué defensa hay y cómo se comporta.</mark> Esta fase de reconocimiento decide la estrategia (spraying vs diccionario) y a menudo encuentra el bug por sí sola.

# Los cuatro controles y cómo se distinguen

Cada control deja una firma distinta en la respuesta. La prueba es deliberada: con una **cuenta de prueba propia** (nunca la víctima), enviar intentos fallidos contados y observar cuándo y cómo cambia la respuesta.

| Control | Cómo se manifiesta | Qué protege |
| - | - | - |
| `Account lockout` | Tras N fallos, la cuenta se bloquea aunque la contraseña sea correcta | La **cuenta** |
| `Rate limiting` | Tras N peticiones, `429` o espera forzada; se recupera con el tiempo | El **origen** (IP/sesión) |
| `CAPTCHA` | Aparece un reto tras X fallos, o desde el primero | El **flujo** |
| `Shadow throttle` | Nada visible cambia, pero las respuestas se ralentizan o los intentos dejan de contar | Oculto, el más traicionero |

# Protocolo de caracterización

```mermaid
flowchart TD
    A[Cuenta de prueba propia] --> B[Enviar 1 fallo: medir status, tamaño, tiempo, cabeceras]
    B --> C[Enviar fallos contados: 3, 5, 10...]
    C --> D{¿Qué cambió y cuándo?}
    D -- Cuenta bloqueada --> E[LOCKOUT -> spraying]
    D -- 429 / Retry-After --> F[RATE LIMIT -> rotar IP/header]
    D -- Aparece reto --> G[CAPTCHA -> ver reutilización de token]
    D -- Nada, pero más lento --> H[SHADOW THROTTLE -> bajar ritmo, medir con cuidado]
    D -- Nada en absoluto --> I[Sin protección -> atacar, pero verificar]
```

Los **cuatro ejes a medir** en cada respuesta: código de estado, tamaño del cuerpo, tiempo de respuesta y cabeceras (`Retry-After`, `X-RateLimit-Remaining`, `Set-Cookie`). <mark style="background: #8000E1A6;">El cambio de cualquiera de ellos, y el intento exacto en que ocurre, identifica el control</mark>.

# Pistas antes de tocar nada

Parte del fingerprint es pasivo. Antes de enviar fallos:

- **Cabeceras de la respuesta normal**: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `RateLimit-Policy` anuncian el límite exacto. Muchas APIs lo exponen.
- **El WAF/CDN**: la cabecera `Server`, `CF-RAY` (Cloudflare), `X-Akamai-*` dicen qué motor de detección hay delante.
- **El mensaje de error**: ¿distingue "usuario no existe" de "contraseña incorrecta"? Eso es [[01 - Enumeración de usuarios|enumeración de usuarios]] gratis, y define si atacas usuarios conocidos o tienes que enumerarlos primero.
- **Documentación / JS del front**: el umbral de lockout y la lógica de CAPTCHA a veces están en el bundle JavaScript o en la doc de la API.

# De la firma a la estrategia

El control detectado dicta el ataque, no al revés:

- <mark style="background: #FFB86CA6;">`Account lockout` → password spraying</mark>: pocas contraseñas contra muchos usuarios, repartidas en el tiempo, para que ninguna cuenta llegue al umbral. Atacar un solo usuario con diccionario lo bloquea en segundos.
- `Rate limiting por IP` → rotación de IP (`fireprox`/proxies) o spoofing de cabecera `X-Forwarded-For`; el diccionario dirigido vuelve a ser viable.
- `CAPTCHA` → comprobar si el token es reutilizable o si el endpoint lo valida server-side; si no, buscar un endpoint alternativo sin CAPTCHA.
- `Shadow throttle` → bajar el ritmo por debajo del umbral y medir con una credencial válida intercalada para confirmar que los intentos siguen contando.
- `Sin protección` → es, en sí mismo, un hallazgo reportable (ausencia de rate limiting en autenticación); atacar, pero verificar los aciertos a mano.

> [!warning]+ Nunca caracterices contra la cuenta objetivo
> Todo el fingerprint se hace con una **cuenta de prueba que controlas** o con usuarios de usar y tirar. Si pruebas el umbral de lockout contra la cuenta del admin, la bloqueas —denegación de servicio sobre el objetivo— y avisas al defensor de que alguien la está atacando. Caracteriza con lo tuyo, ataca con lo ajeno.

> [!info]+ Un endpoint distinto, otro control
> El mismo login puede tener protección desigual según la ruta: `/login` (web) protegido, `/api/v1/login` o el endpoint móvil sin rate limiting. Repite el fingerprint en **cada** variante del endpoint de autenticación antes de dar un control por universal — es una de las [[07 - Defensas anti-fuerza-bruta|vías de evasión]] más productivas.

Con el control identificado, las técnicas para saltárselo están en [[07 - Defensas anti-fuerza-bruta]].

> [!info]+ Fuentes
> - [PortSwigger — Vulnerabilities in password-based login](https://portswigger.net/web-security/authentication/password-based) (comportamiento de lockout y rate limit)
> - [OWASP WSTG — Testing for Weak Lock Out Mechanism](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/04-Authentication_Testing/03-Testing_for_Weak_Lock_Out_Mechanism)
> - [IETF — RateLimit header fields for HTTP](https://datatracker.ietf.org/doc/draft-ietf-httpapi-ratelimit-headers/)
