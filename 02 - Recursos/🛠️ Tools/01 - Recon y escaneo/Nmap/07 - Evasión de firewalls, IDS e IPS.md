---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Los flags de evasión nativos de Nmap, qué prometen y qué entregan de verdad: fragmentación, decoys con ME, --badsum, --proxies y spoofing de MAC"
Fecha de actualización: 2026-12-22
Nota previa: "[[06 - Guardar y explotar resultados]]"
Nota siguiente:
Area: "[[Nmap.base|Nmap]]"
---
Cuando entre tú y el objetivo hay un firewall y un IDS/IPS, el escaneo directo se topa con puertos `filtered` y, si eres ruidoso, con un **bloqueo de tu IP**. Nmap trae varias palancas nativas para leer las reglas del firewall y disfrazar el origen del tráfico. Aquí van esas técnicas y por qué funcionan; lo que de verdad esquiva las defensas **modernas** (NGFW, EDR, IDS con reensamblado) se trabaja en [[11 - Detección y evasión del escaneo]].

# Firewall vs IDS/IPS

- Un **firewall** decide si cada paquete pasa, se descarta (*drop*) o se rechaza (*reject*), según reglas.
- Un **IDS** (*Intrusion Detection System*) monitoriza pasivamente y **alerta** ante patrones/firmas conocidas (p. ej. un *service scan*).
- Un **IPS** complementa al IDS **actuando**: bloquea la conexión sospechosa automáticamente.

# Leer las reglas del firewall: el ACK scan (`-sA`)

<mark style="background: #ADCCFFA6;">El ACK scan (`-sA`) es mucho más difícil de filtrar que un SYN o un Connect</mark>: envía un paquete solo con el flag `ACK`. Un firewall suele bloquear los `SYN` entrantes (intentos de conexión desde fuera), pero deja pasar los `ACK` porque <mark style="background: #FF5582A6;">no puede saber si pertenecen a una conexión iniciada desde dentro</mark>. Comparando SYN vs ACK sobre los mismos puertos se deduce la política:

```shell-session
$ sudo nmap 10.129.2.28 -p 21,22,25 -sA --packet-trace -Pn -n --disable-arp-ping

SENT ... 10.129.2.28:22 A ...
RCVD ... 10.129.2.28:22 > ... R ...        # RST → puerto NO filtrado

21/tcp filtered   ftp
22/tcp unfiltered ssh
25/tcp filtered   smtp
```

- Un `RST` de vuelta = puerto `unfiltered` (el ACK llegó al host → el firewall no lo bloquea). 
- Silencio = `filtered`. El ACK scan no dice si el puerto está abierto, pero **sí revela qué deja pasar el firewall**.

## Drop vs reject

Recordando de [[02 - Escaneo de puertos y hosts]]: un firewall que **descarta** no responde (silencio, escaneo lento por reintentos); uno que **rechaza** devuelve un error explícito — `RST` en TCP, o un `ICMP` con distintos códigos que delatan la regla:

`Net/Host/Port/Proto Unreachable`, `Net Prohibited`, `Host Prohibited`. Cada uno te dice *cómo* está filtrando, información útil para elegir la evasión.

# Detectar el IDS/IPS

Los IDS/IPS son pasivos → **no se detectan directamente**, se infieren. La técnica: escanear desde varios **VPS con IPs distintas** y provocar deliberadamente (p. ej. un escaneo agresivo de un solo puerto). Si en algún momento uno de esos hosts pierde el acceso al objetivo, el administrador ha activado una contramedida → hay IPS, y toca ser mucho más silencioso (y quemar ese VPS).

> [!warning]+ Que te bloqueen es caro
> Cuando un IPS bloquea tu IP, no solo pierdes acceso: <mark style="background: #FF5582A6;">en un caso real puede escalar a que contacten a tu ISP</mark>. Por eso el descubrimiento de defensas se hace con infraestructura sacrificable y con la mínima agresividad necesaria.

# Disfrazar el origen

## Decoys (`-D`)

`-D RND:5` genera 5 IPs aleatorias en la cabecera IP; tu IP real se coloca al azar entre ellas. Al objetivo le llegan 6 orígenes y no sabe cuál es el real:

```shell-session
$ sudo nmap 10.129.2.28 -p 80 -sS -D RND:5 --packet-trace -Pn -n

SENT ... 102.52.161.59:59289  > 10.129.2.28:80 S ...   # decoy
SENT ... 10.10.14.2:59289     > 10.129.2.28:80 S ...   # ← nuestra IP real
SENT ... 210.120.38.29:59289  > 10.129.2.28:80 S ...   # decoy
```

Los decoys deben estar vivos, o los mecanismos anti *SYN-flood* pueden dejar inalcanzable el servicio. Además, los <mark style="background: #FF5582A6;">ISPs suelen filtrar paquetes con IP de origen falsa, así que su eficacia real es limitada</mark>.

## Source IP e interfaz (`-S`, `-e`)

