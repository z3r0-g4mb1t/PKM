---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "Punto de partida del assumed breach: una IP en la red interna y sin credenciales — qué se saca del DNS, del broadcast y de Kerberos antes de tener nada"
Fecha de actualización: 2026-12-26
Nota previa: "[[08 - Reconocimiento y enumeración externa]]"
Nota siguiente: "[[10 - Enumeración de controles de seguridad]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---

Punto de partida del *assumed breach*: una IP en la red interna, **sin credenciales todavía**. Esta fase dibuja el terreno haciendo <mark style="background: #FFB8EBA6;">el menor ruido posible</mark>, porque aún no tienes nada que perder y sí una posición que quemar. El orden correcto es pasivo → DNS → barrido → Kerberos, y casi todo el mundo se salta el segundo paso, que es el más barato y el más informativo.

# Pasivo primero: escuchar el segmento

Con `Responder` en modo análisis observas el tráfico *broadcast* (ARP, mDNS, LLMNR, NBT-NS) sin emitir un solo paquete dirigido:

```shell-session
$ sudo responder -I ens224 -A
```

<mark style="background: #ADCCFFA6;">El flag `-A` pone Responder en modo *analyze*: registra las peticiones pero **no responde**</mark> ([[00 - Responder - envenenadores y servidores, dos mitades distintas|Responder]]). En diez minutos te dice qué hosts hay, qué nombres buscan (los fallos de resolución son candidatos a envenenar más tarde, [[21 - Envenenamiento LLMNR y NBT-NS]]) y, a menudo, el nombre NetBIOS del dominio. Cero huella dirigida.

# El DNS del dominio te lo cuenta casi todo

Este es el paso que se salta todo el mundo. <mark style="background: #FF5582A6;">Un dominio de AD **publica su propia topología en DNS** mediante registros `SRV`</mark>: el servicio `Net Logon` de cada DC registra dónde está, qué rol tiene y a qué sitio pertenece. Si puedes consultar el DNS del dominio —y en una red interna casi siempre puedes—, no necesitas escanear nada para localizar los DC.

| Registro `SRV` | Qué localiza |
| --- | --- |
| `_ldap._tcp.dc._msdcs.<dominio>` | **Cualquier DC** del dominio |
| `_kerberos._tcp.dc._msdcs.<dominio>` | Un DC que corre el servicio KDC |
| `_ldap._tcp.pdc._msdcs.<dominio>` | El **PDC Emulator** — lo registra solo él |
| `_ldap._tcp.gc._msdcs.<bosque>` | Un **Global Catalog** del bosque (ojo: nombre de *bosque*, no de dominio) |
| `_ldap._tcp.<sitio>._sites.dc._msdcs.<dominio>` | Los DC de un **sitio** concreto |

```shell-session
$ dig +short SRV _ldap._tcp.dc._msdcs.inlanefreight.local @172.16.5.5
$ dig +short SRV _ldap._tcp.pdc._msdcs.inlanefreight.local @172.16.5.5
$ nslookup -type=SRV _ldap._tcp.dc._msdcs.inlanefreight.local 172.16.5.5
```

Por qué importa cada uno, más allá de "localizar el DC":

- <mark style="background: #FFB86CA6;">El **PDC Emulator** es el DC que importa en varios ataques</mark>: es donde corre `SDProp` (la reaplicación de `AdminSDHolder`, [[01 - Descriptores de seguridad de objetos de AD]]) y es el único cuyo `badPwdCount` es autoritativo, lo que condiciona el *password spraying* ([[27 - Password Spraying interno]]).
- El **Global Catalog** (3268/3269) responde consultas de **todo el bosque**, no solo del dominio. Enumerar contra el GC te da objetos de dominios hermanos sin tocar sus DC.
- Los registros **de sitio** te dibujan la geografía de la red: qué DC es "local" a dónde, y por tanto cuál puedes consultar sin que el tráfico cruce un enlace vigilado.

> [!important]+ Si el DNS no responde, ya has aprendido algo
> Que una zona `_msdcs` no se deje consultar desde tu posición indica segmentación o un resolver restringido — información útil de por sí. Y si el DNS **sí** responde a transferencias de zona o permite volcar la zona ADIDNS, tienes el inventario de hosts completo sin un escaneo ([[50 - Configuraciones erróneas varias]]).

# Barrido activo, lo justo

```shell-session
$ fping -asgq 172.16.5.0/23
$ nxc smb 172.16.5.0/23
```

<mark style="background: #FF5582A6;">`nxc smb <rango>` es el caballo de batalla</mark> ([[00 - NetExec - qué es y la gramática de una invocación|NetExec]]): en una línea da hostname, dominio, versión de SO y las dos banderas que deciden si hay *relay*. Lo que devuelve se lee así:

```text
SMB  172.16.5.5   445  DC01  [*] Windows Server 2022 Build 20348 x64 (name:DC01) (domain:inlanefreight.local) (signing:True) (SMBv1:False)
SMB  172.16.5.25  445  MS01  [*] Windows Server 2019 Build 17763 x64 (name:MS01) (domain:inlanefreight.local) (signing:False) (SMBv1:False)
```

