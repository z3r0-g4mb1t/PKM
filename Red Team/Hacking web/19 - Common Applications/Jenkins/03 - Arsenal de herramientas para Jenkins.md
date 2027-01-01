---
tags:
  - Web/Red-Team
  - Jenkins
  - Pentesting/Enumeracion
  - Tipo/Arsenal
Descripción: "Por qué aquí el mejor arsenal es curl contra la API, qué aportan nuclei y los escáneres de plugins, y el criterio para no pasarse del alcance"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Detección y evasión en Jenkins]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de Splunk]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Jenkins es el caso donde <mark style="background: #ADCCFFA6;">la herramienta más valiosa es `curl` contra su propia API</mark>, no un escáner. La razón es que Jenkins documenta y expone una API REST completa, así que la enumeración no requiere adivinar nada: se pregunta.

# Fase 1: la API, que responde casi todo

```shell-session
# Identidad efectiva y roles. Siempre lo primero.
$ curl -s http://jenkins:8080/whoAmI/api/json?pretty=true

# Versión exacta, en una cabecera
$ curl -sI http://jenkins:8080/ | grep -i '^x-jenkins'

# Trabajos, con el dato que importa: si se pueden lanzar
$ curl -s "http://jenkins:8080/api/json?tree=jobs[name,url,buildable,color]&pretty=true"

# Plugins y versiones: la mayor superficie de CVE
$ curl -s "http://jenkins:8080/pluginManager/api/json?depth=1&tree=plugins[shortName,version,enabled]" \
  | tr ',' '\n' | grep -E 'shortName|version'

# Agentes: sistemas operativos y arquitecturas alcanzables
$ curl -s http://jenkins:8080/computer/api/json?pretty=true
```

El parámetro **`tree`** es lo que convierte la API en algo manejable: `/api/json` sin él devuelve megabytes; con `tree=jobs[name,buildable]` devuelve exactamente lo que necesitas. <mark style="background: #FFB8EBA6;">Está documentado en la propia API, en `/api/`</mark>, junto con el soporte de XPath para la variante XML.

> [!important]+
> <mark style="background: #8000E1A6;">Si `/whoAmI/api/json` devuelve autoridades y `/api/json` responde 200 sin credenciales, ya tienes el hallazgo</mark>: el usuario anónimo tiene `Overall/Read`. Eso por sí solo es reportable —filtra nombres de usuario, trabajos, agentes y versiones de plugins— y además elimina la limitación de lectura parcial de CVE-2024-23897.
>
> Comprobarlo cuesta dos peticiones. Es la mejor relación hallazgo/esfuerzo de toda la aplicación.

# Fase 2: versión y CVEs

```shell-session
$ nuclei -u http://jenkins:8080 -tags jenkins -severity high,critical -sresp -srd ./ev
$ nuclei -u http://jenkins:8080 -id CVE-2024-23897 -v
```

| Herramienta | Qué aporta |
| - | - |
| `nuclei -tags jenkins` | Comprobaciones de versión y de endpoints expuestos |
| `nmap --script http-jenkins-*` | Dentro de un escaneo de red, para descubrimiento |
| **jenkins-attack-framework** | Enumeración y abuso de credenciales con una cuenta válida |
| Metasploit `jenkins_enum` / `jenkins_script_console` | Enumeración y ejecución post-autenticación |

