---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Post-Explotacion
Descripción: "El AP como objetivo: por qué comprometerlo es saltarse la segmentación, qué se extrae de su firmware y los cinco ficheros que hay que leer primero"
Fecha de actualización: 2026-12-16
Nota previa: "[[04 - DHCP starvation y ataques a la infraestructura]]"
Nota siguiente: "[[06 - Checklist y entregables del informe]]"
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

<mark style="background: #ADCCFFA6;">El AP es el único dispositivo que está, por definición, en todas las redes que separa</mark>: la de invitados, la corporativa, la de gestión. Comprometerlo no es un hallazgo de Wi-Fi: es saltarse la segmentación que el cliente cree tener.

Y es, además, el peor software del edificio.

# Por qué el firmware es malo

| Causa | Consecuencia |
| ----- | ------------ |
| Kernel Linux antiguo con `busybox` | Binarios sin ASLR, sin stack canaries |
| Interfaz web en C o PHP viejo sobre `lighttpd`/`uhttpd` | <mark style="background: #FFB86CA6;">Inyección de comandos real, no teórica</mark> |
| Se actualiza con el firmware completo | En la práctica, nunca |
| Credenciales y claves en texto plano | Todo lo de [[03 - Robo de PSK desde máquinas comprometidas]], multiplicado |
| Servicios de gestión del fabricante (TR-069) | Superficie que el cliente desconoce |

La última es la que sorprende: <mark style="background: #FF5582A6;">muchos AP de operador mantienen una conexión permanente con el ACS del proveedor por TR-069 (puerto 7547)</mark>, lo que es un canal de gestión remota que el cliente no controla y que ha sido vector de incidentes a escala.

# El camino hasta dentro

```mermaid
graph TD
    A["Acceso a la red"] --> B["¿Panel accesible?"]
    B -->|Sí| C["Credenciales por defecto<br/>o de la pegatina"]
    B -->|No desde invitados| D["¿Accesible desde<br/>la VLAN corporativa?"]
    C --> E["Configuración completa"]
    D --> E
    A --> F["¿CVE conocido<br/>del modelo?"]
    F --> G["Ejecución remota"]
    E --> H["PSK de TODOS los SSID<br/>+ secreto RADIUS"]
    G --> H
    H --> I["Pivote a la interna"]
```

## Identificar el modelo

```shell-session
$ curl -sI http://192.168.1.1/ | grep -iE "server|www-authenticate"
$ curl -s http://192.168.1.1/ | grep -ioE "<title>[^<]*</title>"
$ nmap -sV -p 80,443,7547,8080,22,23 192.168.1.1
```

| Pista | Qué revela |
| ----- | ---------- |
| Cabecera `Server:` | `lighttpd`, `uhttpd`, `GoAhead`, `mini_httpd` |
| `WWW-Authenticate: Basic realm="..."` | El `realm` suele llevar el modelo |
| Título de la página | Marca y a veces versión |
| **Puerto 7547 abierto** | TR-069 activo |
| El OUI del BSSID | El fabricante, de la captura |

<mark style="background: #8000E1A6;">El OUI del BSSID ya se tiene de la fase de reconocimiento</mark>, así que el modelo se puede buscar antes de tocar el dispositivo → [[02 - La base de datos del engagement]], columna `manuf`.

## Buscar el CVE

```shell-session
$ searchsploit "TP-Link Archer"
$ curl -s "https://services.nvd.nist.gov/rest/json/cves/2.0?keywordSearch=TP-Link+Archer+C7" \
      | jq -r '.vulnerabilities[].cve | "\(.id) \(.metrics.cvssMetricV31[0].cvssData.baseScore // "-") \(.descriptions[0].value[0:90])"' | head
```

> [!warning]+ Verificar el modelo **y la revisión de hardware**
> Los routers de consumo cambian de chipset entre revisiones del mismo nombre comercial. El caso canónico es el **TP-Link WN722N**: la v1 es Atheros y la v2 no, lo que cambia por completo sus capacidades.
>
> <mark style="background: #FF5582A6;">Un CVE que aplica a la v1 puede no aplicar a la v2 del mismo producto</mark>, y al revés. La revisión está en la pegatina y a veces en la interfaz web.

# Los cinco ficheros que hay que leer

Una vez dentro —por ejecución de comandos, por SSH, o extrayendo el firmware— el orden es éste:

| # | Fichero | Qué da |
| - | ------- | ------ |
| 1 | `/etc/config/wireless` (OpenWrt) | **`key` y `sae_password` de todos los SSID** |
| 2 | `/etc/freeradius/3.0/clients.conf` | **El secreto compartido del RADIUS** |
| 3 | `/etc/hostapd/hostapd.conf` | `wpa_passphrase`, configuración RSN completa |
| 4 | `/etc/config/network` | **VLAN, rutas: el mapa de la segmentación** |
| 5 | `/etc/shadow` | Hash de root del dispositivo |

