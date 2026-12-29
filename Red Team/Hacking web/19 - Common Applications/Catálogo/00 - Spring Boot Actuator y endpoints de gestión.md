---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Enumeracion
Descripción: "Qué expone Actuator de verdad por defecto (menos de lo que se cuenta), y por qué encontrar heapdump o env significa que alguien configuró include=*"
Fecha de actualización: 2026-12-29
Nota previa: "[[Otras aplicaciones destacables]]"
Nota siguiente: "[[01 - Observabilidad - Grafana, Kibana, Zabbix y Nagios]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Spring Boot Actuator es el módulo de monitorización de Spring Boot</mark>: expone bajo `/actuator` un conjunto de endpoints HTTP para consultar el estado, la configuración y las métricas de la aplicación. Está en una fracción enorme de los microservicios Java de cualquier organización, porque la plantilla de proyecto corporativa lo incluye por defecto.

Es, por tanto, uno de los hallazgos más frecuentes en pruebas de API — y uno de los peor explicados, porque la mayoría del material repite una afirmación falsa.

# Lo que expone por defecto, de verdad

> [!warning]+
> La afirmación que circula —"Actuator expone `/heapdump` y `/env` por defecto"— es **incorrecta**, y sostenerla en un informe es un error verificable contra la documentación de Spring. Los valores reales:
>
> | Rama | Expuesto sobre HTTP por defecto |
> | - | - |
> | Spring Boot **1.x** | <mark style="background: #FF5582A6;">Casi todos los endpoints, sin autenticar</mark> |
> | Spring Boot **2.x** | Solo `health` e `info` |
> | Spring Boot **3.x** y posteriores | <mark style="background: #FFB8EBA6;">Solo `health`</mark> |
>
> `env`, `heapdump`, `beans`, `configprops`, `mappings` y `threaddump` **no** se exponen sobre HTTP por defecto en 2.x ni en 3.x.
>
> Y de ahí sale el matiz que convierte el hallazgo en algo mucho más interesante: <mark style="background: #8000E1A6;">si encuentras `/actuator/env` o `/actuator/heapdump` respondiendo, alguien puso `management.endpoints.web.exposure.include=*` en la configuración</mark>. No es un descuido del framework, es una decisión activa de alguien del equipo — normalmente copiada de un tutorial para depurar en desarrollo y promovida a producción sin revisar.

```shell-session
# Descubrir la base y el índice de endpoints
$ curl -s https://api.inlanefreight.local/actuator | jq '._links | keys'

# Rutas alternativas: no siempre es /actuator
$ ffuf -u https://api.inlanefreight.local/FUZZ -w <(printf 'actuator\nmanage\nmanagement\nadmin\nmonitoring\nactuator/health\n') -mc 200
```

El prefijo es configurable (`management.endpoints.web.base-path`), así que `/manage` y `/admin` son alternativas habituales. En Spring Boot 1.x los endpoints colgaban **de la raíz** (`/env`, `/health`, `/trace`), sin prefijo alguno.

# Los endpoints, por valor

| Endpoint | Qué da |
| - | - |
| `/actuator/heapdump` | <mark style="background: #FF5582A6;">Volcado de la memoria de la JVM: credenciales, tokens de sesión, claves</mark> |
| `/actuator/env` | Todas las propiedades de configuración, con los valores sensibles enmascarados |
| `/actuator/configprops` | Lo mismo, estructurado por bean de configuración |
| `/actuator/mappings` | **Todas las rutas** de la aplicación: el mapa de la API, endpoints no documentados incluidos |
| `/actuator/beans` | Los componentes cargados: revela qué librerías y qué integraciones hay |
| `/actuator/threaddump` | Volcado de hilos; a veces con datos en las trazas |
| `/actuator/loggers` | **Escritura**: permite subir el nivel de log en caliente |
| `/actuator/httpexchanges` | Las últimas peticiones HTTP, con sus cabeceras |
| `/actuator/metrics` | Métricas; `jvm.*`, y con nombres de endpoint personalizados |
| `/actuator/prometheus` | El mismo contenido en formato de exposición de Prometheus. La documentación de Spring lo describe como *«Exposes metrics in a format that can be scraped by a Prometheus server»* y avisa de que *«Requires a dependency on `micrometer-registry-prometheus`»*: no está si nadie añadió esa dependencia, y tampoco se expone por HTTP por defecto. Lo que se saca de ahí y de los exporters sueltos, en [[07 - Telemetría expuesta - Prometheus, exporters y pprof\|telemetría expuesta]] |

## `/heapdump`: cómo se explota de verdad

