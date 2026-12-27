---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Modern-Exploitation
  - IDOR
Descripción: "Primer caso práctico de segundo orden, desde whitebox (tenemos el código)"
Fecha de actualización: 2026-07-15
Nota previa: "[[00 - Introducción a los ataques de segundo orden]]"
Nota siguiente: "[[02 - Second-Order IDOR (blackbox)]]"
Area: "[[Ataques de segundo orden.base|Ataques de segundo orden]]"
---

Primer caso práctico de segundo orden, desde **whitebox** (tenemos el código). Una app de almacenamiento de ficheros donde el [[06 - Introducción a IDOR|IDOR]] directo **no** funciona, pero un fallo en el manejo de la sesión abre un IDOR de segundo orden.

# El IDOR de primer orden falla

Logueados como `htb-stdnt`, al abrir un fichero se pide `/get_data.php?id=2`. Cambiamos a `?id=1` (fichero de otro) y... <mark style="background: #FFB86CA6;">nos desloguea con un error de seguridad</mark>. No es un IDOR clásico. Toca leer el código.

# Code review

`get_data.php` fija la sesión y luego comprueba acceso:

```php
$_SESSION['id'] = $_GET['id'];              // (1) se fija ANTES de comprobar

if(check_access($_SESSION['id'], $_SESSION['user'])){
    header("Location: display_data.php");    // acceso OK
    exit;
} else {
    header("Location: error.php");           // acceso denegado
    exit;
}
```

`display_data.php` recupera el fichero según **la sesión**:

```php
$data = fetch_data($_SESSION['id']);         // usa $_SESSION['id']
```

Y `error.php` es quien **limpia** la sesión:

```php
session_unset();                             // solo aquí se borra $_SESSION['id']
```

<mark style="background: #FF5582A6;">El fallo salta a la vista</mark>: `$_SESSION['id']` se fija con **nuestro** input antes de validar. Si el acceso falla, la sesión **solo** se limpia cuando cargamos `error.php`. Es decir, tras `get_data.php?id=1`, la sesión ya tiene `id=1` y **permanece** así hasta que sigamos el redirect a `error.php`.

# Explotación

La cadena de segundo orden:

1. Pedimos `get_data.php?id=1` (fichero del admin). Esto fija `$_SESSION['id'] = 1` y nos redirige a `error.php`.
2. <mark style="background: #8000E1A6;">**No seguimos** el redirect a `error.php`</mark> (con Burp, o con `curl` sin `-L`). Así la sesión conserva `id=1`.
3. Navegamos **directamente** a `display_data.php`, que hace `fetch_data($_SESSION['id'])` = `fetch_data(1)` → nos muestra el fichero del admin (su *"Secret Apple Pie Recipe"*).

El punto de inyección (`get_data.php`) parecía seguro (nos deslogueaba), pero el estado que dejó (`$_SESSION['id']`) se explota en **otro** endpoint (`display_data.php`). Con esto se puede scriptar la exfiltración de **todos** los ficheros.

> [!tip]+ La señal whitebox
> El patrón a buscar en código: **estado mutado por input del usuario antes de la validación**, que solo se revierte en una rama concreta del flujo. Aquí, `$_SESSION['id']` se escribe siempre pero solo se limpia en `error.php`. Cualquier variable de sesión/global escrita antes del control de acceso es candidata a segundo orden si otro endpoint la consume.

# Patching

La corrección: fijar la sesión **solo tras** validar el acceso:

```php
if(check_access($_GET['id'], $_SESSION['user'])){
    $_SESSION['id'] = $_GET['id'];           // se fija DESPUÉS de comprobar
    header("Location: display_data.php");
    exit;
} else {
    header("Location: error.php");
    exit;
}
```

Ahora `display_data.php` nunca recibe un `id` no autorizado, porque la sesión solo se escribe cuando el acceso es legítimo. <mark style="background: #FFB8EBA6;">La regla general: valida **antes** de mutar estado, y no dependas de un endpoint posterior (`error.php`) para "limpiar" un estado inseguro</mark>.

El mismo IDOR, pero **sin** el código fuente, es un reto muy distinto: lo vemos en [[02 - Second-Order IDOR (blackbox)|Second-Order IDOR (blackbox)]].

## Referencias

- PortSwigger — [Access control & IDOR](https://portswigger.net/web-security/access-control/idor)
- HTB Academy — *Web Attacks* ([[06 - Introducción a IDOR|IDOR]])
- HTB Academy — *Modern Web Exploitation Techniques* (base, 2023)
