---
tags:
  - Wi-Fi/Operativa
  - Pentesting/Post-Explotacion
Descripción: "El atajo que salta toda la criptografía: sacar la PSK y los perfiles 802.1X de Windows, Linux, macOS y Android desde un equipo ya comprometido"
Fecha de actualización: 2026-12-16
Nota previa: "[[02 - La base de datos del engagement]]"
Nota siguiente: "[[04 - DHCP starvation y ataques a la infraestructura]]"
Area: "[[Operativa de campo.base|Operativa de campo]]"
---

<mark style="background: #ADCCFFA6;">Ningún ataque criptográfico compite con leer la contraseña de un fichero</mark>. Si hay un equipo comprometido en el engagement —y en un red team normalmente lo hay antes de llegar al Wi-Fi—, la PSK está ahí, en claro, y a menudo sin necesidad de privilegios de administrador.

Es la primera pregunta que hay que hacerse antes de montar un diccionario.

# Windows: `netsh`, sin privilegios

```powershell
PS> netsh wlan show profiles
PS> netsh wlan show profile name="CorpWiFi" key=clear
```

La salida trae la contraseña en el campo **`Key Content`**:

```text
Security settings
    Authentication         : WPA2-Personal
    Cipher                 : CCMP
    Security key           : Present
    Key Content            : Verano2026!
```

> [!danger]+ Esto **no** requiere ser administrador
> Un usuario sin privilegios puede leer la PSK de los perfiles de su propio contexto. No es una vulnerabilidad: es el diseño, porque el usuario necesita poder ver la red que él mismo configuró.
>
> <mark style="background: #FF5582A6;">La consecuencia es que una PSK compartida en una empresa está comprometida en cuanto un solo portátil lo está</mark>, y por cualquier usuario de ese portátil. Es el argumento técnico que justifica pasar a 802.1X, y hay que escribirlo así en el informe.

Para sacarlo todo de una vez, exportando los perfiles con las claves:

```powershell
PS> netsh wlan export profile key=clear folder=C:\Users\Public\
```

Eso deja un XML por red, con el elemento `<keyMaterial>` en claro. Para leerlo sin la consola:

```powershell
PS> Select-String -Path "C:\Users\Public\*.xml" -Pattern "keyMaterial|<name>"
```

| Qué más hay en el XML | Valor |
| --------------------- | ----- |
| `<authentication>` | `WPA2PSK`, `WPA3SAE`, `WPA2`… |
| `<name>` y `<SSID>` | El SSID, incluso si está oculto |
| `<nonBroadcast>` | **Si la red es oculta**: objetivo de evil twin |
| `<EAPConfig>` | Toda la configuración 802.1X |

<mark style="background: #FFB86CA6;">El `<EAPConfig>` es el hallazgo serio en un entorno corporativo</mark>: dice qué método EAP se usa, si se valida el certificado del servidor, qué CA se espera y si hay `domain_suffix_match`. Un perfil con la validación desactivada es la confirmación de que el evil twin Enterprise funcionará → [[08 - WPA2-Enterprise, evil twin y robo de credenciales]].

```powershell
PS> Select-String -Path "C:\Users\Public\*.xml" -Pattern "ServerValidation|TrustedRootCA|PerformServerValidation"
```

# Linux: ficheros de texto

```shell-session
$ sudo grep -rh "^psk=\|^ssid=" /etc/NetworkManager/system-connections/
$ sudo cat /etc/NetworkManager/system-connections/CorpWiFi.nmconnection
```

| Ruta | Gestor |
| ---- | ------ |
| `/etc/NetworkManager/system-connections/*.nmconnection` | NetworkManager |
| `/etc/wpa_supplicant/wpa_supplicant.conf` | `wpa_supplicant` directo |
| `/etc/netplan/*.yaml` | Netplan (Ubuntu Server) |
| `~/.config/iwd/` y `/var/lib/iwd/` | `iwd` |

Los ficheros de NetworkManager son `root:root 0600`, así que aquí **sí** hace falta privilegio. Sin él queda preguntar al propio demonio:

```shell-session
$ nmcli --show-secrets connection show "CorpWiFi" | grep psk
```

Eso funciona si el usuario tiene permiso en `polkit` para leer secretos, que es lo habitual en un escritorio.

# macOS: el llavero

```shell-session
$ security find-generic-password -ga "CorpWiFi" 2>&1 | grep password
```

<mark style="background: #FFB8EBA6;">Esto **sí** pide la contraseña del usuario o del llavero</mark>, con un diálogo gráfico. En un acceso remoto sin sesión interactiva no sirve, y lanzar el diálogo avisa al usuario. Las redes conocidas, sin contraseña, se listan con:

```shell-session
$ /System/Library/PrivateFrameworks/Apple80211.framework/Versions/Current/Resources/airport -s
$ defaults read /Library/Preferences/SystemConfiguration/com.apple.airport.preferences.plist
```

