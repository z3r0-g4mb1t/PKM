---
tags:
  - Web/Red-Team
  - Common-Applications
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "Por qué las aplicaciones de uso común son el foothold más rentable de un pentest y qué metodología transfiere de una a otra"
Fecha de actualización: 2026-12-29
Nota previa: ""
Nota siguiente: "[[01 - Descubrimiento y enumeración de aplicaciones]]"
Area: "[[Common Applications.base|Common Applications]]"
---


<mark style="background: #ADCCFFA6;">Las aplicaciones comunes —CMS, servlet containers, monitorización, ticketing, repositorios de código, CI/CD, identidad— son los *footholds* más rentables de un pentest</mark>, tanto interno como externo. Son con frecuencia la vía de entrada a un entorno por lo demás bien mantenido: una versión sin parchear, unas credenciales por defecto o una funcionalidad abusable bastan para pasar de "no tengo nada" a ejecución de comandos.

La razón de fondo no es que estas aplicaciones estén peor escritas. Es que <mark style="background: #FFB86CA6;">son software de terceros desplegado por gente que no lo desarrolló</mark>: el equipo que monta un Jenkins conoce su funcionalidad, no su modelo de seguridad, así que las decisiones por defecto se quedan y la superficie de gestión queda expuesta junto a la funcional.

# La metodología: cinco pasos, no dos

```mermaid
flowchart TD
    A["1 · Identificar<br/>la aplicación"] --> Q{"¿Qué CONTIENE?"}
    Q -->|"datos, código, identidades"| L["Saquear / leer / suplantar<br/>sin ejecución de código"]
    Q -->|"solo es un servidor"| V["2 · Fijar la versión"]
    L --> V
    V --> W{"¿Obtenible sin<br/>autenticar?"}
    W -->|"No"| C["3 · Credenciales<br/>por defecto"]
    W -->|"Sí"| C
    C -->|"entra"| F["5 · Abuso de funcionalidad<br/>plugin · .war · consola · pipeline"]
    C -->|"no entra"| P["4 · CVE de ESA versión<br/>rango real del aviso"]
    P --> F
    F --> R["Impacto: contenido,<br/>cadena de suministro o identidad"]
    style Q fill:#8000e1,color:#fff
    style L fill:#ffb86c
    style R fill:#ff5582,color:#fff
```


Toda aplicación se aborda con el mismo esquema, y por eso las notas de cada una siguen la misma estructura:

1. **Descubrir e identificar** la aplicación → [[01 - Descubrimiento y enumeración de aplicaciones]].
2. **Fijar la versión**, y comprobar antes si es obtenible **sin autenticar**. <mark style="background: #FF5582A6;">Varias de las aplicaciones de este tema no la exponen a anónimos</mark> —GitLab, Confluence, Keycloak— y lanzar exploits sin ella es la causa principal de romper un servicio del cliente.
3. **Credenciales por defecto.** Casi siempre el primer intento y, en más de la mitad de las aplicaciones de este tema, la vía de entrada real.
4. **Vulnerabilidades públicas** de esa versión, leyendo el **rango real** de versiones afectadas en el aviso del fabricante, no deduciéndolo de la versión corregida más alta.
5. **Abuso de funcionalidad legítima**: subir un plugin o una plantilla, usar una consola de scripts, crear una tarea programada, cargar un `.war`, añadir un paso a un pipeline.

> [!important]+ Los dos pasos que separan una prueba senior
> El **paso 5** es la habilidad más durable del tema: funciona contra aplicaciones que no has visto nunca y no depende de que exista un CVE. Todas las aplicaciones de administración acaban ofreciendo una vía documentada para ejecutar código, porque desplegar código *es* su función.
>
> Y hay un paso que no está en la lista y que cambia el orden de todo lo demás: <mark style="background: #8000E1A6;">**preguntarse qué contiene la aplicación antes de preguntarse cómo conseguir una shell**</mark>. En buena parte de este catálogo el contenido *es* el objetivo y la shell es ruido añadido: un [[00 - Descubrimiento y enumeración de Confluence y Jira|Confluence]] se lee, un [[00 - Descubrimiento y enumeración de GitLab|GitLab]] se saquea, un [[06 - Identidad federada - Keycloak y los IdP autoalojados|Keycloak]] se suplanta. Ninguno de los tres necesita ejecución de código para producir el hallazgo crítico, y los tres la producen con mucho menos riesgo y mucho menos rastro.

# Señales · identificar la aplicación

