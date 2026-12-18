---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Session-Puzzling
  - Tipo/Deteccion
Descripción: "Cierre del bloque y del módulo. El session puzzling es el único vector de aquí que ningún escáner detecta: es lógica de estado pura"
Fecha de actualización: 2026-12-18
Nota previa: "[[16 - Variables de sesión compartidas - account takeover]]"
Nota siguiente: "[[18 - Web Cache Deception]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Cierre del bloque y del módulo. El session puzzling es el único vector de aquí que <mark style="background: #FF5582A6;">**ningún escáner detecta**</mark>: es lógica de estado pura. Por eso la "detección" es una **metodología manual**, y las herramientas solo ayudan a manipular peticiones.

# Detección: la metodología manual

No hay atajo automático. El proceso, con o sin código fuente:

1. **Inventaría los flujos** que usan sesión: login, registro, reset, cambio de email, 2FA, checkout, KYC.
2. **Mapea cada variable de sesión**: <mark style="background: #ADCCFFA6;">dónde se **escribe** (y con qué protección) y dónde se **lee** para decidir algo</mark> (acceso, fase, identidad).
3. **Busca cruces peligrosos**:
   - Una variable **escrita** con poca validación que se **lee** para autorizar → [[14 - Variables de sesión compartidas - bypass de autenticación|reuse]].
   - Una variable de auth poblada **antes** de verificar → [[15 - Población prematura de sesión|premature population]] (prueba **dropear** el redirect de limpieza).
   - Un **contador de fase** compartido entre dos flujos → [[16 - Variables de sesión compartidas - account takeover|interleaving]] (intercala sus pasos en una misma sesión).
   - Un **valor por defecto** que coincide con una cuenta real (`user_id=0`) → [[12 - Introducción a Session Puzzling|insecure default]].
4. **Cruza flujos**: empieza uno, abandónalo a medias, entra en otro. Observa qué estado queda.

<mark style="background: #FF5582A6;">Es mentalidad de lógica de negocio: razonar sobre la máquina de estados, no lanzar payloads.</mark>

# Herramientas (de manipulación, no de detección)

| Herramienta | Uso |
| - | - |
| **Burp Repeater / Intercept** | Reordenar pasos, **dropear** redirects, reenviar peticiones fuera de secuencia |
| **Burp session handling rules / macros** | Automatizar secuencias multi-paso con cookies distintas |
| **Caido** | Alternativa moderna a Burp para el mismo flujo manual |
| **AuthMatrix / Autorize** | Matrices de acceso: probar qué endpoints acepta cada estado de sesión |
| Dos navegadores / perfiles | Ejecutar dos flujos **concurrentes** con sesiones separadas |

No existe un "session-puzzling-scanner": <mark style="background: #8000E1A6;">el valor lo pone el pentester manipulando el estado</mark> con estas herramientas.

# Prevención (a nivel de código)

**Valores por defecto** — nunca reinicializar a un valor; **destruir** la sesión:

```php
// logout SEGURO
session_start();
session_unset();
session_destroy();     // en vez de $_SESSION['user_id'] = 0;
```

**Reutilización** — una variable, un solo propósito, y un flag de auth **dedicado**:

```php
// login SEGURO: variable separada + flag explícito
if (login($_POST['Username'], $_POST['Password'])) {
    $_SESSION['auth_username'] = $_POST['Username'];
    $_SESSION['is_logged_in']  = true;     // ← el control de acceso comprueba ESTE flag
}
```

**Población prematura** — poblar la sesión **solo tras completar** el proceso:

```php
if (isset($_POST['Submit'])) {
    $_SESSION['login_fail_user'] = $_POST['Username'];   // dato inocuo para el mensaje
    if (login($_POST['Username'], $_POST['Password'])) {
        $_SESSION['auth_username'] = $_POST['Username'];  // ← auth SOLO si login() == true
        $_SESSION['is_logged_in']  = true;
    }
}
```

> [!success] Las tres reglas de oro
> 1. **Unset completo** de las variables al reiniciar, nunca un valor por defecto.
> 2. **Una variable de sesión = un único propósito** (namespacing por flujo: `reset_phase`, `reg_phase`, no una `Phase` global).
> 3. **Poblar solo cuando todos los prerrequisitos** se cumplen y el proceso está **completo**.

> [!info] Dónde encaja en el PKM
> El session puzzling es primo de los [[10 - Ataques a tokens de sesión|ataques a tokens de sesión]] y de los [[00 - Introducción a la autenticación|bypass de autenticación]] del módulo de autenticación: allí se ataca el token o las credenciales; aquí, la **lógica de estado** que los rodea.

> [!important]+ El bloque no acaba aquí
> Con esto cierra el material original de HTB (cache poisoning, host header, session puzzling). Quedan dos notas que el módulo no cubre:
>
> - [[18 - Web Cache Deception]] — el gemelo inverso del cache poisoning: en vez de servir tu contenido a otros, hace que la caché guarde el contenido **privado** de otros y te lo sirva a ti.
> - [[19 - Evasión de defensas de caché]] — qué hacer cuando encuentras una entrada unkeyed reflejada y la respuesta **no se cachea**, que es el caso realista: normalización divergente, *cache key injection* y cachés internas.
>
> Y el vector transversal que comparte terreno con todo esto: <mark style="background: #FF5582A6;">una [[06 - Introducción a HTTP Request Smuggling|desincronización]] convierte cualquiera de estos ataques en trivial</mark>, porque deja de haber una caché o un WAF que convencer.

# La conexión con las race conditions

Un apunte que vale el precio de la nota: <mark style="background: #ADCCFFA6;">session puzzling y [[00 - Fundamentos de Race Conditions (TOCTOU)|race conditions]] son el mismo tipo de bug visto desde dos ángulos</mark>. Ambos explotan que un flujo multi-paso asume un orden y un aislamiento que el servidor no garantiza:

- El **session puzzling** rompe el **orden**: ejecutas los pasos en una secuencia que el desarrollador no previó.
- La **race condition** rompe el **aislamiento**: ejecutas el mismo paso varias veces antes de que el estado se actualice.

Consecuencia operativa: cuando mapees los flujos del paso 1 de la metodología, anota también <mark style="background: #FFB86CA6;">qué pasos son **no idempotentes**</mark> (consumir un token, decrementar un contador, cambiar de fase). Esos son, a la vez, candidatos a puzzling **y** a race. Probar ambos sobre el mismo flujo cuesta poco más que probar uno.

## Referencias

- [OWASP — Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
- [PortSwigger — Business logic vulnerabilities](https://portswigger.net/web-security/logic-flaws)
