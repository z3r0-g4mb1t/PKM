---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Las 14 categorías de NSE, las expresiones booleanas de selección que casi nadie usa, por qué un script no se ejecuta, y los límites de ejecución que llegaron en 7.992"
Fecha de actualización: 2026-12-22
Nota previa: "[[03 - Enumeración de servicios y versiones]]"
Nota siguiente: "[[05 - Rendimiento y timing]]"
Area: "[[Nmap.base|Nmap]]"
---
<mark style="background: #ADCCFFA6;">El Nmap Scripting Engine (NSE) ejecuta scripts en Lua que interactúan con los servicios detectados</mark>: desde leer un banner hasta hacer *brute force*, comprobar CVEs o explotar un fallo conocido. Convierte a Nmap de un escáner de puertos en una herramienta de enumeración activa. El catálogo es de **620 scripts** `.nse` desde la 7.992, que viven en `/usr/share/nmap/scripts/`.

# Las 14 categorías

Cada script pertenece a una o varias. Conocerlas evita disparar algo destructivo por accidente:

| Categoría | Qué hace |
| - | - |
| `auth` | Trata credenciales de autenticación |
| `broadcast` | Descubre hosts por *broadcast* y los añade al escaneo |
| `brute` | Fuerza credenciales contra el servicio |
| `default` | Los que ejecuta `-sC` |
| `discovery` | Evalúa servicios accesibles (extrae info) |
| `dos` | Prueba *denial of service* — **daña el servicio**, casi nunca se usa |
| `exploit` | Intenta explotar vulnerabilidades conocidas |
| `external` | Usa servicios externos (bases de datos online) |
| `fuzzer` | Envía campos malformados buscando fallos — lento |
| `intrusive` | Puede afectar negativamente al objetivo |
| `malware` | Detecta si el objetivo está infectado |
| `safe` | Defensivos, no intrusivos ni destructivos |
| `version` | Extensión de la detección de versión |
| `vuln` | Identifica vulnerabilidades concretas |

Los nombres **no distinguen mayúsculas**. Y hay una excepción que sorprende: <mark style="background: #FFB8EBA6;">`version` no se puede seleccionar explícitamente</mark> — sus scripts corren solo cuando pides `-sV`.

# Expresiones de selección: lo que separa a quien usa NSE de quien lo invoca

Casi todo el mundo se queda en `-sC` o `--script vuln`. <mark style="background: #ADCCFFA6;">`--script` acepta **expresiones booleanas** con `and`, `or` y `not`, más comodín `*` de estilo shell</mark>, y ahí está el verdadero control:

```shell-session
$ sudo nmap --script "not intrusive" <target>              # todo menos la categoría intrusive
$ sudo nmap --script "default and safe" <target>            # los que están en AMBAS categorías
$ sudo nmap --script "default or safe" <target>             # equivale a --script default,safe
$ sudo nmap --script "http-*" <target>                      # todos los scripts http-*
$ sudo nmap --script "(default or safe or intrusive) and not http-*" <target>
$ sudo nmap --script "smb-* and not brute" -p445 <target>   # SMB entero, sin fuerza bruta
```

Tres reglas que hay que tener claras:

- **La precedencia es la de Lua**: `not` es la más alta, luego `and`, luego `or`. Sin paréntesis, `a or b and c` se lee `a or (b and c)`.
- **Hay que entrecomillar**: las expresiones llevan espacios, así que sin comillas la shell las parte.
- **Cada elemento separado por coma se prueba primero como expresión, luego como categoría, luego como fichero o directorio.** Por eso `--script /ruta/mio.nse` funciona igual que `--script vuln`.

<mark style="background: #8000E1A6;">`"default and safe"` es la invocación que deberías tener memorizada para un primer toque</mark>: enumera de verdad, y deja fuera todo lo que la propia gente de Nmap ha marcado como capaz de romper algo.

## `-sC` y su trampa silenciosa

`-sC` es **exactamente** `--script=default`. Pero la documentación añade un detalle que muerde:

> [!warning]+ `-sC` se ignora si también pasas `--script`
> «Esta opción abreviada se ignora siempre que se especifique al menos un `--script`». <mark style="background: #FF5582A6;">`nmap -sC --script vuln <target>` **no** lanza los scripts `default`</mark> — lanza solo `vuln`, en silencio y sin avisar. Si quieres los dos, pídelos: `--script "default or vuln"`. Es un fallo frecuente que hace creer que se enumeró más de lo que se enumeró.

