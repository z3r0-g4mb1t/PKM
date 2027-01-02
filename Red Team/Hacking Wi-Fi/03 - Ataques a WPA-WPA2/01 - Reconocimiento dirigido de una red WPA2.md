---
tags:
  - Wi-Fi/WPA
  - Pentesting/Enumeracion
Descripción: "Extraer del aire los cinco datos que deciden el ataque —AKM, cifrado, PMF, dominio de movilidad y clientes— con airodump, hcxdumptool y filtros de tshark verificados"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Superficie de ataque de WPA y WPA2]]"
Nota siguiente: "[[02 - Forzar el handshake sin romper la red]]"
Area: "[[WPA2.base|WPA2]]"
---

El reconocimiento de una red WPA2 no es "listar redes": es rellenar una ficha de cinco campos que determina qué ataque es viable. <mark style="background: #ADCCFFA6;">Los cinco salen de tramas que el AP emite sin que nadie se las pida —beacons y probe responses— y por tanto se obtienen en modo totalmente pasivo</mark>, sin transmitir un solo bit.

| Campo | De dónde sale | Decide |
| ----- | ------------- | ------ |
| **AKM** | RSN IE, lista de *AKM suites* | PSK contra Enterprise contra SAE |
| **Cifrado** | RSN IE, *pairwise cipher suite* | Si hay TKIP (hallazgo) y si el AP es moderno |
| **MFPC/MFPR** | RSN IE, *RSN Capabilities* | Si la deauth sirve de algo |
| **MDID** | Elemento 54, *Mobility Domain* | Si hay 802.11r y material FT que capturar |
| **Clientes** | Tramas de datos y *probe requests* | Si hay a quién desconectar o a quién engañar |

# La pasada rápida: airodump-ng

```shell-session
$ sudo airodump-ng --band abg --wps --manufacturer -w recon --output-format pcapng wlan0mon
```

Las columnas que importan y lo que de verdad significan:

| Columna | Lectura correcta |
| ------- | ---------------- |
| `PWR` | RSSI en **dBm negativos**: `-40` es excelente, `-85` marginal. <mark style="background: #FFB8EBA6;">`-1` significa que el driver no reporta potencia</mark>, no señal pésima |
| `CH` | Canal del **canal primario**, no el ancho real; para el ancho hace falta mirar el HT/VHT Operation |
| `MB` | Tasa máxima. Un `54` sin sufijo `e` en 2026 sugiere TKIP o un AP muy antiguo |
| `ENC` / `CIPHER` | `WPA2 CCMP` es lo normal; `WPA2 CCMP TKIP` es **modo mixto** |
| `AUTH` | `PSK`, `MGT` (802.1X), `SAE`, `OPN`. `PSK SAE` a la vez = modo transición WPA3 |

`airodump-ng` **no muestra el estado de PMF**, y ese es su límite más importante para este trabajo. Tampoco el dominio de movilidad. Para eso hay que mirar la captura.

> [!warning]+ `airodump-ng` lleva sin release desde mayo de 2022
> La versión 1.7 es de 2022-05 y el repositorio sigue recibiendo commits, pero no versiones etiquetadas. En la práctica eso significa que el `airodump-ng` de los repositorios **no conoce bien 6 GHz ni Wi-Fi 7**: puede listar APs de 6 GHz si el driver los entrega, pero su parseo de los elementos nuevos (RNR, EHT Operation) es parcial. Para 6 GHz, `kismet` y `hcxdumptool` 8.x van muy por delante.

# La pasada precisa: hcxdumptool en modo scan

`hcxdumptool` 8.x separa el escaneo del ataque, y su `rcascan` da lo que `airodump-ng` no: RSSI ordenado y una vista de todos los canales.

```shell-session
$ sudo hcxdumptool -i wlan0 --rcascan=passive --rds=3
```

`--rds` controla la pantalla en tiempo real; con `3` muestra **todos los AP de todos los canales ordenados por RSSI**. En modo ataque, `--rds=2` añade las columnas que dicen qué material se lleva recogido: `1` (recibido M1), `2` (M1M2), `3` (M1M2M3) y `P` (PMKID).

> [!danger]+ `hcxdumptool` transmite por defecto
> En modo ataque, la herramienta **emite** `PROBEREQUEST`, `AUTHENTICATION` y `ASSOCIATION` contra todo lo que escucha. Su único control de alcance real es **`--bpf`**, un filtro BPF compilado que se genera con `hcxdumptool --bpfc`. <mark style="background: #FF5582A6;">`--essidlist` **no** es un filtro: alimenta el anillo de ESSID que la herramienta *transmite* en sus `PROBERESPONSE`</mark> —es una opción ofensiva—, como dice su propia ayuda (*"initialize ESSID list with these ESSIDs"*). Confundirlas es atacar redes fuera de alcance.

Las opciones de 8.x que cambian la operativa respecto a la 7.x que documentan muchos tutoriales:

| Opción | Qué hace |
| ------ | -------- |
| `-T <0\|1>` | Detiene el salto de canal al detectar un AP por beacon o probe response |
| `--bpfo=<0\|1>` | Activa o desactiva la optimización del compilador BPF |
| `--rdt` | Desactiva `TIOCGWINSZ` (necesario en terminales sin tamaño, p. ej. por SSH en un dropbox) |