`signing:True` en el DC es lo normal (los DC la exigen siempre). <mark style="background: #8000E1A6;">`signing:False` en `MS01` es el hallazgo</mark>: ese host es un destino válido de NTLM relay ([[23 - NTLM Relay]]). Esa columna es, en la práctica, tu lista de objetivos de relay. Y recuerda que desde Windows 11 24H2 y Server 2025 la firma SMB es obligatoria por defecto, así que un `signing:False` señala además un sistema más antiguo o reconfigurado a mano.

# Enumerar usuarios sin credenciales

Tres vías, de menos a más ruido:

**1. Sesión nula y RID cycling.** Si queda una sesión nula o `guest` habilitado, se enumeran los principales recorriendo RID:

```shell-session
$ nxc smb 172.16.5.5 -u '' -p '' --rid-brute 4000
$ rpcclient -U "" -N 172.16.5.5 -c "enumdomusers"
$ enum4linux-ng -A 172.16.5.5
```

**2. Bind LDAP anónimo.** Si el DC lo permite, se vuelca medio directorio sin autenticarse — tiene nota propia: [[17 - Bind anónimo y enumeración sin credenciales]].

**3. Kerberos.** Con una lista de nombres candidatos (del recon externo, [[08 - Reconocimiento y enumeración externa]]), [[00 - Kerbrute - el oráculo de Kerberos y userenum|`Kerbrute`]] valida cuáles existen **sin probar contraseñas**:

```shell-session
$ kerbrute userenum -d INLANEFREIGHT.LOCAL --dc 172.16.5.5 usernames.txt
```

El oráculo es la respuesta del KDC al `AS-REQ`: si la cuenta **no existe**, devuelve `KDC_ERR_C_PRINCIPAL_UNKNOWN`; si **existe**, devuelve `KDC_ERR_PREAUTH_REQUIRED` (porque pide el timestamp cifrado que Kerbrute no manda). <mark style="background: #ADCCFFA6;">Dos errores distintos para dos realidades distintas: eso es un oráculo de enumeración</mark>, y es inherente al protocolo, no un bug configurable.

> [!warning]+ Lo que ve el defensor, con los códigos exactos
> Kerbrute **no** genera `4625` (no hay intento de logon), pero no es invisible: deja `4768` en el DC con el código de resultado **`0x6`** (*Client not found in Kerberos database*) por cada usuario inexistente y **`0x19`** (*Additional pre-authentication required*) por cada uno válido. <mark style="background: #FFB8EBA6;">Cientos de `4768` con `0x6` desde una sola IP en pocos segundos es una firma difícil de confundir</mark>, y `Microsoft Defender for Identity` tiene detección dedicada para el reconocimiento de usuarios.
> 
> Matiz que conviene tener claro para no buscar donde no es: Microsoft documenta que el `4768` **no se genera** para los códigos `0x10` y `0x18` — una contraseña incorrecta produce **`4771`**, no `4768`. Por eso la enumeración de usuarios y el spraying se cazan con eventos distintos. Otros códigos útiles al leer logs: `0x12` *KDC_ERR_CLIENT_REVOKED* (cuenta deshabilitada, caducada o bloqueada) y `0x17` *KDC_ERR_KEY_EXPIRED* (contraseña caducada).

Depura siempre la lista: rociar contra cuentas deshabilitadas no da nada y ensucia los logs ([[26 - Construir la lista de usuarios objetivo]]).

# Marcar lo que se ve vulnerable

Durante el barrido anota, sin explotar todavía: SO fuera de soporte, `SMBv1` habilitado, `signing:False`, servicios anómalos en puertos altos, y cualquier host que no case con la convención de nombres (suele ser un equipo de laboratorio, una appliance o algo olvidado — y lo olvidado no se parchea). Es munición para las fases siguientes.

> [!warning]+ Nada de "escanea el /16 con `-A`"
> El escaneo agresivo dispara IDS/IPS y NDR en cualquier entorno serio, y en 2026 el perfil de un `nmap -A` es tan reconocible que no hace falta firma: basta el volumen. Empieza pasivo, usa el DNS —que es consulta legítima—, y escala a activo solo sobre lo que ya sabes que existe. La metodología de evasión de perímetro está en [[Evasión de perímetro.base|Evasión de perímetro de red]].

> [!info]+ Fuentes
> Registros `SRV` verificados contra [How DNS Support for Active Directory Works](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2003/cc759550(v=ws.10)) (tabla *SRV Records That Are Registered by Net Logon*) y [Verify SRV DNS records](https://learn.microsoft.com/en-us/troubleshoot/windows-server/networking/verify-srv-dns-records-have-been-created). Códigos de resultado de Kerberos verificados en [Event 4768](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4768) y [Event 4771](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4771) (consultado 2026-12-26). Herramientas: [NetExec](https://github.com/Pennyw0rth/NetExec), [Kerbrute](https://github.com/ropnop/kerbrute), [Responder](https://github.com/lgandx/Responder).
