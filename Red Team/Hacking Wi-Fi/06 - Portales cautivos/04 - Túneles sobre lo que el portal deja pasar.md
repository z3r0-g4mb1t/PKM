---
tags:
  - Wi-Fi/Portales-Cautivos
  - Evasion
Descripción: "Sacar tráfico por el DNS y el ICMP que ningún portal puede cerrar: montaje de iodine con cifras reales de rendimiento, y por qué el número de saltos manda"
Fecha de actualización: 2026-12-16
Nota previa: "[[03 - Secuestro de la sesión de un cliente]]"
Nota siguiente: "[[05 - Ataques directos a la aplicación del portal]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Un portal cautivo tiene un problema estructural: <mark style="background: #ADCCFFA6;">necesita que el DNS funcione antes de autenticar, porque si no el cliente no puede ni resolver el nombre del propio portal</mark>. Eso deja abierto un canal de datos bidireccional que no se puede cerrar sin romper el servicio.

Tunelizar por ahí es lento, ruidoso en los registros y perfectamente funcional.

# Cómo cabe una conexión en el DNS

```mermaid
graph LR
    A["Cliente<br/>iodine"] -->|"Consulta:<br/>&lt;datos&gt;.t1.midominio.net"| B["Resolvedor<br/>del portal"]
    B -->|"Recursión"| C["DNS autoritativo<br/>= iodined"]
    C -->|"Respuesta con<br/>datos codificados"| B
    B -->|"Respuesta"| A
```

Los datos de subida van en el **nombre consultado** y los de bajada en la **respuesta**. El portal ve consultas DNS normales a un dominio que no conoce y las reenvía, porque eso es lo que hace un resolvedor.

| Límite del protocolo | Consecuencia |
| -------------------- | ------------ |
| Nombre completo: **255 caracteres** | Techo del ancho de banda de subida |
| Cada etiqueta: **63 caracteres** | Hay que trocear |
| Una consulta por paquete | La subida va a golpes pequeños |
| El dominio propio resta espacio | <mark style="background: #FFB86CA6;">El dominio debe ser **lo más corto posible**</mark> |

La última fila es la optimización que más rinde y la que nadie aplica: el README de `iodine` lo dice explícitamente —*"your domain name and subdomain should be as short as possible to allow maximum upstream throughput"*—. Un `t1.ab.cd` deja mucho más espacio útil por consulta que un `tunnel.midominioparapentesting.com`.

# Montaje de `iodine`

**Servidor** (necesita una IP pública y un subdominio delegado):

```shell-session
$ ./iodined -f -c -P contrasena 192.168.99.1 t1.midominio.net
```

En el DNS del dominio hay que delegar el subdominio al servidor:

```text
t1       IN  NS    t1ns.midominio.net.
t1ns     IN  A     203.0.113.10
```

**Cliente**:

```shell-session
$ ./iodine -f -P contrasena t1.midominio.net
```

| Opción | Qué hace |
| ------ | -------- |
| `-f` | Primer plano; imprescindible para depurar |
| `-P <pass>` | Contraseña; si no, la pide por teclado |
| `-c` (servidor) | Recomendada *"if there is a chance you'll be using an iodine tunnel from unexpected environments"* |
| `-r` (cliente) | **Fuerza** el túnel DNS aunque el UDP crudo sea posible |
| `-T` | Fuerza el tipo de consulta (`null`, `private`, `txt`, `srv`…) |
| `-m`, `-M` | Fijan el tamaño de fragmento de bajada y de subida |
| `-b`, `-p` | Para convivir con un DNS ya instalado en el servidor |

> [!success]+ `iodine` detecta solo si hay un atajo mejor
> El README: *"it may also happen that **any** traffic is allowed to the DNS port (53 UDP) of any computer. Iodine will detect this, and switch to raw UDP tunneling if possible."*
>
> <mark style="background: #8000E1A6;">Eso significa que arrancar `iodine` es, de paso, una prueba del egress</mark>: si entra en modo crudo, el portal permite UDP arbitrario al puerto 53 de cualquier host, lo que es un hallazgo mucho más grave que el túnel en sí. Para medir el canal DNS puro hay que forzarlo con `-r`.

# El rendimiento real, con cifras

Las medidas del propio proyecto, en modo *lazy* y con codificación Base128 de subida:

| Camino del cliente al servidor | Bajada | Subida | RTT medio |
| ------------------------------ | ------ | ------ | --------- |
| Vía el relay DNS del **AP** | 43,6 kbit/s | 131,0 kbit/s | ~28 ms |
| Vía un **servidor intermedio** | 48,0 kbit/s | 305,8 kbit/s | ~27 ms |
| Directo al **DNS del operador** | 56,7 kbit/s | 367,0 kbit/s | ~21 ms |
| Igual, pero con `-Ttxt -Obase64` | 56,7 kbit/s | 174,7 kbit/s | — |

<mark style="background: #FF5582A6;">La lectura es contraintuitiva: cuantos menos saltos de relay DNS, casi el triple de ancho de banda</mark>. El relay del propio AP es el peor camino, y es el que se usa por defecto si no se especifica nada. Si el reconocimiento mostró que se puede consultar un resolvedor externo, hay que dárselo explícitamente como primer argumento.

Y el tipo de consulta importa casi tanto: `NULL` y `PRIVATE` dan la mayor bajada —*"expected to provide the largest downstream bandwidth"*, con `PRIVATE` usando el valor 65399 del rango de uso privado—, mientras que `TXT` con base64 se queda a menos de la mitad. Se autodetecta, pero conviene probar alternativas con `-T` cuando el relay se porta mal.

