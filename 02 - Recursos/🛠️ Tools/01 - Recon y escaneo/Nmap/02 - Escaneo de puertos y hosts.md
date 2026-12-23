---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Los seis estados de puerto, por qué el mismo ICMP significa filtered en TCP y closed en UDP, y qué es de verdad el top 1000 de Nmap"
Fecha de actualización: 2026-12-22
Nota previa: "[[01 - Host Discovery]]"
Nota siguiente: "[[03 - Enumeración de servicios y versiones]]"
Area: "[[Nmap.base|Nmap]]"
---
Con los hosts vivos localizados ([[01 - Host Discovery]]), el siguiente paso es averiguar **qué puertos y servicios** exponen. Interpretar bien la salida exige entender cómo Nmap deduce el estado de cada puerto a partir de los paquetes de respuesta — repasa los fundamentos de TCP/IP en [[Introducción a los protocolos de red|Protocolos de red]] si el *three-way handshake* y los flags no te suenan de memoria.

# Los 6 estados de un puerto

Todo el resto del módulo se apoya en distinguir estos estados:

| **Estado**           | **Significado**                                                                                                |
| -------------------- | -------------------------------------------------------------------------------------------------------------- |
| `open`               | La conexión al puerto se estableció (TCP, datagrama UDP o asociación SCTP). Hay un servicio escuchando.        |
| `closed`             | El objetivo respondió con un `RST`. El puerto es alcanzable pero no hay servicio.                              |
| `filtered`           | Nmap no puede determinar si está abierto o cerrado: sin respuesta o con un error. **Casi siempre = firewall**. |
| `unfiltered`         | Solo en el *ACK scan* (`-sA`): el puerto es alcanzable pero no se sabe si abierto o cerrado.                   |
| `open`\|`filtered`   | **Sin respuesta**. Nmap no puede distinguir abierto de filtrado (típico en UDP y escaneos FIN/NULL/Xmas).      |
| `closed`\|`filtered` | Solo en el *idle scan* (`-sI`): **imposible saber** si cerrado o filtrado.                                     |

# Descubrir puertos TCP abiertos

Por defecto Nmap escanea los **top 1000** puertos TCP con SYN (`-sS`) — pero solo usa SYN si corres como `root` (los paquetes crudos requieren permisos de socket); si no, cae a *connect* (`-sT`). La selección de puertos se controla así:

```shell-session
$ nmap -p 22,25,80,445 <objetivo>     # puertos concretos
$ nmap -p 22-445 <objetivo>           # rango
$ nmap --top-ports=10 <objetivo>      # los N más frecuentes de la BD de Nmap
$ nmap -F <objetivo>                  # "fast": top 100
$ nmap -p- <objetivo>                 # los 65.535 puertos
```

## Leer un SYN scan a bajo nivel

Con `--packet-trace` (y desactivando ruido con `-Pn -n --disable-arp-ping`) se ve el intercambio real. Un puerto **cerrado** responde `RST/ACK`:

```shell-session
$ sudo nmap 10.129.2.28 -p 21 --packet-trace -Pn -n --disable-arp-ping

SENT (0.0429s) TCP 10.10.14.2:63090 > 10.129.2.28:21 S   ttl=56 ...
RCVD (0.0573s) TCP 10.129.2.28:21 > 10.10.14.2:63090 RA  ttl=64 ...

PORT   STATE  SERVICE
21/tcp closed ftp
```

- `SENT ... S` = enviamos un *SYN*
- `RCVD ... RA` = el objetivo responde con `RST+ACK` (`RA`): el `ACK` acusa recibo y el `RST` cierra la sesión → **puerto cerrado**. 
	- Un `SA` (`SYN/ACK`) en su lugar significaría **abierto**.

## Connect scan (`-sT`)

El connect scan completa el three-way handshake entero, así que es **el más preciso para determinar el estado exacto** — y <mark style="background: #FF5582A6;">el menos sigiloso</mark>: deja registro en los logs de casi cualquier servicio y lo detecta trivialmente cualquier IDS/IPS. Se usa cuando:

- No tienes `root` (es el único *TCP scan* sin privilegios).
- La <mark style="background: #FFB8EBA6;">precisión prima sobre el sigilo</mark>.
- Quieres ser "**educado**": al conectar como un cliente normal, es menos probable que desestabilices un servicio frágil que con escaneos más intrusivos.

```shell-session
$ sudo nmap 10.129.2.28 -p 443 -sT --reason -Pn -n

PORT    STATE SERVICE REASON
443/tcp open  https   syn-ack
```

Lo que deja atrás está documentado con precisión: con `-sT` «las máquinas objetivo tienen más probabilidad de registrar la conexión», y los servicios <mark style="background: #FFB86CA6;">«añadirán una nota a syslog, y a veces un mensaje de error críptico»</mark> cuando Nmap conecta y cierra sin enviar datos. Ese mensaje raro en los logs de una aplicación es, muchas veces, la primera señal que ve un administrador. El SYN scan evita eso porque «nunca completa conexiones TCP» — pero ojo con el matiz: la documentación lo llama «relativamente discreto y sigiloso» por eso, y **no** afirma que la aplicación no vaya a enterarse. Un IDS decente caza los dos.

