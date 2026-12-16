---
tags:
  - Wi-Fi/WPA3
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
Descripción: "Por qué un evil twin clásico no funciona contra SAE, qué sí funciona cuando se conoce la contraseña, y qué es realmente el collider más allá del nombre"
Fecha de actualización: 2026-12-16
Nota previa: "[[04 - RSN Overriding y el modo compatibilidad]]"
Nota siguiente: "[[06 - SAE-PK y la red pública con contraseña conocida]]"
Area: "[[WPA3.base|WPA3]]"
---

El evil twin contra WPA2 funciona porque el atacante **no necesita completar nada**: le basta con que el cliente envíe M2 y se queda con un verificador crackeable. <mark style="background: #FF5582A6;">Contra SAE eso desaparece</mark>: el `Commit` del cliente no contiene nada atacable, y el atacante no puede producir un `Confirm` válido sin la contraseña. El cliente ve `Confirm mismatch`, se desconecta y lo intenta con el AP real.

La conclusión no es que el evil twin no sirva contra WPA3, sino que **cambia de objetivo**: deja de perseguir la contraseña y pasa a perseguir al cliente.

# Los tres escenarios

```mermaid
graph TD
    A{"¿Conoces la contraseña?"} -->|"Sí (red pública,<br/>PSK obtenida, insider)"| B["AP SAE legítimo clonado<br/>→ MITM completo"]
    A -->|No| C{"¿La red está<br/>en modo transición?"}
    C -->|Sí| D["Ofrecer sólo PSK<br/>→ handshake WPA2 crackeable"]
    C -->|No| E{"¿Objetivo?"}
    E -->|"Contraseña"| F["Fuerza bruta online<br/>o canal lateral"]
    E -->|"Que el cliente<br/>se vaya a otro sitio"| G["Collider: denegación<br/>+ red señuelo"]
    B --> H["SAE-PK lo impide<br/>si está activo"]
```

La rama de la izquierda es la que más se infravalora. <mark style="background: #8000E1A6;">SAE no autentica al AP más que por posesión de la contraseña</mark>: en una red cuya clave conoce todo el mundo —una cafetería, un hotel, una red de invitados con la clave en un cartel— **cualquiera puede levantar un AP SAE indistinguible del real**. WPA3 cifra el tráfico contra terceros; no protege contra alguien que tiene la clave.

# Clonar un AP SAE cuando se conoce la contraseña

La configuración mínima de `hostapd`, con los tres parámetros que suelen faltar:

```config
interface=wlan1
ssid=CafeCentral
hw_mode=g
channel=6

wpa=2
wpa_key_mgmt=SAE
rsn_pairwise=CCMP
ieee80211w=2
sae_password=lacontrasenadelcartel
sae_pwe=2
```

| Parámetro | Por qué está |
| --------- | ------------ |
| `wpa=2` | <mark style="background: #FFB8EBA6;">`wpa` es un **mapa de bits**, no un número de versión</mark>: `1` = WPA original, `2` = RSN, `3` = ambos. WPA3 **no** es `wpa=3` |
| `wpa_key_mgmt=SAE` | Lo que convierte esto en WPA3; sin ello es WPA2 |
| `ieee80211w=2` | PMF **obligatorio**. Si se deja en `0`, los clientes WPA3 rechazan la asociación |
| `sae_password=` | SAE usa esta directiva, no `wpa_passphrase`. Si falta, `hostapd` cae a `wpa_passphrase` |
| `sae_pwe=2` | Acepta H2E y HnP. Con `0`, un cliente que sólo hable H2E no entra |

> [!warning]+ El fallo que mata el 90 % de los intentos
> Olvidar `ieee80211w=2`. Un AP que anuncia `SAE` sin `MFPR` es una configuración que el estándar no contempla, y los suplicantes modernos la descartan sin mensaje útil: el usuario ve "no se puede conectar a esta red" y nada más. <mark style="background: #FF5582A6;">En el log de `hostapd` no aparece error alguno porque el cliente ni siquiera llega a enviar el `Commit`</mark>. Si un evil twin SAE no recibe conexiones, lo primero que hay que mirar es `ieee80211w`.

Para ganar la competición de señal contra el AP real hay que estar más cerca o emitir más, no sólo clonar el BSSID. Eso es exactamente lo que detecta la alerta `OVERPOWERED` de Kismet — ver [[12 - Detección y evasión de ataques a WPA3]].

# El collider, sin el nombre de marketing

Lo que se divulga como *collider evil twin* es levantar un AP con **el mismo ESSID y el mismo BSSID** que el legítimo pero con una configuración de seguridad incompatible. El cliente recibe beacons contradictorios del mismo BSSID y su máquina de estados se atasca: intenta asociarse, recibe rechazos alternos y acaba sin conexión.

