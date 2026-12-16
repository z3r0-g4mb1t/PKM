---
tags:
  - Wi-Fi/Rastreo
  - OSINT
  - Tipo/Arsenal
Descripción: "Las herramientas de rastreo pasivo con su estado, el marco legal español y europeo que lo acota, y por qué el rastreo puro es indetectable"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - Geolocalizar un BSSID y a quien lo lleva encima]]"
Nota siguiente: 
Area: "[[Rastreo inalámbrico.base|Rastreo inalámbrico]]"
---

El rastreo inalámbrico tiene un arsenal corto, y lo interesante es por qué: <mark style="background: #ADCCFFA6;">la parte técnica es trivial —capturar y correlacionar— y la parte difícil es legal</mark>. Las herramientas llevan años estables porque no hay nada que romper.

# El arsenal

| Herramienta | Último push | ★ | Para qué |
| ----------- | ----------- | - | -------- |
| **`kismet`** | **2026-12-16** | 2 300 | Captura larga, desatendida, con base de datos → [[00 - Introducción a Kismet]] |
| **`wifi_db`** | 2026-12-07 | 147 | Capturas → SQLite consultable → [[00 - wifi_db]] |
| **`sparrow-wifi`** | 2026-11-20 | 1 657 | Modo *hunt*, GPS, espectro, agente remoto → [[00 - sparrow-wifi]] |
| `pwnagotchi` (`jayofelony`) | 2026-09-28 | 3 058 | Recolección autónoma y desatendida |
| `airodump-ng` | Activo | — | Captura puntual con GPS → [[01 - Wardriving y cartografía de RF]] |
| `tshark` | Activo | — | Correlación por huella y secuencia |

<mark style="background: #FFB8EBA6;">`kismet` es la pieza central y la única diseñada para esto</mark>: mantiene estado por dispositivo a lo largo de días, registra primera y última aparición, y lo guarda en una base de datos consultable con SQL en vez de en un `.cap` que hay que reprocesar.

```shell-session
# Para RASTREO de dispositivos: modo normal, sin override
$ sudo kismet -c wlan0

# Para INVENTARIO de APs (wardriving): el override recorta mucho
$ sudo kismet -c wlan0 --override wardrive
```

> [!danger]+ `--override wardrive` apaga justo lo que hace falta para rastrear
> Es el error de configuración más caro de esta área, porque el modo parece el adecuado y no lo es. El propio `kismet_wardrive.conf` avisa al arrancar: *"This turns off tracking non-AP devices and most packet logging"*. En concreto pone:
>
> | Opción | Efecto | Consecuencia para el rastreo |
> | ------ | ------ | --------------------------- |
> | `dot11.ap_only_survey=true` | Sólo rastrea APs | <mark style="background: #FF5582A6;">No registra clientes ni dispositivos que sondean</mark> |
> | `dot11.keep_ietags=false` | No guarda los IE en RAM | **Mata la huella de elementos de información** → [[01 - Derrotar la aleatorización de MAC]] |
> | `dot11.fingerprint.enabled=false` | Sin huella de dispositivo | Sin correlación entre MAC aleatorias |
> | `dot11.sources.option=filter_mgmt,true` | Sólo gestión y EAPOL | Se pierden los datos |
> | `dot11.keep_eapol=false` | No guarda EAPOL | Sin handshakes |
>
> <mark style="background: #8000E1A6;">Dicho de otro modo: el modo wardrive sirve para contar redes, no para seguir personas</mark>. Para lo segundo se usa la configuración normal, que consume más RAM y más disco precisamente porque guarda lo que hace falta.

El `override` sí activa automáticamente el formato de WiGLE (`logging.types+=wiglecsv`), lo que explica por qué se asocia al wardriving. Para convertir una captura ya hecha:

```shell-session
$ kismetdb_to_wiglecsv --in captura.kismet --out inventario.csv
```
Las consultas que importan se hacen sobre la base de datos de Kismet, no sobre la captura. La tabla `devices` tiene una fila por dispositivo —con `UNIQUE(phyname, devmac)`— y éstas son sus columnas útiles:

