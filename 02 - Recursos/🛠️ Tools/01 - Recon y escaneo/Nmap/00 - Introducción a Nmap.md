---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
  - Tipo/Introduccion
Descripción: "Qué es Nmap, dónde vive realmente su inteligencia (los ficheros de datos que puedes auditar) y el recorrido de las siete notas de la carpeta"
Fecha de actualización: 2026-12-22
Nota previa:
Nota siguiente: "[[01 - Host Discovery]]"
Area: "[[Nmap.base|Nmap]]"
---
<mark style="background: #ADCCFFA6;">`Nmap` (Network Mapper) es un escáner de red y herramienta de auditoría de seguridad open-source</mark>, escrito en C, C++, Python y Lua. Envía paquetes crudos (*raw packets*) para averiguar qué hosts están vivos, qué puertos y servicios exponen, qué versión corre cada uno y —cuando puede— qué sistema operativo. Es el estándar de facto de la fase de enumeración de infraestructura y el punto de partida de casi cualquier pentest de red.

> [!info]+ Origen y versión
> Creado por Gordon Lyon (*Fyodor*) y presentado en **Phrack #51 (1997)**. A fecha de esta nota la última estable es **`7.993`** (2026-10-23); la rama **7.99x** (desde `7.99`, marzo 2026) es la que dejó atrás la generación **7.80** (2019) de la que parte buena parte del material clásico de Nmap. Lo que de verdad cambió desde entonces: resolución **DNS directa en paralelo** (7.96), base de *fingerprints* casi duplicada (7.95), **TLS post-cuántico** y bindings de `libssh2` (7.98) y **límites de tiempo/memoria en los scripts NSE** (7.992, que ya son **620**). El paquete de los repos del sistema suele ir **atrasado**; en un engagement, usa la build de `nmap.org` o una distro de seguridad al día. Referencia canónica: el libro *Nmap Network Scanning* del propio Lyon (parte libre en [nmap.org/book](https://nmap.org/book/)); el detalle por versión, en [nmap.org/changelog](https://nmap.org/changelog.html).

# Enumeración: el porqué antes que el cómo

<mark style="background: #FFB8EBA6;">La enumeración es la fase más crítica del pentest</mark>, y no consiste en "lanzar todas las herramientas". Un escáner solo sirve si sabemos interpretar lo que devuelve y, sobre todo, interactuar manualmente con cada servicio. El ejemplo clásico: la mayoría de escáneres usan un *timeout* corto; si un servicio tarda en responder, lo marcan `closed`, `filtered` o `unknown` — y un puerto etiquetado como cerrado que en realidad estaba vivo puede ocultarnos <mark style="background: #FF5582A6;">el único vector de entrada</mark>. Por eso el enumerado manual complementa, nunca sustituye, al automatizado.

La **metodología** completa de enumeración (principios, orden, qué mirar en cada servicio) vive en [[00 - Principios y metodología de enumeración|Footprinting]]; esta nota y el resto de la carpeta se centran en Nmap como **motor** de esa fase.

# Casos de uso

Administradores y equipos de seguridad lo usan para auditar redes, simular pentests, comprobar reglas de firewall/[[IDS-IPS|IDS]], mapear la topología, identificar puertos abiertos y como base de un *vulnerability assessment* (ver [[01 - Evaluación de vulnerabilidades|Evaluación de vulnerabilidades]]). En un test de intrusión es la primera pieza tras el descubrimiento de rango.

# Arquitectura: las cinco capacidades

Nmap se organiza en cinco técnicas que son, además, el **orden lógico** de trabajo. Cada una tiene su nota:

1. [[01 - Host Discovery|Host discovery]] — qué máquinas están vivas.
2. [[02 - Escaneo de puertos y hosts|Port scanning]] — qué puertos abiertos exponen.
3. [[03 - Enumeración de servicios y versiones|Service & version detection]] — qué software corre y en qué versión.
4. **Detección de SO** (`-O`) — fingerprinting del sistema operativo (se cubre junto a la enumeración de versiones).
5. [[04 - Nmap Scripting Engine (NSE)|NSE]] — interacción scriptable con el servicio (vuln checks, brute, discovery…).

A eso se le suman las tres notas que no son una técnica sino el oficio alrededor: el [[05 - Rendimiento y timing|timing]], la [[06 - Guardar y explotar resultados|gestión de la salida]] y la [[07 - Evasión de firewalls, IDS e IPS|evasión]].

# Los ficheros de datos: dónde vive la inteligencia de Nmap

Nmap no lleva su conocimiento en el binario sino en **ficheros de texto plano** que puedes leer, auditar y modificar. Saber cuál manda en cada cosa es lo que permite explicar por qué un escaneo da lo que da:

