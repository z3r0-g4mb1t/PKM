---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
  - Tipo/Introduccion
Descripción: "Un escáner que sigue la filosofía UNIX: cada escaneo es un filtro que lee JSONL y escribe JSONL, con la caché de vecinos como artefacto explícito"
Fecha de actualización: 2026-12-22
Nota previa:
Nota siguiente: "[[01 - Tipos de escaneo con sx]]"
Area: "[[sx.base|sx]]"
---

<mark style="background: #ADCCFFA6;">`sx` es un escáner de red en Go construido con filosofía UNIX: cada tipo de escaneo es un subcomando que lee de `stdin`, escribe JSONL a `stdout` y se encadena con tuberías</mark>. Su autor lo presenta como *«el escáner de red más rápido con código limpio y simple»* y afirma ser **30 veces más rápido que Nmap** (cifra del proyecto, no verificada de forma independiente).

Es la herramienta menos conocida de este arsenal y merece un hueco por dos razones muy concretas que ninguna de las otras cubre:

1. **Trae los escaneos TCP "raros"** —`FIN`, `NULL`, `Xmas` y combinaciones arbitrarias de flags— que masscan y ZMap **no tienen en absoluto** y que siguen siendo la vía de sondeo de firewall más útil que queda ([[02 - Evasión de firewalls y detección con sx]]).
2. **Su limitación de ritmo es fraccionaria**: `--rate 1/5s` significa *un paquete cada cinco segundos*. Ningún otro escáner del lote expresa el *low-and-slow* con esa naturalidad.

# La caché de vecinos como artefacto

Es su decisión de diseño más característica y la que más desconcierta al principio. La documentación la llama *neighbor cache*, y el matiz importa: no es solo ARP, también contiene entradas IPv6 producidas por `sx ndp` o `sx icmp discover`.

Los escaneos de nivel superior (TCP, UDP) **necesitan** esa caché: un fichero JSONL con el mapeo IP → MAC → fabricante. No se genera sola en cada ejecución; se produce una vez y se reutiliza:

```shell-session
$ sudo sx arp 192.168.0.1/24 --json | tee arp.cache
{"ip":"192.168.0.1","mac":"00:11:22:33:44:55","vendor":"Cisco Systems"}
{"ip":"192.168.0.171","mac":"aa:bb:cc:dd:ee:ff","vendor":"Dell Inc."}

$ cat arp.cache | sudo sx tcp -p 1-65535 192.168.0.171
$ sudo sx tcp -a arp.cache -p 22,443 192.168.0.171
```

El propio README contrasta el enfoque con el del resto: *«a diferencia de nmap y otros escáneres que resuelven implícitamente las direcciones de nivel de enlace antes del escaneo real, `sx` usa explícitamente una caché de vecinos»*.

<mark style="background: #8000E1A6;">La consecuencia práctica es mejor que la justificación</mark>: separar el descubrimiento L2 del escaneo L3+ convierte el inventario de la red en un **artefacto reutilizable y versionable**. En un engagement interno haces el ARP una vez, lo guardas como evidencia (con fabricantes incluidos, que ya te dicen si hay impresoras, cámaras o equipo de red) y todos los escaneos posteriores parten de ese mismo inventario conocido.

> [!important]+ Eso lo orienta a la red local
> Todos los ejemplos de la documentación operan sobre segmentos L2 propios (`192.168.0.1/24`). Es coherente con el diseño: si construyes tramas Ethernet a mano necesitas la MAC de destino, y para un objetivo remoto esa MAC es la del router, no la del host. <mark style="background: #FFB8EBA6;">`sx` brilla en la red interna del cliente</mark> —donde el descubrimiento de vecinos es exactamente lo que quieres— y no es la herramienta para escanear Internet: para eso están [[00 - Introducción a masscan y el escaneo stateless|masscan]] y [[00 - Introducción a ZMap y el escaneo a escala de Internet|ZMap]].

# Todo es JSONL

```shell-session
$ sudo sx arp --json 192.168.0.1/24
$ cat arp.cache | sudo sx tcp --json -p 22,443 192.168.0.171
$ cat arp.cache | sudo sx udp --json -p 53 192.168.0.171
```

Una línea JSON por resultado, emitida en cuanto se conoce. Eso permite dos cosas que los formatos por fichero no:

- **Encadenar en streaming** con `jq`, `tee` o cualquier consumidor, sin esperar a que el escaneo termine.
- **Realimentar**: la salida de un escaneo es entrada válida del siguiente (`-f fichero.jsonl`), así que el pipeline se construye sin *scripts* de conversión por el medio.

