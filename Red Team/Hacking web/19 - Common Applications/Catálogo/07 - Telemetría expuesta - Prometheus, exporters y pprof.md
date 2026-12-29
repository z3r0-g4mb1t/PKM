---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Enumeracion
Descripción: "La única familia del catálogo cuyo fabricante declara la exposición como diseñada: el inventario que escribe el defensor, y dónde deja de ser informativa"
Fecha de actualización: 2026-12-29
Nota previa: "[[06 - Identidad federada - Keycloak y los IdP autoalojados]]"
Nota siguiente: "[[Endurecimiento de aplicaciones]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Esta familia rompe el patrón de las seis anteriores por una razón que conviene entender antes de tocar nada: <mark style="background: #ADCCFFA6;">es la única del catálogo donde el fabricante declara por escrito que la exposición es el comportamiento previsto</mark>. La documentación de seguridad de Prometheus lo dice sin rodeos — *«Throughout the Prometheus system, metrics are not considered secret»* — y su modelo de amenaza parte de que *«It is presumed that untrusted users have access to the Prometheus HTTP endpoint and logs»*.

Eso tiene dos consecuencias operativas opuestas, y mezclarlas es el error que convierte una buena superficie en un reporte cerrado como informativo:

- **Para reportar**, la fuga de métricas a secas está muerta. No es que sea de severidad baja: es que el fabricante la documenta como diseño. Hay que encontrar otra cosa, y la hay.
- **Para operar**, es la mejor superficie de reconocimiento de todo el catálogo, porque <mark style="background: #FFB86CA6;">lo que se lee no es una fuga accidental: es el inventario que el propio defensor mantiene al día, en formato máquina</mark>. Es el equivalente web de lo que en red interna hace [[02 - Descubrimiento sin escanear - fuentes internas de inventario|leer el inventario en vez de escanearlo]].

# Qué escucha en la pila de Prometheus, y en qué puerto

| Componente | Puerto por defecto | Qué es |
| - | - | - |
| Servidor Prometheus | `9090` | El que **almacena y consulta**. Trae la API HTTP completa y la UI |
| Pushgateway | `9091` | Receptor de métricas de trabajos efímeros |
| Alertmanager | `9093` (clustering en `9094`) | Enrutado de alertas |
| `node_exporter` | `9100` | Métricas de sistema operativo del host |
| Exporters de aplicación | **a partir de `9100`** — `mysqld_exporter` `9104`, `redis_exporter` `9121`… | Uno por tecnología: base de datos, cola, proxy |
| `blackbox_exporter` · `snmp_exporter` | `9115` (y `9110`) · `9116` | Los dos que **toman el objetivo de la URL**. Son SSRF por diseño, ver más abajo |
| `kube-state-metrics` | `8080` métricas · `8081` telemetría propia | Estado de los objetos de Kubernetes |
| `cAdvisor` | `9338` asignado en el registro | Métricas de contenedores |
| Cualquier app instrumentada | el puerto de la propia app, en `/metrics` | Lo más común y lo que más se olvida |

