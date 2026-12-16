---
tags:
  - Wi-Fi
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Conciencia espectral en una sola plataforma: Wi-Fi, Bluetooth, SDR, GPS y detección de drones por RemoteID, con agente remoto para desplegar en una Pi"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[sparrow-wifi.base|sparrow-wifi]]"
---

<mark style="background: #ADCCFFA6;">`sparrow-wifi` dejó de ser un escáner de Wi-Fi hace tiempo: hoy es una plataforma de conciencia espectral que une Wi-Fi, Bluetooth, análisis de espectro por SDR, GPS y detección de drones</mark>. Para una demostración ante un cliente, o para un despliegue remoto en una Raspberry Pi, no hay nada equivalente en el ecosistema libre.

| | |
| - | - |
| Repositorio | [`ghostop14/sparrow-wifi`](https://github.com/ghostop14/sparrow-wifi) |
| Último *push* | 2026-11-20 |
| Estrellas | 1 657 |
| Lenguaje | Python 3 |
| Bandas | 2,4 y 5 GHz |

# Las tres piezas

| Componente | Qué es | Para qué |
| ---------- | ------ | -------- |
| **Sparrow-WiFi** | GUI de escritorio | El trabajo interactivo |
| **Sparrow Agent** | *"Headless HTTP server"* | <mark style="background: #FFB86CA6;">Escaneo remoto, despliegue en Pi, drones y vehículos</mark> |
| **Sparrow DroneID** | Aplicación web | Detección de drones por RemoteID |

```shell-session
$ python3 sparrowwifi.py                      # GUI
$ python3 sparrowwifiagent.py --port 8020     # agente, en la Pi
```

El agente y DroneID exponen **API REST en JSON**, lo que permite consultar resultados, lanzar escaneos y meter la información en otros flujos de trabajo. Esa es la diferencia operativa con `kismet` o `airodump-ng`: <mark style="background: #8000E1A6;">es una fuente de datos consultable por programa, no un fichero que hay que parsear después</mark>.

# Capacidades del GUI

| Capacidad | Detalle |
| --------- | ------- |
| **Hunt mode** | *"high sample rates and telemetry windows for locating WiFi and Bluetooth sources"* |
| **Análisis de espectro** | 2,4 y 5 GHz, con **Ubertooth One** o **HackRF One** |
| Bluetooth | Anuncios BLE, iBeacon (detectar y emitir), modo promiscuo con Ubertooth |
| **GPS** | `gpsd`, coordenadas fijas, o **MAVLink** (GPS de dron) |
| Cartografía | Google Maps / OpenStreetMap con las trazas de GPS |
| **Plugin Falcon** | Integración con `aircrack-ng`: monitor, SSID ocultos, deauth, captura WEP/WPA |
| Elasticsearch / OpenSearch | Indexado **ECS 8.17**, con dashboards de Kibana incluidos |

El *hunt mode* es la función que justifica la herramienta por sí sola: <mark style="background: #FF5582A6;">sirve para **localizar físicamente** un emisor</mark>, que es el problema real cuando aparece un AP no inventariado en el reconocimiento y hay que decirle al cliente dónde está. Un escáner dice que existe; `sparrow-wifi` en *hunt mode* lleva hasta él.

El plugin **Falcon** convierte la herramienta en algo más que pasivo: integra `aircrack-ng` para poner la tarjeta en modo monitor, descubrir SSID ocultos, desautenticar y capturar handshakes desde la misma interfaz.

> [!warning]+ Esa integración no exime del alcance
> Que la deauth esté a un clic en una interfaz gráfica no la hace menos destructiva. Sigue siendo denegación de servicio contra usuarios reales → [[00 - Metodología de un engagement Wi-Fi]].

# El agente: el despliegue que cambia el engagement

<mark style="background: #FFB8EBA6;">Un agente en una Raspberry Pi convierte una ventana de dos horas en una captura de varios días</mark>, consultable por API desde fuera. Es el mismo razonamiento que la caja de campo de [[09 - Hardware de campo - Flipper, ESP32 y Pineapple]], pero con la ventaja de que los datos salen estructurados.

Una mejora de abril de 2026 que importa si se consulta el agente desde varios sitios: el *"single-flight WiFi scan coalescing"*. Antes, varios clientes HTTP pidiendo `/wireless/networks/<iface>` a la vez disparaban N escaneos `iw scan` redundantes que se serializaban en el bloqueo por interfaz, multiplicando la latencia. Ahora el primero escanea y los demás esperan y comparten su resultado.

# Detección de drones

Novedad de abril de 2026, y es un terreno que ninguna otra herramienta de pentest Wi-Fi toca:

| Vía | Qué decodifica |
| --- | -------------- |
| **Wi-Fi** | ASTM F3411 NAN, elementos de *vendor* en beacons, y el DroneID propietario de **DJI** |
| **Bluetooth LE** | ASTM F3411 BT4/BT5 Legacy advertising, UUID `0xFFFA` |

| Función | Detalle |
| ------- | ------- |
| Superposición de geozonas | Alertas multi-estado, con integración de Slack |
| Exportación | KML, y **Cursor-on-Target** (TAK) |
| Indexado | ECS 8.17 con espacio de nombres `droneid.*` |

<mark style="background: #8000E1A6;">Para una auditoría de seguridad física, esto es material de informe</mark>: los drones con RemoteID emiten su identificador, su posición y a menudo la del operador, en abierto. Detectarlos y mapearlos en el perímetro de un cliente es un servicio que casi nadie ofrece y que se monta con esta herramienta y una antena.

# Cuándo usarlo frente a las alternativas

| Necesidad | Herramienta |
| --------- | ----------- |
| Captura larga, desatendida, con WIDS | `kismet` → [[00 - Introducción a Kismet]] |
| Captura que alimente una base de datos | `airodump-ng` → [[00 - wifi_db]] |
| **Demostración visual ante el cliente** | **`sparrow-wifi`** |
| **Localizar físicamente un emisor** | **`sparrow-wifi`** en *hunt mode* |
| **Espectro, no sólo Wi-Fi** | `sparrow-wifi` con HackRF |
| Despliegue remoto con API | `sparrow-wifi` en modo agente |
| Bluetooth y BLE | `sparrow-wifi`, o herramientas dedicadas |
| Drones | `sparrow-wifi` DroneID |

La cartografía completa, con la cadena de GPS y la exportación a KML, está en [[01 - Wardriving y cartografía de RF]].

> [!info]+ Fuentes de esta nota
> Todas las capacidades, los tres componentes, el *hunt mode*, el plugin Falcon, el soporte de HackRF/Ubertooth/MAVLink, el indexado ECS 8.17, la detección de RemoteID (ASTM F3411, UUID `0xFFFA`, DJI DroneID) y la mejora de *"single-flight WiFi scan coalescing"* de abril de 2026, del [README de `ghostop14/sparrow-wifi`](https://github.com/ghostop14/sparrow-wifi), consultado el 2026-12-16. Último *push* y estrellas, de la API de GitHub la misma fecha.
