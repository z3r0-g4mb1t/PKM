---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Qué sondas manda Nmap por defecto según privilegios, por qué el ARP gana siempre en LAN, y los dos motivos por los que un \/24 entero puede salir falsamente vivo"
Fecha de actualización: 2026-12-22
Nota previa: "[[00 - Introducción a Nmap]]"
Nota siguiente: "[[02 - Escaneo de puertos y hosts]]"
Area: "[[Nmap.base|Nmap]]"
---
Antes de escanear puertos hay que saber **qué hosts están vivos**. En un pentest interno de una `/16` no tiene sentido lanzar `-p-` contra 65.000 IPs muertas: primero se hace un *host discovery* (o *ping sweep*) para reducir el universo a las máquinas que responden. <mark style="background: #ADCCFFA6;">El host discovery es la fase de descubrir qué sistemas están activos en el rango objetivo</mark> antes de gastar tiempo en ellos.

# Ping sweep del rango

`-sn` le dice a Nmap **desactiva el escaneo de puertos**: solo descubre hosts. Es el barrido base:

```shell-session
$ sudo nmap 10.129.2.0/24 -sn -oA tnet | grep for | cut -d" " -f5

10.129.2.4
10.129.2.10
10.129.2.11
10.129.2.18
```

| **Opción**      | **Descripción**                                                   |
| --------------- | ----------------------------------------------------------------- |
| `10.129.2.0/24` | Rango objetivo (*CIDR*).                                          |
| `-sn`           | Desactiva el port scan (solo descubrimiento).                     |
| `-oA tnet`      | Guarda el resultado en **todos** los formatos con prefijo `tnet`. |

> [!important]+ Guardar SIEMPRE los resultados
> `-oA` desde el primer escaneo no es opcional en un engagement: sirve para comparar, documentar y reportar. El *pipe* `grep for | cut` extrae las IPs de las líneas `Nmap scan report for X`, pero es frágil. En 2026 se prefiere parsear el formato *greppable* directamente:
> ```shell-session
> $ sudo nmap 10.129.2.0/24 -sn -oG - | awk '/Up$/{print $2}'
> ```
> Ver [[06 - Guardar y explotar resultados]] para el manejo serio de la salida.

## Definir los objetivos

Nmap acepta objetivos de varias formas, combinables:

```shell-session
$ sudo nmap -sn -oA tnet -iL hosts.lst          # lista desde fichero (-iL)

$ sudo nmap -sn -oA tnet 10.129.2.18 10.129.2.19 10.129.2.20   # IPs sueltas

$ sudo nmap -sn -oA tnet 10.129.2.18-20         # rango en el último octeto
```

En un test interno es habitual que el cliente entregue una `hosts.lst`; `-iL` la lee en vez de teclear IPs. <mark style="background: #FFB8EBA6;">Que un host no aparezca no significa que esté apagado</mark>: puede estar ignorando los `ICMP echo` por su firewall, y Nmap lo marca como inactivo al no recibir respuesta.

# Cómo descubre Nmap: ARP (L2) vs ICMP (L3)

Aquí está el detalle que casi todo el mundo pasa por alto. Cuando el objetivo está en **el mismo segmento de red** (capa 2), Nmap **no** manda primero un `ICMP echo`: manda un **ARP request**, y con la `ARP reply` ya sabe que el host vive. Se ve con `--packet-trace`:

```shell-session
$ sudo nmap 10.129.2.18 -sn -oA host -PE --packet-trace

SENT (0.0074s) ARP who-has 10.129.2.18 tell 10.10.14.2
RCVD (0.0309s) ARP reply 10.129.2.18 is-at DE:AD:00:00:BE:EF
Host is up (0.023s latency).
```

> [!success]+ `--reason` te dice el porqué
> `--reason` <mark style="background: #FF5582A6;">muestra qué respuesta concreta marcó el host como vivo</mark> (`received arp-response`). Es oro para entender por qué un host aparece o no, y para el reporte.