| Columna | Tipo | Para qué sirve |
| ------- | ---- | -------------- |
| `devmac` | `TEXT` | La MAC observada (aleatoria o no) |
| `phyname` | `TEXT` | Qué radio la vio: `IEEE802.11`, `Bluetooth`, `RTL433`… |
| `type` | `TEXT` | `Wi-Fi AP`, `Wi-Fi Client`, `Wi-Fi Device`, `Wi-Fi Ad-Hoc`, `Wi-Fi Bridged`, `Wi-Fi WDS` |
| `first_time` / `last_time` | `INT` | Marcas de tiempo Unix de primera y última aparición |
| `strongest_signal` | `INT` | dBm más alto observado: proxy de cercanía |
| `avg_lat` / `avg_lon` | `REAL` | <mark style="background: #FF5582A6;">Posición media del dispositivo</mark>, si había GPS |
| `min_lat`…`max_lon` | `REAL` | Rectángulo que acota dónde se le vio |
| `bytes_data` | `INT` | Volumen de datos: distingue uso real de presencia |
| `device` | `BLOB` | El objeto completo del dispositivo, con sus IE |

```sql
SELECT devmac, type, strongest_signal, bytes_data,
       datetime(first_time,'unixepoch') AS visto_primero,
       datetime(last_time,'unixepoch')  AS visto_ultimo,
       (last_time - first_time)/3600.0  AS horas_presente
FROM devices
WHERE phyname = 'IEEE802.11' AND type = 'Wi-Fi Client'
ORDER BY horas_presente DESC
LIMIT 20;
```

<mark style="background: #8000E1A6;">Ordenar por permanencia separa en una consulta a los residentes de los transeúntes</mark>: un dispositivo visto durante ocho horas es personal del edificio; uno visto quince minutos es alguien que pasaba. Esa distinción es la que convierte una captura en inteligencia.

> [!important]+ El rectángulo de localización es el dato sensible, no la MAC
> Las seis columnas de latitud y longitud convierten cada fila en un **patrón de movimiento**: dónde se vio por primera vez, dónde por última, y el área que cubre. Con `avg_lat`/`avg_lon` y `last_time` se reconstruye una rutina.
>
> Kismet distingue además esa posición de la que el propio dispositivo **declara** (`reported_*`, para ADS-B, AIS o Remote ID), que vale `0` cuando no declara ninguna.

# `pwnagotchi` y la recolección autónoma

| | |
| - | - |
| Repositorio activo | `jayofelony/pwnagotchi` (el original `evilsocket` está archivado) |
| Último push | 2026-09-28, 3 058 ★ |
| Qué hace | Dispositivo autónomo que recoge handshakes y presencia sin operador |

> [!danger]+ Un `pwnagotchi` emite, y mucho
> La gracia del proyecto es que **desautentica** para provocar handshakes. Eso no es rastreo pasivo: es ruido constante en todas las bandas que cubre, y queda registrado en cualquier WIDS.
>
> <mark style="background: #FF5582A6;">Para inteligencia pasiva es la herramienta equivocada</mark>. Para recolección de material criptográfico en una ventana acordada, puede valer. Confundir las dos cosas convierte un reconocimiento silencioso en un incidente.

# El marco legal

Ésta es la parte que decide si el trabajo se hace o no, y en España es concreta:

| Norma | Qué cubre |
| ----- | --------- |
| **Art. 197.1 CP** | Interceptación de telecomunicaciones |
| **Art. 197 bis CP** | Acceso no autorizado a sistemas |
| **RGPD** | El tratamiento de MAC, huellas y trazas como **dato personal** |
| ETSI EN 300 328 / EN 301 893 | Límites de potencia y canal |
| Decisión (UE) 2021/1067 | 6 GHz: sólo LPI/VLP en interiores |

<mark style="background: #FFB86CA6;">El punto que más se pasa por alto es el RGPD</mark>: una dirección MAC asociada a una posición y a un horario es un dato personal aunque no haya nombre, porque identifica indirectamente a una persona. Una tabla de "dispositivo, huella, visto de 08:12 a 17:40, posición" es un fichero de datos personales, con todo lo que eso implica.

