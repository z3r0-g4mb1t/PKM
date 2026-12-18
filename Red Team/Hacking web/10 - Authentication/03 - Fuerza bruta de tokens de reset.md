---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "Atacar el valor del token de reset: espacio pequeño, UUIDv1, PRNG no criptográfico y derivación de datos conocidos"
Fecha de actualización: 2026-12-17
Nota previa: "[[02 - Fuerza bruta de contraseñas en el login]]"
Nota siguiente: "[[04 - Fuerza bruta de códigos 2FA y MFA]]"
Area: "[[Authentication.base|Authentication]]"
---

El flujo de "olvidé mi contraseña" es a menudo el eslabón más débil de la autenticación: <mark style="background: #ADCCFFA6;">permite cambiar la contraseña **sin conocerla**, apoyándose en un token de un solo uso enviado por email o SMS</mark>. Si ese token es débil, se fuerza o se predice, y el resultado es un account takeover directo. Esta nota ataca el **valor** del token; los fallos de **lógica** del reset (host header, fuga por Referer) van en [[07 - Reset de contraseña vulnerable]].

![Flujo de reset: el usuario solicita el reset, la app genera y envía un token, el usuario lo presenta, la app lo verifica y fuerza una contraseña nueva.](03 - Archivos/Images/Web-Pentesting/Authentication/reset_bf_1.png)

# Identificar un token débil

Crea una cuenta propia, pide el reset y analiza el token que llega. Las señales de debilidad:

- <mark style="background: #FF5582A6;">**Espacio pequeño**</mark>: un token numérico de 4 dígitos son solo 10.000 valores. Forzable en segundos.
- **Predecible**: secuencial, basado en timestamp (`md5(email+time)`), o generado con un PRNG no criptográfico (`rand()`, `mt_rand()`). Si tu token es `7351` y el de otra cuenta pedida un segundo después es `7352`, es secuencial.
- **Sin caducidad / reutilizable**: un token que no expira ni se invalida tras usarse amplía la ventana de ataque.
- **No atado al usuario**: si el token vale para cualquier cuenta y no solo la que lo pidió, basta uno cualquiera.

Un correo típico revela el token en un parámetro GET:

```txt
http://target.htb/reset_password.php?token=7351
```

# Forzar el token

Genera el espacio completo con `seq` (relleno con ceros) y lánzalo con `ffuf`:

```shell-session
$ seq -w 0 9999 > tokens.txt
$ ffuf -w tokens.txt -u "http://target.htb/reset_password.php?token=FUZZ" -fr "token is invalid"
[Status: 200, Size: 2667] FUZZ: 6182
```

> [!important]+ La carrera contra el reloj
> Si el token caduca rápido o solo existe mientras hay un reset activo, el ataque tiene ventana corta. La táctica: <mark style="background: #FFB86CA6;">dispara tú el reset del usuario objetivo</mark> (si conoces su email) para **crear** un token activo, y fuérzalo de inmediato. Para tokens grandes (no de 4 dígitos), la fuerza bruta no escala y el ataque pasa a ser de **predicción**: recoger varios tokens propios, inferir el patrón (timestamp, contador) y calcular el de la víctima.

# Cuando el token es grande: predicción, no fuerza bruta

Un token de 32 caracteres hexadecimales no se fuerza. Pero "largo" no es lo mismo que "impredecible", y <mark style="background: #ADCCFFA6;">la pregunta correcta no es cuántos bits tiene, sino de dónde salieron</mark>. Tres familias de tokens largos y perfectamente predecibles:

## UUID versión 1: el falso seguro

El caso que más veces pasa por bueno. Un `UUID` de 128 bits parece inatacable, pero <mark style="background: #FF5582A6;">la **versión 1** no contiene aleatoriedad: codifica un timestamp de 100 ns, un contador de secuencia y la **dirección MAC** del servidor</mark>. Se reconoce por el primer dígito del tercer grupo:

```text
7d444840-9dc0-11d1-b245-5ffdce74fad2
              ↑
              versión: 1 → timestamp + MAC   ← predecible
                        4 → aleatorio        ← correcto (si el PRNG lo es)
                        7 → timestamp + aleatorio (RFC 9562, 2024)
```

