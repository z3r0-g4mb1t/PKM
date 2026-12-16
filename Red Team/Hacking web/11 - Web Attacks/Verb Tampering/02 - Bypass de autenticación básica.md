---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Verb-Tampering
Descripción: "Saltar HTTP Basic Auth con un método que el servidor acepta pero la regla de autorización no lista, y confirmar el efecto sin ver la respuesta"
Fecha de actualización: 2026-12-11
Nota previa: "[[01 - Introducción a HTTP Verb Tampering]]"
Nota siguiente: "[[03 - Bypass de filtros de seguridad]]"
Area: "[[Verb Tampering.base|Verb Tampering]]"
---
Primer vector canónico: una **configuración que autoriza por lista de verbos**, y un método fuera de esa lista que <mark style="background: #FFB86CA6;">atraviesa el `HTTP Basic Auth` sin presentar credenciales</mark>. El objetivo es una acción privilegiada —un botón *Reset* que borra ficheros— restringida a usuarios autenticados.

# Paso 1: delimitar qué está protegido, no qué está prohibido

El error habitual es atacar la URL del botón y nada más. <mark style="background: #ADCCFFA6;">La unidad de protección en estas configuraciones casi nunca es una página: es un directorio o un prefijo de ruta</mark>. Comprobarlo cambia el alcance del hallazgo.

En la app de ejemplo (un *File Manager*), el botón apunta a `/admin/reset.php`. Visitar `/admin/` directamente también pide login → todo el directorio está restringido. Eso importa porque:

```shell-session
$ ffuf -u http://target/admin/FUZZ -w /usr/share/seclists/Discovery/Web-Content/raft-small-words.txt -mc 401,403,200
```

<mark style="background: #FF5582A6;">Cada endpoint que descubras bajo el prefijo protegido es una acción más que podrás disparar con el bypass</mark>. Un `reset.php` es una demo; un `deleteUser.php` o un `backup.php` es un informe crítico. Mapear primero y explotar después multiplica el impacto del mismo bug.

> [!important]+ El `401` es información, no un muro
> Un `401` confirma tres cosas de golpe: que el recurso **existe**, que hay un mecanismo de autenticación **a nivel de servidor** (no de aplicación — un login de app devuelve `302` o `200` con formulario), y que ese mecanismo es el que vas a intentar esquivar. <mark style="background: #FFB8EBA6;">Un `403` sin cabecera `WWW-Authenticate` apunta a otra cosa</mark>: una regla de IP, un ACL del proxy o del WAF, y el repertorio de bypass es distinto.

# Paso 2: enumerar qué métodos habla el servidor

```shell-session
$ curl -i -s -X OPTIONS http://target/

HTTP/1.1 200 OK
Server: Apache/2.4.41 (Ubuntu)
Allow: POST,OPTIONS,HEAD,GET
Content-Length: 0
```

La cabecera <mark style="background: #FF5582A6;">`Allow: POST,OPTIONS,HEAD,GET`</mark> confirma que `HEAD` está aceptado. Pero conviene no fiarse: `Allow` lo construye el servidor para *ese* recurso y puede estar incompleto, desactivado o reescrito por un proxy. **La enumeración fiable es activa** y la cubre [[04 - Detección, evasión y prevención de Verb Tampering|la nota de detección]].

# Paso 3: el bypass

Interceptas el *Reset* en [[01 - Instalación y configuración del proxy|Burp o Caido]] y pruebas en orden ascendente de rareza:

| Método probado | Respuesta | Lectura |
| - | - | - |
| `GET` (original) | `401` | La regla cubre `GET` |
| `POST` | `401` | La regla también cubre `POST` |
| `HEAD` | <mark style="background: #FFB86CA6;">`200`, cuerpo vacío</mark> | Fuera de la regla: bypass |

En Burp es un clic derecho → *Change Request Method*, que además reubica los parámetros entre query string y cuerpo. La petición que funciona:

```http
HEAD /admin/reset.php HTTP/1.1
Host: target
```

No hay prompt de login, no hay `401`, y la respuesta viene **vacía** —lo esperable en un `HEAD`—. Pero al volver al *File Manager*, todos los ficheros han desaparecido: <mark style="background: #8000E1A6;">la acción de administrador se ejecutó sin credenciales</mark>.

> [!warning]+ `curl -X HEAD` se cuelga: usa `-I`
> Un detalle que cuesta diez minutos de depuración. <mark style="background: #FF5582A6;">`curl -X HEAD` envía el método pero deja a `curl` esperando un cuerpo que nunca llega</mark>, porque la cabecera `Content-Length` de la respuesta anuncia un tamaño y `curl` se bloquea hasta el timeout. La forma correcta es `curl -I` (o `--head`), que sabe que no debe esperar cuerpo:
> ```shell-session
> $ curl -I -s -o /dev/null -w "%{http_code}\n" http://target/admin/reset.php
> 200
> ```
> El mismo problema no existe en Burp, Caido ni `ffuf`.

