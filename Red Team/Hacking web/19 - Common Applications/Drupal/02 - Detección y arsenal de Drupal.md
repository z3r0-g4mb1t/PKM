---
tags:
  - Web/Red-Team
  - Drupal
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Fingerprint de versión sin CHANGELOG, droopescan frente a nuclei, la superficie real de módulos contribuidos y qué registra Drupal de cada acción"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Drupal]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de Tomcat]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Dos cosas que la [[00 - Descubrimiento y enumeración de Drupal|nota de enumeración]] deja apuntadas y que merecen desarrollo: <mark style="background: #ADCCFFA6;">cómo se obtiene la versión cuando `CHANGELOG.txt` está bloqueado</mark>, y dónde está la superficie real de Drupal en 2026 — que no es el core.

# Fingerprint de versión sin `CHANGELOG.txt`

Las instalaciones modernas bloquean `CHANGELOG.txt` y `README.txt`, pero la versión sigue siendo deducible por cuatro vías:

| Vía | Cómo |
| - | - |
| `/core/CHANGELOG.txt` | En Drupal 8+ el fichero se movió a `/core/`, y a veces solo se bloqueó la ruta antigua |
| Ficheros de módulo del core | `/core/modules/<m>/<m>.info.yml` declara `version:` y `core_version_requirement:` |
| *Hash* de activos estáticos | `/core/assets/vendor/...` y los `?v=` de CSS/JS cambian entre versiones |
| Cabecera `X-Generator` | <mark style="background: #FFB8EBA6;">Drupal 8+ la emite salvo que se desactive</mark> |

```shell-session
$ curl -sI http://drupal.inlanefreight.local/ | grep -iE 'x-generator|x-drupal'
X-Generator: Drupal 10 (https://www.drupal.org)
X-Drupal-Cache: HIT
X-Drupal-Dynamic-Cache: MISS

$ curl -s http://drupal.inlanefreight.local/core/CHANGELOG.txt | head -3
$ curl -s http://drupal.inlanefreight.local/core/modules/system/system.info.yml
```

<mark style="background: #8000E1A6;">`X-Drupal-Cache` y `X-Drupal-Dynamic-Cache` son además un fingerprint fiable del propio Drupal</mark> aunque se haya quitado el `X-Generator` y el tema sea completamente personalizado: son cabeceras de su capa de caché interna y casi nadie las elimina.

# La superficie real: módulos contribuidos

Aquí está el cambio de perspectiva que la mayoría del material no hace. <mark style="background: #FF5582A6;">Las vulnerabilidades críticas de Drupal en los últimos años están en los **módulos contribuidos**, no en el core</mark>, exactamente igual que en [[03 - Explotación de plugins vulnerables|WordPress con sus plugins]]. El core de Drupal tiene un equipo de seguridad serio y un historial razonable; los 50.000 módulos de la comunidad, no.

```shell-session
# droopescan enumera módulos y temas por fuerza bruta de rutas conocidas
$ droopescan scan drupal -u http://drupal.inlanefreight.local -t 16

# Comprobación manual de un módulo concreto y su versión
$ curl -s http://drupal.inlanefreight.local/modules/contrib/views/views.info.yml
$ curl -s http://drupal.inlanefreight.local/modules/contrib/webform/LICENSE.txt -o /dev/null -w '%{http_code}\n'
```