| Requisito del engagement | Por qué |
| ------------------------ | ------- |
| **Autorización escrita** del titular | Art. 197 bis |
| **Alcance geográfico acotado** | <mark style="background: #FF5582A6;">Las ondas no respetan el perímetro del cliente</mark> |
| Base legal para el tratamiento | RGPD |
| Plazo de retención y borrado | RGPD |
| No subir capturas a servicios públicos | Publica a terceros no consentidos |

> [!danger]+ El problema de los terceros
> Una captura hecha en la acera de la oficina del cliente contiene los dispositivos de los viandantes, de los vecinos y de los clientes del bar de enfrente. <mark style="background: #8000E1A6;">Esas personas no han autorizado nada y no son parte del contrato</mark>.
>
> La práctica correcta es filtrar por el alcance acordado **antes** de guardar nada: restringir a los BSSID del cliente y a los clientes asociados a ellos, y descartar el resto en el procesado, no en el informe. El marco completo está en [[00 - Metodología de un engagement Wi-Fi]].

El filtrado se hace con **BPF compilado**, en la captura y no después. `hcxdumptool` lo compila él mismo:

```shell-session
# 1 · Compilar un filtro que sólo deje pasar el BSSID del cliente
$ hcxdumptool --bpfc="wlan addr3 112233445566" > filter.bpf

# 2 · Capturar aplicándolo
$ sudo hcxdumptool -i wlan0 -w captura.pcapng --bpf=filter.bpf
```

| Opción | Qué hace |
| ------ | -------- |
| `--bpfc=<filtro>` | *"compile Berkeley Packet Filter (BPF) and exit"* — compila y sale |
| `--bpf=<fichero>` | Carga el filtro compilado y lo aplica a la captura |
| `--bpfd=<modo>` | Formato de salida: `0` decimal, `3` ASM estilo `tcpdump` |
| `--bpfo=<0\|1>` | Optimización del código (activada por defecto) |

> [!warning]+ No existe ningún `--filtermode` ni `--filterlist_ap`
> Son opciones de versiones **antiguas** de `hcxdumptool` que circulan en guías desactualizadas, y <mark style="background: #FF5582A6;">tampoco existen en `hcxpcapngtool`</mark>, que sólo acepta `--essidlist`, `--max-essids`, `--prefix` y similares. En la rama actual el filtrado es BPF y nada más.
>
> Para la sintaxis del filtro, el propio binario remite a `man pcap-filter`: `wlan addr3` es el BSSID en una trama de datos, `addr1`/`addr2` son destino y origen.

<mark style="background: #FFB86CA6;">La limitación real es el tamaño</mark>: el filtro no puede pasar de `BPF_MAXINSNS` instrucciones, así que una lista larga de BSSID no cabe en un solo filtro. Con varios BSSID se encadena con `or` y, si no cabe, se captura por tandas.

# Qué ve el defensor

| Actividad | Señal | Detectabilidad |
| --------- | ----- | -------------- |
| **Captura pasiva pura** | **Ninguna** | <mark style="background: #FF5582A6;">Nula</mark> |
| Lectura de RNR desde 2,4 GHz | Ninguna | Nula → [[01 - Descubrimiento de APs en 6 GHz]] |
| Consultas al servicio de posicionamiento | Ninguna en la red del cliente | Nula |
| Consultas a WiGLE | Ninguna | Nula |
| Barrido activo con probe requests | Probe Requests de una MAC desconocida | Baja |
| AP señuelo para forzar la MAC real | Beacons de un BSSID nuevo | **Alta** |
| `pwnagotchi` desautenticando | Deauth masiva | **Muy alta** |

<mark style="background: #8000E1A6;">Las cuatro primeras filas no dejan rastro alguno</mark>, y ésa es la razón de fondo por la que el rastreo inalámbrico es el primer paso de cualquier engagement serio: se construye el modelo del objetivo —qué dispositivos hay, de quién, con qué rutina, qué redes conocen— antes de emitir la primera trama.

La asimetría es total: el defensor no puede detectar que lo están perfilando, sólo puede reducir lo que hay que recoger.

# Las defensas que sí funcionan

