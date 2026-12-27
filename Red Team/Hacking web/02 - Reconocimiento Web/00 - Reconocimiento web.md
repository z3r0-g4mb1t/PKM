---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
  - Tipo/Introduccion
Descripción: "El reconocimiento web (web reconnaissance) es la recopilación sistemática y metódica de información sobre un sitio o aplicación web objetivo"
Fecha de actualización: 2026-12-15
Nota previa:
Nota siguiente: "[[01 - WHOIS]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
<mark style="background: #ADCCFFA6;">El reconocimiento web (`web reconnaissance`) es la recopilación sistemática y metódica de información sobre un sitio o aplicación web objetivo</mark>. Es la fase preparatoria que precede a cualquier análisis o explotación: define **qué** vas a atacar antes de plantearte el **cómo**. En la metodología del pentest se encuadra dentro de la fase `Information Gathering`, y en bug bounty es —sin discusión— la actividad que más separa a un cazador mediocre de uno rentable: <mark style="background: #FF5582A6;">cada activo que el objetivo expuso por descuido y olvidó es un punto de entrada que el resto de cazadores aún no ha mirado</mark>.

> [!important]+ ¿Primera vez ante este objetivo? Empieza por el mapa
> Esta nota explica **qué es** el recon y cómo encaja cada pieza. Cuando ya estés **delante de una web real** y quieras saber *qué hacer y en qué orden según lo que vayas obteniendo*, salta al [[34 - Playbook y árbol de decisión del recon web|playbook y árbol de decisión]] (con su [[Mapa de decisión del recon web.canvas|mapa visual]]): es el índice operativo de toda la fase, enlazado a cada técnica. Vuelve aquí para el **porqué**; usa el mapa para el **cómo**.

> [!info]+ Recon web ≠ OSINT como disciplina
> Esta área cubre el recon **técnico de web**. La disciplina **OSINT** completa —personas, SOCMINT, empresas, brechas, GEOINT, dark web, OPSEC del investigador— vive en su propia área: [[OSINT.base|OSINT]]. Se cruzan (el [[OSINT de infraestructura.base|OSINT de infraestructura]] enlaza aquí), pero el grueso del OSINT humano/social no es web.

![[penetration_testing_process.png]]

El recon persigue <mark style="background: #ADCCFFA6;">cuatro objetivos</mark>:

- **Identificar activos** (`assets`): descubrir <mark style="background: #FFB8EBA6;">todos los componentes accesibles públicamente</mark> —páginas, subdominios, direcciones IP, tecnologías—. Construye el mapa de la presencia online del objetivo.
- **Descubrir información oculta**: localizar <mark style="background: #FFB8EBA6;">datos expuestos por descuido</mark> —archivos de backup, ficheros de configuración, documentación interna, credenciales filtradas en repositorios—. Estos hallazgos suelen ser puntos de entrada directos.
- **Analizar la superficie de ataque**: evaluar tecnologías, versiones, configuraciones y posibles vectores. <mark style="background: #FFB86CA6;">Cuanto mayor es la superficie expuesta, más probable es que exista un eslabón débil</mark>.
- **Reunir inteligencia**: información aprovechable para explotación posterior o ingeniería social —personal clave, direcciones de correo, patrones de nomenclatura de cuentas y hosts—.

La asimetría es la clave: el atacante usa esta información para **adaptar** su ataque a las debilidades concretas del objetivo y rodear las defensas; el defensor hace el mismo recon para **parchear** esas debilidades antes de que alguien las encuentre. <mark style="background: #FFB8EBA6;">Quien tiene el mapa más completo de la superficie de ataque juega con ventaja</mark>, sea cual sea el lado.

# Reconocimiento activo vs pasivo

El reconocimiento se divide en dos metodologías con un compromiso fundamental entre **profundidad de información** y **riesgo de detección**.

## Reconocimiento activo

<mark style="background: #ADCCFFA6;">En el reconocimiento activo interactúas directamente con los sistemas del objetivo para extraer información</mark>. Es más directo y suele dar una visión más completa de la infraestructura, pero <mark style="background: #FFB86CA6;">cada interacción deja rastro</mark>: genera tráfico que un `IDS`, un `WAF` o un equipo de *blue team* pueden registrar y correlacionar.

