---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSI
Descripción: "El oráculo con #if expr cuando no hay reflejo, la diferencia entre include file y virtual que escala a CGI, y por qué en nginx el exec no existe"
Fecha de actualización: 2026-12-21
Nota previa: "[[00 - Inyección SSI (Server-Side Includes)]]"
Nota siguiente: "[[02 - Prevención y detección de SSI]]"
Area: "[[SSI.base|SSI]]"
---

La explotación de SSI parece trivial —`<!--#exec cmd="id" -->` y listo— y por eso se abandona en falso. <mark style="background: #FF5582A6;">Hay tres situaciones en las que `exec` no funciona y la inyección sigue siendo explotable</mark>: cuando el servidor es nginx, cuando Apache tiene `IncludesNOEXEC`, y cuando no hay reflejo que leer. Esta nota cubre esas tres.

# Confirmar sin reflejo: el oráculo con `#if`

Apache implementa control de flujo en SSI, y eso es lo que casi nadie usa:

```apache
<!--#if expr="test_condition" -->
<!--#elif expr="test_condition" -->
<!--#else -->
<!--#endif -->
```

El `endif` es obligatorio. Lo valioso: <mark style="background: #ADCCFFA6;">una condición que decide si aparece o no un bloque de texto es un **oráculo booleano**</mark>, exactamente igual que en [[01 - Introducción a Blind SQL Injection|blind SQLi]]. Si tu inyección no se refleja, puedes extraer información un bit cada vez:

```apache
<!--#if expr="$DOCUMENT_NAME = /admin/" -->A<!--#else -->B<!--#endif -->
```

Y hay una variante específicamente útil, el operador `-A` del parser legacy, que la documentación de Apache describe así:

> *"the URL is only tested for whether access would be granted, not whether the URL exists."*

Es decir, `-A /ruta` responde a **"¿la configuración permite el acceso a esta ruta?"**. Eso lo convierte en un mapeador de las reglas de autorización del servidor desde dentro, sin generar una sola petición HTTP a esas rutas — una enumeración que no aparece en los logs de acceso.

> [!warning]+ Dos sintaxis de expresión, y cuál está activa
> Desde Apache **2.3.13** el parser por defecto es el moderno `ap_expr`; el antiguo se reactiva con `SSILegacyExprParser on` (por defecto `off`, configurable por directorio y en `.htaccess`). Los operadores legacy incluyen `=`, `==`, `!=`, `<`, `>`, `&&`, `||`, `!`, el test de cadena a secas y expresiones regulares con `/…/` —que además capturan en `$0` a `$9`—. <mark style="background: #FFB8EBA6;">Si tus condiciones no evalúan como esperas, estás escribiendo en la sintaxis equivocada</mark>; prueba las dos antes de concluir que el `#if` no funciona.
>
> Un límite documentado que conviene conocer: *"The restricted functions are not available inside `mod_include`"*, así que no esperes llegar a las funciones de expresión más potentes de Apache por esta vía.

# `exec`: `cmd` y `cgi` no son lo mismo

La directiva acepta exactamente dos atributos, y el segundo se pasa por alto:

| Atributo | Qué hace, según Apache |
| - | - |
| `cmd` | *"The server will execute the given string using `/bin/sh`."* |
| `cgi` | Invoca un script CGI por su URL-path **"even if the server would not normally treat it as CGI"** |

<mark style="background: #FFB86CA6;">`exec cgi` es la vía cuando hay un script en el servidor que no está expuesto como CGI</mark> — porque está fuera de `cgi-bin`, porque su extensión no está mapeada, o porque una regla del front-end bloquea su ruta. SSI lo ejecuta igualmente.

```apache
<!--#exec cmd="id" -->
<!--#exec cgi="/internal/debug.pl" -->
```

Nota de la propia documentación: recomienda `include virtual` **por encima de ambos** para invocar CGI, lo que nos lleva al punto siguiente.

# `include`: `file` está limitado, `virtual` no

Aquí está el detalle que convierte un `include` en algo más que una lectura de ficheros. Los atributos son `file`, `virtual` y `onerror`, y la documentación define sus límites de forma explícita:

**`file`** — *"a path relative to the directory containing the current document"*, y con una restricción tajante: *"It cannot contain `../`, nor can it be an absolute path."* <mark style="background: #8000E1A6;">O sea que `file` **no** sirve para path traversal</mark>: es un callejón sin salida para leer `/etc/passwd`.

**`virtual`** — *"a (%-encoded) URL-path"*, limitado a que *"The URL cannot contain a scheme or hostname, only a path and an optional query string"*. Y esa última parte es la clave:

```apache
<!--#include virtual="/cgi-bin/script.pl?param=valor" -->
```

