---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Cómo funciona -sV por dentro: la sonda NULL, la rareza que gobierna --version-intensity, el softmatch, y por qué un banner a mano revela lo que el escáner se deja"
Fecha de actualización: 2026-12-22
Nota previa: "[[02 - Escaneo de puertos y hosts]]"
Nota siguiente: "[[04 - Nmap Scripting Engine (NSE)]]"
Area: "[[Nmap.base|Nmap]]"
---
Saber que el puerto 80 está abierto vale poco; saber que corre `Apache httpd 2.4.29` lo cambia todo. <mark style="background: #FFB86CA6;">La versión exacta de un servicio es la que te permite buscar el exploit preciso</mark>, revisar el código fuente de esa versión y descartar falsos positivos. La detección de servicio y versión (`-sV`) es el puente entre "hay algo escuchando" y "sé qué atacar".

# `-sV`: detección de servicio y versión

El flujo recomendado en un objetivo real es en **dos tiempos** para no generar ruido innecesario: un escaneo rápido de puertos primero (poco tráfico, menos probable que salte una alarma), y luego `-sV` <mark style="background: #FFB86CA6;">dirigido solo a los puertos abiertos</mark>. En paralelo puedes lanzar un `-p-` de fondo.

```shell-session
$ sudo nmap 10.129.2.28 -p- -sV

PORT    STATE SERVICE  VERSION
22/tcp  open  ssh      OpenSSH 7.6p1 Ubuntu 4ubuntu0.3 (Ubuntu Linux; protocol 2.0)
25/tcp  open  smtp     Postfix smtpd
80/tcp  open  http     Apache httpd 2.4.29 ((Ubuntu))
110/tcp open  pop3     Dovecot pop3d
143/tcp open  imap     Dovecot imapd (Ubuntu)
993/tcp open  ssl/imap Dovecot imapd (Ubuntu)
995/tcp open  ssl/pop3 Dovecot pop3d
Service Info: Host: inlane; OS: Linux; CPE: cpe:/o:linux:linux_kernel
```

La línea `Service Info` regala el **hostname**, el **SO** y el **CPE** — este último es el identificador estandarizado que luego usarás para cruzar contra bases de CVE (ver [[01 - Evaluación de vulnerabilidades|Evaluación de vulnerabilidades]]).

> [!info]+ Qué es el CPE?
> Tiene el formato `cpe:/<part>:<vendor>:<product>:<version>`, donde:
> - **Part**: Indica si es una aplicación (`a`), hardware (`h`) o sistema operativo (`o`).
> - **Vendor/Product/Version**: Especifican el fabricante, el nombre del producto y la versión detectada.
>  
>  Aunque en la salida por consola se muestra principalmente para el sistema operativo (ej. `OS CPE`), los CPE de aplicaciones se incluyen internamente en la salida XML para ser usados por scripts como `vulners` o `vulscan`.

## Ver el progreso de un escaneo largo

Un `-p- -sV` puede tardar minutos. Tres formas de no quedarte a ciegas:

- Pulsar **`[Espacio]`** durante el escaneo → estado puntual (`% done`, ETC).
- **`--stats-every=5s`** → reporta el progreso cada N segundos/minutos.
- **`-v` / `-vv`** → muestra cada puerto abierto **en cuanto lo descubre**, sin esperar al final.

## Cómo deduce Nmap la versión, de verdad

Toda la lógica vive en un fichero de texto: **`nmap-service-probes`**. Entenderlo convierte `-sV` de caja negra en una herramienta que sabes calibrar.

**1 · La sonda NULL.** Lo primero que hace Nmap en TCP es **no hacer nada**: abre la conexión y <mark style="background: #ADCCFFA6;">«escucha respuestas sin enviar ningún dato de sonda»</mark> durante unos cinco segundos. Funciona porque «muchos servicios comunes, incluyendo la mayoría de servidores FTP, SSH, SMTP, Telnet, POP3 e IMAP, se identifican en un banner de bienvenida inicial». <mark style="background: #FFB8EBA6;">La sonda NULL **siempre** se prueba primero en TCP y no tiene valor de rareza</mark>, así que corre incluso con `--version-intensity 0`. En UDP **nunca** se usa: no hay conexión en la que esperar un saludo.

**2 · La rareza es la que manda.** Cada sonda que no sea la NULL lleva una directiva `rarity` entre 1 y 9, que «corresponde aproximadamente a con qué poca frecuencia se puede esperar que esta sonda devuelva resultados útiles». Y aquí está la regla que explica `--version-intensity` de una vez:

