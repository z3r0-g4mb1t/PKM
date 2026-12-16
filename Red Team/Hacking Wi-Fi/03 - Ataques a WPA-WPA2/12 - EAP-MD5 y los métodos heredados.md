---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Explotacion
Descripción: "Por qué EAP-MD5 no puede sostener WPA2 por sí solo, dónde aparece realmente, y qué hacer al encontrar LEAP, EAP-FAST con PAC anónimo o EAP-pwd"
Fecha de actualización: 2026-12-16
Nota previa: "[[11 - EAP-TLS - robar y abusar certificados de cliente]]"
Nota siguiente: "[[13 - Detección y evasión de ataques a WPA2]]"
Area: "[[WPA2.base|WPA2]]"
---

Los métodos EAP heredados aparecen en engagements reales con más frecuencia de la que su antigüedad sugiere, casi siempre en el mismo sitio: el segmento industrial, el de control de accesos o la VLAN de dispositivos que nadie se atreve a tocar. <mark style="background: #ADCCFFA6;">Saber qué se puede hacer con cada uno —y, sobre todo, dónde pueden existir y dónde no— evita perder horas atacando algo que el protocolo impide</mark>.

# EAP-MD5 no puede autenticar una red WPA2

Esto es lo primero que hay que tener claro, porque el material de formación lo presenta como un método Wi-Fi más. La tabla de *Security Claims* del propio RFC 3748 §5.4 para MD5-Challenge lo zanja:

```text
Auth. mechanism:           Password or pre-shared key.
Mutual authentication:     No
Confidentiality:           No
Key derivation:            No          ← aquí
Dictionary attack prot.:   No
```

<mark style="background: #8000E1A6;">`Key derivation: No` significa que EAP-MD5 no produce MSK</mark>, y sin MSK no hay PMK, y sin PMK no hay 4-way handshake ni cifrado CCMP. Por tanto:

| Dónde puede aparecer EAP-MD5 | Viable |
| ---------------------------- | ------ |
| Como método **externo** en WPA2/WPA3 Enterprise | **No**. La asociación no puede completarse |
| Como método **interno** de PEAP o TTLS | **Sí**: el túnel TLS aporta el material de claves |
| En **802.1X cableado** (`driver=wired`) | **Sí**, y es donde se encuentra de verdad |
| En *dynamic WEP* (802.1X + WEP, pre-2004) | Sí, en equipamiento industrial fosilizado |

Si una captura muestra `eap.type == 4` fuera de un túnel en una red WPA2, lo que se está viendo es un intento que va a fallar, o un AP falso mal configurado — posiblemente el propio.

# Crackear EAP-MD5

El intercambio es CHAP con MD5: el servidor manda un reto, el cliente devuelve `MD5(id || contraseña || reto)`. Con el reto, la respuesta y el identificador, el crackeo offline es trivial porque no hay iteraciones ni sal más allá del reto.

```shell-session
$ eapmd5pass -r captura.pcap -w wordlist.txt
# o indicando los valores a mano
$ eapmd5pass -w wordlist.txt -U jdorian -C <reto_hex> -R <respuesta_hex> -E <eap_id>
```

> [!warning]+ `eapmd5pass` lleva sin tocarse desde 2017
> Último push del repositorio de Joshua Wright: **2017-08-04** (verificado contra la API de GitHub el 2026-12-16). Compila sin problemas, pero conviene saber que no es software mantenido. La alternativa sin dependencias es extraer reto y respuesta con `tshark` (`eap.md5.value`) y construir el hash a mano, que para MD5 es un bucle de tres líneas: el valor de la herramienta está en el *parsing* de la captura, no en el crackeo.

# LEAP: el método propietario que murió en 2003

`EAP-Cisco Wireless` (tipo `17`), comercialmente **LEAP**, fue la respuesta de Cisco al vacío entre WEP y 802.11i. Su fallo es estructural: <mark style="background: #FFB86CA6;">el reto y la respuesta MSCHAPv2 viajan **sin túnel TLS**</mark>, así que cualquiera que escuche obtiene el material para un ataque de diccionario offline.

```shell-session
$ asleap -r captura.pcap -f hashes.dat -n index.idx
# o contra una wordlist directamente
$ asleap -r captura.pcap -W wordlist.txt
```

`asleap` (también de Joshua Wright, 2003) está hoy **archivado en GitHub**: el repositorio es de sólo lectura desde septiembre de 2026. Sigue siendo la referencia para el formato, pero encontrar LEAP en 2026 es tan raro que el hallazgo propiamente dicho es *"la red usa un método de autenticación retirado por su propio fabricante hace dos décadas"*, no el crackeo.

