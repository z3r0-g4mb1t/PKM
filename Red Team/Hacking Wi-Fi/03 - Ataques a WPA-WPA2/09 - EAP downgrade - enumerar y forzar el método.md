---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Cómo el Legacy Nak revela las capacidades de cada suplicante y cómo el fichero eap_user de hostapd ordena los métodos para que el cliente entregue la contraseña en claro"
Fecha de actualización: 2026-12-16
Nota previa: "[[08 - Password spraying contra 802.1X]]"
Nota siguiente: "[[10 - PEAP relay - autenticarse sin saber la contraseña]]"
Area: "[[WPA2.base|WPA2]]"
---

El *downgrade* de EAP explota una propiedad del protocolo que parece una cortesía y es un agujero: <mark style="background: #ADCCFFA6;">cuando el servidor ofrece un método que el cliente no soporta, el cliente no se desconecta — responde con un **Legacy Nak** diciendo cuál prefiere</mark>. El servidor propone, el cliente dispone, y un servidor hostil puede proponer indefinidamente hasta dar con el método más débil que ese cliente acepte.

# El mecanismo, mensaje a mensaje

```mermaid
sequenceDiagram
    participant C as Suplicante
    participant S as RADIUS hostil
    S->>C: EAP-Request · Type 13 (EAP-TLS)
    C->>S: EAP-Response · Type 3 (Legacy Nak)<br/>desired_type = 25
    Note over C,S: El cliente acaba de declarar<br/>"no tengo certificado, hablo PEAP"
    S->>C: EAP-Request · Type 25 (PEAP)
    C->>S: ClientHello
    Note over C,S: Túnel TLS establecido<br/>(el cliente no valida el certificado)
    S->>C: EAP-Request · Type 6 (GTC) dentro del túnel
    C->>S: EAP-Response · contraseña EN CLARO
```

El `Legacy Nak` es el tipo `3` del registro de IANA, y el método que el cliente pide a cambio viaja en el campo que Wireshark nombra **`eap.desired_type`**. Esa pareja de campos es, a la vez, el vector de ataque y la herramienta de enumeración.

# Fase 1: enumerar las capacidades del suplicante

Antes de forzar nada conviene saber **qué** acepta cada dispositivo. El procedimiento es ofrecer métodos de uno en uno y registrar los Nak, lo que produce un perfil de capacidades por MAC de cliente:

```shell-session
# Sobre una captura de autenticaciones legítimas, sin atacar: qué pide cada cliente
$ tshark -r ent.pcapng -Y 'eap.type == 3' \
    -T fields -e wlan.sa -e eap.desired_type | sort -u
```

| Lo observado | Lo que dice del dispositivo |
| ------------ | --------------------------- |
| Nak pidiendo `25` (PEAP) | Windows/Android con credencial de usuario. **Objetivo preferente** |
| Nak pidiendo `21` (TTLS) | Linux, macOS o un suplicante gestionado. Suele aceptar PAP dentro |
| Nak pidiendo `13` (EAP-TLS) | **Tiene certificado de cliente**. No hay contraseña que robar aquí |
| Nak pidiendo `43`/`55` (FAST/TEAP) | Entorno Cisco ISE. El vector es el aprovisionamiento del PAC |
| **Ningún Nak** | El cliente acepta el primer método ofrecido: el perfil no fija método → <mark style="background: #FF5582A6;">vulnerable a downgrade completo</mark> |

El último caso es el hallazgo. Un perfil 802.1X que fija `eap=PEAP` y `phase2="auth=MSCHAPV2"` responde con Nak a cualquier otra cosa y aborta; uno sin método fijado acepta lo que le propongan.

> [!important]+ Enumerar es un ataque activo, aunque no robe nada
> Para provocar Nak hay que levantar un RADIUS hostil y que el cliente se asocie a él. Eso ya es un evil twin: genera alertas de `APSPOOF` en el WIDS y deja al cliente sin red durante el intercambio. La enumeración **pasiva** —leer los Nak de autenticaciones legítimas, como en el comando de arriba— no cuesta nada y suele bastar para perfilar la flota. Hacer la activa sin haber intentado antes la pasiva es gastar ruido gratis.

