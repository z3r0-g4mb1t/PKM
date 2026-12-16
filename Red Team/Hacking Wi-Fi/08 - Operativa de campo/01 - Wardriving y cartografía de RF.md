---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Enumeracion
Descripción: "Convertir una captura con GPS en un mapa de cobertura: cadena GPSD, qué herramienta usar para cada salida y por qué el mapa es el entregable que convence"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Metodología de un engagement Wi-Fi]]"
Nota siguiente: "[[02 - La base de datos del engagement]]"
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

<mark style="background: #ADCCFFA6;">La cartografía de RF responde a una pregunta que ninguna otra técnica responde: **hasta dónde llega la red del cliente**</mark>. Y esa respuesta —un plano con la calle, el aparcamiento y el edificio de enfrente dentro de la cobertura— suele ser el entregable que mueve presupuesto.

Es además la fase más barata: sólo se escucha.

# La cadena de GPS

```mermaid
graph LR
    A["Receptor GPS<br/>USB o móvil"] --> B["gpsd<br/>demonio"]
    B -->|"puerto 2947"| C["airodump-ng<br/>--gpsd"]
    B -->|"puerto 2947"| D["kismet"]
    B -->|"puerto 2947"| E["sparrow-wifi"]
    C --> F[".csv + .kismet.csv<br/>+ .gps"]
    D --> G[".kismet (SQLite)"]
    E --> H["KML / mapa en vivo"]
```

`gpsd` es el intermediario obligado: habla con el receptor y sirve la posición por red a cualquier cliente.

```shell-session
$ sudo gpsd -n -D 2 /dev/ttyUSB0
$ cgps -s
```

| Comprobación | Qué mirar |
| ------------ | --------- |
| `cgps -s` muestra latitud y longitud | Si no, no hay *fix*: hay que salir al exterior |
| El campo `Status` dice `3D FIX` | Con `2D FIX` la altitud es basura |
| Número de satélites ≥ 4 | Menos es un *fix* poco fiable |

> [!warning]+ El error que arruina la salida de campo
> Arrancar la captura **antes** de tener *fix* produce un fichero donde las primeras redes no tienen coordenadas, y eso no se arregla después. <mark style="background: #FF5582A6;">Comprobar `cgps -s` antes de cada sesión es obligatorio</mark>, y en interiores hay que esperar a que el receptor lo consiga desde una ventana.
>
> Un móvil Android con `GPSD Forwarder` o `SharedGPS` sirve de receptor y suele conseguir *fix* más rápido que un USB barato, porque usa también las redes y los satélites asistidos.

# `airodump-ng`: la captura que alimenta todo

```shell-session
$ sudo airodump-ng wlan0mon -w scan --manufacturer --wps --gpsd
```

| Flag | Qué añade al fichero |
| ---- | -------------------- |
| `-w scan` | Prefijo de los ficheros de salida |
| `--manufacturer` | **Resuelve el OUI** a fabricante |
| `--wps` | Información de WPS de cada AP |
| `--gpsd` | Coordenadas, tomando la posición de `gpsd` |

<mark style="background: #FFB86CA6;">Esos tres flags son los que `wifi_db` necesita para rellenar sus tablas</mark>, y omitirlos significa repetir la salida de campo. Es exactamente el comando que recomienda su documentación → [[02 - La base de datos del engagement]].

Los ficheros resultantes:

| Fichero | Contenido |
| ------- | --------- |
| `scan-01.cap` | Las tramas: handshakes, EAP, beacons |
| `scan-01.csv` | Tabla de AP y clientes |
| `scan-01.kismet.csv` | Formato Kismet heredado |
| `scan-01.kismet.netxml` | XML con los detalles por red |
| `scan-01.log.csv` | **El registro con coordenadas** |

# Qué herramienta para qué salida

| Necesidad | Herramienta | Estado |
| --------- | ----------- | ------ |
| Captura que alimente una base de datos | `airodump-ng` | Activo |
| **Vista en vivo con espectro y mapa** | `sparrow-wifi` | push 2026-11-20, 1,7k ★ |
| Captura larga, multi-radio, con WIDS | `kismet` | push **2026-12-16**, 2,3k ★ |
| Contribuir o consultar cobertura global | WiGLE | Servicio |
| Diagnóstico rápido de canales en escritorio | `LinSSID` | Marginal |

`sparrow-wifi` es el que más se infravalora: <mark style="background: #8000E1A6;">combina el escaneo Wi-Fi con un analizador de espectro (si hay HackRF o un dispositivo SDR) y lo pinta sobre un mapa en tiempo real</mark>, además de poder funcionar como agente remoto en una Raspberry Pi. Para una demostración ante un cliente no hay nada mejor.

