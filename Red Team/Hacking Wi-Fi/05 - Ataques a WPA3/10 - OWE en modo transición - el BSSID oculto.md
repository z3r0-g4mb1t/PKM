---
tags:
  - Wi-Fi/WPA3
  - Pentesting/Explotacion
Descripción: "El modo transición de OWE emite una red abierta de verdad junto a la cifrada: cómo encontrar su BSSID en el aire y por qué basta con omitir un elemento para anularlo"
Fecha de actualización: 2026-12-16
Nota previa: "[[09 - Reconocimiento y suplantación de OWE]]"
Nota siguiente: "[[11 - WPA3-Enterprise y el modo de 192 bits]]"
Area: "[[WPA3.base|WPA3]]"
---

OWE tiene el mismo problema de compatibilidad que SAE y lo resuelve de una forma distinta y más peligrosa. En lugar de meter dos AKM en el mismo BSS, <mark style="background: #FF5582A6;">el modo transición de OWE levanta **dos BSS separados**: uno realmente abierto y uno OWE</mark>, cada uno apuntando al otro. El tráfico de la red abierta va en claro, sin más.

Eso convierte el modo transición de OWE en algo cualitativamente peor que el de SAE: en SAE el downgrade exige un atacante activo que ofrezca PSK; aquí **la red insegura ya está emitiendo**.

# La mecánica

```mermaid
graph TD
    A["BSS abierto<br/>SSID: WiFi-Invitados<br/>BSSID: AA:…:01<br/>VISIBLE"] -->|"Elemento WFA OWE Transition<br/>apunta a AA:…:02"| B["BSS OWE<br/>SSID oculto<br/>BSSID: AA:…:02"]
    B -->|"Elemento WFA OWE Transition<br/>apunta a AA:…:01"| A
    C["Cliente antiguo"] -->|"Ve el SSID, se conecta"| A
    D["Cliente con OWE"] -->|"Ve el SSID, lee el elemento,<br/>se conecta al oculto"| B
    A --> E["Tráfico EN CLARO"]
    B --> F["Tráfico cifrado"]
```

El BSS OWE va con el **SSID oculto** para que los clientes antiguos no lo vean y no intenten asociarse a algo que no entienden. En la configuración de `EAPHammer` esa decisión aparece literalmente etiquetada:

```ini
[owe_transition]
owe_transition_bssid=fe:e1:de:ce:a5:ed
owe_transition_ssid=remmahpae
wpa_key_mgmt=OWE
owe_transition_ieee80211w=2
; cloaking
owe_transition_ignore_broadcast_ssid=1
```

En `hostapd` de serie la configuración es la misma idea con tres directivas:

```config
# BSS 1: el abierto, visible
interface=wlan1
ssid=WiFi-Invitados
owe_transition_bssid=02:00:00:00:01:00
owe_transition_ssid="WiFi-Invitados"

# BSS 2: el OWE, oculto
bss=wlan1_0
ssid=WiFi-Invitados
ignore_broadcast_ssid=1
wpa=2
wpa_key_mgmt=OWE
rsn_pairwise=CCMP
ieee80211w=2
owe_transition_bssid=02:00:00:00:00:00
owe_transition_ssid="WiFi-Invitados"
```

<mark style="background: #FFB8EBA6;">`owe_transition_ifname` es la alternativa cómoda</mark>: en lugar de escribir el BSSID del gemelo a mano, se referencia la interfaz y `hostapd` rellena el elemento solo. Es la forma documentada de evitar que los dos BSS se desincronicen cuando el BSSID cambia.

# Encontrar el gemelo abierto

El elemento de transición contiene las coordenadas exactas del otro BSS, y es público:

```shell-session
$ tshark -r recon.pcapng -T fields -e wlan.bssid -e wlan.ssid \
      -e wlan.wfa.ie.owe.bssid -e wlan.wfa.ie.owe.ssid \
      -e wlan.wfa.ie.owe.channel_info -e wlan.wfa.ie.owe.band_info | sort -u
```

| Campo | Qué devuelve |
| ----- | ------------ |
| `wlan.wfa.ie.owe.bssid` | **El BSSID del gemelo** |
| `wlan.wfa.ie.owe.ssid` | Su SSID (relevante porque puede no coincidir) |
| `wlan.wfa.ie.owe.channel_info` | Su canal |
| `wlan.wfa.ie.owe.band_info` | Su banda |

