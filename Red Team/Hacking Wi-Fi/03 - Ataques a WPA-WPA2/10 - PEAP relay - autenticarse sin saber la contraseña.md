---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Reenviar la autenticación interna de una víctima al RADIUS legítimo para entrar en la red sin crackear nada, y por qué el crypto-binding desactivado lo hace posible"
Fecha de actualización: 2026-12-16
Nota previa: "[[09 - EAP downgrade - enumerar y forzar el método]]"
Nota siguiente: "[[11 - EAP-TLS - robar y abusar certificados de cliente]]"
Area: "[[WPA2.base|WPA2]]"
---

El evil twin clásico captura un reto MSCHAPv2 y lo craquea offline: días de GPU y ninguna garantía. <mark style="background: #ADCCFFA6;">El relay de PEAP salta ese paso por completo — reenvía la autenticación de la víctima al RADIUS legítimo en tiempo real y entra en la red con el "sí" que el servidor devuelve</mark>. Es, en Wi-Fi, exactamente lo que Responder y `ntlmrelayx` son en SMB: no se rompe la credencial, se usa.

# Por qué funciona: el PMK no depende de la credencial

La propiedad que lo permite está en el diseño de los métodos EAP tunelizados, y Michael Kruger (SensePost) la resume en una frase: *"the step connecting to the access point and the step authenticating via the RADIUS server are disconnected"*.

```mermaid
graph LR
    subgraph "Túnel externo (TLS)"
        A["Atacante ↔ AP real<br/>claves de sesión TLS"]
    end
    subgraph "Túnel interno (MSCHAPv2)"
        B["Víctima ↔ RADIUS real<br/>reto y respuesta"]
    end
    A -->|"PMK = f(claves TLS externas)"| C["Acceso a la red"]
    B -->|"Access-Accept"| C
    style C fill:#f88,color:#fff
```

Lo decisivo: <mark style="background: #8000E1A6;">*"nothing in the MSCHAPv2 authentication attempt passed to the RADIUS server is used to calculate the encryption keys to talk to the access point"*</mark>. Con el *crypto-binding* desactivado, el PMK se deriva de las claves del **túnel externo**, que el atacante negoció él mismo con el AP legítimo. El intercambio interno sólo tiene que provocar un `Access-Accept`; una vez conseguido, el atacante *"tiene todo lo que necesita para hablar con el AP sin necesitar ningún secreto salvo lo que él y el AP se han intercambiado en el túnel externo"*.

Por eso el relay entrega **acceso a la red**, no la contraseña. La contraseña se obtiene igualmente como subproducto —el reto MSCHAPv2 queda capturado y se puede crackear después— pero ya no hace falta para entrar.

# La cadena: dos procesos y un directorio compartido

`wpa_sycophant` no calcula nada de la autenticación interna: *"does not do any inner authentication calculations itself and instead relies on a victim device, relayed via mana"*. El reparto es:

| Pieza | Papel |
| ----- | ----- |
| **`hostapd-mana`** con `enable_sycophant` | AP falso. Atiende a la víctima, hace el túnel externo con ella y **escribe el intercambio interno a fichero**, esperando la respuesta en otro fichero |
| **`wpa_sycophant`** | Suplicante contra el AP legítimo. Negocia su propio túnel externo y **lee del directorio** lo que mana ha escrito, pasándolo *"verbatim"* al AP real |
| **El directorio (`sycophant_dir`)** | El canal entre ambos. Al ser ficheros, los dos procesos pueden correr **en máquinas distintas**, incluso a través de Internet |

```mermaid
sequenceDiagram
    participant V as Víctima
    participant M as hostapd-mana<br/>(AP falso)
    participant F as /tmp/ (ficheros)
    participant S as wpa_sycophant
    participant A as AP + RADIUS reales

    V->>M: Probe + asociación (mismo SSID)
    V->>M: Túnel TLS externo (cert del atacante)
    S->>A: Asociación + túnel TLS externo propio
    V->>M: EAP-Response interno (MSCHAPv2)
    M->>F: escribe el reto/respuesta
    F->>S: lee
    S->>A: reenvía verbatim el interno
    A->>S: Access-Accept
    Note over S,A: PMK derivado del túnel externo<br/>de sycophant → acceso concedido
```

# Montaje

```shell-session
$ make -C wpa_supplicant
$ sudo ./wpa_sycophant.sh -c wpa_sycophant_example.conf -i wlp0s20f0u6
```

La configuración del suplicante relay, con los campos de identidad **vacíos a propósito** —los rellena la víctima—:

```text
network={
    ssid="CORP-ENT"
    scan_ssid=1
    key_mgmt=WPA-EAP
    identity=""
    anonymous_identity=""
    password=""
    eap=PEAP
    phase1="crypto_binding=0 peapver=0"
    phase2="auth=MSCHAPV2"
    bssid_blacklist=00:14:22:01:23:45
}
```

