---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Recon
Descripción: "El escáner de puertos que encaja en el pipeline: SYN, connect o UDP, detección nativa de versiones, exclusión de CDN y modo pasivo"
Fecha de actualización: 2026-12-22
Nota previa: "[[03 - asnmap y cdncheck - superficie por ASN y detección de CDN]]"
Nota siguiente: "[[05 - httpx - sondeo y fingerprinting HTTP a escala]]"
Area: "[[ProjectDiscovery.base|ProjectDiscovery]]"
---

`naabu` no es el escáner de puertos más rápido — no compite con [[00 - Introducción a masscan y el escaneo stateless|masscan]] en volumen. <mark style="background: #ADCCFFA6;">Su valor es encajar en el pipeline</mark>: acepta lo que escupe `dnsx`, entiende ASN y CIDR, sabe qué IPs son de CDN, y entrega a `httpx` o a Nmap sin pegamento por el medio.

La descripción clásica de «naabu descubre puertos y Nmap los identifica» se ha quedado corta: desde que incorporó el motor de `nmap-service-probes` hace **también identificación de versiones y sondeo UDP con payload por protocolo**, en paralelo al escaneo y dentro del mismo binario. Sigue sin tener NSE ni la precisión de estado de Nmap, pero el reparto de trabajo ya no es el de antes.

```shell-session
$ naabu -host objetivo.com
$ naabu -list hosts.txt -top-ports 1000 -silent
$ echo AS14421 | naabu -p 80,443 -silent
$ echo objetivo.com | naabu -silent | httpx -silent
```

# SYN, connect o UDP: elige a conciencia

```shell-session
$ sudo naabu -host objetivo.com -s syn        # SYN, requiere root
$ naabu -host objetivo.com -s connect         # connect, sin privilegios
$ sudo naabu -host objetivo.com -p u:53,u:161 # UDP: los puertos llevan prefijo u:
```

<mark style="background: #FFB8EBA6;">El tipo de escaneo por defecto es **CONNECT**</mark>, y la documentación recomienda a la vez ejecutar como `root` *«para mejores resultados»* — que es lo que activa SYN. La diferencia importa y no es cosmética:

| | `-s syn` | `-s connect` |
| --- | --- | --- |
| Privilegios | `root` | Ninguno |
| Handshake | A medias | **Completo** |
| Huella en logs de aplicación | Poca | <mark style="background: #FF5582A6;">Una línea por puerto abierto</mark> |
| Funciona a través de SOCKS (`-proxy`) | No | **Sí** |

Es el mismo reparto que en [[02 - Precisión, evasión y detección|RustScan]]: connect es cómodo y ruidoso, SYN es más discreto y necesita privilegios. Si te importa el sigilo, `sudo naabu -s syn`. Si vas a pivotar por un túnel, `-s connect -proxy`.

## El conjunto de puertos por defecto no es el que crees

Sin `-p` ni `-top-ports`, naabu escanea el **Top 100 de Nmap** — ni los 1.000 que mira `nmap` por defecto, ni los 65.535. Es un default deliberadamente pequeño para encadenar deprisa, y la causa habitual de «naabu no encontró el 8443». Las listas integradas se piden con `-top-ports 100|1000|full`; para un servicio en un puerto atípico, pásalo explícito.

# UDP: el escaneo que casi nadie hace bien

El problema estructural del UDP es que <mark style="background: #ADCCFFA6;">un servicio UDP sano normalmente **no contesta** a un datagrama vacío</mark>: no hay handshake que completar, así que el silencio no distingue «abierto y callado» de «filtrado». Un barrido UDP a ciegas se pierde casi todo.

naabu lo resuelve como Nmap, reutilizando su base de datos:

```shell-session
$ sudo naabu -host objetivo.com -p u:53,u:123,u:161 -uP -silent
$ sudo naabu -host objetivo.com -p u:1604 -cp 'payload propietario'
```

- **`-uP`, `-udp-probes`** — por cada puerto UDP elige del fichero `nmap-service-probes` el *payload* específico de ese protocolo (consulta DNS para el 53, petición NTP para el 123, `GetRequest` SNMPv1 para el 161…), de modo que un servicio real tenga algo a lo que responder. Es **opt-in**: desactivado, el escaneo UDP mantiene el comportamiento histórico de datagrama de longitud cero.
- La sonda elegida es la de **mayor prioridad (menor rareza)** registrada para ese puerto; si no hay ninguna, cae al datagrama vacío. Es la misma noción de *rarity* que gobierna `-sV` en [[03 - Enumeración de servicios y versiones|Nmap]].
- **`-cp`, `-connect-payload`** — tu propio *payload*, y **gana** sobre la sonda automática de ese puerto. Es la vía para protocolos propietarios.

