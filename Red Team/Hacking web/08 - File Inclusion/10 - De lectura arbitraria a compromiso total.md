---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Inclusion
Descripción: "Qué leer y en qué orden cuando tienes lectura arbitraria pero no ejecución: del fingerprint del proceso a los secretos que firman sesiones"
Fecha de actualización: 2026-12-15
Nota previa: "[[09 - Log Poisoning y envenenamiento de sesiones]]"
Nota siguiente: "[[11 - Detección y fuzzing automatizado]]"
Area: "[[File Inclusion.base|File Inclusion]]"
---

Una lectura arbitraria de ficheros sin RCE se triangula como "Medium" en el 90 % de los informes, y casi siempre es un error de quien lo reporta, no del triador. <mark style="background: #ADCCFFA6;">La lectura arbitraria no es una vulnerabilidad de severidad fija: es una **capacidad**, y su severidad la decide lo que demuestres alcanzar con ella</mark>. La diferencia entre un `/etc/passwd` y una clave que firma las sesiones de todos los usuarios son dos peticiones.

Esta nota es el orden de esas peticiones. Importa porque el presupuesto de peticiones es limitado —cada una es un evento en el log— y porque leer al azar es la forma más rápida de gastar un hallazgo.

# Paso 0: caracterizar la primitiva antes de usarla

Antes de pedir nada valioso, hay que saber qué puedes pedir. Cinco preguntas, cinco peticiones:

| Pregunta | Cómo se responde |
| - | - |
| ¿Acepta rutas **absolutas**? | `/etc/passwd` a secas. Si funciona, olvídate del traversal |
| ¿Hay un **prefijo** fijo? | Un error verboso lo revela; si no, compara `foo` con `../foo` |
| ¿Se **añade una extensión**? | Pide un fichero que sabes que existe, con y sin su extensión |
| ¿Qué **profundidad** necesitas? | Sube de uno en uno hasta que `/etc/passwd` responda |
| ¿Devuelve **binario** intacto? | Pide `/bin/ls`; si se corta o se corrompe, los ficheros grandes están fuera |

El último punto decide la estrategia completa: <mark style="background: #FFB8EBA6;">una primitiva que trunca o que solo refleja texto imprimible descarta de entrada las claves privadas largas y los volcados de memoria</mark>, y obliga a priorizar ficheros de configuración cortos.

# Paso 1: `/proc` para orientarse

En Linux, `/proc` es el mapa del proceso que está leyendo por ti, y su valor es que **no necesitas saber nada del despliegue** para empezar.

| Ruta | Qué da | Nota de la man page |
| - | - | - |
| `/proc/self/environ` | Variables de entorno del proceso web: `DB_PASSWORD`, `AWS_*`, `SECRET_KEY`, rutas del despliegue | *"contains the initial environment that was set when the currently executing program was started via `execve(2)`"* |
| `/proc/self/cmdline` | Línea de comandos completa: binario, flags, fichero de configuración | *"holds the complete command line for the process, unless the process is a zombie"* |
| `/proc/self/maps` | Regiones de memoria mapeadas y sus permisos; revela rutas de librerías y del propio binario | *"A file containing the currently mapped memory regions and their access permissions"* |
| `/proc/self/fd/N` | Los ficheros abiertos ahora mismo, incluidos logs y sockets | Son *symlinks*: *"named by its file descriptor, and which is a symbolic link to the actual file"* |
| `/proc/version`, `/etc/os-release` | Kernel y distribución, para buscar escaladas locales | — |

> [!warning]+ Dos precisiones que casi todas las guías omiten
> **`environ` no es de lectura libre.** La man page dice: *"Permission to access this file is governed by a ptrace access mode `PTRACE_MODE_READ_FSCREDS` check"*. Por eso <mark style="background: #FF5582A6;">`/proc/self/environ` funciona —es el propio proceso— pero `/proc/1234/environ` de otro proceso normalmente **no**</mark>, salvo que corra con las mismas credenciales. El "barrido de PIDs" que recomiendan muchos *cheatsheets* fracasa por esto, no por mala suerte.
>
> **Los descriptores tampoco son gratis.** La man page de `fd` trae su propio ejemplo de que el permiso del inodo sigue aplicando: `cat /proc/self/fd/0` devuelve *"Permission denied"* bajo `sudo -u nobody`. Tener el descriptor no equivale a poder leer lo que apunta.
>
> Y el formato: tanto `environ` como `cmdline` separan sus entradas con **bytes nulos** (*"The entries are separated by null bytes (`'\0'`)"*). Si la respuesta parece una sola cadena pegada, no está corrupta: hay que convertir los `\0` en saltos de línea.

