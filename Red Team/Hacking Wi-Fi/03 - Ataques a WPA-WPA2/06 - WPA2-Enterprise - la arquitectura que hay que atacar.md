---
tags:
  - Wi-Fi/Enterprise
  - Wi-Fi/WPA
Descripción: "Las tres piezas de 802.1X, cómo el MSK del RADIUS acaba siendo el PMK del Wi-Fi y en qué punto exacto de la cadena de confianza se decide si la red es atacable"
Fecha de actualización: 2026-12-16
Nota previa: "[[05 - TKIP y los ataques que sobrevivieron a WEP]]"
Nota siguiente: "[[07 - Reconocimiento de una red WPA2-Enterprise]]"
Area: "[[WPA2.base|WPA2]]"
---

Contra WPA2-PSK se ataca una contraseña. Contra WPA2-Enterprise se ataca una **cadena de confianza**, y para romperla hay que saber exactamente dónde está cada eslabón. <mark style="background: #ADCCFFA6;">El AP no valida nada: es un reenviador ciego entre dos extremos que no se ven</mark>, y toda la seguridad del esquema vive en una decisión que toma el dispositivo del usuario.

# Las tres piezas y el reenvío

```mermaid
sequenceDiagram
    participant S as Suplicante<br/>(portátil)
    participant A as Autenticador<br/>(AP / controlador)
    participant R as Servidor de autenticación<br/>(RADIUS)

    S->>A: Asociación 802.11 (Open System)
    Note over A: Puerto controlado CERRADO<br/>solo pasa EAPOL
    S->>A: EAPOL-Start
    A->>S: EAP-Request/Identity
    S->>A: EAP-Response/Identity = identidad EXTERNA
    A->>R: RADIUS Access-Request (EAP-Message)
    R->>A: Access-Challenge → túnel TLS
    A->>S: EAP-Request (TLS)
    Note over S,R: Handshake TLS: el suplicante decide<br/>si acepta el certificado del servidor
    S->>R: Identidad INTERNA + credencial (dentro del túnel)
    R->>A: Access-Accept + MS-MPPE-Recv-Key / Send-Key
    A->>S: EAP-Success
    Note over A: MSK = Recv-Key || Send-Key<br/>PMK = primeros 256 bits del MSK
    A->>S: 4-way handshake con ese PMK
```

Lo que importa de ese diagrama:

- **El suplicante y el RADIUS hablan EAP de extremo a extremo.** El AP traduce el transporte (EAPOL por radio ↔ RADIUS por cable) pero no entiende el contenido del túnel. No puede validar la credencial ni detectar que el túnel va a otro sitio.
- **El puerto controlado**. Hasta el `EAP-Success`, el AP sólo deja pasar tramas EAPOL; nada de IP, DHCP ni datos. Es la razón por la que una asociación fallida contra Enterprise no da ni dirección IP.
- **La clave del Wi-Fi sale del RADIUS.** El `Access-Accept` incluye los atributos `MS-MPPE-Recv-Key` y `MS-MPPE-Send-Key` (RFC 2548, transportados según RFC 3579), y el AP los concatena para reconstruir el **MSK**. En `ieee802_1x_get_keys()` de hostap se ve literal: `aaaEapKeyData = recv || send`, y de ahí se toman `PMK_LEN` bytes. <mark style="background: #8000E1A6;">El PMK de una red Enterprise son los primeros 256 bits del MSK que el RADIUS acaba de enviar por cable</mark>.

> [!important]+ Dos consecuencias ofensivas de que el PMK venga del RADIUS
> 1. **No hay nada que crackear offline.** El PMK es material aleatorio derivado de la sesión TLS, no de una contraseña. Capturar el 4-way handshake de una red Enterprise es inútil para recuperar credenciales: el 22000 que salga de ahí no tiene preimagen.
> 2. **El secreto compartido RADIUS es un objetivo lateral de alto valor.** Quien lo conozca y vea el tráfico RADIUS puede descifrar los atributos MPPE y obtener el MSK de cada sesión. Es un hallazgo de pentest interno, no de radio, pero conviene recordarlo al llegar al cableado: un `Access-Accept` capturado con el secreto conocido entrega la clave de sesión Wi-Fi de ese usuario.

# Identidad externa e identidad interna

El `EAP-Response/Identity` viaja **fuera del túnel**, en claro. Los métodos tunelizados permiten poner ahí un valor cualquiera y reservar la identidad real para el interior:

| | Identidad externa (en claro) | Identidad interna (en el túnel) |
| - | - | - |
| **Bien configurado** | `anonymous@empresa.com` | `EMPRESA\jdorian` |
| **Por defecto en muchos suplicantes** | `EMPRESA\jdorian` | `EMPRESA\jdorian` |

<mark style="background: #FF5582A6;">La ausencia de identidad externa anónima es un hallazgo en sí misma</mark>, y no requiere atacar nada: permite enumerar cuentas de dominio desde el aparcamiento, de forma pasiva, y alimentar phishing dirigido y *password spraying*. En `wpa_supplicant` se configura con `anonymous_identity`; en Windows es la casilla "Usar privacidad de identidad" del perfil 802.1X; en Intune y en GPO es un campo del perfil Wi-Fi.

# Dónde vive de verdad la confianza