> [!warning]+ `-uP` se desactiva solo y en silencio
> El fichero de sondas se **autolocaliza desde una instalación local de Nmap**. Si no encuentra ninguna base de datos, naabu <mark style="background: #FF5582A6;">registra un aviso y deshabilita `-uP` sin abortar</mark>: el escaneo sigue, pero vuelve al datagrama vacío y tus resultados UDP valen mucho menos de lo que crees. En una máquina de recon sin Nmap instalado —un VPS pelado, un contenedor— pasa siempre. Apunta `-sV-probes` al fichero a mano, o instala Nmap.

# Detección de versiones nativa

Esto es lo que más ha cambiado en naabu y lo que invalida las comparativas viejas:

```shell-session
$ naabu -host scanme.sh -sV -silent
$ naabu -l hosts.txt -sV -sV-fast -sV-workers 10 -json -o servicios.jsonl
```

| Flag | Por defecto | Qué hace |
| --- | --- | --- |
| `-sD`, `-service-discovery` | — | Nombra el servicio **por número de puerto**. Barato y tonto: es `nmap-services`, no una sonda. |
| `-sV`, `-service-version` | — | Detección real contra `nmap-service-probes`, **en paralelo** al escaneo de puertos. |
| `-sV-fast` | — | Solo las sondas sugeridas por el puerto; se salta las de reserva. Más rápido, más falsos negativos. |
| `-sV-timeout` | **5 s** | Tope por sonda. |
| `-sV-workers` | **25** | Concurrencia del motor de versiones. |
| `-sV-probes` | autodetectado | Ruta al fichero de sondas. |

<mark style="background: #8000E1A6;">La diferencia entre `-sD` y `-sV` es la que hay entre adivinar y comprobar</mark>: `-sD` dice «el 3389 es RDP» porque lo dice el fichero de servicios, aunque allí haya un SSH movido de puerto; `-sV` lo pregunta. En un informe solo lo segundo es afirmable, y es justo el matiz que separa un hallazgo de una suposición ([[03 - Enumeración de servicios y versiones]]).

> [!important]+ Esto no jubila a `nmap -sCV`
> `-sV` de naabu usa la misma base de sondas, pero no trae NSE, ni detección de SO, ni `--version-intensity`, ni distingue `closed` de `filtered`. Lo que gana es **no salir del pipeline**: servicio y versión en el mismo JSONL que alimenta a `httpx` o `nuclei`, sin una segunda pasada. El patrón sigue siendo naabu para barrer y decidir, Nmap para lo que vaya a ir al informe.

# Lo que lo hace distinto

## Modo pasivo

```shell-session
$ naabu -host objetivo.com -passive -silent
```

`-passive` obtiene los puertos abiertos de la **API de Shodan InternetDB** en vez de escanear. Cero paquetes al objetivo. Es la misma fuente que usa [[00 - Smap - escaneo pasivo con datos de Shodan|Smap]], integrada en el pipeline: útil para llegar al escaneo activo sabiendo ya dónde mirar, o para una primera foto cuando aún no tienes autorización para tocar nada.

## Exclusión de CDN

```shell-session
$ naabu -l hosts.txt -exclude-cdn -silent
$ naabu -l hosts.txt -display-cdn -silent
```

`-ec/-exclude-cdn` limita a **80 y 443** el escaneo de IPs identificadas como CDN/WAF (Cloudflare, Akamai, Incapsula, Sucuri). Es la salvaguarda de scope de [[03 - asnmap y cdncheck - superficie por ASN y detección de CDN]] aplicada en el sitio correcto.

## Descubrimiento de hosts al estilo Nmap

Una batería completa de sondas, poco conocida:

| Flag | Sonda |
| --- | --- |
| `-sn`, `-host-discovery` | Solo descubrimiento, sin escanear puertos |
| `-ps`, `-probe-tcp-syn` | TCP SYN ping |
| `-pa`, `-probe-tcp-ack` | TCP ACK ping |
| `-pe`, `-probe-icmp-echo` | ICMP echo |
| `-pp`, `-probe-icmp-timestamp` | ICMP timestamp |
| `-pm`, `-probe-icmp-address-mask` | ICMP address mask |
| `-arp`, `-arp-ping` | ARP ping (red local) |
| `-nd`, `-nd-ping` | Neighbor Discovery (IPv6) |
| `-rev-ptr` | Resolución PTR inversa |

