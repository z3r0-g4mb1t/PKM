---
tags:
  - Wi-Fi/Portales-Cautivos
  - Pentesting/Explotacion
Descripción: "El bypass de dos comandos: elegir bien a quién suplantar, resolver la colisión de IP y por qué la aleatorización de MAC hizo este ataque más fácil, no más difícil"
Fecha de actualización: 2026-12-16
Nota previa: "[[01 - Reconocimiento del jardín vallado]]"
Nota siguiente: "[[03 - Secuestro de la sesión de un cliente]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Si la autorización del portal se anota contra una dirección MAC, copiar esa dirección hereda la autorización. <mark style="background: #ADCCFFA6;">No hay criptografía que romper ni sesión que robar: la MAC es un campo de 6 bytes que el cliente escribe él mismo en cada trama</mark>.

Es el primer ataque que hay que probar y el que funciona en la mayoría de los despliegues comerciales.

# Procedimiento

```shell-session
$ sudo ip link set wlan0 down
$ sudo macchanger -m 3C:22:FB:A1:B2:C3 wlan0
$ sudo ip link set wlan0 up
$ sudo dhclient -v wlan0
```

```shell-session
# Alternativa sin macchanger
$ sudo ip link set dev wlan0 address 3C:22:FB:A1:B2:C3
```

Y la comprobación, que no es "¿tengo Internet?" sino "¿me redirige el portal?":

```shell-session
$ curl -s -o /dev/null -w "%{http_code} %{redirect_url}\n" http://neverssl.com/
```

| Respuesta | Lectura |
| --------- | ------- |
| `200` sin redirección | <mark style="background: #FFB86CA6;">Bypass conseguido</mark> |
| `302` al portal | La MAC no estaba autorizada, o el portal usa MAC + IP |
| `200` pero con el HTML del portal | Portal que no redirige, inyecta |

`neverssl.com` existe precisamente para esto: es HTTP plano y sin HSTS, así que no hay nada que impida ver la interceptación.

# A quién suplantar

No vale cualquier MAC de la red. La elección decide si el bypass dura cinco minutos o cinco horas:

| Candidato | Duración | Riesgo de colisión |
| --------- | -------- | ------------------ |
| **Impresora, TV, dispositivo fijo** | Horas o días | Bajo: tráfico escaso |
| Portátil de recepción | Horas | Medio |
| Teléfono de un cliente | Minutos | Alto: se mueve y vuelve |
| Dispositivo que acaba de irse | Lo que dure la sesión | **Ninguno** |

<mark style="background: #8000E1A6;">El candidato ideal es un dispositivo que estaba autorizado y ya no está presente</mark>: su sesión sigue abierta en el NAS y nadie va a competir por ella. Se detectan comparando dos barridos separados por unos minutos:

```shell-session
$ sudo arp-scan --localnet -I wlan0 | awk '{print $2}' | sort > t1.txt
$ sleep 300
$ sudo arp-scan --localnet -I wlan0 | awk '{print $2}' | sort > t2.txt
$ comm -23 t1.txt t2.txt   # estaban y ya no están
```

El OUI permite filtrar por tipo de dispositivo sin tener que verlo:

```shell-session
$ sudo arp-scan --localnet -I wlan0 | grep -iE "brother|hewlett|canon|epson|axis|raspberry"
```

Impresoras y cámaras son los mejores objetivos: están autorizadas, no se mueven y nadie las mira.

# El problema de la colisión de IP

Si el dispositivo legítimo sigue en la red y se copia su MAC, hay dos interfaces con la misma dirección en el mismo dominio de difusión. El resultado es tráfico que va a una o a otra de forma impredecible, y ambos se quedan sin conexión utilizable.

```mermaid
graph TD
    A["Dos hosts, misma MAC"] --> B["El AP tiene UNA entrada<br/>en su tabla de asociación"]
    B --> C["El último en asociarse<br/>expulsa al anterior"]
    C --> D["El legítimo reintenta<br/>y te expulsa a ti"]
    D --> E["Bucle de expulsión:<br/>ninguno funciona"]
```

<mark style="background: #FF5582A6;">Ese bucle es detectable y molesto</mark>: el usuario legítimo ve su Wi-Fi caerse una y otra vez, y es la forma más rápida de que alguien llame a soporte. Las salidas:

| Opción | Cómo |
| ------ | ---- |
| **Elegir un dispositivo ausente** | La buena; ver arriba |
| Usar otra IP que la del legítimo | Funciona si el portal sólo mira la MAC |
| Pedir IP por DHCP con otro `client-id` | A veces el servidor da otra dirección |
| Sacar al legítimo de la red | Deauth: ruidoso, y bloqueado por PMF |

Para forzar una IP distinta de la del dueño original:

```shell-session
$ sudo ip addr add 192.168.1.207/24 dev wlan0
$ sudo ip route add default via 192.168.1.1 dev wlan0
```

Si eso funciona, el portal **no** está correlacionando MAC con IP, y eso en sí es un hallazgo: significa que la sesión se identifica por un único campo falsificable.

# La ironía de la aleatorización de MAC

La aleatorización de MAC se introdujo para impedir el rastreo de dispositivos. <mark style="background: #FFB8EBA6;">Para el bypass de portales ha tenido el efecto contrario: lo ha hecho más fácil</mark>.

| Antes | Ahora |
| ----- | ----- |
| Una MAC con OUI reconocible por dispositivo | MAC aleatoria, bit local activado |
| Suplantarla destacaba si el OUI no casaba | Cualquier MAC es plausible |
| Los portales podían filtrar por OUI | Ya no: romperían a los clientes modernos |
| Las sesiones duraban | Un mismo dispositivo genera MAC nuevas |

Los portales ya no pueden aplicar heurísticas de OUI porque los clientes legítimos usan direcciones administradas localmente. <mark style="background: #8000E1A6;">Y como un mismo teléfono cambia de MAC entre visitas, los sistemas que limitan sesiones por dispositivo han tenido que relajarse</mark>. Una MAC aleatoria y plausible pasa hoy desapercibida donde antes no.

Para generar una que parezca una MAC aleatorizada de cliente moderno hay que activar el bit local (segundo bit menos significativo del primer octeto) y dejar a cero el de multidifusión:

```shell-session
$ printf '%02x:%02x:%02x:%02x:%02x:%02x\n' \
    $(( (RANDOM % 256 | 2) & 254 )) $((RANDOM%256)) $((RANDOM%256)) \
    $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256))
```

El `| 2` fija el bit local y el `& 254` limpia el de multidifusión. Una MAC sin el bit local y con un OUI inventado es, hoy, **más** sospechosa que una aleatoria bien formada.

# Cuándo no funciona

| Defensa | Efecto |
| ------- | ------ |
| Sesión ligada a **MAC + IP** | Hay que acertar ambas |
| Cookie de sesión en el navegador además de la MAC | La MAC abre el paso pero el portal reaparece |
| 802.1X en la red de invitados (MAB con certificado) | No hay bypass por MAC |
| Límite de dispositivos por cuenta, con detección de duplicados | El NAS detecta el bucle de reasociación |
| Portal con *heartbeat* desde un agente | Requiere software en el cliente |

La segunda es la más habitual en hoteles de cadena: la MAC te deja salir, pero cualquier petición HTTP sigue recibiendo el portal porque el estado está en una cookie. La solución entonces es capturar también esa cookie, lo que ya es [[03 - Secuestro de la sesión de un cliente]]. El orden completo de familias está en [[09 - Playbook del bypass de portales cautivos]].

# Qué reportar

| Hallazgo | Severidad típica |
| -------- | ---------------- |
| La autorización se identifica sólo por MAC | **Media**: acceso no autorizado a la red de invitados |
| No se correlaciona MAC con IP | Media |
| Las sesiones no caducan al desasociarse el cliente | **Media-alta**: sesiones heredables indefinidamente |
| El portal es la única barrera hacia la red interna | **Alta** → [[02 - Redes guest y portales cautivos]] |

La última es la que de verdad importa: <mark style="background: #FFB86CA6;">saltarse un portal de una cafetería es anecdótico; saltarse el de una red de invitados que comparte infraestructura con la corporativa no lo es</mark>. La recomendación va siempre en el mismo sentido: aislamiento de la VLAN de invitados, no portales más difíciles.

> [!info]+ Fuentes de esta nota
> Semántica de los bits de la dirección MAC (bit I/G y bit U/L) definida en [IEEE 802](https://standards.ieee.org/). Opciones `-m` de `macchanger` y `address` de `ip link` verificadas contra sus páginas de manual. `neverssl.com` es un servicio público mantenido para este fin. La relación entre aleatorización de MAC y portales se deduce del comportamiento documentado por Apple, Google y Microsoft en sus respectivas notas sobre direcciones privadas de Wi-Fi.

# Cuando la red tiene PMF

En una red con `MFPR=1` esto no funciona igual, y la razón es **SA Query**: cuando el AP recibe una petición de asociación de una MAC que ya tiene asociada, pregunta por el canal protegido existente si esa asociación sigue viva, y la respuesta válida del cliente real hace que rechace al suplantador → [[04 - Los límites reales de PMF]].

<mark style="background: #8000E1A6;">Contra una red con PMF el vector correcto es otro</mark>: autenticarse con credenciales propias bajo la MAC de la víctima para robar su tráfico pendiente, que es `CVE-2022-47522` → [[05 - MacStealer y el aislamiento que no aísla]].