Con un UUIDv1 propio tienes la MAC y el reloj del servidor. El token de la víctima se emitió milisegundos después del tuyo, así que <mark style="background: #8000E1A6;">el espacio a probar deja de ser `2^128` y pasa a ser el número de intervalos de 100 ns de la ventana entre ambas peticiones</mark>: unos pocos millones, generables en local y lanzables con `ffuf`. La táctica es pedir un reset propio inmediatamente antes y otro inmediatamente después del de la víctima, para acotar la ventana por ambos lados.

El `UUIDv7`, estandarizado en la [RFC 9562](https://www.rfc-editor.org/rfc/rfc9562.html) (mayo de 2024), también lleva timestamp —por diseño, para ordenar en base de datos— pero rellena el resto con aleatoriedad criptográfica. Es seguro como identificador; <mark style="background: #FFB8EBA6;">aun así revela **cuándo** se creó el registro</mark>, lo que es una fuga menor pero real en contextos donde el orden de alta importa.

## PRNG no criptográfico

`rand()`, `mt_rand()`, `Math.random()` y `random.random()` no son criptográficos: su salida está determinada por una semilla, y con suficientes salidas consecutivas se recupera el estado interno. El caso clásico es PHP: `mt_rand()` usa Mersenne Twister, y [`php_mt_seed`](https://www.openwall.com/php_mt_seed/) recupera la semilla a partir de unas pocas salidas conocidas, tras lo cual **todas** las salidas pasadas y futuras son calculables.

La señal de que estás ante esto:

```php
// El patrón que delata el bug
$token = md5(uniqid());                    // uniqid() es el timestamp en microsegundos
$token = md5($email . time());             // reproducible si conoces el email
$token = substr(md5(mt_rand()), 0, 20);    // 32 bits de semilla, no 160 de hash
```

<mark style="background: #FFB86CA6;">`md5(uniqid())` es el anti-patrón más frecuente de PHP</mark>: produce 32 caracteres hex que parecen aleatorios, pero la entrada es el tiempo en microsegundos. Conocido el instante aproximado de la petición, el espacio a probar es del orden de un millón de valores — forzable en minutos. Si además se usa `uniqid()` sin el argumento `more_entropy`, la resolución es de microsegundos y el prefijo del `md5` se puede precomputar.

## Token derivado de datos conocidos

El tercer patrón: el token es una función del usuario y nada más. Se detecta pidiendo **dos** resets para la misma cuenta y comparando:

| Observación | Diagnóstico |
| - | - |
| Los dos tokens son **idénticos** | <mark style="background: #FF5582A6;">Función determinista del usuario: si deduces la función, generas el de cualquiera</mark> |
| Difieren solo en los últimos caracteres | Contador o timestamp de baja resolución concatenado |
| Difieren por completo | Hay aleatoriedad; mide su calidad con Burp Sequencer |
| El token decodifica en base64 a algo legible | Identificador y expiración en claro, probablemente sin firma |

La última fila merece una prueba explícita siempre: un `Base64` que decodifica a `{"u":42,"exp":1766000000}` es un token manipulable, no uno que forzar. Y la comprobación gemela —<mark style="background: #8000E1A6;">que el token de **tu** cuenta sirva para cambiar la contraseña de **otra**</mark>— es un fallo de atadura al usuario que convierte cualquier token válido en una llave maestra, y se prueba en dos peticiones.

# Por qué ocurre

El dev asume que el token "es secreto" y descuida su entropía o su rate limiting. <mark style="background: #8000E1A6;">Un token de reset es funcionalmente una contraseña temporal</mark>: debe ser largo (≥128 bits), generado con un CSPRNG, de un solo uso, caducar pronto y estar atado a la cuenta. Cualquier desviación es explotable. La defensa contra el brute force (rate limiting en el endpoint de validación) y su evasión, en [[05 - Bypass de protecciones anti-fuerza-bruta]].

> [!info]+ Fuentes
> - [PortSwigger — Password reset poisoning / broken logic](https://portswigger.net/web-security/authentication/other-mechanisms)
> - [RFC 9562 — UUID](https://www.rfc-editor.org/rfc/rfc9562.html) (mayo 2024): estructura de las versiones 1, 4 y 7 · [`php_mt_seed`](https://www.openwall.com/php_mt_seed/) para la recuperación de semilla de Mersenne Twister
> - [OWASP — Forgot Password Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html)
