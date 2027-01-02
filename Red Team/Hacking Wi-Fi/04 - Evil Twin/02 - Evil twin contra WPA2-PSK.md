---
tags:
  - Wi-Fi/Evil-Twin
  - Wi-Fi/WPA
  - Pentesting/Explotacion
Descripción: "El caso base del evil twin: capturar medio handshake sin conocer la PSK, qué señal lo confirma en el log y por qué ese hash hay que verificarlo antes de reportarlo"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - La lista de redes preferidas como superficie]]"
Nota siguiente: "[[03 - Karma, MANA y las respuestas dirigidas]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

El evil twin contra WPA2-PSK se apoya en una asimetría del 4-way handshake: <mark style="background: #ADCCFFA6;">el cliente envía M2 —que contiene un MIC calculado con su PSK— **antes** de que el AP haya demostrado nada</mark>. Un AP falso que no conozca la contraseña recibe ese M2 igualmente, y con él tiene un verificador crackeable offline.

No hace falta completar el handshake. Hace falta llegar a M2.

# Por qué M2 basta

```mermaid
sequenceDiagram
    participant C as Cliente
    participant F as AP falso (PSK cualquiera)
    F->>C: Beacon: SSID idéntico, WPA2-PSK
    C->>F: Association Request
    F->>C: Association Response (éxito)
    F->>C: EAPOL M1 (ANonce)
    C->>F: EAPOL M2 (SNonce + MIC con SU PSK)
    Note over F: ✓ Verificador capturado
    Note over F: El AP falso no puede calcular<br/>el MIC de M3 → el cliente aborta
```

<mark style="background: #8000E1A6;">El MIC de M2 es una función de la PSK real del cliente, del ESSID y de los dos nonces</mark>, todos ellos conocidos por el atacante. Eso es un oráculo offline completo: `hashcat -m 22000` lo prueba contra un diccionario igual que un handshake completo.

# Configuración mínima

```config
interface=wlan1
ssid=CorpWiFi
hw_mode=g
channel=6

wpa=2
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
auth_algs=1

wpa_passphrase=cualquiercosa
```

| Detalle | Por qué |
| ------- | ------- |
| `wpa=2` | Mapa de bits: `1` = WPA, `2` = RSN/WPA2, `3` = ambos. **No** es un número de versión |
| `wpa_passphrase` irrelevante | Sólo hace falta para que `hostapd` arranque; que no coincida es lo que confirma el éxito |
| `auth_algs=1` | Sólo Open System. Con `2` (Shared Key) muchos clientes modernos ni lo intentan |
| `rsn_pairwise=CCMP` | Añadir TKIP sólo si el AP real lo anuncia; si no, es una diferencia detectable |

Para suplantar también el BSSID, y capturar en paralelo:

```shell-session
$ sudo ip link set wlan1 down
$ sudo macchanger -m 9C:9A:03:39:BD:7A wlan1
$ sudo ip link set wlan1 up
$ sudo hcxdumptool -i wlan0 -c 6a --bpfc="wlan addr3 9c9a0339bd7a" -w medio.pcapng &
$ sudo hostapd hostapd.conf
```

> [!success]+ La línea que confirma el éxito
> ```text
> wlan1: AP-STA-POSSIBLE-PSK-MISMATCH f2:7b:12:97:b2:e8
> ```
> Significa que el cliente completó M2 con **su** PSK y que no coincide con la del AP falso. <mark style="background: #ADCCFFA6;">Es exactamente lo buscado</mark>, y es la señal que hay que buscar en el log en vez de mirar si el cliente "se conectó" — porque nunca se conectará.
>
> Si en cambio aparece `AP-STA-CONNECTED`, el cliente se asoció con la contraseña del fichero, lo que sólo pasa si se puso la correcta por accidente.

# El detalle que decide si el resultado vale

El hash resultante lleva `*00` como *message pair*, es decir **M1+M2 marcado como `challenge`**:

```shell-session
$ hcxpcapngtool -o hash.hc22000 medio.pcapng
$ hcxhashtool -i hash.hc22000 --info=stdout
```

