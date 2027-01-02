---
tags:
  - Wi-Fi/WPA
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de WPA2 - leer el RSN IE antes de transmitir, conseguir material sin romper la red, y el orden correcto contra Enterprise que es el inverso del que se enseña"
Fecha de actualización: 2027-01-02
Nota previa: "[[14 - Arsenal de ataque a WPA y WPA2]]"
Nota siguiente: ""
Area: "[[WPA2.base|WPA2]]"
---

Este es el procedimiento de la tecnología: qué se lee del aire, qué se decide con esa lectura y en qué orden se ejecuta. El [[00 - El engagement Wi-Fi corporativo|playbook del engagement corporativo]] gobierna el encargo entero —alcance, parque, cadena al dominio—; aquí se resuelve un BSSID concreto que anuncia WPA2.

> [!important]+ Las tres reglas
> **1 · El RSN IE es el árbol de decisión, y se lee antes de transmitir un solo bit.** AKM, cifrado y los dos bits de PMF salen de beacons que el AP emite solo. <mark style="background: #FF5582A6;">Cualquier transmisión anterior a esa lectura es ruido gastado a ciegas</mark>, y la mitad de las veces contra un AP donde la técnica elegida no podía funcionar.
>
> **2 · La deauth dejó de ser el paso 1.** PMF es obligatorio para certificar Wi-Fi 6 desde 2020 y Wi-Fi 7 añade protección de beacons. En un parque renovado en los últimos cinco años la desautenticación es la excepción, no el procedimiento: el camino por defecto es PMKID y espera.
>
> **3 · Contra Enterprise, se prueba la validación de certificado antes que el spraying.** El orden que enseñan los temarios es el inverso del correcto: si el suplicante no valida, el AP falso entrega la credencial **sin generar un solo registro en el RADIUS**; el spraying produce cientos de `Access-Reject` y puede bloquear cuatrocientas cuentas de dominio.

```mermaid
flowchart TD
    B["Beacon / Probe Response<br/>RSN IE, elemento 48"] --> AKM{AKM}
    AKM -->|"SAE · OWE"| W3[WPA3 · otro sub-tema]
    AKM -->|"PSK · PSK-SHA256 · FT-PSK"| P{MFPR}
    AKM -->|"802.1X"| E["Capturar autenticaciones<br/>ajenas, en pasivo"]

    P -->|"0, con clientes"| P1["Deauth DIRIGIDA, 1 trama<br/>suplantando al cliente"]
    P -->|"1, o sin clientes"| P2["PMKID · espera pasiva ·<br/>ventana de llegada"]
    P -->|"MDID presente"| P3["Caminar la frontera de celdas<br/>→ material FT · WPA*03/04"]
    P1 --> HC["hcxpcapngtool → hcxhashtool<br/>→ hashcat -m 22000"]
    P2 --> HC
    P3 --> HC
    HC --> R[Triaje y reporte]

    E --> E1{¿Qué método<br/>se negocia?}
    E1 -->|"PEAP · TTLS"| EV["¿El cliente valida<br/>el certificado?"]
    E1 -->|"TLS"| ET["Cambiar de plano:<br/>host y PKI del dominio"]
    E1 -->|"MD5 · GTC · LEAP"| EL["Credencial directa<br/>o reto crackeable"]
    EV -->|"No valida"| EA["Evil twin → downgrade<br/>→ GTC o reto MSCHAPv2"]
    EV -->|"No valida, y quieres acceso"| EB["PEAP relay:<br/>entrar sin crackear"]
    EV -->|"Valida bien"| EC["Solo queda spraying:<br/>ruidoso y acotado"]
    EA --> R
    EB --> R
    EC --> R
    ET --> R
    EL --> R
```