Los `.info.yml` de cada módulo declaran su versión exacta, y esa es la que hay que cruzar contra los [avisos de seguridad de Drupal](https://www.drupal.org/security/contrib), que se publican **por módulo**. <mark style="background: #FFB86CA6;">Un sitio con el core en la última versión y quince módulos sin actualizar es el caso normal</mark>.

# El factor que domina 2026: Drupal 7 en fin de vida

> [!danger]+
> <mark style="background: #FF5582A6;">Drupal 7 alcanzó su fin de vida el **5 de enero de 2025**</mark>. Desde esa fecha, el equipo de seguridad de Drupal **no publica avisos** ni para el core 7 ni para sus módulos y temas contribuidos.
>
> La consecuencia para un pentest es doble y conviene decirla con claridad en el informe:
>
> 1. Cualquier Drupal 7 encontrado es **permanentemente vulnerable**: no hay parche posible salvo el programa comercial de soporte extendido. No es un hallazgo de "falta actualizar", es uno de "este sistema debe migrarse o retirarse".
> 2. Las vulnerabilidades que se descubran desde 2025 en módulos de Drupal 7 **no reciben CVE ni aviso**, así que ni los escáneres ni las plantillas de nuclei las conocen. <mark style="background: #8000E1A6;">La ausencia de hallazgos en un Drupal 7 no significa nada</mark>.
>
> Y la base instalada es grande: Drupal 7 fue el estándar de facto durante una década en administración pública y universidades, con sitios que nadie ha tocado desde entonces.

# El arsenal, con su límite

| Herramienta | Qué responde | Límite |
| - | - | - |
| [`droopescan`](https://github.com/SamJoan/droopescan) | Versión aproximada, módulos y temas, URL de login | Enumera por diccionario: solo encuentra lo conocido |
| `nuclei -tags drupal` | CVEs de core y configuraciones expuestas | No cruza versiones de módulos contribuidos |
| `nmap --script http-drupal-enum` | Módulos y temas dentro de un escaneo | Más lento y menos completo que droopescan |
| `curl` sobre `.info.yml` | <mark style="background: #ADCCFFA6;">La versión **exacta** de un módulo</mark> | Manual, uno a uno |
| Metasploit (`drupal_drupalgeddon2`, `drupal_drupageddon`) | Explotación de las CVE de core | Solo las históricas |

```shell-session
$ droopescan scan drupal -u http://drupal.inlanefreight.local
$ nuclei -u http://drupal.inlanefreight.local -tags drupal -severity high,critical -sresp -srd ./ev
```

> [!important]+
> El flujo correcto, y el orden importa: <mark style="background: #FFB8EBA6;">`droopescan` primero para el inventario, `curl` sobre los `.info.yml` de lo que encuentre para fijar versiones exactas, y los avisos de drupal.org después</mark>. Lanzar nuclei primero da la falsa sensación de haber cubierto el terreno cuando solo se ha mirado el core.

# Qué queda registrado

Drupal escribe su registro de eventos en la base de datos (tabla `watchdog`, módulo *Database Logging*), visible en `/admin/reports/dblog`:

| Acción | Qué aparece |
| - | - |
| Intentos de login fallidos | Tipo `user`, con el nombre probado y la IP |
| Activación de un módulo | <mark style="background: #FF5582A6;">Tipo `system`, con el nombre del módulo</mark> |
| Instalación de un módulo nuevo | Tipo `update` / `system` |
| Errores de PHP | Tipo `php`, con el fichero y la línea |
| Páginas no encontradas | Tipo `page not found`: el registro del fuzzing de rutas |

Dos observaciones operativas:

<mark style="background: #8000E1A6;">El tipo `page not found` convierte cualquier enumeración de rutas en entradas registradas</mark>, una por ruta probada. Un `droopescan` completo deja cientos de líneas en `watchdog` con la misma IP y marca de tiempo contigua — es, con diferencia, el rastro más visible de toda la fase de enumeración, y aparece en el panel que el administrador ve al entrar.

Y el registro está **en la base de datos**, lo que significa que un acceso con la cuenta de administrador puede borrarlo desde la propia interfaz (`/admin/reports/dblog` tiene un botón de limpieza). Eso es manipulación de evidencia: no se hace en un engagement, y conviene saber que el cliente debería tener el log replicado fuera (el módulo *Syslog* del core lo envía al syslog del sistema, y es lo que hay que recomendar).

Drupal 7 además tiene bloqueo por intentos fallidos (*Flood control*) con un límite por cuenta y por IP, lo que registra y frena el *spraying*.

Siguiente aplicación, el servidor de aplicaciones Java por excelencia: [[00 - Descubrimiento y enumeración de Tomcat|Tomcat]].

> [!info]+ Fuentes
> - Fin de vida de Drupal 7: [PSA-2025-01-06](https://www.drupal.org/psa-2025-01-06) (confirma el 5 de enero de 2025 y que el equipo de seguridad deja de publicar avisos para el core 7 y sus módulos y temas contribuidos) y el [anuncio previo PSA-2023-06-07](https://www.drupal.org/psa-2023-06-07).
> - [Drupal — Contributed project security advisories](https://www.drupal.org/security/contrib), publicados por módulo.
> - [Drupal — Database Logging (dblog)](https://www.drupal.org/docs/administering-a-drupal-site/log-messages) y el [módulo Syslog](https://www.drupal.org/docs/8/core/modules/syslog) · [Flood control](https://www.drupal.org/docs/administering-a-drupal-site/user-login-flood-control).
> - [droopescan](https://github.com/SamJoan/droopescan) · [nuclei](https://github.com/projectdiscovery/nuclei).
> - Consultado 2026-12-14.