> [!danger]+ Los dos parámetros que deciden si el ataque funciona
> **`crypto_binding=0`** — el comentario del propio README lo explica: *"This attempts to force the client not use cryptobinding"*. Si el crypto-binding se negocia, el relay falla, porque entonces el material del túnel interno sí entra en el cálculo del PMK.
>
> **`bssid_blacklist`** con el BSSID del AP falso propio. El aviso del README es literal: *"Dont Relay to yourself"*. Sin esa línea, `wpa_sycophant` puede elegir como "AP legítimo" el AP falso que acaba de levantar el propio operador, y el ataque entra en bucle sin que nada indique por qué.

Para el relay remoto, `hostapd-mana` se arranca en modo **sólo RADIUS**, sin radio:

```text
eap_server=1
driver=wired
radius_server_auth_port=1812
enable_sycophant=1
sycophant_dir=/tmp/
```

Según el README, ese servidor RADIUS se puede usar *"con cualquier AP que soporte autenticación RADIUS"*. <mark style="background: #FFB86CA6;">Eso convierte el ataque en algo que no requiere estar cerca de la víctima</mark>: el AP falso puede estar en un dropbox dentro del edificio y el suplicante relay en un VPS, con el directorio sincronizado entre ambos.

# Qué se consigue y qué no

| | Estado |
| - | - |
| **Acceso a la red corporativa** | Sí, sin crackear nada. El blog lo plantea como poder *"bettercap away without needing to crack their passwords first"* |
| **Person-in-the-middle sobre clientes corporativos** | Sí, una vez dentro del segmento |
| **Contraseña en claro** | No. Se obtiene el reto MSCHAPv2, crackeable offline aparte |
| **Confirmación de que la credencial es válida** | Sí: el `Access-Accept` *"demuestra que el servidor contra el que te autenticaste también conoce tu contraseña"* |
| **Métodos soportados por la herramienta** | *"Basic PEAP using MSCHAPv2"*, según su propia sección de soporte. TTLS, GTC y EAP-TLS no están cubiertos |
| **Relay de MSCHAPv2 a NTLMv1** | El blog dice explícitamente que **no** se puede: *"It turns out you can't do the latter"* |

La última fila importa porque es la pregunta que todo el mundo hace al entender el ataque: si MSCHAPv2 es NTLM por debajo, ¿se puede relayar al dominio? La respuesta del autor es que no, y conviene no prometerlo en un informe.

> [!warning]+ Qué le falta a la herramienta en 2026
> `wpa_sycophant` tiene una sola versión etiquetada, **v1.0 de marzo de 2019**, aunque el repositorio recibió movimiento en octubre de 2026 (verificado contra la API de GitHub el 2026-12-16). Su base es un `wpa_supplicant` antiguo y su soporte se limita a PEAP-MSCHAPv2.
>
> Eso significa que **TEAP, EAP-FAST y los despliegues con EAP-TLS quedan fuera**, y que el AP falso hay que montarlo con `hostapd-mana` (release **2.12**, agosto de 2026), no con el `hostapd` de los repositorios. Es un ataque que sigue siendo plenamente válido conceptualmente y cuya herramienta de referencia está congelada: hay que verificar el comportamiento en laboratorio antes de confiar en él en un engagement.

# Las dos defensas, y por qué ninguna está activa

| Defensa | Qué hace | Estado real |
| ------- | -------- | ----------- |
| **Crypto-binding** | *"Crea una conexión entre los dos túneles"*: obliga a que información secreta de la autenticación interna entre en el cálculo del PMK junto con las claves del túnel externo | <mark style="background: #FF5582A6;">*"is not enabled by default on many devices we checked, including Windows, Android and iOS"*</mark> |
| **Validación del certificado de hoja** | *"Si todo cliente valida correctamente el certificado de hoja presentado por el AP durante el TLS externo, este y otros ataques de PitM en túnel quedan prevenidos"* | *"Demasiadas redes siguen haciéndolo mal"* |

La segunda es la de siempre —`ca_cert` + `domain_suffix_match`, ver [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]]— y es la que de verdad cierra el problema. La primera es interesante porque es una defensa **específica de este ataque** que existe desde hace dos décadas y que casi nadie activa: en Windows se llama "Habilitar enlace criptográfico rápido" dentro de las propiedades de PEAP, y en `wpa_supplicant` es `crypto_binding=2` (requerido) en `phase1`.

> [!info]+ Fuentes de esta nota
> Mecánica del relay, la cita sobre los pasos desconectados, la derivación del PMK desde el túnel externo, lo que se obtiene y las defensas: Michael Kruger, [*PEAP relay attacks with wpa_sycophant*](https://sensepost.com/blog/2019/peap-relay-attacks-with-wpa_sycophant/), SensePost, 2019-06-25 (herramienta presentada en DEF CON 26). Comandos, fichero de configuración de ejemplo, el aviso de `bssid_blacklist`, el modo de relay remoto y el alcance "Basic PEAP using MSCHAPv2": [README de sensepost/wpa_sycophant](https://github.com/sensepost/wpa_sycophant). La idea fue teorizada en un trabajo de Nokia de 2002 ([eprint 2002/163](https://eprint.iacr.org/2002/163.pdf)), citado por el propio blog. Estado de los repositorios verificado contra la API de GitHub el 2026-12-16.