`-A` sí implica `-sC`, junto con `-sV`, `-O` y `--traceroute`.

# Por qué un script no se ejecuta

La pregunta más común con NSE es «lo lancé y no salió nada». La respuesta está en la **regla** de cada script, una función Lua que devuelve verdadero o falso; <mark style="background: #ADCCFFA6;">la acción solo corre si la regla devuelve verdadero</mark>. Hay cuatro:

| Regla | Cuándo se evalúa | Para qué |
| - | - | - |
| `prerule()` | Una vez, **antes** de escanear ningún host | Descubrimiento propio u operaciones de red previas |
| `hostrule(host)` | Tras cada lote de hosts escaneados, una vez por host | Scripts de host (`-sn` solo ejecuta estos) |
| `portrule(host, port)` | Tras cada lote, por puerto | Scripts de servicio: **el tipo más común** |
| `postrule()` | Una vez, **tras** escanear todos los hosts | Reportar datos ya recogidos |

El detalle que explica el 90 % de los "no salió nada": <mark style="background: #FFB86CA6;">`portrule` solo recibe puertos en estado `open`, `open|filtered` o `unfiltered`</mark>. Un puerto `filtered` no activa ningún script de servicio, hagas lo que hagas. Y la mayoría de los `portrule` comprueban además el nombre del servicio, así que **sin `-sV` muchos scripts no disparan** aunque el puerto esté abierto.

Para forzar un script a correr aunque su regla diga que no, se prefija con `+`:

```shell-session
$ sudo nmap --script +http-title -p8080 <target>   # aunque no detecte 'http' en el 8080
```

Es la salida cuando sabes que detrás del 8080 hay un servidor web pero Nmap lo ha identificado como otra cosa.

# Investigar y depurar scripts

```shell-session
$ nmap --script-help "smb-vuln-*"                   # qué hacen, sin lanzar nada
$ nmap --script-help "default and safe"             # vista previa de una expresión entera
$ sudo nmap --script-trace --script http-title -p80 <target>
```

<mark style="background: #ADCCFFA6;">`--script-help` acepta las mismas especificaciones que `--script`</mark> —nombre, categoría, directorio, expresión o `all`— e imprime nombre, categorías y descripción. Es la forma de saber **qué vas a lanzar antes de lanzarlo**, imprescindible antes de tocar producción.

`--script-trace` imprime toda la comunicación entrante y saliente de los scripts, un nivel por encima de `--packet-trace`: protocolo, origen, destino y datos. Cuando un script devuelve algo raro, es la única manera de ver qué preguntó de verdad.

Para los argumentos:

```shell-session
$ sudo nmap --script http-wordpress-users --script-args http-wordpress-users.limit=50 <target>
$ sudo nmap --script smb-brute --script-args-file argumentos.txt <target>
```

`--script-args-file` admite argumentos separados por coma o por salto de línea, y <mark style="background: #FFB8EBA6;">los de la línea de comandos tienen prioridad sobre los del fichero</mark>.

# Un ejemplo que vale por la explicación

```shell-session
$ sudo nmap 10.129.2.28 -p25 --script banner,smtp-commands

PORT   STATE SERVICE
25/tcp open  smtp
|_banner: 220 inlane ESMTP Postfix (Ubuntu)
|_smtp-commands: inlane, PIPELINING, SIZE 10240000, VRFY, ETRN, STARTTLS, ENHANCEDSTATUSCODES, 8BITMIME, DSN, SMTPUTF8,
```

<mark style="background: #FFB86CA6;">`VRFY` en la lista significa enumeración de usuarios del sistema</mark>: `VRFY root` responde distinto según exista o no la cuenta. `smtp-commands` no "escanea" nada — mantiene una conversación SMTP y pregunta `EHLO`. Ese es el valor de NSE: interroga la lógica del servicio, no la capa de transporte.

# `vuln`, `vulners` y sus límites

```shell-session
$ sudo nmap 10.129.2.28 -p80 -sV --script vuln

| http-enum:
|   /wp-login.php: Possible admin folder
|_  /: WordPress version: 5.3.4
| vulners:
|   cpe:/a:apache:http_server:2.4.29:
|     CVE-2019-0211  7.2  https://vulners.com/cve/CVE-2019-0211
|_    CVE-2017-15715 6.8  https://vulners.com/cve/CVE-2017-15715
```

