---
tags:
  - Web/Red-Team
  - Seguridad/Prevencion-Vulnerabilidad
  - Server-Side/SSI
  - Tipo/Defensa
Descripción: "La SSI Injection se previene como cualquier inyección —no dejar que el input del usuario forme directivas— más una capa de configuración del servidor que acota dónde y qué se…"
Fecha de actualización: 2026-12-21
Nota previa: "[[01 - Explotación de SSI - oráculos, exec e include]]"
Nota siguiente: ""
Area: "[[SSI.base|SSI]]"
---

La SSI Injection se previene como cualquier inyección —**no dejar que el input del usuario forme directivas**— más una capa de configuración del servidor que acota dónde y qué se ejecuta.

# Validar y codificar el input

Lo esencial: <mark style="background: #ADCCFFA6;">validar y sanear el input del usuario</mark>, sobre todo cuando se usa dentro de directivas SSI o **se escribe en ficheros que el servidor procesa como SSI**. La defensa concreta más efectiva es **HTML-encodear** el input antes de insertarlo: convertir `<` en `&lt;` y `>` en `&gt;` impide que se forme la sintaxis `<!--#...-->`, neutralizando la inyección. Es el mismo principio que frena el [[00 - Introducción a XSS|XSS]], aplicado aquí a la sintaxis de directivas.

# Acotar SSI en la configuración del servidor

Defensa en profundidad a nivel de servidor:

- **Restringir SSI a extensiones y directorios concretos**: que solo se procesen directivas en los ficheros que realmente lo necesitan (`.shtml` en una carpeta específica), nunca en ficheros donde aterriza contenido del usuario.
- <mark style="background: #FFB86CA6;">**Deshabilitar la directiva `exec`** si no se usa</mark> (en Apache, `Options +IncludesNOEXEC`): elimina el salto a RCE aunque haya inyección, dejándola en, como mucho, fuga de variables o lectura de ficheros del webroot.
- **Least privilege**: el proceso del servidor con permisos mínimos, para contener el impacto de un `exec` que sí se cuele.

# Lo que Apache dice de `exec`

No hace falta argumentar que `exec` es peligroso: lo dice la propia documentación, y es la cita que se lleva a un reporte.

> *"The `exec` feature is a significant security risk."*
>
> *"It executes arbitrary commands with the permissions of the web server process."*
>
> *"If users can edit content on your site, ensure this feature is disabled by using `IncludesNOEXEC` instead of `Includes` in the `Options` directive."*
>
> — [Apache, SSI howto](https://httpd.apache.org/docs/current/howto/ssi.html)

<mark style="background: #FFB8EBA6;">Fíjate en el "instead of", no "además de"</mark>: `Includes` y `IncludesNOEXEC` son valores alternativos de `Options`, no una suma. La recomendación es sustituir uno por otro.

## Qué corta exactamente, y qué no

Importa porque determina el riesgo residual. Apache lo documenta directiva por directiva:

> Sobre `exec`: *"If `Options` `IncludesNOEXEC` is set, this command is completely disabled."*
>
> Sobre `include`: *"If the directory containing the parsed file has Options IncludesNOEXEC set, then only documents with a text MIME-type (text/plain, text/html etc.) will be included. Otherwise CGI scripts are invoked as normal."*

| Con `IncludesNOEXEC` | Estado |
| - | - |
| `exec cmd` y `exec cgi` | Deshabilitados por completo |
| `include` hacia un CGI | Bloqueado |
| `include` hacia texto o HTML | <mark style="background: #FFB86CA6;">Sigue funcionando</mark> |
| `echo`, `printenv`, `set`, `config`, `fsize`, `flastmod`, `#if` | Siguen funcionando |

O sea que NOEXEC elimina la ejecución de código y **deja viva la fuga de información**: lectura de ficheros del webroot, volcado del entorno con `printenv` y el oráculo booleano. Es una reducción enorme de impacto, no un cierre. <mark style="background: #8000E1A6;">Si no necesitas SSI, la medida correcta no es NOEXEC: es no habilitarlo</mark>.

## El `XBitHack` olvidado

`XBitHack on` hace que Apache procese como SSI cualquier fichero `text/html` **con el bit de ejecución del usuario puesto**. En un servidor donde los permisos se copian de un backup, se extraen de un ZIP o los pone un despliegue mal configurado, eso significa SSI activo en ficheros donde nadie lo esperaba.

Revisión concreta: comprobar que `XBitHack` está en `off` (su valor por defecto) salvo que se use a propósito, y auditar el webroot en busca de ficheros `.html` con bit de ejecución.

# nginx tiene otro perfil de riesgo

Importante al evaluar: el módulo SSI de nginx **no implementa `exec`**, así que el escenario de RCE por esa vía no existe. El riesgo se concentra en `include virtual`, que puede alcanzar endpoints internos con query string. Qué revisar:

- `ssi off;` donde no haga falta, que es el valor por defecto.
- **`ssi_types`**, que vale `text/html` por defecto: ampliarlo extiende el procesamiento a más respuestas.
- `ssi_silent_errors`, que oculta los mensajes de error de SSI — útil para no filtrar información, pero también hace el ataque más silencioso para ti como defensor.

# Detección

| Señal | Fiabilidad |
| - | - |
| `<!--#` en cualquier entrada de usuario | <mark style="background: #FF5582A6;">Prácticamente cero falsos positivos</mark>. Es la sintaxis de apertura y nadie la escribe por accidente |
| Las cadenas `printenv`, `exec cmd`, `include virtual` en un parámetro o en el cuerpo | Inequívocas |
| Subida de ficheros con extensión `.shtml`, `.shtm`, `.stm` | Alta: casi ninguna aplicación legítima acepta esas extensiones de un usuario |
| Procesos hijo de `httpd`/`apache2` que no sean los esperados | Confirma la ejecución. Es la señal del éxito, no del intento |
| Peticiones internas del servidor hacia sus propias rutas sin `Referer` ni sesión | Rastro de `include virtual` |

La cuarta fila es la que vale para incidentes: <mark style="background: #ADCCFFA6;">un `exec cmd` satisfecho produce un proceso hijo con el usuario del servidor web</mark>, exactamente como una [[00 - Introducción a Command Injection|command injection]], y se caza con la misma telemetría de creación de procesos. Si tienes EDR en el servidor web, esa es la regla que lo pilla aunque la petición no se haya registrado.
> [!important]+ El punto crítico
> El error que habilita la SSI Injection es casi siempre **escribir input de usuario en un fichero SSI-enabled** (directamente o vía [[00 - Introducción a los File Upload Attacks|upload]]). Si el contenido del usuario nunca toca un fichero procesado como SSI —o va HTML-encodeado—, no hay inyección. Combinar `IncludesNOEXEC` con esa regla cierra el vector.

> [!info]+ Fuentes
> - [OWASP — SSI Injection](https://owasp.org/www-community/attacks/Server-Side_Includes_(SSI)_Injection) · [Apache — `Options IncludesNOEXEC`](https://httpd.apache.org/docs/current/mod/core.html#options)

Con esto se cierra el sub-tema **SSI**. La MOC lo agrupa: [[SSI.base|SSI]]. El último sub-tema server-side es la inyección en transformaciones XML: [[00 - Inyección XSLT|XSLT]].
