---
tags:
  - Web/Red-Team
  - Common-Applications
Descripción: "La cara defensiva: inventario, superficie expuesta y los controles que cierran clases enteras de vector en lugar de CVEs sueltas"
Fecha de actualización: 2026-12-29
Nota previa: "[[07 - Telemetría expuesta - Prometheus, exporters y pprof]]"
Nota siguiente: ""
Area: "[[Common Applications.base|Common Applications]]"
---


La cara defensiva del tema, ordenada por **qué clase de vector cierra cada control** y no por producto. Es la diferencia entre una lista de buenas prácticas y una recomendación priorizada.

<mark style="background: #FF5582A6;">El primer paso de cualquier organización es un **inventario de aplicaciones** preciso</mark>, interno y externo: sin saber qué existe no se sabe qué proteger. Y el inventario, hecho en serio, es lo que destapa el *shadow IT*, las aplicaciones abandonadas y las sorpresas — un Splunk de prueba que caducó a licencia Free y se quedó sin autenticación, un `adminer.php` que alguien subió para depurar en 2019.

Las herramientas son las mismas que las del [[01 - Descubrimiento y enumeración de aplicaciones|descubrimiento ofensivo]], y conviene decirlo así en un informe: el cliente debería estar ejecutando ese mismo flujo contra sí mismo, en periodo.

# Los cinco controles que cierran clases enteras

Por orden de relación impacto/coste, que no es el orden en que suelen aplicarse:

### 1. No exponer la superficie de gestión

<mark style="background: #FFB86CA6;">Es el control que resuelve la mayor parte de este tema de una vez</mark>. El panel de administración, el puerto de gestión y la API administrativa no tienen por qué ser alcanzables desde Internet ni desde la red de usuarios: lista blanca de IP, VPN o *bind* a `localhost` con acceso por túnel.

Aplica a `/manager` de Tomcat, el 7001 de WebLogic, el 9990 de WildFly, el 8089 de Splunk, el `/admin/` de Keycloak, el 8080 de PRTG, los puertos 9000/9001 de MinIO, el 11434 de Ollama y el `management.server.port` de Spring Boot. La mayoría de las CVE críticas del tema pasan de "crítica" a "no explotable desde fuera" con este único cambio.

Y aplica igual a la superficie de **telemetría**, que casi nunca entra en el inventario de "puertos de gestión" porque nadie la percibe como administración: los `9090`/`9100`/`9091`/`9093` de la pila de Prometheus, el `/pprof` de cualquier binario en Go y los endpoints `/metrics` de las propias aplicaciones. Ahí el control no es parchear —no hay CVE que esperar— sino exactamente este: que no sean alcanzables. El detalle, en [[07 - Telemetría expuesta - Prometheus, exporters y pprof]].

### 2. Encender la auditoría que ya existe

La observación que recorre todo el tema: <mark style="background: #8000E1A6;">en la mayoría de estas aplicaciones **la instrumentación está y nadie la activó**</mark>.

| Aplicación | Qué hay que encender |
| - | - |
| [[02 - Detección y evasión en Jenkins\|Jenkins]] | Plugin *Audit Trail*: sin él no hay registro de quién hizo qué |
| [[06 - Identidad federada - Keycloak y los IdP autoalojados\|Keycloak]] | Eventos de usuario **y** de administración, por realm, desactivados de serie |
| [[02 - Detección y arsenal de Joomla\|Joomla]] | Plugin *User Actions Log* |
| [[02 - Detección y arsenal de Confluence y Jira\|Confluence]] | Subir la cobertura del registro: viene activado, pero en el nivel mínimo |
| [[02 - Detección y evasión en GitLab\|GitLab]] | Enviar `production_json.log`, `api_json.log` y `gitlab-shell.log` al SIEM |
| [[02 - Detección y arsenal de Drupal\|Drupal]] | Módulo *Syslog*, para que el registro no viva solo en la base de datos |

Coste: una casilla por aplicación. Valor: la diferencia entre poder reconstruir un incidente y no poder.

### 3. Deshabilitar la funcionalidad que es RCE por diseño

Cada una de estas aplicaciones ofrece al menos una vía documentada para ejecutar código. Si no se usa, se quita — y entonces una cuenta de administrador comprometida deja de ser ejecución de código:

| Aplicación | Qué quitar |
| - | - |
| WordPress | Edición de temas y plugins desde el panel (`DISALLOW_FILE_EDIT`) |
| Joomla | <mark style="background: #FF5582A6;">Edición de plantillas y ficheros desde el panel</mark> — cierra su vector principal post-autenticación |
| Jenkins | Consola de scripts Groovy, y permisos de `Job/Configure` acotados |
| Tomcat | CGI Servlet, aplicaciones de ejemplo, `/host-manager` |
| JBoss / WildFly | `/jmx-console`, `/web-console`, `/invoker/` |
| Confluence | Instalación de aplicaciones restringida a administradores de sistema |
| Spring Boot | `management.endpoints.web.exposure.include` sin comodín |
| MongoDB | JavaScript del lado del servidor |
| IIS | Generación de nombres 8.3 — **y retirar los existentes**, que `fsutil 8dot3name set 1` no borra |