**El límite de todos**: ninguno enumera plugins y los contrasta contra los avisos de Jenkins, que es donde está la mayoría de las vulnerabilidades críticas. Eso hay que hacerlo con la consulta de `pluginManager` de la fase 1 y comparar a mano contra [los avisos de seguridad](https://www.jenkins.io/security/advisories/), que están publicados por plugin y versión.

<mark style="background: #FFB86CA6;">Es trabajo manual y es donde está el hallazgo que nadie más encuentra</mark>: una instancia con el núcleo parcheado y cuarenta plugins sin actualizar es el caso normal, no la excepción.

# Fase 3: con acceso autenticado

```shell-session
# El CLI oficial: se descarga del propio servidor
$ wget http://jenkins:8080/jnlpJars/jenkins-cli.jar
$ java -jar jenkins-cli.jar -s http://jenkins:8080/ -auth user:token who-am-i
$ java -jar jenkins-cli.jar -s http://jenkins:8080/ -auth user:token list-jobs
```

El CLI oficial es la herramienta correcta para operar con credenciales válidas, y tiene una ventaja importante sobre cualquier script: <mark style="background: #ADCCFFA6;">es el cliente que el producto espera</mark>, así que su tráfico no se distingue del de un administrador. Usa tokens de API (`-auth usuario:token`) en lugar de la contraseña, que es también lo que recomienda la documentación.

Para el almacén de credenciales con acceso a la consola de scripts, la propia API de Jenkins descifra: ver [[01 - Ataques a Jenkins]]. Para descifrar offline a partir de los ficheros (`master.key`, `hudson.util.Secret`, `credentials.xml`) hay utilidades públicas, y el algoritmo es reimplementable en pocas líneas.

# Fase 4: lo que sigue

| Herramienta | Para qué |
| - | - |
| `cfr` / `vineflower` | Decompilar los `.jpi`/`.hpi` de `plugins/` si sospechas de uno ([[01 - Decompilación de archivos Java\|decompilación]]) |
| `trufflehog` / `gitleaks` | Secretos en los espacios de trabajo: ahí está el código de la organización |
| `syft` + `grype` | Dependencias de los artefactos construidos |
| El propio Jenkins | <mark style="background: #FF5582A6;">Los espacios de trabajo contienen el código fuente de producción</mark>, con sus credenciales en ficheros de configuración |

`Job/Workspace` es el permiso infravalorado: sin ejecutar nada, da acceso de lectura al código fuente de todo lo que la organización construye, incluidos los `.env`, `application.properties` y `appsettings.json` que acompañan al código.

# El criterio que importa aquí más que en ninguna otra aplicación

> [!danger]+
> Jenkins es la aplicación donde es más fácil **excederse del alcance sin darse cuenta**. <mark style="background: #FF5582A6;">Lanzar un trabajo existente no es una acción de lectura</mark>: puede desplegar a producción, publicar un artefacto, enviar notificaciones a un canal de la empresa o modificar infraestructura. Un "a ver qué hace este job" puede ser un cambio en producción.
>
> Reglas prácticas:
> - **Nunca lanzar un trabajo existente** sin leer antes su `config.xml` y entender qué hace.
> - **Nunca modificar un trabajo existente**; si hace falta ejecutar algo, crear uno nuevo con nombre identificable y borrarlo después.
> - **No usar las credenciales extraídas** sin autorización explícita: muchas apuntan a infraestructura de terceros ([[01 - Ataques a Jenkins|el almacén de credenciales]]).
> - Documentar cada acción con marca de tiempo, porque el cliente **no** tiene registro de auditoría salvo que haya instalado el plugin, y tu documentación va a ser la única fuente de verdad en la revisión posterior.

Siguiente aplicación, la de monitorización que también ejecuta código por diseño: [[00 - Descubrimiento y enumeración de Splunk|Splunk]].

> [!info]+ Fuentes
> - [Jenkins — Remote access API](https://www.jenkins.io/doc/book/using/remote-access-api/) (el parámetro `tree`, XPath, autenticación por token) y la referencia viva en `/api/` de cada instancia · [Jenkins CLI](https://www.jenkins.io/doc/book/managing/cli/) (descarga de `jenkins-cli.jar` desde `/jnlpJars/`, `-auth`) · [API tokens](https://www.jenkins.io/doc/book/security/managing-security/#api-token).
> - [Jenkins — Security advisories](https://www.jenkins.io/security/advisories/), publicados por plugin y versión.
> - [nuclei](https://github.com/projectdiscovery/nuclei) · [jenkins-attack-framework](https://github.com/Accenture/jenkins-attack-framework) · [trufflehog](https://github.com/trufflesecurity/trufflehog) · [gitleaks](https://github.com/gitleaks/gitleaks).
> - Consultado 2026-12-14.
