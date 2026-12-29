---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Enumeracion
Descripción: "Antes de atacar aplicaciones hay que descubrirlas"
Fecha de actualización: 2026-12-29
Nota previa: "[[00 - Introducción y metodología]]"
Nota siguiente: "[[00 - Estructura y roles de WordPress]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Antes de atacar aplicaciones hay que **descubrirlas**. En un rango con cientos o miles de hosts, browsear IP a IP es inviable: la clave es escanear puertos web y luego **capturar pantallazos en masa** para triar la superficie de ataque de un vistazo.

# Descubrimiento con Nmap

Un primer barrido de puertos web comunes sobre el scope:

```shell-session
$ sudo nmap -p 80,443,8000,8080,8180,8888,10000 --open -oA web_discovery -iL scope_list
```

Y un escaneo de servicios (`-sV`) sobre los hosts interesantes revela **qué** aplicación corre en cada puerto:

```shell-session
$ sudo nmap --open -sV 10.129.201.50
...
8000/tcp  open  http   Splunkd httpd
8080/tcp  open  http   Indy httpd 17.3.33.2830 (Paessler PRTG bandwidth monitor)
8089/tcp  open  ssl/http  Splunkd httpd (free license; remote login disabled)
```

<mark style="background: #ADCCFFA6;">Los puertos ya delatan aplicaciones</mark>: `8000`/`8089` → Splunk, `8080` → PRTG o Tomcat, `8009` (AJP) → Tomcat, `8081` → GitLab. Guardar la salida XML (`-oA`) es imprescindible: es la entrada de las herramientas de screenshotting.

# Screenshotting masivo: EyeWitness y Aquatone

Ambas toman el XML de Nmap y generan un **informe HTML con capturas** de cada app, categorizándolas y a veces sugiriendo credenciales por defecto:

```shell-session
$ eyewitness --web -x web_discovery.xml -d inlanefreight_eyewitness
$ cat web_discovery.xml | ./aquatone -nmap
```

<mark style="background: #FFB86CA6;">Con 26 hosts ya ahorran tiempo; con 500 o 5.000 son imprescindibles</mark>. El informe agrupa "high value targets" primero y clusteriza páginas similares.

# El flujo actual: httpx, gowitness y nuclei

EyeWitness y Aquatone siguen funcionando, pero el flujo de 2026 es distinto y conviene explicarlo con los comandos, no con los nombres.

```shell-session
# 1) Puertos web abiertos, rápido, desde el scope
$ naabu -list scope.txt -top-ports 1000 -silent -o ports.txt

# 2) Sondeo HTTP: qué responde, con qué tecnología y qué título
$ httpx -l ports.txt -title -tech-detect -status-code -content-length \
    -web-server -favicon -json -o httpx.json

# 3) Capturas, en paralelo, solo de lo que respondió
$ jq -r 'select(.status_code!=null) | .url' httpx.json | gowitness scan file -f - --screenshot-path shots/

# 4) Qué tecnología y qué vulnerabilidad conocida tiene cada una
$ nuclei -l <(jq -r .url httpx.json) -t http/technologies/ -t http/cves/ \
    -severity high,critical -rl 50 -o nuclei.txt
```