Puede **invocar CGI pasándole una query string**. Eso significa que un `include virtual` inyectado no solo lee: <mark style="background: #FF5582A6;">alcanza cualquier endpoint del propio servidor con los parámetros que tú elijas</mark>, desde dentro, saltándose el front-end. Es un SSRF de alcance local, y sirve para llegar a rutas que un proxy o un WAF bloquean desde fuera ([[31 - Bypass de 403 y 401|bypass de 403]]).

La propia documentación lo confirma en los dos sentidos: dice que `virtual` *"should always be used in preference to"* `file`, y es también por lo que es el atributo más útil para el atacante.

# Cuando `IncludesNOEXEC` está puesto

No es el fin del ataque, y saber **exactamente** qué corta evita abandonar antes de tiempo. Apache lo documenta por separado para cada directiva:

- Sobre `exec`: *"If `Options` `IncludesNOEXEC` is set, this command is completely disabled."*
- Sobre `include`: *"If the directory containing the parsed file has Options IncludesNOEXEC set, then only documents with a text MIME-type (text/plain, text/html etc.) will be included. Otherwise CGI scripts are invoked as normal."*

| Con `IncludesNOEXEC` | Estado |
| - | - |
| `exec cmd` / `exec cgi` | <mark style="background: #FFB8EBA6;">Muertos del todo</mark> |
| `include virtual` hacia un CGI | Bloqueado (solo tipos MIME de texto) |
| `include virtual` / `file` hacia HTML o texto | **Funciona** |
| `echo`, `printenv`, `config`, `set`, `fsize`, `flastmod`, `#if` | **Funcionan** — la documentación no los describe como afectados |

Así que con NOEXEC pierdes la RCE y conservas **lectura de ficheros del webroot, volcado de variables de entorno y el oráculo booleano**. Eso sigue siendo un hallazgo reportable, y `printenv` en particular suele soltar rutas internas, variables de configuración y a veces credenciales inyectadas por el entorno.

# nginx: aquí nunca hay RCE por `exec`

Diferencia estructural que cambia la conclusión del test. El módulo SSI de nginx se activa con `ssi on;` (por defecto `ssi off;`, configurable en `http`, `server`, `location` y `if in location`), y la propia documentación avisa de que *"Currently, the list of supported SSI commands is incomplete"*.

Los comandos que soporta son: **`block`, `config`, `echo`, `if`, `include`, `set`**.

<mark style="background: #FF5582A6;">No hay `exec`.</mark> Tampoco `fsize`, `flastmod`, `printenv` ni `comment`. En nginx, por tanto:

- La RCE por `exec` **no existe**, y probarla no prueba nada.
- El vector es `include`, que sí acepta `virtual` con query string — el ejemplo de la propia documentación es `<!--# include virtual="/remote/body.php?argument=value" -->`, o sea alcanzar un `.php` con parámetros.
- El `if` solo admite `expr` y *"Only one level of nesting is currently supported"*, lo que limita el oráculo pero no lo elimina.
- Hay parámetros no estándar en `include` (`stub`, `wait`, `set`) y un `default` en `echo`, que no existen en Apache. **`set`** es el interesante: guarda el resultado de un `include` en una variable, lo que permite capturar la respuesta de ese sub-request y usarla después.

Y un detalle de superficie: `ssi_types` vale `text/html` por defecto, así que ahí es donde mirar si SSI está procesando algo inesperado.

> [!tip]+ El orden de pruebas
> 1. **Identificar el servidor** antes que nada: en nginx te ahorras todo el camino de `exec`.
> 2. **`<!--#printenv -->`** en Apache: confirma e informa de una vez. En nginx no existe, usa `<!--#echo var="DOCUMENT_URI" -->`.
> 3. **`<!--#exec cmd="id" -->`** solo si es Apache. Si falla, no descartes: prueba `include`.
> 4. **`<!--#include virtual="/una/ruta/conocida" -->`** — funciona incluso con NOEXEC si el destino es texto.
> 5. **`#if expr`** si no hay reflejo, como oráculo.

## Fuentes

- [Apache — `mod_include`](https://httpd.apache.org/docs/current/mod/mod_include.html): la lista de elementos, los atributos de `exec` y de `include` con sus restricciones citadas verbatim, los dos párrafos de `IncludesNOEXEC`, `SSILegacyExprParser` y el operador `-A`
- [Apache — SSI howto](https://httpd.apache.org/docs/current/howto/ssi.html)
- [nginx — `ngx_http_ssi_module`](https://nginx.org/en/docs/http/ngx_http_ssi_module.html): la lista de comandos soportados, la advertencia sobre su carácter incompleto, el límite de anidamiento del `if` y el ejemplo de `include virtual`
- Consultado todo el 2026-12-21