# Señales

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `wlan.rsn.akms.type == 2` | PSK clásico | Oráculo offline: el objetivo es material crackeable |
| `wlan.rsn.akms.type == 4` | **FT-PSK**: hay 802.11r sobre PSK | Material extra en cada transición → tipos `WPA*03`/`WPA*04` |
| `wlan.rsn.akms.type == 1` | 802.1X | No hay nada que crackear offline: el objetivo son credenciales |
| `wlan.rsn.akms.type == 12` | WPA3-Enterprise de 192 bits | Métodos EAP restringidos a certificado: **el downgrade a GTC no existe** |
| `AUTH` = `PSK SAE` a la vez | Modo transición WPA3 | El AP acepta PSK: ataca por ahí, no por SAE |
| `mfpc=1 && mfpr=0` | PMF **opcional** — el caso más común | Viable solo contra los clientes que no negociaron PMF: identifícalos en las tramas de asociación, no en el beacon |
| `mfpr=1` | PMF exigido | La deauth está muerta; el PMKID **no**, viaja en M1 (EAPOL sobre datos) |
| `wlan.rsn.pcs.type == 2` | TKIP en la lista de cifrados | Hallazgo de configuración, y DoS de Michael disponible (pactado) |
| `CIPHER` = `CCMP TKIP` | Modo mixto: lo elige **el cliente** | Repórtalo como «permite negociar TKIP», con la sesión degradada como prueba, no como «usa TKIP» |
| `PWR` = `-1` en airodump | El driver no reporta potencia | <mark style="background: #FFB8EBA6;">No es señal pésima</mark>: no saques conclusiones de cobertura de ahí |
| `MB` = `54` sin sufijo `e` | AP limitado a tasas heredadas | Sugiere TKIP: 802.11n lo prohíbe con tasas altas |
| `MDID` presente (elemento 54) | Dominio de movilidad activo | Camina escaleras, pasillos y salida de ascensor: ahí están las transiciones |
| `R0KH-ID` con un nombre interno (`wlc-planta3.corp.local`) | Infraestructura en claro antes de autenticar | Hallazgo de fuga de información por sí solo |
| `EAPOL M1` alto pero `PMKID` a cero en el resumen | El AP responde pero **no publica PMKID** | No es vulnerable a esa vía: vuelve al handshake |
| `PMKID from access point (not zeroed)` | Material aprovechable de verdad | Algunos APs emiten un PMKID de ceros que no sirve para nada |
| Bit de *message pair* `0010` en una línea `WPA*01` | La derivación **puede no ser SHA-1** | Si falla con una contraseña que sabes correcta, el problema es el AKM, no el diccionario |
| `M1M2ROGUE (not authorized)` en `--exitoneapol` | Capturaste contra **tu** AP falso | <mark style="background: #FF5582A6;">Prueba lo que el cliente cree, no lo que la red acepta</mark>: no sirve para afirmar que esa es la PSK de la red |
| hashcat aborta con error de parseo sobre un `hc22000` reciente | `hcxtools` 8.x escribió líneas FT que tu hashcat no entiende | Misma rama mayor en captura y en rig, siempre |
| `eap.code == 1` con `eap.type == 25`, luego `eap.type == 3` | El cliente **rechazó** PEAP con un Legacy Nak | Mira `eap.desired_type`: ahí está lo que sí acepta |
| Ningún Nak en toda la captura de un cliente | Acepta el **primer** método ofrecido | El perfil no fija método: vulnerable a downgrade completo |
| `eap.identity` = `CORP\jdorian` | Sin `anonymous_identity` | Enumeración de cuentas de dominio desde el aparcamiento, en pasivo. Hallazgo propio |
| `eap.identity` = una dirección MAC | **MAB** activo | Clonar la MAC de una impresora da acceso a su VLAN sin romper criptografía |
| `eap.identity` = `host/PC-12345.corp.local` | Autenticación de **máquina** | Certificado de equipo o credencial de máquina: otro plano |
| El `Issuer` del certificado del RADIUS es una CA **pública** | El almacén del cliente la incluye de serie | Un certificado legítimo tuyo pasa la validación de CA: solo `domain_suffix_match` lo ata |
| El certificado del RADIUS no trae `subjectAltName` | Muchos clientes modernos lo rechazan de serie | Y es hallazgo propio, junto con uno caducado |
| `tls.handshake.type == 11` en sentido cliente→servidor, sin cifrar | EAP-TLS sobre **TLS 1.2**: el certificado del cliente viaja en claro | Cosecha UPN, plantilla y CA sin atacar nada |
| `EAP authentication completed successfully` en el log del suplicante | Credencial válida | Aunque después falle el DHCP: el `Access-Accept` ya ocurrió |
| Evento **6273** repetido en NPS, misma MAC, muchas identidades | Tu spraying, visto desde el otro lado | Esa correlación es la firma; rotar MAC la rompe, el pico de rechazos no |

