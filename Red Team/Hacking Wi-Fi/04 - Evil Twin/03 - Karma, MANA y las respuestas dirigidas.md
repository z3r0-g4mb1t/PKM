---
tags:
  - Wi-Fi/Evil-Twin
  - Pentesting/Explotacion
Descripción: "Por qué Karma dejó de funcionar, qué inventó MANA para arreglarlo y cómo se configura hoy la respuesta dirigida sin encender todas las alarmas de la celda"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - Evil twin contra WPA2-PSK]]"
Nota siguiente: "[[04 - Frameworks automatizados y cuál usar]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

<mark style="background: #ADCCFFA6;">**Karma** es responder afirmativamente a cualquier `Probe Request` dirigido</mark>: el cliente pregunta por `CasaDeJuan`, el AP falso contesta "soy `CasaDeJuan`" aunque no lo sea. Dillon Beresford y Robert Graham lo presentaron en 2005 y durante una década fue la forma más barata de recoger clientes: no hacía falta saber nada de la red objetivo.

Hoy es residual, y entender **por qué** es lo que permite decidir cuándo vale la pena encenderlo.

# Por qué Karma dejó de funcionar

Tres cosas lo mataron, y ninguna fue un parche de seguridad explícito:

| Causa | Efecto |
| ----- | ------ |
| **Escaneo pasivo por defecto** | El cliente ya no pregunta: escucha beacons → [[01 - La lista de redes preferidas como superficie]] |
| **Probe dirigido sólo para redes ocultas** | Queda poquísimo que responder |
| **Un AP que responde a todo es obvio** | Un cliente que pregunta por un SSID inventado y recibe respuesta detecta el ataque |

La tercera es la clave defensiva y se implementó en los suplicantes: si al preguntar por un SSID aleatorio llega una respuesta, hay un Karma delante. Es la base de la alerta `KARMAOUI` de Kismet.

```shell-session
# Prueba de Karma en un solo comando: pedir por un SSID que no existe
$ sudo iw dev wlan0 scan ssid $(head -c 12 /dev/urandom | base32 | tr -d '=')
```

Si eso devuelve un BSS, el AP está respondiendo a cualquier cosa. <mark style="background: #FF5582A6;">Esa comprobación de treinta segundos es, a la vez, la mejor detección y el mejor test de tu propio montaje</mark>: antes de un engagement conviene verificar que tu AP **no** está respondiendo a basura si lo que querías era un twin dirigido.

# Qué aporta MANA

MANA, de SensePost (Dominic White y Ian de Villiers, Defcon 22, 2014), nació para arreglar los problemas prácticos de Karma, no para reemplazarlo. Su aportación conceptual es la **lista de PNL por dispositivo**:

```mermaid
graph TD
    A["Cliente envía probe<br/>dirigido a SSID-X"] --> B["MANA guarda<br/>MAC → {SSID-X}"]
    B --> C["Cliente envía probe<br/>genérico (SSID vacío)"]
    C --> D["MANA responde con<br/>TODOS los SSID<br/>que ese cliente pidió antes"]
    D --> E["El cliente ve su propia<br/>PNL aparecer en el aire"]
```

<mark style="background: #8000E1A6;">Eso convierte un probe genérico —que los clientes **sí siguen emitiendo**— en un vector útil</mark>, porque el AP ya no inventa SSID: devuelve los que ese dispositivo concreto ha pedido. Y en *loud mode*, responde a cada cliente con la PNL **agregada de todos los clientes vistos**, apostando a que dos dispositivos del mismo sitio compartan redes.

# La configuración real

Las opciones viven en el `hostapd.conf` de `hostapd-mana`:

```config
interface=wlan1
ssid=NoImporta
hw_mode=g
channel=6

enable_mana=1
mana_loud=1
mana_macacl=0
mana_wpaout=/tmp/mana.hccapx
```

| Opción | Qué hace |
| ------ | -------- |
| `enable_mana=1` | Activa el motor de respuesta dirigida |
| `mana_loud=1` | Responde a cada cliente con la PNL agregada de **todos** |
| `mana_macacl=0` | Si es `1`, respeta las ACL de `accept`/`deny` |
| `mana_wpaout` | <mark style="background: #FFB86CA6;">Vuelca los handshakes capturados</mark>, incluso los parciales |

