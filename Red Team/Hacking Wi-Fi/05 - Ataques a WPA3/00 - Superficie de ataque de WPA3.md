---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Qué queda atacable cuando el oráculo offline desaparece: el mapa de decisión de WPA3 según el AKM, el PWE y los elementos de override que casi nadie lee"
Fecha de actualización: 2026-12-16
Nota previa: 
Nota siguiente: "[[01 - Reconocimiento de una red WPA3]]"
Area: "[[WPA3.base|WPA3]]"
---

WPA3 no hace mejor lo que hacía WPA2: **quita la pieza que lo sostenía todo**. <mark style="background: #ADCCFFA6;">Sin un verificador offline de la contraseña, el ataque central del pentest Wi-Fi —capturar y crackear— deja de existir</mark>. Lo que queda no es "WPA2 pero más caro": es un conjunto de vectores distintos, contra la configuración y contra la implementación, no contra la criptografía.

El error más común al enfrentarse a WPA3 es tratarlo como un bloque. En realidad son cuatro mecanismos independientes con superficies separadas, y lo primero es saber cuál tienes delante.

# El árbol de decisión

```mermaid
graph TD
    A["Leer RSNE y RSNXE del beacon"] --> B{"¿AKM?"}
    B -->|"00-0F-AC:2 y :8 juntos"| C["Modo transición WPA3<br/>→ downgrade a WPA2"]
    B -->|"sólo 00-0F-AC:8 / :24"| D{"¿RSNXE bit 5 (H2E)?"}
    B -->|"00-0F-AC:18"| E["OWE / Enhanced Open"]
    B -->|"00-0F-AC:12"| F["WPA3-Enterprise 192 bits"]
    B -->|"RSNE dice PSK<br/>pero hay RSNXOE"| G["RSN Overriding<br/>SAE oculto tras un disfraz WPA2"]
    D -->|No| H["PWE por hunting-and-pecking<br/>→ canal lateral Dragonblood"]
    D -->|Sí| I["H2E: sin canal lateral<br/>→ sólo fuerza bruta online, DoS<br/>o evil twin"]
    E --> J{"¿Elemento WFA<br/>OWE Transition?"}
    J -->|Sí| K["Hay un BSS abierto gemelo<br/>→ downgrade trivial"]
    J -->|No| L["OWE puro: sin autenticar el AP<br/>→ evil twin"]
```

El orden en que se recorre ese árbol durante un engagement —qué se clasifica antes de transmitir, qué rama toca y cuándo se cierra— está en [[14 - Playbook de ataque a WPA3]].

<mark style="background: #FF5582A6;">Las dos ramas que más rinden no son criptográficas</mark>: el modo transición y el RSN Overriding. Las dos consisten en que el AP, por compatibilidad, anuncia a la vez algo fuerte y algo débil.

# Qué deja atacar cada mecanismo

| Mecanismo | AKM | Material capturable | Ataque viable |
| --------- | --- | ------------------- | ------------- |
| **WPA3-Personal transición** | `:2` + `:8` | Handshake WPA2 (M1+M2) | Offline, como WPA2 → [[05 - WPA3 en modo transición y downgrade]] |
| **SAE puro, `sae_pwe=0`** | `:8` | Tiempos del bucle HnP | Canal lateral + diccionario offline |
| **SAE puro, H2E** | `:8` / `:24` | Nada | Fuerza bruta **online**, DoS, evil twin |
| **SAE-PK** | `:8` + RSNXE bit 6 | Nada; el AP está autenticado | Precomputación si la passphrase es corta |
| **OWE** | `:18` | Nada: no hay contraseña | Suplantación, nunca crackeo |
| **OWE transición** | `:18` + elemento WFA | Tráfico en claro del BSS abierto | Downgrade a red abierta |
| **WPA3-Enterprise** | `:5`/`:12` | Reto EAP, identidades | Lo mismo que WPA2-Enterprise → [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]] |

> [!important]+ El 4-way handshake sigue estando ahí
> SAE no sustituye al 4-way handshake: lo **alimenta**. Tras el `Confirm` el cliente y el AP ejecutan el mismo intercambio EAPOL de cuatro mensajes de [[03 - RSN, WPA2 y el 4-way handshake|WPA2]]. <mark style="background: #8000E1A6;">Capturarlo no sirve de nada</mark> porque el PMK ya no es derivable de la contraseña, pero sí sirve para confirmar que la asociación se completó y para contar clientes. Una captura de WPA3 llena de handshakes no es un fallo de la herramienta.

# Las tres cosas que WPA3 sí cerró

