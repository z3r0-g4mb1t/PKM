---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
  - Evasion
  - Tipo/Deteccion
Descripción: "Qué registra el defensor cuando subes un fichero y ejecutas, qué dejan fuera las reglas reales, y por qué los bypasses clásicos de disable_functions ya no valen"
Fecha de actualización: 2026-12-15
Nota previa: "[[12 - Detección y metodología en entornos reales]]"
Nota siguiente: "[[14 - Prevención de File Upload Attacks]]"
Area: "[[File Upload.base|File Upload]]"
---

Un *file upload* explotado deja **cinco rastros** distintos, y cada uno vive en un sistema diferente. Conocerlos sirve para las dos direcciones: como atacante, para saber cuál es el que te va a quemar; como defensor, para saber cuál falta por cubrir.

| # | Huella | Dónde vive | Fidelidad |
| - | - | - | - |
| 1 | El `POST` multipart de la subida | `access.log` del web server, WAF | Baja: se confunde con tráfico legítimo |
| 2 | La **creación del fichero** en el webroot | EDR / auditd / Sysmon Event ID 11 | **Alta** |
| 3 | La petición **posterior** al fichero subido | `access.log` | Media |
| 4 | El **proceso hijo** del intérprete web | EDR / Sysmon Event ID 1 / auditd `execve` | **La más alta** |
| 5 | La conexión saliente de la *reverse shell* | Firewall, proxy, NetFlow, Sysmon Event ID 3 | Alta |

<mark style="background: #ADCCFFA6;">Los rastros 2 y 4 son los que de verdad detienen una operación</mark>. El 1 y el 3 son ruido salvo que alguien los correlacione, y es exactamente ahí donde se cuela casi todo.

# Desmontar una regla real

El material genérico dice "los SIEM detectan web shells". Vale la pena leer una regla concreta, porque **sus filtros son el mapa de evasión**. La de SigmaHQ para creación de web shell en Windows (`file_event_win_webshell_creation_detect.yml`, `level: medium`) se reduce a esto:

```yaml
selection_wwwroot_path:
    TargetFilename|contains: '\inetpub\wwwroot\'
selection_wwwroot_ext:
    TargetFilename|contains: ['.ashx', '.asp', '.ph', '.soap']
selection_htdocs_path:
    TargetFilename|contains: ['\www\', '\htdocs\', '\html\']
selection_htdocs_ext:
    TargetFilename|contains: '.ph'
filter_main_temp:
    TargetFilename|contains: ['\AppData\Local\Temp\', '\Windows\Temp\']
filter_main_system:
    Image: 'System'
filter_main_legitimate:
    TargetFilename|contains: '\xampp'
condition: (all of selection_wwwroot_* or all of selection_htdocs_*) and not 1 of filter_main_*
```

Leído como atacante, dice cuatro cosas muy concretas:

