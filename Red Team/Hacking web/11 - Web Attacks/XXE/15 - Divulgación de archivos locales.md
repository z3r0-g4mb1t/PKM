---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XXE
Descripción: "Confirmar el parser con una entidad interna, leer ficheros con SYSTEM, y por qué php://filter dejó de ser solo una primitiva de lectura"
Fecha de actualización: 2026-12-11
Nota previa: "[[14 - Introducción a XXE]]"
Nota siguiente: "[[16 - XXE a RCE, SSRF y DoS]]"
Area: "[[XXE.base|XXE]]"
---
El ataque XXE base: una entidad externa que apunta a un fichero local, y un elemento del documento que se refleja en la respuesta. Es la variante *in-band*, la más directa y la que más rinde en un pentest —leer configuraciones, claves y código fuente—.

# Paso 1: confirmar el parser antes de atacarlo

<mark style="background: #ADCCFFA6;">La confirmación se hace con una entidad **interna**, que no toca el disco ni la red</mark>. Es una prueba limpia, silenciosa y concluyente, y hacerla primero evita diagnosticar mal un fallo.

Localiza qué elemento se refleja —si al enviar el formulario la respuesta muestra el valor de `<email>`, ese es el punto de salida— y sustitúyelo por una entidad propia:

```xml
<?xml version="1.0"?>
<!DOCTYPE email [
  <!ENTITY company "Inlane Freight">
]>
<root><email>&company;</email></root>
```

| Respuesta | Diagnóstico |
| - | - |
| `Inlane Freight` | <mark style="background: #FF5582A6;">El parser procesa tus entidades</mark>: el `DOCTYPE` llega y se interpreta |
| `&company;` literal | El valor se trata como texto: no hay resolución de entidades |
| Error de parseo | El `DOCTYPE` llega pero algo lo rechaza: mira el mensaje, puede ser *error-based* |
| Nada / respuesta genérica | Posible XXE ciego → [[18 - Exfiltración de datos ciega (OOB)\|OOB]] |

<mark style="background: #8000E1A6;">Separar "mi `DOCTYPE` llega" de "el parser resuelve recursos externos" es el valor de este paso</mark>: son dos configuraciones distintas, y muchos parsers permiten entidades internas mientras bloquean las externas. Si la interna funciona y la externa no, el hallazgo sigue siendo reportable —el parser procesa DTD del atacante— y además te dice que el camino es el *billion laughs*, no la lectura de ficheros.

> [!important]+ Si la petición no era XML
> Muchas APIs usan JSON por defecto pero **aceptan** XML. Cambia `Content-Type: application/json` por `application/xml` y convierte el cuerpo. Si ya venía un `DOCTYPE`, basta añadir la `ENTITY`; si no, añade el DTD completo. Cuesta una petición y destapa los XXE que nadie busca.

# Paso 2: leer ficheros

La tabla de objetivos por retorno, y qué respuesta significa qué, está condensada en [[21 - Playbook de XXE]].

```xml
<!DOCTYPE email [
  <!ENTITY company SYSTEM "file:///etc/passwd">
]>
```

```mermaid
flowchart LR
    A["ENTITY x SYSTEM<br>file:///etc/passwd"] --> B["Parser XML<br>del back-end"]
    B --> C["Resuelve la entidad:<br>lee el fichero"]
    C --> D["El valor se refleja<br>en el elemento email"]
    D --> E[("Contenido del fichero<br>en la respuesta")]
```

Los objetivos que de verdad pagan, por orden:

| Fichero | Qué da |
| - | - |
| `/etc/passwd` | Confirmación y lista de usuarios: el *canario*, no el objetivo |
| `/proc/self/environ` | <mark style="background: #FF5582A6;">Variables de entorno del proceso</mark>: credenciales de base de datos, claves de API, secretos del framework |
| `/proc/self/cmdline` | La línea de comandos completa, a menudo con rutas y flags reveladores |
| `/var/www/html/.env`, `config.php`, `settings.py` | Secretos de la aplicación |
| `~/.ssh/id_rsa`, `/root/.ssh/id_rsa` | Acceso por SSH: el camino más fiable de XXE a RCE |
| `~/.aws/credentials`, `~/.kube/config` | Credenciales de nube o de clúster |
| `/proc/self/cwd/<fichero>` | El directorio de trabajo cuando no sabes dónde está desplegada la app |

<mark style="background: #FFB8EBA6;">`/proc/self/environ` es el objetivo más infravalorado</mark>: en despliegues en contenedor, la configuración entera suele venir por variables de entorno, así que un solo fichero te da lo que buscarías en diez. Y `/proc/self/cwd/` resuelve el problema de no conocer la ruta de instalación.