# Fase 2: ordenar los métodos de más débil a más fuerte

El servidor EAP integrado de `hostapd` decide qué ofrecer según el fichero `eap_user`. Su propia documentación es explícita: *"Multiple methods can be configured to make the authenticator try them one by one until the peer accepts one. The method names are separated with a comma"*.

```text
# Fase 1: qué métodos se ofrecen fuera del túnel.
# El '*' hace de comodín; según la documentación, "la primera entrada que
# coincide es la seleccionada, así que '*' debe ser la última entrada de fase 1".
*       PEAP,TTLS,TLS,MD5,GTC

# Fase 2: dentro del túnel, ordenados de más débil a más fuerte.
# El flag [2] marca la entrada como de fase 2 tunelizada.
"t"     TTLS-PAP,GTC,TTLS-CHAP,TTLS-MSCHAP,TTLS-MSCHAPV2,MD5   "password"   [2]
```

El orden **no es decorativo**: el autenticador prueba de izquierda a derecha y se queda con el primero que el cliente no rechace. Poniendo `TTLS-PAP` y `GTC` delante, un cliente permisivo entrega la contraseña en claro antes de llegar a MSCHAPv2.

Las piezas del formato que hay que conocer, todas tomadas de la documentación del propio fichero:

| Elemento | Qué hace |
| -------- | -------- |
| `[2]` | Marca la entrada como de **fase 2** (dentro del túnel PEAP/TTLS). Sin él, el método se ofrece fuera |
| `*` | Comodín de identidad. Imprescindible porque no se conocen los usuarios de antemano |
| `"prefijo"*` | Coincide con un prefijo. Útil con identidades de tipo `host/...` |
| `[ver=0]` / `[ver=1]` | Fuerza la versión de PEAP. Sin el flag, se anuncia la más alta soportada |
| `TTLS-PAP`, `TTLS-CHAP` | Métodos **no-EAP** dentro de TTLS. <mark style="background: #FFB86CA6;">PAP y CHAP exigen contraseña en claro en el servidor, lo que significa que el cliente la envía en claro</mark> |
| `TTLS-MSCHAP`, `TTLS-MSCHAPV2` | También no-EAP, pero aceptan hash NT en vez de contraseña |
| `radius_accept_attr=` | Atributos RADIUS arbitrarios en el `Access-Accept` — permite asignar VLAN al cliente engañado |

# Qué entrega cada método

| Método aceptado | Material obtenido | Qué se hace con él |
| --------------- | ----------------- | ------------------ |
| **GTC** | Contraseña **en claro**, o un OTP | Uso directo. Si es OTP, vale segundos |
| **TTLS-PAP** | Contraseña **en claro** | Uso directo |
| **TTLS-CHAP** | Reto/respuesta MD5 | Crackeo offline |
| **PEAP-MSCHAPv2** | Reto de 8 bytes + respuesta de 24 | `hashcat -m 5500`, o `crack.sh` con éxito garantizado por barrido DES |
| **EAP-MD5** | Reto/respuesta MD5 sin túnel | `eapmd5pass` → [[12 - EAP-MD5 y los métodos heredados]] |
| **EAP-TLS** | Nada | Cambiar de plano → [[11 - EAP-TLS - robar y abusar certificados de cliente]] |