Las rutas y cabeceras que delatan cada familia, recogidas de las notas del tema. <mark style="background: #ADCCFFA6;">Una sola petición a la ruta correcta ahorra media hora de fuzzing</mark>.

| Lo que ves | Aplicación | Nota |
| - | - | - |
| `/wp-login.php` · `/wp-admin` · `/wp-json/` · `/xmlrpc.php` | WordPress | carpeta de WordPress |
| `/wp-sitemap-users-1.xml` responde | WordPress ≥5.5 **enumerando usuarios** | <mark style="background: #FFB86CA6;">lista de autores regalada</mark> |
| `X-Generator` en la respuesta | Drupal o Joomla, con versión | carpeta del CMS |
| `/manager/html` · `/host-manager` · `/docs/` · `/examples/` | Tomcat | carpeta de Tomcat |
| `/api/json` · `/whoAmI/api/json` · `/script` · `/configureSecurity/` | Jenkins | carpeta de Jenkins |
| `/users/sign_up` accesible · `X-Next-Page` | GitLab, con **registro abierto** | carpeta de GitLab |
| `/rest/api/2/serverInfo` | Jira, y **devuelve la versión** | Atlassian |
| `/actuator/env` · `/env` · `/heapdump` | Spring Boot Actuator expuesto | catálogo · Actuator |
| `/cfdocs/` | ColdFusion | nota de ColdFusion |
| `/wls-wsat/` · `/console/` | WebLogic | Java empresarial |
| `/jmx-console/` · `/invoker/` | JBoss | Java empresarial |

## Lo que dice la respuesta

| Lo que ves | Qué significa | Qué haces |
| - | - | - |
| La versión **no** aparece a anónimos (GitLab, Confluence, Keycloak) | <mark style="background: #FF5582A6;">lanzar exploits aquí es la causa principal de romper un servicio del cliente</mark> | consíguela autenticado o por comportamiento; no dispares a ciegas |
| El panel de administración responde en el mismo host que la app funcional | superficie de gestión expuesta junto a la funcional | es el patrón del tema: ahí está el *foothold* |
| Credenciales por defecto aceptadas | en más de la mitad del catálogo, **es la vía real** | entra y pregunta qué contiene antes de buscar shell |
| Hay consola de scripts, subida de plugin, `.war`, plantilla o paso de pipeline | ejecución de código **documentada**, sin CVE | el paso 5: la habilidad más durable del tema |
| La aplicación es un repositorio, un wiki o un IdP | el **contenido es el objetivo** | léelo o suplanta; la shell es ruido añadido |

> [!danger]+ Sin control, no hay oráculo
> Antes de creerte una versión: <mark style="background: #FF5582A6;">lee el rango real de versiones afectadas en el aviso del fabricante</mark>, no lo deduzcas de la versión corregida más alta. Y antes de concluir que una ruta no existe, comprueba qué devuelve una ruta inventada del mismo prefijo: muchas de estas aplicaciones responden `200` con su página de login a cualquier ruta bajo `/`, y eso invalida todo el fingerprinting por ruta.

# El eje que la fuente no cubre: qué ve el defensor

Cada aplicación de este tema registra cosas distintas, y la diferencia es grande. No es un detalle de *blue team*: determina qué se puede hacer y en qué orden.

| Patrón | Aplicaciones |
| - | - |
| **Auditoría activada y completa** | Splunk (se indexa a sí mismo), Airflow, Harbor |
| **Auditoría existe pero está apagada** | <mark style="background: #FF5582A6;">Jenkins (requiere plugin), Keycloak (desactivada por realm), Joomla (plugin)</mark> |
| **Solo en edición de pago** | GitLab (los *audit events* son Premium/Ultimate) |
| **Nivel por defecto insuficiente** | Confluence y Jira: activados, pero sin cubrir lectura |
| **Prácticamente nada** | phpMyAdmin, Adminer, Ollama, Nagios |

<mark style="background: #FFB8EBA6;">El patrón dominante no es "no hay auditoría", es "la hay y nadie la encendió"</mark>. Para el informe eso es una recomendación de coste casi nulo y alto valor; para un operador, significa que el rastro depende del despliegue concreto y hay que comprobarlo, no suponerlo.

# El mapa del tema

