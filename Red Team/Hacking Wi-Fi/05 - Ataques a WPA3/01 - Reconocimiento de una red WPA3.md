---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Enumeracion
Descripción: "Leer el RSNE, el RSNXE y los elementos de override para saber si hay SAE, H2E, SAE-PK u OWE detrás, con filtros de tshark verificados campo a campo"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Superficie de ataque de WPA3]]"
Nota siguiente: "[[02 - El intercambio SAE, trama a trama]]"
Area: "[[WPA3.base|WPA3]]"
---

El reconocimiento de WPA3 se hace **leyendo elementos del beacon**, no probando ataques. Tres elementos deciden todo el plan, y las herramientas de escaneo clásicas sólo enseñan el primero a medias.

| Elemento | ID | Qué aporta |
| -------- | -- | ---------- |
| **RSNE** | 48 | Los AKM: distingue PSK, SAE, OWE, Enterprise |
| **RSNXE** | 244 | Las capacidades extendidas: H2E, SAE-PK, protección de SSID |
| **Vendor-specific WFA** | 221 | OWE Transition, y los elementos de **override** de RSN |

<mark style="background: #FF5582A6;">`airodump-ng` sólo interpreta el primero</mark>: su columna `AUTH` dirá `SAE` o `PSK SAE`, y nada más. Toda la información que decide entre "vulnerable a canal lateral" y "no lo es" vive en el RSNXE, que `airodump-ng` ni muestra.

# La ficha mínima

Antes de tocar nada, cinco campos por BSSID —y lo que se decide con cada uno está en [[14 - Playbook de ataque a WPA3]]:

| Campo | De dónde sale | Por qué importa |
| ----- | ------------- | --------------- |
| AKM | `wlan.rsn.akms.type` | Decide la rama del ataque |
| ¿H2E? | `wlan.rsnx.sae_hash_to_element` | Si no está, hay canal lateral |
| ¿SAE-PK? | `wlan.rsnx.sae_pk` | Si está, el evil twin con contraseña conocida muere |
| ¿PMF? | `wlan.rsn.capabilities.mfpr` | En WPA3 debería ser `1`; si no, alguien lo relajó |
| ¿Override? | `wlan.tag.vendor.oui.type` ∈ {0x29, 0x2a, 0x2b, 0x2c} | El RSNE puede estar mintiendo |

# Captura y filtros

Una captura pasiva basta: no hay que asociarse ni transmitir nada.

```shell-session
$ sudo hcxdumptool -i wlan0 --rcascan=active --rds=4
$ sudo hcxdumptool -i wlan0 -c 1a,6a,11a,36b,100b -w recon.pcapng --bpfc="wlan addr3 aabbccddeeff"
```

Sobre el `pcapng`, los filtros que importan, **todos verificados contra la referencia de filtros de Wireshark**:

```shell-session
# ¿Qué AKM anuncia cada BSSID?
$ tshark -r recon.pcapng -Y 'wlan.fc.type_subtype == 8' \
      -T fields -e wlan.bssid -e wlan.ssid -e wlan.rsn.akms.type | sort -u

# APs que anuncian SAE (AKM 8) o SAE-EXT-KEY (24)
$ tshark -r recon.pcapng -Y 'wlan.rsn.akms.type == 8 || wlan.rsn.akms.type == 24' \
      -T fields -e wlan.bssid -e wlan.ssid | sort -u

# Modo transición: PSK (2) y SAE (8) en el mismo BSSID
$ tshark -r recon.pcapng -Y 'wlan.rsn.akms.type == 2 && wlan.rsn.akms.type == 8' \
      -T fields -e wlan.bssid | sort -u

# ¿Soporta hash-to-element? ¿Y SAE-PK?
$ tshark -r recon.pcapng -Y 'wlan.fc.type_subtype == 8' -T fields \
      -e wlan.bssid -e wlan.rsnx.sae_hash_to_element -e wlan.rsnx.sae_pk | sort -u
```

> [!important]+ Por qué el filtro de transición funciona con `&&`
> `wlan.rsn.akms.type` es un campo **multivalor**: una trama con tres AKM genera tres ocurrencias. En el lenguaje de filtros de Wireshark, `campo == X && campo == Y` se satisface si *alguna* ocurrencia vale X y *alguna* vale Y, no si una sola vale las dos cosas. <mark style="background: #FFB8EBA6;">Es el idioma idiomático para "esta trama anuncia ambos"</mark>, y la fuente de confusión más habitual al escribir filtros de 802.11.

# Lo que se ve en el aire

Un AP en WPA3-Personal puro anuncia, dentro del RSNE:

```text
Auth Key Management (AKM) List 00:0f:ac (Ieee 802.11) SAE (SHA256)
RSN Capabilities
    .... .... .... ..0. = Management Frame Protection Capable: True
    .... .... .... .1.. = Management Frame Protection Required: True
RSN Extended Capabilities (RSNXE)
    .... .1.. = SAE Hash to element: True
```