<mark style="background: #FFB86CA6;">Conviene llamarlo por su nombre: es una **denegación de servicio** con un portal encima</mark>. No recupera contraseñas, no intercepta tráfico y no produce handshakes. Su único uso legítimo es empujar a los clientes hacia una red señuelo que sí controlas:

```mermaid
sequenceDiagram
    participant C as Cliente
    participant X as AP colisionado (mismo BSSID)
    participant S as AP señuelo (SSID atractivo, abierto)
    X->>C: Beacons con RSNE incompatible
    C->>X: Association Request
    X->>C: Rechazo / silencio
    Note over C: Reintentos agotados<br/>la red "no funciona"
    C->>S: El usuario elige otra red manualmente
    Note over S: Portal cautivo, captura de credenciales
```

El eslabón débil es el último paso: **depende de que el usuario haga algo**. Eso lo convierte en ingeniería social con soporte de radio, no en un ataque de protocolo, y conviene presentarlo así en el informe.

> [!danger]+ Alcance y consentimiento
> Un collider degrada el servicio de **todos** los clientes del BSSID, no sólo del objetivo. En un hospital, una planta industrial o cualquier entorno con dispositivos críticos sobre Wi-Fi, lanzarlo sin ventana acordada es inaceptable y, en varias jurisdicciones, sancionable. <mark style="background: #FF5582A6;">La alternativa defendible es documentar que el ataque es posible</mark> —con la evidencia del reconocimiento y la configuración que lo permite— sin ejecutarlo. Un hallazgo bien argumentado vale lo mismo que una demostración, y no apaga la red de nadie.

# El downgrade de banda, que casi nadie menciona

WPA3 es **obligatorio en 6 GHz**, pero la misma red suele existir también en 2,4 y 5 GHz, donde no lo es. En un despliegue con el mismo SSID en las tres bandas:

| Banda | WPA3 | Consecuencia |
| ----- | ---- | ------------ |
| 6 GHz | Obligatorio, con H2E y PMF | Nada que hacer por aquí |
| 5 GHz | Opcional; a menudo modo transición | Objetivo real |
| 2,4 GHz | Idem, y con más alcance | Objetivo preferido |

<mark style="background: #8000E1A6;">Un cliente tri-banda elige por calidad de señal, no por seguridad</mark>. Saturar o degradar la banda de 6 GHz —o simplemente operar desde una distancia a la que 6 GHz no llegue— hace que el cliente caiga a 2,4 GHz por sí solo, donde la red probablemente sí acepta PSK. No hace falta ningún ataque de protocolo: basta con geometría.

En el informe esto se traduce en una recomendación concreta y barata: **misma política de seguridad en todas las bandas del mismo SSID**, o SSID distintos con expectativas distintas.

# Qué herramienta sirve y cuál no

| Herramienta | ¿SAE? | Realidad verificada |
| ----------- | ----- | ------------------- |
| `hostapd` 2.12 | **Sí** | La referencia. `wpa_key_mgmt=SAE` + `ieee80211w=2` |
| `hostapd-mana` 2.12 | **Sí** | Declara soporte de 802.11be y 6 GHz desde 2026-08-16 |
| `EAPHammer` | **No** | <mark style="background: #FF5582A6;">`--auth` sólo acepta `open`, `wpa-psk`, `wpa-eap`, `owe`, `owe-transition`, `owe-psk`</mark>. No hay `sae` |
| `airgeddon` v12.10 | Parcial | Reconocimiento y DoS; el evil twin SAE se monta con `hostapd` a mano |
| `wifiphisher` | No | Base de 2018, sin SAE |

La ausencia de SAE en `EAPHammer` es un hueco real del arsenal público, no un olvido del lector: el detalle está en [[13 - Arsenal de ataque a WPA3]].

> [!info]+ Fuentes de esta nota
> Semántica de `wpa`, `wpa_key_mgmt`, `ieee80211w`, `sae_password` y `sae_pwe` citada de [`hostapd/hostapd.conf`](https://github.com/sensepost/hostapd-mana/blob/2.12/hostapd/hostapd.conf) de hostap 2.12. Las opciones de `--auth` de EAPHammer, leídas de [`core/cli.py`](https://github.com/s0lst1c3/eaphammer/blob/master/core/cli.py) del repositorio (`choices=['open','wpa-psk','wpa-eap','owe','owe-transition','owe-psk']`). Obligatoriedad de WPA3 y H2E en 6 GHz, de la [WPA3 Specification](https://www.wi-fi.org/system/files/WPA3%20Specification%20v3.3.pdf) de la Wi-Fi Alliance. Soporte declarado de 6 GHz en `hostapd-mana`, de su [nota de release 2.12](https://github.com/sensepost/hostapd-mana/releases).