| Categoría | Aplicaciones | Tratamiento |
| - | - | - |
| CMS | WordPress · Joomla · Drupal | Carpeta propia |
| Servlet y CI/CD | Tomcat · Jenkins · GitLab | Carpeta propia, 4 notas |
| Colaboración | **Atlassian** (Confluence, Jira) | Carpeta propia |
| Monitorización | Splunk · PRTG | Carpeta propia |
| Ticketing | osTicket | Nota única |
| Heredado | ColdFusion · CGI y Shellshock · IIS · thick clients | Nota o par de notas |
| **Catálogo por familias** | Actuator · observabilidad · paneles de datos · Java empresarial · cadena de suministro · datos e IA · identidad | [[Otras aplicaciones destacables\|Índice del catálogo]] |

> [!info]+ Por qué sigue vigente, y qué ha cambiado
> No son "aplicaciones viejas": siguen siendo objetivos de primera en bug bounty y red team. <mark style="background: #FFB8EBA6;">WordPress está en torno al **40 % de todos los sitios web**</mark> —en descenso desde un máximo de ~43,6 % en 2024-2025, pero todavía más que todos sus competidores juntos— y Jenkins y GitLab son el corazón del CI/CD de la mayoría de las organizaciones.
>
> Lo que ha cambiado desde que se escribió el material original (2021) es **dónde está el valor**: menos en el servidor comprometido y más en la **cadena de suministro** y la **identidad**. Comprometer un GitLab o un Argo CD no da un host, da la capacidad de poner código en todos los hosts; comprometer un Keycloak da la capacidad de ser cualquier usuario en todos los sistemas. Es un salto de categoría respecto al RCE clásico, y es el que justifica el orden de prioridades de este tema.

> [!info]+ Setup del lab
> Los ejercicios usan *vhosts* (`app.inlanefreight.local`, `dev...`, `blog...`) sobre una misma IP. Hay que añadirlos al `/etc/hosts` local tras levantar el objetivo:
> ```shell-session
> $ IP=10.129.42.195
> $ printf "%s\t%s\n" "$IP" "app.inlanefreight.local dev.inlanefreight.local blog.inlanefreight.local" | sudo tee -a /etc/hosts
> ```

El primer paso, común a todas: [[01 - Descubrimiento y enumeración de aplicaciones]].

> [!info]+ Fuentes
> - Cuota de WordPress: [W3Techs — Usage statistics of content management systems](https://w3techs.com/technologies/overview/content_management) es la fuente que citan todos los rastreadores; las cifras concretas de 2026 (~39,5–40,2 % y el máximo de ~43,6 %) proceden de recopilaciones secundarias que la referencian, así que conviene comprobar la cifra viva antes de usarla en un informe.
> - El estado de la auditoría de cada aplicación está verificado contra su documentación oficial en la nota correspondiente de este tema.
> - Consultado 2026-12-14.

# Reporte

Lo reportable aquí casi nunca es «la aplicación tiene un CVE»: es **la versión concreta que corre, expuesta y alcanzable**, con la credencial por defecto si la hubo o el endpoint sin autenticar que lo demuestra. El fingerprint es la evidencia, así que se captura tal cual lo devolvió el servidor. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

# Criterio de abandono

- Versión fijada, sin credenciales por defecto, sin CVE aplicable a **ese rango** y sin funcionalidad de despliegue accesible → la aplicación está cerrada. Documenta la versión y pasa a la siguiente; <mark style="background: #FFB8EBA6;">no fuerces un CVE de un rango vecino</mark>.
- No consigues la versión sin autenticar y el alcance no te da credenciales → **no dispares**. Reporta la exposición de la superficie de gestión, que ya es un hallazgo, y déjalo ahí.
- Ya tienes el contenido —el repositorio, el wiki, las identidades— → <mark style="background: #FFB86CA6;">el engagement ya tiene su hallazgo crítico</mark>. Buscar shell encima añade riesgo y rastro sin añadir severidad.
- Credenciales por defecto descartadas en todas las aplicaciones del inventario → vuelve a la enumeración: la credencial suele estar en otra de ellas (un `.env` en el GitLab, una conexión en el Jenkins), no en un diccionario.
- La aplicación no está en el catálogo del tema → el paso 5 sigue valiendo: busca su vía **documentada** de desplegar código, porque desplegar código es la función de todo panel de administración.

> [!info]+ Notas que sostienen cada paso
> [[01 - Descubrimiento y enumeración de aplicaciones|01 · descubrimiento]] · [[Otras aplicaciones destacables|catálogo por familias]] · [[00 - Descubrimiento y enumeración de GitLab|GitLab]] · [[00 - Descubrimiento y enumeración de Confluence y Jira|Atlassian]] · [[06 - Identidad federada - Keycloak y los IdP autoalojados|identidad federada]]. El recon que llega hasta aquí: `Red Team/Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md`. El reporte: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.
