---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
  - Tipo/Playbook
Descripción: "El procedimiento por flujos: enumerar antes de forzar, los canales laterales cuando el mensaje es genérico, y las cinco vías de bypass que no adivinan nada"
Fecha de actualización: 2026-12-29
Nota previa: "[[13 - Arsenal de herramientas para autenticación]]"
Nota siguiente:
Area: "[[Authentication.base|Authentication]]"
---

Esta nota encadena el sub-tema por **flujos**, que es como se audita la autenticación: login, registro, reset, 2FA, sesión y perímetro. Tres reglas que ordenan el trabajo:

1. <mark style="background: #ADCCFFA6;">**Enumerar antes de forzar.**</mark> Con un usuario válido confirmado, el login depende solo de la contraseña. Sin él, cada intento fallido no te dice si falló el usuario o la clave, y gastas el presupuesto de bloqueo a ciegas.
2. **Lo obvio primero.** Credenciales por defecto antes que cualquier fuerza bruta: muchísimas aplicaciones y dispositivos se instalan con ellas y nadie las cambia.
3. **Las vías que no adivinan nada valen más.** <mark style="background: #FF5582A6;">Acceso directo, modificación de parámetros y confusión de ruta en el perímetro rompen la autenticación sin un solo intento fallido</mark> — y por tanto sin tocar el rate limit ni el log de fallos.

# El flujo

