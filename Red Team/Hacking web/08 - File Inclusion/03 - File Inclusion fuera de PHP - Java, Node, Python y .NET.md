---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Inclusion
Descripción: "Fuera de PHP incluir no es ejecutar: el bug se parte en lectura arbitraria por las APIs de rutas y ejecución solo si se alcanza un motor de plantillas"
Fecha de actualización: 2026-12-15
Nota previa: "[[02 - Bypasses de filtros - traversal, encoding y normalización]]"
Nota siguiente: "[[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies]]"
Area: "[[File Inclusion.base|File Inclusion]]"
---

Todo el material de *file inclusion* se escribe sobre PHP, y eso deforma el modelo mental: en PHP `include` **ejecuta** lo que incluye, así que leer y ejecutar son la misma operación. <mark style="background: #ADCCFFA6;">En Java, Node, Python y .NET esa equivalencia no existe</mark>: leer un fichero es leer un fichero. El bug se parte en dos problemas distintos, y conviene atacarlos por separado.

```mermaid
flowchart LR
    I["Entrada controlada<br/>que acaba en una ruta"] --> A{"¿A qué API llega?"}
    A -->|"open / File / sendFile<br/>ReadAllText"| R["Lectura arbitraria<br/>(secretos, código, config)"]
    A -->|"include / render<br/>de un motor de plantillas"| X["Ejecución<br/>(SSTI / require)"]
    R --> E["Escalada: ver nota 10"]
```

# El bug que ningún filtro de `../` detecta

Antes que nada, la clase de fallo más silenciosa de las cuatro plataformas, porque **no usa traversal en absoluto**. Las funciones de unión de rutas de Python, .NET y Node comparten una semántica heredada de POSIX: <mark style="background: #FF5582A6;">si un componente posterior es una ruta absoluta, los anteriores se descartan</mark>.

La documentación lo dice sin ambigüedad en los tres casos:

| Stack | Función | Texto de la documentación |
| - | - | - |
| Python | `os.path.join` | *"If a segment is an absolute path […] then all previous segments are ignored and joining continues from the absolute path segment"* |
| .NET | `Path.Combine` | *"if an argument other than the first contains a rooted path, any previous path components are ignored, and the returned string begins with that rooted path component"* |
| Node | `path.resolve` | *"The given sequence of paths is processed from right to left, with each subsequent path prepended until an absolute path is constructed"* |

```python
>>> os.path.join('/var/www/uploads', '/etc/passwd')
'/etc/passwd'
```

<mark style="background: #8000E1A6;">El payload no contiene ni un solo `../`</mark>, así que lo atraviesa todo: la validación casera que busca `..`, la regla `930100` del CRS, y cualquier *blacklist*. En Windows la variante es una ruta con letra de unidad o un UNC (`C:\Windows\win.ini`, `\\attacker\share\x`), y en .NET la propia documentación avisa de ello en un recuadro *Important*: *"particularly if any subsequent arguments are strings input by the user, call the `Join` or `TryJoin` method instead"*.

> [!tip]+ Qué probar, en este orden
> 1. `/etc/passwd` tal cual, sin prefijos.
> 2. `C:\Windows\win.ini` y `C:/Windows/win.ini`.
> 3. `\\127.0.0.1\C$\Windows\win.ini` (UNC, y de paso oráculo de SSRF/NTLM leak).
> 4. Solo si todo lo anterior falla, los `../` del [[02 - Bypasses de filtros - traversal, encoding y normalización|repertorio clásico]].
>
> Dos notas de precisión: `path.join` de Node **normaliza** (`path.join('/foo','bar','baz/asdf','quux','..')` → `/foo/bar/baz/asdf`) pero la documentación no afirma que descarte ante un segmento absoluto — la que sí lo hace es `path.resolve`. Y la doc de Node remata el equívoco habitual sobre su función de validación: *"The `path.isAbsolute()` method determines if the literal path is absolute. Therefore, it's not safe for mitigating path traversals"*.

# Java

La trampa de Java es la distinción entre dos métodos de `java.io.File` que suenan parecido y no lo son:

- `getAbsolutePath()` — *"If this abstract pathname is already absolute, then the pathname string is simply returned"*. **No elimina los `..`**.
- `getCanonicalPath()` — *"A canonical pathname is both absolute and unique"*; *"This typically involves removing redundant names such as `.` and `..` from the pathname, resolving symbolic links (on UNIX platforms)"*.