| Fichero | Qué contiene | Qué decide |
| - | - | - |
| `nmap-services` | Puertos con nombre de servicio y su **open-frequency** | Qué entra en `--top-ports` y en `--port-ratio` (ver [[02 - Escaneo de puertos y hosts]]) |
| `nmap-service-probes` | Sondas, `match`, `softmatch`, `rarity`, `ports` | Todo el comportamiento de `-sV` (ver [[03 - Enumeración de servicios y versiones]]) |
| `nmap-os-db` | *Fingerprints* de pila TCP/IP | Los resultados de `-O` |
| `nmap-mac-prefixes` | OUI → fabricante | El fabricante que muestra en LAN y los nombres que acepta `--spoof-mac` |
| `nmap-protocols` | Números de protocolo IP con nombre | La salida de `-sO` y los protocolos de `-PO` |
| `nmap-rpc` | Programas RPC con su número | El `direct RPC scan` y la identificación de servicios RPC |
| `scripts/` + `script.db` | Los 620 `.nse` y su índice | Qué encuentra `--script` por nombre o categoría |

<mark style="background: #8000E1A6;">Son ficheros, no una base de datos opaca</mark>: un `grep` sobre `nmap-services` te dice al instante si un puerto está en el top-1000 y con qué frecuencia, y un vistazo a `nmap-service-probes` te enseña exactamente qué bytes va a enviar una sonda antes de enviarla. En un engagement con restricciones, esa capacidad de auditar el tráfico *antes* de generarlo vale más que cualquier flag.

```shell-session
$ grep -P "\t3389/tcp\t" /usr/share/nmap/nmap-services
ms-wbt-server	3389/tcp	0.083904	# Microsoft Remote Display Protocol (aka ms-term-serv, microsoft-rdp) | MS WBT Server

$ grep -P "\t22/tcp\t" /usr/share/nmap/nmap-services
ssh	22/tcp	0.182286	# Secure Shell Login
```

La cabecera del fichero declara los campos: «nombre de servicio, portnum/protocolo, **open-frequency**, comentarios opcionales». Ese `0.083904` del RDP frente al `0.182286` de SSH es lo que ordena el `--top-ports`: <mark style="background: #FFB8EBA6;">SSH apareció abierto más del doble de veces que RDP</mark> en el estudio con el que se generó el fichero. Y explica por qué puertos "obvios" de una red corporativa concreta pueden no entrar en el top-1000 global: la frecuencia es de Internet, no de tu cliente.

# El recorrido de esta carpeta

| Nota | Qué resuelve |
| - | - |
| [[01 - Host Discovery]] | Qué máquinas están vivas, y por qué un `/24` puede salir falsamente entero |
| [[02 - Escaneo de puertos y hosts]] | Los seis estados y qué significa de verdad cada respuesta |
| [[03 - Enumeración de servicios y versiones]] | Cómo funciona `-sV` por dentro, y `-O` |
| [[04 - Nmap Scripting Engine (NSE)]] | Interrogar la lógica del servicio, con expresiones de selección |
| [[05 - Rendimiento y timing]] | Las palancas del tiempo y por qué más rápido puede tardar más |
| [[06 - Guardar y explotar resultados]] | La salida como entrada, y el escaneo diferencial con `ndiff` |
| [[07 - Evasión de firewalls, IDS e IPS]] | Los flags de evasión nativos y qué esperar de ellos hoy |

Lo **tool-agnostic** —estados de puerto como concepto, descubrimiento sin escanear, IPv6, escala, detección— vive en [[00 - El problema del descubrimiento de red|Descubrimiento y escaneo de red]], y las alternativas a Nmap en [[12 - Arsenal de descubrimiento y escaneo]].

# Sintaxis

```shell-session
$ nmap <tipos de escaneo> <opciones> <objetivo>
```

<mark style="background: #FF5582A6;">La mayoría de técnicas (SYN, ACK, FIN, UDP…) construyen paquetes crudos y requieren `root`</mark> (`sudo`). Sin privilegios, Nmap cae automáticamente al *connect scan* (`-sT`), que completa el *three-way handshake* y es más lento y ruidoso.

## Técnicas de escaneo

Se listan todas con `nmap --help`. Las que de verdad se usan en un pentest:

| **Flag**          | **Técnica**           | **Uso típico**                                                       |
| ----------------- | --------------------- | -------------------------------------------------------------------- |
| `-sS`             | TCP SYN (*half-open*) | Por defecto con root. Rápido, algo más sigiloso.                     |
| `-sT`             | TCP connect           | Sin root, o cuando la pila lo exige. Ruidoso (deja logs).            |
| `-sU`             | UDP                   | Servicios UDP (DNS, SNMP, IKE…). Lento — combinar con `--top-ports`. |
| `-sA`             | TCP ACK               | Mapear reglas de firewall (distingue *filtered* de *unfiltered*).    |
| `-sN`/`-sF`/`-sX` | Null / FIN / Xmas     | Evasión de filtros simples y detección de pilas no estándar.         |
| `-sI`             | Idle (*zombie*)       | Escaneo con *IP* de un tercero -> atribución falsa.                  |
| `-sO`             | Protocolos IP         | Qué protocolos (TCP/UDP/ICMP/SCTP…) admite el host.                  |