Dos ficheros más, que responden la pregunta "¿dónde estoy?": `/proc/self/mountinfo` y la existencia de `/.dockerenv`. <mark style="background: #8000E1A6;">Si estás en un contenedor, cambia todo el plan</mark>: los ficheros del host no están, pero aparecen rutas que en un servidor normal no existen.

# Paso 2: los secretos del framework

Es el salto de "leo ficheros" a "soy cualquier usuario". Cada framework guarda una clave maestra, y su documentación oficial dice para qué sirve — que es justo el argumento de impacto que necesita el informe.

| Framework | Secreto | Qué dice la documentación oficial |
| - | - | - |
| **Django** | `SECRET_KEY` en `settings.py` | *"Running Django with a known `SECRET_KEY` defeats many of Django's security protections"* y *"can lead to privilege escalation and remote code execution vulnerabilities"* |
| **Flask** | `SECRET_KEY` | *"used for securely signing the session cookie and can be used for any other security related needs by extensions or your application"* |
| **Rails** | `secret_key_base` | *"The encryption key, as well as the verification key used for signed cookies, is derived from the `secret_key_base` configuration value"* |
| **Laravel** | `APP_KEY` en `.env` | *"every cookie, including session cookies, are encrypted by Laravel"* |
| **ASP.NET** | `machineKey` en `web.config` | Firma y cifra el ViewState |

<mark style="background: #FFB86CA6;">La redacción de Django es la más contundente y la más citable</mark>: es el propio vendor diciendo que una clave conocida lleva a escalada de privilegios y ejecución remota. Cuando un triador discute la severidad de una lectura arbitraria que expone `settings.py`, esa frase cierra la conversación.

El mecanismo, en los cuatro casos, es el mismo: la cookie de sesión está **firmada** (o cifrada) con esa clave, no almacenada en servidor. Con la clave en la mano se forja una cookie con el identificador de usuario que quieras, sin tocar la base de datos. El detalle de cómo se construye cada una, por framework, está en [[05 - Internals de framework II - Django, Flask y Rails|internals de Django, Flask y Rails]] y [[06 - Internals de framework III - Node, Laravel y .NET|internals de Node, Laravel y .NET]] — aquí interesa solo **qué fichero pedir**:

```text
Django    → settings.py · .env · local_settings.py · <proyecto>/settings/production.py
Flask     → app.py · config.py · instance/config.py · .env
Rails     → config/master.key · config/credentials.yml.enc · config/secrets.yml
Laravel   → .env  (y storage/logs/laravel.log, que a menudo filtra la propia .env en un stack trace)
ASP.NET   → web.config · appsettings.json · appsettings.Production.json
Node      → .env · config/default.json · ecosystem.config.js
Spring    → application.properties · application.yml · /WEB-INF/classes/application.yml
```

# Paso 3: credenciales que salen de la aplicación

Si la clave del framework no está o no basta, el siguiente escalón es salir de la web hacia la infraestructura.

| Objetivo | Ruta | Comentario |
| - | - | - |
| **Kubernetes** | `/var/run/secrets/kubernetes.io/serviceaccount/token` | Token proyectado de la *ServiceAccount*; el montaje automático es el comportamiento por defecto, del que hay que **optar por salir** explícitamente |
| **AWS** | `~/.aws/credentials` y `~/.aws/config` | La doc del CLI: las credenciales van *"in a local file named `credentials`, in a folder named `.aws` in your home directory"*. Se pueden desplazar con `AWS_SHARED_CREDENTIALS_FILE` |
| **GCP** | `$HOME/.config/gcloud/application_default_credentials.json` | Ruta verbatim de la documentación. En Windows: `%APPDATA%\gcloud\application_default_credentials.json` |
| **SSH** | `~/.ssh/id_rsa`, `id_ed25519`, `authorized_keys`, `known_hosts` | `known_hosts` es un mapa de la red interna si no está *hasheado* |
| **Git** | `.git/config`, `.git-credentials`, `.netrc` | Tokens de CI y URLs de repositorios privados |
| **Base de datos** | `~/.my.cnf`, `~/.pgpass`, `/var/lib/<app>/db.sqlite3` | El SQLite completo es compromiso total si la primitiva devuelve binario |

El `home` del usuario del servicio no siempre es `/root`: `/var/www`, `/home/app`, `/home/ubuntu`, `/nonexistent`. <mark style="background: #FFB8EBA6;">`/etc/passwd` te lo dice exactamente</mark>, y por eso sigue siendo la primera petición útil aunque su contenido en sí ya no valga nada.

