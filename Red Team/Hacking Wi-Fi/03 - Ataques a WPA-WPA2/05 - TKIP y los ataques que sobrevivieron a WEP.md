---
tags:
  - Wi-Fi/WPA
  - Pentesting/Explotacion
Descripción: "Qué parcheó TKIP de WEP y qué no, cómo funcionan Beck-Tews y Ohigashi-Morii, y por qué el DoS de Michael sigue siendo el riesgo real de encontrar TKIP en 2026"
Fecha de actualización: 2026-12-16
Nota previa: "[[04 - 802.11r Fast Transition como vector]]"
Nota siguiente: "[[06 - WPA2-Enterprise - la arquitectura que hay que atacar]]"
Area: "[[WPA2.base|WPA2]]"
---

TKIP fue un parche de firmware, no un diseño: en 2003 había millones de tarjetas con aceleración RC4 en silicio y ningún camino de actualización a AES. <mark style="background: #ADCCFFA6;">La Wi-Fi Alliance aceptó mantener RC4 y arreglar alrededor lo que [[00 - WEP, qué fue y por qué murió|WEP]] hacía mal</mark>. El resultado es un cifrado que resistió lo que mató a WEP y cayó por otra vía cinco años después.

# Qué arregló respecto a WEP

| Problema de WEP | Solución de TKIP |
| --------------- | ---------------- |
| IV de 24 bits, se repite | **TSC** de 48 bits, con rechazo de secuencias antiguas (anti-replay) |
| La clave es la misma para todos los paquetes | **Per-packet key mixing**: función de dos fases que combina la clave temporal, la MAC del transmisor y el TSC |
| Integridad por CRC-32, lineal | **Michael**, un MIC criptográfico de 64 bits sobre la carga y las direcciones |
| La clave no rota nunca | Rekeying periódico de la GTK y la PTK |

La pieza frágil es **Michael**. En 2003 no cabía un MIC fuerte en el presupuesto de cómputo de las tarjetas de la época, así que se diseñó uno deliberadamente débil —64 bits y reversible con suficiente trabajo— y se compensó con una **contramedida de protocolo**: <mark style="background: #FFB86CA6;">si un AP detecta dos fallos de MIC en menos de 60 segundos, apaga el BSS durante un minuto completo y rota las claves</mark>. La contramedida es lo que permite que un MIC débil sea aceptable. También es el agujero.

# Beck-Tews (2008): descifrar sin la clave

Martin Beck y Erik Tews publicaron en noviembre de 2008 *Practical attacks against WEP and WPA*, el primer ataque práctico contra TKIP. La mecánica es un `chopchop` adaptado:

1. Se captura un paquete corto y predecible —típicamente un **ARP**, donde casi todo el contenido es conocido salvo los últimos bytes de las direcciones IP.
2. Se recorta un byte y se reinyecta, observando si el AP responde con un fallo de ICV. Cada byte adivinado cuesta como mucho 256 intentos.
3. Como dos fallos de MIC en 60 segundos disparan la contramedida, **hay que esperar 60 segundos entre byte y byte**. Un ARP completo tarda unos 12-15 minutos.
4. Al final se obtienen el texto en claro del paquete y, con él, **el keystream** de ese TSC y la **clave MIC de Michael** en sentido AP → cliente.

Con la clave MIC y un keystream válido se pueden **falsificar** paquetes pequeños hacia el cliente. No se recupera la PSK ni la clave temporal: no es un *key recovery*, es una falsificación.

> [!warning]+ Las dos condiciones que casi nunca se dan hoy
> Beck-Tews necesita **QoS (802.11e) activo** —usa las colas de prioridad para reinyectar con un TSC que el anti-replay de otra cola aún acepta— y un **intervalo de rekeying largo**, típicamente los 3600 s por defecto de la época. Con un rekey de 120 s el ataque no termina. Ambas condiciones son configurables y, sumadas al hecho de que TKIP está deautorizado, hacen que esto sea hoy material de comprensión y no de explotación.

# Ohigashi-Morii (2009): el mismo ataque sin QoS

Toshihiro Ohigashi y Masakatu Morii presentaron en 2009 *A Practical Message Falsification Attack on WPA*, que elimina el requisito de QoS insertando un **hombre en el medio** entre AP y cliente. Al controlar el camino, el atacante puede retener el paquete original y repetir los intentos sin que el anti-replay del AP los vea como duplicados, reduciendo el tiempo a **aproximadamente un minuto** en las condiciones de su laboratorio.

