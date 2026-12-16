---
tags:
  - Wi-Fi/Moderno
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Por qué la banda de 6 GHz obliga a WPA3, cómo se descubre un AP que apenas emite beacons, y qué parte del repertorio clásico deja de aplicar"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Descubrimiento de APs en 6 GHz]]"
Area: "[[Wi-Fi moderno.base|Wi-Fi moderno]]"
---

<mark style="background: #ADCCFFA6;">6 GHz no es "5 GHz con más canales": es la primera banda de Wi-Fi diseñada **después** de que WPA2 se considerara insuficiente, y arrastra reglas que no existen abajo</mark>. Para un operador eso significa que buena parte del repertorio aprendido en 2,4 GHz no aplica, y que el reconocimiento funciona de otra manera.

# Las tres reglas duras de la banda

| Regla | Consecuencia ofensiva |
| ----- | --------------------- |
| **Sin WPA2, sin WEP, sin TKIP, sin Open** | Todo el repertorio de PSK clásico queda fuera |
| **PMF obligatorio** | <mark style="background: #FF5582A6;">La desautenticación está muerta en esta banda</mark> |
| Potencia limitada y, en LPI, **sólo interiores** | Alcance corto: hay que estar dentro |

La primera es la más fácil de infravalorar. <mark style="background: #FFB86CA6;">En 6 GHz sólo hay WPA3-Personal (SAE), WPA3-Enterprise y Enhanced Open (OWE)</mark>; un AP no puede anunciar WPA2 ahí. Eso no significa que sea inatacable —el repertorio es el de [[00 - Superficie de ataque de WPA3]]— pero sí que el camino corto de capturar un handshake y pasarlo por `hashcat -m 22000` deja de estar disponible contra la banda.

> [!important]+ Lo que sobrevive es el modo transición y el parque de abajo
> Casi ningún despliegue es 6 GHz puro: el mismo SSID existe también en 2,4 y 5 GHz con WPA2 o con WPA3 en transición. <mark style="background: #8000E1A6;">El eslabón débil no está en 6 GHz, está en la banda de abajo que comparte la misma PSK</mark> → [[05 - WPA3 en modo transición y downgrade]].

La restricción regulatoria importa en la práctica y no sólo sobre el papel: en modo LPI la banda es de interiores y **sin antena externa**, con 23 dBm de EIRP. Una tarjeta USB con antena direccional apuntando a un edificio ajeno en 6 GHz está fuera de norma por diseño → [[01 - Bandas, canales y regulación del espectro]].

# El problema del hardware

Y aquí está la verdadera barrera de entrada:

| Chipset | Estado para monitor + inyección |
| ------- | ------------------------------- |
| Realtek (`rtl8xxxu` / `rtw88`) | **Conocido como funcional** |
| Atheros (`ath9k_htc`) | Funcional, pero **chipset antiguo**: sin 6 GHz |
| Ralink (`rt2800usb`) | Funcional, antiguo: sin 6 GHz |
| **MediaTek (`mt76`)** | <mark style="background: #FFB8EBA6;">*"expect massive driver issues - active monitor mode is broken"*</mark> |
| Intel | **No recomendado**: problemas de monitor e inyección |
| Broadcom | No recomendado: ni monitor ni inyección en el kernel oficial |
| Qualcomm | No recomendado: sin inyección en el kernel oficial |
| Cualquier tarjeta **PCIe** | *"Absolutely not recommended"* por interferencia |

<mark style="background: #FF5582A6;">La paradoja es que los únicos chipsets con 6 GHz son MediaTek, Intel, Broadcom y Qualcomm, y los cuatro están en la columna problemática</mark>. Los que funcionan bien para auditoría son de la generación anterior y no ven la banda.

Esto es un hecho verificable, no una opinión: el repertorio de pruebas de capa de trama tampoco alcanza 6 GHz por la misma razón → [[06 - Detección y arsenal de la capa de trama]].

# El atajo que casi nadie conoce

El README de `hcxdumptool` incluye una línea que cambia el planteamiento:

> *"hcxdumptool is able to capture handshakes from 5/6GHz clients on 2.4GHz. (Only one single M2 from the client is required.)"*

```mermaid
graph LR
    A["Cliente que normalmente<br/>vive en 6 GHz"] --> B["Su PNL incluye el SSID<br/>de la red corporativa"]
    B --> C["AP señuelo en 2,4 GHz<br/>con ese SSID"]
    C --> D["El cliente envía M2"]
    D --> E["hcxpcapngtool → hashcat"]
```

<mark style="background: #8000E1A6;">No hace falta una tarjeta de 6 GHz para atacar a un cliente de 6 GHz</mark>: hace falta que ese cliente tenga el SSID en su lista de redes preferidas y que exista una variante de la red en 2,4 GHz. Basta **un solo M2**, que el cliente envía antes de verificar nada → [[02 - Evil twin contra WPA2-PSK]] y [[01 - La lista de redes preferidas como superficie]].

| Requisito | Por qué |
| --------- | ------- |
| El SSID está en la PNL del cliente | Es lo que le hace responder |
| La red existe en 2,4/5 GHz con WPA2 | El M2 sirve para `-m 22000` |
| Tarjeta corriente de 2,4 GHz | Realtek o Atheros, las de siempre |

Si la red es **6 GHz puro con SAE**, el atajo no aplica: no hay M2 crackeable, el cliente exige SAE y lo que se obtiene es el repertorio de [[06 - WPA3-SAE - fuerza bruta online y sus límites]].

# Qué cambia en el reconocimiento

```mermaid
graph TD
    A["Reconocimiento en 2,4/5 GHz"] --> B["Beacons cada 100 ms<br/>Escaneo pasivo barato"]
    C["Reconocimiento en 6 GHz"] --> D["Beacons escasos por diseño<br/>+ FILS Discovery"]
    C --> E["PSC: sólo unos pocos canales<br/>merecen sondeo activo<br/>(6 en la UE, 15 en EEUU)"]
    C --> F["RNR: el AP de 2,4/5 GHz<br/>DELATA al de 6 GHz"]
```

La tercera vía es la que convierte el reconocimiento de 6 GHz en algo abordable, y se desarrolla en [[01 - Descubrimiento de APs en 6 GHz]]: <mark style="background: #FFB86CA6;">un AP de 2,4 o 5 GHz colocalizado anuncia en sus beacons el canal y la clase de operación de su radio de 6 GHz</mark>. Se enumera la banda alta sin tener radio para ella.

# El mapa del sub-tema

| Nota | Qué cubre |
| ---- | --------- |
| [[01 - Descubrimiento de APs en 6 GHz]] | PSC, RNR, FILS Discovery, y cómo enumerar sin radio |
| [[02 - MLO y la superficie de Wi-Fi 7]] | Un cliente, varios enlaces, una sola PTK |
| [[03 - Captura y herramientas en la banda alta]] | Qué funciona, qué no, y los huecos del arsenal |

> [!info]+ Fuentes de esta nota
> La lista de chipsets conocidos como funcionales y los no recomendados, la frase sobre `mt76` y la cita sobre capturar handshakes de clientes de 5/6 GHz desde 2,4 GHz, del [README de `ZerBea/hcxdumptool`](https://github.com/ZerBea/hcxdumptool) (último *push* 2026-12-01, API de GitHub el 2026-12-16). Que 6 GHz exige WPA3 o Enhanced Open con PMF, y las reglas de potencia LPI, están desarrollados con sus fuentes en [[01 - Bandas, canales y regulación del espectro]] y [[00 - El estándar 802.11 y sus generaciones]].
