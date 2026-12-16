---
tags:
  - Web/Red-Team
  - Atlassian
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Las dos aplicaciones que documentan cómo funciona la empresa: fingerprint de versión, la distinción Cloud/Data Center que lo decide todo, y la enumeración sin credenciales"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Arsenal de herramientas para GitLab]]"
Nota siguiente: "[[01 - Ataques a Confluence y Jira]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Confluence es el wiki corporativo y Jira el gestor de incidencias y proyectos</mark>, ambos de Atlassian, ambos escritos en Java y desplegados sobre Tomcat. Están prácticamente en cualquier organización con más de cincuenta personas, y en un pentest ocupan una posición peculiar: <mark style="background: #FFB86CA6;">no contienen la infraestructura, contienen **la documentación de cómo funciona la infraestructura**</mark>.

Un Confluence comprometido suele dar más que un servidor de producción: diagramas de red, procedimientos de acceso, inventarios de sistemas, contraseñas de servicios compartidos en una página titulada "credenciales del entorno de pruebas", y actas de reuniones con el nombre de cada responsable. En términos de un ejercicio de red team, es el documento de planificación que ninguna fase de recon puede producir.

# La distinción que decide todo: Cloud frente a Data Center

Antes de nada hay que establecer qué se tiene delante, porque cambia el conjunto de vulnerabilidades por completo:

| Despliegue | Dominio | Estado |
| - | - | - |
| **Cloud** | `*.atlassian.net` | Gestionado por Atlassian. <mark style="background: #FFB8EBA6;">Las CVEs de Server/Data Center **no aplican**</mark> |
| **Server** / **Data Center** | Dominio propio del cliente | Autogestionado: aquí está todo el historial de CVEs |

Esto no es un detalle administrativo. Prácticamente todas las vulnerabilidades críticas de Confluence afectan solo a los despliegues autogestionados, y Atlassian lo hace explícito en cada aviso. <mark style="background: #FF5582A6;">Un `confluence.cliente.com` es un objetivo; un `cliente.atlassian.net` no lo es por esta vía</mark>, y confundirlos hace perder horas.

Añadido: **Confluence Server llegó a su fin de soporte**, así que las instancias que quedan en esa modalidad —muchas— están fuera del ciclo de parches.

# Fingerprinting y versión

```shell-session
# Confluence: la versión en el HTML de cualquier página
$ curl -s https://confluence.inlanefreight.local/ | grep -oE 'ajs-version-number" content="[0-9.]+'
$ curl -s https://confluence.inlanefreight.local/login.action | grep -oE 'Confluence [0-9]+\.[0-9]+\.[0-9]+'

# El endpoint canónico, que suele responder sin autenticar
$ curl -s https://confluence.inlanefreight.local/rest/applinks/1.0/manifest | head -20

# Jira
$ curl -s https://jira.inlanefreight.local/rest/api/2/serverInfo | jq
{"version":"9.4.14","versionNumbers":[9,4,14],"deploymentType":"Server","buildNumber":940014}
```

| Fuente | Producto | Qué da |
| - | - | - |
| `ajs-version-number` en el HTML | Confluence | <mark style="background: #8000E1A6;">La versión exacta, sin autenticar</mark> |
| `/rest/applinks/1.0/manifest` | Ambos | Versión, tipo y ID de la instancia |
| `/rest/api/2/serverInfo` | Jira | Versión, `deploymentType`, número de build |
| `/login.action`, `/secure/Dashboard.jspa` | Confluence / Jira | Confirman el producto |
| Cabecera `X-Confluence-Request-Time` | Confluence | Fingerprint fiable |

<mark style="background: #ADCCFFA6;">`/rest/api/2/serverInfo` de Jira es de los endpoints más generosos que existen</mark>: devuelve la versión exacta y el campo `deploymentType`, que dice directamente si es `Server`, `Data Center` o `Cloud` — es decir, resuelve en una petición la pregunta de la sección anterior.

# Enumeración sin credenciales

La superficie anónima de estas dos aplicaciones es amplia, porque están diseñadas para compartir información:

```shell-session
# Jira: proyectos visibles para anónimos
$ curl -s https://jira.inlanefreight.local/rest/api/2/project | jq -r '.[] | [.key,.name] | @tsv'

# Jira: búsqueda de incidencias sin autenticar, si hay permiso de examen anónimo
$ curl -s "https://jira.inlanefreight.local/rest/api/2/search?jql=order+by+created+DESC&maxResults=50" | jq -r '.issues[]?.key'

# Jira: enumeración de usuarios vía el selector (requiere sesión en versiones modernas)
$ curl -s "https://jira.inlanefreight.local/rest/api/2/user/picker?query=a" | jq

# Confluence: espacios visibles
$ curl -s "https://confluence.inlanefreight.local/rest/api/space?limit=100" | jq -r '.results[]?.key'

# Confluence: búsqueda de contenido por texto
$ curl -s "https://confluence.inlanefreight.local/rest/api/content/search?cql=text~password&limit=50" | jq -r '.results[]?.title'
```

