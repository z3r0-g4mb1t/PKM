---
tags:
  - Wi-Fi/Evil-Twin
  - Evasion
  - Tipo/Deteccion
Descripción: "Las tres capas donde se detecta un AP hostil, qué firma deja hostapd que no se puede borrar y cuáles de las evasiones habituales son inútiles"
Fecha de actualización: 2026-12-16
Nota previa: "[[09 - Hardware de campo - Flipper, ESP32 y Pineapple]]"
Nota siguiente: "[[11 - Arsenal del evil twin]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

Un evil twin se detecta en tres sitios distintos, y conviene separarlos porque las contramedidas del atacante sólo aplican a uno de ellos. <mark style="background: #ADCCFFA6;">La radio, el cliente y el servidor</mark>: la primera se puede falsificar con esfuerzo, la segunda casi no, y la tercera no se puede tocar en absoluto.

```mermaid
graph TD
    A["Evil twin activo"] --> B["Radio<br/>WIDS/WIPS del cliente"]
    A --> C["Cliente<br/>EDR del endpoint"]
    A --> D["Servidor<br/>IdP, DC, RADIUS"]
    B --> E["Evadible con trabajo:<br/>clonar el fingerprint"]
    C --> F["Poco evadible:<br/>el cambio de red se registra"]
    D --> G["NO evadible:<br/>pasa fuera de tu alcance"]
```

# Capa 1 · La radio

Un WIDS compara lo que oye con el inventario autorizado. Las señales, por orden de fiabilidad:

| Señal | Por qué delata | ¿Evadible? |
| ----- | -------------- | ---------- |
| **SSID autorizado con BSSID desconocido** | El inventario sabe qué BSSID son suyos | Sí: clonar el BSSID |
| **Mismo BSSID desde dos posiciones** | Triangulación por RSSI entre sensores | **No**, si hay varios sensores |
| **Fingerprint del beacon distinto** | Elementos, orden, capacidades, vendor IE | Con mucho trabajo |
| **Número de secuencia incoherente** | Dos emisores con el mismo BSSID y contadores distintos | Difícil |
| **Deauth por encima del umbral** | `DEAUTHFLOOD`, `BCASTDISCON` | No usar deauth |
| **Respuesta a SSID inexistentes** | `KARMAOUI` | No usar Karma |

<mark style="background: #FF5582A6;">La segunda y la cuarta son las que hunden el ataque</mark>, y son las que ninguna guía menciona. Clonar el BSSID resuelve la primera y **crea** la segunda: ahora hay dos radios emitiendo el mismo BSSID desde sitios distintos, con contadores de secuencia independientes, y eso es trivial de correlacionar para un sistema con sensores en varias plantas.

## El fingerprint del beacon

Un AP corporativo moderno anuncia decenas de elementos: capacidades HE y EHT de 802.11ax/be, elementos de vendor propios, RM/802.11k, 802.11v, y los pone **en un orden concreto**. `hostapd` sobre una tarjeta genérica anuncia otro conjunto y otro orden.

```shell-session
# Extraer los números de elemento del beacon legítimo, en orden
$ tshark -r legitimo.pcapng -Y 'wlan.fc.type_subtype==8' -c 1 \
      -T fields -e wlan.tag.number
```

Comparar esa lista con la del propio AP falso es la comprobación que hay que hacer **antes** de empezar, no después. <mark style="background: #FFB8EBA6;">Coincidir en todo es imposible sin el mismo hardware</mark>; el objetivo realista es no destacar: anunciar HT y VHT, el mismo país, la misma potencia y el mismo intervalo de beacon.

```config
ieee80211n=1
ieee80211ac=1
wmm_enabled=1
country_code=ES
ieee80211d=1
beacon_int=100
```

# Capa 2 · El cliente

El EDR del endpoint ve cosas que la radio no:

| Señal | Registro |
| ----- | -------- |
| Cambio de gateway y de DNS | Telemetría de red del agente |
| Conexión a un SSID conocido con un BSSID nuevo | Eventos de WLAN AutoConfig en Windows |
| Fallo de validación de certificado RADIUS | Eventos de EAP del suplicante y del cliente WLAN |
| Instalación de una CA en el almacén | **Alerta de severidad alta** en cualquier EDR |
| Tráfico LLMNR/NBT-NS respondido por un host nuevo | Firmas de `Responder` |

La tercera es la que convierte un evil twin Enterprise fallido en un incidente declarado: <mark style="background: #FFB86CA6;">cuando el cliente **sí** valida el certificado, no sólo no entrega credenciales, sino que deja un registro explícito de que alguien intentó suplantar el RADIUS</mark>. Es la razón por la que un intento contra un parque bien configurado es más ruidoso que contra uno mal configurado.

