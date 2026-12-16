---
tags:
  - Web/Red-Team
  - Atlassian
  - Pentesting/Explotacion
Descripción: "Qué hace exactamente cada CVE crítica, por qué la cadena habitual crea un administrador en vez de ejecutar código, y el riesgo de los exploits destructivos"
Fecha de actualización: 2026-12-14
Nota previa: "[[00 - Descubrimiento y enumeración de Confluence y Jira]]"
Nota siguiente: "[[02 - Detección y arsenal de Confluence y Jira]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Las vulnerabilidades de Confluence siguen un patrón que conviene entender antes de mirar ninguna en particular: <mark style="background: #ADCCFFA6;">la mayoría no dan ejecución de código directa, sino **privilegios de administrador de la aplicación**</mark>. Y con privilegios de administrador, la ejecución de código es una funcionalidad documentada.

Ese es el cambio de perspectiva: el objetivo del exploit no es la shell, es la cuenta.

# Por qué administrador equivale a ejecución de código

Confluence permite a un administrador:

- **Instalar aplicaciones** (plugins) desde un fichero, que es código Java arbitrario ejecutado en la JVM.
- Configurar **macros de usuario**, que admiten plantillas Velocity.
- Modificar la configuración del sistema, incluidas rutas y orígenes de datos.

<mark style="background: #FFB86CA6;">Instalar un plugin es el equivalente exacto del `.war` de [[01 - Ataques a Tomcat|Tomcat]] o de la aplicación personalizada de [[01 - Ataques a Splunk|Splunk]]</mark>: funcionalidad legítima que otorga ejecución de código por diseño, sin ninguna vulnerabilidad de por medio. Por eso una escalada de privilegios en Confluence se clasifica como crítica aunque su descripción técnica diga solo "broken access control".

Jira funciona igual: un administrador puede instalar aplicaciones y, en versiones con el motor de plantillas activo, ejecutar código desde la configuración.

# Las cuatro CVEs que importan

## CVE-2023-22518 — autorización incorrecta

Afecta a **todas** las versiones de Confluence Data Center y Server anteriores a 7.19.16, 8.3.4, 8.4.4, 8.5.3 y 8.6.1. Es una comprobación de autorización ausente en un endpoint de restauración, que permite a un atacante **no autenticado** reinicializar la instancia y crear una cuenta de administrador.

> [!danger]+
> Es la vulnerabilidad más peligrosa de explotar de todo este tema, y no por lo que permite sino por **lo que rompe**. <mark style="background: #FF5582A6;">El endpoint afectado restaura un fichero de respaldo sobre la instancia: usarlo mal destruye el contenido del Confluence</mark> — es decir, borra el wiki corporativo del cliente.
>
> Fue además el vector de campañas de ransomware precisamente por eso: la capacidad destructiva venía incluida.
>
> En un engagement, esta CVE **no se explota** salvo autorización explícita, por escrito y con copia de seguridad confirmada. Se reporta por coincidencia de versión, con la referencia al aviso de Atlassian, y se demuestra como máximo que el endpoint responde — nunca completando la acción. Es uno de los pocos casos donde la demostración del impacto vale menos que el riesgo de causarlo.

## CVE-2023-22515 — control de acceso roto

Afecta a Confluence 8.0.0 – 8.5.1; <mark style="background: #FFB8EBA6;">las versiones anteriores a 8.0.0 **no** están afectadas</mark>. Permite a un atacante no autenticado crear cuentas de administrador en instancias accesibles desde Internet.

Atlassian documentó evidencia de explotación por un actor estatal conocido antes incluso de la publicación, y está en el catálogo de vulnerabilidades explotadas de CISA desde octubre de 2023. Es, de las cuatro, la que más probablemente ya haya sido usada contra un objetivo antes de que llegues tú — lo que significa que conviene buscar **cuentas de administrador que no deberían existir** como parte de la revisión.

## CVE-2022-26134 — inyección OGNL