> [!danger]+ Control antes de transmitir
> - **Canal fijo con letra de banda.** `hcxdumptool -c 36b`, no `-c 36`: las letras son `a` (2,4), `b` (5), `c` (6 GHz). Pasarlo a secas falla al armar la interfaz y el error no dice por qué. `airodump-ng` usa otra convención (`-c 36 --band a`) y mezclarlas es fuente clásica de confusión.
> - **`--bpf` es el único control de alcance real.** Compílalo con `hcxdumptool --bpfc="wlan addr3 aabbccddeeff"` y revísalo con `--bpfd=3`. <mark style="background: #FF5582A6;">`--essidlist` **no** es un filtro</mark>: alimenta los ESSID que la herramienta **transmite** en sus probe responses. Confundirlas es atacar redes fuera de alcance.
> - **`hcxdumptool` transmite por defecto.** En modo ataque emite probe requests, autenticaciones y asociaciones contra todo lo que oye. Para silencio total, `--disable_disassociation`.
> - **Una trama, no una ráfaga.** `aireplay-ng -0 1` ya envía 64 al cliente y 64 al AP. Con `scapy` se manda exactamente una, suplantando al cliente con motivo `3`, que es lo que emite un portátil al cerrar la tapa.
> - **Nunca broadcast.** Muchos clientes la ignoran, tira la celda entera —impresoras, VoIP, equipamiento médico que no vuelve solo— y es la firma canónica de `DEAUTHFLOOD` en cualquier WIDS.
> - **El jamming no es una alternativa: es una infracción de espectro.** No entra en el plan ni «para probar», porque el cliente no puede autorizarlo legalmente.
> - **Antes de cualquier spraying, la política de bloqueo.** Si no la conoces, asume el caso peor: umbral de 3 y ventana de 30 minutos, es decir **un intento por cuenta cada media hora** y nada más.

# 0 · La ficha de cinco campos

Todo sale de tramas no solicitadas. Una sola consulta la rellena:

```shell-session
$ tshark -r recon-01.pcapng -Y 'wlan.fc.type_subtype == 8' -T fields \
    -e wlan.bssid -e wlan.ssid -e wlan.rsn.akms.type -e wlan.rsn.pcs.type \
    -e wlan.rsn.capabilities.mfpc -e wlan.rsn.capabilities.mfpr \
    -e wlan.mobility_domain.mdid -E separator=, | sort -u
```

**AKM** decide la mitad del árbol, **cifrado** decide si hay hallazgo de TKIP, **MFPC/MFPR** decide si la deauth sirve, **MDID** decide si hay material FT y **los clientes** deciden si hay a quién desconectar o a quién engañar. `airodump-ng` no muestra ni PMF ni el dominio de movilidad: para eso hay que mirar la captura, y conviene saberlo antes de confiar en su tabla.

Y el inventario de clientes se cuenta por **MAC asociadas**, no por MAC vistas en probe requests: iOS 14+, Android 10+ y Windows 11 aleatorizan la dirección antes de asociarse (`wlan.sa.lg == 1`), así que contar probes infla el recuento por un factor de diez.

# 1 · Rama PSK — conseguir material sin romper la red

Hay exactamente tres artefactos crackeables, y los tres cuestan lo mismo: 4096 iteraciones de PBKDF2-HMAC-SHA1 por candidata, unos 2,53 MH/s en una RTX 4090. <mark style="background: #FFB86CA6;">Ningún keyspace que no esté dirigido es viable</mark>, así que el trabajo real está en el diccionario, no en la captura.

