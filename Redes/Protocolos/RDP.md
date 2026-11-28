---
tags:
  - Redes
  - Protocolos
  - Windows
Descripción: "RDP de 0: acceso gráfico a Windows, las capas de seguridad (Standard/TLS/CredSSP-NLA), exposición de credenciales y la familia BlueKeep"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`RDP` (*Remote Desktop Protocol*) es el protocolo de Microsoft para acceso remoto **gráfico** a escritorios Windows</mark>. Escucha en **`TCP/3389`** y transmite pantalla, teclado y ratón entre cliente y servidor. Por debajo multiplexa canales (vídeo, portapapeles, impresoras, unidades redirigidas) sobre una conexión que puede ir cifrada de varias maneras — y *cómo* se cifra y autentica es justo lo que decide su seguridad.

# Las capas de seguridad (de insegura a segura)

RDP puede negociar tres esquemas, y distinguirlos es clave al enumerar:

| Capa | Qué hace | Problema |
| - | - | - |
| **RDP Standard Security** | Cifrado RC4 propietario, sin autenticar el servidor | <mark style="background: #FF5582A6;">MITM trivial, RC4 roto</mark>; legado |
| **TLS/SSL** | El canal va sobre TLS (como HTTPS) | Mejor, pero el server se autentica con un cert a menudo autofirmado |
| **CredSSP + NLA** | *Network Level Authentication*: autentica **antes** de crear la sesión | El estándar seguro hoy |

## NLA y CredSSP: por qué importan

<mark style="background: #FFB8EBA6;">`NLA` (*Network Level Authentication*) exige que el cliente se autentique **antes** de que el servidor cree la sesión gráfica</mark>. Se apoya en **CredSSP** (*Credential Security Support Provider*), que transporta las credenciales vía SPNEGO (NTLM/Kerberos). Dos consecuencias:

- **Defensa**: sin NLA, el servidor crea la sesión (consume recursos, ejecuta código de login) antes de autenticar → es lo que hacía explotable a BlueKeep. Con NLA, el preauth queda cortado.
- **Ataque**: NLA habilita el **Pass-the-Hash** por RDP mediante *Restricted Admin mode* (CredSSP acepta el hash sin la contraseña en claro), a costa de no enviar credenciales reutilizables al host — ver [[07 - Ataque a RDP]].

# Exposición de credenciales

RDP mueve credenciales y su manejo tiene fugas clásicas:

- Sin *Restricted Admin*, al conectar **dejas tus credenciales en memoria del host remoto** (LSASS) → si está comprometido, te las roban.
- El cliente guarda una **bitmap cache** (`bcache*.bmc`) con fragmentos de las pantallas vistas — reconstruibles en forense.
- La sesión de otro usuario se puede **secuestrar** (`tscon`) desde SYSTEM sin su contraseña.

# Vulnerabilidades históricas

<mark style="background: #FFB86CA6;">RDP arrastra fallos críticos y *wormables*</mark>:

- **BlueKeep** ([CVE-2019-0708](https://nvd.nist.gov/vuln/detail/CVE-2019-0708)) — *use-after-free* **preauth** en Windows XP/7/Server 2003-2008 R2 → RCE *wormable* (como WannaCry con SMB). Afecta a sistemas **sin NLA**.
- **DejaBlue** (CVE-2019-1181/1182) — familia relacionada en versiones más nuevas.
- **MS12-020** — un DoS de RDP de 2012 (ojo: el NSE `rdp-vuln-ms12-020` comprueba *esto*, **no** BlueKeep).

# Relevancia ofensiva

RDP es objetivo de enumeración (NLA, dominio/hostname vía `rdp-ntlm-info`), *password spraying* (con cuidado del lockout), Pass-the-Hash (Restricted Admin), secuestro de sesión y CVEs sin parchear. Expuesto a Internet es un blanco número uno del *ransomware*. La enumeración se trata junto a WinRM y WMI en [[16 - Gestión remota Windows]]; el ataque en [[07 - Ataque a RDP]].

> [!info]+ Fuentes
> - [MS-RDPBCGR] (especificación RDP de Microsoft), [CVE-2019-0708](https://nvd.nist.gov/vuln/detail/CVE-2019-0708) (BlueKeep).