Cisco sustituyó LEAP por **EAP-FAST**, que es donde hay que mirar si aparece equipamiento Cisco antiguo.

# EAP-FAST y el PAC aprovisionado en anónimo

EAP-FAST (tipo `43`) usa un **PAC** (*Protected Access Credential*) en vez de un certificado de servidor: una credencial compartida que el cliente obtiene del servidor y que después usa para establecer el túnel. El problema está en cómo se obtiene ese PAC.

| Modo de aprovisionamiento | Seguridad |
| ------------------------- | --------- |
| **Fuera de banda** (fichero distribuido por MDM/GPO) | Correcto |
| **En banda, autenticado** (con certificado de servidor) | Correcto |
| **En banda, anónimo** (*anonymous in-band provisioning*) | <mark style="background: #FF5582A6;">El cliente acepta un PAC de quien se lo ofrezca</mark>: un AP falso entrega el suyo y el cliente le construye el túnel |

El aprovisionamiento anónimo es, en la práctica, la misma clase de fallo que no validar el certificado en PEAP: el cliente no tiene forma de saber con quién habla. La configuración correcta es deshabilitarlo (`eap_fast_prov` restringido en el servidor, y "no permitir aprovisionamiento automático de PAC" en el cliente).

Cisco empuja hoy **TEAP** (tipo `55`, RFC 7170) como sucesor, con la ventaja operativa de soportar **encadenamiento EAP** —autenticar máquina y usuario en una sola sesión—. Desde el punto de vista ofensivo, TEAP hereda el mismo punto único de fallo: si el cliente no valida el certificado del servidor, todo lo demás da igual.

# EAP-pwd y los canales laterales de Dragonfly

EAP-pwd (tipo `52`) autentica con contraseña mediante el mismo PAKE *dragonfly* que usa SAE en WPA3, y por eso comparte parte de sus problemas. Las vulnerabilidades de la familia Dragonblood (Vanhoef y Ronen) incluyen una específica de EAP-pwd:

| CVE | A qué afecta realmente |
| --- | ---------------------- |
| `CVE-2019-9494` | Canal lateral por caché en **SAE** |
| **`CVE-2019-9495`** | Canal lateral por caché en **EAP-pwd** |
| `CVE-2019-9496` | **DoS** en SAE por validación de estado ausente en el *confirm* |
| `CVE-2019-13377` | Canal lateral de temporización en SAE con curvas **Brainpool** |

<mark style="background: #FFB8EBA6;">La asignación correcta importa porque se cita mal con frecuencia</mark>: el `9495` es el de EAP-pwd, no un canal lateral de SAE. El desarrollo de la familia completa está en el sub-tema de WPA3.

# Qué hacer al encontrar cualquiera de estos

El valor de un hallazgo de método heredado rara vez está en el crackeo. Está en lo que revela sobre el ciclo de vida del parque:

1. **Identificar qué dispositivo lo exige.** Casi siempre es uno concreto —un escáner, un PLC, un lector de tarjetas— y el resto de la red soporta algo mejor. Ese dispositivo es el hallazgo.
2. **Comprobar si la SSID heredada es independiente.** Una SSID aparte con método débil y VLAN propia es una mitigación razonable; la misma SSID aceptando MD5 y PEAP a la vez permite que cualquier cliente caiga al método débil.
3. **Mirar el cableado.** Un parque que acepta EAP-MD5 en Wi-Fi suele aceptar MAB y 802.1X débil en los puertos de red, y eso se prueba con `eapol_test` desde dentro — ver [[08 - Password spraying contra 802.1X]].
4. **No prometer impacto que no hay.** Crackear un EAP-MD5 de un lector de códigos de barras entrega la credencial de un lector de códigos de barras. El impacto depende de la VLAN a la que ese lector tenga acceso, y eso hay que comprobarlo, no suponerlo.

> [!info]+ Fuentes de esta nota
> Tabla de *Security Claims* de MD5-Challenge, con `Key derivation: No`: [RFC 3748](https://www.rfc-editor.org/rfc/rfc3748) §5.4. Números de método: [IANA EAP Method Types](https://www.iana.org/assignments/eap-numbers/). TEAP y encadenamiento EAP: [RFC 7170](https://www.rfc-editor.org/rfc/rfc7170). Asignación de los CVE de Dragonblood: registro de [MITRE/NVD](https://nvd.nist.gov/), verificado uno a uno. Estado de `asleap` (archivado, 2026-09-09) y de `eapmd5pass` (último push 2017-08-04) verificado contra la API de GitHub el 2026-12-16.