- **Solo cubre cuatro familias de rutas.** Un webroot en `D:\sites\app\public`, `C:\apps\portal\web` o cualquier ruta corporativa que no contenga `wwwroot`, `www`, `htdocs` ni `html` <mark style="background: #FF5582A6;">no dispara la regla en absoluto</mark>. Y eso es la norma, no la excepción, en despliegues reales.
- **`.ph` como patrón de extensión** cubre `.php`, `.phtml`, `.php5`… pero el bloque de Tomcat (`\webapps\ROOT` con `.jsp`, `.jsv`, `.jsw`) está **comentado** en la regla. Un JSP no la dispara.
- **`\xampp` está en la lista de exclusión**, para reducir falsos positivos en máquinas de desarrollo. Cualquier ruta que contenga esa cadena queda fuera.
- **Los temporales están excluidos**: `\AppData\Local\Temp\` y `\Windows\Temp\` se filtran porque *"FP when unpacking some executables in $TEMP"*. Ahí es donde aterriza el fichero antes de moverse al destino final, que es justo la ventana de la [[09 - Nombre de fichero y race conditions|race condition]].

> [!important]+ El patrón se generaliza
> No es que esta regla esté mal: es que <mark style="background: #8000E1A6;">toda regla basada en rutas y extensiones es un inventario, y un inventario siempre está incompleto</mark>. Antes de dar por "detectado" un vector, mira qué rutas están realmente cubiertas en el objetivo. Su `falsepositives` lo admite: *"Legitimate administrator or developer creating legitimate executable files in a web application folder"* — es decir, un desarrollador haciendo deploy genera el mismo evento, y por eso el `level` es `medium` y no `high`.

En el lado de logs web, el repositorio de Sigma tiene `web_path_traversal_exploitation_attempt.yml`, `web_win_webshells_in_access_logs.yml`, `web_webshell_regeorg.yml`, `web_java_payload_in_access_logs.yml` y `web_source_code_enumeration.yml`, entre otras. <mark style="background: #FFB8EBA6;">Lo que **no** hay en `rules/web/webserver_generic` es ninguna regla de *file inclusion*</mark>: ni LFI ni RFI. Es un hueco de cobertura real y vale la pena señalarlo en un informe de *purple team*.

# El rastro que no se evade: el proceso hijo

Las dos primeras huellas se pueden disimular. La cuarta, no — o al menos no con el payload clásico. <mark style="background: #FFB86CA6;">Cuando un `system()` dentro de una web shell ejecuta un comando, el EDR ve `php-fpm` (o `w3wp.exe`, `httpd`, `java`) lanzando `/bin/sh` o `cmd.exe`</mark>, y eso es una relación padre-hijo que en producción casi nunca es legítima.

```text
Sysmon EID 1 / auditd execve
  ParentImage: C:\Program Files\PHP\php-cgi.exe
  Image:       C:\Windows\System32\cmd.exe
  CommandLine: cmd.exe /c whoami