> <mark style="background: #8000E1A6;">«Todas las demás sondas que tengan un valor de rareza **menor o igual** al nivel de intensidad actual del escaneo se prueban.»</mark>

| Intensidad | Qué sondas lanza | Flag |
| - | - | - |
| `0` | Solo la NULL (más las específicas del puerto) | — |
| `2` | Rareza ≤ 2: lo más común y productivo | `--version-light` |
| **`7`** | **Rareza ≤ 7 — el valor por defecto** | (ninguno) |
| `9` | Todas, y además ignora el *softmatch* | `--version-all` |

<mark style="background: #FF5582A6;">`-sV` a secas no es un modo ligero</mark>: con intensidad 7 lanzas casi todo el catálogo salvo lo exótico.

**3 · El puerto importa.** Cada sonda declara en `ports` (y `sslports`) en qué puertos vive normalmente el servicio que identifica. Nmap prueba primero las sondas que listan el puerto escaneado, en el orden del fichero, y solo después recorre las demás filtradas por rareza. Consecuencia práctica: un servicio en su puerto registrado se identifica rápido y bien; **el mismo servicio en un puerto raro cae al recorrido secuencial**, así que tarda más y, si su sonda tiene rareza alta, puede no llegar a probarse con la intensidad por defecto. Si sospechas un servicio concreto en un puerto no estándar, sube la intensidad en vez de darlo por desconocido.

**4 · `softmatch`: acertar el servicio sin acertar la versión.** Si una respuesta encaja con un `softmatch`, Nmap sabe *qué* es pero no *qué versión*, y entonces <mark style="background: #FFB8EBA6;">«continúa pero solo envía sondas que se sabe que reconocen ese tipo de servicio»</mark>. Es una optimización grande, y `--version-all` la **desactiva**: con `9`, «aunque ocurra un *soft match*, se probarán todas las sondas adicionales». Por eso `--version-all` no es "un poco más lento": puede multiplicar el número de sondas por servicio.

**5 · `fallback`.** Cuando ninguna línea `match` de una sonda encaja, la directiva `fallback` manda a Nmap a probar los `match` de otras sondas relacionadas, de izquierda a derecha, y por último los de la NULL. En TCP, sin `fallback` explícito, el recurso a la NULL es implícito.

**6 · Cuando no lo reconoce, te lo cuenta.** Si alguna sonda obtiene respuesta pero Nmap no sabe qué es, «el contenido de la respuesta se imprime al usuario en forma de *fingerprint*» — ese bloque largo de caracteres escapados. No es un error: es materia prima. <mark style="background: #FFB86CA6;">Si sabes qué servicio era, el proyecto pide que envíes el *fingerprint*</mark>; y si no lo sabes, ese bloque suele contener el banner crudo del que puedes sacar a mano lo que el *matcher* no supo.

> [!danger]+ Los puertos 9100-9107 imprimen tu escaneo
> La propia documentación de Nmap lo avisa: en los puertos de impresora **9100 a 9107**, <mark style="background: #FF5582A6;">«un escaneo de detección de versión puede hacer que impriman muchas páginas llenas de las sondas que Nmap envía»</mark>. Una impresora de planta escupiendo cincuenta folios de basura binaria es la forma más rápida y más humillante de que un cliente se entere de que estás escaneando. Esos puertos van en `--exclude-ports` o directamente fuera del `-p`.

> [!warning]+ `-sV` y el sigilo son incompatibles, y Nmap lo dice
> La documentación de detección de versiones es explícita: quien intenta pasar desapercibido «generalmente sabe que no debe echar a perder todo su sigilo haciendo detección de versión». Las sondas son *payloads* concretos y reconocibles — la sonda `Sqlping`, por ejemplo, <mark style="background: #FFB86CA6;">«a veces dispara alertas de IDS por "MS-SQL ping attempt"»</mark>. No es tráfico genérico que se confunda con nada: es una firma. Desarrollo en [[11 - Detección y evasión del escaneo]].

