---
tags:
  - Wi-Fi/Portales-Cautivos
  - Pentesting/Explotacion
Descripción: "Cuando la MAC no basta: robar la cookie de sesión del portal por ARP poisoning o desde el aire, y por qué en una red abierta esto es trivial"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - Suplantación de MAC de un cliente autorizado]]"
Nota siguiente: "[[04 - Túneles sobre lo que el portal deja pasar]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Muchos portales no guardan el estado sólo en el NAS: lo guardan también en una **cookie** del navegador del cliente. Copiar la MAC abre el cortafuegos, pero cualquier petición HTTP sigue recibiendo el portal porque falta la cookie. <mark style="background: #ADCCFFA6;">En ese caso el objetivo deja de ser la dirección y pasa a ser la sesión</mark>.

# Por qué una red abierta lo regala

El dato que decide todo: en una red **abierta**, el tráfico 802.11 no está cifrado en absoluto. Cualquiera en modo monitor lo lee sin estar asociado.

| Tipo de red de invitados | ¿Se puede leer el tráfico ajeno? |
| ------------------------ | -------------------------------- |
| **Abierta** | **Sí**: directamente, en modo monitor |
| **OWE** | No sin ser extremo del DH → [[09 - Reconocimiento y suplantación de OWE]] |
| WPA2-PSK con clave pública (la del cartel) | **Sí**, si se captura el handshake de esa estación |
| WPA2-PSK con aislamiento de clientes | Sí en el aire; no por la red |
| WPA3-SAE | No: PMK distinto por sesión |

<mark style="background: #FF5582A6;">La fila de WPA2 con clave pública es la que la gente no espera</mark>: que la red esté "cifrada" no protege a los clientes entre sí cuando todos comparten la contraseña. Con el handshake de una estación capturado y la PSK conocida, su tráfico se descifra:

```shell-session
$ airdecap-ng -e "HotelGuest" -p "bienvenido2026" captura.cap
```

Eso produce un `captura-dec.cap` con el tráfico en claro. La cookie del portal está ahí.

# Capturar la cookie desde el aire

```shell-session
$ sudo airmon-ng start wlan0
$ sudo airodump-ng -c 6 --bssid AA:BB:CC:DD:EE:FF -w sesion wlan0mon
```

```shell-session
# Extraer cookies de las peticiones HTTP capturadas
$ tshark -r sesion-01.cap -Y 'http.cookie' \
      -T fields -e ip.src -e http.host -e http.cookie
```

<mark style="background: #8000E1A6;">Si el portal usa HTTP plano para su página de estado —y muchos lo hacen, porque es lo que el cliente pide antes de tener conexión— la cookie viaja en claro</mark>. Entonces el ataque es: copiar la MAC, inyectar la cookie y navegar.

```shell-session
$ curl -s -H "Cookie: UAMSESSION=a3f9...;" http://1.1.1.1/status
```

# ARP poisoning: la vía desde dentro

Cuando el tráfico no se puede leer desde el aire (OWE, o aislamiento), queda ponerse en medio a nivel de red. Esto requiere estar ya asociado, aunque sin autenticar:

```shell-session
$ sudo sysctl -w net.ipv4.ip_forward=1
$ sudo bettercap -iface wlan0 \
      -eval "set arp.spoof.targets 192.168.1.50; arp.spoof on; net.sniff on"
```

| Lo que se consigue | Nota |
| ------------------ | ---- |
| El tráfico del objetivo pasa por ti | Incluida su sesión con el portal |
| Las cookies del portal, si va por HTTP | Lo habitual en la página de estado |
| Visibilidad de su navegación | Limitada por TLS → [[06 - Del AP hostil al MITM]] |

> [!danger]+ Esto degrada activamente la red de un tercero
> El ARP poisoning redirige el tráfico de un usuario real. Si el reenvío falla, esa persona se queda sin conexión. En una red de invitados de un hospital o un aeropuerto eso puede tener consecuencias que exceden con mucho el alcance de una auditoría.
>
> <mark style="background: #FF5582A6;">Requiere autorización explícita y, en la práctica, acordar a qué clientes se puede afectar</mark>. La suplantación de MAC de un dispositivo ausente no tiene esta pega, y por eso se prueba antes.

