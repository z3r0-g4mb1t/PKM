---
tags:
  - Wi-Fi/Evil-Twin
  - Tipo/Arsenal
Descripción: "Qué hace y qué no hace cada pieza de hardware de bolsillo para evil twin, con el límite real de cada chipset y cuándo compensa frente a un portátil"
Fecha de actualización: 2026-12-16
Nota previa: "[[08 - evilginx y el robo de sesión con MFA]]"
Nota siguiente: "[[10 - Detección y evasión del evil twin]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

El hardware de bolsillo vende una promesa —"un evil twin que cabe en un bolsillo"— y la cumple sólo en parte. <mark style="background: #ADCCFFA6;">La diferencia que importa no es el precio ni el tamaño: es el **chipset** y qué puede hacer la radio</mark>. Un ESP32 no puede capturar un handshake WPA2 ni inyectar tramas arbitrarias, por mucho firmware que se le ponga.

# Lo que cada plataforma puede de verdad

| Plataforma | Radio | AP abierto + portal | Deauth | Captura de handshake | Enterprise |
| ---------- | ----- | ------------------- | ------ | -------------------- | ---------- |
| **ESP32 / ESP8266** | 2,4 GHz, HT20 | **Sí** | Sí (802.11 raw) | **No** | **No** |
| **Flipper + dev board** | El ESP32, no el Flipper | **Sí** | Con otro firmware | **No** | **No** |
| **Wi-Fi Pineapple** | 2,4 + 5 GHz, Atheros | Sí | Sí | **Sí** | Sí |
| **Raspberry Pi + adaptador** | El del adaptador | Sí | Sí | **Sí** | Sí |
| **Portátil + Alfa** | 2,4 / 5 / 6 GHz | Sí | Sí | Sí | Sí |

<mark style="background: #FF5582A6;">Las dos primeras filas no sirven para atacar una red WPA2</mark>. Sirven para una cosa concreta y sólo una: levantar un **AP abierto con un portal de phishing**. Eso es útil en un hotel, un aeropuerto o una cafetería, y es inútil contra una oficina con 802.1X.

# Flipper Zero: qué es exactamente

El Flipper Zero **no tiene radio Wi-Fi**. Su chip es un STM32 con sub-GHz, NFC, infrarrojos y BLE. Todo lo que hace en Wi-Fi lo hace a través de una **placa de expansión con un ESP32**, y el Flipper es la pantalla, el teclado y la tarjeta SD.

El proyecto de referencia es `bigbrodude6119/flipper-zero-evil-portal`. Su propio README lo describe sin adornos:

> *"This project will turn your Wi-Fi dev board into an open access point. When users try to connect to this access point they will be served a fake login screen. User credentials are sent to the Flipper and logged on the SD card."*

| Placa soportada | Nota |
| --------------- | ---- |
| Wi-Fi dev board oficial de Flipper | Los `.bin` precompilados son para ésta |
| ESP32-S2 alternativas | *"can use the same `.bin` files as the official dev board"* |
| ESP32-WROOM | Tiene sus propios `.bin` y **requiere conexiones de pines específicas** |
| Cualquier otra | Hay que compilar desde el IDE de Arduino |

> [!warning]+ El estado del proyecto, dicho por su autor
> El README advierte: *"I am not a C developer and I am using this project as a way to learn more about esp32, flipper zero and, C programming."* Último *push*: **26 de julio de 2024**.
>
> <mark style="background: #FFB8EBA6;">No es una herramienta mantenida, es un proyecto de aprendizaje con 2,4k estrellas</mark>. Funciona, pero no hay que esperar que soporte un flujo moderno de portal, HTTPS, ni nada que no sea un formulario HTTP plano.

# ESP32 Marauder: el que sí está vivo

`justcallmekoko/ESP32Marauder` es la referencia del ecosistema ESP32 y, a diferencia del anterior, está **muy activo**: v1.21.1 publicada el 3 de diciembre de 2026, con *push* el mismo día que se escribe esta nota.

