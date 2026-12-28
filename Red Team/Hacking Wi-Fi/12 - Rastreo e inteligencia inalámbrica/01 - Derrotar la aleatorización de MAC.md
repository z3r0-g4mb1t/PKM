---
tags:
  - Wi-Fi/Rastreo
  - OSINT
  - Pentesting/Enumeracion
Descripción: "Huella de elementos de información, números de secuencia y ataques de temporización: cómo se reidentifica un dispositivo cuya MAC cambia en cada sondeo"
Fecha de actualización: 2026-12-28
Nota previa: "[[00 - Qué revela un dispositivo sin conectarse a nada]]"
Nota siguiente: "[[02 - Geolocalizar un BSSID y a quien lo lleva encima]]"
Area: "[[Rastreo inalámbrico.base|Rastreo inalámbrico]]"
---

iOS y Android aleatorizan la MAC al sondear y, desde iOS 14 y Android 10, también al asociarse. <mark style="background: #ADCCFFA6;">La promesa es que un observador no puede seguir al dispositivo. La realidad es que la MAC nunca fue lo único identificable</mark>.

El trabajo de referencia lo dice en el título: *"Why MAC Address Randomization is not Enough"*. Sus autores presentan técnicas para rastrear dispositivos **no asociados** abusando de características del propio estándar.

# La huella de los elementos de información

Un probe request no es sólo una dirección y un SSID: lleva una lista de elementos de información que describen las capacidades del dispositivo. <mark style="background: #FFB86CA6;">Qué elementos van, en qué orden, y con qué valores, varía por fabricante, chipset y versión del sistema</mark>.

| Elemento | Qué varía |
| -------- | --------- |
| Supported Rates / Extended Rates | Qué tasas anuncia y en qué orden |
| HT Capabilities | Flujos espaciales, GI corto, anchura |
| VHT / HE Capabilities | Presencia y contenido |
| Extended Capabilities | Qué bits están puestos |
| Vendor Specific | <mark style="background: #FF5582A6;">El más distintivo de todos</mark> |
| **El orden de la lista** | Implementación pura: no está normalizado |

El método del paper agrupa los probe requests por esa huella y después distingue los dispositivos **dentro** de cada grupo. No necesita identificadores únicos.

```shell-session
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype == 4' \
      -T fields -e wlan.sa -e wlan.tagged.all -e wlan.tag.number \
  | sort | uniq -c | sort -rn | head
```

<mark style="background: #8000E1A6;">Dos MAC distintas con la misma secuencia de `wlan.tag.number` y los mismos valores de capacidades son, con altísima probabilidad, el mismo dispositivo</mark>. En un entorno con pocos dispositivos —una planta de oficina, una sala— la huella es prácticamente única.

> [!warning]+ La huella identifica el modelo, no la unidad
> Cien iPhone del mismo modelo y versión de iOS comparten huella. Lo que convierte la huella en identificador individual es combinarla con otra cosa: la PNL, la potencia, el horario, o los números de secuencia.
>
> Por eso el paper **combina** la huella con los números de secuencia incrementales para formar el algoritmo de rastreo.

# Los números de secuencia

Cada trama 802.11 lleva un número de secuencia de 12 bits que el chipset incrementa. <mark style="background: #FFB8EBA6;">Muchas implementaciones **no lo reinician** al cambiar de MAC aleatoria</mark>.

```mermaid
graph LR
    A["MAC: 5A:11:…<br/>seq 1203, 1204, 1205"] --> B["Cambio de MAC"]
    B --> C["MAC: 7E:C4:…<br/>seq 1206, 1207, 1208"]
    C --> D["La continuidad del contador<br/>une las dos identidades"]
```

| Observación | Conclusión |
| ----------- | ---------- |
| MAC nueva con secuencia **contigua** a la anterior | Mismo dispositivo, con alta confianza |
| MAC nueva con secuencia que empieza en 0 | Reinicio del contador: la pista se pierde |
| Dos MAC con secuencias solapadas | Dispositivos distintos |

```shell-session
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype == 4' \
      -T fields -e frame.time_relative -e wlan.sa -e wlan.seq | sort -k1 -n
```

Ordenar por tiempo y mirar la columna de secuencia es suficiente para encadenar identidades a mano en una captura pequeña. Es la técnica más barata del repertorio y la que más rinde.

# Los ataques de temporización

El grupo publicó además *"Defeating MAC Address Randomization Through Timing Attacks"*: los intervalos entre ráfagas de sondeo, y el patrón de los barridos de canal, son característicos de la implementación y estables en el tiempo.

| Señal temporal | Qué revela |
| -------------- | ---------- |
| Periodo entre ráfagas de probe | Versión del sistema y estado de energía |
| Número de probes por ráfaga | Implementación del escáner |
| Orden de los canales barridos | Firmware |

<mark style="background: #FFB86CA6;">Es la vía más robusta, porque no depende de ningún campo que el fabricante pueda decidir aleatorizar</mark>: es consecuencia de cómo está programado el escáner.

# Los dos caminos a la MAC real

