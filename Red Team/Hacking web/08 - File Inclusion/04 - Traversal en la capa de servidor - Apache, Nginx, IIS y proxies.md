---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Inclusion
Descripción: "El traversal que no vive en el código: normalización de rutas en el web server, el off-by-slash de alias en Nginx y la discrepancia proxy-backend"
Fecha de actualización: 2026-12-15
Nota previa: "[[03 - File Inclusion fuera de PHP - Java, Node, Python y .NET]]"
Nota siguiente: "[[05 - PHP wrappers I - php filter y disclosure de código]]"
Area: "[[File Inclusion.base|File Inclusion]]"
---

Hay una clase de *path traversal* que no está en el código de la aplicación, y que por eso sobrevive a cualquier revisión de código: <mark style="background: #ADCCFFA6;">la que ocurre **antes**, cuando el web server o el proxy traducen la URL a una ruta de disco</mark>. La aplicación recibe una petición perfectamente normal; el fichero que se devuelve, no.

Importa por dos motivos prácticos. Primero, es independiente del lenguaje: afecta igual a una app PHP que a una Go. Segundo, y menos obvio, <mark style="background: #FFB86CA6;">no hay parámetro vulnerable que encontrar</mark> — no sirve de nada fuzzear parámetros, porque el bug está en la ruta misma.

# El off-by-slash de `alias` en Nginx

La más rentable de las cuatro, porque es una **configuración** y no un CVE: no se parchea, hay que corregirla a mano, y lleva años apareciendo en bug bounty.

La directiva hace exactamente lo que dice su documentación: *"Defines a replacement for the specified location"*. En el ejemplo oficial, `location /i/ { alias /data/w3/images/; }` hace que una petición de `/i/top.gif` sirva `/data/w3/images/top.gif`. <mark style="background: #FFB8EBA6;">Nginx sustituye el prefijo del `location` por el valor del `alias`, como operación de **cadenas**</mark>, y ahí está todo el problema.

```nginx
# Vulnerable: el location NO termina en barra
location /i {
    alias /data/w3/images/;
}
```

Con esa configuración, `GET /i../app/config.py` se descompone así: Nginx casa el prefijo `/i`, lo sustituye por `/data/w3/images/`, y le concatena el resto literal `../app/config.py`. Resultado: **`/data/w3/app/config.py`**. Un nivel por encima del directorio previsto, y desde ahí el traversal normal.