> [!info]+ El registro de puertos es público y es una herramienta de recon
> Los números no son folklore: el proyecto mantiene una **asignación formal** en [Default port allocations](https://github.com/prometheus/prometheus/wiki/Default-port-allocations), con los bloques *«Core components starting at 9090»* y *«Exporters starting at 9100»*. <mark style="background: #8000E1A6;">Eso convierte un puerto abierto en ese rango en una identificación de tecnología casi exacta antes de enviar una sola petición</mark>: `9104` dice MySQL, `9121` dice Redis, `9116` dice que hay SNMP detrás. Conviene reconsultarlo, porque se añaden entradas continuamente.

Todos hablan el **formato de exposición** de texto plano: líneas `nombre_metrica{etiqueta="valor",...} <número>`, precedidas de `# HELP` y `# TYPE`. <mark style="background: #FFB8EBA6;">La señal que confirma que lo que tienes delante es un endpoint de Prometheus y no otra cosa es `promhttp_metric_handler_requests_total`</mark>: la añade la librería oficial de Go, así que aparece en casi cualquier exporter escrito con ella.

# Lo que de verdad se saca: las etiquetas, no los valores

El error del recon superficial es leer los números. Los números son ruido operativo (uso de CPU, bytes transmitidos). <mark style="background: #8000E1A6;">El valor está en las **etiquetas**, porque las etiquetas son nombres propios de la infraestructura</mark>: hosts, rutas, versiones, nombres de base de datos, nombres de cola, identificadores de cliente.

Un ejemplo publicado: la investigación de Aqua Security de diciembre de 2024 documenta que la métrica `kube_ingress_path` de un fabricante de automóviles revelaba sus subdominios y rutas internas. Es decir, la enumeración de subdominios que [[05 - Enumeración de subdominios|normalmente cuesta horas de fuzzing]] estaba publicada, completa y mantenida, en un endpoint sin autenticar. Esa misma investigación estimó, vía Shodan, *«over 296,000 internet-facing exporters and 40,000 Prometheus servers»* — unos 336.000 en total.

Qué mirar primero, por rendimiento:

- `# HELP` y `# TYPE` de métricas con nombre **no estándar**: son las de la aplicación, y su nombre describe la lógica de negocio.
- Etiquetas `instance`, `pod`, `namespace`, `job`, `container`, `image`: el mapa de despliegue.
- Métricas de versión con el patrón `*_info` (`go_info`, `node_uname_info`, `*_build_info`): versión exacta de kernel, runtime y binario, que es con lo que se decide si hay un CVE aplicable.
- Cualquier etiqueta que contenga una **URL o una ruta**: ahí es donde se cuelan tokens, porque quien instrumentó el cliente HTTP etiquetó por URL completa en vez de por plantilla de ruta.

# El servidor Prometheus en el `9090`: de leer métricas a leer la configuración

Encontrar el servidor Prometheus y no solo un exporter cambia el nivel. La API HTTP es `GET` y no requiere nada si no hay proxy delante:

```shell-session
$ curl -s http://objetivo:9090/api/v1/targets | jq '.data.activeTargets[].discoveredLabels'
$ curl -s http://objetivo:9090/api/v1/labels
$ curl -s http://objetivo:9090/api/v1/label/instance/values
$ curl -s http://objetivo:9090/api/v1/status/config
```

- **`/api/v1/targets`** es el premio. Devuelve `activeTargets` y `droppedTargets`, y en cada uno los `discoveredLabels` — que la documentación define como las etiquetas **sin modificar** recuperadas del service discovery, antes del relabeling. <mark style="background: #FF5582A6;">Eso significa el inventario tal y como lo ve la organización por dentro: hostnames internos, puertos y pools de scrape, incluidos los objetivos que el relabeling descarta y que por tanto no aparecen en ninguna métrica</mark>.
- **`/api/v1/labels`** y **`/api/v1/label/<nombre>/values`** dan el vocabulario completo sin descargar todas las series. Para listar los nombres de métrica se consulta la etiqueta reservada `__name__` — la documentación de la API describe la forma genérica del endpoint pero no pone ese ejemplo concreto.
- **`/api/v1/status/config`** devuelve el fichero de configuración cargado, volcado como YAML en `data.yaml`.
- `/api/v1/status/runtimeinfo`, `/api/v1/status/buildinfo` y `/api/v1/metadata` completan el fingerprint.

> [!warning]+ El matiz de los secretos en `/status/config`, que es donde está el hallazgo
> La página de seguridad de Prometheus promete que *«Fields containing secrets in configuration files (marked explicitly as such in the documentation) will not be exposed in logs or via the HTTP API»*. La clave es el paréntesis: **la protección cubre los campos que el esquema tipa como secretos**, no cualquier cosa sensible que haya en el fichero. La propia documentación lo advierte en la frase siguiente — *«Secrets should not be placed in other configuration fields, as it is common for components to expose their configuration over their HTTP endpoint»*.
>
> <mark style="background: #FF5582A6;">Un token metido dentro de una URL de scrape, de un parámetro de query o del valor de una cabecera personalizada no está tipado como secreto y sale en claro</mark>. Esa es la diferencia entre «configuración expuesta», que es informativo, y «credencial expuesta», que no lo es.
>
> Matiz de documentación verificado el 2026-12-29: la sección de `/api/v1/status/config` **no** menciona redacción; el endpoint hermano `/api/v1/scrape_pools/config` (experimental) sí dice explícitamente *«Authentication credentials and other secrets are redacted»*. No deduzcas el comportamiento de uno a partir del otro: compruébalo contra la respuesta real.

# Los cuatro sitios donde deja de ser informativo

Aquí es donde esta superficie produce hallazgos reportables, y todos salen de la misma pregunta: *¿qué componente acepta entrada del atacante o actúa en su nombre?*

## 1 · `blackbox_exporter` y `snmp_exporter` son SSRF por diseño

La documentación de seguridad separa explícitamente los dos casos: *«Exporters generally only talk to one configured instance with a preset set of commands/requests, which cannot be expanded via their HTTP endpoint»*, **pero** Blackbox y SNMP toman el objetivo de un parámetro de la URL, así que cualquiera con acceso HTTP puede hacerles enviar peticiones a endpoints arbitrarios. Eso es exactamente el primitivo de [[01 - Introducción a SSRF|SSRF]], con dos agravantes: es una petición desde dentro de la red de monitorización, y el componente está diseñado para hablar con todo. La explotación sigue [[03 - Explotación de SSRF|el procedimiento estándar]], y el techo en entorno cloud es [[06 - De la SSRF al compromiso de la cuenta cloud|el de siempre]].

## 2 · El Pushgateway es escritura sin autenticar

*«Any user with access to the Pushgateway HTTP endpoint can create, modify and delete the metrics contained within»*. Y hay un segundo orden que casi nadie explota: el Pushgateway se scrapea normalmente con `honor_labels` activado, y la documentación avisa de que <mark style="background: #8000E1A6;">`honor_labels` elimina la protección que impide que un objetivo publique datos suplantando a otro</mark>. Traducido: con escritura en el Pushgateway se pueden **falsificar las métricas de cualquier otro objetivo**, que es manipulación de la telemetría de la víctima — material directo para la pata de evasión, no solo para el reporte.

## 3 · Las banderas `--web.enable-admin-api` y `--web.enable-lifecycle`

Son las dos únicas banderas que abren escritura, y ambas vienen **deshabilitadas por defecto** — por eso encontrarlas activas sí es un hallazgo de configuración, no una fuga informativa:

| Bandera | Qué abre |
| - | - |
| `--web.enable-admin-api` | La API administrativa bajo `/api/*/admin/`: `POST`/`PUT` sobre `/api/v1/admin/tsdb/snapshot`, `/api/v1/admin/tsdb/delete_series` y `/api/v1/admin/tsdb/clean_tombstones` |
| `--web.enable-lifecycle` | Recarga y apagado por HTTP: `/-/reload` y `/-/quit` |

`delete_series` es **destrucción de evidencia** y `/-/quit` es apagar el sistema de monitorización: <mark style="background: #FF5582A6;">ninguna de las dos se dispara en un engagement sin autorización escrita que lo cubra expresamente</mark>. Se demuestra que están accesibles —un `GET` sobre `/-/reload` responde distinto según la bandera, sin recargar nada— y se reporta con esa evidencia.

## 4 · `/debug/pprof`, el perfilador de Go

La nota al pie de la página de seguridad incluye entre lo que no debe estar en una red pública *«the /pprof endpoint of server components implemented in Go»*. Es el perfilador del runtime, y su volcado de heap es memoria del proceso. Aqua documentó además el vector de denegación de servicio: peticiones simultáneas a `/debug/pprof/heap?seconds={i}` fuerzan perfilado hasta agotar CPU y memoria, con pérdida de comunicación con el host en EC2 y caída repetida de pods en Kubernetes.

> [!danger]+ El DoS de `pprof` no se lanza, se demuestra
> <mark style="background: #FF5582A6;">Agotar un host de monitorización es un impacto real sobre producción y la detección de incidentes del cliente</mark>. En un engagement se documenta que el endpoint es alcanzable y sin autenticar, se cita la investigación, y se deja la explotación fuera salvo autorización expresa. Además, la postura del proyecto cierra la vía de reportarlo aguas arriba: *«We do not consider pure denial of service issues to be security vulnerabilities requiring private disclosure»*, y a la auditoría que lo señaló el equipo respondió *«Supporting good production practices trumps protecting users from gross misconfigurations»*. No hay CVE que esperar: es configuración del cliente.

# Dos cosas más que la documentación concede

- **Alertmanager sirve `/api/v2` con `Access-Control-Allow-Origin: *`**, y *«Any user with access to the Alertmanager HTTP endpoint has access to its data»*. Un origen cualquiera puede leer esa API desde el navegador de una víctima con acceso de red al Alertmanager — el patrón de pivote que explota [[03 - Pivote a aplicaciones internas|el XSS contra aplicaciones internas]]. La misma página reconoce que en la API *«there is no built in CSRF protection as that would break such use cases»*.
- **Inyección en PromQL.** Si la aplicación construye consultas con entrada del usuario sin escapar, el patrón vulnerable es el que la propia documentación pone como ejemplo: `up{job="<user_input>"}`. Es la clase de [[00 - Introducción a los ataques server-side|inyección server-side]] aplicada a un lenguaje de consulta que casi nadie revisa.

# Autenticación: por qué casi nunca está puesta

Prometheus soporta TLS y autenticación básica mediante un fichero aparte que se carga con `--web.config.file`, con los usuarios bajo `basic_auth_users:` y las contraseñas hasheadas con bcrypt. El detalle que explica el 336.000 de Aqua: <mark style="background: #FFB8EBA6;">la propia documentación marca la función como **experimental**</mark> — *«This is experimental and might change in the future»* — y la recomendación histórica del proyecto ha sido poner un proxy inverso delante. Un proxy inverso es trabajo de infraestructura que se pospone; el puerto, mientras tanto, queda abierto.

> [!info]+ Telemetría y defensa
> Del lado del defensor esto se cierra sin tocar Prometheus: red, no aplicación. Los endpoints de métricas van en una interfaz interna o detrás del proxy con autenticación, `/pprof` se bloquea por ruta en el proxy, y las dos banderas de administración se dejan como vienen. La señal de que alguien está leyendo el inventario es `promhttp_metric_handler_requests_total` creciendo desde orígenes que no son el servidor de scrape — el propio sistema cuenta quién le pregunta. La cara completa está en [[Endurecimiento de aplicaciones]].

> [!important]+ Antes de reportarlo
> Métricas expuestas, banner de versión o inventario legible **no son un hallazgo por sí solos**, y el fabricante lo respalda. Lo reportable es el exporter que hace SSRF, el Pushgateway escribible, la bandera de administración activa, el secreto en claro en `/status/config` o el `/pprof` alcanzable. El criterio para distinguirlos, y qué pasa si se envía lo primero, está en [[08 - Qué no reportar - falsos positivos, duplicados y N-A]].

> [!info]+ Fuentes
> - [Prometheus — Security model](https://prometheus.io/docs/operating/security/) · modelo de amenaza, exporters, Pushgateway, Alertmanager, banderas y `/pprof`.
> - [Prometheus — HTTP API](https://prometheus.io/docs/prometheus/latest/querying/api/) · rutas exactas de `/api/v1/targets`, `/status/config`, `/labels` y las TSDB Admin APIs.
> - [Prometheus — HTTPS and authentication](https://prometheus.io/docs/prometheus/latest/configuration/https/) · `--web.config.file`, `basic_auth_users`, estado experimental.
> - [Aqua Security — 300,000+ Prometheus Servers and Exporters Exposed to DoS Attacks](https://www.aquasec.com/blog/300000-prometheus-servers-and-exporters-exposed-to-dos-attacks/) (Yakir Kadkoda y Assaf Morag, 12-12-2024) · cifras de Shodan, `kube_ingress_path`, el vector de `/debug/pprof/heap`.