<mark style="background: #8000E1A6;">Un BSS OWE oculto no está oculto en ningún sentido operativo</mark>: su BSSID, su SSID y su canal vienen anunciados en claro en el beacon del BSS abierto que sí es visible. El "cloaking" sólo evita que aparezca en la lista de redes de un móvil.

La consecuencia práctica: una vez localizado el par, **el objetivo es el BSS abierto**, no el OWE. Escuchar ahí no requiere ningún ataque.

```shell-session
$ sudo hcxdumptool -i wlan0 -c 6a -w abierto.pcapng --bpfc="wlan addr3 020000000000"
$ tshark -r abierto.pcapng -Y 'http || dns' -T fields -e ip.src -e http.host -e dns.qry.name
```

# El ataque: omitir el elemento

La vía más limpia contra un cliente con OWE no es romper nada, sino **quitar información**:

```mermaid
sequenceDiagram
    participant C as Cliente con OWE
    participant F as AP falso (abierto, sin elemento WFA)
    participant R as Par legítimo (abierto + OWE)
    Note over R: El abierto anuncia el elemento<br/>que apunta al OWE
    F->>C: Beacon: SSID idéntico, SIN elemento de transición
    Note over C: No hay nada que indique<br/>que existe una versión cifrada
    C->>F: Asociación abierta
    Note over F: Tráfico en claro desde un cliente<br/>perfectamente capaz de cifrar
```

<mark style="background: #FFB86CA6;">El cliente no está haciendo nada mal</mark>: en el modo transición de OWE, la única señal de que existe una versión cifrada es ese elemento, y un AP que no lo incluye es, desde el punto de vista del cliente, una red abierta normal. No hay advertencia, no hay degradación visible y el usuario ve la misma barra de señal de siempre.

Es, estructuralmente, el mismo fallo que el downgrade de modo transición de SAE, y tiene la misma contramedida: el **Transition Disable KDE** con el bit `0x08`, que le dice al cliente ya autenticado *"para este SSID, exige OWE a partir de ahora"*. Igual que el resto de bits, su valor por defecto es `0` y casi nadie lo activa.

# Montar el ataque con EAPHammer

```shell-session
$ sudo ./eaphammer -i wlan1 --essid WiFi-Invitados --auth open \
      --channel 6 --hostile-portal
```

Nótese `--auth open`, no `--auth owe-transition`. <mark style="background: #FF5582A6;">Lo que se quiere es precisamente **no** anunciar que existe una versión cifrada</mark>: `--auth owe-transition` levantaría el par completo y los clientes con OWE se irían al BSS cifrado, que es lo contrario del objetivo. El modo `owe-transition` sirve para clonar fielmente una red en transición, no para degradar a sus clientes.

# Qué va en el informe

| Hallazgo | Severidad | Evidencia |
| -------- | --------- | --------- |
| **Existe un BSS realmente abierto** con el mismo SSID | Alta | Captura del elemento WFA + tráfico en claro capturado del BSS abierto |
| `transition_disable` sin el bit `0x08` | Media | El ataque de omisión funcionó contra un cliente que soporta OWE |
| El BSS OWE con `MFPR=0` | Media | Captura del beacon |
| Clientes conectados al BSS abierto pudiendo usar OWE | Alta | Lista de MAC en el abierto que también aparecen asociándose con OWE |

La última fila es la que convierte el hallazgo en algo que el cliente puede medir él mismo: <mark style="background: #ADCCFFA6;">si hay dispositivos capaces de OWE conectados al BSS abierto, el modo transición ya no está sirviendo para nada</mark> y se puede retirar sin romper a nadie. Es el argumento que cierra la recomendación.

> [!info]+ Fuentes de esta nota
> Directivas `owe_transition_bssid`, `owe_transition_ssid` y `owe_transition_ifname` citadas del bloque *OWE transition mode configuration* de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12, igual que los bits de `transition_disable` (bit 3, `0x08`, *"Enhanced Open (disable use of open network; require OWE)"*, por defecto 0). La sección `[owe_transition]` con `owe_transition_ignore_broadcast_ssid=1` y el comentario `; cloaking`, de [`settings/core/hostapd.ini`](https://github.com/s0lst1c3/eaphammer/blob/master/settings/core/hostapd.ini) de EAPHammer. Campos `wlan.wfa.ie.owe.*` verificados en la [Display Filter Reference de `wlan`](https://www.wireshark.org/docs/dfref/w/wlan.html). Definición de OWE, [RFC 8110](https://datatracker.ietf.org/doc/html/rfc8110); el modo transición en sí no es parte del RFC sino de la especificación de la Wi-Fi Alliance.