<mark style="background: #FFB86CA6;">Un validador que comprueba `getAbsolutePath().startsWith(baseDir)` es vulnerable; el que usa `getCanonicalPath()` no lo es</mark> — con el matiz, dicho por el propio javadoc, de que la resolución de *symlinks* es "on UNIX platforms", así que en Windows un enlace simbólico sigue siendo una vía de escape.

El segundo vector es específico de la plataforma y está poco explotado:

```java
ServletContext ctx = getServletContext();
InputStream in = ctx.getResourceAsStream(request.getParameter("page"));
```

El javadoc de Jakarta Servlet 6.1 describe exactamente lo que esto permite: *"The path must begin with a `/` and is interpreted as relative to the current context root, or relative to the `/META-INF/resources` directory of a JAR file inside the web application's `/WEB-INF/lib` directory"*. Y los dos detalles que lo convierten en un hallazgo:

> [!warning]+ `getResource()` se salta la protección de `WEB-INF`
> El javadoc dice que `getResource` y `getResourceAsStream` **pasan por encima** de la protección implícita de `WEB-INF`/`META-INF` y de las restricciones de seguridad declaradas. Y añade algo que no está en ninguna guía: <mark style="background: #FF5582A6;">*"requesting a `.jsp` page returns the JSP source code"*</mark>.
>
> Traducido a payloads: `/WEB-INF/web.xml` (configuración y rutas de servlets), `/WEB-INF/classes/application.properties` o `application.yml` (credenciales de BD, claves), `/WEB-INF/lib/` (inventario de dependencias para buscar gadgets de deserialización) y el **código fuente** de cualquier `.jsp`. No hace falta traversal: la ruta ya empieza por `/` y apunta dentro del contexto.
>
> Tomcat suaviza además el requisito del `/` inicial. Su atributo `contextGetResourceRequiresSlash` documenta que *"If `false`, code like `getResource("myfolder/myresource.txt")` will work as Tomcat will prepend `/` to the provided path"*, y el valor por defecto es `false` salvo que `org.apache.catalina.STRICT_SERVLET_COMPLIANCE` esté activo.

Sobre la ejecución: el javadoc precisa que `getResource` *"does not use class loaders"*, así que no hay carga de clases por esa vía. En Java, la inclusión da **lectura**; el salto a ejecución pasa por otra cosa (deserialización con los *gadgets* que acabas de inventariar en `/WEB-INF/lib/`, o un *upload* que aterrice donde el contenedor compile).

# Node

Express documenta su propia superficie con bastante honestidad. `res.sendFile`: *"The path to the file to transfer. Must be absolute unless the `root` option is set"*, y el aviso de seguridad verbatim:

> *"This API provides access to data on the running file system. Ensure that either (a) the way in which the `path` argument was constructed into an absolute path is secure if it contains user input or (b) set the `root` option to the absolute path of a directory to contain access within."*

La opción `root` **sí** protege: *"Express will validate that the relative path provided as `path` will resolve within the given `root` option"*. Así que el hallazgo está en el caso (a): el código que concatena a mano y pasa una ruta absoluta.

La ejecución, en Node, entra por el motor de vistas. La documentación de `res.render` lo dice tal cual: <mark style="background: #FFB86CA6;">*"If the path does contain a file extension, then Express will load the module for the specified template engine (via `require()`) and render it using the loaded module's `__express` function"*</mark>. Un `res.render(req.query.view)` con extensión controlada es carga de módulo, no lectura de fichero.

Y los motores de plantillas sí evalúan lo que incluyen:

| Motor | Qué dice su documentación del `include` |
| - | - |
| **EJS** | *"`include()` returns a string of already-rendered HTML"* · *"Paths are resolved relative to the template that calls `include()`"*. Debe ir en una etiqueta sin escapar: `<%- include('user/show') %>` |
| **Pug** | *"Includes allow you to insert the contents of one Pug file into another"*, pero *"Including non-Pug files simply includes their raw text"*. Una ruta absoluta *"is resolved by prepending `options.basedir`"* |

<mark style="background: #FFB8EBA6;">La asimetría de Pug es aprovechable en las dos direcciones</mark>: un `.pug` incluido se compila con la plantilla (ejecución), mientras que cualquier otra extensión se inserta como texto plano — que es exactamente lo que quieres para una lectura arbitraria limpia, sin que el parser rompa el contenido.

# Python

Flask documenta el límite con una frase que vale como criterio de triaje. `send_file`: *"Never pass file paths provided by a user. The path is assumed to be trusted, so a user could craft a path to access a file you didn't intend"*. La alternativa segura es `send_from_directory`, que internamente usa `safe_join`.

