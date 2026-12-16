---
tags:
  - Wi-Fi/Evil-Twin
  - Tipo/Arsenal
Descripción: "Estado real de Fluxion, airgeddon, wifiphisher, wifipumpkin3, wirespy y berate_ap en 2026, qué hace cada uno por dentro y cuál sobrevive a PMF"
Fecha de actualización: 2026-12-16
Nota previa: "[[03 - Karma, MANA y las respuestas dirigidas]]"
Nota siguiente: "[[05 - La infraestructura del AP hostil]]"
Area: "[[Evil Twin.base|Evil Twin]]"
---

Casi todos los frameworks de evil twin son **envoltorios de la misma pila**: `hostapd` + `dnsmasq` + `iptables` + un servidor web. Lo que los diferencia no es la capacidad, es **qué automatizan, qué versión de la pila traen y si siguen mantenidos**. Elegir por popularidad es cómo se acaba montando un ataque que depende de una deauth que el parque ya no acepta.

# Estado verificado

| Herramienta | Última release | Último push | ★ | Veredicto |
| ----------- | -------------- | ----------- | - | --------- |
| `airgeddon` | **v12.10** (2026-11-12) | 2026-11-17 | 8,2k | **La referencia actual** |
| `fluxion` | **v6.39** (2026-11-06) | 2026-11-06 | 6,1k | Vivo, enfocado a PSK |
| `evilginx` (repo `evilginx2`) | **v3.3.0** (2024-04-02) | 2026-06-10 | 16,1k | Vivo; **es v3, no v2** |
| `berate_ap` | sin releases | 2026-08-27 | 251 | Script, no framework; útil |
| `wifiphisher` | **v1.4 (2018-01-12)** | 2026-05-22 | 15,1k | <mark style="background: #FF5582A6;">Release de hace 8 años</mark> |
| `wifipumpkin3` | v1.1.7 (2023-11-16) | 2024-01-09 | 2,5k | Estancado ~3 años |
| `wirespy` | sin releases | **2022-10-15** | 664 | Abandonado |

> [!warning]+ La trampa de `wifiphisher`
> Es la herramienta que más aparece en tutoriales y en el temario de HTB, y su **última versión publicada es de enero de 2018**. El repositorio recibe commits, pero nadie ha etiquetado una release en ocho años. Instalar `wifiphisher` de los paquetes de una distro trae la v1.4.
>
> <mark style="background: #8000E1A6;">Su diseño además presupone deauth como palanca universal</mark>, que es exactamente lo que PMF cierra. Funciona contra parques antiguos y falla silenciosamente contra cualquier cosa certificada desde Wi-Fi 6.

# `airgeddon`: qué hay dentro de cada opción

Lo que lo hace la referencia es que su menú es honesto sobre la pila que levanta. Sus cuatro modos de evil twin, con el nombre que les da su propia documentación:

| Modo | Pila que monta | Para qué |
| ---- | -------------- | -------- |
| *"Only Rogue/Fake AP mode to sniff using external sniffer"* | Hostapd + DHCP + DoS | Captura cruda; analizas tú |
| *"Simple integrated sniffing"* | + Ettercap | MITM básico |
| *"Integrated sniffing, sslstrip2"* | + Bettercap | MITM con degradación de TLS |
| *"...and BeEF Browser Exploitation Framework"* | + Bettercap + BeEF | Enganche de navegador |

Y el portal cautivo: *"Captive portal with "DNS blackhole" to capture wifi passwords (Hostapd + DHCP + DoS + Dnsspoff + Lighttpd)"*.

<mark style="background: #ADCCFFA6;">El "DNS blackhole" es la pieza conceptual</mark>: en vez de resolver nombres, el servidor DNS responde a **toda** consulta con la IP del atacante, de modo que cualquier petición HTTP acaba en el portal. Es lo mismo que hace `dnsmasq` con `address=/#/<ip>` — ver [[05 - La infraestructura del AP hostil]].

