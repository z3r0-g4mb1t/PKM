---
tags:
  - Wi-Fi/Trama
  - Pentesting/Explotacion
Descripción: "El fallo de firmware que cifra el búfer pendiente con una clave de ceros tras la disociación, por qué la deauth lo convierte en un grifo, y cómo se prueba"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - KRACK y la reinstalación de clave]]"
Nota siguiente: "[[03 - FragAttacks - fragmentación y agregación]]"
Area: "[[Trama.base|Trama]]"
---

<mark style="background: #ADCCFFA6;">Cuando una estación se disocia, el firmware del chip borra la clave de sesión de su memoria. Pero el búfer de transmisión todavía tiene tramas pendientes, y las envía cifradas con lo que quedó: **una clave de todo ceros**</mark>.

Ése es Kr00k (`CVE-2019-15126`), descubierto por ESET y presentado en RSA 2020. Es el fallo conceptualmente más simple de toda esta familia y el que mejor ilustra por qué el estado del firmware importa tanto como el protocolo.

# El mecanismo

```mermaid
sequenceDiagram
    participant A as Atacante
    participant C as Cliente (chip vulnerable)
    Note over C: Asociado, tráfico normal<br/>cifrado con la PTK
    A->>C: Deauth
    Note over C: Disociación:<br/>el firmware pone la TK a CEROS
    Note over C: Pero el búfer de TX<br/>aún tiene tramas pendientes
    C->>A: Esas tramas, cifradas con<br/>CLAVE DE CEROS
    Note over A: Descifrables por cualquiera
    Note over C: Se reasocia y vuelve<br/>a cifrar correctamente
```

| Detalle | Valor |
| ------- | ----- |
| Lo que se obtiene | <mark style="background: #FFB86CA6;">Unos pocos kilobytes por disociación</mark> |
| Cómo se repite | Una deauth más: el búfer se vuelve a vaciar |
| Qué cifra | CCMP con TK = `00…00` |
| Qué no afecta | El handshake ni la PTK: se renegocia bien al reasociar |

<mark style="background: #8000E1A6;">La clave operativa es la repetibilidad</mark>: cada ciclo de deauth y reasociación produce otro puñado de tramas descifrables. Desautenticando en bucle, el goteo se convierte en un caudal, y el cliente apenas nota una reconexión.

# Qué chips

| Fabricante | Alcance |
| ---------- | ------- |
| **Broadcom** | Muy extendido: Apple, routers, muchos portátiles |
| **Cypress** | Derivado del negocio Wi-Fi de Broadcom; IoT y Raspberry Pi |
| Qualcomm, MediaTek | Variantes relacionadas reportadas después |

El alcance es la parte que importa: <mark style="background: #FF5582A6;">afecta al **chip**, no al sistema operativo</mark>. Un iPhone parcheado al día con un chip sin actualizar sigue siendo vulnerable, y un dispositivo IoT con un Cypress de 2018 no tiene ruta de parche en absoluto.

ESET estimó más de mil millones de dispositivos afectados en su publicación original. La cifra es del fabricante del informe y conviene citarla como tal, no como dato independiente.

# Probarlo

No hay herramienta empaquetada, y eso es parte del punto. El procedimiento tiene dos mitades: **detectar** es fácil, **descifrar** no.

```shell-session
# 1 · Capturar en el canal del objetivo
$ sudo airodump-ng -c 6 --bssid AA:BB:CC:DD:EE:FF -w kr00k wlan0mon

# 2 · Desautenticar al cliente (repetidamente)
$ sudo aireplay-ng -0 5 -a AA:BB:CC:DD:EE:FF -c 11:22:33:44:55:66 wlan0mon
```

## Detectar: la señal está en el orden de las tramas

<mark style="background: #FFB8EBA6;">El indicio no exige descifrar nada</mark>: es que haya tramas de datos cifradas **inmediatamente después** de la desautenticación. Un cliente no vulnerable no transmite nada ahí.

```shell-session
$ tshark -r kr00k-01.cap \
      -Y 'wlan.fc.type_subtype == 12 || (wlan.fc.type == 2 && wlan.fc.protected == 1)' \
      -T fields -e frame.time_relative -e wlan.fc.type_subtype -e wlan.sa -e wlan.ccmp.extiv
```

| Lo que se ve | Veredicto |
| ------------ | --------- |
| Deauth (subtipo 12) y **nada** después | <mark style="background: #ADCCFFA6;">No vulnerable</mark> |
| Deauth y luego varias tramas de datos cifradas del cliente | <mark style="background: #FF5582A6;">Candidato a vulnerable</mark> |
| El `ccmp.extiv` de esas tramas **continúa** la secuencia anterior | Confirma que son del búfer, no de una sesión nueva |

La tercera fila es la que distingue un vaciado de búfer de una reconexión rápida, y es el dato que va al informe.

## Descifrar: por qué `airdecap-ng` NO sirve