# Paso 4: de lectura a ejecución

Con lo anterior en la mano, las vías de vuelta a RCE desde una lectura arbitraria, en orden de fiabilidad:

1. **Credenciales reutilizadas** — la clave de BD que vale para SSH, el token de CI que permite empujar un workflow. Es la más común y la menos "técnica".
2. **Firmar lo que el servidor deserializa** — con `secret_key_base` o `machineKey`, una cookie o un ViewState manipulado entra por la puerta grande. Es la cadena de [[Deserialización.base|deserialización]].
3. **Volver a PHP** — si el objetivo es PHP, la lectura arbitraria casi nunca se queda ahí: [[06 - PHP wrappers II - RCE y filter chains|filter chains]], [[09 - Log Poisoning y envenenamiento de sesiones|log y session poisoning]], o combinar con [[08 - LFI + File Upload a RCE|un upload]].
4. **Leer el código y buscar el siguiente bug** — una lectura arbitraria convierte el ejercicio en *whitebox*. El código fuente es el objetivo más infravalorado de todos, y lo que se hace con él está en [[01 - Taint tracking manual - de la source al sink|taint tracking manual]].

> [!tip]+ El argumento de severidad, para el informe
> No escribas "puedo leer `/etc/passwd`". Escribe la cadena: <mark style="background: #FF5582A6;">*"lectura arbitraria → `settings.py` → `SECRET_KEY` → cookie de sesión forjada para el usuario administrador → acceso autenticado al panel"*</mark>, y demuéstrala con el usuario de prueba que te dieron, no con uno real. Es la diferencia entre un Medium y un Critical, y no depende de encontrar nada más: depende de haber leído los ficheros correctos y en el orden correcto.

# Objetivos en Windows

Cuando el `Server:` dice IIS, la lista cambia entera:

```text
C:\Windows\win.ini                                  oráculo de lectura
C:\inetpub\wwwroot\web.config                        machineKey, cadenas de conexión
C:\inetpub\logs\LogFiles\W3SVC1\u_ex*.log            logs (y candidato a poisoning)
C:\Windows\Panther\Unattend.xml                      credenciales de despliegue, a veces en claro
C:\Windows\System32\inetsrv\config\applicationHost.config   configuración completa de IIS
C:\Users\<user>\.aws\credentials                     mismo patrón que en Linux
C:\ProgramData\<app>\                                config de servicios de terceros
```

`applicationHost.config` es el equivalente de `/proc/self/cmdline` en este mundo: te da el mapa completo de sitios, rutas físicas y *application pools* del servidor, y con él dejas de adivinar rutas.

> [!danger]+ Lo que no se lee en un encargo
> Datos personales de usuarios reales, volcados de base de datos con PII, correo, y ficheros de clientes. <mark style="background: #FF5582A6;">Demuestra la **capacidad** con un fichero neutro</mark> (`/etc/hostname`, un `web.config` cuyos secretos redactas en el informe) y describe lo demás como alcanzable sin alcanzarlo. En bug bounty, extraer datos reales es la vía rápida a que el programa cierre el informe y el acceso.

> [!info]+ Fuentes
> - man-pages de Linux: [`proc_pid_environ(5)`](https://man7.org/linux/man-pages/man5/proc_pid_environ.5.html), [`proc_pid_cmdline(5)`](https://man7.org/linux/man-pages/man5/proc_pid_cmdline.5.html), [`proc_pid_fd(5)`](https://man7.org/linux/man-pages/man5/proc_pid_fd.5.html), [`proc_pid_maps(5)`](https://man7.org/linux/man-pages/man5/proc_pid_maps.5.html) (contenido, separador NUL y el check `PTRACE_MODE_READ_FSCREDS`)
> - [Django — `SECRET_KEY`](https://docs.djangoproject.com/en/stable/ref/settings/#secret-key) · [Flask — Configuration](https://flask.palletsprojects.com/en/stable/config/) · [Rails — Security Guide](https://guides.rubyonrails.org/security.html) · [Laravel — Encryption](https://laravel.com/docs/12.x/encryption)
> - [Kubernetes — Configure Service Accounts](https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/) (ruta del token proyectado) · [AWS CLI — Configuration files](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-files.html) · [Google — Application Default Credentials](https://docs.cloud.google.com/docs/authentication/application-default-credentials) (rutas verbatim)

Con el catálogo de objetivos claro, lo que falta es encontrar el parámetro vulnerable de forma sistemática en vez de a mano: [[11 - Detección y fuzzing automatizado]].