Tres detalles operativos de `airgeddon` que no se encuentran en otros:

| Función | Por qué importa |
| ------- | --------------- |
| **"DoS Pursuit mode"** | Sigue al AP si cambia de canal, **incluidas las de banda** |
| **ESSID stripping con carácter invisible** | Evita que iOS agrupe tu SSID con el legítimo en la lista |
| **Mitigación del aviso "suspicious network" de Samsung** | Los Galaxy avisan al usuario ante gemelos; esto lo suaviza |

La primera es la más valiosa y la que menos se conoce: <mark style="background: #FFB86CA6;">un AP corporativo que detecta interferencia salta de canal, y una deauth fijada a un canal se queda hablando sola</mark>. El modo de persecución resuelve eso, y también está disponible durante los ataques de evil twin, no sólo en el DoS puro.

Sobre WPA3, `airgeddon` ofrece *"Downgrade attack over WPA2/WPA3 Transitional networks (Mixed mode)"* y *"MFP status analysis (disabled, capable or required)"*, además de tres *plugins*: *"WPA3 online dictionary attack"*, *"WPA3 Dragon Drain DoS"* y *"WPA3 Cookie Guzzler DoS"*. No soporta OWE ni evil twin contra SAE — ver [[05 - Evil twin contra SAE y el collider]].

Bandas: *"Full support for 2.4Ghz and 5Ghz bands and partial support for 6Ghz band"*. El soporte parcial de 6 GHz es un límite real en 2026 → [[00 - Lo que cambia para el atacante en 6 GHz|Wi-Fi 6E, 7 y MLO]].

# `fluxion`: la validación es su valor

Su flujo, tal como lo describe su propio README:

```mermaid
graph TD
    A["Escanear y elegir objetivo"] --> B["Handshake Snooper:<br/>capturar un handshake"]
    B --> C["Captive Portal:<br/>AP falso imitando al real"]
    C --> D["DNS que redirige<br/>todo al portal"]
    D --> E["Jammer: deauth a los<br/>clientes del AP real"]
    E --> F["El usuario teclea<br/>la contraseña"]
    F --> G["Se VALIDA contra el<br/>handshake capturado"]
    G --> H["Si es correcta: fin<br/>automático y reconexión"]
```

<mark style="background: #ADCCFFA6;">El paso de validación es lo que lo separa de un phishing genérico</mark>: *"All authentication attempts at the captive portal are checked against the handshake file captured earlier"*. El usuario no puede entregar basura sin que se note, y el ataque se detiene solo cuando acierta.

> [!danger]+ Dos requisitos que lo descalifican en redes modernas
> 1. **Necesita un handshake capturable**. Contra WPA3-SAE puro no hay verificador offline, así que el paso de validación es imposible y la herramienta no aplica.
> 2. **Necesita el jammer**, es decir deauth sostenida. Con `MFPR=1` las tramas de desasociación van protegidas y el cliente las ignora → [[02 - Forzar el handshake sin romper la red]].
>
> El propio README advierte de que *"Fluxion's attacks' setup is mostly manual"* y que el modo automático sólo cubre parte de los parámetros.

# `berate_ap`: el que conviene conocer

No es un framework, es un script de SensePost derivado de `create_ap`. Levanta un AP hostil con una sola línea y **sin menú**, lo que en campo es una ventaja: se guioniza, se reproduce y se audita.

```shell-session
# Enterprise con MANA, usando el fichero de usuarios EAP por defecto
$ sudo berate_ap --eap --mana wlan1 eth0 CorpWiFi

# Cosecha de retos y respuestas EAP al estilo hostapd-wpe
$ sudo berate_ap --eap --mana-wpe wlan1 eth0 CorpWiFi

# Captura de handshakes WPA, SIN upstream, con contraseña irrelevante
$ sudo berate_ap --mana-wpa -n wlan1 CorpWiFi "ANYPASSWORD"
```

