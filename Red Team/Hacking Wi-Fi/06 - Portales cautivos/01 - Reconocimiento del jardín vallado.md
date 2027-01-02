---
tags:
  - Wi-Fi/Portales-Cautivos
  - Pentesting/Enumeracion
Descripción: "Cómo mapear qué deja pasar un portal antes de autenticar: barrido de puertos de salida, resolución externa, IPv6 y la lista de destinos permitidos"
Fecha de actualización: 2026-12-16
Nota previa: "[[00 - Anatomía de un portal cautivo]]"
Nota siguiente: "[[02 - Suplantación de MAC de un cliente autorizado]]"
Area: "[[Portales cautivos.base|Portales cautivos]]"
---

Todo bypass de portal empieza por el mismo inventario: <mark style="background: #ADCCFFA6;">qué protocolos, puertos y destinos atraviesan el portal sin autenticar</mark>. Ese inventario decide qué familia de ataque es viable, y hacerlo bien evita probar a ciegas durante horas.

# Paso 0 · Qué red es

```shell-session
$ ip addr show dev wlan0
$ ip route
$ cat /etc/resolv.conf
$ ip neigh
```

| Dato | Por qué importa |
| ---- | --------------- |
| Máscara de la subred | Cuántos clientes caben; si es /16, es una red de hotel grande |
| Gateway | Suele ser también el NAS que aplica el filtro |
| DNS asignado | Si es el gateway, la resolución está bajo su control |
| Tabla de vecinos | <mark style="background: #FFB86CA6;">Los clientes que ya están en la red: candidatos a suplantar</mark> |

El RFC 8910 define opciones de DHCP y de RA para que el propio portal se anuncie. Merece la pena mirarlas: dan la URL de la API del portal sin tener que navegar.

```shell-session
$ sudo dhclient -v wlan0 2>&1 | grep -i "captive\|option 114"
$ curl -s "$(ip route | awk '/default/{print $3}')/api/captive-portal" | head
```

# Paso 1 · DNS: lo que siempre está abierto

```shell-session
# ¿Resuelve el DNS asignado nombres externos arbitrarios?
$ dig +short google.com

# ¿Se puede usar un resolvedor externo? (clave para el túnel)
$ dig @1.1.1.1 +short google.com
$ dig @8.8.8.8 +short google.com

# ¿Resuelve nombres de un dominio que YO controlo? (prueba decisiva)
$ dig @1.1.1.1 +short prueba-$(date +%s).midominio.net
```

<mark style="background: #FF5582A6;">La tercera consulta es la que decide si hay túnel DNS</mark>. Si tu servidor autoritativo registra esa petición, existe un canal bidireccional hacia fuera sin autenticar, por lento que sea. Y si funciona contra `@1.1.1.1` —y no sólo contra el DNS del portal— el canal es además directo.

| Resultado | Significado |
| --------- | ----------- |
| Resuelve cualquier nombre con el DNS asignado | Túnel DNS viable, vía recursión del portal |
| Resuelve contra resolvedores externos | **53/udp abierto hacia fuera**: túnel directo |
| Sólo resuelve el dominio del portal | Portal bien configurado; túnel DNS cerrado |
| No resuelve nada | El portal usa DNS interceptado con respuestas fijas |

# Paso 2 · Barrido del egress

La forma correcta no es probar puertos contra Internet al azar, sino contra **un host propio que escuche en todos**:

```shell-session
# En tu VPS: redirigir todo el rango TCP a un único listener
$ sudo nft add table ip probe
$ sudo nft 'add chain ip probe pre { type nat hook prerouting priority -100 ; }'
$ sudo nft add rule ip probe pre tcp dport 1-65535 redirect to :9999
$ sudo ncat -lkv 9999
```

```shell-session
# Desde el cliente cautivo: barrido rápido de los puertos que importan
$ nmap -Pn -sT -p 21,22,25,53,80,110,123,143,443,465,587,993,995,1194,1723,4500,8080,8443 \
      --open mi-vps.example.com
```

| Puerto que pasa | Qué habilita |
| --------------- | ------------ |
| 53/udp, 53/tcp | Túnel DNS → [[04 - Túneles sobre lo que el portal deja pasar]] |
| 123/udp | Túnel NTP; raro pero existe |
| **443/tcp a cualquier destino** | Todo: el portal no está filtrando nada |
| 1194/udp, 500+4500/udp | VPN directa: el bypass más cómodo |
| 80 a destinos del jardín | Posible abuso del proxy del portal |