```

Es la detección de mayor fidelidad y la más barata de escribir, así que asúmela presente en cualquier objetivo con EDR. La consecuencia operativa: **el valor de la web shell ya no está en ejecutar comandos**, sino en lo que se puede hacer *dentro* del intérprete sin crear procesos — leer ficheros, consultar la base de datos, leer variables de entorno y credenciales, pivotar por SSRF interno, enumerar el filesystem. Una shell que nunca llama a `system()` sobrevive mucho más que una que lo llama una vez.

# `disable_functions`: lo que es y lo que no

El malentendido habitual es tratarlo como un sandbox. No lo es, y la documentación de PHP lo dice con todas las letras: *"This directive can be circumvented and should not be considered a sufficient security measure for shared hosting environments"*.

Lo que conviene saber con precisión:

| Hecho | Detalle |
| - | - |
| Ámbito | `INI_SYSTEM` solamente. *"This directive must be set in php.ini. It cannot be set in `httpd.conf`"* — ni con `ini_set()` en caliente |
| Alcance | *"Only internal functions can be disabled using this directive. User-defined functions are unaffected"* |
| Cambio en PHP 8.0 | *"As of PHP 8.0.0, disabling a function removes its definition, allowing userland to redefine it. Prior to PHP 8.0.0, disabling a function just prevented the function from being invoked"* |

Ese cambio de PHP 8 tiene una consecuencia práctica que rompe scripts de enumeración antiguos: <mark style="background: #FF5582A6;">`function_exists('system')` devuelve `false` cuando la función está deshabilitada</mark>, porque *"Disabled functions are now treated exactly like non-existent functions"*. Ya no se distingue "deshabilitada" de "no existe" desde userland, y la vía fiable es leer `ini_get('disable_functions')` directamente. (Que se puedan **redefinir** no da ejecución: redefinir `system` crea una función tuya con ese nombre, no te devuelve la del motor.)

## El estado real de los bypasses en 2026

Aquí es donde casi todo el material está desfasado, y conviene decirlo claro. El repositorio de referencia para los bypasses por corrupción de memoria —[`mm0r1/exploits`](https://github.com/mm0r1/exploits)— contiene cinco, y estos son sus rangos reales:

| Exploit | Bug PHP | Versiones afectadas |
| - | - | - |
| `php-concat-bypass` | #81705 | 7.3 – 8.1 |
| `php-filter-bypass` | #54350 | 7.0 – 8.0 |
| `php7-backtrace-bypass` | #76047 | 7.0 – 7.4 |
| `php7-gc-bypass` | #72530 | 7.0 – 7.3 |
| `php-json-bypass` | #77843 | 7.1 – 7.3 |

<mark style="background: #FF5582A6;">El último commit del repositorio es de enero de 2022, y ninguno de los cinco llega a PHP 8.2</mark>. En un objetivo con PHP 8.3 o 8.4 —lo normal hoy— no hay nada que probar ahí. Seguir recomendándolos como "el bypass de `disable_functions`" es exactamente el tipo de dato caducado que un informe senior no puede permitirse.

Lo que sí sigue vivo, por orden de probabilidad:

- **FFI.** `ffi.enable` es `INI_SYSTEM` con valores `true`, `false` o `preload`, y <mark style="background: #ADCCFFA6;">su valor por defecto es `preload`</mark>: restringido a la SAPI CLI y a ficheros precargados. Si alguien lo puso en `true` para la SAPI web, la extensión permite declarar e invocar `system()` de libc directamente, saltándose `disable_functions` por completo, porque la restricción opera sobre la clase `FFI`, no sobre las funciones de libc. El manual avisa: *"FFI is dangerous, since it allows to interface with the system on a very low level"*. Detalle fino que vale oro: *"The FFI API restrictions only affect the `FFI` class, but not overloaded functions of `FFI\CData` objects"*.
- **`putenv()` + `LD_PRELOAD`.** Sigue sin restricción documentada sobre qué variables se pueden fijar. Exige que `putenv` esté habilitado y que haya alguna función que lance un proceso hijo (típicamente `mail()` o `error_log()`), más capacidad de escribir el `.so`. Es la técnica de Chankro.
- **Inyección de configuración en PHP-FPM** vía `PHP_VALUE`/`PHP_ADMIN_VALUE` para fijar `auto_prepend_file`, cuando se puede hablar FastCGI directamente.
- **`Imagick` con `msl:`/`vid:`** para escribir ficheros arbitrarios sin funciones de ejecución, que enlaza con [[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell|el procesamiento server-side]].

> [!warning]+ Más cosas que PHP 8.0 cerró y que las guías siguen citando
> - `create_function()`: *"has been removed. Anonymous functions may be used instead"*.
> - `assert()` ya no evalúa cadenas: *"will no longer evaluate string arguments, instead they will be treated like any other argument"*. Adiós al clásico `assert($_GET['x'])`.
> - **`data://` ya no es escribible**: *"data:// stream wrappers are no longer writable, which matches the documented behavior"*.
> - Phar: *"Metadata associated with a phar will no longer be automatically unserialized"* — lo que estrecha mucho la deserialización vía `phar://`.
> - Y en PHP 8.5, `disable_classes` se **retiró** del todo.

# Antivirus en el flujo de subida

Lo habitual es ClamAV vía `clamd` o `clamscan`, a veces con reglas YARA cargadas, y en Windows el escaneo de Defender al escribir en disco (más AMSI si algo del flujo pasa por PowerShell o un script). Lo que hay que entender es **qué detecta**: firmas de web shells públicas. Una `c99.php`, una `r57`, una `b374k` o el `laudanum` sin tocar se marcan al instante. Un fichero PHP de cuatro líneas escrito a mano, no.

