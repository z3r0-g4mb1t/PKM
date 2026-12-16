---
tags:
  - Web/Red-Team
  - GitLab
  - Pentesting/Enumeracion
  - Tipo/Arsenal
Descripción: "gitleaks y trufflehog con su diferencia real, el escaneo del historial completo, y por qué la API v4 es mejor herramienta que cualquier escáner"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Detección y evasión en GitLab]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de Confluence y Jira]]"
Area: "[[Common Applications.base|Common Applications]]"
---

El arsenal de GitLab se reparte en dos mitades muy distintas: <mark style="background: #ADCCFFA6;">la API v4 para enumerar, y los escáneres de secretos para explotar</mark>. La segunda mitad es la que produce los hallazgos, y es también donde más se improvisa.

# Enumeración: la API v4

```shell-session
$ G=http://gitlab.inlanefreight.local:8081 ; H="PRIVATE-TOKEN: $TOKEN"

# Qué soy y qué puedo ver
$ curl -s -H "$H" "$G/api/v4/user" | jq '{id,username,is_admin,state}'

# Todos los proyectos visibles, con su nivel y su rama por defecto
$ curl -s -H "$H" "$G/api/v4/projects?per_page=100&membership=false&simple=false" \
  | jq -r '.[] | [.id, .visibility, .path_with_namespace] | @tsv'

# Variables de CI/CD de un proyecto
$ curl -s -H "$H" "$G/api/v4/projects/$ID/variables" | jq
```

| Endpoint | Qué da |
| - | - |
| `/user` | Identidad efectiva y si es administrador |
| `/projects` | Todos los proyectos visibles, con su `visibility` |
| `/groups` | Grupos y su jerarquía: el organigrama técnico |
| `/projects/:id/variables` | <mark style="background: #FF5582A6;">Variables de CI/CD</mark> |
| `/projects/:id/repository/tree?recursive=true` | El árbol de ficheros sin clonar |
| `/runners/all` | Los runners y su tipo de ejecutor |
| `/projects/:id/jobs` | Los jobs, con enlace a sus artefactos y logs |
| `/snippets/public` | Fragmentos públicos, donde la gente pega lo que no debe |

`/projects/:id/repository/tree?recursive=true` merece la pena destacarla: <mark style="background: #8000E1A6;">lista el árbol completo de ficheros sin clonar el repositorio</mark>. Permite localizar los `.env`, `config/secrets.yml`, `terraform.tfvars` o `*.pem` antes de descargar nada, lo que reduce drásticamente el ruido de la fase siguiente ([[02 - Detección y evasión en GitLab|clonar cien repositorios se ve]]).

> [!important]+
> La paginación de GitLab es por defecto de 20 elementos. <mark style="background: #FFB8EBA6;">Sin `per_page=100` y sin seguir la cabecera `X-Next-Page`, te quedas con los primeros veinte proyectos</mark> y concluyes que la instancia es pequeña. Es el error de enumeración más común contra esta API.

# Secretos: gitleaks y trufflehog

Las dos herramientas de referencia, y la diferencia importa:

| | **gitleaks** | **trufflehog** |
| - | - | - |
| Enfoque | Reglas regex + entropía | Detectores por proveedor |
| <mark style="background: #FFB86CA6;">Verificación</mark> | No | **Sí**: llama a la API del proveedor para comprobar si la credencial sigue viva |
| Historial Git | Sí (`--log-opts`) | Sí |
| Escaneo remoto | Requiere clonar | **Escanea GitLab/GitHub directamente** |
| Velocidad | Muy rápida | Más lenta, por la verificación |

```shell-session
# gitleaks sobre un repositorio clonado, incluyendo todo el historial
$ gitleaks detect --source . --report-format json --report-path gl.json --redact

# trufflehog contra GitLab, sin clonar, y solo lo verificado
$ trufflehog gitlab --token="$TOKEN" --endpoint="$G" --only-verified

# trufflehog sobre un repositorio local, con el historial
$ trufflehog git file://./repo --only-verified --json
```

