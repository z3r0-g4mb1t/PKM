---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Forjar un TGS para un servicio concreto con la clave de su cuenta, sin tocar el DC: acceso sigiloso a ese servicio como cualquier usuario"
Fecha de actualización: 2026-11-22
Nota previa: "[[58 - Golden ticket]]"
Nota siguiente: "[[60 - Diamond y Sapphire tickets]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---
---

<mark style="background: #ADCCFFA6;">Un **silver ticket** es un TGS forjado para **un servicio concreto**, usando la clave de la cuenta que posee ese servicio</mark> —no la de `krbtgt`—. A diferencia del golden ([[58 - Golden ticket]]), no fabrica un TGT ni pasa por el DC: construye directamente el ticket de servicio y lo presenta al servicio objetivo. Es más limitado (un solo servicio) pero mucho más **sigiloso**.

# La diferencia clave: el DC no se entera

Un TGS lo descifra y valida el **servicio de destino**, no el DC. Por eso, si tienes la clave de la cuenta de servicio (o de la cuenta de máquina del host), puedes forjar un TGS "firmado" con esa clave y el servicio lo aceptará <mark style="background: #FF5582A6;">sin consultar al DC</mark>. Esa es la gran ventaja: **ninguna petición al Domain Controller**, así que las detecciones basadas en `4768`/`4769` del DC no lo ven.

# Qué necesitas

1. La **clave de la cuenta del servicio** objetivo: el hash NT/AES de la cuenta de servicio, o —para servicios de host como CIFS, HOST, LDAP— el hash de la **cuenta de máquina** (`HOST$`).
2. El **SID del dominio**.
3. El **SPN** del servicio (`cifs/file01`, `mssqlsvc/sql01:1433`, `host/dc01`…) y el usuario a suplantar.

# Forjar

```powershell
# mimikatz — silver para CIFS de FILE01 usando el hash de la cuenta de máquina FILE01$
kerberos::golden /user:Administrator /domain:inlanefreight.local /sid:S-1-5-21-... /target:file01.inlanefreight.local /service:cifs /rc4:<hash de FILE01$> /ptt

# Rubeus
.\Rubeus.exe silver /service:cifs/file01.inlanefreight.local /aes256:<clave de FILE01$> /user:Administrator /domain:inlanefreight.local /sid:S-1-5-21-... /ptt
```

```shell-session
# impacket — ticketer con -spn
$ impacket-ticketer -nthash <hash de FILE01$> -domain-sid S-1-5-21-... -domain inlanefreight.local -spn cifs/file01.inlanefreight.local Administrator
```

<mark style="background: #FFB86CA6;">El resultado: acceso a ese servicio concreto como `Administrator`</mark> (el *share* CIFS de FILE01, la instancia MSSQL, etc.). Encadenando servicios del mismo host (`cifs` + `host` + `http`) cubres la mayoría de los accesos útiles de esa máquina.

# El límite: validación del PAC

El silver ticket tiene un talón de Aquiles. Si el servicio hace **validación del PAC contra el DC** (`PAC validation`, obligatoria para algunos servicios y configurable), el PAC que forjaste se comprueba y, si no cuadra con un usuario/grupos coherentes, falla. <mark style="background: #8000E1A6;">Forja el PAC con grupos y SIDs realistas y el encryption type correcto</mark> para que pase; muchos servicios, sin embargo, **no** validan el PAC y aceptan el ticket tal cual.

# Caso de uso típico: persistir sobre un host concreto

El silver ticket brilla cuando quieres **acceso persistente y silencioso a una máquina** cuyo hash de cuenta de máquina ya tienes (de un volcado de LSASS, de un DCSync). No necesitas al DC ni levantar alarmas de Kerberos del dominio; dura hasta que roten la contraseña de esa cuenta de máquina (las cuentas de máquina rotan cada ~30 días por defecto, así que es persistencia de medio plazo).

> [!warning]+ OPSEC y detección
> El silver es más sigiloso que el golden **porque no toca el DC**, pero no es invisible: el acceso resultante deja los eventos del servicio (p. ej. `4624`/`5140` en el host destino), y un PAC mal construido o un encryption type RC4 anómalo lo delatan si hay validación de PAC. Usa AES y un PAC coherente. Detalle en [[69 - Forjado de tickets y su detección]].
>
> Fuentes: [Rubeus — silver](https://github.com/GhostPack/Rubeus), [impacket ticketer](https://github.com/fortra/impacket), [ADSecurity — Silver Ticket](https://adsecurity.org/?p=2011). Base en [[03 - Kerberos por dentro]].