| Herramienta | Qué aporta de verdad |
| - | - |
| [`naabu`](https://github.com/projectdiscovery/naabu) | Descubrimiento de puertos mucho más rápido que `nmap` sobre rangos grandes; **no** sustituye a `-sV` |
| [`httpx`](https://github.com/projectdiscovery/httpx) | <mark style="background: #ADCCFFA6;">El pivote del flujo</mark>: de una lista de hosts a una lista de aplicaciones vivas, con tecnología y título |
| [`gowitness`](https://github.com/sensepost/gowitness) | Capturas con Chrome headless, más rápido y mantenido que EyeWitness |
| [`nuclei`](https://github.com/projectdiscovery/nuclei) | Tecnología y CVEs conocidas por plantilla → [[00 - Introducción a nuclei y el modelo de plantillas\|su nota dedicada]] |
| [`katana`](https://github.com/projectdiscovery/katana) | Crawling, para encontrar rutas y parámetros dentro de cada app |

> [!important]+ Las dos opciones de `httpx` que cambian el resultado
> `-favicon` y `-tech-detect` son las que convierten un inventario en una priorización, y casi nadie las usa.
>
> <mark style="background: #FF5582A6;">`-favicon` calcula el **hash mmh3 del favicon**</mark>, y eso identifica el producto aunque el título esté personalizado, la cabecera `Server` borrada y la página de login sea a medida. Es el fingerprint más resistente que existe para un panel corporativo, porque nadie cambia el icono. El mismo hash se consulta en Shodan con `http.favicon.hash:<valor>` para encontrar el resto de instancias de esa organización.
>
> `-tech-detect` usa los conjuntos de reglas de Wappalyzer, así que da el framework y la versión cuando el producto la declara — que es el paso 2 de la metodología y el que decide si hay CVE aplicable.
>
> La trampa que hay que conocer: <mark style="background: #FFB8EBA6;">`httpx` sigue redirecciones solo con `-fr`</mark>. Sin esa opción, un panel que responde `302` hacia `/login` se registra como un 302 sin título ni tecnología, y se descarta como vacío. Es el falso negativo más común de este flujo.

## Lo que ninguna de estas herramientas hace

El triaje de las capturas. <mark style="background: #8000E1A6;">Un informe de 500 pantallazos no es un resultado: es la misma lista de antes con imágenes</mark>. Lo que lo convierte en priorización es mirar con un criterio, y el criterio es el de la tabla siguiente.

Y hay una clase de objetivo que el screenshotting pierde del todo: las **APIs**. Devuelven JSON, no HTML, así que su captura es una página en blanco o un error, y se descartan visualmente aunque sean la superficie más rica del objetivo. Para esas, la señal está en `httpx.json`: `content-type: application/json`, títulos vacíos con código 200, o rutas como `/api`, `/v1`, `/graphql`, `/swagger`, `/openapi.json`.

# Cómo priorizar lo que aparece

El criterio no es "qué parece más vulnerable" sino **qué da más si cae**. Ordenado por eso:

| Prioridad | Señal | Por qué |
| - | - | - |
| 1 | **Identidad**: Keycloak, ADFS, un `/.well-known/openid-configuration` | <mark style="background: #FF5582A6;">Ser cualquier usuario en todo lo que confíe en él</mark> |
| 2 | **CI/CD y registros**: Jenkins, GitLab, Argo CD, Harbor, Nexus | Código en producción, y credenciales de despliegue |
| 3 | **Colaboración**: Confluence, wikis, SharePoint | La documentación de la infraestructura, con contraseñas dentro |
| 4 | **Monitorización**: Splunk, Grafana, Zabbix, PRTG | Credenciales contra todo lo monitorizado |
| 5 | **Paneles de datos**: phpMyAdmin, Adminer, MinIO, Jupyter | El acceso a los datos *es* la funcionalidad |
| 6 | **Consolas de despliegue**: Tomcat `/manager`, JBoss `/jmx-console` | RCE por funcionalidad documentada |
| 7 | **Vhosts `dev`/`qa`/`staging`** | Menos endurecimiento, modo depuración, datos de producción clonados |
| 8 | **Aplicación a medida** | Siempre se prueba: vulnerabilidades únicas, nadie las ha buscado antes |

Fuera de esa tabla queda una superficie que no es una aplicación que «caiga», sino una fuente de inventario: los **endpoints de métricas** (`/metrics`, `/actuator/prometheus`, los exporters en `9100` y el servidor Prometheus en `9090`). No se priorizan por impacto propio —el fabricante declara que las métricas no son secretas— sino porque acortan todo lo demás: dan hostnames internos, versiones exactas y rutas publicadas por el propio defensor. Se miran **antes** de atacar nada, no después: [[07 - Telemetría expuesta - Prometheus, exporters y pprof]].

> [!important]+
> La fila 7 merece un matiz que se pasa por alto. <mark style="background: #8000E1A6;">Un `staging` no es "una versión menos importante": suele ser una copia de producción con los datos reales y la mitad de los controles</mark>. Y un `dev` expuesto a Internet es, con frecuencia, el mismo código con `DEBUG=true`, lo que convierte cualquier error en una traza con rutas, versiones y a veces variables de entorno.
>
> La fila 8, por su parte, es la que más veces produce el hallazgo que nadie más tenía. El resto del listado se puede cubrir con escáneres; una aplicación a medida no, porque no hay plantilla que la conozca.

> [!important]+ El escáner es entrada, no sustituto
> <mark style="background: #FF5582A6;">Todos estos escaneos son datos de entrada para el análisis **manual**</mark>. Las vulnerabilidades más severas y más únicas salen de mirar, no del escáner. No se ataca el primer host que aparece: se termina el descubrimiento, se anota aplicación y versión de cada objetivo, y se ataca con criterio. La fase se apoya en el módulo de [[00 - Reconocimiento web|reconocimiento web]] para el fuzzing de vhosts, directorios y parámetros.

Con el inventario listo, empezamos por la más extendida de la web: [[00 - Estructura y roles de WordPress|WordPress]].

> [!info]+ Fuentes
> - [httpx](https://github.com/projectdiscovery/httpx) (`-favicon` con hash mmh3, `-tech-detect` sobre reglas de Wappalyzer, `-fr` para seguir redirecciones) · [naabu](https://github.com/projectdiscovery/naabu) · [gowitness](https://github.com/sensepost/gowitness) · [nuclei](https://github.com/projectdiscovery/nuclei) · [katana](https://github.com/projectdiscovery/katana).
> - [Shodan — búsqueda por `http.favicon.hash`](https://www.shodan.io/search/filters) para pivotar de un favicon al resto de instancias.
> - [EyeWitness](https://github.com/RedSiege/EyeWitness) y [Aquatone](https://github.com/michenriksen/aquatone), el flujo clásico que estas herramientas sustituyen.
> - Consultado 2026-12-14.
