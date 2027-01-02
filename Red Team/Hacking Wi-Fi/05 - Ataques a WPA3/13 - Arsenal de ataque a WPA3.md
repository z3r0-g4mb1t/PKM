---
tags:
  - Wi-Fi/WPA3
  - Tipo/Arsenal
Descripción: "Qué herramienta sirve de verdad contra SAE y OWE en diciembre de 2026, con su estado verificado, y los cuatro huecos que obligan a montarlo a mano"
Fecha de actualización: 2026-12-16
Nota previa: "[[12 - Detección y evasión de ataques a WPA3]]"
Nota siguiente: "[[14 - Playbook de ataque a WPA3]]"
Area: "[[WPA3.base|WPA3]]"
---

El arsenal contra WPA3 es **mucho más pobre** que el de WPA2, y no por falta de interés: es que la mayoría de lo que se puede hacer contra SAE son pruebas de configuración y no ataques automatizables. <mark style="background: #ADCCFFA6;">La consecuencia práctica es que `hostapd` y `tshark` hacen el 80 % del trabajo</mark>, y que las herramientas especializadas cubren casos muy concretos.

# Estado verificado en diciembre de 2026

Versiones y fechas comprobadas contra la API de GitHub y `w1.fi/releases` el **2026-12-16**.

| Herramienta | Versión | Fecha | WPA3 |
| ----------- | ------- | ----- | ---- |
| `hostapd` / `wpa_supplicant` | **2.12** | 2026-08-07 | SAE, SAE-PK, OWE, RSN overriding |
| `hostapd-mana` | **2.12** | 2026-08-16 | Idem + intercepción EAP |
| `WPAxFuzz` | — | push **2026-12-14** | Fuzzing de SAE y DoS |
| `airgeddon` | **v12.10** | 2026-11-12 | Downgrade de transición, análisis de MFP, diccionario online y dos DoS de WPA3 — todo vía *plugins* |
| `dragondrain-and-time` | — | push **2022-08-04** | Las dos PoC de los autores de *Dragonblood* |
| `wacker` | — | push **2023-07-10** | Fuerza bruta online de SAE |
| `EAPHammer` | **v1.14.1** | 2024-09-22 | <mark style="background: #FF5582A6;">OWE sí, SAE **no**</mark> |
| `bettercap` | **v2.42.0** | 2026-11-21 | Post-asociación, no WPA3 |
| `hcxdumptool` / `hcxtools` | **8.1.0** | 2026-11-30 | Captura; nada crackeable de SAE |
| `wifiphisher` | v1.4 | 2018-01-12 | No |

> [!danger]+ `git clone` de `hostapd-mana` te da la 2.10, no la 2.12
> El repositorio publicó **las dos versiones el mismo día**, con 42 minutos de diferencia: la 2.10 (*"aligned release with refactor"*) y la 2.12 (*"Port to hostapd 2.12"*). <mark style="background: #FF5582A6;">Pero `master` sigue en 2.10</mark>: su `src/common/version.h` declara `VERSION_STR "2.12"` sólo en la etiqueta `2.12`, y `"2.10"` en `master`.
>
> ```shell-session
> $ git clone https://github.com/sensepost/hostapd-mana
> $ cd hostapd-mana && git checkout 2.12     # ← sin esto, no hay 6 GHz ni 802.11be
> $ grep VERSION_STR src/common/version.h
> ```
>
> Es un error silencioso: la compilación funciona, el AP arranca y luego los clientes de 6 GHz no se conectan sin que nada lo explique.

# Qué hace cada una, de verdad

## `hostapd` 2.12 — la herramienta central

Todo lo que es "levantar un AP WPA3" se hace aquí, y es la única que habla SAE del lado ofensivo. Los parámetros que importan:

| Parámetro | Para qué, en ofensiva |
| --------- | --------------------- |
| `wpa_key_mgmt=SAE` + `ieee80211w=2` | AP SAE clonado cuando se conoce la contraseña |
| `sae_password=` | La contraseña de SAE; **no** `wpa_passphrase` |
| `sae_pwe=2` | Aceptar H2E y HnP, para no excluir clientes |
| `sae_groups=19 20 21` | Probar qué grupos acepta el otro extremo |
| `owe_transition_bssid` / `_ssid` / `_ifname` | Clonar un par OWE en transición |
| `rsn_override_key_mgmt` | Reproducir el modo compatibilidad → [[04 - RSN Overriding y el modo compatibilidad]] |
| `-dd` | Volcar `PWE`, `PMKID` y los `Confirm mismatch` al log: es la evidencia |

<mark style="background: #8000E1A6;">El log con `-dd` es lo que convierte un AP falso en un entregable</mark>: cada línea `SAE: counter = NNN`, `OWE: PMKID` o `AP-STA-POSSIBLE-PSK-MISMATCH` es una prueba fechada y reproducible, mucho mejor que una captura de pantalla.