```shell-session
$ cat arp.cache | sudo sx tcp --json -p 1-65535 192.168.0.171 \
    | jq -r 'select(.flags=="sa") | "\(.ip):\(.port)"'
```

## Escaneo continuo

```shell-session
$ sudo sx arp 192.168.0.1/24 --live 10s --json | tee arp.cache
$ while true; do sudo sx tcp -p 1-65535 -a arp.cache -f arp.cache; sleep 30; done
```

`--live` mantiene el escaneo ARP corriendo y va emitiendo hosts según aparecen. Combinado con el bucle, da un **monitor de red**: detecta equipos que se conectan y los escanea al vuelo. En un engagement largo eso sirve para pillar el portátil del administrador cuando llega por la mañana, o el servidor que solo se enciende para el backup nocturno.

# Frente al resto del arsenal

| | `sx` | masscan | ZMap | RustScan |
| --- | --- | --- | --- | --- |
| **Paquetes crudos** | Sí | Sí | Sí | No (sockets del SO) |
| **FIN / NULL / Xmas / flags libres** | **Sí** | No | No | No |
| **Descubrimiento de vecinos L2** | **Sí, de primera clase** (ARP + NDP) | No | No | No |
| **Rate fraccionario** (`1/5s`) | **Sí** | No (`--rate` ≥ 1 pps) | No | No |
| **Salida en streaming JSONL** | **Sí** | JSON al final | CSV/JSON | Texto |
| **IPv6** | Sí **en `master`**, no en v0.6.0 | Sí | Sí (`zmapv6`) | Sí |
| **Escala de Internet** | No | Sí | Sí | No |

> [!warning]+ Herramienta de nicho, no sustituto
> `sx` no reemplaza a nada del arsenal: complementa. Su ecosistema es minúsculo comparado con el de Nmap y no hace *fingerprinting* de versión. Úsalo por lo que hace bien: descubrimiento de vecinos, escaneos de flags exóticos y ritmos ridículamente bajos.

> [!important]+ El IPv6 está en `master`, no en la release — compruébalo antes de concluir nada
> Es el mismo desfase que en [[00 - Introducción a masscan y el escaneo stateless|masscan]], y conviene medirlo bien. El README de la etiqueta **v0.6.0 (2026-06-11) no menciona IPv6 en absoluto**; el de `master` (último commit **2026-08-12**) documenta `sx ndp`, `sx icmp discover`, escaneo dual-stack de ICMP/TCP/UDP/SOCKS5 y los campos `--hop-limit`, `--next-header`, `--payload-length`, `--icmpv6-type` e `--icmpv6-code`. <mark style="background: #FF5582A6;">Si instalaste el binario de la release, no tienes IPv6</mark> — y en una red dual-stack eso significa ver media superficie, normalmente la mitad peor protegida. Verificado el 2026-12-22 comparando `README.md` en `v0.6.0` y en `master`.

> [!info]+ Estado del proyecto (re-verificado 2026-12-22 contra la API de GitHub)
> Último *release* **v0.6.0 (2026-06-11)**, último commit en `master` **2026-08-12**, ~1.500 estrellas, repositorio `v-byte-cpu/sx`. Activo pero pequeño: un solo mantenedor principal. La lista real de subcomandos de **tu** binario sale de `sx --help`; la documentación de `master` cubre `arp`, `ndp`, `tcp`, `udp`, `icmp` (con el subcomando `discover`) y `socks`.

> [!info]+ Fuente
> [README de sx](https://github.com/v-byte-cpu/sx) en `master`, consultado el 2026-12-22 — filosofía de diseño, caché de vecinos (ARP + NDP + `icmp discover`), salida JSONL, `--live`, sintaxis fraccionaria de `--rate`, `--exclude` y todos los ejemplos citados. El contraste de soporte IPv6 se hizo contra [`README.md` en la etiqueta v0.6.0](https://github.com/v-byte-cpu/sx/blob/v0.6.0/README.md).

> [!info]+ El nicho real de sx
> El valor de sx no es la velocidad, es la **componibilidad**: un subcomando por tipo de escaneo, con stdin/stdout, para encadenar en pipes de Unix. Donde no lo alcanza ninguna de las demás es en ARP sobre el segmento local y en escaneo a través de SOCKS. Ver [[01 - Descubrimiento de hosts - L2, L3 y L4]] y [[12 - Arsenal de descubrimiento y escaneo]].