| Material | Cómo | Qué demuestra |
| - | - | - |
| **M1+M2** | Deauth, espera o AP falso | Lo que **el cliente** cree que es la contraseña |
| **M1M2M3(M4)** | Deauth o espera | Que **el AP legítimo** comparte ese PMK |
| **PMKID** (en M1) | Una sola asociación, sin clientes | Que el AP conoce ese PMK |

La primera fila es la que arruina informes: un par capturado contra un AP falso prueba únicamente la creencia del cliente, y si el usuario tenía la red mal guardada acabas crackeando una passphrase que la red real rechaza.

## Con `mfpr=0` y clientes activos

Una trama dirigida, suplantando al cliente:

```python
from scapy.all import RadioTap, Dot11, Dot11Deauth, sendp
frame = (RadioTap() / Dot11(addr1="aa:bb:cc:dd:ee:ff",   # BSSID
                            addr2="11:22:33:44:55:66",   # cliente suplantado
                            addr3="aa:bb:cc:dd:ee:ff")
         / Dot11Deauth(reason=3))                        # "la STA se va del ESS"
sendp(frame, iface="wlan0mon", count=1, verbose=False)
```

Las tramas de deauth y disassoc son **bidireccionales**: hay dos suplantaciones posibles, y hacerse pasar por el cliente es mucho más silencioso que hacerse pasar por el AP. Y la disassoc deja al cliente en estado 2 en vez de 1, con lo que reconecta más rápido.

## Con `mfpr=1` o sin clientes

Cinco vías, por orden de rendimiento:

| Vía | Coste | Nota |
| - | - | - |
| **PMKID** | Minutos | PMF no lo impide: M1 es EAPOL sobre datos |
| **Ventana de llegada** (08:00–09:30) | Planificación, no técnica | Entrega más handshakes que un día entero de deauth |
| **Espera pasiva** | Horas | <mark style="background: #8000E1A6;">La única con cero huella</mark>; una celda de oficina produce decenas de asociaciones por hora sola |
| **AP falso con el mismo SSID** | Inmediato | Da `M1M2ROGUE`, que no acredita la PSK de la red |
| **CSA en canal adyacente** | Variable | En declive: Wi-Fi 7 exige protección de beacons |

```shell-session
# Escuchar, no transmitir, y salir al primer handshake completo
$ sudo hcxdumptool -i wlan0 -c 36b -w cap.pcapng \
    --disable_disassociation --exitoneapol=1 --bpf=objetivo.bpf --rds=2
```

`--rds=2` muestra en vivo qué se lleva recogido: `1` (M1), `2` (M1M2), `3` (M1M2M3) y `P` (PMKID).

## Si hay MDID: caminar la frontera

El material FT aparece cuando un cliente **salta de AP**, no cuando se conecta. Eso cambia dónde hay que estar: un operador sentado en un punto fijo captura asociaciones; uno que camina la frontera entre dos celdas captura transiciones. Y hay muchas más transiciones que asociaciones iniciales.

```shell-session
# Cubrir el dominio entero: máscara sobre los primeros 40 bits del BSSID
$ hcxdumptool --bpfc="wlan addr3 aabbccddee00 mask ffffffffff00" > dominio.bpf
$ sudo hcxdumptool -i wlan0 -c 36b,40b,44b,48b -w ft.pcapng --bpf=dominio.bpf --rds=2
$ hcxhashtool -i ft.hc22000 --type=3,4 -o solo-ft.hc22000
```

Toda la jerarquía PMK-R0/R1 cuelga de la misma passphrase —el código de `hostap` lo dice literal: *«XXKey is either the second 256 bits of MSK or PSK»*—, así que es material de primera clase desde hashcat 8.0.0. Con `over-the-DS` activo parte del intercambio va por cable y se recoge menos desde una sola posición.

## La cadena de conversión