<mark style="background: #FF5582A6;">`--only-verified` es la opción que convierte trufflehog en una herramienta de informe</mark>. Un escaneo sin ella devuelve cientos de coincidencias por entropía: claves de ejemplo, hashes, cadenas aleatorias de tests. Con ella devuelve únicamente las credenciales que la herramienta ha confirmado que **siguen siendo válidas** contra el servicio real, que es exactamente lo que se reporta.

> [!warning]+
> Esa verificación tiene una implicación que hay que tener presente: <mark style="background: #8000E1A6;">trufflehog **usa** la credencial contra el servicio del proveedor</mark> para comprobarla. Son peticiones autenticadas a AWS, GitHub, Slack o quien sea, desde tu IP, con credenciales del cliente. Técnicamente es un acceso a infraestructura de terceros.
>
> En un pentest con alcance claro suele ser aceptable y es lo que permite distinguir un secreto vivo de uno rotado hace dos años. En un alcance ambiguo, o cuando las credenciales pertenecen a proveedores externos, `--only-verified` puede ser precisamente lo que **no** se debe usar. Es una decisión de alcance, no técnica.
>
> `--redact` en gitleaks hace lo contrario y también importa: evita que el informe generado contenga los secretos en claro, que es lo que suele pasar cuando el JSON de salida acaba adjunto en un correo.

## Qué buscar cuando los escáneres no encuentran nada

Los escáneres cubren los formatos reconocibles (claves de AWS, tokens de GitHub, claves privadas). Lo que se les escapa y hay que mirar a mano:

- **Ficheros de configuración** sin formato reconocible: `database.yml`, `settings.py`, `web.config`, `application.properties`, `appsettings.*.json`.
- **Infraestructura como código**: `terraform.tfstate` —que contiene valores resueltos, incluidas contraseñas—, `*.tfvars`, `ansible/group_vars/`, `helm/values.yaml`.
- **Ficheros de CI** de otros sistemas: `.github/workflows/`, `Jenkinsfile`, `azure-pipelines.yml`.
- **Los artefactos de los jobs** (`/projects/:id/jobs/:jid/artifacts`): a veces contienen ficheros de configuración generados con los valores reales.
- **Los wikis y las descripciones de incidencias**, que son repositorios Git aparte y que casi ningún escáner incluye.

Ese último punto es el que más veces ha dado un hallazgo: <mark style="background: #FFB8EBA6;">el wiki de un proyecto es un repositorio Git independiente</mark> (`<proyecto>.wiki.git`), y es donde la gente documenta "cómo conectarse al servidor de pruebas", con la contraseña incluida.

# CVEs y escaneo

```shell-session
$ nuclei -u $G -tags gitlab -severity high,critical -sresp -srd ./ev
```

> [!info]+
> Su utilidad aquí es limitada por lo que ya se vio en la [[00 - Descubrimiento y enumeración de GitLab|nota de enumeración]]: sin la versión exacta —que GitLab no expone sin autenticar— las plantillas de versión no pueden decidir. Sirven para detectar endpoints expuestos y configuraciones inseguras, no para el mapeo versión → CVE.
>
> Y sobre los exploits de RCE de GitLab: varios son **destructivos** o dejan la instancia inconsistente. Con una cuenta válida y acceso al contenido, el exploit casi nunca hace falta, y el riesgo de romper el GitLab de un cliente supera con mucho el valor incremental de una shell como el usuario `git`.

Siguiente: los **Common Gateway Interfaces**, [[00 - Ataque a Tomcat CGI]].

> [!info]+ Fuentes
> - [GitLab — REST API](https://docs.gitlab.com/api/rest/) y [paginación](https://docs.gitlab.com/api/rest/#pagination) (20 elementos por defecto, cabecera `X-Next-Page`) · [Repositories API — tree](https://docs.gitlab.com/api/repositories/) · [Job artifacts API](https://docs.gitlab.com/api/job_artifacts/) · [Wiki — repositorio independiente](https://docs.gitlab.com/user/project/wiki/).
> - [gitleaks](https://github.com/gitleaks/gitleaks) (opciones `detect`, `--log-opts`, `--redact`) · [trufflehog](https://github.com/trufflesecurity/trufflehog) (fuente `gitlab`, `--only-verified` y el hecho documentado de que la verificación contacta con el proveedor).
> - Consultado 2026-12-14.
