---
tags:
  - Wi-Fi/WPA3
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Qué cambia y qué no en WPA3-Enterprise: el modo de 192 bits y sus restricciones reales, y por qué el evil twin con RADIUS hostil sigue funcionando igual"
Fecha de actualización: 2026-12-16
Nota previa: "[[10 - OWE en modo transición - el BSSID oculto]]"
Nota siguiente: "[[12 - Detección y evasión de ataques a WPA3]]"
Area: "[[WPA3.base|WPA3]]"
---

WPA3-Enterprise es el apartado donde más expectativas se frustran. <mark style="background: #FF5582A6;">No cambia EAP, no cambia RADIUS y no arregla el problema real del Wi-Fi corporativo</mark>: si el suplicante no valida el certificado del servidor, un AP falso sigue capturando credenciales exactamente igual que con WPA2.

Lo que aporta son dos cosas concretas, y conviene saber cuál de las dos tiene delante.

# Las dos variantes

| | WPA3-Enterprise | WPA3-Enterprise **192 bits** |
| - | --------------- | ---------------------------- |
| AKM | `00-0F-AC:5` (802.1X-SHA256) o `:1` | **`00-0F-AC:12`** (Suite-B-192) |
| PMF | **Obligatorio** (`MFPR=1`) | Obligatorio |
| Cifrado | CCMP-128 | **GCMP-256** |
| Integridad de gestión | BIP-CMAC-128 | **BIP-GMAC-256** |
| Hash | SHA-256 | **SHA-384** |
| Certificados | Cualquiera | **ECDSA P-384 o RSA ≥ 3072** |
| Métodos EAP | Cualquiera | Restringidos a los del perfil CNSA |

La variante básica es, en la práctica, **WPA2-Enterprise con PMF obligatorio**. Esa es toda la diferencia, y no es poca —cierra la deauth— pero no toca la autenticación.

La de 192 bits (AKM `00-0F-AC:12`, `WPA-EAP-SUITE-B-192` en `hostapd`) sí es un cambio real de criptografía. <mark style="background: #FFB8EBA6;">Y sigue siendo rara</mark>: exige certificados P-384 en toda la cadena, soporte de GCMP-256 en el hardware y un RADIUS que hable el perfil completo. Encontrarla en un engagement es excepcional, y verla configurada correctamente, más aún.

# Reconocimiento

```shell-session
# ¿Qué variante de Enterprise hay?
$ tshark -r recon.pcapng -Y 'wlan.fc.type_subtype == 8' -T fields \
      -e wlan.bssid -e wlan.ssid -e wlan.rsn.akms.type \
      -e wlan.rsn.pcs.type -e wlan.rsn.gcs.type \
      -e wlan.rsn.capabilities.mfpr | sort -u
```

| AKM | Pairwise | Lectura |
| --- | -------- | ------- |
| `1` o `5`, CCMP (`4`) | CCMP-128 | WPA2-Enterprise, o WPA3-Enterprise si `MFPR=1` |
| `12` | **GCMP-256 (`9`)** | WPA3-Enterprise 192 bits |
| `5` con `MFPR=0` | CCMP-128 | WPA2-Enterprise puro |
| `13` | — | FT-802.1X-SHA384: roaming rápido con SHA-384 |

<mark style="background: #8000E1A6;">La diferencia entre WPA2-Enterprise y WPA3-Enterprise básico es un único bit</mark>: `MFPR`. Un informe que distinga las dos sin mirar ese bit está adivinando.

# Lo que NO arregla

```mermaid
graph TD
    A["WPA3-Enterprise"] --> B["PMF obligatorio<br/>✓ cierra la deauth"]
    A --> C["192 bits: GCMP-256<br/>✓ criptografía más fuerte"]
    A --> D["¿Valida el cliente<br/>el certificado del RADIUS?"]
    D -->|"No (por defecto en<br/>muchos perfiles)"| E["✗ Evil twin captura<br/>el reto MSCHAPv2"]
    D -->|"No"| F["✗ PEAP relay:<br/>entrar sin la contraseña"]
    D -->|"Sí, con ca_cert +<br/>domain_suffix_match"| G["✓ Cerrado"]
```

El nodo `D` es el único que importa, y **no es parte del estándar**: se configura en el suplicante. WPA3 no obliga a validar el certificado porque no puede: la decisión vive en el cliente.