```shell-session
$ hcxpcapngtool -o objetivo.hc22000 cap.pcapng
$ hcxhashtool -i objetivo.hc22000 --type=1 -o solo-pmkid.hc22000
$ hashcat -m 22000 -a 0 objetivo.hc22000 wordlist.txt
```

Los modos `16800`/`16801` y el formato `hccapx` están muertos: ninguna herramienta de la cadena los produce ya. El modo correcto desde 2020 es `-m 22000`.

# 2 · Rama Enterprise — el orden correcto

Aquí no se ataca una contraseña, se ataca una **cadena de confianza**. El AP no valida nada: reenvía EAP sobre RADIUS entre dos extremos que no se ven, y el PMK son los primeros 256 bits del MSK que el RADIUS acaba de mandar por cable. <mark style="background: #FF5582A6;">Capturar el 4-way handshake de una red Enterprise es inútil</mark>: ese PMK no tiene preimagen.

## Paso 1 · Escuchar autenticaciones ajenas

La mitad del intercambio EAP viaja fuera del túnel TLS: el tipo de método, la identidad externa y **el certificado completo del servidor**. Con eso se decide todo, sin transmitir.

```shell-session
$ sudo hcxdumptool -i wlan0 -c 1a -w ent.pcapng --bpf=ent.bpf --disable_disassociation
$ tshark -r ent.pcapng -Y 'eap.code == 1' -T fields -e eap.type | sort -n | uniq -c
$ tshark -r ent.pcapng -Y 'eap.type == 3' -T fields -e wlan.sa -e eap.desired_type | sort -u
```

El método que se usa de verdad es el del **último Request que no recibe un Nak**. Y `eap.desired_type` convierte una captura pasiva en un inventario de capacidades por dispositivo: quién tiene certificado, quién habla PEAP, quién acepta cualquier cosa.

Del certificado del RADIUS hay que anotar cinco cosas, y la razón de cada una:

| Dato | Para qué |
| - | - |
| `Issuer` | CA interna → no imitable. CA **pública** → un certificado legítimo tuyo pasa la validación |
| `Subject`/`CN` | <mark style="background: #FFB86CA6;">Lo que hay que copiar literalmente</mark>: la diferencia entre 10 % y 70 % de aceptación |
| `subjectAltName` | Lo que comprueba `domain_suffix_match` |
| Expiración | Un certificado caducado es hallazgo propio y señal de que la red tolera avisos |
| Cadena completa | Revela la jerarquía de PKI interna: CA intermedias, a veces el nombre del ADCS |

## Paso 2 · Probar si el cliente valida

Es la prueba que decide el resto. Se levanta un AP falso con el mismo SSID y un certificado que imita el real. Si el cliente conecta, el resto es mecánica; si no conecta, la flota está bien configurada y solo queda el spraying.

## Paso 3 · Downgrade, con criterio

Con el cliente dentro, el servidor EAP hostil propone métodos de más débil a más fuerte y el cliente va respondiendo con Nak hasta aceptar uno:

```text
*       PEAP,TTLS,TLS,MD5,GTC
"t"     TTLS-PAP,GTC,TTLS-CHAP,TTLS-MSCHAP,TTLS-MSCHAPV2,MD5   "password"   [2]
```

El orden no es decorativo: el autenticador prueba de izquierda a derecha y se queda con el primero que no sea rechazado.

| Método aceptado | Material | Qué se hace |
| - | - | - |
| GTC · TTLS-PAP | Contraseña **en claro** | Uso directo |
| TTLS-CHAP | Reto MD5 | Crackeo offline |
| PEAP-MSCHAPv2 | Reto de 8 bytes + respuesta de 24 | `hashcat -m 5500`, o barrido DES completo |
| EAP-MD5 | Reto sin túnel | Crackeo trivial |
| EAP-TLS | Nada | Cambiar de plano |

> [!warning]+ `weakest` no siempre es la mejor elección
> Forzar GTC hace que algunos suplicantes muestren un diálogo **distinto al habitual** («introduzca el token»), y un usuario atento lo nota. PEAP-MSCHAPv2 reproduce el flujo normal y el usuario no ve nada raro. <mark style="background: #8000E1A6;">En un red team largo, un reto crackeable obtenido sin levantar sospechas vale más que una contraseña en claro que dispara un ticket de soporte</mark>.