# Puertos filtrados: *drop* vs *reject*

`filtered`<mark style="background: #FF5582A6;"> no es un callejón sin salida</mark>: el **cómo** filtra el firewall es información. Hay dos comportamientos:

- **Drop** (descarta en silencio): no llega respuesta. Nmap reintenta hasta `--max-retries` (10 por defecto) → el escaneo de ese puerto se **alarga** notablemente (~2 s vs ~0,05 s). <mark style="background: #FFB86CA6;">Silencio prolongado = paquetes descartados</mark>.
- **Reject** (rechaza activamente): el firewall responde con `ICMP type 3 code 3` (*port unreachable*).

```shell-session
$ sudo nmap 10.129.2.28 -p 445 --packet-trace -n --disable-arp-ping -Pn

SENT (0.0388s) TCP 10.10.14.2:52472 > 10.129.2.28:445 S ...
RCVD (0.0487s) ICMP 10.129.2.28 > 10.10.14.2 Port 445 unreachable (type=3/code=3)

445/tcp filtered microsoft-ds
```

> [!important]+ Un puerto rechazado por firewall es una pista, no un fin
> Si sabes que el host está vivo y un puerto vuelve `filtered` con *reject* (ICMP unreachable), <mark style="background: #FF5582A6;">hay un firewall protegiendo activamente ese puerto</mark> — casi siempre porque detrás hay algo que merece la pena. Anótalo para revisitarlo (evasión, otro vector, pivoting). El `--reason` **te confirma si fue** `no-response` (drop) o `port-unreach` (reject).

## La asimetría ICMP que parece una contradicción

Comparando las dos tablas de estados sale algo desconcertante: **el mismo mensaje ICMP significa cosas opuestas según el escaneo**. No es un error de la documentación, es deliberado:

| Respuesta | En SYN scan (`-sS`) | En UDP scan (`-sU`) |
| - | - | - |
| ICMP tipo 3, **código 3** (*port unreachable*) | `filtered` | **`closed`** |
| ICMP tipo 3, códigos **0, 1, 2, 9, 10, 13** | `filtered` | `filtered` |
| Sin respuesta tras reintentos | `filtered` | `open\|filtered` |

<mark style="background: #8000E1A6;">La razón es quién emite el ICMP</mark>. En UDP, el *port unreachable* lo genera **la pila del propio host** cuando nadie escucha en ese puerto: es la respuesta canónica de "aquí no hay nada", y por eso vale como `closed`. En TCP, un host que no escucha responde con `RST`, no con ICMP — así que <mark style="background: #FF5582A6;">si en un escaneo TCP te llega un ICMP *port unreachable*, no lo ha mandado el host: lo ha mandado un dispositivo intermedio</mark>. Eso es exactamente la definición de filtrado.

Vale la pena memorizar la lista completa de códigos que Nmap trata como filtrado en TCP —**0, 1, 2, 3, 9, 10 y 13**— porque el código te dice qué clase de dispositivo te está cortando: el `13` (*communication administratively prohibited*) es la firma de una ACL de router o de un `iptables -j REJECT --reject-with icmp-admin-prohibited`, mientras que el `3` suele venir de un firewall que imita a un host. El flag `--reason` te enseña cuál llegó sin tener que sacar `--packet-trace`.

> [!info]+ Un SYN pelado también significa abierto
> Lo normal es que un puerto abierto conteste `SYN/ACK`. Pero la documentación añade un caso que casi nadie conoce: <mark style="background: #FFB8EBA6;">«el puerto también se considera abierto si se recibe un paquete SYN (sin el flag ACK) en respuesta»</mark>. Es raro y responde a una *simultaneous open* o a un *split handshake* — comportamientos legítimos de TCP que algunas pilas y balanceadores exhiben. Si ves `SA` esperado y de pronto un `S` a secas, no es un fallo del escáner.

## El "top 1000" no son los puertos del 1 al 1000

Es la confusión más extendida sobre Nmap. `--top-ports <n>` «escanea los _n_ puertos de mayor ratio encontrados en el fichero `nmap-services`», y ese ratio es **frecuencia observada en Internet**, no número de puerto. Por eso el top-1000 incluye el `49152` o el `5900` y deja fuera puertos bajos que nadie usa.

```shell-session
$ nmap --top-ports 100 <objetivo>              # los 100 más frecuentes
$ nmap --port-ratio 0.01 <objetivo>            # todos los de ratio > 0,01
$ nmap -p1-1000 <objetivo>                     # los puertos 1 al 1000: NO es lo mismo
$ nmap -p- --exclude-ports 9100-9107 <objetivo>
```