# Paso 4: confirmar el efecto cuando no ves nada

Este es el paso que el material de HTB resuelve mirando la interfaz, y que en un objetivo real rara vez es tan fácil. <mark style="background: #ADCCFFA6;">Con `HEAD` no tienes cuerpo de respuesta, así que necesitas un oráculo externo</mark>:

| Oráculo | Cómo se usa |
| - | - |
| **Estado observable** | Recargar la vista legítima y comparar antes/después. El más fiable |
| **Cabeceras de la respuesta** | `Content-Length`, `ETag`, `Last-Modified` y `Set-Cookie` **sí** vienen en un `HEAD` |
| **Código de estado** | Un `302` o un `500` distinto del `401` ya dice que el handler corrió |
| **Tiempo de respuesta** | Una acción que escribe en disco o en base de datos tarda más que un rechazo |
| **Callback OOB** | Si la acción envía un correo, una notificación o un webhook, ahí tienes la confirmación |

<mark style="background: #FFB8EBA6;">Las cabeceras son el oráculo infravalorado</mark>: `Content-Length` en un `HEAD` refleja el tamaño que *habría tenido* el cuerpo, así que distingue "página de error" de "página de administración renderizada" sin verla.

# Por qué funciona: la configuración vulnerable

```xml
<Directory "/var/www/html/admin">
    AuthType Basic
    AuthName "Admin Panel"
    AuthUserFile /etc/apache2/.htpasswd
    <Limit GET POST>
        Require valid-user
    </Limit>
</Directory>
```

`<Limit>` aplica las directivas que contiene **solo** a los verbos listados. Todo método aceptado por el servidor y ausente de la lista llega al recurso <mark style="background: #FFB86CA6;">sin evaluar `Require valid-user`</mark>. Es lo que el paper clásico de Arshan Dabirsiaghi llamó bypass de **VBAAC** (*Verb-Based Authentication and Access Control*).

Los equivalentes en otros servidores comparten el defecto:

| Servidor | Directiva con el mismo problema | La forma correcta |
| - | - | - |
| Apache | `<Limit GET POST>` | `<LimitExcept>`, o mejor **sin ninguna de las dos** |
| nginx | `limit_except GET POST { ... }` | Aplicar la restricción al `location` entero |
| IIS | `<allow verbs="GET,POST" .../>` en `<authorization>` | Omitir `verbs` para que aplique a todos |

> [!warning]+ Gotchas en un objetivo real
> - **`HEAD` no devuelve cuerpo.** Sirve para acciones con efecto de lado (borrar, resetear, crear); no sirve para leer datos. Si lo que quieres es leer, prueba los demás verbos y las cabeceras de override.
> - **Prueba verbos inventados.** `FOO`, `CATZ`, `BYPASS`: muchas configuraciones de Apache los tratan como `GET`, y por definición no están en ninguna lista `<Limit>`.
> - **Prueba el método en minúsculas** (`head`, `get`). La spec dice que el método es *case-sensitive*, pero algunas implementaciones normalizan y otras no — y la regla de autorización puede comparar la cadena literal.
> - **Si hay WAF o balanceador delante**, el bypass puede necesitar las [[04 - Detección, evasión y prevención de Verb Tampering|cabeceras de method override]]: el borde ve un `POST` conocido y el back-end ejecuta otro verbo.
> - **No todo `200` es un bypass.** Un servidor puede responder `200` a `OPTIONS` sobre un recurso protegido sin ejecutar nada. La confirmación es el **efecto**, no el código.

El segundo vector canónico es el de código: [[03 - Bypass de filtros de seguridad|saltar un filtro de inyección]] moviendo el payload de fuente.

> [!info]+ Fuentes de referencia
> - [OWASP — Bypassing VBAAC with HTTP Verb Tampering](https://cheatsheetseries.owasp.org/assets/REST_Security_Cheat_Sheet_Bypassing_VBAAC_with_HTTP_Verb_Tampering.pdf) — el paper original de Arshan Dabirsiaghi.
> - [Apache — `<Limit>` y `<LimitExcept>`](https://httpd.apache.org/docs/2.4/mod/core.html#limitexcept) · [nginx — `limit_except`](https://nginx.org/en/docs/http/ngx_http_core_module.html#limit_except)
> - [curl — `--head`](https://curl.se/docs/manpage.html#-I) — por qué `-X HEAD` no es equivalente.
> - [HackTricks — 403 & 401 Bypasses](https://book.hacktricks.xyz/network-services-pentesting/pentesting-web/403-and-401-bypasses)