```shell-session
$ cat /etc/config/wireless | grep -A 6 "config wifi-iface"
```

<mark style="background: #FFB86CA6;">El número 4 es el que convierte el hallazgo en crítico</mark>: la configuración de red dice qué VLAN existen, cuáles están puenteadas y si la de invitados tiene ruta hacia la corporativa. Es la prueba documental de la segmentación, o de su ausencia.

El número 2 merece insistencia: con el secreto compartido del RADIUS se puede levantar un NAS falso y preguntarle cosas al RADIUS legítimo, o descifrar los atributos de los paquetes capturados. Es un salto de categoría respecto a tener la PSK.

# Extraer el firmware sin tocar el dispositivo

Cuando el fabricante publica las imágenes, se analiza en casa:

```shell-session
$ binwalk -e firmware.bin
$ binwalk -Me firmware.bin        # extracción recursiva
```

```shell-session
# Buscar credenciales y claves en el sistema de ficheros extraído
$ grep -rinE "password|passwd|secret|private.?key" _firmware.bin.extracted/squashfs-root/etc/ 2>/dev/null
$ find _firmware.bin.extracted -name "*.pem" -o -name "*.key" -o -name "shadow"
```

| Qué se encuentra | Frecuencia |
| ---------------- | ---------- |
| Cuentas de soporte con contraseña fija | Frecuente en equipo de operador |
| **Clave privada del certificado HTTPS**, idéntica en todas las unidades | Muy frecuente |
| Scripts de arranque con credenciales | Frecuente |
| Binarios con el CGI vulnerable, para analizar | Siempre |

<mark style="background: #8000E1A6;">La clave privada compartida entre todas las unidades del modelo es el hallazgo clásico</mark>: significa que el HTTPS del panel no protege de nada, porque cualquiera con una unidad del mismo modelo tiene la clave.

> [!danger]+ Alcance: esto puede dejar la red sin servicio
> Escribir en el firmware, reiniciar el dispositivo o explotar un desbordamiento mal medido **tira el AP**, y con él la red de todo el edificio. La enumeración (versión, puertos, credenciales por defecto, lectura de configuración) es razonablemente segura; la explotación no.
>
> Requiere una ventana acordada y un procedimiento de recuperación —quién tiene acceso físico, dónde está la copia de la configuración— antes de empezar.

# El pivote

```mermaid
graph LR
    A["AP comprometido"] --> B["Está en la VLAN<br/>de invitados"]
    A --> C["Está en la VLAN<br/>de gestión"]
    A --> D["Está en la VLAN<br/>corporativa"]
    B --> E["El atacante tiene<br/>las tres"]
    C --> E
    D --> E
```

| Desde el AP | Se alcanza |
| ----------- | ---------- |
| La VLAN de gestión | Conmutadores, controlador, otros AP |
| El controlador inalámbrico | **Todos** los AP del parque a la vez |
| El RADIUS | El directorio, indirectamente |
| La red corporativa | Si el puenteado es laxo |

<mark style="background: #FF5582A6;">Si hay controlador, comprometer un AP suele dar el controlador, y el controlador da todos los AP</mark>. Ése es el peor escenario y el que justifica que la VLAN de gestión esté separada de verdad.

# Qué reportar

| Hallazgo | Severidad |
| -------- | --------- |
| Panel accesible desde la red de invitados | **Alta** |
| Credenciales por defecto | **Alta** |
| Firmware con CVE conocido sin parchear | Alta-Crítica |
| Clave privada HTTPS compartida entre unidades | Media |
| TR-069 activo hacia el ACS del operador | Media: canal fuera del control del cliente |
| VLAN de gestión alcanzable desde invitados | **Crítica** |

La recomendación central es siempre la misma y es organizativa, no técnica: <mark style="background: #FFB8EBA6;">la interfaz de gestión de la infraestructura no debe ser alcanzable desde ninguna red de usuario</mark>, ni invitados ni corporativa. El resto son parches.

> [!info]+ Fuentes de esta nota
> Rutas de configuración de OpenWrt (`/etc/config/wireless`, `/etc/config/network`), de la [documentación de OpenWrt](https://openwrt.org/docs/guide-user/network/wifi/basic). `clients.conf` y el secreto compartido, de la documentación de FreeRADIUS. Puerto 7547 y el protocolo de gestión TR-069: especificación [TR-069 del Broadband Forum](https://www.broadband-forum.org/technical/download/TR-069.pdf). Opciones `-e` y `-Me` de `binwalk`, de su propia ayuda. La diferencia de chipset entre revisiones del TP-Link WN722N está documentada en el README de [`vanhoefm/dragondrain-and-time`](https://github.com/vanhoefm/dragondrain-and-time), que la señala explícitamente. API de NVD v2.0 para la consulta de CVE: [NVD](https://nvd.nist.gov/developers/vulnerabilities).