> [!danger]+ `master` no es la versión que crees
> `sensepost/hostapd-mana` tiene publicadas las etiquetas `2.10` y `2.12`, ambas el 2026-08-16, pero **`master/src/common/version.h` declara `VERSION_STR "2.10"`**. Sólo la etiqueta `2.12` declara `"2.12"`.
>
> Clonar `master` y asumir que se tiene la base 2.12 —con `sae_pwe`, los *overrides* de RSN y los parches de SAE— es un error silencioso. Para el soporte moderno hay que clonar `--branch 2.12` explícitamente. Desarrollo en [[07 - Karma y MANA]].

```shell-session
$ git clone --branch 2.12 --depth 1 https://github.com/sensepost/hostapd-mana
$ cd hostapd-mana/hostapd && make -j$(nproc)
```

# Las ACL: la diferencia entre un ataque y un incidente

Responder a todo en una oficina significa que **todos** los dispositivos del edificio intentan asociarse a tu AP. Eso degrada la red, dispara el WIDS y, en un engagement con un alcance acotado a un departamento, puede sacarte del contrato.

```config
macaddr_acl=1
accept_mac_file=/etc/hostapd/objetivos.txt
mana_macacl=1
```

`macaddr_acl=1` conmuta a modo **lista blanca**: sólo las MAC del fichero se aceptan. `mana_macacl=1` hace que el motor de MANA **también** respete esa lista, en vez de responder a probes de cualquiera.

<mark style="background: #FFB8EBA6;">Sin `mana_macacl=1`, la ACL filtra la asociación pero no las respuestas de probe</mark>: el AP sigue contestando a todo el mundo, así que sigue siendo ruidoso y detectable aunque nadie llegue a asociarse. Es un fallo de configuración muy común.

La aleatorización de MAC complica la lista blanca: la MAC vista en el reconocimiento no es necesariamente la que el cliente usará contra tu AP. En la práctica, la lista blanca funciona contra dispositivos gestionados por MDM con aleatorización desactivada, y mal contra teléfonos personales.

# Cuándo encenderlo en 2026

| Escenario | ¿Karma/MANA? |
| --------- | ------------ |
| Conoces el SSID objetivo | **No**: evil twin dirigido, menos ruido → [[02 - Evil twin contra WPA2-PSK]] |
| Entorno con muchos IoT y dispositivos viejos | **Sí**: el parque antiguo sigue preguntando |
| Objetivo con una red **oculta** configurada | **Sí**: esos clientes gritan el SSID |
| Parque corporativo moderno y parcheado | **No**: coste de ruido alto, rendimiento casi nulo |
| Enterprise, para cosechar identidades | **Sí**, combinado con `--auth wpa-eap` → [[08 - WPA2-Enterprise, evil twin y robo de credenciales]] |

La quinta fila es donde MANA sigue brillando: contra 802.1X, lo que se quiere no es que el cliente se conecte sino que **empiece** el intercambio EAP y entregue su identidad y su reto. Para eso, atraer a cualquier cliente que pase sigue siendo útil.

# Lo que deja en el aire

| Artefacto | Alerta típica |
| --------- | ------------- |
| Respuestas a SSID inexistentes | `KARMAOUI` |
| Mismo SSID con BSSID distinto | `APSPOOF` / mismatch de BSSID |
| Muchas probe responses desde una MAC | Anomalía de tasa |
| Beacon con capacidades que no casan con el AP real | Comparación de *fingerprint* |

La última es la más difícil de evadir: un `hostapd` sobre una tarjeta Atheros no anuncia las mismas capacidades 802.11ax ni los mismos elementos de *vendor* que un Aruba o un Meraki. <mark style="background: #FF5582A6;">Clonar el SSID y el BSSID es fácil; clonar el *fingerprint* completo del beacon no</mark>. Se desarrolla en [[10 - Detección y evasión del evil twin]].

> [!info]+ Fuentes de esta nota
> Opciones `enable_mana`, `mana_loud`, `mana_macacl` y `mana_wpaout`, del `hostapd.conf` de [`sensepost/hostapd-mana`](https://github.com/sensepost/hostapd-mana). La discrepancia entre `master` (`VERSION_STR "2.10"`) y la etiqueta `2.12` se verificó leyendo `src/common/version.h` en ambas referencias el 2026-12-16; las fechas de publicación de ambas etiquetas (2026-08-16) vienen de la API de GitHub. Semántica de `macaddr_acl` y `accept_mac_file`, del `hostapd.conf` de hostap 2.12. Presentación original de MANA: *"Manna from Heaven"*, SensePost, Defcon 22 (2014). Alerta `KARMAOUI`, del catálogo de Kismet recogido en [[02 - Alertas y uso como WIDS]].
