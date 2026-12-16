---
tags:
  - Wi-Fi/Moderno
  - Pentesting/Enumeracion
Descripción: "Los canales PSC y cuántos existen en Europa, el Reduced Neighbor Report que delata la banda alta desde 2,4 GHz y cómo enumerar sin radio para ella"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Lo que cambia para el atacante en 6 GHz]]"
Nota siguiente: "[[02 - MLO y la superficie de Wi-Fi 7]]"
Area: "[[Wi-Fi moderno.base|Wi-Fi moderno]]"
---

En 2,4 y 5 GHz el reconocimiento es trivial: hay pocos canales y los beacons llegan cada 100 ms. <mark style="background: #ADCCFFA6;">En 6 GHz hay hasta 59 canales de 20 MHz —24 en la Unión Europea— y los diseñadores de la banda decidieron que inundarla de beacons y de respuestas a sondeo sería un desperdicio</mark>, así que inventaron tres mecanismos de descubrimiento. Los tres son útiles para el atacante, y uno de ellos regala el mapa entero.

# PSC: sólo unos pocos canales importan

Los **Preferred Scanning Channels** son el subconjunto de canales donde un cliente debe sondear activamente:

| | |
| - | - |
| Fórmula | `5 + 16n` |
| Lista | **5, 21, 37, 53, 69, 85, 101, 117, 133, 149, 165, 181, 197, 213, 229** |
| Cuántos (EEUU, 5925-7125 MHz) | **15**, frente a 59 canales de 20 MHz |
| **Cuántos (UE y España, 5945-6425 MHz)** | **6** (del 5 al 85), frente a 24 canales |
| Separación | 80 MHz |
| Qué son | El canal primario de 20 MHz de cada canal de 80 MHz |

<mark style="background: #FFB86CA6;">Barrer sólo los PSC reduce el escaneo activo a una cuarta parte del tiempo</mark>, y es lo primero que hay que configurar en cualquier herramienta de reconocimiento que soporte la banda.

> [!danger]+ En España sólo existen los seis primeros PSC
> La Unión Europea abrió únicamente **5945-6425 MHz** (Decisión (UE) 2021/1067), así que la banda tiene **24** canales de 20 MHz y no 59, y de los quince PSC sólo caen dentro los seis primeros: **5, 21, 37, 53, 69 y 85**. El séptimo, el canal 101, está en 6455 MHz, fuera de la banda autorizada.
>
> <mark style="background: #FF5582A6;">Barrer los quince en un engagement europeo significa emitir en nueve frecuencias no autorizadas</mark>, lo que no sólo es inútil: es una infracción regulatoria que además delata al operador → [[01 - Bandas, canales y regulación del espectro]].

```shell-session
# Los seis PSC autorizados en la UE
$ sudo iw dev wlan0 scan freq 5975 6055 6135 6215 6295 6375
```

| Canal PSC | Frecuencia | ¿Dentro de la UE? |
| --------- | ---------- | ----------------- |
| 5 | 5975 MHz | **Sí** |
| 21 | 6055 MHz | **Sí** |
| 37 | 6135 MHz | **Sí** |
| 53 | 6215 MHz | **Sí** |
| 69 | 6295 MHz | **Sí** |
| 85 | 6375 MHz | **Sí** |
| 101 | 6455 MHz | <mark style="background: #FF5582A6;">No</mark> |
| 117 … 229 | 6535 … 7095 MHz | No |

La frecuencia sale de `5950 + 5n` MHz, la fórmula de la banda → [[01 - Bandas, canales y regulación del espectro]].

> [!warning]+ PSC no es exhaustivo
> El atajo funciona con despliegues de 80 MHz. Con canales más estrechos, o cuando un AP tiene su canal primario **fuera** de un PSC, el cliente —y el atacante— no lo encuentra sondeando PSC.
>
> <mark style="background: #FF5582A6;">Un barrido PSC que vuelve vacío no significa que no haya nada en 6 GHz</mark>. Es exactamente el falso negativo que hay que evitar en un informe.

# RNR: el AP de abajo delata al de arriba