## `wacker` — fuerza bruta online de SAE

Conduce un `wpa_supplicant` parcheado para encadenar intentos SAE:

```shell-session
$ sudo python3 wacker.py --wordlist corta.txt --ssid StarLight-SEC \
      --bssid D8:D4:3D:E1:29:D5 --interface wlan0 --freq 2412
```

`--freq` va en **MHz**, no en número de canal: el 1 es `2412`, el 6 es `2437`, el 11 es `2462`. Sin *push* desde julio de 2023, y la aritmética de por qué casi nunca compensa está en [[06 - WPA3-SAE - fuerza bruta online y sus límites]].

## `dragondrain-and-time` — las PoC originales, con una barrera de hardware

Son las dos herramientas que acompañan al paper de *Dragonblood*, y mucha gente las da por inexistentes:

| Herramienta | Qué hace |
| ----------- | -------- |
| `dragondrain` | Forja `Commit` para **disparar la CPU del objetivo**: agotar recursos o vaciar la batería de un dispositivo |
| `dragontime` | Mide tiempos de respuesta a `Commit` forjados: es **el ataque de canal lateral**, no un detector |

```shell-session
$ ./dragondrain -d wlan0 -a 01:02:03:04:05:06 -c 6 -b 54 -n 20 -r 200
$ ./dragontime  -d wlan0 -c 1 -a 11:22:33:44:55:66 -g 27 -i 250 -t 750 -o medidas.txt
```

> [!danger]+ Exigen una tarjeta Atheros y un módulo de kernel propio
> Las dos *"assume the `ath_masker` kernel module is loaded"* y **sólo funcionan con tarjetas Atheros**, porque necesitan que la tarjeta **asienta tramas dirigidas a MAC suplantadas** —funcionalidad que los autores sólo implementaron para ese chipset—. Los modelos que confirman probados son el **AWUS036NHA** y, con reservas, el TL-WN721N y el **TP-Link WN722N v1** (la v2 ya no lleva Atheros y no sirve).
>
> <mark style="background: #FF5582A6;">Ésa es la verdadera razón por la que el canal lateral de Dragonblood casi no se explota en engagements</mark>: no es que falte la herramienta, es que exige hardware concreto, un módulo fuera del árbol y, para `dragontime`, análisis estadístico posterior que el propio autor describe como experimental. Sin *push* desde agosto de 2022.

## `WPAxFuzz` — lo único que fuzzea SAE

El proyecto más activo del conjunto (*push* del 14 de diciembre de 2026) y el único que prueba el intercambio SAE de forma sistemática. Su módulo 5 reproduce las tramas que provocaron una interrupción para separar falsos positivos — detalle en [[07 - Denegación de servicio contra SAE]].

## `EAPHammer` — OWE sí, SAE no

Su `--auth` acepta exactamente seis valores, leídos de su propio código: `open`, `wpa-psk`, `wpa-eap`, `owe`, `owe-transition`, `owe-psk`. <mark style="background: #FF5582A6;">No hay `sae` en esa lista</mark>, así que para un evil twin WPA3-Personal hay que ir a `hostapd`. Para OWE, en cambio, es la vía más corta — recordando que la mitad de la configuración vive en `settings/core/hostapd.ini` y no en la CLI.

# Cadena de trabajo contra WPA3

| Paso | Herramienta | Comando de referencia |
| ---- | ----------- | --------------------- |
| Escaneo panorámico | `hcxdumptool --rcascan` | `hcxdumptool -i wlan0 --rcascan=passive --rds=4` |
| Captura dirigida | `hcxdumptool` | `hcxdumptool -i wlan0 -c 6a,36b -w r.pcapng --bpfc="wlan addr3 ..."` |
| Clasificar AKM y RSNXE | `tshark` | `tshark -r r.pcapng -Y 'wlan.fc.type_subtype==8' -e wlan.rsn.akms.type -e wlan.rsnx.sae_hash_to_element -T fields` |
| Detectar override | `tshark` | `tshark -r r.pcapng -Y 'wlan.tag.number==221 && wlan.tag.oui==0x506f9a' -e wlan.tag.vendor.oui.type -T fields` |
| Localizar gemelo OWE | `tshark` | `tshark -r r.pcapng -e wlan.wfa.ie.owe.bssid -e wlan.wfa.ie.owe.ssid -T fields` |
| Downgrade de transición | `hostapd` (sólo PSK) | Ver [[05 - WPA3 en modo transición y downgrade]] |
| Evil twin SAE | `hostapd` o `hostapd-mana` 2.12 | `wpa_key_mgmt=SAE` + `ieee80211w=2` + `sae_password=` |
| Evil twin OWE | `EAPHammer --auth owe` | O `hostapd` con `wpa_key_mgmt=OWE` |
| Fuerza bruta SAE | `wacker` | Sólo con lista corta y dirigida |
| Fuzzing / DoS | `WPAxFuzz`, `dragondrain`, `airgeddon` | **Sólo con ventana acordada** |
| Canal lateral (laboratorio) | `dragontime` + Atheros con `ath_masker` | `./dragontime -d wlan0 -a <bssid> -g 27 -o medidas.txt` |
| Crackeo del downgrade | `hcxpcapngtool` + `hashcat -m 22000` | El handshake es WPA2 normal |

