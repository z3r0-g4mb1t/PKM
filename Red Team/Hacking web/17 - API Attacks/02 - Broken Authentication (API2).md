---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "El espectro completo de API2 más allá del brute force: enumeración de usuarios, ciclo de vida del token, revocación que no revoca y fuga de claves de API"
Fecha de actualización: 2026-12-23
Nota previa: "[[01 - Broken Object Level Authorization (API1)]]"
Nota siguiente: "[[03 - Broken Object Property Level Authorization (API3)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Una API sufre `Broken Authentication` si <mark style="background: #ADCCFFA6;">alguno de sus mecanismos de autenticación puede saltarse, debilitarse o reutilizarse</mark>. La categoría es mucho más amplia de lo que sugiere el laboratorio: ahí se materializa como `CWE-307: Improper Restriction of Excessive Authentication Attempts` (falta de rate-limiting), y la política de contraseñas débil que lo hace explotable es un CWE distinto, `CWE-521 (Weak Password Requirements)`.

# El caso base: política débil + sin rate-limit

Como customer (`htbpentester3@hackthebox.com`), al cambiar la contraseña vía `PATCH /api/v1/customers/current-user` la API rechaza `pass` con un mensaje revelador: *"passwords must be at least six characters long"*. <mark style="background: #FF5582A6;">El mensaje de validación publica la política</mark>: mínimo 6 caracteres y ninguna exigencia de complejidad. `123456` se acepta.

<mark style="background: #8000E1A6;">Si la política es así de laxa para ti, lo es para todos</mark>. Con eso y sin rate-limiting, el ataque es viable.

## El ataque con `ffuf`, bien montado

Primero se captura el mensaje de fallo (`Invalid Credentials`), que es el discriminante. Y como se fuzzean **dos** parámetros, se usan dos wordlists con sus *keywords*:

```shell-session
$ ffuf -w /opt/seclists/Passwords/xato-net-10-million-passwords-10000.txt:PASS \
       -w customerEmails.txt:EMAIL \
       -u http://TARGET/api/v1/authentication/customers/sign-in \
       -X POST -H "Content-Type: application/json" \
       -d '{"Email": "EMAIL", "Password": "PASS"}' \
       -mode clusterbomb -fr "Invalid Credentials" -ac -t 40 -rate 50

[Status: 200, Size: 393] EMAIL: IsabellaRichardson@gmail.com | PASS: qwerasdfzxcv
```

Lo que importa de ese comando, y que la mayoría de las guías omite:

- **`-mode clusterbomb`** (el valor por defecto con varias wordlists) prueba el **producto cartesiano**: 10.000 contraseñas × 3 emails = 30.000 intentos. Si lo que quieres es probar pares concretos (credenciales de una brecha, email↔contraseña ya emparejados), el modo es **`pitchfork`**, que avanza las listas en paralelo. Confundirlos multiplica o divide el trabajo por miles.
- **`-fr "Invalid Credentials"`** filtra por el **cuerpo**, no por el código. En una API el login fallido suele devolver `200` o `401` de forma inconsistente; el texto es estable.
- **`-ac`** autocalibra el filtrado: imprescindible contra APIs que devuelven un JSON de error de tamaño variable.
- **`-rate 50`** y **`-p 0.1-2.0`** (retardo aleatorio) son lo que separa una prueba de una incidencia. Sin límite, `ffuf` con 40 hilos satura un entorno pequeño, y eso es un DoS accidental que no estaba en el alcance.

# Antes del brute force: enumerar usuarios

Un ataque de credenciales sin lista de usuarios válidos es ruido. La enumeración es el paso previo y casi siempre está disponible:

| Vector | Señal |
| - | - |
| Registro | *"email already registered"* frente a éxito |
| Reset de contraseña | Mensaje distinto, o **tiempo** distinto (envía correo solo si existe) |
| Login | `404` vs `401`, mensajes distintos, o <mark style="background: #FFB8EBA6;">diferencia de tiempo porque solo hashea si el usuario existe</mark> |
| Endpoints de perfil público | `/api/v1/users/{email}` devolviendo `200`/`404` |
| Invitaciones | *"this user is already a member"* |

El canal temporal es el que más sobrevive a las mitigaciones: si el backend solo ejecuta `bcrypt` cuando el usuario existe, la diferencia es de decenas de milisegundos y se mide con 20 peticiones. Método y detalle en [[01 - Enumeración de usuarios]].

# El ciclo de vida del token: la revisión que nadie hace

Esto es donde más fallos reales aparecen en un pentest de API, y no requiere fuerza bruta ninguna. Por cada token emitido, seis pruebas:

1. **¿Expira?** Decodifica el `exp`. Un JWT sin `exp`, o con `exp` a un año, es un hallazgo por sí solo.
2. **¿El logout lo invalida?** Haz logout y reutiliza el token. <mark style="background: #FF5582A6;">En la mayoría de las APIs con JWT, no</mark>: el servidor no guarda estado, así que "cerrar sesión" solo borra el token en el cliente.
3. **¿El cambio de contraseña lo invalida?** Este es el que importa: si la víctima cambia la contraseña porque sospecha de un compromiso y tu token sigue valiendo, la medida de respuesta no sirve de nada.
4. **¿El cambio de rol se refleja?** Degrada una cuenta de admin a usuario y reutiliza el token anterior. Si los permisos van en los claims, mantienes el rol viejo hasta que expire.
5. **¿El refresh token rota?** Un refresh que se puede canjear dos veces permite mantener acceso indefinido. La rotación con detección de reutilización es el estándar.
6. **¿Funciona en otro tenant o contexto?** Un token emitido para la organización A aceptado por el endpoint de la organización B.

El tratamiento completo de los ataques al token en sí —firma, confusión de algoritmo, `kid`, `jku`— está en [[01 - Introducción a JWT|JWT]] y las notas que le siguen.

# El resto del espectro de API2

- **Credential stuffing**: reutilizar credenciales de brechas ajenas. Más eficaz que la fuerza bruta pura y, contra una API sin MFA ni detección, prácticamente gratis.
- **Objetivos de baja entropía**: `OTP` de 4-6 dígitos, códigos de reset, preguntas de seguridad. Un OTP de 6 dígitos son 10⁶ intentos — horas sin rate-limit, y menos si el código no se invalida tras el primer fallo ([[04 - Fuerza bruta de códigos 2FA y MFA]]).
- **Tokens de reset predecibles**: generados con `rand()`, con timestamp o secuenciales ([[03 - Fuerza bruta de tokens de reset]]).
- **Bypass de autenticación en el perímetro**: la ruta protegida por un middleware que normaliza distinto que el backend (`/api//v1/admin`, `%2e%2e`, mayúsculas). Ver [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta]] y [[12 - API gateways, BFF y el perímetro de la API]].
- **Endpoints sin autenticación por descuido**: en una API de 60 endpoints, basta uno. Es un hallazgo de inventario tanto como de autenticación ([[09 - Improper Inventory Management (API9)]]).
- **Claves de API filtradas**: en el bundle JS, en un repo, en una app móvil, en una colección de Postman pública. <mark style="background: #FFB86CA6;">Y, a diferencia de una contraseña, una API key no suele tener MFA ni caducidad</mark>.
- **Bloqueo de cuenta como DoS**: si hay lockout tras N fallos, cualquiera bloquea cualquier cuenta a voluntad. Es el reverso del hallazgo anterior, y conviene mencionarlo en el informe cuando recomiendes lockout.

> [!warning]+ El bypass de rate-limit es parte de la prueba, no una excepción
> Encontrar `429` no cierra el caso. Antes de dar por protegido el login hay que probar: rotación de `X-Forwarded-For`/`X-Real-IP`, variantes de la ruta, la versión `v1` frente a la `v2`, el mismo login en un endpoint distinto (móvil, OAuth, `/token`), y el reinicio de la ventana. El repertorio completo, en [[15 - Detección y evasión en APIs]].

# Prevención

- **Rate-limiting** por IP **y por cuenta** en login, reset y verificación de OTP, con *backoff* progresivo en vez de bloqueo duro.
- **Política de contraseñas** moderna: longitud mínima alta (12+), sin reglas de composición absurdas, y **contraste contra corpus de contraseñas filtradas** (la recomendación actual del NIST prioriza longitud y listas de bloqueo sobre complejidad y rotación).
- **MFA** en el flujo, y re-autenticación para operaciones sensibles.
- **Tokens cortos** con refresh rotatorio y una **lista de revocación** (o versión de credencial en el claim) para invalidar en logout y cambio de contraseña.
- **Mensajes de error uniformes** y tiempos de respuesta constantes en login y reset.

Siguiente: [[03 - Broken Object Property Level Authorization (API3)|BOPLA]], donde la API expone o deja modificar propiedades que no debería.

## Fuentes

- OWASP — [API2:2023 Broken Authentication](https://owasp.org/API-Security/editions/2023/en/0xa2-broken-authentication/)
- MITRE — [CWE-307](https://cwe.mitre.org/data/definitions/307.html) · [CWE-521](https://cwe.mitre.org/data/definitions/521.html)
- NIST — [SP 800-63B, Digital Identity Guidelines](https://pages.nist.gov/800-63-3/sp800-63b.html) (longitud y listas de bloqueo frente a reglas de composición)
- Flags verificados contra el `README.md` de [ffuf](https://github.com/ffuf/ffuf) v2.3.0 (2026-09-09) el 2026-12-23: `-mode` (clusterbomb por defecto), `-ac`, `-fr`, `-rate`, `-p`
- [jwt_tool](https://github.com/ticarpi/jwt_tool) · SecLists — [xato-net passwords](https://github.com/danielmiessler/SecLists/tree/master/Passwords)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