El **Reduced Neighbor Report** es un elemento de información que un AP de 2,4 o 5 GHz incluye en sus beacons y respuestas a sondeo para anunciar las radios de 6 GHz colocalizadas, con **al menos su canal y su clase de operación**.

```mermaid
graph LR
    A["Captura pasiva<br/>en 2,4 GHz"] --> B["Beacon del AP"]
    B --> C["Elemento RNR"]
    C --> D["BSSID + canal + clase<br/>de la radio de 6 GHz"]
    D --> E["Mapa de la banda alta<br/>sin radio de 6 GHz"]
```

<mark style="background: #8000E1A6;">Esto es lo más explotable de toda la nota: con una tarjeta de 2,4 GHz de quince euros se enumera el despliegue de 6 GHz completo</mark>, BSSID a BSSID, sin tocar la banda y sin emitir nada.

```shell-session
$ tshark -r scan.pcapng -Y 'wlan.tag.number == 201' \
      -T fields -e wlan.ssid -e wlan.bssid -e wlan.tag.length
```

El número de etiqueta **201** es el del Reduced Neighbor Report. Para ver el contenido decodificado:

```shell-session
$ tshark -r scan.pcapng -Y 'wlan.tag.number == 201' -V | grep -A 20 "Reduced Neighbor Report"
```

| Lo que da el RNR | Para qué sirve |
| ---------------- | -------------- |
| BSSID de la radio de 6 GHz | Identificar el objetivo sin verlo |
| Canal y clase de operación | Saber dónde apuntar si se consigue radio |
| Correlación 2,4 ↔ 5 ↔ 6 GHz | <mark style="background: #FFB8EBA6;">Confirmar que las tres bandas son el mismo AP físico</mark> |

La última fila es la que vale en un informe: demostrar que el SSID corporativo de 6 GHz con WPA3 es el mismo equipo que emite WPA2 en 2,4 GHz es demostrar que **la banda alta hereda la debilidad de la baja** → [[05 - WPA3 en modo transición y downgrade]].

# FILS Discovery y Unsolicited Probe Response

El tercer mecanismo es que el AP de 6 GHz emite periódicamente algo más ligero que un beacon:

| Mecanismo | Qué es | Periodo típico |
| --------- | ------ | -------------- |
| **FILS Discovery** | Trama reducida con SSID, BSSID y poco más | ~20 ms |
| **Unsolicited Probe Response** | Respuesta a sondeo emitida sin que nadie sondee | ~20 ms |
| Beacon completo | El de siempre | ~100 ms |

<mark style="background: #FFB86CA6;">Para el reconocimiento pasivo esto es **mejor**, no peor</mark>: hay más tramas de descubrimiento por segundo, no menos. Lo que cambia es que llevan menos información —el RSN IE completo puede no estar en una FILS Discovery—, así que determinar la configuración de seguridad exige esperar a un beacon real o sondear.

```shell-session
# FILS Discovery: Action pública (categoría 4), código de acción 34
$ tshark -r 6ghz.pcapng \
      -Y 'wlan.fixed.category_code == 4 && wlan.fixed.publicact == 34' -c 10

# Unsolicited Probe Response: respuesta a sondeo con destino de difusión
$ tshark -r 6ghz.pcapng \
      -Y 'wlan.fc.type_subtype == 5 && wlan.da == ff:ff:ff:ff:ff:ff' -c 10
```

> [!warning]+ `wlan.fc.type_subtype == 0x000d` **no** es "FILS Discovery"
> Es el subtipo **Action** entero (`MGT_ACTION = 0x0D`), que incluye la gestión de transición BSS, las medidas de radio y docenas de cosas más. Filtrar por él en una captura real devuelve un montón de tramas que no son de descubrimiento.
>
> <mark style="background: #FFB8EBA6;">FILS Discovery es una **Public Action**</mark>: categoría 4 (`CAT_PUBLIC`) y código de acción **34** (`PA_FILS_DISCOVERY`). Hay que filtrar por los dos campos, no por el subtipo.

> [!important]+ El `RSNE` sigue siendo la fuente de verdad, y puede mentir
> Determinar si un AP de 6 GHz usa SAE, OWE o WPA3-Enterprise exige leer el RSN IE del beacon. Y desde hostapd 2.12 ese elemento puede estar sobrescrito por **RSN Overriding** → [[01 - Reconocimiento de un parque de APs]].

