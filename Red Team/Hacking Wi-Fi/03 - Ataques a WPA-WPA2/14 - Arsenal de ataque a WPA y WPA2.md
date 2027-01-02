---
tags:
  - Wi-Fi/WPA
  - Wi-Fi/Enterprise
  - Tipo/Arsenal
Descripción: "Qué herramienta usar en cada paso contra PSK y Enterprise, con su estado verificado en diciembre de 2026 y qué sustituye a las que llevan una década muertas"
Fecha de actualización: 2026-12-16
Nota previa: "[[13 - Detección y evasión de ataques a WPA2]]"
Nota siguiente: "[[15 - Playbook de ataque a WPA2]]"
Area: "[[WPA2.base|WPA2]]"
---

El arsenal de WPA2 se reparte en dos conjuntos que apenas se solapan, y la confusión entre ambos es la causa de la mayoría de las horas perdidas. <mark style="background: #ADCCFFA6;">Contra PSK se usa la cadena `hcx` y `hashcat`; contra Enterprise se usa un AP falso y un servidor EAP hostil</mark>. `aircrack-ng` sirve para reconocimiento en ambos casos y para poco más.

# Estado verificado en diciembre de 2026

Todas las fechas y versiones de esta tabla se comprobaron contra la API de GitHub y los directorios de release oficiales el **2026-12-16**.

| Herramienta | Versión | Fecha | Estado |
| ----------- | ------- | ----- | ------ |
| `hashcat` | **8.1.0** | 2026-11-30 | Vivo y en cabeza |
| `hcxdumptool` | **8.1.0** | 2026-11-30 | Vivo, muy activo |
| `hcxtools` | **8.1.0** | 2026-11-30 | Vivo, muy activo |
| `hostapd` / `wpa_supplicant` | **2.12** | 2026-08-07 | Vivo |
| `hostapd-mana` | **2.12** | 2026-08-16 | Vivo, al día con `hostapd` |
| `airgeddon` | **v12.10** | 2026-11-12 | Vivo |
| `mdk4` | **4.2** | 2021-10-15 | Mantenido (último push 2026-05), sin release nueva |
| `aircrack-ng` | **1.7** | 2022-05 | Commits sí, releases no desde hace 4 años |
| `EAPHammer` | **v1.14.1** | 2024-09-22 | Estancado |
| `wpa_sycophant` | **v1.0** | 2019-03-13 | Congelado (push de 2026-10, sin release) |
| `eapmd5pass` | — | último push 2017-08-04 | Abandonado |
| `asleap` | — | **archivado** 2026-09-09 | Sólo lectura |
| `air-hammer` | — | último commit **2016-10-07** | Muerto, y además Python 2 |

> [!success]+ El cambio más importante del año: `hostapd-mana` 2.12
> Hasta agosto de 2026, `hostapd-mana` arrastraba una base de `hostapd` antigua y no hablaba SAE, OWE ni 6 GHz. La **2.12** se portó al `hostapd` 2.12 y su nota de release lo declara explícitamente: *"MANA really needed to make this move to keep up with the 802.11be 6GHz action"*, con *"the test suite passing for all 16 EAP modes where we can intercept credentials or credential material on a 802.11be 6GHz network"*.
>
> <mark style="background: #FF5582A6;">Eso invalida la recomendación habitual de "para WPA3 o 6 GHz usa `hostapd` de serie y renuncia a MANA"</mark>, que era cierta hasta mitad de 2026. Conviene verificar en laboratorio antes de confiar en ello en un engagement, pero el soporte declarado está ahí. También implica que la adaptación al modelo de sondas de MLO/MBSSID ya está hecha.

# Cadena contra PSK

