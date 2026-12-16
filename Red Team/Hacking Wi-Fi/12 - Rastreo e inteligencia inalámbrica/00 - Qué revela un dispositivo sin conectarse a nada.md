---
tags:
  - Wi-Fi/Rastreo
  - OSINT
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "La inteligencia que se obtiene de un teléfono en modo avión parcial: probe requests, lista de redes preferidas, fabricante y rutina, sin asociarse ni atacar nada"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Derrotar la aleatorización de MAC]]"
Area: "[[Rastreo inalámbrico.base|Rastreo inalámbrico]]"
---

<mark style="background: #ADCCFFA6;">Un dispositivo con el Wi-Fi activado emite información continuamente aunque no esté conectado a nada</mark>. No hay que atacarlo, ni asociarse, ni descifrar: basta escuchar. Esa capa —pasiva, legal de recoger en abstracto pero no siempre de tratar— es la que convierte el Wi-Fi en una herramienta de inteligencia y no sólo de intrusión.

Para un engagement es el reconocimiento previo a todo lo demás. Para un bug bounty físico o una evaluación de ingeniería social, es el material.

# Qué se obtiene, y de dónde

| Dato | De qué trama | Para qué sirve |
| ---- | ------------ | -------------- |
| **Fabricante** | OUI de la MAC | Clasificar el parque, encontrar IoT antiguo |
| **SSID buscados** | Probe Request con SSID | <mark style="background: #FFB86CA6;">Dónde ha estado el dueño</mark> → [[01 - La lista de redes preferidas como superficie]] |
| **Huella del suplicante** | Elementos de información del probe | Identificar el dispositivo **sin su MAC** |
| **Presencia y horario** | Primera y última vez visto | Rutina, ocupación del edificio |
| **Potencia y variación** | RSSI | Distancia aproximada, movimiento |
| Capacidades | HT/VHT/HE IE | Generación del hardware |

<mark style="background: #8000E1A6;">La tercera fila es la que hace inútil la aleatorización de MAC</mark>, y es el tema de [[01 - Derrotar la aleatorización de MAC]]: los elementos de información que un dispositivo pone en sus probe requests son suficientemente distintivos como para reidentificarlo aunque la dirección cambie en cada sondeo.

# Por qué la PNL es la joya

Un dispositivo que sondea activamente pregunta por los SSID que conoce. Cada uno es un lugar donde su dueño ha estado:

```mermaid
graph LR
    A["Probe Requests<br/>de un teléfono"] --> B["SSID: Oficina-Corp"]
    A --> C["SSID: Hotel-Marina-Guest"]
    A --> D["SSID: MOVISTAR_A4F2"]
    A --> E["SSID: Aeropuerto_Free"]
    B --> F["Trabaja aquí"]
    C --> G["Viajó allí"]
    D --> H["Su casa, y el modelo<br/>de router del operador"]
```

| SSID observado | Qué cuenta |
| -------------- | ---------- |
| El corporativo | **Es empleado**: objetivo válido para evil twin |
| Uno de hotel con nombre único | Dónde ha dormido |
| `MOVISTAR_XXXX`, `vodafone-XXXX` | Su operador doméstico y su generación de router |
| Uno de otra empresa | Relación comercial, o empleo anterior |

<mark style="background: #FF5582A6;">Un solo SSID doméstico de operador, buscado en WiGLE, da la calle donde vive esa persona</mark>. Ése es el salto de "huella técnica" a "dato personal", y es donde el trabajo deja de ser técnico y pasa a estar regulado → [[03 - Arsenal, legalidad y detección del rastreo]].

> [!important]+ El sondeo con SSID está en retirada, no muerto
> iOS y Android modernos sondean mayoritariamente con **SSID vacío** (*wildcard*), que no revela la PNL. Pero siguen revelándola cuando buscan redes **ocultas**, en algunos ciclos de reconexión, y los dispositivos antiguos lo hacen siempre.
>
> <mark style="background: #FFB8EBA6;">El filtro útil es `wlan.ssid_len > 0` sobre probe requests</mark>: separa en una línea los dispositivos que delatan su PNL de los que no.

```shell-session
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype == 4 && wlan.ssid_len > 0' \
      -T fields -e wlan.sa -e wlan.ssid | sort -u
```

# Las dos preguntas que este sub-tema responde

```mermaid
graph TD
    A["Inteligencia inalámbrica"] --> B["¿Puedo seguir a ESTE dispositivo<br/>pese a la aleatorización?"]
    A --> C["¿Puedo situar en el mapa<br/>un BSSID o una persona?"]
    B --> D["Huella de IE + números<br/>de secuencia + timing"]
    C --> E["WiGLE + los servicios de<br/>posicionamiento de Apple y Google"]
```

La segunda es la que más ha cambiado desde 2024, con la publicación del trabajo que demostró que <mark style="background: #FFB86CA6;">el servicio de posicionamiento de Apple permite construir un mapa mundial de BSSID geolocalizados en días, sin autenticarse</mark> → [[02 - Geolocalizar un BSSID y a quien lo lleva encima]].

# El uso legítimo

Este material no es sólo para atacar. En una auditoría sirve para:

| Objetivo del engagement | Qué aporta |
| ----------------------- | ---------- |
| Seleccionar víctimas de evil twin | Quién lleva el SSID corporativo en la PNL |
| **Medir la fuga de información del parque** | Cuántos dispositivos delatan su PNL |
| Inventario de hardware sin tocar la red | Fabricantes y generaciones presentes |
| Demostrar exposición física | Qué se ve desde la acera |
| Detectar dispositivos no autorizados | Un AP de empleado, un hotspot de móvil |

<mark style="background: #8000E1A6;">La segunda y la cuarta son hallazgos de informe por sí solas</mark>: "desde la calle, sin asociarnos a nada, identificamos 34 dispositivos corporativos y 11 revelaban la lista completa de redes conocidas" es un hallazgo concreto, medible y con recomendación clara.

# El recorrido

| Nota | Qué cubre |
| ---- | --------- |
| [[01 - Derrotar la aleatorización de MAC]] | Huella de IE, secuencia, timing, y qué falla |
| [[02 - Geolocalizar un BSSID y a quien lo lleva encima]] | WiGLE, el servicio de Apple, y la defensa |
| [[03 - Arsenal, legalidad y detección del rastreo]] | Herramientas, el marco legal y qué ve el defensor |

La captura y la cartografía en sí están en [[01 - Wardriving y cartografía de RF]]; este sub-tema es lo que se hace **con** esos datos.

> [!info]+ Fuentes de esta nota
> El filtro `wlan.ssid_len` y el subtipo 4 para Probe Request se verificaron en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html). Que los elementos de información de los probe requests permiten identificar un dispositivo pese a la aleatorización, de *"Why MAC Address Randomization is not Enough: An Analysis of Wi-Fi Network Discovery Mechanisms"* (Vanhoef, Matte y Piessens, ACM AsiaCCS 2016), desarrollado en [[01 - Derrotar la aleatorización de MAC]]. El hallazgo sobre el servicio de posicionamiento de Apple, de *"Surveilling the Masses with Wi-Fi-Based Positioning Systems"* (Rye y Levin, IEEE S&P 2024), desarrollado en [[02 - Geolocalizar un BSSID y a quien lo lleva encima]].
