---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "El MFA debería hacer inútil una contraseña robada"
Fecha de actualización: 2026-12-17
Nota previa: "[[03 - Fuerza bruta de tokens de reset]]"
Nota siguiente: "[[05 - Bypass de protecciones anti-fuerza-bruta]]"
Area: "[[Authentication.base|Authentication]]"
---

El MFA debería hacer inútil una contraseña robada. En la práctica, <mark style="background: #ADCCFFA6;">la implementación del segundo factor falla tanto que es uno de los hallazgos más frecuentes en bug bounty</mark>. Asumiendo credenciales ya obtenidas (`admin:admin` por phishing), el objetivo es saltarse el OTP. Hay muchas más vías que la fuerza bruta.

# Fuerza bruta del OTP

El caso base: un OTP de 4-6 dígitos sin límite de intentos. 4 dígitos son 10.000 combinaciones; 6 son un millón — ambos forzables si nada los frena. El OTP va atado a tu sesión (`PHPSESSID`), así que hay que enviar la cookie:

```shell-session
$ seq -w 0 9999 > tokens.txt
$ ffuf -w tokens.txt -u http://target.htb/2fa.php -X POST \
    -H "Content-Type: application/x-www-form-urlencoded" \
    -b "PHPSESSID=fpfcm5b8dh1ibfa7idg0he7l93" -d "otp=FUZZ" -fr "Invalid 2FA Code"
[Status: 302] FUZZ: 6513
```

> [!warning]+ Cuidado con los falsos positivos
> En el lab de HTB, tras el OTP correcto la sesión queda autenticada y **todas** las peticiones posteriores devuelven `302`. El primer acierto (`6513`) es el real; el resto son la sesión ya validada redirigiendo. Verifica siempre el primer hit, no el último.

<mark style="background: #FFB86CA6;">La ausencia de rate limiting en el OTP es el fallo #1 del 2FA.</mark> Si lo hay, se evade con las técnicas de [[05 - Bypass de protecciones anti-fuerza-bruta|rate limiting]]: rotación de IP con fireprox, race conditions con Turbo Intruder (varios OTP "a la vez" antes de que cuente los fallos).

# La mecánica del TOTP: dónde está el margen real