Y uno en modo transición, dos AKM:

```text
Auth Key Management (AKM) List 00:0f:ac (Ieee 802.11) PSK
Auth Key Management (AKM) List 00:0f:ac (Ieee 802.11) SAE (SHA256)
    Management Frame Protection Required: False
```

<mark style="background: #8000E1A6;">Que `MFPR` sea `False` en modo transición no es un fallo: es lo que lo hace posible</mark>. Si `PMF` fuese obligatorio, los clientes WPA2 no podrían asociarse, y entonces no habría razón para el modo transición. Por eso el hallazgo no es "PMF no obligatorio", sino "existe modo transición".

# Los elementos que casi nadie mira

Desde la versión 3.4 de la especificación WPA3 existe el **RSN Overriding**: el AP publica un RSNE "antiguo" para los clientes que no entienden extensiones, y uno real en un elemento *vendor-specific*. Los cuatro tipos, verificados en el código de hostapd:

| Elemento | OUI type | Vendor type |
| -------- | -------- | ----------- |
| RSNE Override | `0x29` | `0x506f9a29` |
| RSNE Override 2 (Wi-Fi 7 / MLO) | `0x2a` | `0x506f9a2a` |
| RSNXE Override | `0x2b` | `0x506f9a2b` |
| RSN Selection | `0x2c` | `0x506f9a2c` |

```shell-session
# ¿Hay elementos de override en la captura?
$ tshark -r recon.pcapng -Y 'wlan.tag.number == 221 && wlan.tag.oui == 0x506f9a' \
      -T fields -e wlan.bssid -e wlan.tag.vendor.oui.type | sort -u
```

Si esa consulta devuelve `0x29` o `0x2b`, <mark style="background: #FF5582A6;">el RSNE del beacon no describe la seguridad real de la red</mark> y hay que leer el override. El desarrollo está en [[04 - RSN Overriding y el modo compatibilidad]].

# Reconocimiento de OWE

OWE anuncia AKM `00-0F-AC:18` y, si está en modo transición, un elemento WFA que **apunta al BSS abierto gemelo**:

```shell-session
$ tshark -r recon.pcapng -Y 'wlan.rsn.akms.type == 18' -T fields -e wlan.bssid -e wlan.ssid
$ tshark -r recon.pcapng -T fields -e wlan.bssid \
      -e wlan.wfa.ie.owe.bssid -e wlan.wfa.ie.owe.ssid -e wlan.wfa.ie.owe.channel_info | sort -u
```

El segundo comando devuelve, literalmente, **las coordenadas del BSS que no cifra nada**: su BSSID, su SSID y su canal. Es la forma más directa de pasar de "aquí hay Enhanced Open" a "aquí hay una red abierta real escuchable". Se desarrolla en [[10 - OWE en modo transición - el BSSID oculto]].

# Lo que no se puede averiguar en pasivo

| Dato | Por qué no se ve | Cómo se obtiene |
| ---- | ---------------- | --------------- |
| Si el AP acepta grupos débiles | `sae_groups` no se anuncia | Probar un `Commit` con grupo 22/23/24 y leer el `status_code` |
| Si `anti_clogging_threshold` es alto | No se anuncia | Observar cuándo empieza a pedir token |
| Si `transition_disable` se envía | Va **cifrado**, en el EAPOL del 4-way | Sólo desde un cliente ya autenticado |
| Si `sae_pwe=2` acepta HnP de un STA con H2E | No se anuncia | Asociarse sin usar H2E y ver si rechaza |

<mark style="background: #FFB86CA6;">El tercero es importante para el informe</mark>: no se puede afirmar "no usan `transition_disable`" desde una captura pasiva. Lo que se puede afirmar es que *el ataque de downgrade funcionó contra el cliente X*, que implica lo mismo pero es un hecho observado y no una suposición.

> [!info]+ Fuentes de esta nota
> Nombres de campo verificados uno a uno en la [Display Filter Reference de Wireshark para `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html): `wlan.rsnx.sae_hash_to_element`, `wlan.rsnx.sae_pk`, `wlan.ext_tag.owe_dh_parameter.group`, `wlan.wfa.ie.owe.bssid`, `wlan.wfa.ie.owe.ssid`, `wlan.wfa.ie.owe.channel_info`, `wlan.tag.vendor.oui.type`. Tipos de OUI de los elementos de override, de `src/common/ieee802_11_defs.h` de hostap (`WFA_RSNE_OVERRIDE_OUI_TYPE` 0x29 … `WFA_RSN_SELECTION_OUI_TYPE` 0x2c). Opciones de `hcxdumptool` contra su propio `--help` de la rama 8.x.
