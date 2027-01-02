---
tags:
  - Wi-Fi/Trama
  - Evasion
  - Tipo/Defensa
Descripción: "Qué protege 802.11w exactamente, las cuatro categorías de trama que deja fuera, y los ataques que siguen funcionando con MFPR=1"
Fecha de actualización: 2026-12-16
Nota previa: "[[03 - FragAttacks - fragmentación y agregación]]"
Nota siguiente: "[[05 - MacStealer y el aislamiento que no aísla]]"
Area: "[[Trama.base|Trama]]"
---

PMF es la primera recomendación de casi todos los informes de este área, y con razón: cierra la desautenticación, que es la palanca de la mitad del repertorio. <mark style="background: #ADCCFFA6;">Pero **no protege todas las tramas de gestión**, y saber cuáles deja fuera es lo que separa una recomendación informada de un eslogan</mark>.

# Qué protege exactamente

802.11w (*Protected Management Frames*) añade tres cosas:

| Mecanismo | Qué hace |
| --------- | -------- |
| **Cifrado de tramas de gestión unicast** | Deauth y disassoc van protegidas por la PTK |
| **BIP** (*Broadcast Integrity Protocol*) | Firma las de difusión con la IGTK |
| **SA Query** | El AP comprueba si una asociación nueva es legítima |

```config
ieee80211w=2
```

| Valor | Significado |
| ----- | ----------- |
| `0` | Desactivado |
| `1` | **Capable**: se usa si el cliente lo soporta (`MFPC=1`) |
| `2` | **Required**: obligatorio (`MFPC=1`, `MFPR=1`) |

<mark style="background: #FFB86CA6;">Sólo `2` cierra el ataque</mark>. Con `1`, un cliente que no anuncie soporte negocia sin PMF y sigue siendo desautenticable, lo que convierte la configuración en decorativa para la parte antigua del parque.

# Las cuatro categorías que quedan fuera

```mermaid
graph TD
    A["Tramas 802.11"] --> B["Gestión protegida<br/>✅ Deauth, Disassoc,<br/>Action tras asociarse"]
    A --> C["Gestión PRE-asociación<br/>❌ Beacon, Probe,<br/>Authentication, Assoc Req"]
    A --> D["Tramas de CONTROL<br/>❌ RTS, CTS, ACK,<br/>Block Ack"]
    A --> E["Beacons<br/>❌ Salvo Beacon Protection<br/>(802.11, raro)"]
```

| Categoría | Por qué no se puede proteger | Qué habilita |
| --------- | ---------------------------- | ------------ |
| **Gestión pre-asociación** | No hay clave todavía | Evil twin, CSA forjado antes de asociar |
| **Tramas de control** | No llevan cuerpo cifrable | <mark style="background: #FF5582A6;">DoS por RTS/CTS y por Block Ack</mark> |
| **Beacons** | Son de difusión y anteriores a la clave | Suplantación de AP, beacon spam |
| **Tramas de datos en claro** | PMF no es cifrado de datos | Los fallos de FragAttacks → [[03 - FragAttacks - fragmentación y agregación]] |

## La vía legítima: 802.11v

Hay una quinta categoría que no es "lo que PMF deja fuera" sino "lo que PMF no puede tocar porque es el protocolo funcionando bien". <mark style="background: #FF5582A6;">Una petición de **BSS Transition Management** (802.11v) consigue el efecto de una deauth por la puerta de delante</mark>: el AP le sugiere al cliente que se mueva a otro BSS y, si no lo hace antes de que expire el temporizador, lo desasocia.

| Aspecto | Detalle |
| ------- | ------- |
| Trama | Action, categoría WNM |
| ¿La protege PMF? | **Sí**, es gestión post-asociación |
| ¿Sirve de todos modos? | <mark style="background: #8000E1A6;">Sí, desde el AP hostil al que el cliente ya está asociado</mark> |