# Los cuatro huecos del arsenal público

1. **No hay evil twin SAE automatizado.** Ninguna herramienta con portal, DHCP y captura integrados habla SAE; hay que montar `hostapd` + `dnsmasq` + el portal a mano. Es el hueco más rentable de cubrir con un script propio.
2. **No hay detector del canal lateral, sólo explotador.** `dragontime` existe, pero su propio README dice que *"was created to carry out attacks, not to detect whether an implementation is vulnerable"*. Para auditar hay que inferirlo del RSNXE y del `status_code`, no medirlo.
3. **No hay sonda de grupos SAE.** Averiguar qué grupos acepta un AP requiere enviar `Commit` con cada grupo y leer el `status_code`; no existe utilidad que lo recorra. Son veinte líneas de `scapy` y nadie las ha publicado.
4. **No hay detector de modo compatibilidad.** Ninguna herramienta de escaneo lee los elementos de override, así que la clasificación de una red con RSN overriding es manual con `tshark`.

<mark style="background: #FFB86CA6;">El hueco 3 es el que más rinde automatizar</mark>: convierte una pregunta de auditoría que hoy se responde "no se puede comprobar en pasivo" en un dato medido, y el coste es un script corto.

# Qué no usar

| Si el material dice… | Realidad |
| -------------------- | -------- |
| `hashcat` para crackear SAE | **No existe** tal modo. SAE no deja verificador offline |
| `aircrack-ng` contra WPA3 | No entiende SAE; sirve sólo para el reconocimiento básico |
| `EAPHammer` para evil twin WPA3-Personal | No soporta SAE; usar `hostapd` |
| `hostapd-mana` recién clonado | Es la 2.10; hace falta `git checkout 2.12` |
| `sae_anti_clogging_threshold` | **Deprecado** en 2.12; la directiva es `anti_clogging_threshold` |
| `hcxdumptool --nmea` | El GPS salió a `hcxnmealog` en la 7.0.0 |

# Herramientas por nota

| Herramienta | Nota del vault |
| ----------- | -------------- |
| `hostapd` y `hostapd-mana` | [[00 - hostapd y su configuración]], [[02 - hostapd-mana]] |
| `EAPHammer` | [[00 - Introducción a EAPHammer]] |
| `hcxdumptool` y `hcxtools` | [[00 - La suite hcx]] |
| `Kismet` | [[00 - Introducción a Kismet]] |
| `hashcat` | [[00 - Introducción a Hashcat]] |
| `MDK4` | [[00 - MDK4]] |

> [!info]+ Fuentes de esta nota
> Uso, requisitos de hardware y el aviso sobre `ath_masker` de `dragondrain`/`dragontime`, de su [README](https://github.com/vanhoefm/dragondrain-and-time). Capacidades de `airgeddon` sobre WPA3, de su [página de Features](https://github.com/v1s1t0r1sh3r3/airgeddon/wiki/Features) (*"Downgrade attack over WPA2/WPA3 Transitional networks (Mixed mode)"*, *"MFP status analysis"*, y los *plugins* *"WPA3 online dictionary attack"*, *"WPA3 Dragon Drain DoS"* y *"WPA3 Cookie Guzzler DoS"*). Versiones y fechas verificadas contra la API de GitHub (`repos/<org>/<repo>/releases/latest`, `/tags` y `pushed_at`) y el directorio [w1.fi/releases](https://w1.fi/releases/), el 2026-12-16. El desfase de `master` en `hostapd-mana` se comprobó leyendo `src/common/version.h` en `master` (`"2.10"`) y en la etiqueta `2.12` (`"2.12"`), y las dos releases del 2026-08-16 constan en la API de GitHub. Las seis opciones de `--auth` de EAPHammer, de [`core/cli.py`](https://github.com/s0lst1c3/eaphammer/blob/master/core/cli.py). Directivas de `hostapd` citadas de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12, donde `sae_anti_clogging_threshold` aparece marcado `(deprecated)`. Opciones de `wacker`, de su [README](https://github.com/blunderbuss-wctf/wacker). Módulos de `WPAxFuzz`, de su [README](https://github.com/efchatz/WPAxFuzz).