# El procedimiento práctico

| Paso | Herramienta | Qué se obtiene |
| ---- | ----------- | -------------- |
| 1 · Captura pasiva en 2,4 y 5 GHz | `airodump-ng`, `kismet` | Beacons con RNR |
| 2 · Extraer los RNR | `tshark -Y 'wlan.tag.number == 201'` | Mapa de BSSID de 6 GHz |
| 3 · Correlacionar por SSID y OUI | `wifi_db` | Qué AP físico es cuál → [[00 - wifi_db]] |
| 4 · Si hay radio de 6 GHz: barrido PSC | `iw scan freq …` | Confirmación en banda |
| 5 · Si no: atacar desde abajo | `hcxdumptool` | M2 de clientes de 6 GHz en 2,4 GHz |

<mark style="background: #8000E1A6;">Los pasos 1 a 3 no requieren hardware de 6 GHz y producen el 80 % del valor del reconocimiento</mark>. El paso 4 es confirmación; el 5 es el ataque real, y se apoya en el atajo de [[00 - Lo que cambia para el atacante en 6 GHz]].

# Qué ve el defensor

| Actividad | Señal |
| --------- | ----- |
| Captura pasiva y lectura de RNR | **Ninguna**: es pasivo del todo |
| Barrido PSC activo | Probe Requests en los PSC (6 en la UE, 15 en EEUU) |
| AP señuelo en 2,4 GHz | Beacons de un BSSID desconocido con el SSID corporativo |

<mark style="background: #FF5582A6;">La enumeración de 6 GHz vía RNR es indetectable</mark>, y ésa es la razón por la que conviene hacerla primero: se construye el mapa entero antes de emitir la primera trama.

> [!info]+ Fuentes de esta nota
> La lista completa de los 15 canales PSC, su separación de 80 MHz y que son el canal primario de los canales de 80 MHz, del *white paper* de CWNP [*WiFi 6GHz Network Discovery*](https://www.cwnp.com/uploads/wifi-6ghz-network-discovery.pdf) (Belal ALBaytar, enero de 2023) y de los artículos de Cisco sobre métodos de descubrimiento de AP en 6 GHz. Que un AP de 2,4 o 5 GHz colocalizado *"can include in Beacon and Probe Response frames ... a Reduced Neighbor Report element ... to provide at least the channel(s) and operating class(es) of the AP(s) in the 6 GHz band"*, de esa misma fuente; la limitación de PSC con canales estrechos, también. La guía de Zebra [*6GHz for Cisco WLAN Best Practices*](https://www.zebra.com/content/dam/support-dam/en/documentation/unrestricted/guide/software/6ghz-cisco-wlan-bpg-en.pdf) confirma que RNR es el mecanismo estándar cuando se despliegan canales no-PSC. El identificador **201** del RNR se verificó en `epan/dissectors/packet-ieee80211.h` del [código de Wireshark](https://github.com/wireshark/wireshark) (`#define TAG_REDUCED_NEIGHBOR_REPORT 201`) el 2026-12-16, junto al registro del disector sobre `wlan.tag.number`. El recuento de canales y de PSC dentro de la banda europea (24 canales de 20 MHz y 6 PSC, del 5 al 85) es aritmética sobre `5950 + 5n` MHz acotada a los 5945-6425 MHz de la [Decisión de Ejecución (UE) 2021/1067](https://eur-lex.europa.eu/legal-content/ES/TXT/?uri=CELEX:32021D1067), cuyo alcance está citado en [[01 - Bandas, canales y regulación del espectro]].
>
> Las constantes de Wireshark se verificaron el 2026-12-16 contra su código: `#define TAG_REDUCED_NEIGHBOR_REPORT 201` en `packet-ieee80211.h`; y en `packet-ieee80211.c`, `#define CAT_PUBLIC 4`, `#define PA_FILS_DISCOVERY 34` con su cadena `"FILS Discovery"`, los campos `wlan.fixed.category_code` y `wlan.fixed.publicact`, y `#define MGT_ACTION 0x0D` — que es la razón de que el subtipo `0x0d` **no** identifique una FILS Discovery.
