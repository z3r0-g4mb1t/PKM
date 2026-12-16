---
tags:
  - Web/Red-Team
  - Jenkins
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Por qué Jenkins es el objetivo de mayor valor de una red interna: el almacén de credenciales, el modelo de permisos y los endpoints que lo revelan"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Arsenal de herramientas para Tomcat]]"
Nota siguiente: "[[01 - Ataques a Jenkins]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Jenkins es un servidor de automatización CI/CD escrito en Java</mark>, que suele correr dentro de un contenedor de servlets como [[00 - Descubrimiento y enumeración de Tomcat|Tomcat]] o con su Jetty embebido. En un pentest interno es, con diferencia, **el objetivo de mayor valor por unidad de esfuerzo**, y conviene entender por qué antes de empezar a enumerarlo.

# Por qué importa tanto

No es solo que ejecute código: es **para qué** existe. Un servidor de CI/CD tiene, por definición, tres cosas:

1. **El almacén de credenciales.** Jenkins necesita autenticarse contra todo lo que automatiza: repositorios Git, registros de contenedores, cuentas de nube, servidores de despliegue, bases de datos. <mark style="background: #FF5582A6;">Esas credenciales están guardadas, cifradas de forma reversible, en el propio servidor</mark> — porque Jenkins tiene que poder usarlas sin que nadie las teclee.
2. **Acceso de red a todo.** Está conectado a producción, a los repositorios y a los entornos de despliegue, normalmente a través de reglas de firewall que nadie más tiene.
3. **Privilegios locales excesivos.** Es habitual verlo corriendo como `root` en Linux o como `SYSTEM` en Windows, porque es lo que "simplemente funciona".

<mark style="background: #8000E1A6;">La consecuencia es que comprometer Jenkins no es un *foothold*: es, con frecuencia, el final del engagement</mark>. Y en una organización que publica software, es además acceso a la cadena de suministro.

# Fingerprinting

```shell-session
# La versión viaja en una cabecera propia, en casi todas las respuestas
$ curl -sI http://jenkins.inlanefreight.local:8080/ | grep -i '^x-jenkins'
X-Jenkins: 2.426.2
X-Jenkins-Session: 8f9a0c1d

# La página de login es inconfundible
$ curl -s http://jenkins.inlanefreight.local:8080/login | grep -i 'jenkins\|<title>'

# La API JSON responde incluso a anónimos si Overall/Read está concedido
$ curl -s http://jenkins.inlanefreight.local:8080/api/json?pretty=true | head -40
```

| Puerto | Papel |
| - | - |
| **8080** | La interfaz web y la API |
| **50000** | <mark style="background: #FFB8EBA6;">Puerto *inbound* de los agentes (JNLP/TCP)</mark>. El material antiguo lo llama "master ↔ slaves" |
| 8443 | HTTPS, si está configurado |

La cabecera `X-Jenkins` es el fingerprint más limpio que existe en cualquier aplicación: <mark style="background: #FFB86CA6;">devuelve la versión exacta, sin ambigüedad, en una petición a la raíz</mark>, y rara vez la filtra un proxy inverso porque no es la cabecera `Server`.

# El modelo de permisos, que es lo que decide todo

Jenkins no tiene "usuario normal" y "administrador": tiene una **matriz de permisos** agrupados por área, y la pregunta operativa no es "¿puedo entrar?" sino "¿qué permiso tengo?".

| Permiso | Qué habilita |
| - | - |
| `Overall/Read` | Ver la interfaz y la API. <mark style="background: #FF5582A6;">Parece inofensivo y no lo es</mark> |
| `Job/Build` | Lanzar un trabajo existente: ejecuta lo que ese trabajo haga |
| `Job/Configure` | **Modificar** qué hace un trabajo: ejecución de comandos por diseño |
| `Job/Workspace` | Leer el espacio de trabajo: código fuente y, a menudo, ficheros de configuración |
| `Overall/Administer` | Todo, incluida la consola de scripts |
| `Agent/Connect` | Registrar un agente nuevo contra el controlador |

> [!important]+
> <mark style="background: #8000E1A6;">`Job/Configure` y `Job/Build` son ejecución de comandos por definición del producto, no por un fallo</mark>. Un pipeline de CI/CD existe para ejecutar `sh`, `bat` o `powershell` en un nodo: ese es su trabajo. No hay CVE que parchear ahí.
>
> La consecuencia práctica, y lo que hay que comprobar siempre: **qué permisos tiene el usuario anónimo**. Si la matriz concede `Job/Build` a `Anonymous` —una configuración que se pone "temporalmente" y se queda—, hay ejecución de código sin autenticación, en cualquier versión, parcheada o no.