### 4. Credenciales: por defecto, segundo factor y alcance

- **Eliminar o renombrar las cuentas por defecto**, no solo cambiarles la contraseña: `admin`, `prtgadmin`, `minioadmin`, `nagiosadmin` son también el nombre de usuario que se prueba primero.
- **2FA obligatorio a nivel de instancia**, no opcional. En GitLab anula de golpe el *spraying*, la reutilización de credenciales filtradas y la toma de control por CVE-2023-7028.
- <mark style="background: #FFB8EBA6;">**Cuentas de servicio con el mínimo privilegio**</mark>. Es la que casi nunca se aplica y la que más contiene: la cuenta que PRTG usa para WMI no necesita ser administrador de dominio, la que la aplicación usa contra la base de datos no necesita `FILE` ni `SUPER`, y cada conexión de Airflow puede ser de solo lectura. Sin esos privilegios, la aplicación comprometida deja de ser el dominio comprometido.

### 5. Parcheo con criterio de rango

Actualizar es obvio; lo que no lo es: <mark style="background: #8000E1A6;">comparar contra el **rango real** del aviso, no contra la versión corregida más alta</mark>. Confluence, GitLab y WebLogic publican parches **por rama**, así que un 16.5.6 está corregido aunque 16.7.1 no lo esté. El error inverso también existe: CVE-2023-22515 no afecta a las versiones anteriores a 8.0.0.

Y la decisión que hay que plantear explícitamente cuando aplica: **Drupal 7, Joomla 3.x y ColdFusion antiguo no tienen vía de parcheo**. Eso no es "falta actualizar", es migrar o retirar.

# Los dos controles genéricos de clase

Por encima de los anteriores, dos medidas que cubren vulnerabilidades **que aún no se han publicado**:

- **Filtro de deserialización** (`ObjectInputFilter` / JEP 290, retroportado a 8u121) en los [[03 - Servidores de aplicaciones Java legacy|servidores de aplicaciones Java]]. Es la única mitigación de la clase entera, no de una CVE.
- **Alerta por proceso hijo anómalo**: `java`, `php-fpm`, `coldfusion` o `PRTG Server.exe` lanzando un intérprete de comandos. <mark style="background: #FF5582A6;">En operación normal no ocurre</mark>, y es la detección que sobrevive a cualquier vector nuevo.

Un WAF y la monitorización de seguridad entran aquí también, con el matiz honesto: son capa adicional, no remediación. En un informe conviene decirlo, porque una regla de WAF se acepta como solución permanente con demasiada frecuencia — en particular para Shellshock y para los appliances que no se pueden actualizar.

> [!important]+ La lección del tema
> <mark style="background: #8000E1A6;">Estas aplicaciones rara vez caen por una vulnerabilidad exótica; caen por lo básico</mark>: una credencial por defecto en el Manager de Tomcat, una versión de hace tres años, un repositorio abierto con una clave SSH, una impresora con credenciales por defecto de la que sacar las de LDAP.
>
> Y hay una capa que ningún control técnico cubre y que produce buena parte de los hallazgos críticos de este tema: **qué se escribe dentro de las aplicaciones**. La contraseña del entorno de pruebas en una página de Confluence, los datos de producción en la salida de una celda de Jupyter, las credenciales temporales en un ticket de soporte. Eso es política y revisión periódica —buscando por los mismos términos que buscaría un atacante—, no configuración.

Enlaza con la prevención específica de cada inyección: [[08 - Prevención de XPath Injection|XPath]], [[06 - Prevención de LDAP Injection|LDAP]], [[17 - Prevención de NoSQL injection|NoSQL]], [[10 - Prevención de SQL Injection|SQLi]].

> [!info]+ Fuentes
> - Cada control está verificado contra la documentación del producto correspondiente y citado en su nota de este tema.
> - [JEP 290 — Filter Incoming Serialization Data](https://openjdk.org/jeps/290) · [WordPress — `DISALLOW_FILE_EDIT`](https://wordpress.org/documentation/article/edit-wp-config-php/) · [`fsutil 8dot3name`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/fsutil-8dot3name) · [Tomcat — Security considerations](https://tomcat.apache.org/tomcat-11.0-doc/security-howto.html).
> - [CISA — Known Exploited Vulnerabilities Catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) para priorizar el parcheo por explotación real y no solo por CVSS.
> - Consultado 2026-12-14.