| Capacidad | Realidad |
| --------- | -------- |
| Escaneo y *wardriving* con GPS | Sí, y bien: exporta a formato WiGLE |
| Deauth e inyección de tramas | Sí |
| Beacon spam y clonado de SSID | Sí |
| Evil portal | Sí |
| **Captura de handshake WPA2** | <mark style="background: #FF5582A6;">No: el ESP32 no entrega tramas EAPOL en bruto de forma fiable</mark> |
| 5 GHz, 6 GHz | **No**: sólo 2,4 GHz |

Corre tanto en placas ESP32 sueltas como sobre el Flipper, y su mejor uso en un engagement no es el ataque: es el **reconocimiento de bajo perfil**. Un ESP32 con batería en un bolsillo recorriendo un edificio produce un mapa de SSID, BSSID, canales y cifrados sin que nadie vea a nadie con un portátil abierto.

```text
Uso realista:  reconocimiento  ✓✓✓
               beacon spam     ✓✓
               evil portal     ✓✓
               ataque a WPA2   ✗
```

# Wi-Fi Pineapple y las alternativas

La Pineapple de Hak5 es la única de las comerciales con radios de verdad y una interfaz pensada para el ataque. Sus pegas son conocidas: precio, y <mark style="background: #FFB86CA6;">una firma de fabricante tan reconocible que cualquier WIDS con una lista de OUI la identifica</mark>.

La alternativa seria es una Raspberry Pi con adaptadores propios. `koutto/pi-pwnbox-rogueap` (push 2026-06-08, 2,1k estrellas) es el conjunto de scripts de referencia para montarla: automatiza la instalación de toda la pila —`hostapd-mana`, `airgeddon`, `EAPHammer`, `bettercap`— sobre una Pi.

| Opción | Coste | Capacidad | Discreción |
| ------ | ----- | --------- | ---------- |
| ESP32 suelto | Muy bajo | Mínima | **Máxima** |
| Flipper + dev board | Bajo | Mínima | Alta, pero el Flipper llama la atención |
| Pi + 2 adaptadores | Medio | **Completa** | Alta: parece una caja cualquiera |
| Pineapple | Alto | Completa | **Baja**: OUI y firma conocidos |
| Portátil + Alfa | — | Completa | Nula en un pasillo |

# La elección por escenario

| Escenario | Hardware |
| --------- | -------- |
| Reconocimiento previo, sin levantar sospechas | ESP32 con Marauder y batería |
| Portal de phishing en un espacio público | Flipper + dev board, o ESP32 |
| Evil twin corporativo, Enterprise, 5 GHz | Pi con adaptadores, o portátil |
| Dejar un implante durante días | Pi con 4G, alimentada de la pared |
| Wi-Fi 6E / 7, 6 GHz | **Sólo** portátil con adaptador moderno → [[00 - Lo que cambia para el atacante en 6 GHz\|Wi-Fi 6E, 7 y MLO]] |

La penúltima fila es la que más valor aporta en un red team largo: <mark style="background: #8000E1A6;">una Pi con módem celular dejada en una sala de reuniones convierte un ataque de Wi-Fi con ventana de dos horas en una presencia de dos semanas</mark>. Requiere acceso físico, lo que la pone en el terreno del red team físico, no del pentest de Wi-Fi.

Y la última es la limitación que redefine el maletín en 2026: **ninguna** de las plataformas de bolsillo llega a 6 GHz. Un parque Wi-Fi 6E moderno es invisible para un ESP32.

> [!info]+ Fuentes de esta nota
> Descripción, placas soportadas y la advertencia del autor sobre su propio nivel de C, citadas literalmente del [README de `bigbrodude6119/flipper-zero-evil-portal`](https://github.com/bigbrodude6119/flipper-zero-evil-portal). Versiones, fechas de *release* y de último *push* de `ESP32Marauder`, `flipper-zero-evil-portal` y `pi-pwnbox-rogueap`, consultadas en la API de GitHub el 2026-12-16. La ausencia de radio Wi-Fi en el Flipper Zero y la necesidad de la placa ESP32 están en la [documentación oficial de Flipper](https://docs.flipper.net/). Las bandas soportadas por el ESP32 (sólo 2,4 GHz) son las de su hoja de datos de Espressif.
