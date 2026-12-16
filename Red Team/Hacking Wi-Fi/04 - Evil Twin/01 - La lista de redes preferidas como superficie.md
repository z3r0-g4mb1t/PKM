---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Enumeracion
Descripción: "Qué filtra todavía un cliente sobre las redes que conoce, qué cerraron los sistemas operativos entre 2015 y 2026 y cómo se cosecha lo que queda"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Anatomía de un evil twin]]"
Nota siguiente: "[[02 - Evil twin contra WPA2-PSK]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

La **PNL** (*Preferred Network List*) es la lista de redes que un dispositivo recuerda. <mark style="background: #ADCCFFA6;">Históricamente, los clientes la anunciaban en voz alta: emitían `Probe Request` dirigidos preguntando uno por uno por cada SSID guardado</mark>. Eso permitía reconstruir dónde había estado un dispositivo y montar un evil twin de cualquier red de su historial, incluso sin estar cerca de ella.

Ese era el ataque. Entenderlo bien importa porque **ya casi no funciona**, y saber qué queda es lo que distingue un plan realista de uno copiado de 2016.

# Qué se emite y qué no

| Trama | Contenido | ¿Se sigue emitiendo? |
| ----- | --------- | -------------------- |
| `Probe Request` con SSID vacío | "¿Quién hay por aquí?" | **Sí**, constantemente |
| `Probe Request` dirigido | "¿Está `CasaDeJuan`?" | **Sólo para redes ocultas** en los SO modernos |
| `Association Request` | El SSID al que se conecta | Sí, inevitablemente |
| Elementos de capacidad | Modelo, fabricante, soporte de 802.11 | Sí: *fingerprint* del dispositivo |

```shell-session
# Probes dirigidos: el SSID va en wlan.ssid y no está vacío
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype == 4 && wlan.ssid' \
      -T fields -e wlan.sa -e wlan.ssid | sort -u

# Separar los genéricos (SSID de longitud cero) del resto
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype == 4' \
      -T fields -e wlan.sa -e wlan.ssid_len -e wlan.ssid | awk '$2 != 0'
```

<mark style="background: #FFB8EBA6;">El filtro `wlan.ssid` a secas es verdadero también para un SSID de longitud cero</mark> en algunas versiones, así que conviene comprobar `wlan.ssid_len` en vez de fiarse. Es un error de filtro que produce listas de "redes conocidas" llenas de entradas vacías.

# Lo que cerraron los sistemas operativos

```mermaid
timeline
    title Cierre progresivo de la fuga de la PNL
    2014-2015 : iOS 8 y Android 6 introducen MAC aleatoria en el escaneo
    2016-2019 : Windows 10 añade direcciones aleatorias y escaneo pasivo
    2019-2021 : iOS 14 y Android 10 : MAC aleatoria POR SSID en la conexión
    2022-2026 : El probe dirigido queda reservado a redes ocultas
```

Hoy, un dispositivo moderno y actualizado:

- **Escanea en pasivo**: escucha beacons en vez de preguntar.
- **Usa MAC aleatoria** para escanear y, lo más importante, **una MAC distinta por SSID** al conectarse.
- **Sólo pregunta por SSID concretos** si están marcados como ocultos en su perfil.

| Consecuencia | Para el atacante |
| ------------ | ---------------- |
| Menos SSID cosechables | El evil twin necesita conocer el SSID de otra forma |
| <mark style="background: #FF5582A6;">La MAC del cliente contra tu AP ≠ la que usa contra el real</mark> | No se puede correlacionar el reconocimiento con el ataque por MAC |
| Karma pierde casi todo su alcance | → [[03 - Karma, MANA y las respuestas dirigidas]] |
| **Las redes ocultas vuelven a filtrar** | Una red "oculta" hace que todos sus clientes la griten |