| Paso | Herramienta | Comando de referencia |
| ---- | ----------- | --------------------- |
| Escaneo panorámico | `hcxdumptool --rcascan` | `hcxdumptool -i wlan0 --rcascan=passive --rds=3` |
| Delimitar alcance | `hcxdumptool --bpfc` | `hcxdumptool --bpfc="wlan addr3 aabbccddeeff" > objetivo.bpf` |
| Captura (pasiva o con disassoc) | `hcxdumptool` | `hcxdumptool -i wlan0 -c 36b -w cap.pcapng --bpf=objetivo.bpf --rds=2` |
| Forzar handshake quirúrgicamente | `scapy` o `aireplay-ng -0 1 -c` | ver [[02 - Forzar el handshake sin romper la red]] |
| DoS de TKIP (si procede y está pactado) | `mdk4 m -j` | `mdk4 wlan0mon m -t AA:BB:... -j` |
| Conversión | `hcxpcapngtool` | `hcxpcapngtool -o objetivo.hc22000 cap.pcapng` |
| Filtrado | `hcxhashtool` | `hcxhashtool -i objetivo.hc22000 --type=1,3 -o pmkid.hc22000` |
| Crackeo | `hashcat -m 22000` | `hashcat -m 22000 -a 0 objetivo.hc22000 wordlist.txt` |

Los dos parámetros que más veces se equivocan: <mark style="background: #FF5582A6;">el **canal necesita letra de banda** (`-c 36b`, no `-c 36`) y el **único control de alcance es `--bpf`**</mark> (`--essidlist` es ofensivo, no un filtro). El primero falla ruidosamente; el segundo, en silencio y fuera de alcance.

> [!warning]+ Compatibilidad entre versiones de la cadena
> `hcxtools` 8.x escribe líneas `WPA*03` y `WPA*04` (material de 802.11r) que **hashcat 7.x y anteriores no saben parsear**. Si el portátil de captura y el rig de crackeo no están en la misma rama mayor, hashcat aborta con un error de parseo que no menciona la versión. La regla práctica: `hcxdumptool`, `hcxtools` y `hashcat` **siempre en la misma versión mayor**, que es exactamente por lo que el proyecto sincroniza sus números (*"release v8.1.0 following hashcat v8.1.0"*).

# Cadena contra Enterprise

| Paso | Herramienta de elección | Alternativa |
| ---- | ----------------------- | ----------- |
| Reconocimiento del método EAP | `tshark` sobre captura pasiva | `kismet` con sus vistas de EAP |
| Extraer identidades en masa | `hcxpcapngtool -I -U` | `tshark -e eap.identity` |
| Inspeccionar el certificado del RADIUS | `tshark` + `openssl x509` | — |
| AP falso + captura de credenciales | **`hostapd-mana` 2.12** | `EAPHammer` (más ergonómico, base antigua) |
| Generar certificados creíbles | `eaphammer --cert-wizard` | `openssl` a mano, imitando el `Subject` real |
| Downgrade de método | `eap_user` ordenado, o `--negotiate weakest` | — |
| Relay de la autenticación | `wpa_sycophant` + `mana` con `enable_sycophant` | — |
| Spraying | **Bucle sobre `wpa_supplicant`** | `eapol_test` si se alcanza el RADIUS |
| Crackeo del reto MSCHAPv2 | `hashcat -m 5500` | `crack.sh` (barrido DES completo) |
| Crackeo de EAP-MD5 | `eapmd5pass` | `tshark` + hash a mano |
| Montaje rápido de AP hostil | `berate_ap` (SensePost, push 2026-08-27) | `airgeddon` |

<mark style="background: #8000E1A6;">`eapol_test` es la herramienta más infravalorada de esta tabla</mark>: viene con `wpa_supplicant`, habla RADIUS directamente y valida credenciales sin tocar la radio. Si durante el engagement se consigue el secreto compartido RADIUS, sustituye a cualquier herramienta de spraying inalámbrico, y mucho más rápido.

```shell-session
$ eapol_test -c peap.conf -a 10.10.0.50 -p 1812 -s 'SecretoCompartido' -r 0 -t 5
...
SUCCESS
```

