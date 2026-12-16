---
tags:
  - Web/Red-Team
  - GitLab
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Tres niveles de visibilidad de repositorio, la versión que sí se puede obtener sin autenticar, y por qué el objetivo no es el RCE sino los secretos"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Enumeración y ataques a osTicket]]"
Nota siguiente: "[[01 - Ataques a GitLab]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">GitLab es una plataforma de repositorios Git con wiki, seguimiento de incidencias y CI/CD integrado</mark> (Ruby on Rails, Go y Vue). Un GitLab comprometido es acceso al **código fuente, los secretos y los pipelines de despliegue** de la organización — y eso lo convierte en objetivo de cadena de suministro, no solo en un host más.

<mark style="background: #FFB86CA6;">El error estratégico más común es ir directo al RCE</mark>. GitLab acumula cientos de CVEs y es tentador, pero el valor está en el contenido: una cuenta de solo lectura sobre los repositorios correctos suele dar más —credenciales de nube, claves SSH, tokens de despliegue— que una shell como el usuario `git`.

# Los tres niveles de visibilidad

GitLab clasifica cada proyecto y grupo en uno de tres niveles, y entenderlos define la estrategia:

| Nivel | Quién lo ve |
| - | - |
| **Público** | Cualquiera, **sin autenticar** |
| **Interno** | <mark style="background: #FF5582A6;">Cualquier usuario autenticado de la instancia</mark> |
| **Privado** | Solo los miembros explícitos |

El nivel interno es el que hace valiosa cualquier cuenta: <mark style="background: #8000E1A6;">registrar una cuenta cualquiera —o comprometer la del becario— abre todos los proyectos internos de golpe</mark>, que en muchas organizaciones son la mayoría. No hace falta ser administrador ni miembro de nada.

# Fingerprinting y versión

```shell-session
# La página de login, inconfundible
$ curl -s http://gitlab.inlanefreight.local:8081/users/sign_in | grep -i 'gitlab'

# Endpoints de salud, normalmente accesibles
$ curl -s http://gitlab.inlanefreight.local:8081/-/readiness
$ curl -s http://gitlab.inlanefreight.local:8081/-/manifest.json

# La versión por API: requiere token
$ curl -s --header "PRIVATE-TOKEN: $TOKEN" http://gitlab:8081/api/v4/version
{"version":"16.5.1","revision":"a1b2c3d"}
```

> [!important]+
> La versión exacta **no** se expone sin autenticar —ni `/help` ni `/api/v4/version` responden a anónimos—, y eso es una decisión deliberada de GitLab. <mark style="background: #FFB8EBA6;">Lo que sí queda es una huella aproximada</mark>: los nombres de los ficheros de activos estáticos (con *hash* de contenido) y el contenido de `/-/manifest.json` cambian entre versiones, así que comparándolos contra una instalación de referencia se acota la rama.
>
> La conclusión práctica: <mark style="background: #FF5582A6;">sin versión confirmada, lanzar exploits a ciegas es mala idea en GitLab</mark> — varios de sus exploits de RCE son destructivos o dejan la instancia en estado inconsistente. La vía correcta es conseguir primero una cuenta, y con ella la versión; y una vez dentro, el contenido suele hacer innecesario el exploit.

# Enumeración sin credenciales

**1. Proyectos públicos.** `/explore` y la API lista lo accesible sin login:

```shell-session
$ curl -s "http://gitlab:8081/api/v4/projects?visibility=public&per_page=100" | jq -r '.[] | "\(.path_with_namespace)\t\(.web_url)"'
```

Merece peinarlos entero, **incluido el historial**: un secreto borrado en un commit posterior sigue estando en el objeto antiguo.

**2. Registro abierto.** Muchas instancias exigen correo corporativo y aprobación de un administrador; otras <mark style="background: #FFB86CA6;">permiten registrarse a cualquiera</mark>. Si se puede, es el camino más limpio: una cuenta legítima abre todo el nivel interno.