<mark style="background: #FFB86CA6;">En una red local, el ARP es más fiable que el ICMP</mark>: un host puede filtrar ICMP, pero si está en tu segmento **tiene** que responder ARP para participar en la red. Por eso el descubrimiento interno por ARP casi nunca falla. Para forzar ICMP y ver la diferencia, se desactiva el ARP con `--disable-arp-ping`:

```shell-session
$ sudo nmap 10.129.2.18 -sn -PE --packet-trace --disable-arp-ping

SENT (0.0107s) ICMP [10.10.14.2 > 10.129.2.18 Echo request (type=8/code=0) ...]
RCVD (0.0152s) ICMP [10.129.2.18 > 10.10.14.2 Echo reply (type=0/code=0) ...]
```

# Qué lanza Nmap cuando no le dices nada

Antes de elegir sondas conviene saber cuáles manda ya por defecto, porque mucha gente añade `-PE` creyendo que activa algo que Nmap no hacía. Depende de los privilegios:

| Contexto | Sondas por defecto | Equivalente explícito |
| - | - | - |
| **Root / con privilegios** | ICMP echo + TCP SYN al **443** + TCP ACK al **80** + ICMP timestamp | `-PE -PS443 -PA80 -PP` |
| **Usuario sin privilegios** (o Windows sin Npcap) | SYN a los puertos **80 y 443** mediante `connect()` | ≈ `-PS80,443` |
| **Objetivo en la misma Ethernet** | **ARP** (IPv4) o **Neighbor Discovery** (IPv6), que sustituyen a lo anterior | `-PR` |

Dos matices que se derivan de la tabla:

- El ICMP timestamp se omite en IPv6, así que el conjunto por defecto es más pobre contra objetivos v6.
- <mark style="background: #ADCCFFA6;">El ARP se hace «incluso si especificas otras opciones `-P*`, porque casi siempre es más rápido y más efectivo»</mark>. Añadir `-PE` en una LAN no cambia nada: el ARP se envía igual y resuelve antes.

El resumen útil: en una LAN, el descubrimiento por defecto ya es bueno. Desde Internet, el conjunto por defecto (`-PE -PS443 -PA80 -PP`) es razonable pero conservador, y es ahí donde las combinaciones ampliadas de más abajo ganan hosts.

## `-PO`: el ping por protocolo y sus valores por defecto

`-PO` manda paquetes IP crudos con distintos números de protocolo y mira si vuelve algo. Sin lista explícita, «manda múltiples paquetes IP para ICMP (protocolo 1), IGMP (protocolo 2) e IP-in-IP (protocolo 4)». Es el menos efectivo del catálogo, pero tiene un nicho: una pila que responde a IGMP o IP-in-IP suele ser un **router o un dispositivo de red**, no un servidor. Lo usas para clasificar, no para descubrir.

# Cuando «todo está vivo»: los dos falsos positivos del descubrimiento

Un barrido que devuelve los 254 hosts de un `/24` como activos casi nunca significa que lo estén. Hay dos causas concretas, y cada una tiene su flag:

**1 · Proxy ARP.** En una red con *proxy ARP*, <mark style="background: #FF5582A6;">un router contesta **todas** las peticiones ARP del segmento</mark>, así que cada IP del rango parece tener un host detrás. La documentación lo señala explícitamente como el caso en que `--disable-arp-ping` deja de ser una curiosidad y pasa a ser obligatorio: desactivas el ARP implícito y vuelves a sondear en capa 3, donde el router ya no contesta por otros.

```shell-session
$ sudo nmap -sn 10.129.2.0/24 --disable-arp-ping -PE -PS22,80,443
```

**2 · RST falsificados.** Nmap trata un `RST` como prueba de que el host existe —tiene sentido: algo tuvo que generarlo—. Pero <mark style="background: #FFB86CA6;">hay firewalls que falsifican respuestas `RST` para direcciones no ocupadas o no permitidas</mark>, y el resultado es el mismo barrido inflado. Para eso está `--discovery-ignore-rst`, que «impide que Nmap considere esas respuestas durante el descubrimiento de hosts»:

```shell-session
$ sudo nmap -sn 10.129.2.0/24 --discovery-ignore-rst -PE -PP -PA80,443
```

