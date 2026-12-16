---
tags:
  - Web/Red-Team
  - Atlassian
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "El registro de auditoría que Atlassian sí trae de serie, qué nivel registra qué, y por qué aquí el arsenal es curl y CQL antes que cualquier exploit"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Ataques a Confluence y Jira]]"
Nota siguiente: "[[00 - Ataque a Tomcat CGI]]"
Area: "[[Common Applications.base|Common Applications]]"
---

A diferencia de [[02 - Detección y evasión en Jenkins|Jenkins]], <mark style="background: #ADCCFFA6;">Confluence y Jira traen registro de auditoría integrado y activado por defecto</mark>. Lo que varía es **qué nivel de cobertura** está configurado, y esa diferencia es la que decide qué se ve.

# El registro de auditoría y sus niveles

Confluence define niveles de cobertura, y el seleccionado determina qué eventos se registran:

| Nivel | Qué cubre |
| - | - |
| *None* | Nada |
| *Base* | <mark style="background: #FFB8EBA6;">Lo esencial: cambios de permisos, de usuarios, de configuración global</mark> |
| *Advanced* | Lo anterior más cambios de contenido y de espacios |
| *Full* | Todo, incluidos accesos de lectura |

El registro es consultable desde la administración (*Audit log*) y se puede exportar a CSV. En Data Center, además, se puede enviar a un fichero para recogerlo con un agente.

> [!important]+
> <mark style="background: #FF5582A6;">El nivel por defecto registra la creación de usuarios y los cambios de permisos, que es exactamente lo que hacen [[01 - Ataques a Confluence y Jira|CVE-2023-22515 y CVE-2023-22518]]</mark>. Crear una cuenta de administrador queda registrado como tal, con la marca de tiempo, aunque el atacante no estuviera autenticado al provocarlo.
>
> La consecuencia en una revisión: el registro de auditoría es el primer sitio donde mirar si una instancia **ya** fue comprometida antes de tu llegada. Buscar creaciones de usuario y concesiones de permisos de administrador no atribuibles a un administrador conocido es una comprobación de cinco minutos que en instancias expuestas a Internet y sin parchear encuentra cosas con frecuencia incómoda.

Lo que el nivel por defecto **no** registra es la lectura. Con cobertura *Base* o *Advanced*, <mark style="background: #8000E1A6;">consultar CQL y descargar adjuntos no deja evento de auditoría</mark> — solo líneas en el log de acceso del servidor web, si alguien lo recoge. Por eso la fase de lectura descrita en la nota de enumeración es a la vez la más valiosa y la menos visible.

# Qué registra cada acción

| Acción | Dónde queda |
| - | - |
| Creación de usuario / cambio de permisos | Registro de auditoría, nivel *Base* |
| **Instalación de una aplicación** | <mark style="background: #FF5582A6;">Registro de auditoría + `atlassian-confluence.log`</mark> |
| Cambio de configuración global | Registro de auditoría |
| Creación o edición de una página | Auditoría en *Advanced*, y el historial de versiones de la página |
| Consultas CQL y lectura | Solo *Full*, o el log del servidor web |
| Descarga de adjuntos | Solo *Full*, o el log del servidor web |
| Intentos de login fallidos | Registro de auditoría, y el CAPTCHA se activa tras varios |
| Peticiones a endpoints de las CVE | Log de acceso del servidor web (la ruta es característica) |

Dos detalles operativos: el **historial de versiones** de Confluence conserva cada edición de cada página con su autor, así que una página modificada no se puede "arreglar" borrando el cambio —queda la versión intermedia—; y el <mark style="background: #FFB8EBA6;">bloqueo por CAPTCHA tras intentos fallidos</mark> es el comportamiento por defecto, lo que limita el *spraying* y lo registra.

# El arsenal

## Lo primero: `curl` y CQL

```shell-session
$ C=https://confluence.inlanefreight.local ; J=https://jira.inlanefreight.local

# Versión y tipo de despliegue, en una petición cada uno
$ curl -s $J/rest/api/2/serverInfo | jq '{version,deploymentType}'
$ curl -s $C/ | grep -oE 'ajs-version-number" content="[0-9.]+'

# Qué veo sin autenticar
$ curl -s "$C/rest/api/space?limit=200" | jq -r '.results[]?.key'
$ curl -s "$J/rest/api/2/project" | jq -r '.[]? | .key'

# Búsqueda de contenido sensible
$ for q in password api_key secret "PRIVATE KEY" credentials; do
    echo "== $q"; curl -s "$C/rest/api/content/search?cql=text~%22$q%22&limit=20" | jq -r '.results[]?.title'
  done
```

