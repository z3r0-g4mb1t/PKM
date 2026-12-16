---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
Descripción: "Índice del catálogo por familias: el mindset para una aplicación desconocida y los objetivos que no caben en una carpeta propia"
Fecha de actualización: 2026-12-14
Nota previa: "[[Ataque a aplicaciones conectadas a servicios]]"
Nota siguiente: "[[00 - Spring Boot Actuator y endpoints de gestión]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Ninguna lista cubre todas las aplicaciones. <mark style="background: #8000E1A6;">Lo importante es la **metodología**, que transfiere a cualquier app nueva</mark>: filtrar el ruido de los escaneos (un EyeWitness de 500 páginas esconde joyas) y buscar credenciales por defecto, repos abiertos, o funcionalidad abusable — como el Nexus Repository OSS de la introducción del módulo.

# El mindset: cómo abordar una aplicación desconocida

> [!important]+
> 1. **Identifícala y versiónala** (`nuclei`, `whatweb`, `httpx`, metadatos, cabeceras). Y comprueba si la versión es obtenible **sin autenticar**: muchas no lo son, y lanzar exploits sin ella es lo que rompe instancias.
> 2. **Credenciales por defecto** — casi siempre el primer intento, y la vía de entrada de más de la mitad de este catálogo.
> 3. **Busca la CVE** (`searchsploit`, `nuclei -tags <app>`, NVD, el aviso del propio fabricante). Leer el **rango real** de versiones afectadas, no deducirlo de la versión corregida.
> 4. Si no hay CVE, <mark style="background: #FFB86CA6;">abusa de la funcionalidad legítima</mark>: consola de scripts, subida de plugins o plantillas, tareas programadas, o conexión a servicios ([[Ataque a aplicaciones conectadas a servicios|extraer connection strings]]).
> 5. **Pregúntate qué contiene** antes de preguntarte cómo conseguir una shell. En la mitad de estas aplicaciones el contenido es el objetivo y la shell es ruido añadido.

El paso 5 es el que separa una prueba senior de una ejecución mecánica de exploits, y el que recorre todo este catálogo: un [[00 - Descubrimiento y enumeración de Confluence y Jira|Confluence]] se lee, un [[00 - Descubrimiento y enumeración de GitLab|GitLab]] se saquea, un [[06 - Identidad federada - Keycloak y los IdP autoalojados|Keycloak]] se suplanta. Ninguno de los tres necesita ejecución de código para producir el hallazgo crítico.

# El catálogo por familias

Las aplicaciones con carpeta propia tienen su cadena de cuatro notas; estas son las familias que se cubren de forma agrupada, con el criterio que las une:

| Familia | Qué la define | Nota |
| - | - | - |
| **Endpoints de gestión** | Monitorización expuesta de un framework | [[00 - Spring Boot Actuator y endpoints de gestión\|Spring Boot Actuator]] |
| **Observabilidad** | <mark style="background: #FF5582A6;">Credenciales de lectura contra todo lo monitorizado</mark> | [[01 - Observabilidad - Grafana, Kibana, Zabbix y Nagios\|Grafana, Kibana, Zabbix, Nagios]] |
| **Paneles de datos** | Su funcionalidad legítima ya es el objetivo | [[02 - Paneles de base de datos y almacenamiento de objetos\|phpMyAdmin, Adminer, Metabase, MinIO]] |
| **Java empresarial** | Deserialización y OGNL antes de autenticar | [[03 - Servidores de aplicaciones Java legacy\|WebLogic, WebSphere, JBoss, Struts2]] |
| **Cadena de suministro** | Deciden qué código corre en producción | [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos\|Argo CD, Harbor, Rancher, Nexus]] |
| **Datos e IA** | Ejecutar código **es** la funcionalidad | [[05 - Plataformas de datos e IA - Jupyter, Airflow y modelos autoalojados\|Jupyter, Airflow, n8n, Ollama]] |
| **Identidad** | <mark style="background: #8000E1A6;">Ser cualquier usuario en todos los sistemas</mark> | [[06 - Identidad federada - Keycloak y los IdP autoalojados\|Keycloak]] |

# Menciones sueltas, con su vector

Las que no justifican familia propia pero sí aparecen:

| Aplicación | Abuso |
| - | - |
| **Axis2** | Como [[01 - Ataques a Tomcat\|Tomcat]] (a menudo montado sobre él); default creds → web shell en un **`.aar`**. Módulo de Metasploit disponible |
| **DotNetNuke** | Auth bypass, directory traversal, stored XSS, bypass de subida y descarga arbitraria de ficheros |
| **ManageEngine** | Familia entera de productos de gestión de TI con múltiples RCE sin autenticar, varias en el catálogo KEV de CISA |
| **vCenter** | Credenciales débiles + **CVE-2021-22005** (subida OVA **sin autenticar** → RCE); suele correr como `SYSTEM` o con una cuenta de dominio privilegiada |
| **Appliances de acceso remoto** | Ivanti, Citrix NetScaler, Fortinet, Pulse Secure: <mark style="background: #FF5582A6;">el perímetro real de 2026</mark>, con RCE sin autenticar recurrentes y explotación masiva en días |
| **Moodle** | Plataforma educativa, muy extendida en universidades; superficie en sus plugins, como todo CMS |
| **Magento** | Comercio electrónico; históricamente **CVE-2022-24086** (RCE sin autenticar) y una larga lista de extensiones vulnerables |
| **SonarQube** | Análisis de código: contiene el **código fuente completo** indexado y tokens de los repositorios |
| **Wikis e intranets** | MediaWiki, SharePoint, intranets a medida — su **buscador** suele filtrar credenciales en documentos |

> [!important]+
> Sobre los appliances de acceso remoto, que es la fila que más importa en 2026 y la que peor encaja en este módulo: no son aplicaciones web al uso sino dispositivos de perímetro, pero su superficie **es** una aplicación web y se auditan igual. <mark style="background: #FFB8EBA6;">Su particularidad operativa es la velocidad</mark>: entre la publicación del aviso y la explotación masiva suelen pasar días, no meses, porque están en el borde y son triviales de encontrar con [[01 - Motores de búsqueda de dispositivos - Shodan, Censys y FOFA|Shodan o Censys]].
>
> En un pentest con alcance externo, comprobar la versión de estos dispositivos contra los avisos del fabricante es de lo primero que hay que hacer y de lo que más impacto reporta — y también donde **no** se lanza el exploit sin autorización expresa: un fallo deja sin VPN a toda la organización.

Para cerrar el módulo, la cara defensiva: [[Endurecimiento de aplicaciones]].

> [!info]+ Fuentes
> - [CISA — Known Exploited Vulnerabilities Catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), la referencia para priorizar cuál de estas vulnerabilidades se está explotando de verdad.
> - Avisos de los fabricantes para los appliances de perímetro: [Ivanti](https://www.ivanti.com/blog/topics/security-advisory), [Citrix](https://support.citrix.com/securitybulletins), [Fortinet PSIRT](https://www.fortiguard.com/psirt).
> - CVE-2021-22005: [VMSA-2021-0020](https://www.vmware.com/security/advisories/VMSA-2021-0020.html) · CVE-2022-24086: [aviso de Adobe APSB22-12](https://helpx.adobe.com/security/products/magento/apsb22-12.html).
> - Consultado 2026-12-14.