| **Técnica**              | **Descripción**                                                     | **Ejemplo**                                                              | **Herramientas**                 | **Riesgo de detección**                                          |
| ------------------------ | ------------------------------------------------------------------- | ------------------------------------------------------------------------ | -------------------------------- | ---------------------------------------------------------------- |
| `Port Scanning`          | Identificar puertos y servicios abiertos                            | Escanear con `nmap` los puertos 80 (HTTP) y 443 (HTTPS)                  | `nmap`, `masscan`, `RustScan` | Alto: la interacción directa puede disparar IDS y firewalls      |
| `Vulnerability Scanning` | Probar vulnerabilidades conocidas (software obsoleto, *misconfigs*) | Lanzar Nessus contra una app buscando `SQLi` o `XSS`                     | Nessus, OpenVAS, `nikto`         | Alto: los escáneres envían *payloads* de explotación detectables |
| `Network Mapping`        | Mapear la topología de red y sus relaciones                         | `traceroute` para revelar saltos e infraestructura                       | `traceroute`, `nmap`             | Medio-Alto: el tráfico inusual levanta sospechas                 |
| `Banner Grabbing`        | Leer los *banners* de los servicios                                 | Conectar al puerto 80 y leer el banner HTTP para identificar el servidor | `netcat`, `curl`                 | Bajo: interacción mínima, pero registrable                       |
| `OS Fingerprinting`      | Identificar el sistema operativo                                    | `nmap -O` para distinguir Windows/Linux                                  | `nmap`, `xprobe2`                | Bajo: alguna técnica avanzada es detectable                      |
| `Service Enumeration`    | Determinar versiones exactas de servicios                           | `nmap -sV` para saber si corre Apache 2.4.50 o Nginx 1.18.0              | `nmap`                           | Bajo: registrable, pero rara vez alerta                          |
| `Web Spidering`          | Rastrear el sitio para mapear páginas, directorios y archivos       | Burp Spider / OWASP ZAP Spider mapeando la estructura                    | Burp Suite, OWASP ZAP, Scrapy    | Bajo-Medio: detectable si el *crawler* no imita tráfico legítimo |

El `port scanning` y el `service enumeration` con `nmap` son la puerta de entrada clásica al recon activo de un host — el detalle operativo de esas técnicas vive en [[02 - Escaneo de puertos y hosts|el escaneo de puertos con Nmap]].

## Reconocimiento pasivo

<mark style="background: #ADCCFFA6;">El reconocimiento pasivo reúne información sin tocar el objetivo, analizando únicamente fuentes públicas</mark>. Consultas a terceros (motores de búsqueda, bases de datos `WHOIS`, registros DNS públicos, archivos web) que no generan tráfico hacia la infraestructura del objetivo.

| **Técnica**                 | **Descripción**                                                | **Ejemplo**                                                           | **Herramientas**                                               | **Riesgo de detección**                          |
| ----------------------- | ---------------------------------------------------------- | ----------------------------------------------------------------- | ---------------------------------------------------------- | -------------------------------------------- |
| `Search Engine Queries` | Descubrir información indexada                             | Buscar `"[empresa] employees"` o *dorks* de archivos expuestos    | Google, DuckDuckGo, Bing, Shodan                           | Muy bajo: actividad normal de internet       |
| `WHOIS Lookups`         | Recuperar datos de registro de dominio                     | `whois` para obtener registrante, contactos y *name servers*      | `whois`, servicios web                                     | Muy bajo: consultas legítimas                |
| `DNS`                   | Analizar registros DNS (subdominios, servidores de correo) | `dig` para enumerar registros de un dominio                       | `dig`, `nslookup`, `host`, `dnsenum`, `fierce`, `dnsrecon` | Muy bajo: tráfico esencial de internet       |
| `Web Archive Analysis`  | Examinar instantáneas históricas del sitio                 | Wayback Machine para ver versiones antiguas y rutas desaparecidas | Wayback Machine                                            | Muy bajo: actividad normal                   |
| `Social Media Analysis` | Recopilar datos de RRSS                                    | LinkedIn para roles y objetivos de ingeniería social              | LinkedIn, Twitter, herramientas OSINT                      | Muy bajo: perfiles públicos                  |
| `Code Repositories`     | Buscar secretos en repos públicos                          | GitHub en busca de credenciales o lógica filtrada                 | GitHub, GitLab                                             | Muy bajo: repos pensados para acceso público |

<mark style="background: #FFB8EBA6;">El recon pasivo es más sigiloso, pero produce información menos completa</mark>: se limita a lo que ya es público. El activo rellena los huecos a cambio de exponerte.

# El matiz: la frontera se difumina

En la práctica la separación activo/pasivo no es una pared, sino un gradiente. Consultar `crt.sh` por los certificados de un dominio es **pasivo** (preguntas a un tercero), pero **resolver** después esos subdominios y lanzarles peticiones HTTP ya es **activo**. El flujo real encadena ambos: <mark style="background: #ADCCFFA6;">empiezas pasivo para construir el inventario sin hacer ruido y escalas a activo solo cuando necesitas confirmar o profundizar</mark>.

> [!warning]+ Alcance y autorización
> El recon pasivo no toca el objetivo; el activo sí. En un engagement con alcance cerrado, lanzar un `port scan`, `subdomain bruteforcing` o `vulnerability scanning` contra un host **fuera de alcance** puede violar las reglas del contrato o la política del programa de bug bounty. Antes de pasar a técnicas activas, confirma que el activo está dentro del *scope*. La fase pasiva, en cambio, suele poder ejecutarse incluso sobre infraestructura de terceros sin tocar al cliente.