El punto de ruptura está en el suplicante, en tres ajustes que se despliegan juntos:

| Ajuste | `wpa_supplicant` | Windows / Intune | Qué pasa si falta |
| ------ | ---------------- | ---------------- | ----------------- |
| **Qué CA debe firmar** | `ca_cert="/etc/ssl/corp-ca.pem"` | "Validar el certificado del servidor" + CA raíz marcada | Cualquier certificado sirve → evil twin trivial |
| **Qué nombre debe tener** | `domain_suffix_match="radius.corp.local"` | "Conectarse a estos servidores" | Un certificado **válido de cualquier CA pública** engaña al cliente |
| **Qué métodos se aceptan** | `phase2="auth=MSCHAPV2"` | Método de autenticación fijado en el perfil | El cliente negocia GTC o PAP → contraseña en claro |

El segundo es el que más se olvida y el que más confusión genera. Validar la CA **no basta**: si el almacén de confianza del cliente incluye las CA públicas (y en Windows las incluye por defecto), un atacante con un certificado legítimo de Let's Encrypt para un dominio propio pasa la validación de CA sin problema. Sólo `domain_suffix_match` ata el certificado a un nombre concreto.

> [!warning]+ La configuración que HTB enseña es la vulnerable
> El `wpa_supplicant.conf` del módulo 222 de HTB para conectarse a una red Enterprise **no fija `eap`, ni `ca_cert`, ni `domain_suffix_match`**. Funciona, y por eso pasa desapercibido: es exactamente el perfil que entrega la credencial al primer AP falso que aparezca. Un perfil correcto para PEAP-MSCHAPv2:
>
> ```text
> network={
>     ssid="CORP-ENT"
>     key_mgmt=WPA-EAP
>     eap=PEAP
>     anonymous_identity="anonymous@corp.local"
>     identity="CORP\\jdorian"
>     password="..."
>     ca_cert="/etc/ssl/certs/corp-root-ca.pem"
>     domain_suffix_match="radius.corp.local"
>     phase1="peaplabel=0 peapver=0"
>     phase2="auth=MSCHAPV2"
>     ieee80211w=1
> }
> ```

# Lo que cambia con RADIUS en la nube

En 2026 una parte creciente del parque no tiene un NPS en un rack: usa Entra ID con autenticación por certificado, JumpCloud RADIUS-as-a-Service, Cloudpath/RADIUSaaS o el RADIUS integrado de Meraki y Mist. Qué cambia y qué no:

| | Cambia | No cambia |
| - | - | - |
| **Bloqueo de cuentas** | Lo aplica el IdP, con sus propias políticas y su *smart lockout*. El spraying se detecta antes y se bloquea distinto | Que haya bloqueo sigue siendo lo que hace inviable el ataque online |
| **Telemetría** | Los intentos aparecen en los registros de inicio de sesión del IdP, correlacionables con geolocalización e identidad | El AP falso sigue sin generar **ningún** registro: el RADIUS no ve nada |
| **Método EAP** | Muchos despliegues cloud van directos a **EAP-TLS** con certificados de dispositivo emitidos por MDM | Si queda PEAP para el BYOD, el agujero sigue ahí para esa SSID |
| **Confianza del cliente** | La CA raíz se despliega por MDM, lo que suele mejorar la configuración | <mark style="background: #FFB8EBA6;">`domain_suffix_match` se sigue omitiendo con la misma frecuencia</mark> |

El punto que no cambia es el único que importa: **el AP falso no toca el RADIUS**. Da igual dónde viva el servidor de autenticación; durante un evil twin el usuario se autentica contra el atacante y en el lado del IdP no aparece nada. La detección tiene que venir del WIDS o del cliente, nunca de los registros de autenticación.

# El orden de ataque que se deriva de la arquitectura

1. **Reconocer** qué método EAP se negocia y si la identidad viaja en claro → [[07 - Reconocimiento de una red WPA2-Enterprise]].
2. **Probar la validación de certificado** con un AP falso: si el cliente conecta, el resto es mecánica.
3. **Forzar el método más débil** que el suplicante acepte → [[09 - EAP downgrade - enumerar y forzar el método]].
4. **Si el método resiste**, relayar en vez de crackear → [[10 - PEAP relay - autenticarse sin saber la contraseña]].
5. **Si es EAP-TLS**, cambiar de plano: el objetivo pasa a ser el almacén de certificados del host → [[11 - EAP-TLS - robar y abusar certificados de cliente]].

> [!info]+ Fuentes de esta nota
> Reconstrucción del MSK a partir de `MS-MPPE-Recv-Key`/`Send-Key` y derivación del PMK: `ieee802_1x_get_keys()` y `ieee802_1x_receive_auth()` de `src/ap/ieee802_1x.c` de hostap. Atributos MPPE: [RFC 2548](https://www.rfc-editor.org/rfc/rfc2548) §2.4.2-2.4.3 y su transporte sobre EAP en [RFC 3579](https://www.rfc-editor.org/rfc/rfc3579) §4.1. Máquina de estados del puerto controlado: IEEE Std 802.1X-2020 §12. Opciones del suplicante: `wpa_supplicant.conf` de referencia en el repositorio de hostap. Errata del perfil de HTB: ver `notas-cwpe.md`.