Antes de forzar nada conviene entender qué acepta el servidor, porque <mark style="background: #ADCCFFA6;">un TOTP no es un código: es una ventana de códigos</mark>. El algoritmo ([RFC 6238](https://www.rfc-editor.org/rfc/rfc6238.txt)) calcula `T = (hora_unix - T0) / X` y deriva el código de `HMAC(secreto, T)`. La RFC **recomienda** `X = 30` segundos "como equilibrio entre seguridad y usabilidad".

Tres parámetros de la implementación determinan cuánto margen tiene el atacante:

| Parámetro | Lo que dice la RFC | Lo que hace la gente |
| - | - | - |
| **Ventana de validación** | *"We RECOMMEND that at most one time step is allowed as the network delay"* — un paso | ±2, ±4 o más, "porque los usuarios se quejan" |
| **Resincronización por deriva** | Límite explícito de pasos fuera de sincronía; el ejemplo de la §6 con dos pasos hacia atrás da **~89 s** de deriva máxima (29 s del paso actual + 60 s de los dos anteriores) y **3 validaciones** por intento | Se acumula con la ventana anterior |
| **Invalidación tras uso** | <mark style="background: #FF5582A6;">*"The verifier **MUST NOT** accept the second attempt of the OTP after the successful validation has been issued for the first OTP"*</mark> | Se olvida con frecuencia |

La tercera fila es la que más se incumple y la que más impacto tiene. <mark style="background: #8000E1A6;">Si el verificador no marca el código como consumido, cualquier OTP capturado —de un log, de un `Referer`, de un hombro— sigue valiendo durante el resto de su ventana</mark>. Es un `MUST NOT` de la RFC, lo que convierte el hallazgo en un incumplimiento de estándar, no en una opinión de auditor: material de informe directo.

## Por qué la fuerza bruta de TOTP casi nunca es el vector

Con seis dígitos y una ventana de ±1 paso hay **3 códigos válidos** de `10^6`, así que la probabilidad por intento es `3/10⁶`. A 10 peticiones por segundo —un ritmo ya agresivo para un endpoint de login— son 300 intentos por ventana de 30 s, es decir `9·10⁻⁴` de éxito por ventana: el esperado son ~1.111 ventanas, <mark style="background: #FFB86CA6;">unas **9,3 horas** de martilleo continuo</mark>. Con una ventana generosa de ±4 pasos (9 códigos válidos) baja a ~3 horas.

> [!important]+ La conclusión operativa
> <mark style="background: #FF5582A6;">El bug explotable casi nunca es el espacio de claves: es que **no haya contador de intentos**</mark>. Contra un TOTP con un límite de 5 intentos por código, los números de arriba son irrelevantes. Contra uno sin límite, lo son igual: 9 horas de tráfico constante contra `/2fa` es ruido que cualquier SOC detecta y que probablemente tumbe el endpoint. Lo que de verdad se explota son los **OTP de 4 dígitos** (10.000 combinaciones), los **códigos de reset por correo o SMS** sin rotación rápida, y la **ausencia de invalidación**, que convierten el problema de probabilístico en determinista.
>
> Por eso las vías del bloque siguiente —rodear el código en vez de adivinarlo— son las que de verdad producen hallazgos.

# Bypass sin adivinar el código

Forzar el OTP es la vía ruidosa. Las elegantes lo **rodean**:

- <mark style="background: #FFB86CA6;">**Forced browsing**</mark>: tras introducir usuario/contraseña pero **antes** del OTP, accede directamente al recurso post-login (`/admin.php`, `/dashboard`). Si la app marca la sesión como "logueada" antes de verificar el 2FA, te saltas el segundo factor por completo. Es exactamente lo que permite el lab de HTB.
- **OTP no invalidado / reutilizable**: si un código usado sigue siendo válido, o si el mismo vale en varias cuentas, no hace falta forzarlo.
- **Manipulación de la respuesta**: si la verificación devuelve `{"2fa_verified": false}` y el cliente decide en base a eso, cambiar `false`→`true` en la respuesta (con Burp) salta el control.
- **Omisión del paso**: parámetros como `2fa=success` o eliminar el paso del flujo multistep si el backend confía en el cliente.
- **Códigos de backup**: el flujo de "no tengo mi dispositivo" suele estar peor protegido — códigos de recuperación cortos o sin rate limit son un objetivo más blando que el OTP principal.

# MFA fatigue (push bombing)

El ataque moderno contra el MFA por **push**: <mark style="background: #FFB86CA6;">con la contraseña ya en mano, el atacante lanza decenas de notificaciones push</mark> hasta que la víctima, harta o confundida, pulsa "Aprobar". <mark style="background: #8000E1A6;">Así cayó Uber en 2022.</mark> No rompe criptografía: explota al humano — y sigue ganando: el *Verizon DBIR 2025* le da ~**3,5×** la tasa de éxito de los bypasses técnicos de MFA. El *number matching* (teclear un número que el atacante ve en pantalla) lo mitiga, pero la única defensa que Microsoft cifra en >99% de bloqueo es el **MFA phishing-resistant (FIDO2/passkeys)**, que ata la autenticación al `origin` y mata AiTM, fatigue y device code a la vez.

# Device code phishing

El vector MFA-bypass dominante de 2025-2026 (campaña **Storm-2372**, 340+ organizaciones M365). Abusa del **OAuth 2.0 Device Authorization Grant** (RFC 8628), pensado para dispositivos sin teclado (TVs, IoT):

1. El atacante inicia un *device code flow* contra el IdP (Microsoft/Google) y obtiene un `user_code` legítimo.
2. Mediante ingeniería social (lure de Teams/correo) consigue que la víctima introduzca ese código en la página **real** `microsoft.com/devicelogin` y apruebe con su MFA.
3. <mark style="background: #FFB86CA6;">El atacante recibe los `access` y `refresh tokens` de la víctima.</mark>

> [!warning]+ Por qué evade todo
> No hay página falsa, no se roban credenciales, el login ocurre en el portal **legítimo** del IdP con el MFA real de la víctima. Por eso esquiva la detección y hasta a un usuario entrenado contra phishing AiTM. <mark style="background: #8000E1A6;">Es la evolución de "robar la sesión" sin montar un proxy</mark>. Defensa: bloquear el device code flow en Conditional Access. Evolución 2025: registrar un dispositivo en Entra con el token para obtener un *Primary Refresh Token* persistente.

> [!important]+ El bypass definitivo: robar la sesión
> Ningún MFA protege si robas la **cookie de sesión ya autenticada**: la presentas y estás dentro sin pasar por ningún factor. Es lo que hacen los kits de phishing tipo *adversary-in-the-middle* (Evilginx) y el [[10 - Ataques a tokens de sesión|robo de tokens de sesión]]. Por eso, en superficies con MFA fuerte, el ataque se desplaza de "romper el factor" a "robar la sesión".

> [!info]+ Fuentes
> - [PortSwigger — 2FA bypass / brute-forcing 2FA codes](https://portswigger.net/web-security/authentication/multi-factor)
> - [CISA — Implementing Number Matching in MFA (anti push-bombing)](https://www.cisa.gov/MFA)
> - [RFC 6238 — TOTP](https://www.rfc-editor.org/rfc/rfc6238.txt): el paso de 30 s (§5.2), la ventana de "at most one time step", el ejemplo de los ~89 s de deriva (§6) y el `MUST NOT` de reutilización son citas literales
> - [Uber 2022 — MFA fatigue breach](https://www.uber.com/newsroom/security-update/)