> [!success]+ Leer el resultado: dos hallazgos, no uno
> Una cosecha como esta contiene **dos** fallos de configuración distintos, y el informe debe separarlos porque se arreglan en sitios distintos:
>
> ```text
> EAP Identity Phase 0: CORP\jdorian
> EAP GTC            : CORP\jdorian:Verano2026!
> ```
>
> 1. **El cliente aceptó un servidor RADIUS desconocido** → falta `ca_cert` y/o `domain_suffix_match`. Es el fallo grave y afecta a toda la flota.
> 2. **El cliente aceptó negociar GTC** → falta fijar el método EAP en el perfil. Convierte un reto crackeable en una contraseña en claro.
>
> El primero se arregla con la CA correcta; el segundo, fijando `eap=` y `phase2=` en la GPO o el perfil de MDM. Reportar sólo "robamos credenciales" pierde la mitad de la recomendación.

# Con herramienta en vez de a mano

`EAPHammer` empaqueta todo lo anterior y expone la decisión en una sola opción. El desarrollo operativo está en [[08 - WPA2-Enterprise, evil twin y robo de credenciales]]; lo que interesa aquí es qué hace cada valor:

| `--negotiate` | Qué ordena en el `eap_user` |
| ------------- | --------------------------- |
| `weakest` | GTC y PAP primero → contraseña en claro si el cliente cede |
| `balanced` | PEAP-MSCHAPv2 → reto crackeable, pero **mucho más creíble** para el cliente |
| `gtc-downgrade` | Downgrade específico a GTC manteniendo PEAP fuera |

<mark style="background: #8000E1A6;">`balanced` existe por una razón operativa</mark>: forzar GTC hace que algunos suplicantes muestren un cuadro de diálogo distinto al habitual ("introduzca el token"), y un usuario atento lo nota. PEAP-MSCHAPv2 reproduce exactamente el flujo normal y el usuario no ve nada raro. En un red team largo, un reto crackeable obtenido sin levantar sospechas vale más que una contraseña en claro que dispara un ticket de soporte.

> [!warning]+ `EAPHammer` lleva sin release desde septiembre de 2024
> La última versión etiquetada es **v1.14.1** (2024-09-22) y el repositorio no registra actividad posterior, verificado contra la API de GitHub el 2026-12-16. Sigue funcionando, pero su `hostapd` embebido es antiguo: no habla SAE, OWE ni 6 GHz. Para un AP falso WPA3 hay que ir a `hostapd` de serie (2.11+) o a `hostapd-mana`, que sí tiene release reciente (**2.12**, 2026-08-16).

# La defensa, en el sitio correcto

| Medida | Dónde se aplica | Qué corta |
| ------ | --------------- | --------- |
| Fijar `eap=PEAP` y `phase2="auth=MSCHAPV2"` | Perfil del suplicante (GPO, Intune, `wpa_supplicant.conf`) | El downgrade entero |
| `ca_cert` + `domain_suffix_match` | Lo mismo | El evil twin, que es el requisito previo |
| Deshabilitar GTC, PAP y MD5 en el **RADIUS real** | NPS / FreeRADIUS / ISE | Nada del ataque: el RADIUS real no participa |
| WPA3-Enterprise 192 bits (AKM `00-0F-AC:12`) | AP + RADIUS | Restringe los métodos a los basados en certificado |

La tercera fila es la trampa habitual. Endurecer el RADIUS corporativo **no mitiga este ataque**, porque durante el downgrade el cliente habla con el RADIUS del atacante. La única defensa está en el cliente.

> [!info]+ Fuentes de esta nota
> Formato del `eap_user`, semántica del flag `[2]`, el comodín `*`, los métodos no-EAP `TTLS-*` y la frase sobre el orden de métodos: fichero de ejemplo [`hostapd/hostapd.eap_user`](https://w1.fi/cgit/hostap/tree/hostapd/hostapd.eap_user) de hostap. Tipo `3` (Legacy Nak) y los números de método: [IANA EAP Method Types](https://www.iana.org/assignments/eap-numbers/). Campo `eap.desired_type`: [Display Filter Reference · EAP](https://www.wireshark.org/docs/dfref/e/eap.html). Estado de `EAPHammer` y `hostapd-mana` verificado contra la API de GitHub el 2026-12-16.
