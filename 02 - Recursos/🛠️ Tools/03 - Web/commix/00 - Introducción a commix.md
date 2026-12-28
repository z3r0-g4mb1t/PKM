---
tags:
  - Web/Red-Team
  - Command-Injection
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El sqlmap de la command injection, reescrito de cero en v4.2 Talos: qué técnicas implementa, qué cambió y por qué los tutoriales viejos ya no valen"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Detección y explotación con commix]]"
Area: "[[commix.base|commix]]"
---

<mark style="background: #ADCCFFA6;">[`commix`](https://github.com/commixproject/commix) (COMMand Injection eXploiter) es a la [[00 - Introducción a Command Injection|command injection]] lo que [[00 - Introducción a SQLMap|sqlmap]] es a la SQLi</mark>: automatiza la detección, la confirmación y la explotación, incluido el caso ciego. Su propio código se describe como *"Automated All-in-One OS Command Injection Exploitation Tool"*. Escrito por Anastasios Stasinopoulos, en desarrollo desde 2014.

Es, con diferencia, <mark style="background: #FFB86CA6;">la herramienta más viva de todo el arsenal de inyección</mark>: casi seis mil estrellas y una release mayor en diciembre de 2026, frente a un XCat dormido cuatro años o un `xxxpwn` archivado.

# Estado actual (verificado 2026-12-27)

| Dato | Valor |
| - | - |
| Última release | **v4.2 — nombre en clave "Talos"**, publicada **2026-12-20** |
| Versión en `master` | `VERSION_NUM = "4.3"`, `REVISION = "15"`, `STABLE_RELEASE = False` → `v4.3.dev15` |
| Estrellas | ~5.950 |
| Requisito | <mark style="background: #FF5582A6;">Python **3.7 o superior**</mark>; el resto de dependencias van incluidas |
| Directorio de salida | `.output/`, con `logs.txt` dentro |

> [!danger]+ v4.2 rompió la compatibilidad: desconfía de cualquier tutorial anterior a dic-2026
> Las notas de la release describen *"a ground-up rebuild"* y listan explícitamente como cambios incompatibles que **Python 3.7+ pasa a ser obligatorio** y que <mark style="background: #FF5582A6;">varias opciones de la CLI fueron renombradas, modificadas o eliminadas</mark>. La consecuencia práctica es incómoda y conviene asumirla antes de perder una hora: **los flags que aparecen en writeups, cheatsheets y cursos de 2023-2025 pueden no existir ya**.
>
> Lo que el propio README advierte, además: *"This project is in active development. Expect breaking changes between revisions."* Antes de copiar un comando de cualquier fuente —incluida esta nota—, contrástalo con `commix --help` de tu instalación.

# Las cuatro técnicas

El flag es `--technique=TECH`, con valor por defecto `'rbtf'` — las cuatro activas de serie:

| Letra | Técnica | Cuándo es la que funciona |
| - | - | - |
| `R` | **Results-based** | La salida del comando se refleja en la respuesta |
| `B` | **Boolean-based** | <mark style="background: #FFB86CA6;">No hay salida, pero la respuesta cambia</mark> según una condición |
| `T` | **Time-based** | Ni salida ni cambio: solo el retardo |
| `F` | **File-based** | El comando escribe su salida a un fichero del *web root* que luego se pide por HTTP |

> [!important]+ La técnica `F` es la que casi nadie entiende y la que salva casos
> *File-based* no es "leer ficheros": es <mark style="background: #8000E1A6;">redirigir la salida del comando a un fichero dentro del directorio servido por el servidor web y después **pedir ese fichero por HTTP**</mark>. Convierte una inyección totalmente ciega en una in-band, porque la salida vuelve por un segundo canal.
>
> Necesita dos cosas: que el proceso tenga permiso de escritura en el *web root* y que tú sepas cuál es. Lo segundo se le dice con `--web-root=/var/www/html` — y aquí es donde el `window.location` o el mensaje de error que te dio la ruta en la fase manual se vuelve oro. Sin `--web-root` correcto, la técnica falla y parece que no hay inyección.

La **inyección de código** es un eje aparte, no una técnica:

```shell-session
$ commix -u "http://target/x.php?p=1" --eval=php
```

`--eval=LANG` prueba *code injection* en vez de *command injection* — PHP, Python, Ruby, JavaScript, PowerShell, Perl y Lua según el README. <mark style="background: #FFB8EBA6;">La letra `e` de versiones antiguas ya no se acepta como técnica</mark>: eso es parte de lo que cambió en Talos.

# Lo que lo distingue de hacerlo a mano

| Capacidad | Por qué importa |
| - | - |
| **`--oob`** | Canal fuera de banda por HTTP(S) **y DNS**, para cuando no vuelve absolutamente nada |
| **`--proof`** | <mark style="background: #FFB86CA6;">Re-prueba un hallazgo antes de darlo por bueno</mark>: mata falsos positivos |
| `--threads` (máx. 10) | Acelera la extracción ciega, que es donde se va el tiempo |
| Shells propias | `reverse_tcp` y `bind_tcp`, promocionables a PTY completo con `--pty` |
| Cobertura de superficie | Parámetros GET/POST, cabeceras, cookies, cuerpos JSON/XML/GraphQL y módulo *shellshock* |
| Entradas | `-r` petición cruda, `--har`, OpenAPI, `-l` log de proxy, `-x` sitemap, `-m` lista |
| Salida reproducible | `curl` equivalente, y reportes JSON/CSV/HAR |
| `--tamper` | Evasión de filtros encadenable, en orden determinista |

> [!danger]+ `--oob` manda tus datos a un servidor de terceros por defecto
> El servidor out-of-band por defecto es el **público de `oast.fun` (interactsh)**. El propio proyecto lo advierte: los metadatos de interacción de tu objetivo **salen de tu red** salvo que uses `--oob-server`. <mark style="background: #FF5582A6;">En un engagement con acuerdo de confidencialidad, eso es una fuga de información del cliente a un tercero</mark> — nombres de host internos incluidos. Levanta tu propio `interactsh-server` y pásalo con `--oob-server`, o no uses `--oob`.

# Instalación

```shell-session
$ pipx install git+https://github.com/commixproject/commix
$ commix --version
```

```shell-session
$ git clone --depth 1 https://github.com/commixproject/commix.git
$ cd commix && python3 commix.py --help
```

Está en Kali y en Parrot, <mark style="background: #FFB8EBA6;">pero la versión empaquetada suele ir por detrás</mark> — y con v4.2 cambiando flags, esa diferencia ya no es cosmética. Clona o usa `pipx` si quieres la actual.

# Lo que no hace

| Expectativa | Realidad |
| - | - |
| Encontrar el punto de inyección por ti | Lo intenta, pero <mark style="background: #FF5582A6;">en contextos raros (JSON anidado, doble encoding, segundo orden) falla</mark> |
| Sustituir el análisis del contexto | No: si la entrada va a un `execve` con array, no hay shell y commix no lo arregla → [[11 - Argument injection\|argument injection]] |
| Ser silencioso | Al contrario: `--level=3` contra un objetivo con WAF es un baneo de IP |
| Decidir si hay vulnerabilidad | Un "no encontrado" no es un "no vulnerable" |

> [!important]+ El orden correcto
> <mark style="background: #8000E1A6;">Confirma el vector y el contexto a mano, y lanza commix **afinado al punto exacto**</mark> con `-p` y, si lo sabes, `--technique`. Un `commix` a ciegas contra todos los parámetros gasta cientos de peticiones, dispara el WAF y quema el objetivo. Mismo criterio que con [[01 - Detección de SQL Injection|sqlmap]]: la herramienta extrae, tú decides.

Siguiente: los flags que de verdad se usan y cómo leer su salida → [[01 - Detección y explotación con commix]].

> [!info]+ Fuentes
> Versión y constantes verificadas en [`src/utils/settings.py`](https://github.com/commixproject/commix/blob/master/src/utils/settings.py); release, nombre en clave y cambios incompatibles en la [API de releases de GitHub](https://api.github.com/repos/commixproject/commix/releases/latest); técnicas, requisitos y advertencias en el [README](https://github.com/commixproject/commix/blob/master/README.md) y la [wiki](https://github.com/commixproject/commix/wiki/Usage). Todo consultado el 2026-12-27.