| Flag | Efecto |
| ---- | ------ |
| `--eap` | AP 802.1X con el RADIUS integrado y generación de certificado |
| `--mana` | Motor MANA → [[03 - Karma, MANA y las respuestas dirigidas]] |
| `--mana-loud` | *"show devices every access point seen by Mana"* |
| `--mana-wpe` | Ataques WPE; **ya no van incluidos en `--mana`** |
| `--mana-eapsuccess` / `--mana-eaptls` | Variantes del WPE |
| `--mana-credout <fichero>` | Credenciales; por defecto `/tmp/hostapd.credout` |
| `--mana-wpa` | Captura de handshakes; **exige desactivar los ataques MANA** |
| `--mana-wpaout <fichero>` | `hccapx`; por defecto `/tmp/hostapd.hccapx` |
| `-n` | **Sin** salida a Internet |
| `-m bridge` | Puentea el AP contra la interfaz de salida |
| `--radius-server`, `--radius-secret` | Reenviar a un RADIUS real en vez del integrado |

> [!important]+ Dos incompatibilidades que el README declara explícitamente
> `--mana-wpe` **no se activa con `--mana`**: *"Mana WPE attacks are no longer done by default when using `--mana` and have to be enabled seperatly"*. Y `--mana-wpa` *"currently requires that mana attacks be disabled"*. <mark style="background: #FF5582A6;">Lanzar `--mana --mana-wpa` junto no captura nada</mark>, y es un fallo que no produce ningún error visible.
>
> Al levantar un AP EAP, `berate_ap` **pregunta interactivamente** los campos del certificado. Su propio README dice que conviene *"make your certificate look as similar to the legitimate APs as possible"*: hay que haber capturado antes el certificado real y copiar su sujeto y emisor → [[07 - Reconocimiento de una red WPA2-Enterprise]].

Trae además `extract_EAP.sh`, que saca las identidades y los retos de una captura o de una interfaz en vivo:

```shell-session
$ ./extract_EAP.sh -r captura.pcap
$ ./extract_EAP.sh -i wlan0
```

Su valor real es que **resuelve el compilado y la configuración de `hostapd-mana`** —requiere tenerlo en el `PATH`—, que es la parte tediosa. Para un informe reproducible, un comando de `berate_ap` documenta el ataque mejor que una secuencia de capturas de un menú.

# Cómo elegir

| Situación | Herramienta |
| --------- | ----------- |
| Auditoría amplia, varios ataques, parque mixto | `airgeddon` |
| Objetivo PSK concreto, quieres la contraseña validada | `fluxion` |
| Enterprise, cosecha de credenciales, guionizable | `berate_ap` o `EAPHammer` |
| Control total, informe reproducible | `hostapd` a mano → [[05 - La infraestructura del AP hostil]] |
| Phishing de sesión con MFA | `evilginx` → [[08 - evilginx y el robo de sesión con MFA]] |
| Lo que pida el temario de HTB | `wifiphisher`, sabiendo que es de 2018 |

<mark style="background: #FF5582A6;">La opción por defecto de un operador senior es la cuarta</mark>: `hostapd` directo. No porque los frameworks sean malos, sino porque cuando el ataque falla —y falla a menudo— un menú no dice por qué, y un `hostapd -dd` sí.

> [!info]+ Fuentes de esta nota
> Versiones, fechas de *release* y de último *push* consultadas en la API de GitHub el 2026-12-16, repositorio por repositorio. Flujo de ataque, la frase sobre validación contra el handshake y la advertencia *"mostly manual"*, del [README de Fluxion](https://github.com/FluxionNetwork/fluxion). Modos de evil twin, portal con *DNS blackhole*, *DoS Pursuit mode*, ESSID stripping, mitigación de Samsung, soporte de bandas y capacidades WPA3, de la [página de Features de airgeddon](https://github.com/v1s1t0r1sh3r3/airgeddon/wiki/Features). Flags de `berate_ap`, de su [repositorio](https://github.com/sensepost/berate_ap).