El `http-enum` que enumera `/wp-login.php` y la versión de WordPress es la puerta a [[01 - Enumeración de WordPress|la enumeración completa del CMS]], y el cruce CVE es ya [[01 - Evaluación de vulnerabilidades|evaluación de vulnerabilidades]] embrionaria.

`vulners` cruza el **CPE** que sacó `-sV` contra la base de vulners.com. Dos límites que hay que decir en voz alta: es un cruce por versión declarada, así que <mark style="background: #FF5582A6;">hereda todos los falsos positivos de un banner sin parchear retro-portado</mark> (Debian y RHEL parchean sin subir el número de versión), y necesita salida a Internet — categoría `external`, que en una red segmentada simplemente no funciona.

> [!warning]+ `vuln`, `exploit`, `brute` y `dos` no son inocuos
> `-sC` es relativamente seguro. `--script vuln`/`exploit`/`brute` **tocan la capa de aplicación**: generan tráfico anómalo, pueden tumbar servicios frágiles y disparan bloqueos de IPS/WAF. `http-enum` solo puede lanzar cientos de peticiones contra un servidor. La categoría `dos` rompe el servicio por diseño. <mark style="background: #FF5582A6;">Y los scripts NSE **no corren en un sandbox**</mark>: un script es código Lua con acceso a la red y al sistema de ficheros, así que un `.nse` de procedencia dudosa es ejecución de código en tu máquina, no en la del objetivo.

# Límites de ejecución desde la 7.992

La 7.992 (15 de octubre de 2026) introdujo límites que cambian cómo se comportan los scripts largos:

- <mark style="background: #ADCCFFA6;">Los hilos de script que corren **más de 5 segundos sin ceder el control** (sin hacer una operación de socket, por ejemplo) **se matan**</mark>.
- Las **asignaciones de memoria por encima de 400 MB lanzan un error**. El changelog no dice que el tope sea por script, solo que la asignación falla.
- El propio changelog avisa de que «los límites concretos pueden cambiar en el futuro».

El contexto es de seguridad, no de rendimiento: la misma versión arregla consumo de memoria sin límite en `rpc.lua`, `drda.lua`, `eigrp.lua` y `msrpctypes.lua`, y bucles de CPU ininterrumpibles en `rdp.lua`, `tn3270.lua` y `ospf.lua` que <mark style="background: #FFB86CA6;">ni `--script-timeout` ni `--host-timeout` lograban cortar</mark>. Práctica: si dependes de scripts largos, usa `--script-timeout` explícito y revisa los resultados parciales, porque ahora un script puede morir a mitad sin que el escaneo falle.

# Enfoque profesional

- **Mantén la base**: `sudo nmap --script-updatedb` tras instalar scripts nuevos; sin ello `script.db` no los conoce y las expresiones por nombre no los encuentran.
- **`nuclei` ha desplazado a `vuln`** para *vuln scanning* real: plantillas comunitarias actualizadas a diario frente a scripts NSE que envejecen. `vulners` sigue valiendo como primer cruce CVE. Ver [[12 - Arsenal de descubrimiento y escaneo]].
- **Ruido**: `brute`/`vuln`/`exploit` son lo más detectable que puede lanzar Nmap — desarrollo en [[11 - Detección y evasión del escaneo]].

> [!info]+ Fuentes
> - Nmap — [NSE Usage](https://nmap.org/book/nse-usage.html) y [Reference Guide: NSE](https://nmap.org/book/man-nse.html): las 14 categorías y su insensibilidad a mayúsculas, que `version` no es seleccionable, la sintaxis de expresiones con precedencia de Lua y comodín `*`, el prefijo `+`, la equivalencia `-sC` ≡ `--script=default` y su anulación por `--script`, `--script-help`, `--script-trace`, `--script-args-file`, las cuatro reglas y los estados de puerto que recibe `portrule`, y que los scripts no corren en un sandbox. Consultado 2026-12-22.
> - Nmap — [changelog](https://nmap.org/changelog.html), entrada **7.992 [2026-10-15]**: total de 620 scripts, el límite de 5 s sin ceder control, el error en asignaciones de más de 400 MB y los arreglos de memoria/CPU que lo motivan. Consultado 2026-12-22.
> - Catálogo completo: [nmap.org/nsedoc](https://nmap.org/nsedoc/index.html).