# El escaneo por defecto: TCP SYN (`-sS`)

Con privilegios, `-sS` es el escaneo por defecto. Envía un paquete con el flag `SYN` y **nunca completa** el *three-way handshake* (por eso se llama *half-open*), lo que evita establecer una conexión *TCP* completa y permite <mark style="background: #FFB86CA6;">escanear miles de puertos por segundo</mark>. La lectura del estado del puerto se hace por la respuesta:

```mermaid
sequenceDiagram
    participant A as Atacante (Nmap -sS)
    participant T as Objetivo
    Note over A,T: Puerto ABIERTO
    A->>T: SYN
    T->>A: SYN/ACK
    A->>T: RST (corta antes de completar)
    Note over A,T: Puerto CERRADO
    A->>T: SYN
    T->>A: RST/ACK
    Note over A,T: Puerto FILTRADO
    A-xT: SYN
    T--xA: sin respuesta / ICMP unreachable
```

- **`SYN/ACK`** de vuelta → puerto `open`.
- **`RST`** → puerto `closed`.
- **Sin respuesta** (o `ICMP unreachable` tipo 3) → puerto `filtered`: un firewall descarta o ignora el paquete.

```shell-session
$ sudo nmap -sS localhost

Starting Nmap 7.993 ( https://nmap.org )
Nmap scan report for localhost (127.0.0.1)
Host is up (0.000010s latency).
Not shown: 996 closed ports
PORT     STATE SERVICE
22/tcp   open  ssh
80/tcp   open  http
5432/tcp open  postgresql
5901/tcp open  vnc-1

Nmap done: 1 IP address (1 host up) scanned in 0.18 seconds
```

Cada línea es `puerto/protocolo`, `estado` y `servicio`. La distinción entre `open`, `closed` y `filtered` es la base de todo lo demás y se detalla en [[02 - Escaneo de puertos y hosts]].

> [!warning]+ Sigiloso ≠ indetectable
> El SYN scan se llamaba "*stealth scan*" cuando los IDS solo miraban conexiones completas. <mark style="background: #FF5582A6;">En 2026 eso ya no es cierto</mark>: <mark style="background: #ADCCFFA6;">cualquier IDS/IPS moderno (Suricata, Zeek, Snort) detecta el patrón de medio-open contra muchos puertos como portscan trivial</mark>. La evasión real se trabaja en [[07 - Evasión de firewalls, IDS e IPS]] y [[11 - Detección y evasión del escaneo]].

# Nmap en el flujo profesional actual

Nmap prima **profundidad y fiabilidad**, no velocidad bruta. El patrón habitual en pentest/bug bounty moderno es de **dos fases**: primero un barrido ultrarrápido de puertos con `masscan` o `RustScan` sobre todo el rango, y luego Nmap dirigido (`-sCV`) solo a los puertos vivos para enumerar servicio, versión y NSE. Ese arsenal complementario se detalla en [[12 - Arsenal de descubrimiento y escaneo]].

> [!important]+ Autorización
> Escanear infraestructura sin permiso escrito es ilegal en la mayoría de jurisdicciones y viola las reglas de casi todo programa de bug bounty. Acota siempre el escaneo al *scope* autorizado; un `-p-` a un rango entero fuera de alcance es un incidente, no un hallazgo.

> [!info]+ El *qué* y el *porqué*, fuera de esta carpeta
> Estas notas cubren **cómo se usa Nmap**. La teoría tool-agnostic —por qué una sonda L2 es más fiable que una L3, qué significa de verdad cada estado de puerto, cómo funciona el motor de fingerprinting, qué escaneos explotan ambigüedades de la RFC de TCP, cómo se descubre en IPv6 o detrás de un CDN— vive en el sub-tema [[00 - El problema del descubrimiento de red|Descubrimiento y escaneo de red]]. Si un comando de aquí no te cuadra, la explicación suele estar allí.

> [!info]+ Fuentes
> - Nmap — [nmap.org/book](https://nmap.org/book/) (referencia canónica) y [changelog](https://nmap.org/changelog.html) para versiones y cifras por release.
> - Los ficheros de datos y sus valores están verificados contra el repositorio del proyecto: [`nmap-services`](https://github.com/nmap/nmap/blob/master/nmap-services) —cabecera «Service name, portnum/protocol, open-frequency, optional comments» y las líneas de `3389/tcp` (`0.083904`) y `22/tcp` (`0.182286`)— y el [listado de la raíz del repositorio](https://github.com/nmap/nmap) para `nmap-os-db`, `nmap-mac-prefixes`, `nmap-protocols` y `nmap-rpc`. Consultado 2026-12-22.
