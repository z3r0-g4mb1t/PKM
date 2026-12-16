---
tags:
  - Web/Red-Team
  - Joomla
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Dónde están de verdad las vulnerabilidades de Joomla (las extensiones), joomscan frente a nuclei, y el registro de acciones que casi nadie activa"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Joomla]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de Drupal]]"
Area: "[[Common Applications.base|Common Applications]]"
---

La [[01 - Ataques a Joomla|nota anterior]] lo apunta y conviene desarrollarlo, porque es lo que define la estrategia: <mark style="background: #FF5582A6;">Joomla acumula más de 400 CVEs y la gran mayoría están en **extensiones**, no en el core</mark>. Las RCE del core son raras; las de un componente de terceros, constantes.

Enumerar el core y parar ahí es el error que deja el hallazgo sin encontrar.

# Enumerar extensiones

Las extensiones de Joomla viven en rutas predecibles y declaran su versión en un XML:

```shell-session
# Componentes instalados (la superficie principal)
$ ffuf -w /usr/share/seclists/Discovery/Web-Content/CMS/joomla-plugins.fuzz.txt \
    -u http://dev.inlanefreight.local/FUZZ -mc 200,301,403 -t 20

# La versión exacta de un componente concreto
$ curl -s http://dev.inlanefreight.local/administrator/components/com_fields/fields.xml | grep -E '<version>|<name>'
```

| Ruta | Qué contiene |
| - | - |
| `/components/com_<nombre>/` | Parte pública del componente |
| `/administrator/components/com_<nombre>/` | <mark style="background: #FFB8EBA6;">Parte de administración, con su XML de manifiesto</mark> |
| `/modules/mod_<nombre>/` | Módulos |
| `/plugins/<grupo>/<nombre>/` | Plugins, agrupados por tipo |
| `/templates/<nombre>/templateDetails.xml` | Plantillas y su versión |
| `/administrator/manifests/files/joomla.xml` | La versión exacta del **core** |

Un **403** en estas rutas es tan informativo como un 200: <mark style="background: #8000E1A6;">significa que el directorio existe pero la configuración del servidor deniega el listado</mark>, lo que confirma la extensión instalada. El `robots.txt` por defecto de Joomla, que lista `/components/`, `/modules/`, `/plugins/` y `/libraries/`, es de hecho un mapa de dónde buscar.