El manejo de GPS salió de `hcxdumptool` en la 7.0.0 y vive ahora en **`hcxnmealog`**, un binario aparte. Los tutoriales que pasan `--nmea` a `hcxdumptool` son de la rama 6.x.

# La lectura real: filtros de tshark

Los nombres de campo están verificados contra la [referencia de filtros de Wireshark](https://www.wireshark.org/docs/dfref/w/wlan.html). Esta es la consulta que rellena la ficha de cinco campos de una tacada:

```shell-session
$ tshark -r recon-01.pcapng -Y 'wlan.fc.type_subtype == 8' -T fields \
    -e wlan.bssid -e wlan.ssid \
    -e wlan.rsn.akms.type -e wlan.rsn.pcs.type \
    -e wlan.rsn.capabilities.mfpc -e wlan.rsn.capabilities.mfpr \
    -e wlan.mobility_domain.mdid \
    -E separator=, | sort -u
```

| Filtro | Para qué |
| ------ | -------- |
| `wlan.rsn.akms.type == 2` | Sólo redes PSK |
| `wlan.rsn.akms.type == 1` | Sólo Enterprise (802.1X) |
| `wlan.rsn.akms.type == 4` | **FT-PSK**: hay roaming 802.11r sobre PSK |
| `wlan.rsn.capabilities.mfpr == 1` | APs donde la deauth está muerta |
| `wlan.rsn.capabilities.mfpc == 1 && wlan.rsn.capabilities.mfpr == 0` | PMF opcional: el cliente decide, y los antiguos no lo usan |
| `wlan.rsn.pcs.type == 2` | TKIP en la lista de cifrados |
| `wlan.mobility_domain.mdid` | Presencia del elemento 54 → 802.11r activo |
| `wlan.rsn.ie.pmkid` | PMKID **visto**; en beacons no aparece, sólo en M1 |

<mark style="background: #8000E1A6;">`mfpc=1 && mfpr=0` es el caso más común y el más interesante</mark>: el AP sabe firmar tramas de gestión pero no lo exige, de modo que los clientes modernos van protegidos y los antiguos no. El ataque sigue siendo viable, pero sólo contra el subconjunto de clientes que no negoció PMF — hay que identificarlos en las tramas de asociación, no en el beacon.

> [!info]+ `wlan.ssid` es un campo de bytes
> Al pedirlo con `-T fields`, Wireshark puede devolverlo hexificado en lugar de como texto. Si la columna sale como `4c61624e6574`, pásala por `xxd -r -p` o usa `-e wlan.ssid -e wlan.ssid` con el *resolved* equivalente. No es un fallo de la captura.

# Inventariar clientes, no sólo APs

El segundo bloque de `airodump-ng` (STATION) y las *probe requests* dan dos cosas distintas:

- **Clientes asociados** a un BSSID → candidatos a deauth y a captura de handshake.
- **Probe requests con SSID explícito** → la *Preferred Network List* del dispositivo, que es la materia prima de [[07 - Karma y MANA]] y de los evil twin dirigidos.

```shell-session
# Sólo probe requests que nombren una red (las de SSID vacío son broadcast)
$ tshark -r recon-01.pcapng -Y 'wlan.fc.type_subtype == 4 && wlan.ssid.len > 0' \
    -T fields -e wlan.sa -e wlan.ssid | sort -u
```

> [!important]+ La MAC aleatoria limita, pero no anula, el inventario
> iOS 14+, Android 10+ y Windows 11 usan direcciones **localmente administradas** (bit `U/L` a 1, detectable con `wlan.sa.lg == 1`) en las probe requests previas a la asociación. Una vez asociados, muchos clientes revelan la MAC real salvo que la red tenga *private Wi-Fi address* activo. Para el recuento de dispositivos hay que contar **MAC asociadas**, no MAC vistas en probes, o se infla el inventario por un factor de diez.

# Qué sale del reconocimiento

La salida útil no es una lista de redes, es una decisión por BSSID, y el árbol completo de esa decisión está en [[15 - Playbook de ataque a WPA2]]:

| Observado | Siguiente paso |
| --------- | -------------- |
| PSK, `mfpr=0`, clientes activos | Captura de handshake por deauth dirigida → [[02 - Forzar el handshake sin romper la red]] |
| PSK, `mfpr=1`, sin clientes | Intento de PMKID → [[03 - PMKID en 2026 y los APs que siguen respondiendo]] |
| PSK + MDID presente | Material FT, crackeable como `WPA*03`/`WPA*04` → [[04 - 802.11r Fast Transition como vector]] |
| TKIP en la lista de cifrados | Hallazgo de configuración + [[05 - TKIP y los ataques que sobrevivieron a WEP]] |
| `MGT` (802.1X) | Identificar el método EAP → [[07 - Reconocimiento de una red WPA2-Enterprise]] |
| `PSK` y `SAE` a la vez | Modo transición → [[05 - WPA3 en modo transición y downgrade]] |

> [!info]+ Fuentes de esta nota
> Nombres de campo de los filtros: [Display Filter Reference · WLAN](https://www.wireshark.org/docs/dfref/w/wlan.html) (consultada 2026-12-16). Opciones `-T`, `--bpfo`, `--rdt`, `--rds` y la salida de GPS a `hcxnmealog`: [changelog de hcxdumptool](https://github.com/ZerBea/hcxdumptool/blob/master/changelog), entradas de 2025-08-02 a 2026-09-10. Estado de release de `aircrack-ng` verificado contra la API de GitHub el 2026-12-16.
