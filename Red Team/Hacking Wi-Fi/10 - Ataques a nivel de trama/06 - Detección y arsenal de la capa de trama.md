---
tags:
  - Wi-Fi/Trama
  - Evasion
  - Tipo/Arsenal
Descripción: "Las cuatro PoC de Vanhoef con su estado real, el requisito de drivers parcheados que las condiciona y qué ve un WIDS de cada una"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - MacStealer y el aislamiento que no aísla]]"
Nota siguiente: "[[07 - Playbook de los ataques a nivel de trama]]"
Area: "[[Trama.base|Trama]]"
---

Todo el arsenal de esta familia sale del mismo grupo de investigación, y eso condiciona su forma: <mark style="background: #ADCCFFA6;">son **herramientas de prueba**, no de explotación</mark>. Dicen si un dispositivo es vulnerable; no dan una shell.

# Estado verificado

| Herramienta | Último push | ★ | Qué prueba |
| ----------- | ----------- | - | ---------- |
| **`macstealer`** | **2025-12-17** | 562 | Bypass de aislamiento de clientes (`CVE-2022-47522`) |
| **`fragattacks`** | 2025-04-29 | 1 337 | Los 11 CVE de fragmentación y agregación |
| **`krackattacks-scripts`** | 2024-12-25 | 3 545 | Reinstalación de clave |
| `dragondrain-and-time` | 2022-08-04 | 147 | SAE: DoS y canal lateral → [[13 - Arsenal de ataque a WPA3]] |
| `WPAxFuzz` | **2026-12-14** | 215 | Fuzzing de tramas de gestión y control |
| `mdk4` | Activo | — | DoS de gestión: autenticación, deauth, beacons, WIDS |

<mark style="background: #FFB86CA6;">`WPAxFuzz` es el único mantenido activamente</mark>, y es también el único que fuzzea la capa de gestión de forma sistemática en vez de probar vulnerabilidades concretas → [[07 - Denegación de servicio contra SAE]].

# El requisito que lo gobierna todo

> [!danger]+ Drivers parcheados, o el resultado es mentira
> `fragattacks` y `krackattacks-scripts` necesitan tarjetas que no reescriban los números de secuencia ni reordenen tramas. Con una tarjeta no soportada, la herramienta *"might say a device is secure although it's not"*.
>
> <mark style="background: #FF5582A6;">Un informe hecho con el hardware equivocado afirma lo contrario de la realidad</mark>, y nada en la salida lo indica.

| Tarjeta | 5 GHz | Modo mixto | Inyección |
| ------- | ----- | ---------- | --------- |
| **Alfa AWUS036ACM** | **Sí** | Driver parcheado | **Sí** |
| Intel Wireless-AC 8265 / 3160 | Sí | Driver parcheado | Sí |
| Alfa AWUS036NHA | No | Driver + firmware | Driver + firmware |
| TP-Link TL-WN722N **v1.x** | No | Driver + firmware | Driver + firmware |
| Alfa AWUS036ACH | Sí | **No** | Sí |

La vía práctica es la **imagen USB en vivo** que distribuye el proyecto FragAttacks, con los drivers modificados ya instalados. Compilarlos a mano es la parte que más tiempo consume y la que más falla.

El procedimiento que ordena estas pruebas —con el hardware como fase cero y el criterio de abandono— es [[07 - Playbook de los ataques a nivel de trama]].

# Por tarea

| Tarea | Comando |
| ----- | ------- |
| ¿Un **AP** acepta tramas en claro? | `./fragattack.py wlan0 ping I,P` |
| ¿Un **cliente** las acepta? | `./fragattack.py wlan0 --ap ping I,P` (monta `testnetwork`) |
| ¿Acepta tramas en claro fragmentadas? | `./fragattack.py wlan0 ping I,P,P` |
| ¿A-MSDU con EAPOL en claro? | `./fragattack.py wlan0 eapol-amsdu I,P` |
| ¿Reinstalación de PTK en un **cliente**? | `./krack-test-client.py` |
| ¿Reinstalación de GTK? | `./krack-test-client.py --group` |
| ¿Reinstalación en el handshake **FT de un AP**? | `./krack-ft-test.py wpa_supplicant -D nl80211 -i wlan0 -c client.conf` (`CVE-2017-13082`) |
| ¿Hay aislamiento de clientes? | `./macstealer.py wlan0 --c2c wlan1` (**dos tarjetas**) |
| ¿Kr00k? | `aireplay-ng -0` + `airdecap-ng -k 00…00` → [[02 - Kr00k y la clave de ceros]] |
| ¿PMF obligatorio? | `tshark -Y 'wlan.fc.type_subtype==8' -e wlan.rsn.capabilities.mfpr` |
| DoS de autenticación (sobrevive a PMF) | `mdk4 wlan0mon a -a <bssid> -s 100` |
| DoS por tramas de control (NAV) | <mark style="background: #FF5582A6;">Sin herramienta pública</mark>: hay que construirlas con `scapy` |