> [!important]+
> La última consulta merece subrayarse. <mark style="background: #FF5582A6;">CQL (*Confluence Query Language*) permite buscar texto en todo el contenido visible</mark>, y si la instancia tiene espacios abiertos a usuarios anónimos o a "cualquier usuario autenticado" —que es el valor por defecto de muchos espacios—, una sola consulta devuelve las páginas donde alguien escribió una contraseña.
>
> Consultas que rinden: `text~"password"`, `text~"api_key"`, `text~"BEGIN RSA PRIVATE KEY"`, `text~"ssh"`, `text~"credentials"`, y por tipo `type=attachment` para los ficheros adjuntos, donde están los `.xlsx` de inventario y los `.docx` de procedimientos.
>
> Es lectura pura, no modifica nada y no requiere ningún exploit. En relación hallazgo/riesgo es lo mejor de esta aplicación, y lo que más veces produce un hallazgo crítico sin tocar una sola vulnerabilidad.

En Jira, el equivalente es el campo de comentarios y los adjuntos de las incidencias: los tickets de soporte de TI contienen, de forma rutinaria, capturas de pantalla con información interna y credenciales temporales que nadie rotó.

# Versión → CVE (Data Center y Server)

| CVE | Producto | Versiones afectadas |
| - | - | - |
| **CVE-2023-22518** | Confluence | <mark style="background: #FF5582A6;">**Todas** las anteriores a 7.19.16, 8.3.4, 8.4.4, 8.5.3 y 8.6.1</mark> |
| **CVE-2023-22515** | Confluence | 8.0.0 – 8.5.1 (las anteriores a 8.0.0 no están afectadas) |
| **CVE-2022-26134** | Confluence | 1.3.0 – 7.18.0 |
| **CVE-2021-26084** | Confluence | Varias ramas ≤ 7.12.5 |
| **CVE-2019-11581** | Jira | 4.4.0 – 8.2.2 (varias ramas) |

Tres observaciones sobre esta tabla:

- **CVE-2023-22518** es la más amplia de todas: afecta a *todas* las versiones anteriores a las corregidas, no a un rango. Eso incluye instalaciones muy antiguas.
- **CVE-2023-22515** tiene un rango con suelo: las versiones **anteriores** a 8.0.0 **no** están afectadas. Es el error de lectura inverso al habitual, y lleva a reportar como vulnerable un Confluence 7.x que no lo es por esta vía.
- Las versiones corregidas son **por rama** (7.19.16 y 8.5.3 son ambas correctas, en ramas distintas), igual que en [[00 - Descubrimiento y enumeración de GitLab|GitLab]]. Comparar contra la más alta produce falsos positivos.

El detalle de qué hace cada una, qué privilegios otorga y por qué la cadena habitual pasa por la creación de un administrador, en [[01 - Ataques a Confluence y Jira]].

> [!info]+ Fuentes
> - [Atlassian — CVE-2023-22518, Improper Authorization Vulnerability in Confluence Data Center and Server](https://confluence.atlassian.com/security/cve-2023-22518-improper-authorization-vulnerability-in-confluence-data-center-and-confluence-server-1311473907.html) (todas las versiones anteriores a las corregidas; los sitios en `atlassian.net` no están afectados) y su [FAQ](https://support.atlassian.com/atlassian-knowledge-base/kb/faq-for-cve-2023-22518/).
> - [Atlassian — CVE-2023-22515, Broken Access Control Vulnerability in Confluence Data Center and Server](https://confluence.atlassian.com/security/cve-2023-22515-privilege-escalation-vulnerability-in-confluence-data-center-and-server-1295682276.html) (las versiones anteriores a 8.0.0 no están afectadas; correcciones en 8.3.3, 8.4.3 y 8.5.2 LTS).
> - [Atlassian — Security Advisories](https://www.atlassian.com/trust/security/advisories) y el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), que incluye CVE-2023-22515 y CVE-2023-22518.
> - [Confluence REST API](https://developer.atlassian.com/server/confluence/confluence-server-rest-api/) y [CQL](https://developer.atlassian.com/server/confluence/advanced-searching-using-cql/) · [Jira REST API — `serverInfo`](https://developer.atlassian.com/server/jira/platform/rest/).
> - Consultado 2026-12-14.