> [!info]+ Recon continuo en bug bounty
> En programas grandes la superficie de ataque cambia a diario: nuevos subdominios, despliegues, *staging* expuesto. Los <mark style="background: #FF5582A6;">cazadores serios automatizan el recon</mark> (`amass`, `subfinder`, `httpx`, `nuclei`) y lo <mark style="background: #FFB86CA6;">ejecutan en bucle para detectar activos nuevos en cuanto aparecen</mark> —a menudo el bug está en el subdominio que se desplegó ayer y nadie revisó—. La automatización se trata en [[14 - Automatización del recon]].

# El embudo del recon — el modelo mental

Lo que vuelve esta fase **confusa** no es la dificultad de cada técnica, sino la falta de un **orden mental**: son muchas herramientas y casos de uso, y ante una web real cuesta saber por dónde empezar. El antídoto es ver el recon como un **embudo** que va de lo ancho y barato (preguntar a terceros) a lo estrecho y caro (tocar el objetivo), donde <mark style="background: #FFB8EBA6;">la salida de cada etapa es la entrada de la siguiente</mark>:

| **#** | **Etapa**                          | **Qué produce**                                           | **Dónde**                                                                                                                                                                                       |
| ----- | ---------------------------------- | --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0     | *Scope y semilla*                  | el conjunto de dominios/IPs que SÍ puedes tocar           | [[33 - Scope, programa y gestión de datos de recon\|scope]]                                                                                                                                     |
| 1     | *Inteligencia de dominio*          | quién, dónde y sobre qué infraestructura vive el objetivo | [[01 - WHOIS\|WHOIS/RDAP]] · [[02 - DNS - fundamentos\|DNS]] ([[03 - Enumeración DNS con dig\|dig]], [[04 - Transferencias de zona DNS\|AXFR]])                                                 |
| 2     | *Expansión de superficie*          | la lista completa de hosts                                | [[05 - Enumeración de subdominios\|subs]] · [[07 - Certificate Transparency logs\|CT]] · [[08 - Virtual Hosts\|vhosts]] · [[25 - Cloud asset recon\|cloud]]                                     |
| 3     | *Resolución y sondeo*              | de esa lista, qué resuelve y qué sirve HTTP de verdad     | `dnsx` → `httpx` (en [[06 - Fuerza bruta de subdominios\|06]])                                                                                                                                  |
| 4     | *Caracterización*                  | qué tecnología corre en cada host vivo                    | [[09 - Fingerprinting web\|fingerprint]] · [[10 - Crawling web\|crawling]]/[[11 - Spidering con Scrapy\|spidering]] · [[29 - Recon de JavaScript\|JS]] · [[32 - Recon visual a escala\|visual]] |
| 5     | *Descubrimiento forzado (fuzzing)* | rutas, parámetros, vhosts y endpoints que nadie enlaza    | [[15 - Introducción al web fuzzing\|fuzzing]] · [[30 - Wordlists a medida\|wordlists]] · [[31 - Bypass de 403 y 401\|40x]]                                                                      |
| 6     | *Escaneo dirigido*                 | de todo lo anterior, qué tiene vulnerabilidades conocidas | [[26 - Escaneo dirigido con nuclei\|nuclei]]                                                                                                                                                    |
| 7     | *Validación*                       | separar el hallazgo real del ruido antes de reportar      | [[22 - Validación de hallazgos\|validación]]                                                                                                                                                    |

Dos ejes **cruzan** todo el embudo en vez de ocupar una etapa: la **evasión** cuando hay WAF/CDN/rate-limit ([[27 - Evasión en recon y fuzzing|volumen y huella]] y [[28 - Origen real tras WAF, CDN y balanceadores|origen real]]) y el **recon continuo**, porque la superficie cambia a diario y el bug suele estar en lo que se desplegó ayer ([[14 - Automatización del recon|automatización]] y [[33 - Scope, programa y gestión de datos de recon|diffing]]). Las fuentes externas de apoyo —[[12 - Search Engine Discovery|buscadores/dorking]] y [[13 - Web Archives|archivos históricos]]— alimentan sobre todo las etapas 2, 4 y 5.

Las notas de este sub-tema siguen ese orden, de lo más pasivo a lo más activo, y rematan con el [[34 - Playbook y árbol de decisión del recon web|playbook]], que lo encadena todo en un árbol de decisión, y con la [[35 - Telemetría del recon - qué ve el defensor|telemetría que deja el recon]], que es el mismo recorrido visto desde el log del defensor. La primera parada es el protocolo `WHOIS`: la vía más rápida para saber quién está detrás de un dominio y qué infraestructura lo sostiene.