<mark style="background: #ADCCFFA6;">Ninguna herramienta hace esto mejor que `curl`</mark>, porque la API está documentada y CQL es un lenguaje de consulta completo. Los escáneres comprueban versiones; esto comprueba contenido, que es el objetivo.

## Escaneo de versión y CVEs

```shell-session
$ nuclei -u $C -tags confluence,atlassian -severity high,critical -sresp -srd ./ev
$ nuclei -u $J -tags jira -severity high,critical -sresp -srd ./ev
$ nmap -p 8090,8080,443 -sV --script=http-title,http-headers confluence.inlanefreight.local
```

| Herramienta | Qué cubre | Límite |
| - | - | - |
| `nuclei -tags confluence,jira` | CVEs conocidas y endpoints expuestos | <mark style="background: #FFB86CA6;">Marca por versión, no comprueba precondiciones</mark> |
| [`jira-scan`](https://github.com/bcoles/jira_scan) | Configuraciones inseguras de Jira | Mantenimiento irregular |
| Metasploit (módulos `confluence_*`) | Explotación de las CVE de Confluence | Varios son destructivos |
| `curl` + `jq` | La API y el contenido | Manual |

> [!danger]+
> El aviso de esta sección es el más importante de la nota. <mark style="background: #FF5582A6;">Varios exploits públicos de Confluence —en particular los de CVE-2023-22518— son destructivos: restauran un respaldo sobre la instancia y borran el contenido</mark>.
>
> Antes de ejecutar **cualquier** script de exploit contra un Confluence de un cliente: léelo entero, identifica qué petición envía, y comprueba si el endpoint que toca es de escritura. La regla general de [[03 - Arsenal de herramientas para Tomcat|no ejecutar exploits sin leerlos]] aquí no es higiene, es evitar destruir el wiki corporativo de una organización.
>
> Lo correcto en la mayoría de los engagements: reportar por coincidencia de versión con el aviso de Atlassian, demostrar como máximo que el endpoint responde, y pedir autorización explícita con respaldo confirmado si el cliente quiere la demostración completa.

# Lo que el defensor debería tener

> [!important]+
> 1. **Subir la cobertura del registro de auditoría** al menos a *Advanced*, y exportarlo al SIEM. Viene activado pero se queda en el nivel mínimo.
> 2. **Alerta por creación de usuarios y por concesión de permisos de administrador.** Cubre las dos CVEs críticas, independientemente de la versión.
> 3. **Alerta por instalación de aplicaciones.** Acción rara y planificada.
> 4. **Revisar los permisos de los espacios**: cuáles son visibles para anónimos y cuáles para "cualquier usuario autenticado". <mark style="background: #8000E1A6;">Es la medida de mayor impacto y la que nadie revisa</mark>, porque el valor por defecto es generoso y los espacios se crean sin pensarlo.
> 5. **No exponer Confluence Server/Data Center a Internet.** Atlassian lo recomienda explícitamente para las instancias sin parchear, y es lo que convierte estas CVEs de críticas a irrelevantes.
> 6. **Una política de qué no se escribe en el wiki**, con revisión periódica por CQL de los mismos términos que buscaría un atacante. El problema de fondo de Confluence no es técnico.
>
> La 4 y la 6 son las que de verdad cierran el vector principal, y ninguna de las dos es un parche.

Siguiente, los **Common Gateway Interfaces**: [[00 - Ataque a Tomcat CGI]].

> [!info]+ Fuentes
> - [Confluence — Audit log](https://confluence.atlassian.com/doc/audit-log-829076528.html) y [niveles de cobertura](https://confluence.atlassian.com/doc/audit-log-events-1005343992.html) (activado por defecto, con cobertura configurable) · [Jira — Audit log](https://confluence.atlassian.com/adminjiraserver/auditing-in-jira-938847740.html) · [Confluence — Configuring CAPTCHA for failed logins](https://confluence.atlassian.com/doc/configuring-captcha-for-spam-prevention-218272352.html) · [Page history](https://confluence.atlassian.com/doc/page-history-and-page-comparison-views-139379.html).
> - [Confluence — Space permissions](https://confluence.atlassian.com/doc/space-permissions-overview-139521.html) y [Global permissions](https://confluence.atlassian.com/doc/global-permissions-overview-138709.html) para la revisión de visibilidad.
> - [Atlassian — Security Advisories](https://www.atlassian.com/trust/security/advisories) · [CVE-2023-22518](https://confluence.atlassian.com/security/cve-2023-22518-improper-authorization-vulnerability-in-confluence-data-center-and-confluence-server-1311473907.html).
> - [nuclei](https://github.com/projectdiscovery/nuclei) · [Confluence REST API](https://developer.atlassian.com/server/confluence/confluence-server-rest-api/) y [CQL](https://developer.atlassian.com/server/confluence/advanced-searching-using-cql/).
> - Consultado 2026-12-14.