Dos consecuencias prácticas:

- **`--port-ratio <0.0-1.0>`** es la palanca fina: en vez de "dame 1.000", pides "dame todo lo que aparezca más de un 1 % de las veces". Útil cuando quieres un barrido defendible en el informe por criterio, no por número redondo.
- **`--exclude-ports` excluye de verdad**: la documentación precisa que los puertos excluidos «no se escanearán bajo ninguna circunstancia», y que <mark style="background: #FF5582A6;">«esto incluye también la fase de descubrimiento»</mark>. Es el flag correcto para blindar los puertos de impresora o un servicio frágil que el cliente ha pedido no tocar, porque ni siquiera recibirán un ping de descubrimiento.

Y un detalle de OPSEC que sorprende: <mark style="background: #ADCCFFA6;">Nmap **aleatoriza el orden de los puertos por defecto**</mark> («excepto que ciertos puertos comúnmente accesibles se mueven cerca del principio por eficiencia»). `-r` lo desactiva y escanea en orden ascendente. Dicho de otro modo: el orden secuencial no es el comportamiento normal, así que un escaneo con `-r` es *más* reconocible en los logs, no menos. Úsalo solo cuando necesites resultados ordenados para depurar.

# Descubrir puertos UDP abiertos

<mark style="background: #FFB8EBA6;">Muchos administradores filtran los TCP y se olvidan de los UDP</mark>. UDP es *stateless* y sin *handshake*: Nmap manda un datagrama y, si no hay respuesta, no sabe si llegó → *timeout* largo y escaneo `-sU` **mucho más lento** que *TCP*.

```shell-session
$ sudo nmap 10.129.2.28 -F -sU

PORT     STATE         SERVICE
68/udp   open|filtered dhcpc
137/udp  open          netbios-ns
138/udp  open|filtered netbios-dgm
5353/udp open          zeroconf
... scanned in 98.07 seconds
```

La lectura del estado *UDP*:

- **Respuesta UDP de la aplicación** → `open` (solo si el servicio está configurado para responder).
- **`ICMP type 3 code 3`** (*port unreachable*) → `closed`.
- **Otro `ICMP unreachable`** (códigos ≠ 3) → `filtered`; **silencio** tras reintentos → `open|filtered` (la ambigüedad más común en UDP).

> [!warning]+ El UDP full-scan no es viable en tiempo real
> Un `-sU -p-` <mark style="background: #FFB8EBA6;">puede tardar horas</mark>. En un engagement real <mark style="background: #ADCCFFA6;">se escanean solo los UDP que importan</mark> (`53,67,123,137,161,500,1900,5353`) con `-sU --top-ports 20`, o se delega el barrido masivo a herramientas dedicadas (`udp-proto-scanner`, `masscan`) — ver [[12 - Arsenal de descubrimiento y escaneo]]. Para acelerar sin perder demasiado, combínalo con timing agresivo de [[05 - Rendimiento y timing]].

El flag `-sV` que aparece al final de estos escaneos abre la **enumeración de servicios y versiones**, que tratamos en [[03 - Enumeración de servicios y versiones]]. Referencia oficial de técnicas: [nmap.org/book/man-port-scanning-techniques.html](https://nmap.org/book/man-port-scanning-techniques.html).

# Enfoque profesional 2026

El `-p-` con Nmap sobre un `/24` es lento. El patrón actual es **descubrir rápido, enumerar despacio**: `masscan`/`RustScan` sacan los puertos abiertos de todo el rango en segundos, y luego Nmap hace `-sCV -p<puertos>` solo sobre ellos. Sube la velocidad con `--min-rate` (ver [[05 - Rendimiento y timing]]). Y recuerda que un barrido de top-1000 SYN es una firma de *portscan* evidente para cualquier IDS moderno: el sigilo real se trabaja en [[11 - Detección y evasión del escaneo]].

> [!info]+ Fuentes
> - Nmap — [Port Scanning Techniques](https://nmap.org/book/man-port-scanning-techniques.html): los códigos ICMP tipo 3 (0, 1, 2, 3, 9, 10, 13) que marcan `filtered` en `-sS`, el SYN sin ACK como indicador de puerto abierto, el registro en syslog que provoca `-sT`, y que `-sA` nunca determina `open`. Consultado 2026-12-22.
> - Nmap — [UDP Scan](https://nmap.org/book/scan-methods-udp-scan.html), tabla 5.3: tipo 3 código 3 → `closed`; códigos 1, 2, 9, 10, 13 → `filtered`; silencio → `open|filtered`. Consultado 2026-12-22.
> - Nmap — [Port Specification and Scan Order](https://nmap.org/book/man-port-specification.html): `--top-ports` por ratio de `nmap-services`, `--port-ratio`, `--exclude-ports` aplicándose también a la fase de descubrimiento, y la aleatorización de puertos por defecto que `-r` desactiva. Consultado 2026-12-22.
