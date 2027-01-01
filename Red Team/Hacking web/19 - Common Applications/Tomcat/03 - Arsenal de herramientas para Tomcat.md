---
tags:
  - Web/Red-Team
  - Tomcat
  - Pentesting/Enumeracion
  - Tipo/Arsenal
Descripción: "Las herramientas de cada fase con su invocación real y su límite: nmap NSE, nuclei, msf, y qué hacer cuando ninguna encaja"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Detección y evasión en Tomcat]]"
Nota siguiente: "[[00 - Descubrimiento y enumeración de Jenkins]]"
Area: "[[Common Applications.base|Common Applications]]"
---

El error habitual con Tomcat es lanzar el escáner y leer el informe. <mark style="background: #ADCCFFA6;">Cada herramienta de esta lista responde a **una** pregunta</mark>, y conviene saber cuál antes de ejecutarla, porque las respuestas se encadenan: la versión condiciona el CVE, el código HTTP condiciona si la fuerza bruta tiene sentido, y el estado del 8009 condiciona la mitad del arsenal.

# Fase 1: ¿qué hay y en qué versión?

```shell-session
$ nmap -p 8005,8009,8080,8443,1099 -sV --script=ajp-methods,http-title 10.129.201.0/24
$ nmap -p 8080 --script=http-enum,http-headers 10.129.201.58
```

| Script NSE | Qué responde |
| - | - |
| `-sV` | La versión del conector y, a veces, la de Tomcat |
| `ajp-methods` | <mark style="background: #FFB8EBA6;">Si el 8009 responde AJP13 y qué métodos admite</mark> |
| `http-title` | Distingue la aplicación real de la página de bienvenida por defecto |
| `http-enum` | Rutas conocidas, `/manager` incluido |

**Su límite**: `-sV` a menudo devuelve solo `Apache Tomcat (Servlet 4.0)` sin número de versión. Para la versión exacta hay que ir a la página de error o a `/docs/` ([[00 - Descubrimiento y enumeración de Tomcat|enumeración]]), y eso es un `curl`, no un escáner.

# Fase 2: ¿hay un CVE que aplique?

```shell-session
$ nuclei -u http://10.129.201.58:8080 -tags tomcat -severity high,critical
$ nuclei -u http://10.129.201.58:8080 -id tomcat-detect,tomcat-manager-pathnormalization -v
$ nuclei -l tomcats.txt -tags tomcat -rl 20 -host-backoff -sresp -srd ./ev
```

Por qué estas opciones y no otras:

- `-tags tomcat` acota a las plantillas del producto; sin ello, ejecutas miles de plantillas irrelevantes contra un solo host.
- `-sresp -srd` guarda las respuestas: es **la evidencia** del hallazgo. Sin ella no puedes defender un hallazgo que luego no se reproduce.
- `-rl 20 -host-backoff` para un barrido de varias instancias: el defecto de 150 r/s tumba servicios internos.

> [!warning]+
> <mark style="background: #FF5582A6;">Una plantilla de nuclei que acierta por versión no es una vulnerabilidad confirmada</mark>. Es el caso de [[01 - Ataques a Tomcat|CVE-2025-24813]]: la plantilla puede marcarlo por coincidencia de versión, y la explotación requiere cuatro condiciones que están desactivadas por defecto. Lo que se reporta es la condición verificada, no la coincidencia.
>
> El detalle de cómo escribir una plantilla propia para una comprobación concreta —con control contra la línea base, que es lo que elimina estos falsos positivos— está en [[01 - Escribir plantillas de nuclei]].

# Fase 3: el manager

```shell-session
# ¿401 o 403? Decide si la fuerza bruta tiene algún sentido
$ curl -sI http://10.129.201.58:8180/manager/html | head -1

# ¿Qué métodos admite el DefaultServlet? Condición 1 de CVE-2025-24813
$ curl -sX OPTIONS http://10.129.201.58:8080/ -i | grep -i '^allow'
```

| Herramienta | Pregunta que responde | Límite |
| - | - | - |
| `curl -sI` | ¿Existe el manager y qué devuelve? | — |
| `auxiliary/scanner/http/tomcat_mgr_login` | ¿Hay credenciales por defecto? | Solo las de su lista |
| `hydra http-get /manager/html` | Igual, con tu lista | Hay que acertar el puerto y el vhost |
| `nmap --script http-brute` | Igual, dentro del escaneo | El más lento de los tres |

