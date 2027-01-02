---
tags:
  - Wi-Fi/Evil-Twin
  - Tipo/Arsenal
Descripción: "El set completo de 2026 con su estado real, el comando de arranque de cada pieza y los cuatro huecos que el ecosistema no cubre"
Fecha de actualización: 2026-12-16
Nota previa: "[[10 - Detección y evasión del evil twin]]"
Nota siguiente: "[[12 - Playbook del evil twin]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

# Estado verificado del ecosistema

| Herramienta | Versión | Último push | Papel |
| ----------- | ------- | ----------- | ----- |
| `hostapd` (hostap) | **2.12** (2026-08-07) | Activo | La base de todo |
| `hostapd-mana` | etiquetas **2.10** y **2.12** (2026-08-16) | Activo | MANA, WPE, captura de handshake |
| `airgeddon` | **v12.10** (2026-11-12) | 2026-11-17 | Framework de referencia |
| `fluxion` | **v6.39** (2026-11-06) | 2026-11-06 | Portal con validación de PSK |
| `EAPHammer` | sin releases | Activo | Enterprise, portales, OWE |
| `evilginx` | **v3.3.0** (2024-04-02) | 2026-06-10 | Proxy inverso, MFA |
| `berate_ap` | sin releases | 2026-08-27 | AP hostil guionizable |
| `responder` | Activo | Activo | NTLM sin tocar nada |
| `bettercap` | Activo | Activo | MITM, sslstrip2 |
| `ESP32Marauder` | **v1.21.1** (2026-12-03) | 2026-12-16 | Reconocimiento de bolsillo |
| `pi-pwnbox-rogueap` | sin releases | 2026-06-08 | Monta la pila en una Pi |
| `wifiphisher` | **v1.4 (2018-01-12)** | 2026-05-22 | Histórico; release de 2018 |
| `wifipumpkin3` | v1.1.7 (2023-11-16) | 2024-01-09 | Estancado |
| `flipper-zero-evil-portal` | — | 2024-07-26 | Proyecto de aprendizaje |
| `wirespy` | — | **2022-10-15** | Abandonado |

> [!danger]+ Dos trampas de versión
> 1. **`hostapd-mana`**: `master/src/common/version.h` declara `VERSION_STR "2.10"`. Hay que clonar `--branch 2.12` para tener la base moderna → [[03 - Karma, MANA y las respuestas dirigidas]].
> 2. **`evilginx`**: el repositorio se llama `evilginx2` y la herramienta es **Evilginx 3** → [[08 - evilginx y el robo de sesión con MFA]].

El procedimiento que encadena todo esto —con las señales de cada log, el control de alcance y el criterio de abandono— es [[12 - Playbook del evil twin]].

# Por tarea

| Tarea | Herramienta | Arranque |
| ----- | ----------- | -------- |
| Cosechar la PNL | `hcxdumptool` | `hcxdumptool -i wlan0 -c 1a,6a,11a -w pnl.pcapng --rds=1` |
| Evil twin PSK, medio handshake | `hostapd` + `hcxdumptool` | Config y filtro BPF en [[02 - Evil twin contra WPA2-PSK]] |
| Evil twin con PNL por dispositivo | `hostapd-mana` | `enable_mana=1`, `mana_wpaout=...` |
| Enterprise, cosecha de credenciales | `berate_ap` | `berate_ap --eap --mana-wpe wlan1 eth0 CorpWiFi` |
| Portal cautivo con validación | `fluxion` | Menú: *Handshake Snooper* → *Captive Portal* |
| Portal hostil, NTLM sin interacción | `EAPHammer` | `eaphammer -i wlan1 --channel 6 --auth wpa-eap --essid X --hostile-portal` |
| NTLM a pelo sobre un AP ya montado | `responder` | `responder -I wlan1 -wv` |
| Clonar un portal real | `EAPHammer` | `eaphammer --create-template --url https://portal.acme.com --name acme` |
| Robo de sesión con MFA | `evilginx` | Requiere un *phishlet* mantenido |
| Buscar apps que no validan TLS | `mitmproxy` | `mitmproxy --mode transparent --showhost` |
| Reconocimiento sin levantar sospecha | `ESP32Marauder` | En placa, con batería y GPS |
| Montar la caja de campo | `pi-pwnbox-rogueap` | Instala toda la pila en una Pi |

