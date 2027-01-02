---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Enumeracion
Descripción: "El mecanismo de 2026 por el que un AP WPA3 se anuncia como WPA2 a propósito: cómo reconocerlo, por qué rompe el reconocimiento clásico y qué abre y cierra"
Fecha de actualización: 2026-12-16
Nota previa: "[[03 - Dragonblood - canales laterales y downgrade de grupo]]"
Nota siguiente: "[[05 - Evil twin contra SAE y el collider]]"
Area: "[[WPA3.base|WPA3]]"
---

En agosto de 2026 `hostapd` 2.12 añadió **RSN overriding**, el mecanismo que la Wi-Fi Alliance llama *WPA3-Personal Compatibility Mode*. <mark style="background: #ADCCFFA6;">Consiste en que el AP publica dos descripciones de su propia seguridad: una falsa y débil en el RSNE de siempre, y la real en elementos *vendor-specific* que sólo entienden los clientes nuevos</mark>. No es un ataque: es una función deliberada, y cambia las reglas del reconocimiento.

Ningún material de formación lo cubre todavía, y es el motivo más probable de que un reconocimiento hecho con hábitos de 2024 clasifique mal una red en 2026.

# El problema que resuelve

El modo transición WPA3 clásico mete `PSK` y `SAE` en la misma lista de AKM del RSNE. Hay clientes desplegados que **no implementan correctamente la extensibilidad del RSNE** y, al ver un AKM que no conocen, no se conectan en absoluto. La documentación de `hostapd` lo dice sin rodeos:

> [!quote]+ `hostapd/hostapd.conf`, bloque *RSNE/RSNXE override*
> *"The main purpose of this mechanism is to make the AP look like it is using an older security mechanism (e.g., WPA2-Personal) to older STAs while allowing new stations use newer security mechanisms (e.g., WPA3-Personal) based on the override values."*

La solución es dejar el RSNE "limpio" —WPA2-Personal, PMF opcional— y poner SAE, GCMP-256 y PMF obligatorio en elementos paralelos.

```mermaid
graph TD
    A["Beacon del AP"] --> B["RSNE (ID 48)<br/>AKM: WPA-PSK<br/>PMF: opcional"]
    A --> C["RSNE Override (221, OUI type 0x29)<br/>AKM: SAE<br/>GCMP-256 · PMF requerido"]
    A --> D["RSNE Override 2 (221, 0x2a)<br/>AKM: SAE-EXT-KEY<br/>para Wi-Fi 7 / MLO"]
    A --> E["RSNXE Override (221, 0x2b)"]
    B --> F["STA antigua: ve WPA2<br/>y se conecta con PSK"]
    C --> G["STA moderna: ve SAE<br/>y se conecta con WPA3"]
```

# Cómo se reconoce

Los cuatro elementos, con sus identificadores verificados en el código:

| Elemento | OUI type | Vendor type completo |
| -------- | -------- | -------------------- |
| RSNE Override | `0x29` | `0x506f9a29` |
| RSNE Override 2 | `0x2a` | `0x506f9a2a` |
| RSNXE Override | `0x2b` | `0x506f9a2b` |
| RSN Selection | `0x2c` | `0x506f9a2c` |

```shell-session
$ tshark -r recon.pcapng -Y 'wlan.tag.number == 221 && wlan.tag.oui == 0x506f9a' \
      -T fields -e wlan.bssid -e wlan.ssid -e wlan.tag.vendor.oui.type | sort -u
```

<mark style="background: #FF5582A6;">Si aparece `0x29` o `0x2b`, el `AUTH` que muestra `airodump-ng` es falso</mark>. La red no es WPA2: es WPA3 disfrazada, y atacarla como WPA2 produce un informe equivocado en la dirección más vergonzosa posible —decir que una red bien configurada está mal configurada.

El cuarto elemento, **RSN Selection**, es la pieza que cierra el círculo: la STA lo incluye en su `Association Request` para declarar **qué juego eligió**. En el código de hostap los valores son `RSN_SELECTION_RSNE` (0), `RSN_SELECTION_RSNE_OVERRIDE` (1) y `RSN_SELECTION_RSNE_OVERRIDE_2` (2), y hay además un KDE propio (`WFA_KEY_DATA_RSN_OVERRIDE_LINK`, selector `50-6F-9A:0x2d`) que liga la elección al 4-way handshake.

# Lo que abre y lo que cierra