<mark style="background: #8000E1A6;">El **ACK ping** y el **ICMP timestamp** son los que sobreviven donde el ICMP echo está bloqueado</mark>, que es prácticamente siempre en perímetro corporativo. Mismo razonamiento que en [[01 - Host Discovery|el host discovery de Nmap]].

## `-smart-scan`

```shell-session
$ naabu -l hosts.txt -ss -pt 30 -silent
```

Escaneo predictivo: correlaciona puertos que suelen aparecer juntos y prioriza. `-pt/-prediction-threshold` fija la confianza mínima (0-100, por defecto **20**). Ahorra tiempo en rangos grandes a cambio de poder saltarse un puerto atípico — <mark style="background: #FFB8EBA6;">no lo uses en la pasada final que va al informe</mark>.

# Ritmo y precisión

| Flag | Por defecto |
| --- | --- |
| `-rate` | **1000** paquetes/s |
| `-c` | **25** workers |
| `-retries` | **3** |
| `-timeout` | **1000** ms |
| `-warm-up-time` | **2** s entre fases |
| `-port-threshold`, `-pts` | — (salta el host si supera N puertos abiertos) |

> [!warning]+ 1.000 pps por defecto es mucho para bug bounty
> Es un valor pensado para ir rápido, no para pasar desapercibido ni para respetar las reglas de un programa. <mark style="background: #FF5582A6;">Muchos programas de bug bounty limitan explícitamente el volumen de peticiones</mark> y un `-p -` a 1.000 pps contra su infraestructura es exactamente lo que prohíben ([[01 - Reglas, legalidad y conducta]]). Baja `-rate` y `-c` conscientemente.

`-port-threshold` es la defensa contra los honeypots y los dispositivos que responden a todo: si un host devuelve más de N puertos abiertos, lo descarta en vez de inundarte de falsos positivos.

# Salidas y relevo

```shell-session
$ naabu -l hosts.txt -json -o puertos.jsonl -silent
$ naabu -l hosts.txt -csv -o puertos.csv -silent
$ naabu -host objetivo.com -nmap-cli 'nmap -sV -oX nmap-output' -silent
$ naabu -l hosts.txt -silent | httpx -silent -sc -title -tech-detect
```

`-nmap-cli` invoca a Nmap sobre los puertos encontrados — el patrón de dos fases de siempre ([[03 - Salidas y pipeline hacia Nmap]]), con Nmap instalado aparte. Sigue siendo la opción correcta cuando quieres NSE o detección de SO; para solo servicio y versión, `-sV` te ahorra el salto.

## Flags que evitan sorpresas

- **`-sa`, `-scan-all-ips`** — un nombre puede resolver a varias IPs; por defecto solo se escanea una. Con balanceadores y multi-región, `-sa` es la diferencia entre ver la superficie entera y ver un trozo.
- **`-iv`, `-ip-version`** — por defecto **ambas**. En redes dual-stack conviene mirar IPv6 explícitamente: <mark style="background: #FFB86CA6;">el firewall IPv6 suele estar bastante más flojo que el IPv4</mark>.
- **`-resume`** — retoma un escaneo interrumpido.
- **`-stream`** — emite según encuentra, pero **desactiva** `resume`, la integración con Nmap, la verificación y los reintentos. Úsalo solo cuando la latencia importe más que la exactitud.
- **`-verify`** — reverifica por TCP los puertos encontrados. Cuesta tiempo y quita falsos positivos: es lo que quieres antes de escribir un informe.

> [!success]+ Invocación de referencia
> ```shell-session
> $ sudo naabu -l hosts_en_scope.txt -s syn -top-ports 1000 \
>     -exclude-cdn -sa -rate 300 -c 25 -retries 3 -verify \
>     -json -o puertos.jsonl -silent
> ```
> SYN, ritmo contenido, CDN acotada, todas las IPs de cada nombre y verificación final.

> [!info]+ Fuente
> [README de naabu](https://github.com/projectdiscovery/naabu), re-verificado el **2026-12-22** contra `main` (v2.8.0, 2026-12-02) — defaults verbatim: `-scan-type, -s string   type of port scan (SYN/CONNECT) (default "c")`, `-rate 1000`, `-c 25`, `-retries 3`, `-timeout 1000`, `-pt 20`, `-ip-version` por defecto `["4","6"]`, `-sV-timeout 5s`, `-sV-workers 25`. Sección *UDP Service Probes* para `-uP`/`-cp` y su degradación silenciosa; *CDN/WAF Exclusion* para `-exclude-cdn`; `-passive` sobre Shodan InternetDB.