```mermaid
flowchart TD
    A["0 · Credenciales por defecto"] --> B["1 · Enumerar usuarios<br/>mensaje · timing · longitud · IdP"]
    B --> C{"¿Hay usuario válido?"}
    C -->|"No"| D["Las vías que no adivinan:<br/>acceso directo · parámetros · ruta"]
    C -->|"Sí"| E["2 · ¿Qué protege el login?"]
    E -->|"rate limit por cabecera"| F["Bypass de cabecera"]
    E -->|"CAPTCHA"| G["¿Se valida server-side?<br/>¿Se invalida el token?"]
    E -->|"lockout real"| H["Spraying, no fuerza bruta"]
    F --> I["3 · Fuerza bruta / spraying"]
    G --> I
    H --> I
    I --> J{"¿Entras?"}
    J -->|"No"| K["4 · Otros flujos:<br/>reset · 2FA · sesión"]
    J -->|"Sí, pero hay 2FA"| L["Bypass de 2FA:<br/>forced browsing · brute OTP · fatiga"]
    D --> M["5 · Sesión: entropía,<br/>fixation, flags, timeout"]
    K --> M
    L --> M
    M --> R["6 · Reporte"]
    style D fill:#ffb86c
    style L fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## Enumeración: los tres flujos que la filtran

| Flujo | Cómo se delata |
| - | - |
| **Login** | *"Usuario desconocido"* frente a *"Contraseña incorrecta"* |
| **Registro** | *"Ese usuario/email ya existe"* |
| **Password reset** | *"Te hemos enviado un correo"* frente a *"No existe esa cuenta"* |

## Cuando el mensaje es genérico

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| Mismo texto, distinto `Content-Length` | la respuesta se construye distinto | enumeración por **longitud** |
| Mismo texto, distinto código o un `Set-Cookie` de más | ídem | enumeración por **código o redirección** |
| El `429` o el bloqueo **solo** salta con usuarios válidos | <mark style="background: #FF5582A6;">el control de seguridad es el oráculo</mark> | rate limit selectivo: cuenta los bloqueos, no las respuestas |
| Diferencia de tiempo estable entre válido e inválido | la app hashea solo si el usuario existe | timing, medido en serie y con estadística, no a ojo |
| Login en dos pasos que pide la contraseña **solo** tras validar el correo | el diseño enumera por construcción | regálatelo: es gratis |
| `POST /common/GetCredentialType` devuelve `IfExistsResult: 0` | <mark style="background: #FFB86CA6;">Entra ID: la cuenta existe</mark> | enumeración contra el IdP, no contra la app |
| `POST /api/v1/authn` con `errorCode`/`status` distintos | Okta diferencia conocido de desconocido | ídem |
| `accounts:createAuthUri` devuelve `registered: true` | Firebase, y además lista los proveedores | ídem |

## Lo que dicen las protecciones

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| El `429` desaparece al cambiar `X-Forwarded-For` | rate limiting **confiado en cabeceras** | [[05 - Bypass de protecciones anti-fuerza-bruta\|05]] |
| El CAPTCHA se valida en JS pero el endpoint acepta sin él | <mark style="background: #FF5582A6;">CAPTCHA solo en cliente</mark> | envíalo directo y ya |
| El mismo token de CAPTCHA se acepta dos veces | no se invalida | se resuelve una vez y se reenvía siempre |
| El bloqueo cuenta por usuario y no por IP | lockout real | **spraying**: una contraseña contra muchos usuarios, no al revés |
| Tras autenticar, el token de sesión no cambia | *session fixation* | [[10 - Ataques a tokens de sesión\|10]] |
| El token de reset es un UUIDv1 o huele a PRNG no criptográfico | espacio predecible | [[03 - Fuerza bruta de tokens de reset\|03]] |
| El enlace de reset llega con tu `Host` inyectado | *host header poisoning* | ATO sin adivinar nada → [[07 - Reset de contraseña vulnerable\|07]] |
| Quien autentica y quien sirve interpretan la ruta distinto | confusión de ruta en el perímetro | [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|11]] |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Mide primero con un usuario que **sabes** que existe y uno que **sabes** que no</mark> —el tuyo propio y una cadena aleatoria—. Esa pareja es la que calibra mensaje, longitud, código y tiempo. Sin ella, una diferencia de 40 ms es ruido de red y un `Content-Length` distinto es un banner rotatorio. Y para el timing: muestras repetidas y estadística, nunca una observación suelta.

# 0 · Antes de nada: la política de bloqueo

> [!danger]+ Esto se mira **antes** de pulverizar, no después del primer lockout
> Cuántos intentos, en qué ventana, si cuenta por usuario o por IP, y si el programa o el alcance autorizan fuerza bruta. <mark style="background: #FF5582A6;">Bloquear cuentas de producción es la forma más rápida de que un engagement acabe en una llamada incómoda</mark>. Y si hay IdP corporativo detrás, el bloqueo lo decide él, no la app.

# 1-3 · Por flujo, qué se prueba

| Flujo | Qué probar |
| - | - |
| **Login** | [[01 - Enumeración de usuarios\|enumeración]] (mensaje, timing, longitud), [[02 - Fuerza bruta de contraseñas en el login\|fuerza bruta y spraying]], [[06 - Credenciales por defecto\|credenciales por defecto]] |
| **Protección** | [[05 - Bypass de protecciones anti-fuerza-bruta\|rate limit por cabecera, CAPTCHA roto]] |
| **Reset** | [[03 - Fuerza bruta de tokens de reset\|token débil o predecible]], [[07 - Reset de contraseña vulnerable\|host header, fuga por Referer, manipulación del usuario]] |
| **2FA** | [[04 - Fuerza bruta de códigos 2FA y MFA\|brute force de OTP, forced browsing, MFA fatigue]] |
| **Bypass** | [[08 - Bypass de autenticación - acceso directo\|acceso directo]], [[09 - Bypass de autenticación - modificación de parámetros\|modificación de parámetros]] |
| **Sesión** | [[10 - Ataques a tokens de sesión\|entropía, fixation, flags de cookie, timeout]] |
| **Perímetro** | [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|proxies, middleware, confusión de ruta]] |

# 4 · Reporte

El flujo afectado, **la señal exacta** que lo demuestra (el texto literal de los dos mensajes, o los dos `Content-Length`, o la medición de tiempo con su N), el alcance —cuántas cuentas se pueden enumerar, cuántas se pueden tomar— y <mark style="background: #FFB8EBA6;">si bloqueaste alguna cuenta, decirlo con la hora</mark>. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Qué campo de qué log te delata
> El defensor no ve «un ataque»: ve un campo concreto. `resultType` con el código `AADSTS*` en Entra ID · `outcome.result` y `outcome.reason` en el *System Log* de Okta · en Auth0, `type` con códigos cortos (`f` fallo de login, `fu` usuario inválido, `fp` contraseña incorrecta) · en Keycloak, `type = LOGIN_ERROR` con `error = invalid_user_credentials`. Saber esto permite declarar en el informe qué quedó registrado → [[12 - Detección y telemetría en autenticación|12]].

# Criterio de abandono

- Mensaje genérico, longitudes idénticas, códigos idénticos y el timing no discrimina con N suficiente → **no hay enumeración** por el login. Prueba registro y reset, que son flujos distintos y suelen estar peor cuidados.
- Lockout real por usuario, sin bypass por cabecera y con CAPTCHA que se valida server-side y se invalida → la fuerza bruta está cerrada. <mark style="background: #FFB8EBA6;">No es el final del sub-tema</mark>: las vías de bypass no gastan intentos.
- Agotados acceso directo, modificación de parámetros y confusión de ruta → la autorización es coherente entre quien autentica y quien sirve. Documéntalo como control efectivo.
- Entras pero hay 2FA que no cede (OTP con límite, sin forced browsing, sin reutilización de token) → reporta lo que tengas: unas credenciales válidas confirmadas son un hallazgo aunque el MFA aguante.
- El reset es sólido (token criptográfico, invalidado al usar, sin reflejar `Host`) → cierra ese flujo. Mira la **sesión**: fixation y flags de cookie son el hueco más frecuente cuando todo lo demás está bien.
- La autenticación la lleva un IdP corporativo y el alcance no lo incluye → <mark style="background: #FF5582A6;">para</mark>. Enumerar contra Entra ID u Okta es tocar un tercero: confírmalo por escrito antes de seguir.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a la autenticación|00]] · [[01 - Enumeración de usuarios|01 · enumeración]] · [[02 - Fuerza bruta de contraseñas en el login|02]] · [[03 - Fuerza bruta de tokens de reset|03]] · [[04 - Fuerza bruta de códigos 2FA y MFA|04 · 2FA]] · [[05 - Bypass de protecciones anti-fuerza-bruta|05 · protecciones]] · [[06 - Credenciales por defecto|06]] · [[07 - Reset de contraseña vulnerable|07 · reset]] · [[08 - Bypass de autenticación - acceso directo|08]] · [[09 - Bypass de autenticación - modificación de parámetros|09]] · [[10 - Ataques a tokens de sesión|10 · sesión]] · [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|11 · perímetro]] · [[12 - Detección y telemetría en autenticación|12 · telemetría]] · [[13 - Arsenal de herramientas para autenticación|13 · arsenal]].