<mark style="background: #8000E1A6;">Las tres hacen lo mismo; la que importa es la lista</mark>. `tomcat_mgr_default_userpass.txt` de Metasploit y `tomcat-betterdefaultpasslist.txt` de SecLists son listas **dirigidas** —los pares que aparecen en tutoriales, imágenes Docker y documentación oficial—, no diccionarios genéricos. Un diccionario de un millón de contraseñas contra Basic auth es ruido garantizado y resultado improbable.

# Fase 4: AJP

```shell-session
$ nmap -p 8009 --script=ajp-methods,ajp-headers 10.129.201.58
$ nuclei -u http://10.129.201.58:8080 -id CVE-2020-1938
```

Para hablar AJP directamente está [`ajpy`](https://github.com/hypn0s/AJPy), que implementa el protocolo en Python y permite construir peticiones a mano. <mark style="background: #FFB8EBA6;">Su valor real no es el exploit empaquetado sino poder **ver el protocolo**</mark>: AJP transporta atributos de petición (`REMOTE_ADDR`, `REMOTE_USER`, `AUTH_TYPE`) que el contenedor da por validados, y entender eso es entender por qué un AJP expuesto es grave más allá de un CVE concreto.

# Fase 5: lo que sigue tras el acceso

| Herramienta | Para qué |
| - | - |
| `jdb` / un IDE por JDWP | Si hay un puerto de depuración: ver y alterar la JVM ([[03 - Live-debugging de aplicaciones Java\|live-debugging]]) |
| `cfr` / `vineflower` / `jadx` | Decompilar los `.war` y `.jar` de `webapps/` y `lib/` ([[01 - Decompilación de archivos Java\|decompilación]]) |
| `syft` + `grype` | SBOM y CVEs de las dependencias encontradas en `WEB-INF/lib/` |
| `semgrep` | SAST sobre el código decompilado ([[02 - Búsqueda de strings en el código\|búsqueda de sinks]]) |

> [!important]+
> Este bloque es el que casi nadie usa y el que más rinde. <mark style="background: #FFB86CA6;">Un acceso a Tomcat no es el final: es el comienzo de un análisis de caja blanca</mark> de las aplicaciones que aloja. En `webapps/` están los `.war` de la organización, con sus credenciales de base de datos en `application.properties`, sus dependencias vulnerables en `WEB-INF/lib/` y su código completo a un decompilador de distancia.
>
> En términos de informe, eso suele valer más que el propio RCE sobre Tomcat: pasar de "ejecuté código en el servidor" a "aquí están las credenciales de la base de datos de producción y tres dependencias con RCE pública" es la diferencia entre un hallazgo y una cadena de impacto.

# Qué no hay en la lista, y por qué

> [!info]+
> **Scripts de exploit sueltos de GitHub.** Para cada CVE de Tomcat hay veinte repositorios con un `exploit.py`. La mayoría no funcionan, varios están ofuscados y alguno hace algo distinto de lo que dice. Si necesitas uno, **léelo entero antes de ejecutarlo** — la misma regla que aplica a [[00 - Introducción a nuclei y el modelo de plantillas|las plantillas de nuclei sin firmar]], y por el mismo motivo: es código arbitrario que vas a correr en tu máquina, a menudo con tu VPN de cliente levantada.
>
> **Escáneres de vulnerabilidades generalistas** como fuente de verdad. Sirven para inventariar versiones a escala; sus hallazgos de Tomcat hay que verificarlos uno por uno, por lo mismo del aviso de la fase 2.

Siguiente aplicación: el servidor de CI/CD que corre sobre contenedores de servlets, [[00 - Descubrimiento y enumeración de Jenkins|Jenkins]].

> [!info]+ Fuentes
> - [Nmap NSE — `ajp-methods`](https://nmap.org/nsedoc/scripts/ajp-methods.html), [`ajp-headers`](https://nmap.org/nsedoc/scripts/ajp-headers.html), [`http-enum`](https://nmap.org/nsedoc/scripts/http-enum.html).
> - [nuclei](https://github.com/projectdiscovery/nuclei) `v3.11.1` (opciones `-tags`, `-sresp`, `-host-backoff` verificadas en `cmd/nuclei/main.go`) y [nuclei-templates](https://github.com/projectdiscovery/nuclei-templates).
> - [Metasploit — `tomcat_mgr_login`](https://docs.metasploit.com/docs/modules.html) · [SecLists — Default Credentials](https://github.com/danielmiessler/SecLists/tree/master/Passwords/Default-Credentials) · [AJPy](https://github.com/hypn0s/AJPy).
> - [Apache Tomcat — Security Considerations](https://tomcat.apache.org/tomcat-9.0-doc/security-howto.html).
> - Consultado 2026-12-14.