Para comprobar si hay escaneo **sin subir nada malicioso**, el fichero de prueba estándar [EICAR](https://www.eicar.org/download-anti-malware-testfile/) es la vía limpia: es una cadena inofensiva que todos los motores reconocen por acuerdo. Si la subida se rechaza o desaparece, hay AV en el flujo; si pasa, no lo hay. <mark style="background: #FFB8EBA6;">Documentar esa prueba en el informe es más valioso que subir una shell detectada y perder el acceso</mark>.

# Reducir la huella: lo que hace el atacante hoy

Ordenado por lo que más baja el riesgo:

1. **No crear procesos hijo.** Es el rastro 4, el de mayor fidelidad. Operar dentro del intérprete siempre que el objetivo lo permita.
2. **No dejar el fichero en disco.** `auto_prepend_file` vía configuración, *memory-resident* vía deserialización, o un segundo acceso que no toque el webroot. Si hay que escribir, hacerlo fuera de las rutas que las reglas inventarían.
3. **Nombre y extensión plausibles.** Un `.php` nuevo en el webroot es el rastro 2; un fichero que se parece a un asset del CMS y se accede con un `Referer` y un `User-Agent` coherentes se funde con el rastro 3.
4. **Una sola petición de validación.** Cada `whoami` de comprobación es un evento. Planificar qué se necesita saber y pedirlo de una vez.
5. **No usar shells públicas tal cual** — es el rastro que un AV sí ve.

> [!danger]+ Límite del ejercicio
> Todo lo anterior es **conocimiento de detección**: sirve para medir cobertura, escribir reglas que no se evaden con un cambio de ruta, y argumentar en un informe por qué una regla `medium` no cubre lo que su título promete. Aplicar evasión fuera de un alcance autorizado por escrito no es pentesting. En un ejercicio de *purple team*, lo correcto es <mark style="background: #FF5582A6;">avisar al equipo defensor de qué variante se va a lanzar y medir si salta</mark>, no ganar la partida sin que se enteren.

# Para el defensor

```text
1. Detección en ESCRITURA, no en extensión: fichero nuevo bajo CUALQUIER webroot real
   → inventaría los webroots del parque, no asumas \inetpub\wwwroot
2. Relación padre-hijo: php-fpm|httpd|w3wp|java|node → sh|bash|cmd|powershell  (alta fidelidad)
3. Correlación 2→3: fichero creado + primer acceso HTTP a ese mismo fichero en <24h
4. Integridad del webroot: FIM (AIDE, Tripwire, Wazuh) con alerta en creación
5. Webroot NO escribible por el usuario del web server; uploads fuera del webroot
6. Cobertura de File Inclusion: no existe regla Sigma genérica → escríbela tú
7. Salida de red del web server restringida por defecto (mata la reverse shell y el rastro 5)
```

> [!info]+ Fuentes
> - [php.net — `disable_functions`](https://www.php.net/manual/en/ini.core.php#ini.disable-functions) (ámbito `INI_SYSTEM`, advertencia de circunvención, cambio de PHP 8.0) · [FFI](https://www.php.net/manual/en/book.ffi.php) y [`ffi.enable`](https://www.php.net/manual/en/ffi.configuration.php) (default `preload`) · [Incompatibilidades de PHP 8.0](https://www.php.net/manual/en/migration80.incompatible.php) (`create_function`, `assert`, `data://`, Phar) · [`putenv()`](https://www.php.net/manual/en/function.putenv.php)
> - [SigmaHQ — `file_event_win_webshell_creation_detect.yml`](https://github.com/SigmaHQ/sigma/blob/master/rules/windows/file/file_event/file_event_win_webshell_creation_detect.yml) (regla citada) y el listado de [`rules/web/webserver_generic`](https://github.com/SigmaHQ/sigma/tree/master/rules/web/webserver_generic)
> - [`mm0r1/exploits`](https://github.com/mm0r1/exploits) (rangos de versión y última actividad) · [EICAR test file](https://www.eicar.org/download-anti-malware-testfile/)
> - [MITRE ATT&CK T1505.003 — Web Shell](https://attack.mitre.org/techniques/T1505/003/)

Con la huella mapeada, el cierre natural es el lado del que construye: [[14 - Prevención de File Upload Attacks]].
