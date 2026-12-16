---
tags:
  - Wi-Fi
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Convierte capturas de airodump-ng en SQLite con diez vistas listas: handshakes en 22000, certificados del RADIUS, estado de PMF y detección de SSID en modo mixto"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: 
Area: "[[wifi_db.base|wifi_db]]"
---

<mark style="background: #ADCCFFA6;">`wifi_db` parsea capturas de `airodump-ng` a una base de datos SQLite y extrae lo que una auditoría necesita, ya consultable</mark>. Es la herramienta que convierte un montón de ficheros `.cap` en respuestas, y es de las que marcan la diferencia sin aparecer en casi ningún temario.

| | |
| - | - |
| Repositorio | [`r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db) |
| Último *push* | **2026-12-07** |
| Estrellas | 147 |
| Lenguaje | Python |
| Entrada | Capturas de **`airodump-ng`** |
| Salida | SQLite con 10 vistas |

# Instalación y uso

Con Docker, que es lo que su README recomienda:

```shell-session
$ touch db.SQLITE && chmod a+rw db.SQLITE
$ docker run -t -v $PWD/db.SQLITE:/app/db.SQLITE -v /ruta/capturas:/captures/ r4ulcl/wifi_db
```

Manual, sobre un fichero o una carpeta:

```shell-session
$ python3 wifi_db.py scan-01
$ python3 wifi_db.py -d database.sqlite carpeta-de-capturas
```

La captura **tiene que llevar tres flags** o la base de datos sale incompleta:

```shell-session
$ sudo airodump-ng wlan0mon -w scan --manufacturer --wps --gpsd
```

| Flag | Rellena |
| ---- | ------- |
| `--manufacturer` | La columna `manuf` de `AP` y `Client` |
| `--wps` | Todo el bloque `wps_*` de `AP` |
| `--gpsd` | Las coordenadas |

# Lo que extrae

| Material | Dónde |
| -------- | ----- |
| Handshakes **en formato 22000** | `Handshake.hashcat` |
| Identidades 802.1X | `Identity` |
| Retos/respuestas de **EAP-MD5** | `EAPMD5` → `hashcat -m 4800` |
| **Certificados X.509** de EAP-TLS/PEAP/TTLS | `Certificate` |
| Desglose RSN/WPA por AP | `AP` |
| **Estado de PMF** (`Required`/`Capable`/`Disabled`) | `AP.pmf` |
| 802.11r/k/v, MBSSID, CSA | `AP` |
| Clientes con MAC aleatorizada y su *fingerprint* por IE | `Probe` |

<mark style="background: #FFB86CA6;">La tabla `Certificate` no la tiene ninguna otra herramienta del ecosistema</mark>: guarda `cert_type`, CN de sujeto y emisor, sujeto y emisor completos, fechas de validez, algoritmo y tamaño de clave, el flag `self_signed` y la huella `sha256_fingerprint`. Es exactamente el material para clonar un RADIUS.

# Los campos decodificados

Dos columnas traen la interpretación hecha:

| Columna | Ejemplo del propio README |
| ------- | ------------------------- |
| `rsn_capabilities_text` | `0x00c0` → `MFPR, MFPC` |
| `wps_config_methods_text` | `0x218c` → `Label, PushButton, Keypad, Virtual Display PIN` |

<mark style="background: #8000E1A6;">La segunda decide qué ataque de WPS aplica</mark>: sin `Label` no hay PIN de etiqueta, y Pixie Dust no tiene sentido.

# Las diez vistas

| Vista | Contenido |
| ----- | --------- |
| **`SummaryAP`** | Agrupa por SSID **y** cifrado: detecta configuraciones mixtas |
| `SecurityAP` | `wpa_version`, `akm_suites`, cifrados, `enterprise`, `mfpc`, `mfpr` |
| `CapabilitiesAP` | `ft_80211r`, `mobility_domain_id`, `rrm_80211k`, `bss_transition_80211v`, `mbssid`, `csa` |
| `CertificateAP` | Los certificados, con `self_signed` y huella |
| `IdentityAP` | Identidades capturadas, con el método |
| `HandshakeAP` | Handshakes por AP, con la línea de hashcat |
| `HandshakeAPUnique` | Igual, agrupado por SSID |
| `ConnectedAP` | Qué cliente en qué AP, con fabricante |
| `ProbeClients` | Qué SSID pide cada cliente |
| `ProbeClientsConnected` | Probes **excluyendo** el SSID al que ya está conectado |

`SummaryAP` es la importante: su README dice que agrupa *"by SSID **and** encryption, so the same SSID running different security settings shows up as separate rows (handy for spotting mixed or downgraded configurations)"*. <mark style="background: #FF5582A6;">Dos filas con el mismo SSID y distinto `wpa_version` es el modo transición, encontrado de un vistazo</mark>.

# Las consultas que valen el montaje

```sql
-- Dónde funciona la deauth
SELECT ssid, bssid, wpa_version, akm_suites, pmf
FROM AP WHERE pmf != 'Required' AND encryption IS NOT NULL ORDER BY ssid;
```

```sql
-- Certificados autofirmados: el evil twin Enterprise está abierto
SELECT ssid, bssid, subject_common_name, issuer_common_name, self_signed
FROM CertificateAP WHERE self_signed = 1;
```

```sql
-- Material de 802.11r
SELECT ssid, bssid, mobility_domain_id FROM AP WHERE ft_80211r = 1;
```

# Límites

> [!warning]+ Sólo lee `airodump-ng`
> Las secciones **Kismet** y **Wigle** del README están marcadas `TODO`. <mark style="background: #FFB8EBA6;">Una captura de `kismet` no se puede importar</mark>, así que hay que decidir la herramienta de captura antes de salir al campo.

| Hueco | Alternativa |
| ----- | ----------- |
| No importa de Kismet | Capturar en paralelo con `airodump-ng` |
| **No procesa PMKID** | `hcxpcapngtool` → [[00 - La suite hcx]] |
| No usa las coordenadas | `kismetdb_to_kml` aparte |

El segundo es el relevante: el PMKID, la vía sin cliente más usada contra WPA2, no está en el modelo.

El uso dentro de una auditoría completa, con la correlación contra el inventario del cliente, está en [[02 - La base de datos del engagement]].

> [!info]+ Fuentes de esta nota
> Todo —tablas, columnas, las diez vistas, los ejemplos de decodificación, los dos modos de instalación, el comando de captura recomendado y el estado `TODO` de Kismet y Wigle— del [README de `r4ulcl/wifi_db`](https://github.com/r4ulcl/wifi_db), rama `master`, consultado el 2026-12-16. Fecha de último *push* y estrellas, de la API de GitHub la misma fecha. Las consultas SQL son propias, escritas contra el esquema que ese README documenta.
