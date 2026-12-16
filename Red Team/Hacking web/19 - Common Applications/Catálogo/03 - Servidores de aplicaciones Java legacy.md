---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
Descripción: "WebLogic, WebSphere, JBoss y Struts2: por qué esta familia acumula las RCE sin autenticar más graves y qué tienen todas en común"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Paneles de base de datos y almacenamiento de objetos]]"
Nota siguiente: "[[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Los servidores de aplicaciones Java EE empresariales —WebLogic de Oracle, WebSphere de IBM, JBoss/WildFly de Red Hat— y el framework Struts2 comparten el historial de vulnerabilidades más severo de toda esta área. No es casualidad, y entender el porqué vale más que memorizar la lista de CVEs.

<mark style="background: #ADCCFFA6;">Todos ellos aceptan datos serializados o expresiones de una fuente remota y los procesan antes de autenticar</mark>. Esa es la raíz común: [[00 - Serialización en Java y el flujo readObject|deserialización Java]] en WebLogic y JBoss, inyección de expresiones OGNL en Struts2. Dos clases de fallo, un mismo patrón: el servidor interpreta la entrada en lugar de tratarla como dato.

# Por qué siguen vivos en 2026

Estos productos corren las aplicaciones que la organización no puede tocar: el ERP, el core bancario, el sistema de nóminas. <mark style="background: #FFB86CA6;">Parchear implica una ventana de parada que el negocio no concede</mark>, así que la respuesta habitual es segmentar en lugar de actualizar — y la segmentación falla en cuanto se consigue un punto de apoyo interno. Un WebLogic 10.3.6 en 2026 no es negligencia, es una decisión de riesgo tomada hace años y nunca revisada.

# Oracle WebLogic

```shell-session
# Fingerprint: la consola y el puerto característico
$ curl -sI http://wls.inlanefreight.local:7001/console/login/LoginForm.jsp
$ nmap -p 7001,7002 -sV --script=weblogic-t3-info wls.inlanefreight.local
```

| Puerto / ruta | Qué es |
| - | - |
| **7001** | HTTP y **T3**, el protocolo propietario de WebLogic, en el **mismo puerto** |
| 7002 | HTTPS / T3S |
| `/console/` | Consola de administración |
| `/wls-wsat/` | Servicio WS-Atomic Transaction, origen de varias RCE |

> [!important]+
> El detalle que define a WebLogic: <mark style="background: #FF5582A6;">el puerto 7001 habla HTTP y T3 a la vez</mark>, y T3 transporta objetos Java serializados. Eso significa que un WebLogic alcanzable por HTTP es también alcanzable por T3, aunque la consola esté protegida: la superficie de deserialización no está detrás de la autenticación web.
>
> `nmap --script=weblogic-t3-info` devuelve la versión exacta por T3 sin tocar HTTP, lo que además la obtiene cuando el `/console/` está restringido por IP. Es la forma correcta de versionar un WebLogic.

| CVE | Qué es |
| - | - |
| **CVE-2020-14882** | Path traversal en la consola → acceso **sin autenticar**; encadenada con la siguiente |
| **CVE-2020-14883** | Ejecución de código desde la consola, ya con acceso |
| **CVE-2017-10271** | RCE vía `XMLDecoder` en `/wls-wsat/`, sin autenticar |
| **CVE-2020-2551** | RCE por deserialización vía **IIOP** |

Las dos primeras afectan a WebLogic **10.3.6.0.0, 12.1.3.0.0, 12.2.1.3.0, 12.2.1.4.0 y 14.1.1.0.0**, están ambas en el catálogo de vulnerabilidades explotadas de CISA, y se encadenan: la primera pone al atacante dentro de la consola sin credenciales, la segunda convierte ese acceso en ejecución de comandos. <mark style="background: #8000E1A6;">Hubo además un *bypass* del primer parche de octubre de 2020</mark>, así que "parcheado en octubre de 2020" no es equivalente a "no vulnerable": hay que confirmar una versión actual, no la primera corrección.

# JBoss / WildFly

<mark style="background: #ADCCFFA6;">JBoss AS, hoy WildFly, es el servidor de aplicaciones de Red Hat</mark>. Sus problemas históricos no son CVEs sino **consolas de administración expuestas sin autenticación**, que era el comportamiento por defecto de las versiones antiguas.

```shell-session
$ for p in jmx-console web-console admin-console invoker/JMXInvokerServlet invoker/EJBInvokerServlet management; do
    printf '%-34s ' "$p"; curl -s -o /dev/null -w '%{http_code}\n' "http://jboss.inlanefreight.local:8080/$p/"
  done
```

| Ruta | Qué permite |
| - | - |
| `/jmx-console/` | <mark style="background: #FF5582A6;">Invocar cualquier MBean: despliegue remoto de un WAR → RCE</mark> |
| `/web-console/` | Equivalente, interfaz alternativa |
| `/invoker/JMXInvokerServlet` | Lo mismo **por objetos serializados**, sin interfaz |
| `/admin-console/` | Consola moderna; `admin:admin` en instalaciones descuidadas |
| `:9990/management` | API de gestión de WildFly |