| Medida | Qué cierra |
| ------ | ---------- |
| **PMF obligatorio** | La provocación de handshakes → [[04 - Los límites reales de PMF]] |
| SSID corporativo poco identificable | La búsqueda en WiGLE por nombre |
| **No desactivar la MAC privada** por política | El identificador permanente → [[01 - Derrotar la aleatorización de MAC]] |
| 802.1X en lugar de filtrado por MAC | Quita el motivo para desactivarla |
| Aleatorización de BSSID en APs móviles | El rastreo de flota → [[02 - Geolocalizar un BSSID y a quien lo lleva encima]] |
| WIPS con detección de SSID corporativo ajeno | El evil twin, no el rastreo |

<mark style="background: #FFB86CA6;">La tercera y la cuarta van juntas y son la recomendación más valiosa de todo el sub-tema</mark>: las organizaciones desactivan la MAC privada porque dependen del filtrado por MAC, y el filtrado por MAC no es un control de seguridad. Sustituirlo por 802.1X resuelve los dos problemas a la vez.

# Los huecos

1. **No hay herramienta que agrupe por huella de IE.** El método del paper de 2016 sigue sin implementación empaquetada: se hace con `tshark` y `sort`. `wifi_db` no tiene columna para la huella.
2. **No hay seguimiento automático por número de secuencia.** Encadenar identidades tras una rotación de MAC es manual.
3. **Nada implementa los ataques de temporización.** Son los más robustos y los únicos sin herramienta.
4. **No hay herramienta de higiene de capturas.** `--bpf` permite filtrar en la captura, pero hay que compilar el filtro a mano y cabe un número limitado de instrucciones; nada toma una lista de alcance y la aplica sola.

<mark style="background: #FF5582A6;">El hueco 4 es el que más falta hace y el más fácil de construir</mark>: un filtro que descarte todo dispositivo no asociado a los BSSID del cliente, aplicado en la captura y no en el informe, resolvería el problema de los terceros de raíz. Mientras no exista, el filtrado es disciplina del operador.

> [!info]+ Fuentes de esta nota
> Fechas de último *push* y estrellas de `kismet`, `wifi_db`, `sparrow-wifi` y `pwnagotchi`, de la API de GitHub el 2026-12-16. El esquema completo de la tabla `devices` (`first_time`, `last_time`, `devkey`, `phyname`, `devmac`, `strongest_signal`, el rectángulo `min_lat`…`max_lon`, `avg_lat`/`avg_lon`, los `reported_*`, `bytes_data`, `type`, `device BLOB` y la restricción `UNIQUE(phyname, devmac) ON CONFLICT REPLACE`) se leyó del `CREATE TABLE devices` de `kis_databaselogfile.cc` en el [código de Kismet](https://github.com/kismetwireless/kismet) el 2026-12-16; las cadenas exactas de `type` (`Wi-Fi AP`, `Wi-Fi Client`, `Wi-Fi Device`, `Wi-Fi Ad-Hoc`, `Wi-Fi Bridged`, `Wi-Fi WDS`), de `phy_80211.cc`. Lo que desactiva el modo wardrive (`dot11.ap_only_survey`, `dot11.keep_ietags`, `dot11.fingerprint.enabled`, `dot11.keep_eapol`, `filter_mgmt`) y que activa `logging.types+=wiglecsv`, de `conf/kismet_wardrive.conf` del mismo repositorio, con su aviso de arranque *"This turns off tracking non-AP devices and most packet logging"*. Las opciones de filtrado BPF (`--bpfc`, `--bpf`, `--bpfd` con sus cinco modos, `--bpfo`, el límite `BPF_MAXINSNS` y la remisión a `man pcap-filter`) se verificaron en `hcxdumptool.c` del [repositorio de ZerBea](https://github.com/ZerBea/hcxdumptool) el 2026-12-16; que `--filtermode` y `--filterlist_ap` **no existen** en la rama actual se comprobó buscándolas tanto en `hcxdumptool.c` como en `hcxpcapngtool.c` de `hcxtools`, sin resultados en ninguno. El marco legal español (arts. 197.1 y 197 bis CP), las normas ETSI EN 300 328 y EN 301 893 y la Decisión (UE) 2021/1067 están recogidos y citados en las notas de referencia del área y en [[01 - Bandas, canales y regulación del espectro]]. La consideración de la dirección MAC como dato personal sigue el criterio del RGPD sobre identificadores indirectos (considerando 30).