`-c` toma un fichero de configuración de `wpa_supplicant` idéntico al de un cliente real (`network={ key_mgmt=WPA-EAP eap=PEAP identity="..." password="..." }`), `-r 0` pide una sola ronda de reautenticación y `-t 5` baja el *timeout* de los 30 s por defecto. Como distingue `SUCCESS` de `FAILURE` en la salida, se encadena en un bucle trivial. El desarrollo está en [[08 - Password spraying contra 802.1X]].

# Qué usar en lugar de lo muerto

| Si el temario dice… | Usar en su lugar | Por qué |
| ------------------- | ---------------- | ------- |
| `air-hammer` | Bucle de `wpa_supplicant` (15 líneas) o `eapol_test` | Sin commits desde 2016, Python 2, dependencia `pip` abandonada |
| `aircrack-ng` para crackear WPA2 | `hashcat -m 22000` | CPU frente a GPU: tres órdenes de magnitud de diferencia |
| `cowpatty` / `genpmk` | `hashcat -m 22001` con PMK precomputadas | Último commit de 2018; además el precómputo rara vez compensa |
| `pyrit` | `hashcat` | Proyecto efectivamente inactivo |
| `hccapx` / `-m 2500` | `hc22000` / `-m 22000` | `hcxhashtool` marca `hccapx` como *"deprecated"* |
| `hcxdumptool --nmea` | `hcxnmealog` | El GPS salió de `hcxdumptool` en la 7.0.0 |
| `asleap` para LEAP | `asleap` igualmente, asumiendo que está archivado | No hay sustituto, y encontrar LEAP es excepcional |

# Lo que falta en el arsenal público

Tres huecos que conviene conocer antes de prometer algo en una propuesta:

1. **Relay de EAP más allá de PEAP-MSCHAPv2.** `wpa_sycophant` sólo cubre *"Basic PEAP using MSCHAPv2"*. No hay herramienta pública mantenida para relayar TTLS, FAST o TEAP.
2. **Automatización del downgrade con perfilado previo.** Enumerar capacidades por cliente (leer los `eap.desired_type` de cada MAC) y decidir el ataque por dispositivo se hace a mano; ninguna herramienta lo encadena.
3. **Detección del punto ciego del WIDS.** Saber qué canales muestrea el WIDS del cliente, y cuándo, se hace observando sus propios sensores; no hay utilidad que lo mida.

<mark style="background: #8000E1A6;">El hueco 2 es el que más rinde si se automatiza con un script propio</mark>: la diferencia entre lanzar `--negotiate weakest` contra toda la flota —ruidoso, y rechazado por los clientes bien configurados— y atacar sólo a los dispositivos que el reconocimiento pasivo ya señaló como permisivos.

# Herramientas por nota

| Herramienta | Nota del vault |
| ----------- | -------------- |
| Suite Aircrack-ng | [[00 - La suite Aircrack-ng]] |
| `hcxdumptool` y `hcxtools` | [[00 - La suite hcx]] |
| `hashcat` | [[00 - Introducción a Hashcat]] |
| `hostapd` y `hostapd-mana` | [[00 - hostapd y su configuración]], [[02 - hostapd-mana]] |
| `EAPHammer` | [[00 - Introducción a EAPHammer]] |
| `MDK4` | [[00 - MDK4]] |
| `Kismet` | [[00 - Introducción a Kismet]] |

> [!info]+ Fuentes de esta nota
> Versiones y fechas de release verificadas contra la API de GitHub (`repos/<org>/<repo>/releases/latest` y `pushed_at`) y contra el directorio [w1.fi/releases](https://w1.fi/releases/) para `hostapd`/`wpa_supplicant`, el 2026-12-16. Nota de release de `hostapd-mana` 2.12: [sensepost/hostapd-mana releases](https://github.com/sensepost/hostapd-mana/releases). Sincronización de versiones de la cadena `hcx` y ruptura de compatibilidad: [changelog de hcxdumptool](https://github.com/ZerBea/hcxdumptool/blob/master/changelog). Deprecación de `hccapx`: [changelog de hcxtools](https://github.com/ZerBea/hcxtools/blob/master/changelog).