Las versiones obtenidas se cruzan contra el [listado de extensiones vulnerables](https://vel.joomla.org/) que mantiene el propio proyecto, que es la fuente que ningún escáner consulta automáticamente.

# CVE-2023-23752 en detalle

Merece desarrollo porque es la más explotada y porque lo que filtra es más de lo que suele contarse:

```shell-session
$ curl -s "http://dev.inlanefreight.local/api/index.php/v1/config/application?public=true" | jq
$ curl -s "http://dev.inlanefreight.local/api/index.php/v1/users?public=true" | jq
```

Afecta a Joomla **4.0.0–4.2.7** y es una comprobación de autorización incorrecta en la API REST. <mark style="background: #FFB86CA6;">El primer endpoint devuelve la configuración de la aplicación: host, nombre, **usuario y contraseña de la base de datos**, prefijo de tablas y clave secreta</mark>. El segundo devuelve el listado de usuarios con sus correos.

Con las credenciales de la base de datos hay dos caminos según la red: conexión directa a MySQL si el puerto es alcanzable, o reutilización de esa contraseña contra el panel de administración y contra otros servicios — porque es muy frecuente que sea la misma.

> [!important]+
> Esta CVE es también un buen recordatorio de que <mark style="background: #ADCCFFA6;">la API REST de un CMS es una superficie distinta de su interfaz web</mark>, con su propia lógica de autorización. Joomla 4 introdujo la API y con ella esta clase de fallo. Comprobar `/api/index.php/v1/` existe como ruta es parte de la enumeración, no un extra.

# El factor de 2026: las ramas sin soporte

> [!danger]+
> <mark style="background: #FF5582A6;">El soporte de Joomla 3.10 terminó el 17 de agosto de 2023</mark> —3.10.12 fue su última versión estable— y el programa comercial de soporte extendido también ha finalizado. Joomla 3 fue la rama dominante durante años, así que la base instalada sin parches es enorme.
>
> Igual que con [[02 - Detección y arsenal de Drupal|Drupal 7]], la lectura para el informe es la misma: un Joomla 3.x no es "falta actualizar", es un sistema sin vía de parcheo que debe migrarse o retirarse. Y las vulnerabilidades descubiertas después de esa fecha en extensiones de Joomla 3 no reciben aviso, así que la ausencia de hallazgos de un escáner no dice nada.

# El arsenal, con su límite

| Herramienta | Qué responde | Límite |
| - | - | - |
| [`joomscan`](https://github.com/OWASP/joomscan) | Versión del core, componentes, ficheros y directorios expuestos | <mark style="background: #FFB8EBA6;">Proyecto de OWASP con poco mantenimiento</mark>: su base de componentes está desfasada |
| `droopescan scan joomla` | Versión y plugins | Base de datos de plugins limitada |
| `nuclei -tags joomla` | CVEs del core y endpoints expuestos | No cruza versiones de extensiones |
| `ffuf` con listas de Joomla | **Las extensiones que de verdad hay** | Da la ruta, no la versión |
| `curl` sobre los XML de manifiesto | La versión exacta de cada extensión | Manual |

```shell-session
$ joomscan -u http://dev.inlanefreight.local --enumerate-components
$ nuclei -u http://dev.inlanefreight.local -tags joomla -severity high,critical -sresp -srd ./ev
```

> [!warning]+
> El aviso sobre `joomscan` es importante porque sigue siendo la recomendación por defecto en todo el material de formación: <mark style="background: #8000E1A6;">su catálogo de componentes refleja el ecosistema de hace años</mark>, así que su enumeración encuentra lo clásico y se pierde lo que se instaló después. Da resultados, parece completo, y no lo es.
>
> El flujo que sí cubre el terreno: `joomscan` o `droopescan` para la base, `ffuf` con una lista actual de rutas de componentes para lo que falte, los XML de manifiesto para las versiones, y el listado de extensiones vulnerables de joomla.org para cruzarlas.

# Qué queda registrado

Aquí está la observación que más importa para los dos lados: <mark style="background: #FF5582A6;">Joomla trae un registro de acciones de usuario, pero el plugin que lo alimenta **no está activado en todas las instalaciones**</mark>.

| Fuente | Qué registra | Estado |
| - | - | - |
| *User Actions Log* (`#__action_logs`) | Logins, cambios de artículos, instalación de extensiones, cambios de plantilla | Plugin, no siempre activo |
| Log de errores de PHP | Errores del web shell y de los exploits fallidos | Según el servidor |
| Log de acceso del servidor web | Cada petición: el fuzzing de componentes es cientos de líneas | Siempre |
| `administrator/logs/` | Logs propios de Joomla según configuración | Según configuración |

Cuando el registro de acciones está activo, la edición de una plantilla —el vector de la [[01 - Ataques a Joomla|nota anterior]]— queda como un evento explícito, con el usuario, la plantilla y el fichero modificado. <mark style="background: #ADCCFFA6;">Es una de las acciones más visibles que se pueden hacer en Joomla</mark>, y eso conviene saberlo antes de hacerla, no después.

Cuando no lo está, el único rastro es el fichero modificado en disco y las peticiones en el log del servidor web.

> [!important]+
> Para el informe, por orden de valor: **activar el plugin de User Actions Log** y enviarlo fuera; **desactivar la edición de plantillas y ficheros desde el panel** (`Global Configuration → System → Allow template editing`, y el parámetro de ficheros), que elimina el vector principal de RCE post-autenticación de un plumazo; **2FA en el panel de administración**, que Joomla soporta de serie; y **restringir `/administrator/` por IP**, que es la medida que más ataques detiene y la más fácil de aplicar.
>
> La segunda es la que casi nadie aplica y la que más impacto tiene: si no se puede editar una plantilla desde el panel, una cuenta de administrador comprometida ya no es ejecución de código.

Siguiente CMS: [[00 - Descubrimiento y enumeración de Drupal|Drupal]].

> [!info]+ Fuentes
> - Fin de soporte de Joomla 3.10 (17 de agosto de 2023, última versión 3.10.12): [Joomla! CMS versions](https://docs.joomla.org/Joomla!_CMS_versions) y el [anuncio de soporte extendido](https://www.joomla.org/announcements/release-news/joomla-is-18-and-extended-security-support-for-joomla-3.html) · [Hoja de ruta oficial](https://developer.joomla.org/roadmap) para el estado de las ramas.
> - [Joomla! Vulnerable Extensions List](https://vel.joomla.org/), el listado oficial de extensiones vulnerables.
> - CVE-2023-23752: [aviso oficial 20230201 — Improper access check in webservice endpoints](https://developer.joomla.org/security-centre/878-20230201-core-improper-access-check-in-webservice-endpoints.html).
> - [Joomla — User Actions Log](https://docs.joomla.org/J4.x:User_Actions_Log) · [Global Configuration](https://docs.joomla.org/Help5.x:Site_Global_Configuration) para la edición de plantillas y ficheros · [Two-factor authentication](https://docs.joomla.org/J4.x:Two_Factor_Authentication).
> - [joomscan (OWASP)](https://github.com/OWASP/joomscan) · [droopescan](https://github.com/SamJoan/droopescan).
> - Consultado 2026-12-14.
