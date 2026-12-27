---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSI
  - Tipo/Introduccion
Descripción: "Los Server-Side Includes (SSI) son una tecnología que generan contenido dinámico en páginas HTML mediante directivas que el servidor interpreta antes de servir la página"
Fecha de actualización: 2026-12-21
Nota previa: 
Nota siguiente: "[[01 - Explotación de SSI - oráculos, exec e include]]"
Area: "[[SSI.base|SSI]]"
---

Los `Server-Side Includes` (SSI) son una tecnología que generan contenido dinámico en páginas HTML mediante **directivas** que el servidor interpreta antes de servir la página. La soportan servidores como [Apache](https://httpd.apache.org/docs/current/howto/ssi.html) e [IIS](https://learn.microsoft.com/en-us/iis/configuration/system.webserver/serversideinclude). <mark style="background: #ADCCFFA6;">La `SSI Injection` ocurre cuando un atacante inyecta directivas SSI en un fichero que el servidor procesa</mark> — y, como una de esas directivas ejecuta comandos, suele acabar en RCE. Es un sub-tema dentro de los [[00 - Introducción a los ataques server-side|ataques server-side]].

# Las directivas SSI

Sintaxis: `<!--#elemento atributo="valor" -->`. Embebidas en el HTML, el servidor las resuelve al servir el fichero. Apache documenta **nueve elementos**, más el control de flujo aparte:

| Elemento | Qué hace | Atributos |
| - | - | - |
| `exec` | <mark style="background: #FFB86CA6;">Ejecuta un comando o un CGI</mark> → RCE | `cmd`, `cgi` |
| `include` | Incluye otro recurso del servidor | `file`, `virtual`, `onerror` |
| `echo` | Imprime una variable | `var`, `decoding`, `encoding` |
| `printenv` | Vuelca **todas** las variables de entorno | — |
| `set` | Define una variable | `var`, `value`, `decoding`, `encoding` |
| `config` | Cambia el formato de error, fecha y tamaño | `echomsg`, `errmsg`, `sizefmt`, `timefmt` |
| `fsize` | Tamaño de un fichero | `file`, `virtual` |
| `flastmod` | Fecha de última modificación de un fichero | `file`, `virtual` |
| `comment` | No produce salida | `text` |

Y el control de flujo, que es un bloque propio con `endif` obligatorio:

```apache
<!--#if expr="..." --> … <!--#elif expr="..." --> … <!--#else --> … <!--#endif -->
```

Dos apuntes de la documentación que condicionan todo lo demás: **`exec` lo aporta `mod_cgi`**, así que solo existe si ese módulo está cargado; y `fsize`/`flastmod` son útiles como oráculo de existencia de ficheros aunque no los lean.

`exec` es la que da RCE; `include` lee y además **alcanza endpoints del propio servidor** — con un matiz importante entre sus dos atributos que se desarrolla en [[01 - Explotación de SSI - oráculos, exec e include|la nota siguiente]].

# Dónde se procesa SSI (y por qué la extensión engaña)

El servidor solo procesa SSI en los ficheros que su configuración marca. En Apache hay **tres** formas de marcarlos, y la tercera es la que rompe la detección por extensión:

| Mecanismo | Configuración |
| - | - |
| Por extensión | `Options +Includes` + `AddType text/html .shtml` + `AddOutputFilter INCLUDES .shtml` |
| Por el handler heredado | El handler `server-parsed`, que *"also activates the INCLUDES filter"* por compatibilidad |
| <mark style="background: #FF5582A6;">Por el bit de ejecución</mark> | `XBitHack on` — procesa como SSI cualquier fichero `text/html` **con el bit de ejecución del usuario puesto** |

`XBitHack` (por defecto `off`, valores `on\|off\|full`) significa que <mark style="background: #8000E1A6;">un `.html` corriente puede estar procesando SSI</mark> solo porque alguien le hizo `chmod +x`. Por eso `.shtml`/`.shtm`/`.stm` es una pista y no una prueba: la confirmación siempre es inyectar una directiva y mirar. (En Windows no aplica: la documentación dice que *"there is no execute bit, so the XBitHack approach is not available"*.)

En **nginx** el mecanismo es otro, `ssi on;` por bloque, con un subconjunto de comandos distinto — y la diferencia cambia qué se puede explotar, así que está desarrollada en la nota siguiente.

# Cómo surge la inyección

<mark style="background: #FF5582A6;">La inyección requiere que nuestro input acabe en un fichero que el servidor procese como SSI.</mark> Dos vectores típicos:

- **File upload** que deja subir un fichero con directivas al webroot (un `.shtml` con `<!--#exec …-->`) — se combina con [[00 - Introducción a los File Upload Attacks|File Upload]].
- **La app escribe input del usuario en un fichero** del webroot que luego se sirve y procesa (p. ej. guarda tu "nombre" en una página `.shtml`).

A eso se añade un tercero que la documentación de Apache señala sin querer: como `echo` imprime variables y `set` las define, <mark style="background: #FFB8EBA6;">cualquier dato que el servidor meta en el entorno es alcanzable</mark>. De ahí el aviso del propio manual sobre `echo`:

> *"In order to avoid cross-site scripting issues, you should always encode user supplied data."*

O sea que incluso sin `exec`, un `echo` de una variable controlada es XSS reflejado del lado servidor.
# El primer disparo

La confirmación es inyectar una directiva inocua y ver si se ejecuta. En Apache, con un campo reflejado:

```apache
<!--#printenv -->
```

Si la respuesta vuelca las variables de entorno, está confirmada — y de paso tienes rutas internas y configuración. De ahí a RCE, `exec`:

```apache
<!--#exec cmd="id" -->
```

<mark style="background: #8000E1A6;">El servidor ejecuta el comando como el usuario del servicio web</mark> (`www-data`) → control del servidor. Para una shell estable, sustituye `id` por un one-liner de [[01 - Explotación básica - web shells y reverse shells|reverse shell]]. Igual que en [[00 - Introducción a Command Injection|command injection]], el `exec` te da ejecución directa.

Pero <mark style="background: #FF5582A6;">que `exec` falle no cierra el caso</mark>, y es el error que hace abandonar en falso: en nginx esa directiva no existe, con `IncludesNOEXEC` está deshabilitada, y sin reflejo no verías el resultado aunque funcionase. Los tres casos y sus vías alternativas están en [[01 - Explotación de SSI - oráculos, exec e include|la nota de explotación]].

> [!info]+ Sin herramienta dedicada
> El conjunto de directivas SSI es pequeño y la explotación es **manual** —no hay un *scanner* estándar como en SQLi—. Se prueba a mano con Burp/Caido inyectando directivas en cada campo reflejado o en cada upload que aterrice en el webroot. Lo que importa es **dónde** acaba tu input y si ese fichero se procesa como SSI.

> [!info]+ Fuentes
> - [Apache — `mod_include`](https://httpd.apache.org/docs/current/mod/mod_include.html) (la lista de elementos, atributos y `XBitHack`) y [SSI howto](https://httpd.apache.org/docs/current/howto/ssi.html) · [nginx — `ngx_http_ssi_module`](https://nginx.org/en/docs/http/ngx_http_ssi_module.html) · [OWASP — SSI Injection](https://owasp.org/www-community/attacks/Server-Side_Includes_(SSI)_Injection)
> - [PayloadsAllTheThings — SSI Injection](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/Server%20Side%20Includes%20Injection) · consultado el 2026-12-21

Sigue la [[01 - Explotación de SSI - oráculos, exec e include|explotación]], y el reverso defensivo en [[02 - Prevención y detección de SSI]].