Si solo ciertas subredes tienen acceso, se puede fijar la IP de origen (`-S`) y la interfaz de salida (`-e`). En el ejemplo, el puerto 445 salía `filtered` desde nuestra IP, pero `open` cambiando el origen:

```shell-session
$ sudo nmap 10.129.2.28 -p 445 -O -S 10.129.2.200 -e tun0 -n -Pn
445/tcp open microsoft-ds
```

## Source port (`--source-port`) — el truco que más funciona

Muchos firewalls **confían** en el tráfico que viene de puertos "de servicio" como el `53` ([[DNS]]), `20` ([[📂🔄 FTP|FTP-data]]) o `88` (*Kerberos*). <mark style="background: #ADCCFFA6;">Si el admin no filtra bien el IDS/IPS, mandar desde ese puerto de origen pasa el filtro</mark>:

```shell-session
$ sudo nmap 10.129.2.28 -p 50000 -sS -Pn -n --source-port 53
50000/tcp open ibm-db2        # ¡el mismo puerto salía 'filtered' sin --source-port!
```

Confirmado que el firewall se fía del puerto 53, <mark style="background: #FFB86CA6;">puedes incluso conectarte al servicio con el mismo truco</mark>:

```shell-session
$ ncat -nv --source-port 53 10.129.2.28 50000
220 ProFTPd
```

## DNS proxying (`--dns-servers`)

Nmap resuelve por DNS por defecto. En una **DMZ**, los <mark style="background: #FFB8EBA6;">servidores DNS internos son más confiables que los de Internet</mark>; `--dns-servers <ns1,ns2,...>` (en **plural**, admite lista separada por comas) fuerza tus consultas a través de ellos, útil para interactuar con hosts de la red interna desde una posición de confianza.

## Lo que los decoys no hacen (y la posición que sí importa)

Dos límites documentados que cambian cómo se usan:

- <mark style="background: #FF5582A6;">«Los *decoys* no funcionan con detección de versión ni con el *TCP connect scan*»</mark>. Si lanzas `-sV -D RND:5` crees que vas camuflado y no lo estás: la fase de versión sale con tu IP desnuda. Sí se usan en el descubrimiento inicial, en el escaneo de puertos y en `-O`.
- «Si usas demasiados *decoys* puedes ralentizar el escaneo e incluso hacerlo menos preciso», y los hosts señuelo **tienen que estar vivos** o «podrías inundar accidentalmente tus objetivos con SYN».

Y el detalle que convierte el flag en algo útil de verdad: **`ME`** fija dónde va tu IP real en la secuencia. «Si pones `ME` en la sexta posición o posterior, es poco probable que algunos detectores de escaneo comunes (como Scanlogd) muestren tu IP en absoluto» — porque muchos detectores solo registran los primeros orígenes que ven.

```shell-session
$ sudo nmap -p80 -sS -D decoy1,decoy2,decoy3,decoy4,decoy5,ME,decoy6 10.129.2.28
```

Sin `ME`, Nmap te coloca en una posición aleatoria, que puede ser la primera. `RND` genera «una dirección IP aleatoria no reservada» y **solo funciona en IPv4**. La técnica entera «puede derrotarse mediante trazado de ruta en los routers, descarte de respuestas y otros mecanismos activos».

## `--proxies`: el flag que promete más de lo que da

> [!danger]+ `--proxies` **no** anonimiza tu escaneo
> Es tentador leer `--proxies` y pensar que el escaneo entero sale por el proxy. La documentación es tajante: <mark style="background: #FF5582A6;">«Solo NSE y el escaneo de versión se benefician de esta opción por ahora — otras funciones pueden revelar tu dirección real»</mark>. El descubrimiento de hosts, el escaneo de puertos y la detección de SO **salen por tu interfaz**. Usarlo creyendo lo contrario es la forma más directa de quemar una IP pensando que estás tapado.
>
> Además: solo admite **`HTTP` y `SOCKS4`** (SOCKS5 no está documentado), no soporta autenticación, no soporta conexiones SSL y no resuelve DNS en el proxy (los nombres los resuelve siempre Nmap, desde tu máquina). La propia página avisa de que «esta funcionalidad sigue en desarrollo y tiene limitaciones», y recomienda bajar `--max-parallelism`. Para pivotar de verdad un escaneo, lo correcto es un túnel a nivel de red —ver [[18 - Encadenar pivots - doble salto y rutas múltiples]]— o `proxychains` sobre un `-sT`, no este flag.

## `--ip-options`: opciones IP y source routing

Permite manipular el campo de opciones de la cabecera IP, con atajos de una letra:

| Valor | Qué pide |
| - | - |
| `R` | *Record route* — los routers del camino anotan su IP |
| `T` | *Record timestamp* |
| `U` | Ambas a la vez |
| `L <ip> <ip> …` | *Loose source routing*: el paquete debe pasar por esas IPs |
| `S <ip> <ip> …` | *Strict source routing*: exactamente ese camino |

`R` es una alternativa a `traceroute` que cabe en el propio escaneo. El *source routing* es la pieza históricamente interesante —forzar el camino de vuelta por una red de confianza— pero la propia documentación lo entierra: «muchos routers de Internet bloquean las opciones más peligrosas, como el *source routing*». Dentro de una red corporativa con equipamiento viejo todavía aparece alguna vez.

