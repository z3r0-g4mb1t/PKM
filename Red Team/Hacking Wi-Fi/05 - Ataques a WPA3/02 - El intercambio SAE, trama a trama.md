---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Enumeracion
Descripción: "Qué viaja exactamente en Commit y Confirm, cómo se derivan PWE, k y PMK según el código de hostapd, y qué campos puede tocar un atacante sin conocer la contraseña"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Reconocimiento de una red WPA3]]"
Nota siguiente: "[[03 - Dragonblood - canales laterales y downgrade de grupo]]"
Area: "[[WPA3.base|WPA3]]"
---

Para atacar SAE hay que saber **qué campos del intercambio son manipulables sin conocer la contraseña**, y eso exige mirar el intercambio con detalle, no como una caja negra. Esta nota reconstruye el protocolo desde el código de `hostapd`, que es la implementación de referencia.

# Dónde vive SAE

SAE **no es un método EAP ni una fase del 4-way handshake**. Se ejecuta dentro de tramas `Authentication` de gestión 802.11, es decir, en la misma primitiva que usaban Open System y Shared Key:

| Campo fijo | Open System | SAE |
| ---------- | ----------- | --- |
| `wlan.fixed.auth.alg` | `0` | **`3`** |
| `wlan.fixed.auth_seq` | 1, 2 | **1 (Commit), 2 (Confirm)** |
| `wlan.fixed.status_code` | 0 = éxito | 0 = éxito · **76** pide token · **77** grupo no soportado · **126** se usa H2E · **127** se usa SAE-PK · **123** identificador desconocido |

<mark style="background: #ADCCFFA6;">Ese `auth.alg == 3` es la firma más barata de "aquí hay WPA3 en uso"</mark>, y sirve también para contar intentos fallidos en una captura.

> [!success]+ El `status_code` del Commit delata si H2E se usa de verdad
> El RSNXE dice si el AP *soporta* H2E; el `status_code` del `Commit` dice si una asociación concreta lo *usó*. `WLAN_STATUS_SAE_HASH_TO_ELEMENT` vale **126** y `WLAN_STATUS_SAE_PK` vale **127**. <mark style="background: #FF5582A6;">Un AP con `sae_pwe=2` que acepta asociaciones con `status_code = 0` sigue derivando PWE por hunting-and-pecking para esos clientes</mark>, y por tanto sigue siendo medible. Es la comprobación que convierte "soporta H2E" en "usa H2E", y no aparece en ninguna herramienta de escaneo.

```shell-session
$ tshark -r captura.pcapng -Y 'wlan.fixed.auth.alg == 3' -T fields \
      -e frame.time_relative -e wlan.sa -e wlan.da \
      -e wlan.fixed.auth_seq -e wlan.fixed.status_code \
      -e wlan.fixed.finite_cyclic_group
```

# Las dos rondas

```mermaid
sequenceDiagram
    participant S as STA
    participant A as AP
    Note over S,A: Ambos derivan PWE de (contraseña, SSID, MACs)
    S->>A: Auth seq=1 · Commit<br/>group · scalar · element
    A->>S: Auth seq=1 · Commit<br/>group · scalar · element
    Note over S,A: K = rand · (scalar_peer·PWE + element_peer)<br/>k = x(K) → keyseed → KCK ‖ PMK
    S->>A: Auth seq=2 · Confirm<br/>send-confirm · confirm
    A->>S: Auth seq=2 · Confirm
    Note over S,A: Association Request/Response
    Note over S,A: 4-way handshake EAPOL normal
```

**El intercambio es simétrico**: no hay iniciador privilegiado. Cualquiera de los dos puede enviar `Commit` primero, y ambos envían la misma estructura. Esa simetría es la que da nombre al protocolo (*equals*) y la que hace posible el ataque de reflexión contra implementaciones descuidadas.

## Commit: qué viaja

| Campo | Filtro de Wireshark | Contenido |
| ----- | ------------------- | --------- |
| Grupo | `wlan.fixed.finite_cyclic_group` | 19 = NIST P-256, 20 = P-384, 21 = P-521 |
| Scalar | `wlan.fixed.scalar` | `(rand + mask) mod r` |
| Element | `wlan.fixed.finite_field_element` | `inverse(mask · PWE)` |
| Token (opcional) | `wlan.ext_tag.sae.anti_clogging_token` | Devuelto si el AP lo pidió |
| ID de contraseña | `wlan.ext_tag.sae.password_identifier` | Sólo con H2E |
| Grupos rechazados | `wlan.ext_tag.rejected_groups.group` | **Sólo con H2E** |

`rand` y `mask` son dos números aleatorios de sesión. <mark style="background: #8000E1A6;">El escalar es su suma y el elemento esconde `mask` dentro de `PWE`</mark>: ninguno de los dos revela la contraseña, y ninguno se repite entre sesiones. Por eso capturar un `Commit` no da nada.

## Confirm: qué prueba

| Campo | Filtro | Contenido |
| ----- | ------ | --------- |
| Send-Confirm | `wlan.fixed.send_confirm` | Contador anti-replay de Confirm enviados |
| Confirm | `wlan.fixed.confirm` | `CN(KCK, send-confirm, scalars y elementos de ambos)` |

Si el `Confirm` no cuadra, `hostapd` registra `SAE: Confirm mismatch` y rechaza. Ese mensaje es, literalmente, **el oráculo del ataque de fuerza bruta online**: una contraseña correcta produce un `Confirm` válido y una incorrecta no, y la diferencia es visible en la red.

# La derivación, con las fórmulas reales

