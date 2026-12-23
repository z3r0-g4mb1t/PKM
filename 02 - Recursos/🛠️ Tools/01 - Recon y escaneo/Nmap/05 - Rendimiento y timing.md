---
tags:
  - Pentesting/Enumeracion
  - Escaneo/Redes
  - Linux
Descripción: "Las palancas reales del tiempo en Nmap: hostgroup frente a paralelismo, el scan-delay que Nmap sube solo al detectar rate limiting, y por qué ir más rápido puede tardar más"
Fecha de actualización: 2026-12-22
Nota previa: "[[04 - Nmap Scripting Engine (NSE)]]"
Nota siguiente: "[[06 - Guardar y explotar resultados]]"
Area: "[[Nmap.base|Nmap]]"
---
El **rendimiento importa cuando escaneas una red grande o con poco ancho de banda**. Nmap deja controlar cada palanca del tiempo: agresividad global (`-T <0-5>`), paralelismo (`--min-parallelism`), timeouts (`--max-rtt-timeout`), tasa de paquetes (`--min-rate`) y reintentos (`--max-retries`). <mark style="background: #FF5582A6;">Todo ajuste de velocidad es un intercambio: más rápido casi siempre significa menos preciso o más ruidoso</mark>.

# Timeouts (RTT)

Cada paquete tarda un *Round-Trip-Time* en volver. Nmap arranca con un *timeout* inicial alto (**1000 ms** por defecto, `--initial-rtt-timeout`) y lo adapta, con un suelo de 100 ms (`--min-rtt-timeout`) y un techo de 10 s (`--max-rtt-timeout`):

```shell-session
$ sudo nmap 10.129.2.0/24 -F                                          # 256 hosts, top 100
... scanned in 39.44 seconds  (10 hosts up)

$ sudo nmap 10.129.2.0/24 -F --initial-rtt-timeout 50ms --max-rtt-timeout 100ms
... scanned in 12.29 seconds  (8 hosts up)
```

> [!warning]+ Acelerar tiene coste
> El escaneo optimizado tardó **un cuarto** del tiempo… pero encontró **2 hosts menos**. Un `--initial-rtt-timeout` demasiado corto hace que hosts lentos (o con latencia real) no lleguen a responder a tiempo y se den por muertos. En redes reales con latencia variable, timeouts agresivos = falsos negativos.

# Reintentos (`--max-retries`)

Si un puerto no responde, Nmap reintenta hasta `--max-retries` veces (**10 por defecto**). Bajarlo a `0` significa "un intento y a otra cosa":

```shell-session
$ sudo nmap 10.129.2.0/24 -F | grep "/tcp" | wc -l            # 23 puertos
$ sudo nmap 10.129.2.0/24 -F --max-retries 0 | grep "/tcp" | wc -l   # 21 puertos
```

Otra vez el mismo patrón: <mark style="background: #FFB8EBA6;">acelerar puede hacerte perder información</mark> (2 puertos que solo respondieron al reintento).

# Tasa de paquetes (`--min-rate`)

Si conoces el ancho de banda (típico en una caja blanca donde te han *whitelisteado*), `--min-rate` fuerza un mínimo de paquetes por segundo. <mark style="background: #FF5582A6;">Aquí sí ganas tiempo sin perder resultados</mark>:

```shell-session
$ sudo nmap 10.129.2.0/24 -F -oN tnet.default            # scanned in 29.83s
$ sudo nmap 10.129.2.0/24 -F -oN tnet.minrate300 --min-rate 300   # scanned in 8.67s
```

Ambos encontraron los mismos 23 puertos, pero el segundo tardó menos de un tercio. <mark style="background: #FFB8EBA6;">`--min-rate` es hoy la palanca de velocidad preferida en escaneos autorizados</mark>: predecible y sin sacrificar cobertura si el enlace aguanta.

# Plantillas de timing (`-T 0-5`)

Cuando no puedes calcular los valores a mano (caja negra), Nmap trae seis perfiles preconfigurados. El desarrollador ya eligió los `--min-rtt`, paralelismo y delays de cada uno:

| **Plantilla** | **Nombre** | **Uso**                                                      |
| ------------- | ---------- | ------------------------------------------------------------ |
| `-T0`         | paranoid   | Evasión de IDS extrema: serializa sondas, delays de minutos. |
| `-T1`         | sneaky     | Evasión: lento, sondas espaciadas.                           |
| `-T2`         | polite     | Reduce carga sobre el objetivo.                              |
| `-T3`         | normal     | **Por defecto**.                                             |
| `-T4`         | aggressive | El *de facto* en pentest autorizado: rápido y razonable.     |
| `-T5`         | insane     | Máxima velocidad; pierde precisión y puede tumbar hosts.     |