> [!important]+ Por qué el fuzzing habitual no lo encuentra
> El payload **no empieza con una barra antes de los puntos**: es `/i../`, no `/i/../`. Las *wordlists* de traversal generan `/i/../../etc/passwd`, que Nginx normaliza y rechaza. La variante `/i../` solo aparece si pruebas <mark style="background: #FF5582A6;">quitar la barra del final de cada prefijo conocido y pegarle `../` directamente</mark>. Hazlo con cada directorio que aparezca en el sitio: `/static../`, `/assets../`, `/images../`, `/media../`, `/files../`.
>
> La corrección, en palabras del aviso de Acunetix: *"make sure that the parent prefixed location ends with directory separator"*. El linter de configuración [gixy](https://github.com/yandex/gixy) de Yandex trae un plugin dedicado (`alias_traversal`) que lo detecta estáticamente, y es la forma rápida de auditarlo en un ejercicio *whitebox*.

Dos matices de la documentación oficial que conviene tener a mano: *"If `alias` is used inside a location defined with a regular expression then its value specifies a complete file path"* —lo que cambia la semántica por completo— y la recomendación de nginx para el caso en que el `location` coincide con el final del `alias`: *"it is better to use the `root` directive instead"*. `root` **concatena** en vez de sustituir, y por eso no sufre este fallo.

# Apache: `CVE-2021-41773` y `CVE-2021-42013`

El caso de libro de "una regresión en la normalización de rutas". Las palabras del propio aviso de Apache: *"A flaw was found in a change made to path normalization in Apache HTTP Server 2.4.49"*.

| | `CVE-2021-41773` | `CVE-2021-42013` |
| - | - | - |
| Título del CNA | *"Path traversal and file disclosure vulnerability in Apache HTTP Server 2.4.49"* | *"Path Traversal and Remote Code Execution in Apache HTTP Server 2.4.49 and 2.4.50 (incomplete fix of CVE-2021-41773)"* |
| Afectadas | **Solo 2.4.49** | 2.4.49 **y** 2.4.50 |
| Corregida en | 2.4.50 (`r1893775`) | **2.4.51** |
| CVSS 3.1 (CISA-ADP) | **7.5** `AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:N/A:N` | **9.8** `AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H` |
| CWE | CWE-22 | CWE-22 |
| KEV | Sí, desde 2021-11-03 | Sí |

Las dos condiciones que decide si es lectura o RCE están en el texto del aviso, y conviene citarlas con precisión porque se simplifican mucho:

- **Lectura de ficheros**: solo alcanza rutas mapeadas por directivas tipo `Alias`, y únicamente *"If files outside of these directories are not protected by the usual default configuration `require all denied`"*. Es decir, en una instalación con la protección por defecto intacta, el traversal no llega.
- **Ejecución remota**: *"If CGI scripts are also enabled for these aliased pathes, this could allow for remote code execution"*. <mark style="background: #8000E1A6;">El salto a RCE depende de que haya CGI habilitado sobre la ruta aliasada</mark>, no del traversal en sí.

> [!warning]+ Dónde para la verificación
> Los registros CVE y el aviso de Apache dicen que el parche de 2.4.50 fue *"insufficient"* / *"incomplete"*, pero **no describen el mecanismo**. La explicación que circula en todas partes —que 2.4.50 solo filtraba una capa de codificación y que la segunda pasaba— no aparece en la fuente primaria que he podido leer. Si necesitas afirmarla en un informe, cítala desde el análisis técnico que la sostenga, no desde el CVE.

La utilidad práctica hoy no es el exploit (son versiones de 2021), sino el **patrón**: cada vez que un web server cambia su código de normalización, hay una ventana. Lo que se comprueba en un objetivo es la **versión exacta** del servidor, porque estas dos siguen en el catálogo KEV de CISA, es decir, siguen siendo explotadas.

# Tomcat: `..;/` y los parámetros de ruta

El vector que más sorprende, porque no es un bug: es la norma de HTTP. Un segmento de ruta puede llevar **parámetros de ruta** separados por punto y coma (`/foo;param=value/bar`). Muchos proxies y capas de autorización tratan `..;` como un segmento opaco y no lo normalizan, mientras que el contenedor de servlets sí lo interpreta. <mark style="background: #FF5582A6;">Resultado: `/..;/` atraviesa un directorio en el backend sin que el proxy lo haya visto como traversal</mark>.

Esto es tan real que el Core Rule Set de OWASP lo trae con un comentario explícito en la regla `930110`: *"Semicolon added to prevent path traversal via reverse proxy mapping '/..;/' (Tomcat)"*.

Lo que conviene saber de la configuración de Tomcat 11, leída de su documentación:

| Atributo del conector HTTP | Qué hace | **Por defecto** |
| - | - | - |
| `rejectSuspiciousURIs` | *"Should this Connector reject a requests if the URI matches one of the suspicious URIs patterns identified by the Servlet 6.1 specification?"* | <mark style="background: #FF5582A6;">**`false`**</mark> |
| `allowBackslash` | *"If this is `true` the `\` character will be permitted as a path delimiter"* | `false` |
| `encodedSolidusHandling` | *"When set to `reject` request paths containing a `%2f` sequence will be rejected with a 400 response"* | `reject` |
| `encodedReverseSolidusHandling` | Lo mismo para `%5c` | **`decode`** |

Los dos valores por defecto que importan: la defensa específica contra URIs sospechosas <mark style="background: #FFB86CA6;">viene desactivada</mark>, así que asumir que un Tomcat moderno rechaza `..;/` de serie es un error; y `%5c` se **decodifica** por defecto, lo que abre la variante con barra invertida codificada en los despliegues donde la aplicación la trate como separador.

# IIS: la barra invertida y los nombres 8.3

En IIS el separador de rutas de Windows cuenta como tal, así que <mark style="background: #FFB8EBA6;">`..\`, `..%5c` y `..%255c` son equivalentes funcionales de `../`</mark> y pasan por encima de cualquier filtro que solo contemple la barra normal. Es la primera variante que hay que probar en cuanto el `Server:` dice `Microsoft-IIS`.

La segunda es específica de NTFS y no es traversal, pero resuelve el problema previo de *saber qué pedir*: la **enumeración de nombres cortos 8.3**. NTFS mantiene un alias de 8+3 caracteres por fichero, y IIS responde de forma distinta a un nombre corto que existe (`404`) y a uno que no (`400`), lo que permite reconstruir el nombre carácter a carácter con el comodín `*`:

```shell-session
$ curl -s -o /dev/null -w "%{http_code}\n" "http://target/a*~1*/.aspx"
404      # existe algo que empieza por "a"
$ curl -s -o /dev/null -w "%{http_code}\n" "http://target/z*~1*/.aspx"
400      # no existe
```

Lo automatiza [`shortscan`](https://github.com/bitquark/shortscan), que es la herramienta actual para esto (sustituye al viejo `IIS-ShortName-Scanner` en Java). <mark style="background: #FFB86CA6;">Devuelve los primeros 6 caracteres del nombre y la extensión truncada a 3</mark> — suficiente para adivinar `backup~1.zip`, `web~1.con` (por `web.config`) o `databa~1.bak`, que es justo lo que alimenta el traversal. Hay regla de detección para esto (`web_iis_tilt_shortname_scan.yml` en SigmaHQ), así que es ruidoso: se lanza una vez, no en bucle.

# La discrepancia proxy-backend, como clase

Las tres cosas anteriores son instancias de un mismo principio, y es el que de verdad hay que llevarse:

> <mark style="background: #8000E1A6;">Cuando dos componentes de la cadena normalizan la ruta de forma distinta, el que decide la autorización no es el que sirve el fichero.</mark>

El payload siempre tiene la misma forma: una secuencia que un componente interpreta y el otro no.

| Secuencia | Quién la expande | Quién no |
| - | - | - |
| `..%2f`, `..%252f` | Backend que decodifica una vez más que el proxy | Proxy que valida sobre la URL cruda |
| `..;/` | Contenedor de servlets (parámetro de ruta) | Proxy que lo ve como segmento opaco |
| `..%5c`, `..\` | Backend en Windows, o Tomcat con `encodedReverseSolidusHandling=decode` | Proxy que solo conoce `/` |
| `/i../` | Nginx con `alias` sin barra | Cualquier validador que busque `/../` |
| `.%2e/`, `%2e%2e/` | Backend que decodifica antes de normalizar | Validador que normaliza antes de decodificar |

El método de prueba es sistemático y no hace falta herramienta: toma una ruta **que sabes que existe y está protegida** (un `/admin/`, un `/actuator/`, un `/api/internal/`), y pide el mismo recurso insertando cada secuencia un nivel por encima. Una respuesta distinta a la del proxy (un `200` donde esperabas `403`, o un error de la aplicación en vez del del proxy) es el indicador.

> [!tip]+ Señales de que hay dos capas que discrepan
> - El `403` lo devuelve un `Server:` distinto del `200`.
> - Cambia el formato de la página de error (una es del proxy, otra del framework).
> - Aparecen o desaparecen cabeceras (`X-Powered-By`, `Set-Cookie`, `Via`).
> - El tiempo de respuesta se dispara: la petición ha llegado al backend en vez de morir en el borde.
>
> Esto es el mismo razonamiento que sostiene el [[09 - Log Poisoning y envenenamiento de sesiones|envenenamiento]] y el *request smuggling*: dos parsers, una entrada.

# Checklist

```text
1. Versión exacta del web server            → Apache 2.4.49/2.4.50 siguen en KEV
2. Cada prefijo de directorio del sitio     → quítale la barra final y pega ../
   /static../  /assets../  /images../  /media../  /files../  /uploads../
3. Sobre una ruta protegida conocida:       → ..%2f  ..%252f  ..;/  ..%5c  .%2e/  %2e%2e/
4. Compara quién responde                   → Server, formato del error, cabeceras, latencia
5. Si hay config a la vista (whitebox)      → gixy sobre nginx.conf; rejectSuspiciousURIs en Tomcat
```

> [!info]+ Fuentes
> - [nginx — `alias`](https://nginx.org/en/docs/http/ngx_http_core_module.html#alias) (semántica de sustitución, caso de la expresión regular, recomendación de usar `root`) · [Acunetix — Path traversal via misconfigured NGINX alias](https://www.acunetix.com/vulnerabilities/web/path-traversal-via-misconfigured-nginx-alias/) (patrón vulnerable y forma del exploit) · [gixy](https://github.com/yandex/gixy)
> - [`CVE-2021-41773`](https://cveawg.mitre.org/api/cve/CVE-2021-41773) y [`CVE-2021-42013`](https://cveawg.mitre.org/api/cve/CVE-2021-42013) (registros del CNA) · [Apache — Vulnerabilities 2.4](https://httpd.apache.org/security/vulnerabilities_24.html)
> - [Tomcat 11 — HTTP Connector](https://tomcat.apache.org/tomcat-11.0-doc/config/http.html) (`rejectSuspiciousURIs`, `allowBackslash`, manejo de `%2f` y `%5c`)
> - [OWASP CRS — `REQUEST-930-APPLICATION-ATTACK-LFI.conf`](https://github.com/coreruleset/coreruleset/blob/main/rules/REQUEST-930-APPLICATION-ATTACK-LFI.conf) (regla `930110` y el comentario sobre `..;/`)
> - Orange Tsai, *[Breaking Parser Logic](https://blog.orange.tw/posts/2018-08-breaking-parser-logic-take-your-path-normalization-off-and-pop-0days-out/)* (la investigación que sistematizó la discrepancia de normalización)

De vuelta al código, y al terreno donde incluir sí es ejecutar: los wrappers de PHP. [[05 - PHP wrappers I - php filter y disclosure de código]].