Y la cosecha contiene **dos** hallazgos que se arreglan en sitios distintos: el cliente aceptó un RADIUS desconocido (falta `ca_cert`/`domain_suffix_match`, afecta a toda la flota) y el cliente aceptó negociar GTC (falta fijar el método en el perfil). Reportar solo «robamos credenciales» pierde la mitad de la recomendación.

## Paso 3-bis · Relay, si lo que quieres es entrar

Si el objetivo es acceso y no la contraseña, el relay lo da sin crackear nada: la víctima se autentica contra tu AP falso y tú reenvías su intercambio interno al RADIUS legítimo, entrando con el `Access-Accept` que devuelve. Funciona porque, con crypto-binding desactivado, **el PMK se deriva del túnel externo** que tú negociaste con el AP real; nada del túnel interno entra en el cálculo.

Dos parámetros deciden si funciona: `crypto_binding=0` en `phase1` (si se negocia, el relay falla) y `bssid_blacklist` con el BSSID de tu propio AP falso —sin esa línea el suplicante puede elegir tu propio AP como «legítimo» y el ataque entra en bucle sin decir por qué—. El crypto-binding es una defensa específica de este ataque que existe desde hace dos décadas y que <mark style="background: #FF5582A6;">no viene activada por defecto en Windows, Android ni iOS</mark>.

No se puede relayar MSCHAPv2 a NTLMv1 contra el dominio: el autor de la herramienta lo dice explícitamente, y no conviene prometerlo en un informe.

## Paso 4 · Si es EAP-TLS

No hay secreto reutilizable que capturar, así que el objetivo se mueve al host y a la PKI. Tres vías:

1. **Robar el certificado del host comprometido.** Lo que decide es si la clave es exportable; «no exportable» en software es una política del proveedor, no una protección criptográfica. <mark style="background: #FFB8EBA6;">Respaldada por TPM, la clave no sale del chip</mark>: entonces se usa ese host como punto de entrada, no se replica la autenticación desde el equipo del operador.
2. **Emitirse uno desde ADCS.** Una plantilla con *Client Authentication* y ACL de inscripción amplia da acceso Wi-Fi a cualquier usuario del dominio. La red inalámbrica es **un consumidor más** de la PKI, y hereda todos sus fallos.
3. **Cosechar identidades en pasivo**, si la red va en TLS 1.2: el `Certificate` del cliente viaja antes del `ChangeCipherSpec`, es decir en claro. Entrega UPN, plantilla y CA emisora sin atacar nada, y <mark style="background: #FFB86CA6;">es imposible de mitigar con `anonymous_identity`</mark>.

Y el recíproco que convierte un hallazgo Wi-Fi en uno crítico: si el `.pfx` robado tiene también EKU de *Smart Card Logon*, ese mismo fichero autentica contra Kerberos.

## Paso 5 · Spraying, solo si la flota está bien

Horizontal, nunca vertical: una contraseña contra muchos usuarios no dispara el bloqueo; muchas contra uno sí. La lista de usuarios es el requisito, y si el reconocimiento encontró identidades sin anonimizar ya está hecha.

`air-hammer` lleva sin un commit desde octubre de 2016 y es Python 2: no arranca en una Kali actual. No hace falta —lo que aporta es un bucle alrededor de `wpa_supplicant`—, y con presencia en la red cableada `eapol_test` habla RADIUS directamente y valida credenciales sin tocar la radio, siempre que se tenga el secreto compartido (que, si lo tienes, ya es un hallazgo crítico por sí mismo: permite descifrar los atributos MPPE y obtener el MSK de cualquier sesión capturada).

La firma no es el volumen de fallos: es **una sola MAC probando muchas identidades**. Rotarla rompe esa correlación; el pico de `Access-Reject` sigue ahí.

# 3 · Mantenerse por debajo del umbral

