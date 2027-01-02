---
tags:
  - Wi-Fi/Enterprise
  - Pentesting/Enumeracion
Descripción: "Averiguar qué método EAP se negocia, qué certificado presenta el RADIUS y qué identidades viajan en claro, todo de forma pasiva y antes de levantar un solo AP falso"
Fecha de actualización: 2026-12-16
Nota previa: "[[06 - WPA2-Enterprise - la arquitectura que hay que atacar]]"
Nota siguiente: "[[08 - Password spraying contra 802.1X]]"
Area: "[[WPA2.base|WPA2]]"
---

El reconocimiento de una red Enterprise se hace **escuchando autenticaciones ajenas**. Cada vez que un empleado se conecta, el intercambio EAP viaja por el aire con la mitad de su contenido fuera del túnel TLS: el tipo de método, la identidad externa y el certificado completo del servidor. <mark style="background: #ADCCFFA6;">Con eso se decide todo el ataque posterior, sin transmitir nada y sin tocar al cliente</mark>.

# Capturar autenticaciones, no handshakes

```shell-session
# Canal fijo, filtro al BSSID del objetivo, sin transmitir
$ hcxdumptool --bpfc="wlan addr3 9c9a0339bd7a" > ent.bpf
$ sudo hcxdumptool -i wlan0 -c 1a -w ent.pcapng --bpf=ent.bpf --disable_disassociation
```

Un intercambio EAP útil dura unos cientos de milisegundos y sólo ocurre en la asociación o la reautenticación. Por eso aquí la paciencia y el **horario** rinden más que cualquier técnica: la ventana de llegada al edificio concentra decenas de autenticaciones completas.

# Identificar el método negociado

El campo `eap.type` lleva el número de método del registro de IANA. Los que aparecen en Wi-Fi corporativo:

| Valor | Método | Lectura ofensiva |
| ----- | ------ | ---------------- |
| `1` | Identity | La petición y respuesta de identidad externa |
| `3` | Legacy Nak | **El cliente rechaza un método y propone otro** — base del downgrade |
| `4` | MD5-Challenge | Sin túnel y sin claves dinámicas: crackeo directo → [[12 - EAP-MD5 y los métodos heredados]] |
| `6` | GTC | Contraseña u OTP **en claro** dentro del túnel |
| `13` | EAP-TLS | Certificado mutuo → [[11 - EAP-TLS - robar y abusar certificados de cliente]] |
| `17` | EAP-Cisco Wireless (LEAP) | Legado de Cisco, roto desde 2003 (`asleap`) |
| `21` | EAP-TTLS | Túnel TLS + método interno arbitrario (PAP, CHAP, MSCHAPv2) |
| `25` | PEAP | Túnel TLS + método interno EAP. Lo más común en Windows |
| `26` | MS-EAP-Authentication | MSCHAPv2 como método interno |
| `43` | EAP-FAST | Cisco, con PAC. Vulnerable si el PAC se aprovisiona en modo anónimo |
| `52` | EAP-pwd | PAKE sobre el mismo *dragonfly* de SAE → canales laterales `CVE-2019-9495` |
| `55` | TEAP | Sucesor de PEAP/FAST (RFC 7170). Soporta encadenamiento EAP y es lo que empuja Cisco ISE |

```shell-session
# Qué métodos se han visto en la captura, con cuántas apariciones
$ tshark -r ent.pcapng -Y 'eap' -T fields -e eap.type | sort -n | uniq -c

# Sólo las peticiones del servidor (code 1 = Request) para ver qué OFRECE
$ tshark -r ent.pcapng -Y 'eap.code == 1' -T fields -e eap.type | sort -n | uniq -c
```

> [!important]+ Distinguir lo que el servidor ofrece de lo que el cliente acepta
> El `eap.code` vale `1` para Request (servidor → cliente) y `2` para Response. <mark style="background: #8000E1A6;">El método que se acaba usando es el del **último** Request que no recibe un Nak</mark>. Si en la captura hay un `eap.type == 25` seguido de un `eap.type == 3` (Legacy Nak) y luego un `eap.type == 13`, lo que se ha visto es un cliente que rechazó PEAP y pidió EAP-TLS — información de primer orden, porque dice que ese dispositivo tiene certificado.
>
> El tipo que el cliente pide en el Nak está en **`eap.desired_type`**. Es el campo que convierte una captura pasiva en un inventario de capacidades de la flota.

# Cosechar identidades en claro

```shell-session
# Identidades externas vistas, con la MAC que las envió
$ tshark -r ent.pcapng -Y 'eap.code == 2 && eap.type == 1' \
    -T fields -e wlan.sa -e eap.identity | sort -u
```

La cadena `hcx` lo hace en masa sobre la conversión:

```shell-session
$ hcxpcapngtool -o /dev/null -I identidades.txt -U usuarios.txt ent.pcapng
```

`-I` escribe los ESSID vistos y `-U` los nombres de usuario. Conviene leer la ayuda de la versión instalada antes de confiar en la letra: la asignación de opciones de `hcxpcapngtool` ha cambiado entre ramas mayores.

