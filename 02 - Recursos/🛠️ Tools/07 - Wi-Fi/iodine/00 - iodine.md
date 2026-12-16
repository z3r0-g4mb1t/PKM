---
tags:
  - Wi-Fi
  - Evasion
  - Tipo/Introduccion
Descripción: "El túnel IP sobre DNS: montaje completo, las cifras reales de rendimiento de su propia documentación y por qué el número de saltos manda más que nada"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[iodine.base|iodine]]"
---

<mark style="background: #ADCCFFA6;">`iodine` levanta una **interfaz de red** tunelizada sobre consultas DNS</mark>. No es un canal de comandos ni un C2: es una interfaz `dns0` con su IP, por la que pasa tráfico IP arbitrario. Esa distinción es la que decide cuándo se usa y cuándo se usa otra cosa.

| | |
| - | - |
| Repositorio | [`yarrick/iodine`](https://github.com/yarrick/iodine) |
| Último *push* | **2026-12-11** |
| Estrellas | 8 057 |
| Binarios | `iodined` (servidor), `iodine` (cliente) |
| Por dentro del túnel | <mark style="background: #FFB86CA6;">Sólo IPv4</mark> |

# Montaje

**Requisitos previos**: una IP pública y un subdominio delegado al servidor.

```text
t1       IN  NS    t1ns.midominio.net.
t1ns     IN  A     203.0.113.10
```

**Servidor**:

```shell-session
$ ./iodined -f -c -P contrasena 192.168.99.1 t1.midominio.net
```

**Cliente**:

```shell-session
$ ./iodine -f -P contrasena t1.midominio.net
$ ping 192.168.99.1    # comprobación
```

| Opción | Qué hace |
| ------ | -------- |
| `-f` | Primer plano; imprescindible para depurar |
| `-P <pass>` | Contraseña; si no, la pide por teclado |
| `-c` (servidor) | Recomendada *"if there is a chance you'll be using an iodine tunnel from unexpected environments"* |
| `-r` (cliente) | **Fuerza** el túnel DNS aunque el UDP crudo sea posible |
| `-T` | Fuerza el tipo de consulta (`null`, `private`, `txt`, `srv`…) |
| `-m` / `-M` | Tamaño de fragmento de bajada / de subida |
| `-I` | Intervalo de los *ping* de mantenimiento |
| `-b` / `-p` | Para convivir con un DNS ya instalado en el servidor |
| `-4` / `-6` | Escuchar sólo en un protocolo |

Si no se da el primer argumento, usa el DNS del sistema. Si se le da la dirección del propio `iodined`, va directo.

# La detección automática que es, de paso, una prueba

> [!success]+ Si entra en modo crudo, el hallazgo es más grave que el túnel
> Su README: *"it may also happen that **any** traffic is allowed to the DNS port (53 UDP) of any computer. Iodine will detect this, and switch to raw UDP tunneling if possible."*
>
> <mark style="background: #8000E1A6;">Arrancar `iodine` es una prueba del egress</mark>: si conmuta a UDP crudo, la red permite tráfico UDP arbitrario al puerto 53 de cualquier host, lo que es una fuga mucho mayor que el túnel DNS. Para medir el canal DNS puro hay que forzarlo con `-r`.

# El rendimiento real

Cifras de su propia sección de medidas, en modo *lazy*, codificación Base128 de subida, `iodine -M255` e `iodined -m1130`:

| Camino del cliente al servidor | Bajada | Subida | RTT medio |
| ------------------------------ | ------ | ------ | --------- |
| Vía el relay DNS del **AP** | 43,6 kbit/s | 131,0 kbit/s | ~28 ms |
| Vía un **servidor intermedio** | 48,0 kbit/s | 305,8 kbit/s | ~27 ms |
| Directo al **DNS del operador** | 56,7 kbit/s | 367,0 kbit/s | ~21 ms |
| Igual, con `-Ttxt -Obase64` | 56,7 kbit/s | 174,7 kbit/s | — |

<mark style="background: #FF5582A6;">Cuantos menos saltos de relay DNS, casi el triple de ancho de banda</mark>. El relay del propio AP es el peor camino, y es el que se usa por defecto si no se especifica el primer argumento. Si el reconocimiento mostró que se puede consultar un resolvedor externo, hay que dárselo explícitamente.

| Tipo de consulta | Bajada |
| ---------------- | ------ |
| `NULL` y `PRIVATE` | *"expected to provide the largest downstream bandwidth"* |
| `TXT` con base64 | Menos de la mitad |

`PRIVATE` usa el valor **65399** del rango de uso privado. El tipo se autodetecta, pero su README recomienda probar alternativas con `-T` *"especially when the autodetected choice"* da problemas con relays poco fiables.

# Las optimizaciones que de verdad cuentan

| Medida | Ganancia |
| ------ | -------- |
| **Dominio lo más corto posible** | Directa: resta menos de los 255 caracteres |
| Dárselo a un resolvedor con menos saltos | Hasta el triple de bajada |
| Forzar el fragmento con `-m` | *"To force a specific value (and speed things up)"* |
| Generar tráfico de subida si se atasca | *"keypress, ping"* recupera antes |
| `-I1` si se pierden respuestas a menudo | Más reactivo, más ruidoso |

<mark style="background: #FFB8EBA6;">La primera es la que nadie aplica</mark>: *"your domain name and subdomain should be as short as possible to allow maximum upstream throughput"*. Un `t1.ab.cd` deja mucho más espacio útil por consulta que un `tunnel.midominiolargo.com`.

El modo *lazy* —que el servidor espere a la siguiente consulta antes de responder a la anterior— *"greatly improves (interactive) performance and latency"* y permite bajar los *ping* a intervalos de cuatro segundos por defecto.

# `iodine` frente a `dnscat2`

| | `iodine` | `dnscat2` |
| - | -------- | --------- |
| Qué levanta | **Interfaz de red**, tuneliza IP | Sesión de comandos |
| Último *push* | **2026-12-11** | 2024-03-14 |
| Para qué | Navegar, SSH, SOCKS, cualquier IP | Control remoto, ficheros |
| Requiere | Subdominio delegado propio | Lo mismo |

Para saltarse un portal cautivo y tener conectividad, `iodine`. Para controlar un host comprometido, `dnscat2` → [[03 - DNS tunneling y multiplexado de C2]].

# Lo que delata el túnel

| Señal | Nota |
| ----- | ---- |
| **Volumen** de consultas a un solo dominio | La más fuerte |
| Longitud sistemática cercana a 255 caracteres | Inconfundible |
| Entropía alta en las etiquetas | Base32/Base128 no parece un hostname |
| **Tipo `NULL` o `PRIVATE`** | <mark style="background: #FF5582A6;">Sin uso legítimo en una red de cliente</mark> |

Forzar `-Ttxt` reduce el rendimiento a la mitad pero se mezcla con tráfico real. La evasión completa está en [[07 - Detección y evasión en redes con portal]], y el uso dentro de un bypass de portal en [[04 - Túneles sobre lo que el portal deja pasar]].

> [!info]+ Fuentes de esta nota
> Comandos, opciones, la detección automática de UDP crudo, la restricción a IPv4 dentro del túnel, los consejos de optimización, la descripción del modo *lazy* y **la tabla de rendimiento con sus cifras** (sección "Situation 1"), del [README de `yarrick/iodine`](https://github.com/yarrick/iodine), consultado el 2026-12-16. Último *push* y estrellas de `iodine` y `dnscat2`, de la API de GitHub la misma fecha.