El matiz se malinterpreta a menudo: PMF **sí** protege estas tramas, así que no se pueden falsificar contra una asociación legítima. Lo que habilita es desconectar limpiamente a un cliente ya asociado al AP del atacante, y explotar despliegues que aceptan 802.11v sin PMF. El mecanismo está documentado en [[00 - El estándar 802.11 y sus generaciones]].

La segunda es la que menos se conoce. <mark style="background: #8000E1A6;">Las tramas de control no tienen protección de ningún tipo en ninguna versión de Wi-Fi</mark>, lo que deja abierto un DoS de capa física-MAC que PMF no toca:

| Ataque de control | Efecto |
| ----------------- | ------ |
| **CTS flood** con duración alta | Todos los clientes callan por el NAV |
| RTS flood | Lo mismo, desde otro ángulo |
| Block Ack manipulado | Descarta tramas legítimas del flujo |

```shell-session
# mdk4 NO hace CTS flood. Su modo `a` es DoS de autenticación,
# que también sobrevive a PMF pero por otra razón.
$ sudo mdk4 wlan0mon a -a AA:BB:CC:DD:EE:FF -s 100
```

> [!warning]+ Ninguna herramienta pública hace el ataque de NAV
> Es el hueco más llamativo del arsenal. `mdk4` tiene diez modos de ataque (`b`, `a`, `p`, `d`, `m`, `e`, `s`, `w`, `f`, `x`) y <mark style="background: #FF5582A6;">ninguno inunda con CTS ni manipula el NAV</mark>. El modo `a` es *"Authentication Denial-Of-Service"*: envía tramas de autenticación a los AP al alcance, y *"too many clients can freeze or reset several APs"*.
>
> Ese modo también esquiva PMF, pero por un motivo distinto y que conviene no confundir: <mark style="background: #FFB8EBA6;">la autenticación ocurre **antes** de que existan claves</mark>, así que no hay nada con lo que proteger esas tramas. Es agotamiento de recursos del AP, no secuestro del medio.
>
> Para el ataque de NAV hay que construir las tramas a mano (`scapy` sobre una interfaz en monitor con inyección), y es lo que lo mantiene fuera del repertorio habitual pese a ser trivial en teoría.

El campo `Duration/ID` es de **16 bits**, pero cuando el bit 15 vale 0 los bits 0-14 son la duración en microsegundos: <mark style="background: #FFB86CA6;">2¹⁵ − 1 = **32 767 µs** de reserva del medio con una sola trama</mark>. (Con el bit 15 a 1 el campo deja de ser una duración y pasa a ser un AID, que es lo que usa PS-Poll.)

Cada CTS falso con ese valor obliga a todo el que la oiga a actualizar su NAV y callarse 32,7 ms. <mark style="background: #FF5582A6;">Repitiéndolo unas treinta veces por segundo se silencia una celda entera</mark> con un consumo de canal ridículo, y **no hay contramedida en el estándar**: el NAV es obligatorio y las tramas de control no se autentican en ninguna versión de 802.11.

# Qué sigue funcionando con `MFPR=1`

La lectura operativa de esta tabla, convertida en procedimiento, está en [[07 - Playbook de los ataques a nivel de trama]].

| Ataque | ¿Sobrevive a PMF? |
| ------ | ----------------- |
| Deauth / disassoc dirigida o de difusión | **No** |
| Kr00k (requiere deauth) | **No** → [[02 - Kr00k y la clave de ceros]] |
| Fluxion y los portales que dependen del jammer | **No** → [[00 - Fluxion]] |
| **PMKID** | **Sí**: es el 4-way, no gestión → [[03 - PMKID en 2026 y los APs que siguen respondiendo]] |
| **Captura pasiva del handshake** | **Sí**: basta esperar |
| **Evil twin** | **Sí**: la asociación es pre-clave → [[00 - Anatomía de un evil twin]] |
| **FragAttacks** | **Sí**: capa de datos |
| **KRACK** | **Sí**: el 4-way no es gestión → [[01 - KRACK y la reinstalación de clave]] |
| **DoS por tramas de control** | **Sí**: sin protección posible |
| Fuerza bruta de 802.1X / spraying | **Sí** |
| Robo de PSK desde un host | **Sí** → [[03 - Robo de PSK desde máquinas comprometidas]] |