<mark style="background: #8000E1A6;">El salto conceptual es el que importa</mark>: el MITM convierte una limitación de protocolo en una limitación de posición. Es el mismo patrón que reaparece en KRACK (2017) y en FragAttacks (2021), donde el atacante no rompe la criptografía sino que se coloca en medio para manipular el orden y el reensamblado de las tramas.

# El ataque que sí se usa: el DoS de Michael

De todo lo anterior, lo único que un operador ejecuta en 2026 es la contramedida, y lo hace para **demostrar impacto de disponibilidad**, no para descifrar. `mdk4` lo tiene en el modo `m`:

```shell-session
# Explotación de contramedidas Michael con el exploit de QoS (pocos paquetes, fiable)
$ sudo mdk4 wlan0mon m -t AA:BB:CC:DD:EE:FF -j
```

Según la ayuda de la herramienta, `-j` *"usa el nuevo exploit de QoS, que sólo necesita reinyectar unos pocos paquetes en vez de la inyección aleatoria, que es poco fiable pero funciona sin QoS"*. Sin `-j`, los valores por defecto son 70 paquetes aleatorios por ráfaga cada 10 segundos a 400 pps.

> [!danger]+ Esto apaga la red, y eso hay que pactarlo
> El efecto documentado es *"el AP se apagará durante un minuto entero, lo que lo convierte en una DoS efectiva"*. Repetido en bucle, deja la celda inoperativa de forma indefinida. <mark style="background: #FF5582A6;">No es una prueba que se lance "a ver qué pasa"</mark>: entra en el plan con ventana horaria acordada, o no entra. En un entorno con VoIP, lectores médicos o control industrial, el impacto es físico.

# Cómo se encuentra y cómo se reporta

Detectar TKIP es trivial: aparece como *pairwise cipher suite* `00-0F-AC:2` en el RSN IE, o como `TKIP` en la columna `CIPHER` de `airodump-ng`.

```shell-session
$ tshark -r recon.pcapng -Y 'wlan.rsn.pcs.type == 2' \
    -T fields -e wlan.bssid -e wlan.ssid | sort -u
```

El hallazgo tiene tres capas, y mezclarlas es el error típico del informe:

| Capa | Afirmación correcta |
| ---- | ------------------- |
| **Normativa** | TKIP está **deautorizado desde IEEE 802.11-2012** y fuera de la certificación Wi-Fi desde 2014. Su presencia es un incumplimiento de estándar, no una "configuración heredada aceptable" |
| **Rendimiento** | 802.11n y posteriores **prohíben** usar TKIP con las tasas altas. Un AP que lo sirve está limitado a 54 Mbps, y los clientes 11ac/ax de esa celda pierden rendimiento |
| **Seguridad** | Falsificación de paquetes (Beck-Tews / Ohigashi-Morii) bajo condiciones concretas, y **DoS fiable e inmediato** por contramedidas Michael |

> [!important]+ Modo mixto: el hallazgo es "permite negociar", no "usa"
> Un AP con `wpa_pairwise=TKIP CCMP` deja la elección al cliente. Basta un suplicante que anuncie sólo TKIP —trivial de forzar desde un cliente controlado— para que esa sesión entera caiga a RC4 + Michael, y con ella el AP queda expuesto al DoS de Michael aunque todos los equipos legítimos usen CCMP. En el informe: *"el AP permite negociar TKIP"*, con la prueba de la sesión degradada, no *"el AP usa TKIP"*.

La remediación es de una línea: `wpa_pairwise=CCMP` y `rsn_pairwise=CCMP`, sin TKIP en ninguna lista. Si algún dispositivo deja de conectar, ese dispositivo **es** el hallazgo, y hay que inventariarlo: normalmente es una impresora, un lector de código de barras o un equipo de climatización de 2009 que lleva una década sin parchear y que sostiene la configuración insegura de toda la celda.

> [!info]+ Fuentes de esta nota
> Ataques originales: Martin Beck y Erik Tews, *Practical attacks against WEP and WPA* (2008-11-08); Toshihiro Ohigashi y Masakatu Morii, *A Practical Message Falsification Attack on WPA* (JWIS 2009). Contramedidas de Michael y deautorización de TKIP: IEEE Std 802.11-2020 §12.5.2 y §4.5.4. Opciones y descripción del modo `m`: [README de mdk4](https://github.com/aircrack-ng/mdk4), rama `master`, consultado el 2026-12-16. Nombre del campo del filtro: [Display Filter Reference · WLAN](https://www.wireshark.org/docs/dfref/w/wlan.html).