1. **El PMKID como vector.** <mark style="background: #FFB8EBA6;">SAE **sí** produce un PMKID, pero de otra cosa</mark>: en WPA2 es `HMAC-SHA1-128(PMK, "PMK Name" || MAC_AP || MAC_STA)`, una función de la contraseña; en SAE es `L((commit-scalar + peer-commit-scalar) mod r, 0, 128)`, una función de dos números aleatorios de sesión. Capturarlo no ofrece nada que atacar. Si `hcxdumptool` saca PMKIDs de una red WPA3, vienen de su rama PSK en modo transición, no de SAE.
2. **La deauth.** `PMF` es **obligatorio** en WPA3, no opcional. Las tramas de gestión van protegidas y una `Deauthentication` forjada se descarta. Las alternativas están en [[02 - Forzar el handshake sin romper la red]].
3. **El diccionario de GPU.** Sin verificador offline, el coste por intento pasa de nanosegundos a una ida y vuelta por el aire. La aritmética exacta está en [[06 - WPA3-SAE - fuerza bruta online y sus límites]].

# Los tres desplazamientos de 2019 a 2026

Si el material de referencia es de la época de *Dragonblood*, tres cosas han cambiado y afectan al plan de ataque:

| Entonces (2019) | Ahora (2026) |
| --------------- | ------------ |
| WPA3 era raro; el parque era WPA2 | WPA3 es **obligatorio** en 6 GHz y Wi-Fi 7; el modo transición es lo habitual en 2,4/5 GHz |
| H2E no existía: todo era hunting-and-pecking | H2E existe y es obligatorio en 6 GHz, pero `sae_pwe=0` **sigue siendo el valor por defecto** de `hostapd` |
| El downgrade era "ofrecer sólo PSK" | Existe además el **RSN Overriding**, en el que el AP legítimo se disfraza de WPA2 a propósito |

El tercero es el que descoloca un reconocimiento hecho con hábitos viejos: un beacon cuyo RSNE dice `PSK` puede pertenecer a una red WPA3 perfectamente configurada que esconde `SAE` en un elemento *vendor-specific*. Se desarrolla en [[04 - RSN Overriding y el modo compatibilidad]].

> [!warning]+ El laboratorio miente sobre el rendimiento
> Casi todo el material público sobre fuerza bruta contra SAE —incluidos los cursos— mide sobre **radios virtuales** (`mac80211_hwsim`). Ahí no hay propagación, ni colisiones, ni reintentos, ni el coste real de construir un `Commit` en un SoC barato. <mark style="background: #FFB86CA6;">Los números del laboratorio son entre 4 y 15 veces optimistas</mark> frente a un AP real. Nunca se promete un tiempo de ataque a partir de una cifra medida en `hwsim`.

# Cómo se recorre este sub-tema

El orden está pensado para un engagement real:

1. **Identificar** qué hay delante: [[01 - Reconocimiento de una red WPA3]].
2. **Entender el intercambio** para saber qué se puede tocar: [[02 - El intercambio SAE, trama a trama]].
3. **Buscar el fallo de configuración**, que es donde está el hallazgo: [[03 - Dragonblood - canales laterales y downgrade de grupo]] y [[04 - RSN Overriding y el modo compatibilidad]].
4. **Suplantar**, si el objetivo es el cliente y no la contraseña: [[05 - Evil twin contra SAE y el collider]], [[06 - SAE-PK y la red pública con contraseña conocida]].
5. **OWE**, que es un mundo aparte: [[08 - OWE - la arquitectura de Enhanced Open]] en adelante.
6. **Cerrar** con lo que se puede y no se debe hacer: [[07 - Denegación de servicio contra SAE]] y [[12 - Detección y evasión de ataques a WPA3]].

> [!warning]+ WPA3 no toca la capa de trama
> Todo lo de aquí es el **handshake**. Los ataques que atacan el formato de la trama —KRACK, FragAttacks, Kr00k, MacStealer— funcionan **igual contra WPA3 que contra WPA2**, porque CCMP y GCMP no cambiaron: <mark style="background: #FF5582A6;">migrar a WPA3 no cierra ninguno de ellos</mark> → [[00 - Por qué WPA3 no arregla la capa de trama]].

> [!info]+ Fuentes de esta nota
> Valores de AKM verificados en `src/common/wpa_common.h` de [hostap](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/wpa_common.h) (`RSN_AUTH_KEY_MGMT_SAE` = `00-0F-AC:8`, `_OWE` = `:18`, `_SAE_EXT_KEY` = `:24`). Bits del RSNXE en `src/common/ieee802_11_defs.h` (`WLAN_RSNX_CAPAB_SAE_H2E` = 5, `_SAE_PK` = 6). Valor por defecto de `sae_pwe` citado literalmente de `hostapd/hostapd.conf`. El marco de WPA3 y la obligatoriedad de H2E en 6 GHz, de la [WPA3 Specification](https://www.wi-fi.org/system/files/WPA3%20Specification%20v3.3.pdf) de la Wi-Fi Alliance.