Las dos vías de obtener el `PWE` (el punto de curva que representa la contraseña) son el corazón de toda la discusión de seguridad de WPA3.

## Hunting-and-Pecking: el bucle que filtra

```text
para counter = 1, 2, 3, ...:
    pwd-seed  = HMAC-SHA256(MAX(a1,a2) ‖ MIN(a1,a2), password ‖ counter)
    pwd-value = KDF-z(pwd-seed, "SAE Hunting and Pecking", p)
    si pwd-value < p y x = pwd-value produce una y válida en la curva:
        PWE encontrado
```

<mark style="background: #FF5582A6;">El número de vueltas depende de la contraseña y de las MACs</mark>, y como cada vuelta cuesta un HMAC y una raíz cuadrada modular, el tiempo total filtra ese número. Ésa es exactamente la fuga de *Dragonblood*. `hostapd` imprime `SAE: counter = NNN` en modo depuración, que es la forma más limpia de ver el problema en un laboratorio propio.

## Hash-to-Element: tiempo constante

```text
pwd-seed  = HKDF-Extract(SSID, password [‖ identifier])
pwd-value = HKDF-Expand(pwd-seed, "SAE Hash to Element u1 P1", len)   → u1 → P1
pwd-value = HKDF-Expand(pwd-seed, "SAE Hash to Element u2 P2", len)   → u2 → P2
PT  = P1 + P2
val = H(0^n, MAX(addrs) ‖ MIN(addrs))  reducido al rango 1..q-1
PWE = val · PT
```

Dos diferencias operativas, no sólo criptográficas:

1. **Sin bucle**: el número de operaciones es fijo, así que no hay nada que medir.
2. <mark style="background: #FFB8EBA6;">`PT` **no depende de las MACs**</mark>, sólo de SSID y contraseña. El AP lo precalcula una vez al arrancar y de ahí deriva el `PWE` por cliente. Eso abarata SAE para el AP y es parte de por qué H2E se impuso.

# Lo que sí liga el intercambio: la sal del keyseed

La derivación de claves es donde el estándar cierra el ataque de downgrade de grupo:

```text
keyseed      = HKDF-Extract(salt, k)
KCK ‖ PMK    = KDF-Hash(keyseed, "SAE KCK and PMK", (scalar + scalar_peer) mod r)
PMKID        = L((scalar + scalar_peer) mod r, 0, 128)
```

El `salt` es **ceros**… salvo cuando se usa H2E y alguna de las dos partes declaró grupos rechazados: entonces la sal es la **concatenación de las listas de grupos rechazados**, ordenada por cuál de las dos MAC es mayor.

> [!important]+ Por qué esa sal mata el downgrade de grupo
> Si un atacante fuerza a la STA a rechazar el grupo 20 para que use el 19, la STA **anuncia ese rechazo** en su `Commit` y lo mete en la sal. El AP legítimo, que no vio ningún rechazo, deriva una sal distinta, obtiene otro `keyseed` y el `Confirm` no cuadra. <mark style="background: #8000E1A6;">La manipulación se detecta sola, sin necesidad de que nadie la compare</mark>. Es la contramedida de `VU#871675`, y **sólo funciona con H2E**: con hunting-and-pecking la lista de grupos rechazados ni siquiera se envía.

Para SAE-EXT-KEY (AKM `00-0F-AC:24`) la etiqueta cambia a `"SAE-PK keys"` si hay SAE-PK, y el PMK pasa a medir lo que mida el hash del grupo en vez de 32 bytes fijos. `hostapd` rechaza SAE-EXT-KEY sin H2E con el mensaje `SAE: Tried to use EXT-KEY AKM without H2E`.

# Qué puede tocar un atacante

| Campo | ¿Manipulable sin la contraseña? | Para qué sirve |
| ----- | ------------------------------- | -------------- |
| `finite_cyclic_group` | **Sí** | Forzar un grupo débil → [[03 - Dragonblood - canales laterales y downgrade de grupo]] |
| `scalar`, `element` | Sí, pero basura | Agotar estado del AP → [[07 - Denegación de servicio contra SAE]] |
| `send_confirm` | **Sí** | Desincronizar y expulsar al cliente |
| `status_code` | Sí (si se suplanta al AP) | Rechazar grupos, pedir tokens falsos |
| `confirm` | No | Requiere el KCK, que requiere la contraseña |
| Identidad del AP | Sí, salvo con SAE-PK | Evil twin → [[05 - Evil twin contra SAE y el collider]] |

<mark style="background: #FFB86CA6;">Los tres primeros no necesitan conocer nada</mark> y son la base de todo lo que se puede hacer contra SAE sin la contraseña: manipular la negociación, llenar la tabla de estado o romper la sincronización.

> [!info]+ Fuentes de esta nota
> Fórmulas tomadas literalmente de los comentarios y el código de [`src/common/sae.c`](https://github.com/sensepost/hostapd-mana/blob/2.12/src/common/sae.c) de hostap 2.12: `sae_derive_commit_element_ecc()` (`COMMIT-ELEMENT = inverse(scalar-op(mask, PWE))`), `sae_derive_k_ecc()` (`K = scalar-op(rand, elem-op(scalar-op(peer-commit-scalar, PWE), PEER-COMMIT-ELEMENT))`), `sae_derive_keys()` (sal del `keyseed`, etiquetas `"SAE KCK and PMK"` y `"SAE-PK keys"`, `PMKID = L(..., 0, 128)`) y las etiquetas `"SAE Hunting and Pecking"` / `"SAE Hash to Element u1 P1"`. Nombres de campo verificados en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html). Valores de `status_code` 76 y 77 según IEEE 802.11.