Tres planos de telemetría que casi nunca se correlacionan, y esa falta de correlación es la mayor baza del operador: el WIDS ve radio, el controlador ve asociaciones y el RADIUS ve autenticaciones. <mark style="background: #8000E1A6;">Durante un evil twin, el RADIUS no ve absolutamente nada</mark>.

| Técnica | Eficacia |
| - | - |
| No transmitir | Total — la única evasión perfecta |
| Una trama dirigida en vez de ráfaga | Alta: queda bajo los umbrales de `DEAUTHFLOOD` (5/min, 2/s) |
| Motivo plausible + suplantar al cliente | Alta contra análisis manual |
| Antena direccional y potencia mínima | Alta: reduce qué sensores oyen el ataque |
| Canal fuera de la rotación del WIDS | Media-alta, y muy infravalorada |
| MAC aleatoria «para no ser identificado» | **Baja** — es folklore |

Lo de la MAC merece el detalle, porque se repite mucho: cambia un identificador y deja intactos el OUI elegido (muchas herramientas generan OUI que no corresponden a ningún fabricante de tarjetas), los **números de secuencia** que el firmware incrementa aunque la MAC cambie, la huella de capacidades HT/VHT/HE y el patrón temporal de las probe requests. Sirve para no dejar una MAC concreta en los logs, no para pasar desapercibido.

Y el punto ciego estructural: un sensor con una sola radio no puede escuchar 2,4 GHz, los 25 canales de 5 GHz y los de 6 GHz a la vez, así que los muestrea en secuencia. Un ataque de treinta segundos en un canal que el sensor visita cada dos minutos tiene muchas papeletas de no ser visto.

# 4 · Triaje y reporte

| Lo demostrado | Cómo se escribe |
| - | - |
| PSK crackeada | Con el keyspace y el tiempo pactados escritos, no «no se pudo crackear» |
| PMKID obtenido | «El AP publica el PMKID en M1 sin autenticación previa», que permite material crackeable **sin ningún cliente y sin interrupciones** |
| Credencial por evil twin | **Dos** hallazgos: el cliente aceptó un RADIUS desconocido, y aceptó negociar un método débil |
| Identidades en claro | Hallazgo propio: enumeración de cuentas de dominio desde fuera del edificio, en pasivo |
| TKIP | Tres capas separadas: normativa (deautorizado desde 802.11-2012), rendimiento (limitado a 54 Mbps) y seguridad (DoS de Michael fiable) |
| MAB | Clonar la MAC de una impresora da su VLAN — y hay que comprobar a qué da acceso esa VLAN, no suponerlo |
| EAP-TLS bien desplegado | **Es un control que funciona**: dilo, y acota el riesgo residual al endpoint y a la PKI |

Y las recomendaciones que de verdad cierran cada vía: `domain_suffix_match` además de `ca_cert` (validar solo la CA no basta si el almacén incluye las públicas, y en Windows las incluye), método EAP fijado en el perfil, `MFPR=1` donde la flota lo tolere —el inventario de clientes que dejan de conectar es por sí mismo un entregable—, migración a SAE o a `FT-SAE` para eliminar el oráculo offline sin romper la VoIP, y `wpa_pairwise=CCMP` sin TKIP en ninguna lista.

Para el lado defensivo, la regla que nadie tiene y que debería llevar todo informe sobre PMKID: <mark style="background: #FF5582A6;">alertar sobre **asociaciones sin M2**</mark>. Un cliente real que falla la contraseña produce M1, M2 y un rechazo; un atacante de PMKID produce M1 y nada más. Es una firma limpia, de bajo falso positivo, y prácticamente ningún despliegue la monitoriza.

```shell-session
$ tshark -r sensor.pcapng -Y 'wlan.fc.type_subtype == 0x00' -T fields -e wlan.sa | sort -u > asociados.txt
$ tshark -r sensor.pcapng -Y 'eapol.keydes.key_info.key_mic == 1' -T fields -e wlan.sa | sort -u > con_m2.txt
$ comm -23 asociados.txt con_m2.txt
```

## Límites de alcance