```shell-session
$ python3 sparrowwifi.py
$ python3 sparrowwifiagent.py --port 8020   # en la Pi, modo remoto
```

`kismet` es la elección para una captura larga y desatendida: escribe a una base de datos SQLite (`.kismet`) en vez de a ficheros planos, soporta varias radios a la vez y trae su propio catálogo de alertas de WIDS → [[02 - Alertas y uso como WIDS]].

# Del fichero al mapa

En la práctica hay tres caminos, y conviene conocerlos los tres:

| Camino | Cómo |
| ------ | ---- |
| **Kismet → KML** | `kismetdb_to_kml --in captura.kismet --out mapa.kml` |
| **Kismet → WiGLE CSV** | `kismetdb_to_wiglecsv --in captura.kismet --out wigle.csv` |
| **sparrow-wifi** | Exporta KML directamente desde la interfaz |

```shell-session
$ kismetdb_to_kml --in sesion.kismet --out cobertura.kml
$ kismetdb_to_wiglecsv --in sesion.kismet --out sesion-wigle.csv
```

<mark style="background: #FFB8EBA6;">El KML se abre en Google Earth y es el entregable visual</mark>; el CSV de WiGLE es el formato de intercambio del ecosistema y sirve tanto para subir como para comparar con lo que ya hay publicado.

# WiGLE: la parte de OSINT

WiGLE es una base de datos pública de redes geolocalizadas, alimentada por voluntarios desde 2001. Para un engagement tiene dos usos y uno de ellos es delicado:

| Uso | Valor |
| --- | ----- |
| **Consultar** el SSID del cliente antes de ir | Ubicaciones, BSSID históricos, cifrado anterior |
| Buscar SSID corporativos en otras ubicaciones | <mark style="background: #FFB86CA6;">Delegaciones y oficinas no declaradas en el alcance</mark> |
| Subir la captura propia | **Publica la red del cliente**: casi nunca aceptable |

> [!danger]+ No subir capturas de un engagement
> Subir a WiGLE publica los BSSID, los SSID y las coordenadas de la infraestructura del cliente en una base de datos consultable por cualquiera, de forma permanente. <mark style="background: #FF5582A6;">Es una fuga de información del cliente provocada por el auditor</mark>, y las herramientas que exportan a formato WiGLE invitan a hacerlo sin pensar.
>
> La consulta sí es legítima y es reconocimiento previo de manual. Requiere cuenta y su API tiene límites por día.

El segundo uso es el que da resultados inesperados: un SSID corporativo distintivo buscado en WiGLE revela a veces sedes que no estaban en el alcance, lo que es a la vez un hallazgo y una pregunta para el cliente.

# El entregable

| Pieza | Qué demuestra |
| ----- | ------------- |
| **Mapa de cobertura** (KML sobre plano) | Hasta dónde se puede atacar desde fuera |
| Tabla de AP con coordenadas | Inventario verificado frente al declarado |
| **APs no inventariados** | Rogues, o equipo de sombra |
| SSID visibles desde la vía pública | Superficie accesible sin entrar al edificio |
| Potencia excesiva en los AP perimetrales | Recomendación concreta y barata |

La última es la recomendación más fácil de aplicar y la que menos se hace: <mark style="background: #8000E1A6;">bajar la potencia de los AP del perímetro reduce la superficie sin afectar a la cobertura interior</mark>, y el mapa es la prueba de que hace falta.

> [!info]+ Fuentes de esta nota
> Flags `--manufacturer`, `--wps` y `--gpsd` de `airodump-ng`, de la [documentación de Aircrack-ng](https://www.aircrack-ng.org/doku.php?id=airodump-ng) y del comando que recomienda el README de [`r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db). Utilidades `kismetdb_to_kml` y `kismetdb_to_wiglecsv`, de la [documentación de Kismet](https://www.kismetwireless.net/docs/). Modo agente remoto de `sparrow-wifi`, de su [README](https://github.com/ghostop14/sparrow-wifi). Fechas de último *push* y estrellas de `kismet`, `sparrow-wifi` y `wifi_db`, de la API de GitHub el 2026-12-16.

# Qué se hace con esos datos

La cartografía es la materia prima; el análisis es otro sub-tema. Correlacionar dispositivos pese a la aleatorización de MAC, geolocalizar un BSSID y acotar legalmente lo recogido están en [[00 - Qué revela un dispositivo sin conectarse a nada]] y siguientes. <mark style="background: #FF5582A6;">El punto que más afecta a esta nota es el de los terceros</mark>: una captura hecha en la acera del cliente contiene dispositivos de personas que no han autorizado nada, y hay que filtrarla **al guardar**, no al redactar → [[03 - Arsenal, legalidad y detección del rastreo]].