| Lo que se ve | Lo que significa |
| ------------ | ---------------- |
| `anonymous`, `anonymous@corp.local`, `@corp.local` | Identidad externa correctamente anonimizada. No hay fuga |
| `CORP\jdorian`, `jdorian@corp.local` | <mark style="background: #FF5582A6;">Sin `anonymous_identity`: enumeración de cuentas de dominio desde fuera del edificio</mark> |
| `host/PC-12345.corp.local` | Autenticación **de máquina**, no de usuario. Indica EAP-TLS con certificado de equipo o PEAP con credencial de máquina |
| Direcciones MAC como identidad | **MAB** (*MAC Authentication Bypass*): dispositivos sin suplicante autenticándose por su MAC. Suplantable |

El último caso merece atención porque es el que más se pasa por alto: impresoras, cámaras IP y teléfonos que no hablan 802.1X suelen colocarse en una lista de MAB. Si la red acepta MAB, **clonar la MAC de una impresora da acceso a su VLAN** sin romper nada de criptografía.

# Inspeccionar el certificado del servidor

El certificado del RADIUS viaja **en claro** en el `ServerHello`/`Certificate` del handshake TLS, antes de que exista cifrado. Es el artefacto más valioso del reconocimiento porque es el que hay que imitar.

```shell-session
# Extraer los certificados vistos en la captura
$ tshark -r ent.pcapng -Y 'tls.handshake.type == 11' \
    -T fields -e x509sat.printableString -e x509ce.dNSName | sort -u
```

Lo que hay que anotar y por qué:

| Dato | Para qué sirve |
| ---- | -------------- |
| **`Issuer`** | Si es una CA interna (`CORP-Root-CA`), el cliente la tiene en su almacén y no se puede imitar. Si es una CA pública, **un certificado legítimo propio pasa la validación de CA** |
| **`Subject` / `CN`** | El nombre que hay que copiar en el certificado falso para que el aviso del cliente resulte creíble |
| **`subjectAltName`** | Lo que comprueba `domain_suffix_match`. Si el certificado no tiene SAN, muchos clientes modernos lo rechazan de serie |
| **Fecha de expiración** | Un certificado caducado o a punto de caducar es un hallazgo propio y un indicador de que la red tolera avisos |
| **Cadena completa** | Si el servidor envía la cadena entera, revela la jerarquía de PKI interna: nombres de CA intermedias, plantillas, a veces el nombre del servidor ADCS |

> [!warning]+ El error de oficio que arruina el evil twin
> Generar el certificado falso con `Example Org` y `admin@example.com`, como hacen los ejemplos de los manuales, garantiza que el usuario que ve el aviso lo rechace. <mark style="background: #FFB86CA6;">El `Subject` y el `Issuer` del certificado real están en la captura</mark>: copiarlos literalmente es la diferencia entre un 10 % y un 70 % de aceptación. Es trabajo de reconocimiento, no de explotación.

# El RSN IE de una red Enterprise

Lo que distingue una red Enterprise en el beacon, además de la columna `MGT` de `airodump-ng`:

```shell-session
$ tshark -r ent.pcapng -Y 'wlan.fc.type_subtype == 8 && wlan.rsn.akms.type == 1' \
    -T fields -e wlan.bssid -e wlan.ssid -e wlan.rsn.capabilities.mfpr | sort -u
```

| AKM | Qué es |
| --- | ------ |
| `00-0F-AC:1` | 802.1X con SHA-1. WPA2-Enterprise clásico |
| `00-0F-AC:3` | FT sobre 802.1X — roaming rápido en Enterprise |
| `00-0F-AC:5` | 802.1X con SHA-256. Exige PMF |
| `00-0F-AC:11` | 802.1X SHA-256 **Suite B** |
| `00-0F-AC:12` | 802.1X SHA-384 Suite B — es lo que anuncia **WPA3-Enterprise de 192 bits** |

El `:12` es relevante porque señala un despliegue endurecido: exige PMF, GCMP-256 y, en el modo de 192 bits del programa Wi-Fi CERTIFIED, **restringe los métodos EAP a los que usan certificados**. Un parque con `:12` no es vulnerable a downgrade a GTC, por construcción.

# La ficha de reconocimiento que sale de aquí

Antes de levantar nada, el operador debería poder rellenar esto —y el orden en que se usa cada campo está en [[15 - Playbook de ataque a WPA2]]:

1. **Método EAP** que se negocia de verdad, y los que los clientes anuncian en sus Nak.
2. **Identidad externa**: anónima o no. Si no lo es, la lista de cuentas ya es un entregable.
3. **Certificado del servidor**: emisor, CN, SAN, y si la CA es interna o pública.
4. **PMF**: `MFPR` del BSSID, que decide si se puede forzar el roaming.
5. **MAB**: si hay identidades que son direcciones MAC.
6. **Dispositivos con EAP-TLS** frente a dispositivos con PEAP: el BYOD suele ser el eslabón débil de una red por lo demás correcta.

> [!info]+ Fuentes de esta nota
> Números de método EAP: [IANA EAP Method Types](https://www.iana.org/assignments/eap-numbers/), registro consultado el 2026-12-16. Nombres de campo `eap.code`, `eap.type`, `eap.identity`, `eap.desired_type` y `eapol.*`: [Display Filter Reference · EAP](https://www.wireshark.org/docs/dfref/e/eap.html) y [· EAPOL](https://www.wireshark.org/docs/dfref/e/eapol.html). AKM `00-0F-AC:12` y el modo de 192 bits: especificación WPA3 de la [Wi-Fi Alliance](https://www.wi-fi.org/discover-wi-fi/security). TEAP: [RFC 7170](https://www.rfc-editor.org/rfc/rfc7170).