> [!danger]+ `airdecap-ng -k 00…00` no descifra tráfico de Kr00k
> Es el error que circula en varias guías. La opción `-k` de `airdecap-ng` toma una **PMK**, no la clave de sesión: su código llama a `calc_ptk(st_cur, opt.pmk)` para **derivar** la PTK a partir de esa PMK y de los nonces del handshake, y después descifra con los bytes 32-47 de la PTK, que son la TK.
>
> <mark style="background: #FF5582A6;">Una PMK de ceros deriva una TK que **no** es de ceros</mark>, así que el descifrado falla. Y además `airdecap-ng` exige un handshake válido en la captura (`valid_ptk`), que en este escenario corresponde a la sesión *anterior* a la desautenticación.

Kr00k no cifra con una PMK nula: cifra con una **TK de 16 bytes a cero**, saltándose toda la derivación. Descifrarlo requiere hacer CCMP a mano:

| Pieza | Valor en Kr00k |
| ----- | -------------- |
| **TK** | `00` × 16 (CCMP-128) |
| Nonce CCMP | `prioridad (1B) || A2 (6B) || PN (6B)` |
| PN | Los 6 bytes del campo CCMP de la propia trama |
| A2 | La MAC del transmisor |

```python
# Esqueleto: AES-CCM con TK de ceros sobre el payload de una trama CCMP
from cryptography.hazmat.primitives.ciphers.aead import AESCCM

tk = b"\x00" * 16
nonce = bytes([priority]) + a2 + pn          # 13 bytes
AESCCM(tk, tag_length=8).decrypt(nonce, ciphertext + mic, aad)
```

<mark style="background: #8000E1A6;">Que haga falta escribir esto es el hallazgo</mark>: Kr00k es de los pocos ataques publicados sin PoC pública, y por eso figura como hueco del arsenal en [[06 - Detección y arsenal de la capa de trama]]. Para una auditoría, la detección de la sección anterior basta como evidencia; el descifrado sólo hace falta si el cliente pide demostrar el impacto.

# El patrón: claves que se borran mal

Kr00k y el caso de Android 6 en KRACK son el mismo error conceptual desde dos capas distintas:

| Caso | Capa | Error |
| ---- | ---- | ----- |
| KRACK en `wpa_supplicant` 2.4/2.5 | Suplicante | Borrar la clave y luego "reinstalarla" del búfer vacío |
| **Kr00k** | Firmware del chip | Borrar la clave con el búfer de TX aún lleno |

<mark style="background: #8000E1A6;">En los dos casos el fallo es de **orden de operaciones**, no de criptografía</mark>: la clave se destruye antes de que termine lo que la necesitaba. Es el tipo de error que no se encuentra auditando el protocolo, sólo auditando la implementación.

# En un engagement

| Uso | Valor |
| --- | ----- |
| Descifrar tráfico de un cliente concreto | Bajo: son kilobytes, y hace falta deauth |
| **Identificar chips sin actualizar** | **Alto**: inventario de dispositivos sin soporte |
| Demostrar que PMF importa | Alto: el mismo ataque falla con `MFPR=1` |
| Justificar el ciclo de vida del hardware IoT | Alto |

La segunda es el uso real: <mark style="background: #FFB86CA6;">un dispositivo vulnerable a Kr00k en 2026 es un dispositivo cuyo firmware no se ha tocado desde antes de 2020</mark>, lo que implica que tampoco tiene los parches de FragAttacks ni los de nada posterior. Se reporta como riesgo de ciclo de vida, no como un descifrado puntual.

> [!info]+ Fuentes de esta nota
> Mecánica del fallo —la TK puesta a cero al disociar con el búfer de transmisión aún lleno—, los fabricantes afectados (Broadcom y Cypress) y la estimación de dispositivos, del informe de ESET *"Kr00k – CVE-2019-15126: Serious vulnerability deep inside your Wi-Fi encryption"* (2020), presentado en RSA Conference 2020; la cifra de mil millones de dispositivos es de ese informe y se cita como tal. `CVE-2019-15126` es el identificador de esa publicación en NVD.
>
> Que `airdecap-ng -k` toma una **PMK** y no la clave de sesión se verificó en `src/airdecap-ng/airdecap-ng.c` del [código de Aircrack-ng](https://github.com/aircrack-ng/aircrack-ng) el 2026-12-16: la cadena de uso dice `-k <pmk> : WPA Pairwise Master Key in hex`, la línea `st_cur->valid_ptk = calc_ptk(st_cur, opt.pmk)` deriva la PTK, y `decrypt_ccmp(h80211, pkh.caplen, st_cur->ptk + 32)` descifra con los bytes 32-47 de esa PTK.
>
> La construcción del nonce CCMP (`prioridad || A2 || PN`, 13 bytes) y la longitud de 16 bytes de la TK de CCMP-128 son las definidas en **IEEE 802.11, cláusula de CCMP**. Los filtros `wlan.fc.protected`, `wlan.fc.type_subtype` y `wlan.ccmp.extiv` se verificaron en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html); el subtipo **12** corresponde a Deauthentication.