La propia documentación añade la contrapartida: al ignorar los RST pierdes una señal legítima, así que conviene **añadir más tipos de sonda** para no dejar fuera hosts reales. El patrón correcto no es «ignorar RST», es «ignorar RST **y** ampliar el abanico».

> [!important]+ Cómo distinguir un barrido inflado de uno real
> Si el `/24` entero sale vivo, comprueba el **porqué** antes de seguir: `--reason` te dirá si todos los hosts vienen de `arp-response` (sospecha de proxy ARP) o todos de `reset` (sospecha de RST falsificados). <mark style="background: #FF5582A6;">Un descubrimiento uniforme es el síntoma</mark>: en una red real conviven hosts que responden por vías distintas. Si los 254 responden exactamente igual, no estás viendo hosts, estás viendo un dispositivo.

## `-sn` no es solo ping

`-sn` «le dice a Nmap que no ejecute un escaneo de puertos tras el descubrimiento de hosts» — y nada más. Sigue pudiendo ejecutar scripts NSE de host (`--script`) y `--traceroute`. De hecho `-Pn -sn` combinados saltan descubrimiento **y** escaneo de puertos, «permitiendo todavía que NSE se ejecute»: es la forma de lanzar solo scripts de host contra una lista de objetivos, sin mandar una sola sonda de puerto. Su nombre histórico era `-sP`, que aún aparece en material antiguo.

# Tipos de probe de descubrimiento

<mark style="background: #ADCCFFA6;">Cuando el ICMP echo está filtrado (lo normal en redes bien administradas y en cualquier host expuesto a Internet), hay que probar otros vectores</mark>. Estos son los que se combinan en la práctica:

| **Probe**             | **Qué envía**                     | **Cuándo usarlo**                                                                                                             |
| --------------------- | --------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `-PE` / `-PP` / `-PM` | *ICMP* echo / timestamp / netmask | Interno; a veces pasan `-PP`/`-PM` donde `-PE` no. **Vale la pena normalmente combinar `-PE` y `-PP`**.                       |
| `-PS<puertos>`        | *TCP SYN* a esos puertos          | El más útil contra hosts con ICMP filtrado (`-PS21,22,80,443,3389`).                                                          |
| `-PA<puertos>`        | *TCP ACK*                         | Atraviesa algunos firewalls sin estado.                                                                                       |
| `-PU<puertos>`        | *UDP*                             | Servicios *UDP* (53, 161).                                                                                                    |
| `-PY<puertos>`        | *SCTP INIT*                       | Raro (*SCTP*); casi solo en entornos telco/SS7.                                                                               |
| *(automático)*        | *ARP* (L2)                        | Nmap lo envía **siempre** en LAN Ethernet, sin flag; imbloqueable dentro del segmento. Se desactiva con `--disable-arp-ping`. |
| `-PO`                 | Protocolos *IP* crudos            | Descubrir por protocolo soportado.                                                                                            |

Nmap nos da una tabla de las pruebas más efectivas para descubrimiento de hosts ordenada:
![[nmap_hosts_probes.png]]

> [!success]+ Resultados
> La mejor prueba individual con diferencia es `-PE` ICMP echo. A continuación se muestran varias sondas SYN y ACK (`-PS` y `-PA` ) a puertos comunes. Marca de tiempo ICMP, `-PP` , lo hace bastante bien. Las mejores pruebas UDP (`-PU`) son aquellas que tienen puertos altos aleatorios, y son más eficaces cuando se combinan con `--source-port 53 --data-length 24` . SYN y ACK al puerto 25 (SMTP) son notablemente peores que otras pruebas TCP, quizás porque ese puerto suele estar filtrado. Varios pings de protocolo (`-PO`) no son muy efectivos y `-PM` , la solicitud de máscara de dirección ICMP, aparece en último lugar.

A continuación, las mejores combinaciones de pruebas para descubrir hosts:
![[Nmap_hosts_combination.png]]