# Lo mínimo que hay que saber de `hostapd -dd`

Es la herramienta de diagnóstico que ningún framework sustituye. Las líneas que importan:

| Línea del log | Significado |
| ------------- | ----------- |
| `AP-STA-POSSIBLE-PSK-MISMATCH <mac>` | **Éxito**: medio handshake capturado |
| `AP-STA-CONNECTED <mac>` | El cliente entró: la PSK del fichero era correcta |
| `STA <mac> IEEE 802.11: deauthenticated due to local deauth request` | Lo echaste tú |
| `Could not set channel for kernel driver` | El canal no está permitido en el `country_code` |
| `nl80211: Failed to set beacon parameters` | La interfaz sigue gestionada, o no soporta modo AP |
| `WPA: Negotiated AKM ...` | Qué AKM acordó de verdad, frente al que creías ofrecer |

<mark style="background: #ADCCFFA6;">La última es la que resuelve los fallos silenciosos de WPA3 y de modo transición</mark>: el AKM negociado puede no ser el que se pretendía, y el log lo dice literalmente.

# Hardware

| Pieza | Para qué | Nota |
| ----- | -------- | ---- |
| Alfa AWUS036ACM (MT7612U) | 2,4 + 5 GHz, AP y monitor | El caballo de batalla |
| Alfa AWUS036NHA (AR9271) | 2,4 GHz, inyección fiable | **Requisito** de `dragondrain` |
| Adaptador 6 GHz (MT7921/AX210) | Wi-Fi 6E | Soporte de AP aún irregular en Linux |
| Raspberry Pi 5 + 2 adaptadores | Caja de campo | Una radio para el AP, otra para capturar |
| ESP32 con batería | Reconocimiento discreto | Sólo 2,4 GHz |

<mark style="background: #FFB86CA6;">Dos radios es el mínimo real</mark>, no un lujo: una no puede estar en modo AP y en modo monitor a la vez, así que con una sola interfaz se levanta el twin **o** se captura, nunca ambas cosas. Comprobarlo antes:

```shell-session
$ iw list | grep -A 10 "valid interface combinations"
```

# Los cuatro huecos del arsenal

1. **No hay evil twin para SAE que sirva de algo.** Ninguna herramienta lo implementa, y conceptualmente no puede: sin la contraseña no se completa SAE → [[05 - Evil twin contra SAE y el collider]].
2. **No hay clonador de fingerprint de beacon.** Copiar SSID y BSSID es trivial; copiar el conjunto y el orden de los elementos del beacon legítimo es manual, y no existe utilidad que lo genere a partir de una captura. <mark style="background: #FF5582A6;">Es el hueco con más impacto</mark>: es exactamente lo que detecta un WIPS decente → [[10 - Detección y evasión del evil twin]].
3. **No hay nada moderno para 6 GHz.** El soporte de modo AP en 6 GHz en Linux es irregular, y ninguna herramienta de bolsillo llega → [[00 - Lo que cambia para el atacante en 6 GHz|Wi-Fi 6E, 7 y MLO]].
4. **Los phishlets de `evilginx` no se mantienen en la versión libre.** Es la limitación práctica más cara del repertorio, y la declara el propio autor.

El hueco 2 es el que un operador puede cerrar con relativamente poco: un script que lea un beacon con `tshark`, extraiga la lista de `wlan.tag.number` y genere las directivas de `hostapd` que más se le aproximen. No existe, y sería la diferencia entre un twin detectado en un minuto y uno que aguanta.

> [!info]+ Fuentes de esta nota
> Todas las versiones, fechas de *release* y de último *push* se consultaron en la API de GitHub el 2026-12-16, repositorio por repositorio. La discrepancia de `VERSION_STR` en `hostapd-mana` se verificó leyendo `src/common/version.h` en `master` y en la etiqueta `2.12`. Eventos y mensajes de `hostapd` tomados de su código fuente y del `hostapd.conf` de hostap 2.12. Chipsets de los adaptadores Alfa, de las especificaciones del fabricante.