## Precisiones sobre `--data-length` y `--spoof-mac`

`--data-length` añade bytes aleatorios porque «normalmente Nmap envía paquetes minimalistas que contienen solo una cabecera»: ~40 bytes en TCP y 28 en un ICMP echo, tamaños tan uniformes que son firma por sí mismos. Dos matices: **no afecta a `-O`**, «porque la precisión ahí requiere consistencia en las sondas», y `--data-length 0` no solo quita el relleno aleatorio — también elimina los *payloads* específicos de protocolo que Nmap envía por defecto en ciertos puertos UDP.

`--spoof-mac` admite tres formas, y la segunda es la que casi nadie usa:

```shell-session
$ sudo nmap --spoof-mac 0 ...              # MAC completamente aleatoria para la sesión
$ sudo nmap --spoof-mac Cisco ...          # OUI de un fabricante, resto aleatorio
$ sudo nmap --spoof-mac 00:20:F2:... ...   # MAC concreta (hex, con o sin dos puntos)
```

La forma por fabricante es la buena contra un NAC laxo: presentarse con el OUI de `Cisco`, `Apple` o una impresora hace que el inventario de red te clasifique como equipamiento esperado. Nmap casa el nombre contra `nmap-mac-prefixes` sin distinguir mayúsculas. Implica `--send-eth`, y <mark style="background: #FFB8EBA6;">solo afecta a escaneos de paquetes crudos: ni la detección de versión ni NSE la respetan</mark>.

# Fragmentación y otros knobs

HTB lo menciona de pasada, pero forma parte del arsenal nativo:

- **`-f` / `-f -f` / `--mtu <n>`**:<mark style="background: #ADCCFFA6;"> fragmenta los paquetes para partir la firma que busca el IDS</mark>. `-f` = **8 bytes fijos**; `-f -f` (repetido) = **16 bytes fijos**; `--mtu <n>` fija un tamaño propio (**múltiplo de 8**). `-f`/`-f -f` y `--mtu` son excluyentes. (`-ff` concatenado suele funcionar por cómo Nmap agrupa los flags cortos, pero la forma documentada es `-f -f`.)
- **`--data-length <n>`**: añade *padding* aleatorio para alterar el tamaño característico de las sondas de Nmap.
- **`--spoof-mac <mac>`**: falsifica la MAC de origen (<mark style="background: #FF5582A6;">solo útil en la misma L2</mark>).
- **`--scan-delay <t>` / `-T0`/`-T1`**: espacia las sondas para diluir el patrón temporal de *portscan* (ver [[05 - Rendimiento y timing]]).
- **`--badsum`**: envía un *checksum* TCP/UDP inválido. Los stacks reales descartan el paquete, pero muchos IDS/firewalls que **no** validan el checksum sí responden — <mark style="background: #ADCCFFA6;">sirve para distinguir un host real de un dispositivo de inspección</mark>.
- **`-6`**: escanea por **IPv6**. En redes *dual-stack* es <mark style="background: #FFB86CA6;">frecuente que el firewall filtre IPv4 a conciencia y deje IPv6 mucho más abierto</mark> — un vector de evasión real, no exótico.

> [!important]+ La mayoría de esto ya no basta en 2026
> Fragmentación, decoys y `--badsum` funcionaban contra IDS de firma simple. <mark style="background: #FF5582A6;">Los NGFW e IDS modernos reensamblan paquetes, hacen análisis de flujo y correlacionan por comportamiento</mark>, así que estas técnicas por sí solas rara vez esquivan una defensa seria hoy. Lo que de verdad se usa en pentest actual —*low-and-slow*, blending con tráfico legítimo, alternativas a Nmap, OPSEC de infraestructura— está en [[11 - Detección y evasión del escaneo]]. Para mapear ACLs de firewall a fondo, la técnica dedicada es el [[00 - Firewalking - mapear ACLs con TTL|firewalking]], que hoy se ejecuta con el propio NSE de Nmap ([[01 - Implementaciones vivas del firewalking]]). Y la doctrina completa de perímetro —perfilarlo, egress filtering, DPI, rotación de origen— vive en [[00 - El perímetro moderno - firewall, NGFW, IDS-IPS, NDR y WAF]].

> [!info]+ Fuentes
> - Nmap — [Firewall/IDS Evasion and Spoofing](https://nmap.org/book/man-bypass-firewalls-ids.html): los 8 bytes de `-f` y los 16 de `-f -f`, el múltiplo de ocho y la exclusión mutua de `--mtu`, el razonamiento de `--badsum`, las limitaciones de `-D` (no funciona con detección de versión ni `-sT`) y el efecto de `ME`, los protocolos y límites de `--proxies`, los atajos `R`/`T`/`U`/`L`/`S` de `--ip-options`, los tamaños por defecto y la exclusión de `-O` en `--data-length`, y los tres formatos de `--spoof-mac`. Consultado 2026-12-22.