El mismo paper presenta dos ataques que revelan la **dirección real** del dispositivo pese a la aleatorización. La vía conceptualmente más importante es la de la asociación: <mark style="background: #FF5582A6;">en muchas implementaciones la aleatorización sólo se aplica al sondear, y la MAC real aparece en cuanto el dispositivo se asocia a algo</mark>.

```mermaid
graph TD
    A["Dispositivo con MAC aleatoria<br/>sondeando"] --> B["AP señuelo con un SSID<br/>de su PNL"]
    B --> C["Se asocia"]
    C --> D["Usa su MAC real<br/>(implementaciones antiguas)"]
```

| Situación | Resultado |
| --------- | --------- |
| iOS ≤ 13, Android ≤ 9 | MAC real al asociarse |
| iOS 14+, Android 10+ | MAC **por red**, estable para ese SSID |
| "Dirección Wi-Fi privada" desactivada por el usuario | MAC real siempre |
| Red corporativa con la opción desactivada por política | <mark style="background: #8000E1A6;">MAC real, por decisión de TI</mark> |

La última fila es la más frecuente en un engagement: muchas organizaciones **desactivan** la MAC privada en sus redes porque rompe el filtrado por MAC, el control de acceso y los inventarios. Al hacerlo devuelven el identificador permanente. Eso es un hallazgo de informe, y la recomendación correcta es sustituir el control por MAC por 802.1X → [[07 - Reconocimiento de una red WPA2-Enterprise]].

La MAC por red de iOS 14+ y Android 10+ merece un matiz: es **estable para ese SSID**. Dentro de la red corporativa el dispositivo siempre presenta la misma dirección, así que el rastreo interno funciona igual; lo que se pierde es la correlación entre redes distintas.

# Qué sigue protegiendo

| Medida del dispositivo | Eficacia real |
| ---------------------- | ------------- |
| Aleatorización de MAC al sondear | <mark style="background: #FF5582A6;">Baja</mark>: huella + secuencia la derrotan |
| Sondeo con SSID vacío | **Alta** contra la fuga de PNL |
| Reinicio del contador de secuencia al rotar MAC | Alta, cuando se implementa |
| MAC por red (iOS 14+, Android 10+) | Media: corta la correlación entre redes |
| **Wi-Fi apagado** | La única completa |

<mark style="background: #8000E1A6;">La única medida de la lista que cierra el vector de raíz es la última</mark>, y eso es lo que hay que decirle a un cliente que pregunta si la MAC aleatoria protege a su personal: reduce la correlación a largo plazo entre redes, no impide que alguien en la acera cuente y clasifique los dispositivos de su edificio.

# En la práctica del engagement

| Tarea | Herramienta |
| ----- | ----------- |
| Agrupar por huella de IE | `tshark` + `sort`/`uniq`, o `wifi_db` → [[00 - wifi_db]] |
| Seguir por número de secuencia | `tshark -e wlan.seq` |
| Captura larga y desatendida | `kismet` → [[00 - Introducción a Kismet]] |
| Correlación con posición | `sparrow-wifi` en modo *hunt* → [[00 - sparrow-wifi]] |
| Forzar la MAC real por asociación | AP señuelo → [[03 - Karma, MANA y las respuestas dirigidas]] |

> [!danger]+ Esto genera datos personales
> Una tabla de "dispositivo, huella, horario, posición" es un fichero de datos personales aunque no contenga nombres. Tratarlo exige base legal y acotar el alcance → [[03 - Arsenal, legalidad y detección del rastreo]].

> [!example]+ Proyecto del catálogo
> Nada del instrumental de esa tabla **reidentifica**: te da las tramas con la aleatorización intacta. El [[38 - Reidentificador de dispositivos bajo MAC aleatorizada]] cierra ese hueco con la familia de características que esta nota no cubre —máquinas de estado sobre tramas de gestión, el estado del arte de 2025-26— y con el presupuesto de privacidad del aviso de arriba implementado en el esquema, no prometido.

> [!info]+ Fuentes de esta nota
> El método de agrupar probe requests por huella de elementos de información y distinguir dispositivos dentro de cada grupo, su combinación con números de secuencia incrementales para formar un algoritmo de rastreo sin identificadores únicos, y la existencia de dos ataques que revelan la MAC real pese a la aleatorización, de *"Why MAC Address Randomization is not Enough: An Analysis of Wi-Fi Network Discovery Mechanisms"* (Mathy Vanhoef, Célestin Matte y Frank Piessens, [11th ACM AsiaCCS, 2016](https://papers.mathyvanhoef.com/asiaccs2016.pdf)). Los ataques de temporización, de *"Defeating MAC Address Randomization Through Timing Attacks"* ([ACM WiSec 2016](https://papers.mathyvanhoef.com/wisec2016.pdf)). Los campos `wlan.seq`, `wlan.tag.number` y `wlan.tagged.all` se verificaron en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html). El comportamiento de MAC por red de iOS 14+ y Android 10+ es el documentado por Apple y Google en sus notas de privacidad de Wi-Fi.
