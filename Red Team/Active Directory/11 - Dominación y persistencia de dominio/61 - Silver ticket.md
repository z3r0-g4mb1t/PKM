---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Forjar un ticket de servicio con la clave de la cuenta de servicio: no toca el DC — aunque la validación del PAC de 2025 le quitó justo esa ventaja"
Fecha de actualización: 2026-12-26
Nota previa: "[[60 - Golden ticket]]"
Nota siguiente: "[[62 - Diamond y Sapphire tickets]]"
Area: "[[AD Dominación de dominio.base|Dominación de dominio]]"
---

<mark style="background: #ADCCFFA6;">Un **silver ticket** es un TGS forjado para **un servicio concreto**, usando la clave de la cuenta que posee ese servicio</mark> —no la de `krbtgt`—. A diferencia del golden ([[60 - Golden ticket]]), no fabrica un TGT ni pasa por el DC: construye directamente el ticket de servicio y lo presenta al servicio objetivo. Es más limitado (un solo servicio) pero mucho más **sigiloso**.

# La diferencia clásica: el DC no se entera (y por qué ya casi no es cierto)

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

# El límite: validación del PAC, y cómo cambió en 2025

El silver ticket tiene un talón de Aquiles, y desde 2025 es mucho más grande. La estructura que estás falsificando y sus checksums están en [[05 - El PAC por dentro]]. Si el servicio hace **validación del PAC contra el DC**, el PAC que forjaste se comprueba y, si no cuadra, falla. <mark style="background: #8000E1A6;">Forja el PAC con grupos y SIDs realistas y el encryption type correcto</mark>; históricamente muchos servicios **no** validaban y aceptaban el ticket tal cual, que es de donde viene la fama del silver.

> [!danger]+ La premisa del silver se rompió: ahora también necesitas la clave de `krbtgt`
> Es el cambio que invalida la frase «para un silver basta la clave del servicio», que sigue repitiéndose en todo el material. El README de Rubeus lo documenta sin ambigüedad: el flag `/nofullpacsig` «will **exclude** the new *FullPacChecksum*» (añadido por `CVE-2022-37967`), y la frase que lo decide todo es la siguiente: <mark style="background: #FF5582A6;">«this signature is included by default in **any tickets not secured with the krbtgt key**»</mark>.
>
> Un silver ticket es, por definición, un ticket **no** firmado con la clave de `krbtgt` — va firmado con la del servicio. Así que es exactamente la clase de ticket que necesita ese checksum. Y para calcularlo hace falta la clave de `krbtgt`, que es lo que Rubeus expone con `/krbkey`: «if the `/krbkey:X` argument is passed this will be used to create the **KDCChecksum and TicketChecksum**».
>
> ```powershell
> .\Rubeus.exe silver /service:cifs/FILE01.inlanefreight.local /rc4:<hash de FILE01$> `
>       /krbkey:<clave AES-256 de krbtgt> /krbenctype:aes256 /user:Administrator /domain:inlanefreight.local /sid:S-1-5-21-... /ptt
> ```
>
> <mark style="background: #8000E1A6;">La consecuencia es demoledora para el caso de uso clásico</mark>: si ya tienes la clave de `krbtgt`, tienes un golden ticket y el silver pierde casi todo su sentido. El silver "puro" —solo con el hash de una cuenta de máquina sacada de un LSASS— sigue siendo posible pasando `/nofullpacsig`, pero entonces produces justo el ticket que el enforcement de octubre de 2023 rechaza.
>
> Dónde conserva valor: contra servicios y hosts **sin actualizar**, y como prueba de concepto. Comprueba el nivel de parche antes de gastarlo, y si la respuesta es «al día», ve directo a [[62 - Diamond y Sapphire tickets|diamond o sapphire]].


> [!warning]+ Y el segundo golpe: desde 2025 el DC sí se entera
> Además de la firma, cambió **quién valida**. Con las actualizaciones de 2024-2025 (`CVE-2024-26248` / `CVE-2024-29056`) el host que recibe un ticket de servicio hace «a new request (**Network Ticket Logon**) to validate the service ticket», que viaja por Netlogon hasta un DC para que el KDC verifique las firmas. <mark style="background: #FFB8EBA6;">Es decir, la validación deja de ser local</mark> — y con ella se va la otra mitad de la ventaja del silver, que era no aparecer por el DC. *Enforced by default* en enero de 2025, retirada del modo compatibilidad en abril de 2025 (clave `PacSignatureValidationLevel`). Fases en [[05 - El PAC por dentro]].

# Caso de uso típico: persistir sobre un host concreto

El silver ticket brilla cuando quieres **acceso persistente y silencioso a una máquina** cuyo hash de cuenta de máquina ya tienes (de un volcado de LSASS, de un DCSync). No necesitas al DC ni levantar alarmas de Kerberos del dominio; dura hasta que roten la contraseña de esa cuenta de máquina (las cuentas de máquina rotan cada ~30 días por defecto, así que es persistencia de medio plazo).

> [!warning]+ OPSEC y detección
> El silver es más sigiloso que el golden **porque no toca el DC**, pero no es invisible: el acceso resultante deja los eventos del servicio (p. ej. `4624`/`5140` en el host destino), y un PAC mal construido o un encryption type RC4 anómalo lo delatan si hay validación de PAC. Usa AES y un PAC coherente. Detalle en [[71 - Forjado de tickets y su detección]].
>
> Fuentes: [Rubeus — silver](https://github.com/GhostPack/Rubeus), [impacket ticketer](https://github.com/fortra/impacket), [ADSecurity — Silver Ticket](https://adsecurity.org/?p=2011). Base en [[04 - Kerberos por dentro]].