> [!important]+ Lo que el portal deja pasar sin ser un puerto
> **ICMP** se olvida sistemáticamente. Un `ping` que llegue a un host externo significa túnel ICMP posible:
> ```shell-session
> $ ping -c 3 -s 1400 mi-vps.example.com
> ```
> El `-s 1400` importa: algunos portales permiten ICMP pequeño y descartan el grande, y un túnel con carga útil de 56 bytes es inservible.

# Paso 3 · IPv6

```shell-session
$ ip -6 route
$ ping6 -c 3 2606:4700:4700::1111
$ curl -6 -s --max-time 10 https://ifconfig.co
$ dig -6 @2606:4700:4700::1111 +short google.com
```

<mark style="background: #8000E1A6;">Si hay conectividad IPv6 nativa y el portal sólo filtra IPv4, el bypass está completo antes de empezar</mark>. Es un hallazgo de severidad alta y una línea de informe: el control de acceso de la red de invitados no cubre IPv6.

# Paso 4 · El jardín vallado, dominio a dominio

```shell-session
# Qué nombres resuelven Y además responden HTTP sin autenticar
$ for h in portal.hotel.com www.paypal.com captive.apple.com \
           connectivitycheck.gstatic.com cdn.jsdelivr.net; do
    printf "%-35s " "$h"
    curl -s -o /dev/null -w "%{http_code}\n" --max-time 5 "http://$h/"
  done
```

Un `200` donde se esperaba un `302` al portal es un destino permitido. Dos usos:

| Destino permitido | Abuso |
| ----------------- | ----- |
| Una **CDN** (jsDelivr, Cloudflare, unpkg) | Si el filtro es por IP, se puede alojar un *relay* detrás de esa IP |
| Una pasarela de pago | Rara vez abusable; suele validar el `Host` |
| El propio portal | Superficie de aplicación web → [[05 - Ataques directos a la aplicación del portal]] |
| El resolvedor del operador | Túnel DNS por recursión |

<mark style="background: #FFB8EBA6;">La fila de la CDN es la interesante y la menos conocida</mark>: si el portal permite un rango de IP de Cloudflare entero, cualquier dominio detrás de Cloudflare —incluido uno del atacante— queda permitido. Es un fallo de diseño frecuente en portales que meten en el jardín las IP de las que cargan sus propios recursos.

# Paso 5 · Quién más está en la red

```shell-session
$ sudo arp-scan --localnet --interface=wlan0
$ sudo nmap -sn -PR 192.168.1.0/24
```

Cada host que responda es un candidato a suplantación de MAC. Lo que hay que anotar de cada uno:

| Dato | Para qué |
| ---- | -------- |
| MAC | El identificador que se va a copiar |
| IP | Hay que evitar la colisión |
| Fabricante (OUI) | Un Apple o un Samsung es un teléfono: se irá pronto |
| ¿Responde a ARP? | Si no, puede ser una entrada caducada y no un cliente real |

<mark style="background: #FFB86CA6;">El OUI dice cuánto durará la sesión robada</mark>: suplantar a un portátil fijo de recepción dura horas; suplantar a un teléfono que se marcha dura minutos. El procedimiento está en [[02 - Suplantación de MAC de un cliente autorizado]].

# Plantilla de resultados

| Comprobación | Resultado | Habilita |
| ------------ | --------- | -------- |
| DNS externo arbitrario | ☐ | Túnel DNS |
| ICMP a host externo | ☐ | Túnel ICMP |
| 443 libre a cualquier destino | ☐ | Nada que hacer: ya hay salida |
| IPv6 nativo | ☐ | Bypass completo |
| Clientes autorizados visibles | ☐ | Suplantación de MAC |
| Portal con formulario propio | ☐ | Ataque de aplicación |
| Jardín con rangos de CDN | ☐ | *Relay* detrás de IP permitida |

Rellenar esa tabla antes de tocar nada es lo que convierte el bypass en un procedimiento y no en una serie de intentos — y el procedimiento, con lo que habilita cada casilla, es [[09 - Playbook del bypass de portales cautivos]].

> [!info]+ Fuentes de esta nota
> Opción 114 de DHCP y la API de portal cautivo, de los [RFC 8910](https://www.rfc-editor.org/rfc/rfc8910.html) y [RFC 8908](https://www.rfc-editor.org/rfc/rfc8908.html). Técnica del *listener* único con redirección de todo el rango, adaptada del método descrito en [[03 - Egress filtering - por dónde se sale]]. Opciones de `nmap` (`-Pn -sT --open`) y de `arp-scan` (`--localnet`) verificadas contra sus respectivas páginas de manual.