Aquí está el "para hacer X usa la herramienta Y" que hay que desarrollar. Descargar el `heapdump` es el paso fácil; <mark style="background: #FFB86CA6;">es un fichero HPROF de cientos de megas o varios gigas, y abrirlo mal gasta una tarde</mark>.

```shell-session
$ curl -s https://api.inlanefreight.local/actuator/heapdump -o hd.hprof
$ ls -lh hd.hprof

# Extracción dirigida con JDK Mission Control / jhat no escala; lo práctico:
$ java -jar visualvm.jar          # abre el HPROF y permite consultas OQL
```

La consulta que importa, en OQL sobre el volcado:

```sql
SELECT s.toString() FROM java.lang.String s
WHERE s.toString().contains("password")
```

Dos atajos que ahorran mucho tiempo:

- <mark style="background: #ADCCFFA6;">`strings` sobre el HPROF y un `grep` dirigido</mark> resuelve el 80 % de los casos sin cargar nada: `strings hd.hprof | grep -iE 'password=|secret=|AKIA[0-9A-Z]{16}|eyJ[A-Za-z0-9_-]{10,}'`. Es tosco, funciona, y es inmediato.
- `/actuator/env` enmascara los valores sensibles con `******`, pero **el heapdump no**: la contraseña que `env` oculta está en claro en la memoria. Por eso los dos endpoints se combinan: `env` dice *qué propiedades* existen y cómo se llaman, el heapdump da sus valores.

## `/mappings`: el endpoint infravalorado

Es el que más veces cambia el rumbo de una prueba de API y el que menos atención recibe. <mark style="background: #8000E1A6;">Devuelve el mapa completo de rutas de la aplicación</mark>, incluidos los endpoints internos, los de administración y los que no están en la documentación de la API ni en el frontend. Convierte el descubrimiento de superficie de un ejercicio de fuzzing en una lectura.

## `/loggers`: el único que escribe

```http
POST /actuator/loggers/org.springframework.web HTTP/1.1
Content-Type: application/json

{"configuredLevel":"TRACE"}
```

Subir el nivel de log en caliente no da ejecución de código, pero sí <mark style="background: #FFB8EBA6;">hace que la aplicación empiece a registrar cuerpos de petición y parámetros</mark>, lo que combinado con un endpoint de lectura de logs o con un [[02 - Log Injection|log injection]] abre caminos. Y es una modificación del estado de la aplicación: cuenta como acción intrusiva, hay que documentarla y revertirla.

# Telemetría y defensa

Lo que la organización ve cuando se consultan estos endpoints es, por defecto, **nada en particular**: son peticiones HTTP a rutas legítimas, con código 200, indistinguibles de las de la sonda de monitorización que las consulta cada treinta segundos. <mark style="background: #FF5582A6;">`/heapdump` es la excepción y es muy visible por otra vía</mark>: genera un volcado completo de la memoria, lo que provoca una pausa de la JVM y un pico de uso de disco y de red que sí aparece en cualquier panel de rendimiento.

> [!important]+ Para el informe
> 1. **No exponer nada más que `health`**, que es el valor por defecto de 3.x. `include=*` es la causa raíz de todo lo anterior.
> 2. **Puerto de gestión separado** (`management.server.port`), no accesible desde fuera. Es el patrón que Spring documenta y el que resuelve el problema de raíz.
> 3. **Autenticación sobre `/actuator`** mediante Spring Security, no solo confianza en que la ruta no se conozca.
> 4. Si se necesita `env` por operación, **`management.endpoint.env.show-values=NEVER`**.
>
> La 2 es la buena: separa la superficie de gestión de la superficie pública, y es lo que hace que el resto deje de importar.

Siguiente familia, la que más instancias expuestas tiene: [[01 - Observabilidad - Grafana, Kibana, Zabbix y Nagios|observabilidad]].

> [!info]+ Fuentes
> - [Spring Boot — Actuator Endpoints](https://docs.spring.io/spring-boot/reference/actuator/endpoints.html): la tabla de exposición por defecto (*"by default, only the health endpoint is exposed over HTTP and JMX"* en 3.x; `info, health` en 2.x), el aviso *"Since Endpoints may contain sensitive information, you should carefully consider when to expose them"*, y las propiedades `management.endpoints.web.exposure.include`, `management.endpoints.web.base-path`, `management.server.port` y `management.endpoint.env.show-values`.
> - Los defaults de 2.x verificados contra la [referencia de Spring Boot 2.0.7](https://docs.spring.io/spring-boot/docs/2.0.5.RELEASE/reference/html/production-ready-endpoints.html), donde la tabla de exposición marca `env` y `heapdump` como no expuestos sobre web.
> - Contexto de framework en [[04 - Internals de framework I - Spring (Java)]].
> - Consultado 2026-12-14.