| Para el atacante | Efecto |
| ---------------- | ------ |
| **Clasificación errónea** | Un reconocimiento que sólo lee el RSNE clasifica WPA3 como WPA2 |
| **Evil twin más creíble** | Copiar sólo el RSNE produce un AP "WPA2" idéntico al que anuncia el legítimo a las STA antiguas |
| **Downgrade por omisión** | Una STA moderna que no recibe los elementos de override negocia por el RSNE, es decir, **PSK** |
| **Pero**: handshake inútil | Si la red real sólo tiene credenciales SAE, el `wpa_passphrase` del RSNE puede no existir siquiera |

El tercer punto es el más interesante, y es la razón por la que este mecanismo se parece tanto a un modo transición: <mark style="background: #8000E1A6;">el AP tiene que seguir aceptando PSK de verdad para que las STA antiguas funcionen</mark>. Si acepta PSK de verdad, el downgrade de [[05 - WPA3 en modo transición y downgrade]] vuelve a aplicar tal cual, sólo que ahora la señal en el beacon es distinta.

La diferencia práctica con el modo transición clásico: en el clásico, una STA moderna *ve* SAE y lo prefiere. Aquí, una STA moderna que por cualquier motivo no procese los elementos de override —porque un atacante los elimina en un AP falso— **no tiene forma de saber que existía una opción mejor**.

# La trampa del `sae_accept_h2e_without_use`

`hostapd` 2.12 trae un parámetro nuevo que existe precisamente por este mecanismo, y su documentación es la mejor descripción pública del problema:

```text
# Accept SAE association when the STA advertises SAE H2E support in the RSNXE
# but authenticated using the hunting-and-pecking loop (i.e., did not use H2E).
# By default (0), hostapd rejects such an association as a potential downgrade
# when sae_pwe=2.
#sae_accept_h2e_without_use=0
```

Dos lecturas. La defensiva: <mark style="background: #FFB8EBA6;">`hostapd` detecta por sí solo el downgrade de H2E</mark> —una STA que dice saber H2E pero no lo usa— y lo rechaza. La ofensiva: ese rechazo es la razón por la que un ataque de downgrade de PWE contra un AP moderno falla, y la razón por la que conviene comprobar si el despliegue lo ha desactivado "para que los móviles X funcionen". El propio comentario avisa de que activarlo *"weakens SAE downgrade protection"*.

# Qué preguntar en la auditoría

| Pregunta | Dónde se comprueba | Por qué importa |
| -------- | ------------------ | --------------- |
| ¿Hay elementos de override? | Captura de beacon, OUI type `0x29`/`0x2b` | Determina si el RSNE describe la realidad |
| ¿El RSNE de respaldo acepta PSK real? | Intento de asociación con PSK | Si sí, hay downgrade; si no, el disfraz es inocuo |
| ¿`sae_accept_h2e_without_use`? | Configuración del AP | Si está a 1, se perdió la detección de downgrade de PWE |
| ¿`rsn_override_mfp` = 2? | Elemento de override | PMF obligatorio para los clientes nuevos |
| ¿`rsn_override_omit_rsnxe` = 1? | Ausencia del RSNXE | Oculta las capacidades reales al reconocimiento |

Esas cinco preguntas están integradas en la fase de clasificación de [[14 - Playbook de ataque a WPA3]], que es donde cambian la rama entera.

El último es una curiosidad útil: cuando se usa override, `hostapd` permite **omitir el RSNXE por completo** por interoperabilidad. Un AP así no anuncia H2E ni SAE-PK aunque los soporte, y una herramienta que dependa del RSNXE para clasificar se quedará sin datos. La respuesta es leer el **RSNXE Override** en su lugar.

> [!info]+ Fuentes de esta nota
> El mecanismo y su propósito, citados literalmente del bloque *RSNE/RSNXE override* de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12, igual que `sae_accept_h2e_without_use` y `rsn_override_omit_rsnxe`. La fecha de incorporación, del [`hostapd/ChangeLog`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/ChangeLog): *"2026-08-07 - v2.12· support RSN overriding (e.g., WPA3-Personal Compatibility Mode)"*. Tipos de OUI y vendor types de `src/common/ieee802_11_defs.h` (`WFA_RSNE_OVERRIDE_OUI_TYPE` 0x29 · `WFA_RSNE_OVERRIDE_2_OUI_TYPE` 0x2a · `WFA_RSNXE_OVERRIDE_OUI_TYPE` 0x2b · `WFA_RSN_SELECTION_OUI_TYPE` 0x2c). Enumeración `RSN_SELECTION_*` y el KDE `WFA_KEY_DATA_RSN_OVERRIDE_LINK` (`50-6F-9A:0x2d`), de `src/common/wpa_common.h`.
