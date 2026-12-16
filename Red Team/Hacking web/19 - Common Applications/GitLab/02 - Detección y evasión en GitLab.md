---
tags:
  - Web/Red-Team
  - GitLab
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "Audit events, logs de Rails y de producción: qué registra GitLab de cada acción, qué se le escapa y por qué un token es mejor persistencia que una contraseña"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a GitLab]]"
Nota siguiente: "[[03 - Arsenal de herramientas para GitLab]]"
Area: "[[Common Applications.base|Common Applications]]"
---

GitLab registra mucho más que [[02 - Detección y evasión en Jenkins|Jenkins]] y de forma más estructurada, pero con una asimetría importante: <mark style="background: #FF5582A6;">las funciones de auditoría más útiles están en las ediciones de pago</mark>. En una instancia Community, el defensor tiene logs crudos y poco más.

# Dónde queda cada cosa

| Fuente | Qué registra | Edición |
| - | - | - |
| `production_json.log` | **Cada petición HTTP**: ruta, usuario, duración, parámetros | Todas |
| `api_json.log` | Llamadas a la API, con el token usado | Todas |
| `auth_json.log` | Límites de tasa y autenticación | Todas |
| `application_json.log` | Eventos de aplicación: altas, cambios de permisos | Todas |
| `gitlab-shell.log` | Operaciones Git por SSH | Todas |
| **Audit events** | Acciones estructuradas con actor, destino y tipo | <mark style="background: #FFB8EBA6;">Premium/Ultimate</mark> |
| `audit_json.log` | Lo mismo, en fichero | Premium/Ultimate |

> [!important]+
> La consecuencia práctica de esa tabla: <mark style="background: #8000E1A6;">en una instancia Community —la mayoría de las autogestionadas— no existe un registro de auditoría consultable</mark>. Hay logs en disco, en formato JSON, que nadie lee salvo que estén enviados a un SIEM. El 90 % de las instancias autogestionadas que se encuentran en un pentest no tienen esa integración.
>
> `production_json.log` es sin embargo bastante completo: incluye la ruta, el `user_id`, el código de respuesta y el tiempo de cada petición. Quien lo esté enviando a un SIEM tiene material de sobra; quien no, tiene un fichero que se rota cada semana.

# La detección, por fase

## Enumeración de usuarios

Cientos de peticiones a `/users/sign_up` aparecen en `production_json.log` con la ruta y el código. GitLab además aplica límites de tasa por defecto en los endpoints de autenticación, y los rechazos se registran en `auth_json.log` con código 429.

<mark style="background: #FFB86CA6;">La señal es el patrón, no el volumen</mark>: peticiones repetidas a `sign_up` desde una IP que nunca completa un registro es inconfundible, incluso a ritmo bajo.

## Password spraying

Los intentos fallidos quedan como eventos de autenticación, y el bloqueo de 10 intentos en 10 minutos genera además un evento de desbloqueo. En Premium hay un evento de auditoría por cada fallo; en Community hay que mirar `production_json.log` filtrando por `/users/sign_in` con código de redirección.

## Acceso a repositorios y clonado

Aquí está el punto que más importa para un operador: <mark style="background: #FF5582A6;">clonar un repositorio queda registrado en `gitlab-shell.log` (por SSH) o en `production_json.log` (por HTTPS), con el proyecto y el usuario</mark>. Clonar cien repositorios son cien entradas correlacionadas en pocos minutos, desde la misma cuenta — el patrón de exfiltración de código más obvio que existe.

Lo que **no** queda es la lectura por la interfaz web de un fichero concreto más allá de una petición HTTP genérica. Leer el `.env` de un proyecto por el navegador es una línea más entre miles.

> [!warning]+
> La diferencia entre "miré lo que necesitaba" y "cloné la organización entera" es trivial de ver en los logs y no trivial de explicar en una reunión. <mark style="background: #8000E1A6;">Si el objetivo son los secretos, clonar selectivamente los repositorios que importan y escanearlos en local es a la vez más eficaz y mucho menos ruidoso</mark> que un `clone --mirror` masivo.

## Tokens de acceso personal

La creación de un PAT queda en `application_json.log` y, en Premium, como evento de auditoría. Pero una vez creado:

- <mark style="background: #FFB8EBA6;">El token **sobrevive al cambio de contraseña**</mark> y, salvo configuración explícita, al reseteo de sesión.
- Las peticiones con él aparecen en `api_json.log` identificadas por el token, no por una sesión de navegador.
- Un token con alcance `api` tiene acceso completo a todo lo que el usuario puede ver.

Es, por tanto, el mecanismo de persistencia natural en GitLab, y por el mismo motivo es lo primero que hay que revisar en una respuesta a incidentes: `/-/user_settings/personal_access_tokens` por usuario, y la lista completa en la administración.

En un engagement, un PAT creado hay que **documentarlo y revocarlo** explícitamente: un token olvidado es acceso persistente a la propiedad intelectual de un cliente, y no caduca solo salvo que se le pusiera fecha.

## Pipelines

Cada ejecución queda registrada con su autor, su rama, su `.gitlab-ci.yml` y el log completo del job. <mark style="background: #FF5582A6;">Es la acción **más** auditada de GitLab</mark>, exactamente al revés que en Jenkins: aquí el pipeline es un objeto de primera clase con historial, no un fichero editable en el disco.

Lo que sigue siendo difícil de ver es un **cambio pequeño en un pipeline legítimo**, por lo mismo que en Jenkins. La defensa es la misma: revisión obligatoria de los cambios en `.gitlab-ci.yml` vía *merge request*, y `CODEOWNERS` sobre ese fichero.

# Lo que el defensor debería tener

> [!important]+
> 1. **Enviar `production_json.log`, `api_json.log` y `gitlab-shell.log` al SIEM.** Sin esto, lo demás es teórico.
> 2. **Alerta por clonado masivo**: N repositorios distintos por el mismo usuario en una ventana corta.
> 3. **Alerta por creación de tokens de acceso personal y de *deploy tokens***, y revisión periódica de los existentes.
> 4. **Alerta por cambios en `.gitlab-ci.yml`** y por ejecución de pipelines en ramas protegidas fuera de un merge request.
> 5. **2FA obligatorio a nivel de instancia.** <mark style="background: #ADCCFFA6;">Anula de golpe el spraying, la reutilización de credenciales filtradas y la toma de control por [[00 - Descubrimiento y enumeración de GitLab|CVE-2023-7028]]</mark>.
> 6. **Registro cerrado** y revisión de qué proyectos son "internos", que es el nivel que cualquier cuenta ve.
>
> La 5 es la que más vale y la que menos cuesta. Las tres primeras requieren infraestructura; esa es una casilla de configuración.

Las herramientas, en [[03 - Arsenal de herramientas para GitLab]].

> [!info]+ Fuentes
> - [GitLab — Log system](https://docs.gitlab.com/administration/logs/) (`production_json.log`, `api_json.log`, `auth_json.log`, `application_json.log`, `gitlab-shell.log` y su contenido) · [Audit events](https://docs.gitlab.com/administration/audit_events/) (disponibles en Premium y Ultimate) · [Personal access tokens](https://docs.gitlab.com/user/profile/personal_access_tokens/) (alcances y persistencia) · [Enforce two-factor authentication](https://docs.gitlab.com/security/two_factor_authentication/) · [Code owners](https://docs.gitlab.com/user/project/codeowners/).
> - Consultado 2026-12-14.