Consecuencias concretas, todas desarrolladas en el sub-tema de WPA2:

| Ataque | ¿Funciona contra WPA3-Enterprise? | Nota |
| ------ | --------------------------------- | ---- |
| Evil twin con RADIUS hostil | **Sí, igual** | [[08 - WPA2-Enterprise, evil twin y robo de credenciales]] |
| EAP downgrade | **Sí, igual** | [[09 - EAP downgrade - enumerar y forzar el método]] |
| PEAP relay | **Sí, igual** | [[10 - PEAP relay - autenticarse sin saber la contraseña]] |
| Cosecha de identidades externas | **Sí, igual** | [[07 - Reconocimiento de una red WPA2-Enterprise]] |
| Password spraying contra 802.1X | **Sí, igual** | [[08 - Password spraying contra 802.1X]] |
| Deauth para forzar reautenticación | **No**: PMF obligatorio | [[02 - Forzar el handshake sin romper la red]] |
| Crackeo del 4-way handshake | No aplica: el PMK viene del MSK | [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]] |

<mark style="background: #FFB86CA6;">Cinco de siete siguen funcionando sin un solo cambio</mark>. Ésa es la respuesta corta a "¿nos protege WPA3-Enterprise?": protege contra la desautenticación y mejora la criptografía; no protege contra el robo de credenciales, que es por donde entra casi todo el mundo.

# Dónde sí muerde el modo de 192 bits

Hay un efecto secundario del modo de 192 bits que sí tiene valor ofensivo y defensivo: **restringe los métodos EAP**. El perfil CNSA no admite métodos basados en contraseña con criptografía débil, así que un despliegue de 192 bits correctamente configurado:

- No puede usar **EAP-MD5** ni **LEAP** (no derivan clave o usan DES).
- Fuerza en la práctica **EAP-TLS** con certificados de cliente P-384.
- Cierra el **EAP downgrade** por construcción, porque no hay método débil al que bajar.

> [!important]+ El efecto real no es la criptografía, es el inventario
> En un parque de 192 bits bien montado, el ataque cambia de sitio: deja de ser la radio y pasa a ser **el certificado de cliente**. Robarlo del equipo, emitirlo abusando de ADCS o aprovechar un mapeo débil son las vías, y están en [[11 - EAP-TLS - robar y abusar certificados de cliente]]. <mark style="background: #FF5582A6;">Pasar a 192 bits sin endurecer la PKI mueve el problema, no lo resuelve</mark>.

# Qué comprobar y qué recomendar

| Comprobación | Hallazgo si falla |
| ------------ | ----------------- |
| `MFPR=1` en todas las SSID Enterprise | Sin PMF, sigue siendo WPA2-Enterprise con otro nombre |
| ¿Hay un SSID Enterprise en modo transición PMF-opcional? | Clientes antiguos mantienen abierta la deauth para todos |
| Perfil del suplicante: `ca_cert` **y** `domain_suffix_match` | Sin ambos, el evil twin funciona. Una CA sin `domain_suffix_match` no basta |
| Método EAP fijado en el perfil, no "automático" | Habilita el downgrade |
| Si es 192 bits: ¿toda la cadena es P-384? | Un certificado RSA-2048 intermedio anula el perfil |

La tercera es la que más valor tiene y la peor entendida. <mark style="background: #ADCCFFA6;">`ca_cert` dice "confía en esta CA"; `domain_suffix_match` dice "y además el nombre del servidor debe terminar así"</mark>. Con sólo lo primero, cualquier certificado emitido por esa CA —incluido uno comprado por el atacante a la misma CA pública— vale. Es el fallo de configuración más caro del Wi-Fi corporativo y el más fácil de arreglar.

> [!info]+ Fuentes de esta nota
> AKM `00-0F-AC:12` (`RSN_AUTH_KEY_MGMT_802_1X_SUITE_B_192`) y `:13` (`_FT_802_1X_SHA384`), de [`src/common/wpa_common.h`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/wpa_common.h) de hostap 2.12. El valor `WPA-EAP-SUITE-B-192` de `wpa_key_mgmt` y las opciones de `group_mgmt_cipher` (BIP-GMAC-256 entre ellas), de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf). Requisitos del modo de 192 bits, de la [WPA3 Specification](https://www.wi-fi.org/system/files/WPA3%20Specification%20v3.3.pdf) de la Wi-Fi Alliance. Campos de filtro verificados en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html).
