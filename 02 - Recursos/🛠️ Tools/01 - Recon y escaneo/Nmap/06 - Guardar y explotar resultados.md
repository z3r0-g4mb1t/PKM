---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Los tres formatos de salida de Nmap, las trampas de --append-output y del stylesheet, y el escaneo diferencial con Ndiff para medir cómo cambia la superficie"
Fecha de actualización: 2026-12-22
Nota previa: "[[05 - Rendimiento y timing]]"
Nota siguiente: "[[07 - Evasión de firewalls, IDS e IPS]]"
Area: "[[Nmap.base|Nmap]]"
---
<mark style="background: #FF5582A6;">Guardar cada escaneo no es opcional en un engagement</mark>: sirve para comparar técnicas, alimentar otras herramientas y, sobre todo, aportar **evidencia** en el informe. Un hallazgo sin el output que lo respalda no existe de cara al cliente. Pero la parte que casi nadie explota es la segunda: la salida de Nmap no es solo un registro, es **la entrada de todo lo que viene después** — y, con dos escaneos, la medida de cómo cambia la superficie del cliente.

# Los tres formatos

| Flag | Extensión | Para qué |
| - | - | - |
| `-oN` | `.nmap` | *Normal*: legible por humanos, igual que la salida en pantalla |
| `-oG` | `.gnmap` | *Greppable*: una línea por host, para `grep`/`awk`. **Deprecado** |
| `-oX` | `.xml` | *XML*: formato máquina, el que consumen las demás herramientas |
| `-oA` | **los tres** | Guarda en todos a la vez con un prefijo común |

```shell-session
$ sudo nmap 10.129.2.28 -p- -oA target
$ ls
target.gnmap  target.nmap  target.xml
```

Sin ruta completa, los ficheros caen en el directorio actual. <mark style="background: #ADCCFFA6;">En la práctica se usa siempre `-oA`</mark>: cuesta lo mismo y te deja los tres para lo que surja. Existe además `-oS` (*ScRipT KIdd|3 oUTpuT*), que es la salida normal pasada por un filtro de l33t-speak; es una broma del proyecto, no un formato.

## Greppable: cómodo, pero deprecado por una razón concreta

El `.gnmap` pone puertos y estados en una línea, lo que lo hace tentador para *scripting*:

```text
Host: 10.129.2.28 () Status: Up
Host: 10.129.2.28 () Ports: 22/open/tcp//ssh///, 25/open/tcp//smtp///, 80/open/tcp//http/// Ignored State: closed (4)
```

La documentación de Nmap lo declara **deprecado** y da el motivo que importa: <mark style="background: #FFB86CA6;">«muchas funciones de Nmap, como la detección de dirección MAC, no se presentan en este formato»</mark>. No es que esté viejo: es que **pierde datos en silencio**. Si parseas `.gnmap`, estás trabajando con un subconjunto del escaneo sin que nada te avise. Para cualquier cosa que no sea un `grep` de usar y tirar, el XML es el formato correcto.

> [!warning]+ `--append-output` y el XML no se llevan
> `--append-output` evita pisar un fichero previo, y con `-oN`/`-oG` funciona bien. Con XML **no**: la documentación avisa de que <mark style="background: #FF5582A6;">«el fichero resultante generalmente no se parseará correctamente hasta que lo arregles a mano»</mark> — porque acabas con varios elementos raíz `<nmaprun>` en un mismo documento, y eso no es XML válido. <mark style="background: #8000E1A6;">Si vas a hacer varias pasadas, usa un prefijo distinto por pasada (`-oA enum_tcp`, `-oA enum_udp`) en vez de apilar en el mismo fichero</mark>. Es el error que te deja sin poder importar nada al final del día.

## XML → informe HTML, y la trampa del stylesheet

El `.xml` estructura todo el escaneo. Con `xsltproc` se convierte en un informe HTML presentable:

```shell-session
$ xsltproc target.xml -o target.html
```

Lo que casi nadie sabe: el XML lleva dentro una directiva que apunta a la hoja de estilo, y **por defecto apunta a una ruta local de tu máquina**:

```xml
<?xml-stylesheet href="file:///usr/local/bin/../share/nmap/nmap.xsl" type="text/xsl"?>
```

Nmap usa la ruta local «por motivos de privacidad» (así abrir el XML no genera una petición a nmap.org que delate tu actividad). <mark style="background: #FF5582A6;">La consecuencia es que, si mandas el `.xml` al cliente o a un compañero, en su máquina no renderiza</mark>. Dos salidas:

- `--webxml` — alias de `--stylesheet https://nmap.org/svn/docs/nmap.xsl`. El XML renderiza en cualquier sitio, a costa de que abrirlo haga una petición saliente a nmap.org.
- `--no-stylesheet` — omite la directiva por completo. Es lo correcto cuando el XML va a una herramienta, no a un navegador.

Lo limpio para entregar es **convertir tú el HTML** con `xsltproc` y adjuntar el HTML, no el XML.

# Lo que el XML tiene y los otros formatos no

```xml
<port protocol="tcp" portid="445">
  <state state="open" reason="syn-ack" reason_ttl="53"/>
  <service name="microsoft-ds" product="Windows Server 2019" method="probed" conf="10"/>
</port>
```

Dos atributos que valen oro y que no aparecen en `-oN` salvo que pidas `--reason`:

- **`reason`** — *por qué* Nmap concluyó ese estado: `syn-ack`, `reset`, `no-response`, `admin-prohibited`. Distingue un puerto cerrado por el host de uno filtrado por un dispositivo intermedio. Es el dato que convierte "está cerrado" en "hay un firewall".
- **`reason_ttl`** — el TTL del paquete de respuesta. La documentación lo muestra en sus ejemplos pero **no lo define**; su utilidad operativa es la comparación: <mark style="background: #8000E1A6;">si el 80 responde con `reason_ttl="53"` y el 445 con `reason_ttl="59"`, las dos respuestas vienen de dispositivos distintos</mark> — alguien está contestando por el host, normalmente un firewall o un balanceador. Seis saltos de diferencia no es ruido.

`--reason` se activa solo con `-d`, y <mark style="background: #FFB8EBA6;">los motivos se guardan en el XML aunque no pidas el flag</mark>. O sea: el dato ya está ahí, solo hay que mirarlo.

# Escaneo diferencial con Ndiff

Aquí está la capacidad que el 90 % de la gente no usa. <mark style="background: #ADCCFFA6;">`ndiff` compara dos XML de Nmap e imprime las diferencias</mark>: estados de host (*up* → *down*), estados de puerto (*open* → *closed*), versiones de servicio de `-sV`, coincidencias de SO de `-O` y salida de scripts.

```shell-session
$ sudo nmap -F 10.129.2.0/24 -oX base.xml          # línea base
# ... días después ...
$ sudo nmap -F 10.129.2.0/24 -oX ahora.xml
$ ndiff base.xml ahora.xml
$ ndiff -v base.xml ahora.xml                       # incluye también lo que NO cambió
$ ndiff --xml base.xml ahora.xml > diff.xml         # para consumir desde un script
```

La salida de texto es un *diff* unificado: `-` para lo que solo estaba en el primer escaneo, `+` para lo que solo está en el segundo. Toma **exactamente dos ficheros XML** (no acepta `-oN`).

Y lo que lo hace automatizable: **devuelve código de salida 0 si los escaneos son idénticos, 1 si difieren y 2 si hubo un error de ejecución**. Eso permite un chequeo que avisa solo cuando algo cambió:

```bash
nmap -F 10.129.2.0/24 -oX "scan-$(date +%F).xml"
if ! ndiff scan-prev.xml "scan-$(date +%F).xml" > "diff-$(date +%F)"; then
    echo "La superficie cambió" | mail -s "Cambio en el alcance" operador@equipo
fi
```

Tres usos reales en un engagement:

| Situación | Qué te dice el diff |
| - | - |
| **Verificar remediación** | El cliente dice que cerró el 3389. Un `ndiff` entre el escaneo de la semana 1 y el de la retest lo prueba o lo desmiente, con evidencia objetiva |
| **Detectar al defensor** | Si a mitad de operación aparecen puertos cerrados que antes estaban abiertos, o tu propio acceso desaparece, <mark style="background: #FF5582A6;">el SOC te ha visto y está respondiendo</mark> |
| **Cambio no anunciado** | Un host nuevo o un servicio nuevo en mitad del test es alcance que nadie te comunicó — y una conversación que hay que tener antes de tocarlo |

# Higiene de evidencia

- **Nombra por objetivo y fase**: `enum_dmz_tcp`, `enum_dmz_udp`, `retest_dmz_tcp`. El nombre debe decir qué contiene sin abrirlo.
- **Sella la integridad**: `sha256sum *.xml > SHA256SUMS` al cerrar cada jornada. Si el informe acaba en una disputa, un hash fechado es la diferencia entre evidencia y una captura de pantalla.
- **`--resume` funciona desde los tres formatos** (normal, greppable y XML), no solo desde `.gnmap`. Un escaneo largo interrumpido se retoma con `nmap --resume target.xml`.
- **Importa al registro del engagement**: `db_import target.xml` en [[Metasploit.base|Metasploit]] puebla `hosts`/`services`; Faraday y DefectDojo consumen el mismo XML. Ver [[12 - Arsenal de descubrimiento y escaneo]].

# Explotar la salida en el pipeline

```shell-session
# IPs vivas a un segundo escaneo dirigido
$ sudo nmap 10.129.2.0/24 -sn -oG - | awk '/Up$/{print $2}' > live.txt
$ sudo nmap -iL live.txt -sCV -oA enum

# Puertos abiertos de un host, re-escaneados con scripts (desde XML, no desde gnmap)
$ ports=$(xmlstarlet sel -t -v '//port[state/@state="open"]/@portid' -n target.xml | paste -sd,)
$ sudo nmap 10.129.2.28 -p"$ports" -sCV -oA target_deep
```

> [!info]+ Fuentes
> - Nmap — [Output formats](https://nmap.org/book/output.html) y [Reference Guide: Output](https://nmap.org/book/man-output.html): deprecación de `-oG` y la pérdida de la detección de MAC, el aviso de `--append-output` sobre XML, `--webxml`/`--no-stylesheet` y la ruta local por defecto, `--reason` y su almacenamiento automático en XML, y que `--resume` acepta los tres formatos. Consultado 2026-12-22.
> - Nmap — [Ndiff Reference Guide](https://nmap.org/book/ndiff-man.html): dos XML como entrada, opciones `-v`/`--text`/`--xml`, qué diferencias detecta y los códigos de salida 0/1/2. Consultado 2026-12-22.
> - Nmap — [XML output format](https://nmap.org/book/output-formats-xml-output.html): estructura de `<state>` con `reason` y `reason_ttl`. La interpretación del TTL discrepante como indicio de un dispositivo intermedio es operativa; la documentación muestra el atributo pero no lo define.