La configuración se ve en `/configureSecurity/`, y el permiso efectivo del usuario actual en:

```shell-session
$ curl -s http://jenkins:8080/whoAmI/api/json?pretty=true
$ curl -s "http://jenkins:8080/api/json?tree=jobs[name,url,buildable]&pretty=true"
```

`/whoAmI/` es el primer endpoint que hay que pedir: devuelve la identidad con la que te ve el servidor y las autoridades (roles) que te atribuye. Responde a anónimos.

# Endpoints de enumeración

| Ruta | Qué devuelve |
| - | - |
| `/whoAmI/api/json` | Identidad y roles efectivos |
| `/api/json?pretty=true` | Trabajos, vistas, nodos, modo de seguridad |
| `/people/` y `/asynchPeople/` | <mark style="background: #FFB8EBA6;">Listado de usuarios</mark>: nombres reales para la fase de credenciales |
| `/computer/api/json` | Los agentes: sistema operativo, arquitectura, ejecutores |
| `/pluginManager/api/json?depth=1` | **Plugins y sus versiones**: superficie de CVE propia |
| `/script` | La consola de Groovy. Un 200 aquí es el final del camino |
| `/credentials/` | Los identificadores de credenciales almacenadas (no sus valores) |
| `/configureSecurity/` | Modo de autenticación y matriz de permisos |

`/pluginManager/api/json` merece su propio párrafo: <mark style="background: #FFB86CA6;">la mayoría de las vulnerabilidades críticas de Jenkins no están en Jenkins sino en sus plugins</mark>, y una instancia típica tiene entre cuarenta y cien instalados. Enumerar versiones de plugins suele dar más que enumerar la versión del núcleo.

# De la versión al vector

| CVE | Versiones afectadas | Qué da |
| - | - | - |
| **CVE-2024-23897** | ≤ 2.441 y LTS ≤ 2.426.2 | Lectura de ficheros vía el CLI |
| **CVE-2018-1000861** + **CVE-2019-1003000** | ≤ 2.153 y LTS ≤ 2.138.1 | Ejecución de código sin autenticación |
| Permisos de `Anonymous` mal puestos | **Cualquiera** | Ejecución por diseño |

> [!warning]+
> Sobre **CVE-2024-23897** hay un matiz que cambia la estrategia y que casi nadie recoge. El propio equipo de seguridad de Jenkins lo precisa: <mark style="background: #FF5582A6;">un atacante **sin autenticar** solo puede leer las **primeras líneas** de un fichero —tres, en las versiones recientes sin plugins—, mientras que un usuario con `Overall/Read` lee el fichero completo</mark>.
>
> Eso suena a mitigación y no lo es, porque los ficheros que de verdad importan son cortos: `secrets/master.key` y `secrets/hudson.util.Secret` son los que permiten descifrar el almacén de credenciales, y <mark style="background: #8000E1A6;">caben en una línea</mark>. El límite de tres líneas protege `credentials.xml`; no protege las claves que lo abren.
>
> Es el tipo de detalle que decide si el intento merece la pena: con `Overall/Read` concedido a anónimos —lo habitual—, la limitación desaparece del todo.

El vector post-autenticación más rápido sigue siendo la consola de scripts, y el camino desde los secretos hasta las credenciales en claro: [[01 - Ataques a Jenkins]].

> [!info]+ Fuentes
> - [Jenkins — Securing Jenkins](https://www.jenkins.io/doc/book/security/) y [Managing Security](https://www.jenkins.io/doc/book/security/managing-security/) para el modelo de permisos y la matriz · [Remote access API](https://www.jenkins.io/doc/book/using/remote-access-api/) para `/api/json` y el parámetro `tree` · [Credentials](https://www.jenkins.io/doc/book/using/using-credentials/).
> - CVE-2024-23897: [aviso oficial de Jenkins (SECURITY-3314)](https://www.jenkins.io/security/advisory/2024-01-24/), que establece las versiones afectadas (≤ 2.441, LTS ≤ 2.426.2), las corregidas (2.442, LTS 2.426.3) y la distinción entre lectura parcial sin autenticar y lectura completa con `Overall/Read`. Incluido en el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).
> - Consultado 2026-12-14.
