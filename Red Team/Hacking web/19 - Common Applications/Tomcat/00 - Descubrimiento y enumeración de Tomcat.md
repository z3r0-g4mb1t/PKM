---
tags:
  - Web/Red-Team
  - Tomcat
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Identificar la versión exacta, los roles del manager y el conector AJP: lo que decide si Tomcat cae por credenciales, por CVE o por nada"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Detección y arsenal de Drupal]]"
Nota siguiente: "[[01 - Ataques a Tomcat]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Apache Tomcat es el contenedor de *servlets* de referencia: ejecuta aplicaciones Java (Servlets y JSP)</mark> y es lo que hay debajo de buena parte del Spring Boot desplegado en servidor. <mark style="background: #FFB8EBA6;">Aparece mucho más en interno que en externo</mark>, y encabeza casi siempre la lista de objetivos de alto valor de un barrido con EyeWitness: en una red corporativa grande es raro no encontrar una instancia con credenciales por defecto, y cada una es un *foothold* con ejecución de código.

# Puertos y arquitectura

Antes del fingerprinting conviene entender qué escucha, porque **cada conector es una superficie distinta**:

| Puerto | Conector | Qué expone |
| - | - | - |
| 8080 / 8443 | HTTP/HTTPS | La aplicación y, si están, `/manager` y `/host-manager` |
| **8009** | **AJP13** | <mark style="background: #FF5582A6;">Protocolo binario de confianza implícita: [[01 - Ataques a Tomcat\|Ghostcat]]</mark> |
| 8005 | Shutdown | Escribir `SHUTDOWN` en texto plano apaga el servidor |
| 1099, 9010… | JMX / RMI | Si está sin autenticar, RCE vía MBeans |

> [!important]+
> El 8009 es la diferencia entre un Tomcat normal y uno comprometido. <mark style="background: #FFB86CA6;">AJP se diseñó para hablar con un `mod_jk`/`mod_proxy_ajp` de confianza en la misma red</mark>, así que trata las cabeceras y atributos que recibe como ya validados. Exponerlo a cualquier red que no sea estrictamente la del proxy es el error de configuración más caro de Tomcat.
>
> El 8005 es igual de brutal y casi nadie lo prueba: `echo SHUTDOWN | nc host 8005` apaga el servidor. Si aparece abierto, es denegación de servicio con un comando — anótalo como hallazgo pero **no lo ejecutes** sin autorización explícita.

# Fingerprinting de versión

La versión es lo que decide todo lo demás, y hay cuatro sitios donde suele filtrarse:

```shell-session
# 1. Cabecera Server (a menudo la borra el proxy inverso)
$ curl -sI http://app-dev.inlanefreight.local:8080/ | grep -i '^server'

# 2. Página de error, que sí la trae aunque el proxy limpie la cabecera
$ curl -s http://app-dev.inlanefreight.local:8080/invalid | grep -iE 'Apache Tomcat/[0-9.]+'

# 3. La documentación por defecto, que casi nadie elimina
$ curl -s http://app-dev.inlanefreight.local:8080/docs/ | grep -i '<title>'
<title>Apache Tomcat 9 (9.0.30) - Documentation Index</title>

# 4. La página de estado del manager, si es accesible
$ curl -s http://host:8080/manager/status | grep -i 'JVM\|Tomcat'
```

<mark style="background: #8000E1A6;">La página de error es la fuente más fiable</mark>: el proxy inverso puede borrar la cabecera `Server`, pero el cuerpo de un 404 generado por Tomcat lleva la versión completa en el pie, y a menudo también la versión de la JVM. Si el administrador la ha personalizado (`<error-page>` en `web.xml`), queda la ruta 3.

## Cuando no hay versión

Si las cuatro fallan, quedan señales indirectas: la cookie `JSESSIONID`, la cabecera `X-Powered-By: Servlet/X.Y`, el comportamiento del *tilde enumeration* de rutas, o el propio contenido de `/docs/`. <mark style="background: #FFB8EBA6;">Saber que es Tomcat sin saber la versión ya vale</mark>: el vector de credenciales por defecto no depende de la versión.

# Ficheros clave

Dos ficheros en `conf/` justifican por sí solos cualquier LFI:

- **`tomcat-users.xml`** — credenciales y roles del manager, en texto plano.
- **`web.xml`** (*deployment descriptor*) — mapea rutas a clases (`<servlet-mapping>`). <mark style="background: #FF5582A6;">Objetivo prioritario ante un [[00 - Introducción a File Inclusion|LFI]]</mark>: revela servlets no enlazados, clases bajo `WEB-INF/classes/` y, con frecuencia, parámetros de configuración con credenciales.