**3. Enumeración de usuarios.** `/users/sign_up` distingue qué nombres y correos existen:

```text
"root"  → Username has already been taken
         Email has already been taken
```

<mark style="background: #FF5582A6;">Funciona aunque el registro esté deshabilitado</mark>, porque la página de validación sigue respondiendo. GitLab no considera esto una vulnerabilidad y lo declara explícitamente en su programa de divulgación, así que no es un hallazgo reportable por sí mismo — pero sí es el insumo de la fase de credenciales.

También hay enumeración por API cuando los perfiles son públicos:

```shell-session
$ curl -s "http://gitlab:8081/api/v4/users?username=root" | jq '.[0] | {id,username,name,state}'
```

Con la lista de usuarios → [[06 - Password spraying, stuffing y defaults|password spraying]] controlado o reutilización de credenciales filtradas. El **2FA no está activado por defecto**, y el bloqueo por intentos fallidos es de **10 intentos / 10 minutos**, lo que obliga a espaciar el *spraying*.

# Versión → CVE

| CVE | Versiones | Qué da |
| - | - | - |
| **CVE-2023-7028** | 16.1–16.1.5, 16.2–16.2.8, 16.3–16.3.6, 16.4–16.4.4, 16.5–16.5.5, 16.6–16.6.3, 16.7–16.7.1 | <mark style="background: #FF5582A6;">Toma de control de cuenta: el correo de restablecimiento se envía a una dirección no verificada</mark> |
| **CVE-2021-22205** | ≤ 13.10.2 | RCE sin autenticar vía ExifTool |
| **CVE-2020-10977** | < 12.9.1 | Lectura de ficheros, encadenable a RCE |
| **CVE-2023-2825** | 16.0.0 | Path traversal → lectura de ficheros |

**CVE-2023-7028** es la que importa para la estrategia de esta nota: con CVSS 10.0, no requiere autenticación previa y **no requiere interacción de la víctima**. El fallo permite que el correo de restablecimiento de contraseña se entregue a una dirección arbitraria y no verificada, lo que convierte la enumeración de usuarios en toma de control directa de cuentas.

> [!warning]+
> Las versiones corregidas **no son un único corte**: hay un parche por rama (16.1.6, 16.2.9, 16.3.7, 16.4.5, 16.5.6, 16.6.4 y 16.7.2). <mark style="background: #8000E1A6;">Una instancia en 16.5.6 está parcheada aunque 16.7.1 no lo esté</mark>, así que comparar "menor que 16.7.2" produce falsos positivos en las ramas antiguas que sí recibieron el parche. Es el mismo error de lectura que con [[01 - Ataques a Tomcat|CVE-2025-24813]]: hay que leer el rango real, no deducirlo de la versión corregida más alta.
>
> Y una cuenta tomada por esta vía con 2FA activo **no** da acceso: el segundo factor sigue pidiéndose. Es otra razón para comprobar si el 2FA es obligatorio en la instancia antes de planificar nada.

Con una cuenta o la versión confirmada, a la explotación y al saqueo de secretos: [[01 - Ataques a GitLab]].

> [!info]+ Fuentes
> - [GitLab — Project and group visibility](https://docs.gitlab.com/user/public_access/) (niveles público, interno y privado) · [REST API](https://docs.gitlab.com/api/rest/) y los endpoints [`projects`](https://docs.gitlab.com/api/projects/), [`users`](https://docs.gitlab.com/api/users/) y [`version`](https://docs.gitlab.com/api/version/) · [Sign-up restrictions](https://docs.gitlab.com/administration/settings/sign_up_restrictions/) · [Account and limit settings](https://docs.gitlab.com/administration/settings/account_and_limit_settings/) para el bloqueo por intentos.
> - CVE-2023-7028: [GitLab Critical Security Release 16.7.2, 16.6.4, 16.5.6](https://docs.gitlab.com/releases/patches/patch-release-gitlab-16-7-2-released/) para el rango afectado por rama y las versiones corregidas; incluido en el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).
> - Consultado 2026-12-14.