# Capa 3 · El servidor

Lo que no se puede tocar:

| Señal | Dónde queda |
| ----- | ----------- |
| Autenticación NTLM a un host no inventariado | Event ID 4624 / 4776 en el DC |
| Intento 802.1X con identidad válida y host desconocido | Registro del RADIUS |
| Sesión de IdP desde una IP y ASN nuevos | Entra ID, Okta |
| Token emitido y usado desde ubicaciones incompatibles | *Impossible travel* |

<mark style="background: #8000E1A6;">Estos registros se escriben en infraestructura del cliente, a la que el atacante no tiene acceso</mark>. No hay evasión posible: sólo hay la decisión de si el ruido es aceptable dentro del alcance acordado. En un red team con objetivo de sigilo, capturar un hash NTLM puede ser precisamente lo que active la respuesta.

# Qué evasiones son inútiles

| "Evasión" | Por qué no funciona |
| --------- | ------------------- |
| Rotar la MAC del AP | <mark style="background: #FF5582A6;">Cambia el BSSID, que es justo lo que no debe cambiar</mark> para suplantar; y multiplica los BSSID desconocidos |
| Bajar la potencia | Si no ganas al AP real, el cliente no va |
| Usar un SSID ligeramente distinto | El cliente con perfil guardado no se asocia solo |
| Emitir sólo unos minutos | Un WIDS detecta en segundos, no en horas |
| Esconderse en un canal libre | El cliente escanea todos los canales |

La primera merece desarrollo porque es el error conceptual más repetido: aleatorizar la MAC es una buena práctica para el **cliente** que escanea, y es contraproducente para el **AP** que suplanta. Son papeles opuestos.

Lo que sí reduce la huella, en orden de rendimiento:

1. **No usar deauth.** Es la señal más fuerte y la más barata de detectar → [[02 - Forzar el handshake sin romper la red]].
2. **ACL de lista blanca**, con `mana_macacl=1` si hay MANA → [[03 - Karma, MANA y las respuestas dirigidas]].
3. **Clonar el certificado RADIUS** en sujeto y emisor, para que un usuario que mire no vea nada raro.
4. **No redirigir todo el DNS**: envenenar lo justo deja la red funcionando → [[05 - La infraestructura del AP hostil]].
5. **Limitar la ventana temporal** y no dejar el AP encendido entre pruebas.

# Las siete recomendaciones del informe

| Recomendación | Qué cierra |
| ------------- | ---------- |
| **PMF obligatorio** (`MFPR=1`) en todos los SSID | La deauth, y con ella casi todo el repertorio |
| **Passkeys / FIDO2** en vez de MFA por código | El proxy inverso → [[08 - evilginx y el robo de sesión con MFA]] |
| `ca_cert` + `domain_suffix_match` en el suplicante | El evil twin Enterprise |
| **Desactivar LLMNR y NBT-NS**; firma SMB obligatoria | La cosecha de NTLM → [[07 - Portales hostiles y entrega de carga]] |
| **WIPS con varios sensores** y contención de rogues | El clonado de BSSID |
| **No ocultar el SSID** | La fuga de la PNL → [[01 - La lista de redes preferidas como superficie]] |
| **Acceso condicional por dispositivo conforme** | El uso de una sesión robada |

Las siete, convertidas en procedimiento, están en [[12 - Playbook del evil twin]].

<mark style="background: #FFB8EBA6;">La sexta sorprende siempre al cliente</mark>, porque va en contra de lo que su proveedor le vendió. Ocultar el SSID no impide nada —cualquier escáner lo recupera de la primera reasociación— y obliga a todos los clientes a anunciarlo a gritos allá donde vayan.

> [!info]+ Fuentes de esta nota
> Alertas `DEAUTHFLOOD`, `BCASTDISCON`, `KARMAOUI` y `APSPOOF`, del catálogo de Kismet recogido en [[02 - Alertas y uso como WIDS]]. Parámetros `ieee80211n/ac`, `country_code`, `ieee80211d` y `beacon_int`, del `hostapd.conf` de hostap 2.12. Event ID 4624 y 4776, de la referencia de auditoría de seguridad de Windows de Microsoft. `ca_cert` y `domain_suffix_match`, de `wpa_supplicant.conf` de hostap. Filtros `wlan.fc.type_subtype==8` y `wlan.tag.number`, verificados en la Display Filter Reference de Wireshark.

Y una aclaración que se repite en los informes: **la protección de beacons no detecta un evil twin**. Firma los beacons de un AP concreto con su BIGTK, lo que impide modificarlos, pero no dice nada sobre un BSSID nuevo que emite los suyos propios con su propia clave → [[04 - Los límites reales de PMF]].