```xml
<role rolename="manager-gui" />
<user username="tomcat" password="tomcat" roles="manager-gui" />
<user username="admin" password="admin" roles="manager-gui,admin-gui" />
```

Rutas habituales según el empaquetado: `/opt/tomcat/conf/`, `/usr/share/tomcat9/etc/`, `/etc/tomcat9/`, `C:\Program Files\Apache Software Foundation\Tomcat 9.0\conf\`.

## Los cuatro roles, y por qué importan

| Rol | Qué permite |
| - | - |
| `manager-gui` | La interfaz HTML de `/manager/html`: **desplegar un `.war`** |
| `manager-script` | La API HTTP de `/manager/text`: desplegar sin navegador, ideal para scripts |
| `manager-jmx` | Consultar y **modificar MBeans** por HTTP |
| `manager-status` | Solo `/manager/status`: lectura de métricas |
| `admin-gui` / `admin-script` | `/host-manager`: crear y borrar *virtual hosts* |

<mark style="background: #FFB86CA6;">`manager-script` es el rol más cómodo de explotar y el más olvidado al endurecer</mark>: permite desplegar con un solo `curl` —`PUT /manager/text/deploy?path=/x`— sin pasar por la interfaz. Y `manager-jmx` da ejecución de código indirecta: desde MBeans se puede, por ejemplo, reconfigurar el logger para escribir un fichero arbitrario.

# Enumeración del manager

```shell-session
$ gobuster dir -u http://web01.inlanefreight.local:8180/ \
    -w /usr/share/seclists/Discovery/Web-Content/tomcat.txt -t 20
/manager        (Status: 302)
/host-manager   (Status: 302)
/docs           (Status: 302)
/examples       (Status: 302)
```

Cuatro rutas y qué significa cada una:

| Ruta | Señal |
| - | - |
| `/manager/html` | 401 → existe y pide credenciales. 403 → existe pero hay restricción por IP |
| `/host-manager/html` | Igual, y además permite crear hosts virtuales |
| `/docs/` | La versión exacta, y que nadie endureció el despliegue |
| `/examples/` | <mark style="background: #FF5582A6;">Las aplicaciones de ejemplo</mark>: hay servlets que reflejan parámetros y sesiones |

`/examples/` merece atención propia: incluye `servlets/servlet/SessionExample`, que permite manipular atributos de sesión, y `jsp/snp/snoop.jsp`, que vuelca cabeceras y variables de entorno. No es RCE, pero es filtración de información y en ocasiones XSS, y su mera presencia indica una instalación sin tocar.

> [!important]+
> Distinguir **401 de 403** en `/manager/html` ahorra una hora de fuerza bruta inútil. <mark style="background: #8000E1A6;">Un 403 suele significar `RemoteAddrValve` con una lista blanca de IPs</mark> —la configuración por defecto desde Tomcat 7 restringe el manager a `127.0.0.1`—, y entonces ninguna credencial funcionará desde fuera. La vía pasa a ser un SSRF, un pivote, o la cabecera que el proxy inverso respete.

# De la versión al vector

Fijada la versión, el mapa de CVEs relevantes:

| CVE | Versiones | Condición |
| - | - | - |
| **CVE-2020-1938** (Ghostcat) | < 9.0.31 / 8.5.51 / 7.0.100 | AJP alcanzable |
| **CVE-2017-12617** | < 9.0.1 / 8.5.23 / 7.0.82 | `readonly=false` en el DefaultServlet |
| **CVE-2025-24813** | 11.0.0-M1–11.0.2, 10.1.0-M1–10.1.34, 9.0.0.M1–9.0.98 | <mark style="background: #FFB8EBA6;">Varias condiciones a la vez</mark> |

El detalle de cada uno, sus condiciones reales y por qué el último se explota menos de lo que su cobertura mediática sugiere, en [[01 - Ataques a Tomcat]].

El conector CGI tiene su propia nota, porque su vector es distinto: [[00 - Ataque a Tomcat CGI]].

> [!info]+ Fuentes
> - [Apache Tomcat — AJP Connector](https://tomcat.apache.org/tomcat-9.0-doc/config/ajp.html) (el aviso oficial de que AJP presupone una red de confianza) · [Manager App HOW-TO](https://tomcat.apache.org/tomcat-9.0-doc/manager-howto.html) (roles `manager-gui`, `manager-script`, `manager-jmx`, `manager-status`) · [Host Manager](https://tomcat.apache.org/tomcat-9.0-doc/host-manager-howto.html) · [Realm Configuration](https://tomcat.apache.org/tomcat-9.0-doc/realm-howto.html) (`tomcat-users.xml`).
> - [Apache Tomcat — Security Advisories](https://tomcat.apache.org/security.html) para el mapeo versión → CVE.
> - Consultado 2026-12-14.