| Qué cabe en ese ancho de banda | Viable |
| ------------------------------ | ------ |
| SSH interactivo | **Sí**, cómodamente |
| Túnel SOCKS para navegar texto | Sí, con paciencia |
| Canal de C2 | Sí; es su uso clásico |
| Exfiltrar unos megabytes | Sí, en minutos |
| Vídeo, o un `scp` grande | No |

> [!important]+ El túnel es sólo IPv4 por dentro
> *"The data inside the tunnel is IPv4 only."* El servidor sí escucha en IPv4 e IPv6 para las consultas, y el cliente puede usar resolvedores IPv6, pero lo que viaja por el túnel no puede ser IPv6. Es un detalle que rompe planes cuando el objetivo interior sólo tiene dirección IPv6.

# ICMP, cuando el DNS está cerrado

Si el portal filtra el DNS pero deja pasar `ping` —combinación más común de lo que parece—, el canal es ICMP:

```shell-session
# Servidor
$ sudo ptunnel-ng -r10.0.0.1 -R22

# Cliente: expone el 2222 local contra el 22 del destino, por ICMP
$ sudo ptunnel-ng -p203.0.113.10 -l2222 -r10.0.0.1 -R22
```

| Herramienta | Estado |
| ----------- | ------ |
| `utoni/ptunnel-ng` | Push 2024-11-27, 645 ★ — el mantenido |
| `DhavalKapil/icmptunnel` | Push **2022-04-12**, 3,2k ★ — abandonado |

<mark style="background: #FFB8EBA6;">El tamaño del `ping` que el portal acepta decide si esto sirve</mark>: un túnel con 56 bytes de carga útil es inusable. Hay que comprobarlo en el reconocimiento con `ping -s 1400` → [[01 - Reconocimiento del jardín vallado]].

# Estado de las herramientas

| Herramienta | Última actividad | ★ | Papel |
| ----------- | ---------------- | - | ----- |
| `yarrick/iodine` | **2026-12-11** | 8,1k | El estándar del túnel DNS |
| `iagox86/dnscat2` | 2024-03-14 | 4,0k | Orientado a C2, no a túnel IP |
| `utoni/ptunnel-ng` | 2024-11-27 | 645 | Túnel ICMP mantenido |
| `DhavalKapil/icmptunnel` | 2022-04-12 | 3,3k | Abandonado |

`iodine` es el único de los cuatro con desarrollo activo en 2026, y la diferencia con `dnscat2` conviene tenerla clara: <mark style="background: #ADCCFFA6;">`iodine` levanta una **interfaz de red** y tuneliza IP; `dnscat2` da una **sesión de comando** y transferencia de ficheros</mark>. Para saltarse un portal y navegar, `iodine`; para control remoto de un host, `dnscat2`.

# Lo que ve el defensor

| Señal | Por qué delata |
| ----- | -------------- |
| **Volumen** de consultas a un solo dominio | Miles por minuto donde debería haber decenas |
| Longitud de los nombres consultados | Cercana a los 255 caracteres de forma sistemática |
| Entropía alta en las etiquetas | Base32/Base64 no parece un nombre de host |
| Tipos `NULL` o `PRIVATE` | Un cliente normal nunca los pide |
| Un cliente no autenticado que consulta mucho | El portal registra cada consulta |

<mark style="background: #FF5582A6;">El tipo de registro `NULL` es la firma más limpia que existe</mark>: no tiene ningún uso legítimo en una red de cliente, así que una sola consulta de ese tipo basta para alertar. Forzar `-Ttxt` baja el rendimiento a la mitad pero se mezcla con tráfico real.

La detección y la evasión del túnel DNS en general —umbrales, entropía, listas de dominios— están desarrolladas en [[03 - DNS tunneling y multiplexado de C2]] y en [[08 - Cómo te ve el defensor]].

# Recomendación para el informe

Cuándo esta familia es la que toca, y cuándo ya no merece la pena, lo decide [[09 - Playbook del bypass de portales cautivos]].

| Medida | Efecto |
| ------ | ------ |
| **Resolver sólo el dominio del portal** antes de autenticar | Cierra el túnel DNS |
| Bloquear ICMP saliente a hosts externos sin autenticar | Cierra el túnel ICMP |
| Limitar la tasa de consultas DNS por cliente no autenticado | Lo hace inútil aunque funcione |
| Alertar por tipos de registro inusuales | Detección barata |
| Caducar las sesiones por volumen, no sólo por tiempo | Reduce la ventana |

La primera es la única estructural y casi nadie la aplica: <mark style="background: #8000E1A6;">un resolvedor que sólo responda al dominio del portal y devuelva `NXDOMAIN` para todo lo demás mata la familia entera de ataques</mark>, y no rompe el portal.

> [!info]+ Fuentes de esta nota
> Comandos, opciones, límites del protocolo, la detección automática de UDP crudo, la restricción a IPv4 dentro del túnel y **la tabla de rendimiento con sus cifras**, del [README de `yarrick/iodine`](https://github.com/yarrick/iodine), consultado el 2026-12-16; las medidas corresponden a la "Situation 1" de su sección de rendimiento, en modo *lazy* con `iodine -M255` e `iodined -m1130`. Fechas de último *push* y estrellas de los cuatro repositorios, de la API de GitHub el 2026-12-16. Uso de `ptunnel-ng`, de su propio README.