# Qué ve un WIDS

| Ataque | Señal | Detectabilidad |
| ------ | ----- | -------------- |
| **KRACK (4-way)** | M3 retransmitido fuera de secuencia; MITM de canal | Media |
| **KRACK (FT)** | <mark style="background: #8000E1A6;">Muchas tramas del mismo emisor con el **mismo PN de CCMP**</mark> | **Alta** |
| **Kr00k** | <mark style="background: #FFB8EBA6;">Deauth repetida contra el mismo cliente</mark> | **Alta** |
| **FragAttacks** | Fragmentos con PN no consecutivos; tramas en claro en red cifrada | Media-Alta |
| **MacStealer** | Dos asociaciones de la misma MAC en poco tiempo | **Alta**, si se correlaciona |
| DoS por control | Inundación de CTS/RTS con duración máxima | Alta, pero sin mitigación |

<mark style="background: #8000E1A6;">Kr00k y MacStealer son los más ruidosos, y por el mismo motivo</mark>: ambos necesitan desconectar a la víctima, y una desconexión forzada seguida de una reasociación inmediata es el patrón que cualquier WIDS decente marca. Los de FragAttacks son más silenciosos porque no tocan la asociación.

La señal de MacStealer merece detalle: el propio AP ve dos asociaciones de la misma MAC con **credenciales distintas** en pocos segundos. Eso está en sus registros, no hay que inferirlo del aire, y es exactamente la mitigación que proponen sus autores → [[05 - MacStealer y el aislamiento que no aísla]].

# La evasión, y su límite

| Medida | Efecto |
| ------ | ------ |
| Espaciar las desconexiones de Kr00k | Menos material, menos alertas |
| Usar las pruebas de FragAttacks que no desasocian | Silenciosas |
| No usar `mdk4` | Un DoS es imposible de ocultar y se nota al instante |
| Limitar el ataque a **un dispositivo** acordado | Lo único realmente aceptable |

<mark style="background: #FF5582A6;">La evasión aquí importa poco, porque el uso legítimo de estas herramientas no es sigiloso</mark>: se prueban dispositivos concretos, acordados, en una ventana acordada. Quien necesite sigilo no está haciendo una auditoría de capa de trama.

# Los huecos del arsenal

1. **No hay herramienta de Kr00k.** El procedimiento es manual con `aireplay-ng` y `airdecap-ng`. Es de los pocos ataques publicados sin PoC empaquetada.
2. **No hay prueba de Beacon Protection.** Comprobar si un AP firma sus beacons con la BIGTK requiere leer la captura a mano → [[04 - Los límites reales de PMF]].
3. **Ninguna cubre 6 GHz.** Las tarjetas soportadas por FragAttacks son de la generación de 2020 → [[00 - Lo que cambia para el atacante en 6 GHz|Wi-Fi 6E, 7 y MLO]].
4. **No hay nada para MLO.** La multiplicidad de enlaces de Wi-Fi 7 abre superficie nueva y ninguna PoC la toca.

El hueco 3 es el que más va a doler: <mark style="background: #FFB86CA6;">las pruebas de capa de trama no se pueden ejecutar contra un parque Wi-Fi 6E moderno</mark> porque no existe tarjeta soportada con radio de 6 GHz. Un informe honesto tiene que declararlo como limitación técnica, no omitirlo.

> [!info]+ Fuentes de esta nota
> Tabla de tarjetas, la advertencia sobre falsos negativos, los comandos de prueba y la existencia de la imagen USB en vivo, del [README de `vanhoefm/fragattacks`](https://github.com/vanhoefm/fragattacks). Los comandos `--ping`, `--other-bss`, `--c2c` y `--c2c-eth`, y la mitigación basada en detectar MAC recientes, del [README de `vanhoefm/macstealer`](https://github.com/vanhoefm/macstealer). Los parámetros de `krack-test-client.py` se verificaron en el propio script y la existencia de `krack-ft-test.py` en el listado de `krackattack/` por la API de GitHub; la firma del PN de CCMP repetido, de [`README-ap.md`](https://github.com/vanhoefm/krackattacks-scripts/blob/master/README-ap.md). Todas las fechas de último *push* y recuentos de estrellas, de la API de GitHub el 2026-12-16. El modo `a` de `mdk4` es *"Authentication Denial-Of-Service"*, y ninguno de sus diez modos implementa un ataque de NAV: verificado en su [README](https://github.com/aircrack-ng/mdk4) el 2026-12-16.