Con lectura arbitraria confirmada, aplican las mismas técnicas de post-explotación que en [[01 - Local File Inclusion (LFI)|LFI y directory traversal]].

> [!important]+ Listado de directorios en Java
> En aplicaciones Java, apuntar una entidad a un **directorio** (`file:///var/www/html/`) devuelve con frecuencia el **listado** de su contenido en lugar de un error. Es la forma de explorar a ciegas antes de pedir ficheros concretos, y no existe equivalente en PHP. Java también acepta `jar://` y `netdoc://`, que amplían el alcance.

# Paso 3: leer código fuente

Leer el código convierte una caja negra en un [[Whitebox Pentesting.base|whitebox]] parcial. Pero pedir `index.php` directamente **falla**: si el fichero contiene `<`, `>` o `&`, <mark style="background: #FFB8EBA6;">rompe la estructura del XML y el parser aborta antes de devolver nada</mark>.

En PHP, el wrapper `php://filter` lo resuelve codificando el contenido en base64, que no tiene caracteres conflictivos:

```xml
<!DOCTYPE email [
  <!ENTITY company SYSTEM "php://filter/convert.base64-encode/resource=index.php">
]>
```

La respuesta trae el base64 del fichero. Para cualquier otro framework, el equivalente es el truco de `CDATA` de [[17 - Divulgación avanzada de archivos|la nota 17]].

> [!danger]+ `php://filter` ya no es solo lectura: CVE-2024-2961
> La actualización más importante de este tema desde que se escribió el material original. <mark style="background: #FF5582A6;">Charles Fol (Ambionics/LEXFO) demostró en mayo de 2024 que encadenar filtros de conversión de `php://filter` puede convertir una lectura arbitraria de ficheros en **ejecución de código**</mark>.
>
> El mecanismo: `CVE-2024-2961` es una escritura fuera de límites en la función `iconv()` de **glibc ≤ 2.39**, que se dispara al convertir a la codificación `ISO-2022-CN-EXT`. Los filtros de PHP llaman a `iconv()`, así que un `php://filter` con la cadena de conversiones adecuada corrompe el heap del proceso PHP de forma controlada hasta lograr ejecución. En palabras del propio Fol en oss-security: *cualquiera que pueda forzar a PHP a llamar a `iconv()` con parámetros controlados tiene RCE*.
>
> Qué significa para ti:
> - Un XXE —o un [[01 - Local File Inclusion (LFI)\|LFI]], o cualquier primitiva que alimente `php://filter`— <mark style="background: #FFB86CA6;">deja de ser `High` por lectura de ficheros y pasa a ser candidato a `Critical` por RCE</mark> si el objetivo es PHP sobre glibc sin parchear.
> - **Límite práctico**: la cadena de filtros crece enormemente y suele exceder los límites de tamaño de petición de los servidores HTTP, así que no es trivial sobre cualquier endpoint —y menos a través de un XXE, donde el payload va dentro de un atributo de entidad—.
> - Para el informe: comprueba y documenta la versión de glibc si puedes leerla (`/proc/version`, el banner de la distribución), porque decide si el escalado es real o teórico.
>
> Fuentes: [serie de tres partes en blog.lexfo.fr](https://blog.lexfo.fr/iconv-cve-2024-2961-p1.html) · [hilo de oss-security, mayo 2024](https://openwall.com/lists/oss-security/2024/05/27/6) · [Red Hat — CVE-2024-2961](https://access.redhat.com/security/cve/CVE-2024-2961)

> [!info]+ Esquemas que amplían el alcance
> Además de `file://` y `php://filter`: `http://` y `https://` para [[16 - XXE a RCE, SSRF y DoS|SSRF]], `ftp://`, `data://`, y en Java `jar://` y `netdoc://`. El conjunto disponible depende del parser, y probarlos uno a uno es parte del reconocimiento: cada esquema soportado es una capacidad distinta.

Cuando ni el reflejo ni estos trucos funcionan, el camino son las [[17 - Divulgación avanzada de archivos|técnicas avanzadas]] o la [[18 - Exfiltración de datos ciega (OOB)|exfiltración ciega]]. Antes, hasta dónde llega el impacto: [[16 - XXE a RCE, SSRF y DoS]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — Exploiting XXE to retrieve files](https://portswigger.net/web-security/xxe#exploiting-xxe-to-retrieve-files)
> - [Charles Fol — *Iconv, set the charset to RCE*](https://blog.lexfo.fr/iconv-cve-2024-2961-p1.html) (partes 1–3) — el mecanismo completo de CVE-2024-2961.
> - [PayloadsAllTheThings — XXE Injection](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/XXE%20Injection)
> - [HackTricks — XXE](https://book.hacktricks.xyz/pentesting-web/xxe-xee-xml-external-entity)
> - HTB Academy — *Web Attacks* (módulo base, 2021)