> [!info]+ La precisión de `-sV`/`-O` ha subido mucho
> La fiabilidad de la detección depende directamente de la base de firmas, y esa base **casi se dobló** en las builds modernas: `7.95` integró más de **6.000 fingerprints de SO** y **12.089 firmas de servicio**, y `7.99` sumó otra tanda. <mark style="background: #FFB86CA6;">Un match de `-sV` en una build de 2026 es bastante más de fiar</mark> que el de la generación 7.80 — pero la regla de confirmar a mano lo importante sigue en pie. (Fuente: [nmap.org/changelog](https://nmap.org/changelog.html).)

# El gotcha: Nmap se deja información

<mark style="background: #FF5582A6;">El escaneo automático puede ocultarte datos que un banner grab manual sí revela</mark>. En el ejemplo, `-sV` reportó el [[SMTP]] como `Postfix smtpd` a secas, pero el banner real llevaba más:

```shell-session
$ nc -nv 10.129.2.28 25

Connection to 10.129.2.28 port 25 [tcp/*] succeeded!
220 inlane ESMTP Postfix (Ubuntu)
```

Ese `(Ubuntu)` — la distribución — Nmap no lo mostró. El servidor envía el banner tras el *three-way handshake* en un paquete con el flag **`PSH`** (el que fuerza la entrega inmediata de datos a la aplicación), como se ve interceptando con [[Tcpdump]]:

```shell-session
$ sudo tcpdump -i eth0 host 10.10.14.2 and 10.129.2.28
...
IP 10.129.2.28.smtp > 10.10.14.2: Flags [P.], ... length 35: SMTP: 220 inlane ESMTP Postfix (Ubuntu)
```

> [!important]+ Regla de oro: confirma a mano lo interesante
> Los banners se pueden **manipular o eliminar**, y `-sV` no siempre sabe interpretar la respuesta. Ante un servicio que importa, conéctate manualmente (`nc`, `ncat`, `curl -I`, `openssl s_client -connect host:443`) y lee el banner crudo. Es más fiable que fiarte del resumen de Nmap y muchas veces revela versión, distro o configuración que el escáner se salta.

# Detección de SO (`-O`)

`-O` intenta identificar el sistema operativo por *fingerprinting* de la pila TCP/IP. Es orientativo (`Aggressive OS guesses: Linux 3.2 - 4.9 (96%)…`) y poco fiable si no hay al menos un puerto abierto **y** uno cerrado. El combo estándar en enumeración es `-sCV` (versión + scripts por defecto) — a menudo junto a `-O` bajo el paraguas de `-A`, que se detalla en [[04 - Nmap Scripting Engine (NSE)]].

# Enfoque profesional 2026

- **Confirmación web**: para servicios [[HTTP]], `whatweb`, `httpx` y `nuclei`<mark style="background: #FF5582A6;"> identifican tecnología y versión mejor y más rápido</mark> que `-sV`; para el resto, el banner grab manual sigue mandando. Arsenal completo en [[12 - Arsenal de descubrimiento y escaneo]].
- **Ruido**: la detección de versión agresiva (`--version-all`, `-A`) <mark style="background: #FF5582A6;">dispara muchas sondas atípicas y es de lo más detectable por un IDS</mark> moderno. Si el sigilo importa, baja la intensidad y enumera a mano — ver [[11 - Detección y evasión del escaneo]].
- **Cripto moderna (builds 7.98+)**: `-sV` sobre servicios TLS ya identifica los nuevos cifrados **TLS 1.3 post-cuánticos**, y Nmap trae bindings de `libssh2` que enriquecen la interrogación de `SSH`. Con una build vieja no verás ni una cosa ni la otra. (Fuente: [nmap.org/changelog](https://nmap.org/changelog.html).)
- El siguiente escalón —interrogar el servicio con lógica específica (vuln checks, brute, discovery)— es el motor de scripts: [[04 - Nmap Scripting Engine (NSE)]].

> [!info]+ Fuentes
> - Nmap — [Version Detection Technique](https://nmap.org/book/vscan-technique.html): la sonda NULL y sus ~5 s de escucha, que siempre va primero en TCP y nunca en UDP, la regla «rareza ≤ intensidad», la intensidad 7 por defecto, el orden de sondas por `ports`, el estrechamiento tras `softmatch` y su desactivación con `--version-all`, la impresión del *fingerprint* cuando no hay match, y la advertencia sobre sigilo. Consultado 2026-12-22.
> - Nmap — [nmap-service-probes File Format](https://nmap.org/book/vscan-fileformat.html): directivas `rarity`, `ports`, `sslports`, `fallback`, `match` y `softmatch`; la alerta de IDS de la sonda `Sqlping` y el aviso de los puertos de impresora 9100-9107. Consultado 2026-12-22.
> - Nmap — [changelog](https://nmap.org/changelog.html) para el crecimiento de la base de firmas y los cifrados TLS 1.3 post-cuánticos.