El `plist` da la lista de redes recordadas —la PNL— sin tocar el llavero, que es material de reconocimiento aunque no traiga claves.

# Android y iOS

| Sistema | Dónde | Requisito |
| ------- | ----- | --------- |
| Android < 10 | `/data/misc/wifi/wpa_supplicant.conf` | **root** |
| Android ≥ 10 | `/data/misc/apexdata/com.android.wifi/WifiConfigStore.xml` | **root** |
| Android ≥ 10, interfaz | Ajustes → red → compartir → **código QR con la clave** | Desbloqueo del dispositivo |
| iOS | Llavero del sistema | *Jailbreak*, o iOS 16+ con Face ID |

<mark style="background: #8000E1A6;">La fila del código QR es la vía práctica en un engagement físico</mark>: Android genera un QR que contiene la PSK en claro, en formato `WIFI:T:WPA;S:<ssid>;P:<clave>;;`, y basta con un segundo de acceso al teléfono desbloqueado de alguien para fotografiarlo.

# Qué hacer con lo obtenido

```mermaid
graph TD
    A["PSK en claro"] --> B["¿Es la red corporativa?"]
    B -->|Sí| C["Acceso directo:<br/>no hace falta atacar nada"]
    B -->|No| D["¿Es un SSID oculto?"]
    D -->|Sí| E["Evil twin con la clave:<br/>los clientes se asocian de verdad"]
    A --> F["Reutilización:<br/>probarla en otros servicios"]
    A --> G["Patrón de la política:<br/>¿Verano2026 sugiere Otono2026?"]
```

| Uso | Nota |
| --- | ---- |
| Acceso a la red | Lo obvio |
| **Evil twin con la clave real** | El cliente completa el 4-way y se asocia de verdad |
| Descifrar capturas anteriores | `airdecap-ng -e SSID -p clave` |
| Generar un diccionario dirigido | El patrón de una revela las demás |
| Comprobar reutilización | En VPN, correo, paneles |

La segunda es la que más gente pasa por alto: <mark style="background: #FFB86CA6;">conociendo la PSK, el evil twin deja de ser una captura de medio handshake y pasa a ser un MITM completo</mark>, porque el cliente se asocia correctamente y sale a Internet por ti. Eso convierte el ataque de [[02 - Evil twin contra WPA2-PSK]] en el de [[06 - Del AP hostil al MITM]].

# El secreto del RADIUS

En un equipo que sea el propio AP o el controlador, hay algo más valioso que la PSK:

| Fichero | Contiene |
| ------- | -------- |
| `/etc/config/wireless` (OpenWrt) | `key` y `sae_password` de todos los SSID |
| `/etc/hostapd/hostapd.conf` | `wpa_passphrase`, `sae_password`, `radius_client_addr` |
| `/etc/freeradius/3.0/clients.conf` | **El secreto compartido del RADIUS** |
| `/tmp/chilli.conf` | Secreto del portal cautivo |

<mark style="background: #FF5582A6;">El secreto compartido del RADIUS permite montar un NAS falso y hablar con el RADIUS legítimo</mark>, lo que es mucho más que acceso a la Wi-Fi. El camino hasta ahí está en [[05 - Firmware de router y el salto al dispositivo]].

# Qué reportar

| Hallazgo | Severidad |
| -------- | --------- |
| PSK legible por usuario sin privilegios en Windows | **Media**: la clave compartida no es un secreto |
| Perfil 802.1X **sin validación de servidor** | **Alta**: habilita el robo de credenciales de dominio |
| PSK reutilizada en otros servicios | Alta |
| El mismo perfil en equipos personales | Media: la clave sale del perímetro |
| Secreto del RADIUS accesible | **Crítica** |

La segunda es la que hay que buscar activamente aunque nadie la pida: <mark style="background: #8000E1A6;">el `<EAPConfig>` del perfil exportado dice, en texto, si el cliente va a caer en un evil twin</mark>, y comprobarlo cuesta un `Select-String`.

> [!info]+ Fuentes de esta nota
> Sintaxis de `netsh wlan show profile key=clear` y `netsh wlan export profile`, y los elementos `keyMaterial`, `nonBroadcast` y `EAPConfig` del esquema de perfil inalámbrico, de la documentación de Microsoft sobre el [WLAN profile schema](https://learn.microsoft.com/en-us/windows/win32/nativewifi/wlan-profileschema-schema). Rutas de NetworkManager y formato `.nmconnection`, de la [documentación de NetworkManager](https://networkmanager.dev/docs/). `security find-generic-password` y el `plist` de `com.apple.airport.preferences`, de la documentación de Apple. Formato del código QR de Wi-Fi (`WIFI:T:...;S:...;P:...;;`), de la especificación de ZXing adoptada por Android. Directivas de `hostapd` y de FreeRADIUS, de sus respectivos ficheros de configuración de ejemplo.