> [!important]+ Un `challenge` prueba al cliente, no a la red
> Sólo M3 confirma que el AP legítimo comparte ese PMK, y un AP falso jamás puede emitirlo. <mark style="background: #FFB86CA6;">Si el usuario tenía la contraseña mal guardada —un dedazo, una red antigua con el mismo nombre— se craquea una passphrase que la red real rechaza</mark>, y el informe afirma algo falso.
>
> Verificarlo exige una de dos cosas: asociarse de verdad con la contraseña obtenida, o contrastarla contra un par `authorized` capturado del AP legítimo. El campo, sus valores y los filtros de `hcxhashtool` están en [[02 - El formato 22000 y los message pairs]].

# Cómo conseguir que el cliente llegue

| Vía | Requisito | Ruido |
| --- | --------- | ----- |
| **Esperar** una asociación natural | Paciencia; el cliente tiene que moverse o reiniciar Wi-Fi | Cero |
| **Más señal** que el AP real | Proximidad física | Cero en el aire; `OVERPOWERED` si el WIDS la tiene activa |
| **Deauth dirigida** al cliente | <mark style="background: #FF5582A6;">`MFPR=0`</mark> | `DEAUTHFLOOD` por encima del umbral |
| **Deauth de difusión** | `MFPR=0` | `BCASTDISCON`; afecta a toda la celda |
| **CSA forjado** | `MFPR=0` y sin *beacon protection* | Bajo, pero poco fiable |

Las tres últimas **no están disponibles** contra una red con PMF obligatorio, que es lo normal desde Wi-Fi 6. El catálogo completo de alternativas, con lo que sigue funcionando en 2026, está en [[02 - Forzar el handshake sin romper la red]].

# La variante de portal: pedir la contraseña

Cuando el objetivo no es crackear sino **que el usuario entregue la PSK**, el montaje cambia: el AP falso se levanta **abierto**, con DHCP y un portal que imita la página de "reautenticación" del router.

<mark style="background: #FFB8EBA6;">El cliente con un perfil WPA2 guardado no se asocia solo a un AP abierto con el mismo SSID</mark> — el perfil no encaja. Tiene que elegirlo a mano, y por eso este ataque necesita que la red real **no funcione**:

```mermaid
graph LR
    A["Deauth continua<br/>al AP real"] --> B["El usuario ve<br/>'no se puede conectar'"]
    B --> C["Busca la red en la lista"]
    C --> D["Elige el AP abierto<br/>con el mismo nombre"]
    D --> E["Portal pide la contraseña<br/>del Wi-Fi"]
    E --> F["Validación contra<br/>el handshake capturado"]
```

Ese flujo es exactamente el de `fluxion`, y su paso de **validación contra un handshake previo** es lo que lo hace útil: descarta las contraseñas inventadas por el usuario. Pero depende de dos cosas que a menudo no se dan: un handshake capturable y **PMF desactivado** para poder mantener la deauth. Detalle en [[04 - Frameworks automatizados y cuál usar]], y el encaje de esta variante dentro del procedimiento, en [[12 - Playbook del evil twin]].

# Qué va en el informe

| Evidencia | De dónde sale |
| --------- | ------------- |
| El cliente se asoció a un AP no autorizado | `AP-STA-POSSIBLE-PSK-MISMATCH` con su MAC y la hora |
| Se capturó material criptográfico | El fichero `hc22000` y su `--info` |
| La contraseña se recuperó | El resultado de `hashcat`, **más** la verificación contra la red real |
| El parque permite la deauth | Captura del beacon con `MFPR=0` |

El segundo punto vale por sí solo aunque el crackeo fracase: <mark style="background: #8000E1A6;">demostrar que un portátil corporativo entrega su verificador a cualquier AP con el SSID correcto es el hallazgo</mark>, y la recomendación —PMF obligatorio, y pasar a Enterprise o a SAE— no depende de que la contraseña caiga.

> [!info]+ Fuentes de esta nota
> Semántica de `wpa`, `wpa_key_mgmt`, `auth_algs` y `wpa_passphrase`, y el evento `AP-STA-POSSIBLE-PSK-MISMATCH`, de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) y del código de hostap 2.12. El flujo de validación contra handshake de `fluxion`, de su [README](https://github.com/FluxionNetwork/fluxion): *"All authentication attempts at the captive portal are checked against the handshake file captured earlier"*. Alertas y umbrales de Kismet, del catálogo en [[02 - Alertas y uso como WIDS]].