<mark style="background: #FFB8EBA6;">Seis de las once filas sobreviven</mark>. Eso no resta valor a PMF: las que cierra son las más baratas y ruidosas, y son la puerta de entrada de los frameworks automatizados. Pero un informe que presente PMF como la solución está sobrevendiendo.

# Beacon Protection: la pieza que casi nadie activa

El estándar añadió más tarde la protección de beacons, que firma el beacon con la BIGTK:

```config
beacon_prot=1
```

| Qué cierra | Qué no |
| ---------- | ------ |
| Modificación de un beacon legítimo | Un beacon **nuevo** de un BSSID distinto |
| CSA forjado dentro de un beacon del AP real | El evil twin: emite sus propios beacons con su propia clave |

<mark style="background: #FF5582A6;">Es la confusión habitual</mark>: la protección de beacons no detecta un evil twin. Protege la integridad de los beacons **de un AP concreto** frente a modificación, no la autenticidad del SSID frente a un emisor nuevo. Para eso hace falta un WIPS → [[10 - Detección y evasión del evil twin]].

# SA Query: lo que de verdad frena la suplantación de asociación

Cuando un AP con PMF recibe una petición de asociación de una estación que ya tiene asociada, no la acepta sin más: envía un **SA Query** por el canal protegido existente.

```mermaid
sequenceDiagram
    participant A as Atacante (suplanta MAC)
    participant P as AP
    participant C as Cliente real
    A->>P: Association Request (MAC del cliente)
    P->>C: SA Query Request (protegida con la PTK)
    C->>P: SA Query Response (válida)
    P->>A: Rechazo: la asociación sigue viva
```

<mark style="background: #8000E1A6;">Eso es lo que impide suplantar la MAC de un cliente ya asociado en una red con PMF</mark>, y es la razón por la que el bypass por MAC de los portales cautivos no funciona igual en una red protegida → [[02 - Suplantación de MAC de un cliente autorizado]].

# Cómo comprobarlo

```shell-session
$ tshark -r captura.pcapng -Y 'wlan.fc.type_subtype==8' -c 1 \
      -T fields -e wlan.ssid -e wlan.rsn.capabilities.mfpc -e wlan.rsn.capabilities.mfpr
```

| `mfpc` | `mfpr` | Estado |
| ------ | ------ | ------ |
| `0` | `0` | **Disabled**: todo el repertorio clásico disponible |
| `1` | `0` | **Capable**: los clientes antiguos siguen expuestos |
| `1` | `1` | **Required**: la deauth está cerrada |

`wifi_db` lo da ya derivado en su columna `pmf`, junto al decodificado `rsn_capabilities_text` (`0x00c0` → `MFPR, MFPC`) → [[00 - wifi_db]].

> [!info]+ Fuentes de esta nota
> Valores de `ieee80211w` y la directiva `beacon_prot`, del `hostapd.conf` de hostap 2.12. Mecánica de SA Query, de BIP y de la protección de beacons, de la especificación IEEE 802.11 (cláusula de *Protected Management Frames*). El límite de 32 767 µs del campo `Duration/ID` se deriva de su propia estructura en IEEE 802.11: con el bit 15 a 0, los bits 0-14 expresan la duración en µs, luego el máximo es 2¹⁵ − 1; con el bit 15 a 1 el campo codifica un AID (PS-Poll). Que el modo `a` de `mdk4` es *"Authentication Denial-Of-Service"* —y que ninguno de sus diez modos (`b`, `a`, `p`, `d`, `m`, `e`, `s`, `w`, `f`, `x`) inunda con CTS ni toca el NAV— se verificó en el [README de `aircrack-ng/mdk4`](https://github.com/aircrack-ng/mdk4) el 2026-12-16, junto a sus opciones `-a <ap_mac>` y `-s <pps>`. Campos `wlan.rsn.capabilities.mfpc` y `.mfpr`, verificados en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html).