El `JMXInvokerServlet` merece el subrayado: acepta objetos Java serializados por POST, lo que lo convierte en una superficie de deserialización explotable con un gadget de [`ysoserial`](https://github.com/frohoff/ysoserial) aunque las consolas web estén deshabilitadas. Es por lo que `jexboss` sigue encontrando instancias: comprueba las rutas de invocador, no solo las consolas.

# WebSphere

El de IBM, y el más opaco de los tres. Su vector clásico es el mismo que el de [[01 - Ataques a Tomcat|Tomcat]]: <mark style="background: #FFB8EBA6;">credenciales por defecto en la consola de administración (`system:manager`) y despliegue de un WAR</mark>. La consola suele estar en el puerto 9043 (HTTPS) o 9060 (HTTP).

Como el resto de la familia, también ha sufrido RCE por deserialización en su capa IIOP/SOAP; la diferencia es que su base instalada es más pequeña y está más segmentada, así que aparece menos.

# Apache Struts2

No es un servidor de aplicaciones sino un framework MVC, pero pertenece a esta familia por la misma razón: <mark style="background: #FFB86CA6;">evalúa expresiones OGNL procedentes de la petición</mark>.

| CVE | Vector |
| - | - |
| **CVE-2017-5638** | OGNL en la cabecera `Content-Type`. La de la brecha de Equifax |
| **CVE-2018-11776** | OGNL vía espacio de nombres, cuando no se define `namespace` en la configuración |
| **CVE-2023-50164** | Path traversal en la subida de ficheros → escritura de un web shell |

> [!warning]+
> El problema de Struts2 para un pentester es que **no se anuncia**. No hay cabecera, ni consola, ni puerto característico: es una librería dentro de un WAR. Las señales son indirectas: extensiones `.action` o `.do` en las rutas, el parámetro `struts.` en alguna URL, o el nombre del JAR si se consigue ver el `WEB-INF/lib` ([[01 - Decompilación de archivos Java|decompilando el WAR]]).
>
> <mark style="background: #8000E1A6;">La consecuencia operativa: en una prueba de caja negra, Struts2 casi siempre se descubre por la respuesta a la prueba, no por el fingerprint</mark>. Y la prueba de CVE-2017-5638 consiste en enviar una expresión OGNL en `Content-Type` — una sonda que, si el servidor es vulnerable, **ejecuta**. No existe una comprobación pasiva: hay que elegir entre una sonda inocua (una expresión aritmética cuyo resultado se refleje en una cabecera de respuesta) y una que ejecute un comando, y la primera es la correcta en un engagement.

# Telemetría

Lo común a la familia, y es malo para el defensor: <mark style="background: #FF5582A6;">la explotación por deserialización ocurre **antes** de cualquier autenticación y no genera evento de aplicación</mark>. En el log de acceso queda un POST a una ruta válida con código 200; nada distingue una petición T3 legítima de una con un gadget. Las señales reales son de segundo orden: un proceso hijo del servidor de aplicaciones (`java` lanzando `sh` o `cmd.exe`), una conexión saliente nueva, o una excepción en el log del servidor si el gadget falló.

Struts2 es la excepción parcial: un intento fallido de CVE-2017-5638 deja una excepción de OGNL en el log de la aplicación, bastante inconfundible.

> [!important]+ Para el informe
> 1. **Nunca exponer el puerto de gestión** (7001 de WebLogic, 9990 de WildFly, 9043 de WebSphere) fuera de la red de administración. Resuelve la mayor parte de la familia.
> 2. **Eliminar las aplicaciones de ejemplo y las consolas** que no se usan: `/wls-wsat/`, `/jmx-console/`, `/invoker/`. Es despliegue, no parcheo, y se puede hacer en caliente.
> 3. **Filtrar las clases deserializables** con un *allowlist* (`JEP 290` / `ObjectInputFilter` en JDK 9+, retroportado a 8u121). <mark style="background: #ADCCFFA6;">Es la única mitigación genérica de la clase entera</mark>, no de una CVE concreta.
> 4. **Alerta por proceso hijo del servidor de aplicaciones.** `java` no lanza shells en operación normal; es la detección más fiable para esta familia.
>
> La 3 y la 4 son las que escalan: cubren las vulnerabilidades que aún no se han publicado.

Siguiente: [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos|la cadena de suministro]].

> [!info]+ Fuentes
> - CVE-2020-14882 y CVE-2020-14883: [NVD CVE-2020-14882](https://nvd.nist.gov/vuln/detail/CVE-2020-14882) (*"easily exploitable vulnerability allows unauthenticated attacker with network access via HTTP"*) y [NVD CVE-2020-14883](https://nvd.nist.gov/vuln/detail/CVE-2020-14883); versiones 10.3.6.0.0, 12.1.3.0.0, 12.2.1.3.0, 12.2.1.4.0 y 14.1.1.0.0; ambas en el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog). El *bypass* del primer parche, en el [análisis de Tenable](https://www.tenable.com/blog/cve-2020-14882-oracle-weblogic-remote-code-execution-vulnerability-exploited-in-the-wild).
> - [Oracle — Critical Patch Updates](https://www.oracle.com/security-alerts/) para el mapeo versión → parche.
> - [Nmap — `weblogic-t3-info`](https://nmap.org/nsedoc/scripts/weblogic-t3-info.html) · [WildFly — Management interfaces](https://docs.wildfly.org/).
> - [Apache Struts — Security Bulletins](https://cwiki.apache.org/confluence/display/WW/Security+Bulletins) para CVE-2017-5638, CVE-2018-11776 y CVE-2023-50164.
> - [JEP 290 — Filter Incoming Serialization Data](https://openjdk.org/jeps/290) y [`ObjectInputFilter`](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/io/ObjectInputFilter.html), la mitigación genérica.
> - Consultado 2026-12-14.