Afecta a Confluence 1.3.0 – 7.18.0. A diferencia de las dos anteriores, esta **sí** es ejecución de código directa y sin autenticar, mediante inyección de expresiones OGNL en la URL. Fue masivamente explotada en 2022 y sigue apareciendo en instancias olvidadas.

<mark style="background: #8000E1A6;">Su interés técnico va más allá de Confluence</mark>: OGNL es el lenguaje de expresiones de varios productos Java (Struts2 entre ellos), y el patrón —inyectar una expresión que el servidor evalúa— es el mismo que en [[00 - Motores de plantillas e introducción a SSTI|SSTI]]. Entender una es entender la otra.

## CVE-2019-11581 — SSTI en Jira

Afecta a Jira Server 4.4.0 – 8.2.2 en varias ramas. Inyección de plantilla en el formulario de contacto del administrador, que lleva a ejecución de código. Requiere que ese formulario esté habilitado o que exista una dirección de correo SMTP configurada — una precondición que a menudo se cumple.

# El camino post-administrador

Con privilegios de administrador, por orden de ruido creciente:

1. **Leer.** Es lo que se vino a buscar: espacios privados, adjuntos, la configuración. No requiere instalar nada y es el objetivo real ([[00 - Descubrimiento y enumeración de Confluence y Jira|enumeración con CQL]]).
2. **Los enlaces de aplicación** (`/rest/applinks/`): Confluence y Jira suelen estar enlazados entre sí y con Bitbucket y Bamboo, con credenciales de confianza mutua. <mark style="background: #FFB86CA6;">Un administrador de Confluence puede moverse al Jira enlazado</mark> sin volver a autenticarse.
3. **La configuración de la base de datos** (`confluence.cfg.xml` en el *home* de la aplicación): credenciales de la base de datos en claro o cifradas de forma reversible.
4. **Instalar un plugin.** Ejecución de código, y la acción más visible de todas.

> [!important]+
> El orden importa y casi siempre se invierte. <mark style="background: #FF5582A6;">En Confluence, el paso 1 suele cerrar el engagement</mark>: el valor está en el contenido, no en la shell. Instalar un plugin para conseguir ejecución de código en un wiki aporta poco impacto incremental sobre "tengo acceso de administrador y he leído la documentación completa de vuestra infraestructura", y a cambio añade una acción destacada en el registro de auditoría y un artefacto que hay que limpiar.
>
> La excepción es cuando el objetivo declarado del ejercicio es el movimiento lateral desde el host, y entonces el paso 4 tiene sentido — con la cadena de enlaces de aplicación del paso 2 como alternativa, que es más silenciosa y suele llegar más lejos.

Lo que cada una de estas acciones deja registrado, y las herramientas, en [[02 - Detección y arsenal de Confluence y Jira]].

> [!info]+ Fuentes
> - [Atlassian — CVE-2023-22518](https://confluence.atlassian.com/security/cve-2023-22518-improper-authorization-vulnerability-in-confluence-data-center-and-confluence-server-1311473907.html) y su [FAQ](https://support.atlassian.com/atlassian-knowledge-base/kb/faq-for-cve-2023-22518/) · [CVE-2023-22515](https://confluence.atlassian.com/security/cve-2023-22515-privilege-escalation-vulnerability-in-confluence-data-center-and-server-1295682276.html) (evidencia de explotación por un actor estatal; rango 8.0.0–8.5.1).
> - [Atlassian — Security Advisories](https://www.atlassian.com/trust/security/advisories) y el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).
> - [Confluence — Managing add-ons / apps](https://confluence.atlassian.com/doc/managing-add-ons-or-plugins-294253215.html) (la instalación de aplicaciones es una capacidad de administrador) · [Application links](https://confluence.atlassian.com/doc/linking-to-another-application-360677606.html) · [Confluence home directory y `confluence.cfg.xml`](https://confluence.atlassian.com/doc/confluence-home-and-other-important-directories-590259707.html).
> - Consultado 2026-12-14.