Conviene saber qué hace y qué no hace `safe_join`, porque define la frontera del hallazgo: *"Safely join zero or more untrusted path components to a trusted base directory to avoid escaping the base directory. Return `None` if the path is not safe"*. Pero también: <mark style="background: #FFB8EBA6;">*"This only considers the path name, it does not validate if it does or does not exist, if it is a symlink"*</mark>. Es decir, `safe_join` detiene el traversal y no detiene un enlace simbólico que ya exista dentro del directorio base — que es justo lo que deja un [[08 - LFI + File Upload a RCE|upload de un TAR con symlinks]].

Para la ejecución, Jinja2 es inequívoco: *"The `include` tag renders another template and outputs the result into the current template"*, y además *"The included template has access to context of the current template by default"*. <mark style="background: #8000E1A6;">Un `{% include %}` con ruta controlada no es lectura: es SSTI con el contexto de la plantilla llamante a mano</mark>, con todo lo que eso abre vía `__class__`/`__subclasses__`.

# .NET

Además del `Path.Combine` de arriba, lo que hay que localizar es el punto donde la ruta se materializa: `Server.MapPath`, `IFileProvider`, `File.ReadAllText`, `PhysicalFile`. `Path.GetFullPath` no es un validador —su documentación aclara que *"The file or directory specified by `path` is not required to exist"*— y la cualificación se hace *"against the current drive and current directory"*, lo que introduce dependencia del estado del proceso.

Los objetivos de lectura característicos son `web.config` y `appsettings.json`. El primero importa por una razón que va más allá de las credenciales: contiene el `machineKey`, y con él se forja un ViewState válido. Esa cadena está desarrollada desde el ángulo de código en [[06 - Internals de framework III - Node, Laravel y .NET|internals de .NET]].

# Tabla de decisión

| Stack | Lectura arbitraria por… | ¿Ejecución directa? | Primer payload |
| - | - | :-: | - |
| **PHP** | `include`, `require`, `file_get_contents` | ✅ Sí | `/etc/passwd`, wrappers |
| **Java** | `new File()`, `getResourceAsStream` | ❌ No | `/WEB-INF/web.xml` |
| **Node** | `fs.readFile`, `res.sendFile` sin `root` | ⚠️ Vía `res.render` / `include` del motor | ruta absoluta |
| **Python** | `open()`, `send_file` | ⚠️ Vía `{% include %}` de Jinja2 | ruta absoluta |
| **.NET** | `File.ReadAllText`, `MapPath` | ❌ No | `web.config`, `appsettings.json` |

La consecuencia operativa: <mark style="background: #FF5582A6;">en los cuatro stacks no-PHP, lo primero no es buscar RCE sino decidir qué leer</mark> — y eso tiene nota propia: [[10 - De lectura arbitraria a compromiso total]].

> [!info]+ Fuentes
> - [Python — `os.path.join`](https://docs.python.org/3/library/os.path.html) · [Flask API](https://flask.palletsprojects.com/en/stable/api/) · [Werkzeug — `safe_join`](https://werkzeug.palletsprojects.com/en/stable/utils/) · [Jinja2 — Include](https://jinja.palletsprojects.com/en/stable/templates/#include)
> - [.NET — `Path.Combine`](https://learn.microsoft.com/en-us/dotnet/api/system.io.path.combine) y [`Path.GetFullPath`](https://learn.microsoft.com/en-us/dotnet/api/system.io.path.getfullpath)
> - [Java — `java.io.File`](https://docs.oracle.com/javase/8/docs/api/java/io/File.html) (`getCanonicalPath` vs `getAbsolutePath`) · [Jakarta Servlet 6.1 — `ServletContext`](https://jakarta.ee/specifications/servlet/6.1/apidocs/jakarta.servlet/jakarta/servlet/ServletContext.html) (`getResource`, código fuente de JSP, salto de `WEB-INF`) · [Tomcat 11 — Context](https://tomcat.apache.org/tomcat-11.0-doc/config/context.html) (`contextGetResourceRequiresSlash`)
> - [Express — `res.sendFile` y `res.render`](https://expressjs.com/en/4x/api/response) · [Node — `path`](https://nodejs.org/api/path.html) · [EJS docs](https://ejs.co/docs/) · [Pug — Includes](https://pugjs.org/language/includes.html)

Hasta aquí el bug vive en el código de la aplicación. La otra mitad está una capa más abajo, donde el web server o el proxy resuelven la ruta antes de que la aplicación la vea: [[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies]].