## Respecto a la selección de puerto UDP
Es poco probable que haya un puerto *UDP* abierto para responder a las sondas. **Se desean puertos sin filtrar**. Para evitar puertos abiertos, se considerar excluir servicios *UDP* comunes como [[DNS]] (puerto 53) y [[SNMP]] (161). Por otro lado, las <mark style="background: #FFB86CA6;">reglas del firewall suelen ser tan amplias que esas sondas (particularmente al puerto 53) podrían pasar</mark>. Por eso se recomienda elegir al menos el puerto 53 y un puerto de alto número seleccionado arbitrariamente, como el 37.452.

## Dos flags importantes
<mark style="background: #FF5582A6;">Dos flags que cambian la vida en producción</mark>:

- **`-Pn`** — salta el descubrimiento y trata **todos** los hosts como vivos. <mark style="background: #FF5582A6;">Imprescindible cuando el objetivo bloquea ICMP/ARP pero sabes que está ahí</mark> (típico en objetivos de Internet y hosts Windows con firewall por defecto). Sin `-Pn`, Nmap "no ve" el host y ni siquiera escanea puertos.
- **`-n`** — desactiva la resolución DNS inversa. <mark style="background: #ADCCFFA6;">Acelera mucho el barrido y evita consultas DNS que delatan tu actividad</mark> al resolver de la organización.

> [!warning]+ El error clásico
> Escanear un host Windows moderno sin `-Pn` y concluir "está caído". El *Windows Defender Firewall* descarta ICMP echo por defecto → Nmap lo marca *down* → no escanea nada. Ante silencio sospechoso, repite con `-Pn` o con `-PS`/`-PA` a puertos comunes antes de descartar el host.

# Ejemplo de una buena prueba de detección de hosts
Aplicando varios de los consejos anteriores, tenemos una lista de 50.000 direcciones *IP*.
```shell-session
$ nmap -n -sn -PE -PP -PS21,22,23,25,80,113,443,31339 -PA80,113,443,10042 -T4 --source-port 53 -iL 50K_IPs -oA 50KHosts_ExtendedPing
```

# Detección y evasión (micro)

Un *ping sweep* de un `/24` genera un patrón evidente (un origen tocando 254 IPs en segundos) que cualquier IDS marca como *network scan*. **Si el sigilo importa**: reduce la ventana de probes, usa solo `-PS` a un puerto concreto en vez de barrer, o parte de una lista de IPs ya conocida (`-iL`) para no barrer a ciegas. El desarrollo completo está en [[11 - Detección y evasión del escaneo]].

# Arsenal complementario

Para descubrimiento puro, en LAN suelen ser más rápidos y sigilosos que Nmap: `arp-scan` y `netdiscover` (ARP directo), `fping` (barridos ICMP masivos y paralelos) y `masscan --ping` a escala de Internet. Se detallan en [[12 - Arsenal de descubrimiento y escaneo]]. Estrategias avanzadas de descubrimiento: [nmap.org/book/host-discovery-strategies.html](https://nmap.org/book/host-discovery-strategies.html).

> [!info]+ Fuentes
> - Nmap — [Host Discovery](https://nmap.org/book/man-host-discovery.html): el conjunto de sondas por defecto (`-PE -PS443 -PA80 -PP`) y su equivalente sin privilegios, la omisión del ICMP timestamp en IPv6, el ARP/ND implícito aunque se den otras `-P*`, `--disable-arp-ping` y el caso de proxy ARP, `--discovery-ignore-rst` frente a los RST falsificados, y los protocolos por defecto de `-PO` (1, 2 y 4). Consultado 2026-12-22.
> - Nmap — [Controlling Host Discovery](https://nmap.org/book/host-discovery-controls.html): qué hace y qué no hace `-sn`, que NSE y `--traceroute` siguen corriendo, `-PR` como ping ARP explícito y el comportamiento de `-Pn -sn`. Consultado 2026-12-22.
> - Nmap — [Host Discovery Strategies](https://nmap.org/book/host-discovery-strategies.html): las tablas de efectividad por sonda y por combinación reproducidas arriba, y la recomendación de puertos UDP (53 más uno alto arbitrario).