- La deauth de difusión tira impresoras, VoIP y equipamiento médico que no vuelve solo. Dirigida o nada.
- El DoS de Michael apaga el BSS durante 60 s por activación, y en bucle deja la celda inoperativa. Entra con ventana horaria acordada o no entra.
- El spraying contra un backend de AD comparte la política de bloqueo con Kerberos, SMB, OWA y VPN: bloquear 400 cuentas desde el aparcamiento no es un hallazgo, es un incidente.
- `eapol_test -M` declara la MAC de un dispositivo legítimo y hace que los registros atribuyan los intentos a ese equipo. Es evasión de atribución: se declara en el informe y en el *deconfliction*.
- Las ondas no respetan el perímetro del cliente: sin `--bpf`, una captura en un edificio compartido es una interceptación de redes de terceros.
- Y al recomendar WIPS: la **contención automática** de APs no autorizados emite deauth contra ellos. Si el contenido resulta ser el de la cafetería de al lado, la organización está haciendo DoS a un tercero. Contención manual, previa validación.

# Criterio de abandono

1. `mfpr=1`, sin clientes que se asocien en toda la ventana, y el AP no publica PMKID (`EAPOL M1` alto, `PMKID` a cero). Sin material no hay ataque offline.
2. Hay material pero la passphrase resiste el presupuesto de cómputo pactado. Eso se reporta con el keyspace y el tiempo, no como «no vulnerable».
3. El PMKID crackea mal con una contraseña que se sabe correcta, el bit de *message pair* es `0010` y el AKM no es el asumido. Reajusta la derivación antes de dar el diccionario por insuficiente — si ya lo hiciste, cierra.
4. Enterprise con `00-0F-AC:12` (192 bits): los métodos están restringidos a certificado por construcción. No hay downgrade que intentar.
5. Toda la flota responde con Nak a cualquier método que no sea el de su perfil, y el AP falso no consigue una sola asociación: la validación de certificado está bien desplegada.
6. EAP-TLS con claves en TPM, sin host comprometido y sin plantilla de ADCS abusable. El control funciona; dilo.
7. No hay lista de usuarios fiable. Adivinar usuarios multiplica los fallos sin aumentar la probabilidad de acierto, así que el spraying no procede.
8. El engagement es sigiloso. Entonces el spraying queda descartado de entrada —es el ataque Wi-Fi con peor relación ruido/resultado que existe— y la línea se cierra con lo que diera la captura pasiva.

> [!info]+ El sub-tema completo
> **La mitad PSK** · [[00 - Superficie de ataque de WPA y WPA2]] · [[01 - Reconocimiento dirigido de una red WPA2]] · [[02 - Forzar el handshake sin romper la red]] · [[03 - PMKID en 2026 y los APs que siguen respondiendo]] · [[04 - 802.11r Fast Transition como vector]] · [[05 - TKIP y los ataques que sobrevivieron a WEP]]
> **La mitad Enterprise** · [[06 - WPA2-Enterprise - la arquitectura que hay que atacar]] · [[07 - Reconocimiento de una red WPA2-Enterprise]] · [[08 - Password spraying contra 802.1X]] · [[09 - EAP downgrade - enumerar y forzar el método]] · [[10 - PEAP relay - autenticarse sin saber la contraseña]] · [[11 - EAP-TLS - robar y abusar certificados de cliente]] · [[12 - EAP-MD5 y los métodos heredados]]
> **Las dos caras del oficio** · [[13 - Detección y evasión de ataques a WPA2]] · [[14 - Arsenal de ataque a WPA y WPA2]]
> **Transversales** · [[00 - El engagement Wi-Fi corporativo|Engagement corporativo]] · [[05 - WPA3 en modo transición y downgrade|Modo transición WPA3]] · [[04 - Los límites reales de PMF|Los límites de PMF]] · [[02 - El formato 22000 y los message pairs|El formato 22000]] · [[01 - KRACK y la reinstalación de clave|KRACK]] · [[11 - Arsenal de cracking Wi-Fi|Cracking]]