Los valores concretos que mueve cada plantilla (los más relevantes, [doc oficial](https://nmap.org/book/man-performance.html)):

| **Plantilla** | **Delay entre sondas**                         | **initial-RTT** | **max-RTT** | **max-retries** | **Extra**                                       |
| --------- | ------------------------------------------ | ----------- | ------- | ----------- | ------------------------------------------- |
| `-T0`     | **5 min** (serializado, 1 puerto a la vez) | —           | —       | —           | —                                           |
| `-T1`     | **15 s**                                   | —           | —       | —           | —                                           |
| `-T2`     | **0,4 s**                                  | —           | —       | —           | —                                           |
| `-T3`     | — (por defecto)                            | 1000 ms     | 10 s    | 10          | —                                           |
| `-T4`     | tope TCP 10 ms                             | 500 ms      | 1250 ms | 6           | —                                           |
| `-T5`     | tope TCP 5 ms                              | 250 ms      | 300 ms  | 2           | host-timeout 15 min · script-timeout 10 min |

`-T0`/`-T1` juegan con el espaciado temporal (5 min / 15 s entre sondas) para diluir el patrón de *portscan*; `-T4`/`-T5` recortan timeouts y reintentos (de 10 s/10 a 1250 ms/6 y a 300 ms/2), por eso van rápido pero dan por muertos los hosts lentos.

```shell-session
$ sudo nmap 10.129.2.0/24 -F              # -T3 por defecto: 32.44s
$ sudo nmap 10.129.2.0/24 -F -T 5         # insane: 18.07s
```

> [!important]+ El triángulo velocidad / precisión / sigilo
> <mark style="background: #FF5582A6;">No se optimizan las tres a la vez</mark>. **`-T4` + `--min-rate`** para pentest con permiso (rápido y fiable). **`-T0`/`-T1`** cuando lo que importa es no despertar al IDS (ver [[07 - Evasión de firewalls, IDS e IPS]] y [[11 - Detección y evasión del escaneo]]): los delays largos difuminan el patrón de *portscan*. Un `-T5` contra un servicio frágil puede provocar caídas — y un `-T4/-T5` es una firma clarísima para cualquier IPS.

# Los dos paralelismos que todo el mundo confunde

`--min-hostgroup` y `--min-parallelism` suenan parecido y controlan cosas distintas. Mezclarlos es la causa habitual de "he tocado el paralelismo y no ha cambiado nada".

| Palanca | Qué controla | Unidad |
| - | - | - |
| `--min-hostgroup` / `--max-hostgroup` | **Cuántos hosts** escanea Nmap a la vez, troceando el espacio de IPs en grupos | hosts por grupo |
| `--min-parallelism` / `--max-parallelism` | **Cuántas sondas** pueden estar en vuelo simultáneamente para ese grupo | sondas pendientes |

Nmap <mark style="background: #ADCCFFA6;">arranca con grupos tan pequeños como 5 hosts y los va agrandando hasta 1024</mark> según rinda la red, y usa grupos mayores en UDP o en escaneos de pocos puertos. `--max-hostgroup` pone un techo que nunca supera; `--min-hostgroup` un suelo que intenta respetar. Un valor de 256 es la elección habitual para trocear por `/24`.

> [!warning]+ Un hostgroup grande te deja a ciegas
> <mark style="background: #FF5582A6;">«Los resultados de host no se pueden dar hasta que el grupo entero termina»</mark>. Con un grupo de 256, no ves **nada** hasta que los 256 acaban — y si matas el escaneo antes, pierdes todo lo del grupo en curso. Para un rango grande sobre un enlace lento, un `--max-hostgroup 32` te da realimentación temprana y la posibilidad de parar con resultados en la mano. Con `-v` al menos ves avances parciales.
>
> Y un detalle que corta muchas optimizaciones: <mark style="background: #FFB8EBA6;">«Estas opciones no tienen efecto durante la fase de descubrimiento de hosts», `-sn` incluido</mark>. Trocear no acelera un barrido de ping.

Sobre el paralelismo de sondas, lo importante es **no tocarlo**: «por defecto, Nmap calcula un paralelismo ideal en constante cambio basado en el rendimiento de la red». Si se pierden paquetes, baja; según la red se gana su confianza, sube — de una sola sonda en una red mala a varios cientos en condiciones ideales. La documentación es explícita: «es una opción arriesgada con la que jugar, porque ponerla demasiado alta puede afectar a la precisión», y fijarla «reduce la capacidad de Nmap de controlar el paralelismo dinámicamente».

# `--scan-delay`: la palanca que Nmap mueve sin preguntarte

`--scan-delay` obliga a esperar al menos ese tiempo **entre sondas a un mismo host**. Tiene dos usos, y el segundo es el que explica un escaneo eterno:

1. **Evasión**: espaciar las sondas diluye el patrón que busca un IDS por umbral. Es el mecanismo que hay detrás de `-T0`/`-T1`.
2. **Respuesta automática al *rate limiting***: <mark style="background: #FFB86CA6;">«Nmap intenta detectar el *rate limiting* y ajustar el *scan delay* en consecuencia»</mark>, y «cuando Nmap sube el *scan delay* para lidiar con el *rate limiting*, el escaneo se ralentiza drásticamente».

<mark style="background: #8000E1A6;">Ahí está la respuesta a «¿por qué lleva seis horas un escaneo de 1.000 puertos?»</mark>: el objetivo está limitando respuestas, Nmap lo ha detectado y ha subido el retardo él solo. No es tu configuración, es la del firewall.

```shell-session
$ sudo nmap --max-scan-delay 20ms -p- 10.129.2.28     # techo al retardo automático
$ sudo nmap --scan-delay 1s -p445,3389 10.129.2.28     # suelo deliberado, para evasión
```

`--max-scan-delay` pone el techo. La documentación avisa del precio: <mark style="background: #FF5582A6;">«un `--max-scan-delay` bajo puede acelerar Nmap, pero es arriesgado»</mark> — estás obligando a ignorar una señal de que el objetivo no da abasto, así que vuelven los falsos negativos.

Para atacar el *rate limiting* de frente hay dos flags específicos:

| Flag | Qué ignora | Coste exacto |
| - | - | - |
| `--defeat-rst-ratelimit` | El límite de RST del objetivo, que «puede ralentizar a Nmap drásticamente» | Un RST limitado se pierde y el puerto se etiqueta **`filtered`** en vez de `closed`. Solo para escaneos tipo SYN, que no tratan el silencio como *open* |
| `--defeat-icmp-ratelimit` | El límite de errores ICMP, para acelerar **UDP** | Los puertos sin respuesta pasan a **`closed\|filtered`** en vez de `open\|filtered`: solo cuentas como abierto lo que de verdad contesta. La documentación avisa de que el riesgo de precisión es **mayor** que con el de RST |

Ambos son la elección correcta cuando **solo te importan los puertos abiertos** y puedes permitirte perder la distinción entre cerrado y filtrado. En un informe donde esa distinción importa (porque es la prueba de que hay un firewall), no los uses.

# Más rápido puede tardar más

Lo contraintuitivo, y está en la documentación: <mark style="background: #FF5582A6;">«en algunos casos, usar una tasa más rápida puede hacer que un escaneo tarde **más** de lo que tardaría con una tasa más lenta»</mark>.

El mecanismo: la **retransmisión adaptativa** de Nmap «detectará la congestión de red causada por una tasa de escaneo excesiva y aumentará el número de retransmisiones para mejorar la precisión». Subes `--min-rate`, provocas pérdida, Nmap reintenta más, y el total crece. <mark style="background: #8000E1A6;">La velocidad no es un dial que giras: es una negociación con la red, y Nmap siempre elige precisión sobre tiempo</mark>. Si necesitas acotar el tiempo total por arriba, la palanca correcta no es el *rate* sino `--max-retries`.

`--min-rate` y `--max-rate` son además **globales**, no por host, y solo afectan al escaneo de puertos y al descubrimiento: «otras funciones como la detección de SO implementan su propio *timing*». Admiten fracciones (`--max-rate 0.1` = un paquete cada diez segundos), que es la forma más limpia de un escaneo *low-and-slow* real.

> [!danger]+ `--host-timeout` no recorta: borra
> Se suele describir como que «abandona hosts que tardan demasiado». Conviene ser exacto sobre qué significa abandonar: <mark style="background: #FF5582A6;">«Un host que expira se omite. No se imprime tabla de puertos, ni detección de SO, ni detección de versión para ese host»</mark>. No obtienes resultados parciales: **obtienes cero**. Por eso la propia documentación recomienda recortar con `--max-retries` antes que con `--host-timeout`: perder algún puerto «puede ser preferible a dejar que expire el `--host-timeout` y perder toda la información del objetivo». Y recuerda que `-T5` fija un `--host-timeout` de **15 minutos** por su cuenta: en una red lenta, `-T5` no es solo impreciso, es que te deja hosts enteros fuera del informe sin decírtelo.

# Enfoque profesional 2026

- **`--host-timeout <t>`** es útil en un `/16` lleno de máquinas muertas o filtradas que ralentizan todo, con la advertencia de arriba muy presente: lo que expira, desaparece del informe.
- **Descubrir rápido, enumerar despacio**: para rangos enormes, el `-p-` de Nmap no compite con `masscan`/`RustScan` a `--rate` alto; Nmap entra después con `-sCV` dirigido y timing moderado. Ver [[12 - Arsenal de descubrimiento y escaneo]].
- **No confundas velocidad con sigilo**: `-T4` es rápido **y** ruidoso. Sigilo real = `-T1`/`-T0` + probes mínimas, no `-T5` con menos retries.
- **Resolución DNS en paralelo (builds 7.96+)**: la resolución directa de nombres ahora corre **en paralelo** (antes era secuencial y un cuello de botella con listas grandes de hostnames), y desde `7.97` el *resolver* consulta `/etc/hosts` y trata bien `localhost`. Si escaneas por IP, `-n` sigue siendo lo más rápido — se salta el DNS inverso del todo. (Fuente: [nmap.org/changelog](https://nmap.org/changelog.html).)

Valores exactos de cada plantilla: [nmap.org/book/performance-timing-templates.html](https://nmap.org/book/performance-timing-templates.html).