El tratamiento completo del ARP poisoning —detección, mitigación con *dynamic ARP inspection*, y las variantes— está en [[01 - ARP poisoning]].

# El atajo que suelen tener los portales

Antes de montar nada, conviene probar los fallos de implementación del propio portal. Son sorprendentemente comunes:

| Prueba | Qué revela |
| ------ | ---------- |
| Reenviar la petición de "logout" de otro cliente | Si el portal identifica la sesión por un parámetro de la URL |
| Cambiar el parámetro `mac=` o `uamip=` de la URL del portal | Si el portal confía en lo que le manda el cliente |
| Pedir `/status` con la MAC de otro en una cabecera | Si el NAS pasa la MAC como cabecera y no la valida |
| Repetir una petición de autorización ya usada | Si no hay protección contra reproducción |

<mark style="background: #FFB8EBA6;">La segunda es el clásico de los portales basados en UAM</mark>: el NAS redirige al portal añadiendo parámetros como `uamip`, `uamport`, `mac` y `challenge`, y algunos portales usan el `mac` recibido como identidad sin volver a comprobarlo contra el NAS. Cambiarlo por la MAC de un cliente autorizado puede autorizar esa MAC desde la tuya.

```http
GET /login?res=notyet&uamip=192.168.182.1&uamport=3990&mac=3C-22-FB-A1-B2-C3&challenge=9a1f... HTTP/1.1
Host: portal.hotel.com
```

Cada parámetro de esa URL es un campo a manipular. El tratamiento sistemático de ese tipo de fallo está en [[09 - Bypass de autenticación - modificación de parámetros]].

# Las cookies que importan

| Portal / software | Cookie típica |
| ----------------- | ------------- |
| CoovaChilli / ChilliSpot | `UAMSESSION`, y los parámetros `uamip`/`challenge` |
| pfSense Captive Portal | `PHPSESSID` del portal |
| Aruba ClearPass | Cookie de sesión del *guest* |
| Portales de router doméstico | A menudo ninguna: sólo la MAC |

No hay que fiarse de la lista: <mark style="background: #FFB86CA6;">lo correcto es capturar la sesión de un cliente que acaba de autenticarse y ver qué cambia</mark>. Esa es la diferencia entre adivinar y auditar.

# Defensas que lo cierran

| Medida | Efecto |
| ------ | ------ |
| **Portal sólo por HTTPS**, con HSTS | La cookie no viaja en claro |
| Cookie con `Secure`, `HttpOnly` y `SameSite` | Reduce el robo por otras vías |
| Vincular la sesión a MAC **y** a IP | Obliga a acertar las dos |
| **Aislamiento de clientes** en el AP | Mata el ARP poisoning de raíz |
| OWE en vez de red abierta | Cifra el aire → [[08 - OWE - la arquitectura de Enhanced Open]] |
| *Dynamic ARP Inspection* en el conmutador | Detecta el envenenamiento |

La combinación que de verdad resuelve es **OWE más aislamiento de clientes**: el aire queda cifrado por sesión y la red local deja de ser un dominio de difusión compartido. Es la recomendación que hay que escribir, y casi ningún hotel la tiene.

> [!info]+ Fuentes de esta nota
> Parámetros `uamip`, `uamport`, `mac` y `challenge` de la redirección UAM, de la documentación de [CoovaChilli](https://coova.github.io/). Uso de `airdecap-ng` con `-e` y `-p`, de la [documentación de Aircrack-ng](https://www.aircrack-ng.org/doku.php?id=airdecap-ng). Módulos `arp.spoof` y `net.sniff` de `bettercap`, de su [documentación de módulos](https://www.bettercap.org/modules/), recogida en [[00 - bettercap - suite de MITM]]. Filtro `http.cookie` verificado en la Display Filter Reference de Wireshark.