La última fila es la ironía operativa del asunto: ocultar el SSID, que se vende como medida de seguridad, **reintroduce exactamente la fuga que los SO cerraron**. Un cliente configurado para una red oculta emite probes dirigidos con su nombre allá donde vaya, y eso es un hallazgo concreto que reportar.

# De dónde sale el SSID si no de la PNL

Como la cosecha pasiva rinde poco, el SSID objetivo se obtiene de otras fuentes, y todas son mejores:

| Fuente | Cómo |
| ------ | ---- |
| **Beacons del propio sitio** | Lo obvio: el AP legítimo lo anuncia constantemente |
| **Bases de wardriving** | WiGLE y similares: SSID por geolocalización → [[09 - Hardware de campo - Flipper, ESP32 y Pineapple]] |
| **OSINT del cliente** | Convenciones de nombre: `ACME-Corp`, `ACME-Guest`, `ACME-IoT` |
| **Equipos comprometidos** | La PNL completa, con contraseñas, desde un host ganado |
| **Decloaking de redes ocultas** | Forzar una deauth y leer el SSID en la reasociación |

<mark style="background: #8000E1A6;">La cuarta es la más rentable y la menos "Wi-Fi" de todas</mark>: en Windows, `netsh wlan show profiles` lista las redes guardadas y `netsh wlan show profile name="X" key=clear` entrega la PSK en claro. Un solo equipo comprometido da la PNL de su usuario con credenciales, que es más de lo que cualquier cosecha pasiva produce en una semana.

```powershell
PS> netsh wlan show profiles
PS> netsh wlan show profile name="CorpWiFi" key=clear
```

En Linux, `/etc/NetworkManager/system-connections/*.nmconnection` contiene lo mismo, y en macOS las PSK viven en el llavero del sistema.

# Cosecha pasiva, cuando toca

Aun con todo lo anterior, escuchar sigue valiendo para tres cosas: **inventariar dispositivos**, **detectar redes ocultas** y **medir qué parte del parque es antiguo**.

```shell-session
$ sudo hcxdumptool -i wlan0 -c 1a,6a,11a -w pnl.pcapng --rds=1
$ hcxpcapngtool -I identidades.txt -U probes.txt pnl.pcapng
```

`-I` escribe las identidades EAP vistas y `-U` los SSID de los `Probe Request` sin asociar. <mark style="background: #FFB86CA6;">El fichero de `-U` es la PNL cosechada</mark>, y en un parque moderno será corto; lo que contenga serán, casi con seguridad, redes ocultas o dispositivos sin actualizar. Ambas cosas son hallazgos.

# Qué reportar

| Hallazgo | Por qué importa |
| -------- | --------------- |
| SSID corporativo configurado como **oculto** | Obliga a los clientes a anunciarlo fuera de la oficina |
| Dispositivos que emiten probes dirigidos a redes no ocultas | Suplicante antiguo o MDM que desactivó la aleatorización |
| MAC no aleatorizada | Permite rastreo y suplantación; suele ser política de MDM |
| PSK recuperable de los equipos | `netsh wlan show profile key=clear` no requiere privilegios de administrador |

La última es la que más sorprende a los clientes: en Windows, un usuario **sin privilegios** puede leer la PSK de las redes guardadas en su propio perfil. No es una vulnerabilidad, es el diseño, y es la razón por la que una PSK compartida en una empresa está comprometida en cuanto un solo portátil lo está.

> [!info]+ Fuentes de esta nota
> Comandos de `netsh wlan` verificados contra la documentación de Microsoft para Windows. Opciones `-I` y `-U` de `hcxpcapngtool`, de su propia ayuda en la rama 8.x de [`ZerBea/hcxtools`](https://github.com/ZerBea/hcxtools). Campos de filtro `wlan.ssid`, `wlan.ssid_len` y el subtipo `4` (`Probe Request`), verificados en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html). La cronología de la aleatorización de MAC está tomada de las notas de versión de iOS, Android y Windows; las fechas son aproximadas por versión mayor, no por *build*.
