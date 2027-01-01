---
tags:
  - Active-Directory
  - LDAP
  - Windows
  - Pentesting/Enumeracion
Descripción: "El catálogo de filtros LDAP que dan botín: flags de userAccountControl, cuentas Kerberoasteables, delegación, RBCD, shadow credentials, LAPS y gMSA"
Fecha de actualización: 2026-12-31
Nota previa: "[[14 - Construir filtros de búsqueda LDAP]]"
Nota siguiente: "[[16 - Enumeración con herramientas integradas]]"
Area: "[[AD LDAP.base|LDAP]]"
---

Esta es la nota de consulta durante un `engagement`: los filtros LDAP que, con una sola cuenta de dominio, localizan los caminos de ataque. Todos los nombres de atributo están verificados contra el esquema de AD — un atributo mal escrito devuelve cero y hace creer que no hay nada.

# Los flags de `userAccountControl`

`userAccountControl` es una máscara de bits; se consulta con la matching rule `BIT_AND` (`:1.2.840.113556.1.4.803:=<decimal>`). Los que importan ofensivamente:

| Flag | Decimal | Relevancia |
| --- | --- | --- |
| `ACCOUNTDISABLE` | 2 | Filtrar cuentas muertas para no hacer ruido |
| `PASSWD_NOTREQD` | 32 | Posible contraseña vacía → bind directo |
| `DONT_EXPIRE_PASSWORD` | 65536 | Contraseña antigua → crackeable |
| `TRUSTED_FOR_DELEGATION` | 524288 | **Delegación no restringida** |
| `NOT_DELEGATED` | 1048576 | Cuenta «sensible»: el defensor marca lo que no se puede robar |
| `DONT_REQ_PREAUTH` | 4194304 | **AS-REP roasting** |
| `TRUSTED_TO_AUTH_FOR_DELEGATION` | 16777216 | **Delegación con transición de protocolo (S4U2Self)** |
| `SERVER_TRUST_ACCOUNT` | 8192 | Es un **DC** — sirve para excluir DCs de la caza |

> [!warning]+ Dos trampas de `userAccountControl` que HTB no avisa
> **(1)** Los DCs llevan `TRUSTED_FOR_DELEGATION` **por diseño** (su UAC por defecto es `0x82000` = `SERVER_TRUST_ACCOUNT | TRUSTED_FOR_DELEGATION`). <mark style="background: #FF5582A6;">Cualquier caza de delegación no restringida que no excluya `SERVER_TRUST_ACCOUNT` (8192) devuelve **todos los DCs** como falso hallazgo</mark>. **(2)** Las cuentas de trust llevan `PASSWD_NOTREQD` por defecto: salen siempre en esa búsqueda y no son un hallazgo. Y ojo: los bits `LOCKOUT` y `PASSWORD_EXPIRED` están **sustituidos** desde Windows Server 2003 por el atributo construido `msDS-User-Account-Control-Computed`; leerlos de `userAccountControl` da basura.

# El catálogo de caza

Filtros verificados, listos para `-LDAPFilter`, `ldapsearch` o `ldeep`:

**Cuentas Kerberoasteables** (tienen SPN, no son `krbtgt`, no están deshabilitadas):
```text
(&(objectCategory=person)(objectClass=user)(servicePrincipalName=*)(!(sAMAccountName=krbtgt))(!(userAccountControl:1.2.840.113556.1.4.803:=2)))
```
`objectCategory=person` excluye las cuentas de máquina, que tienen SPN siempre.

**AS-REP roasteables** (no requieren pre-autenticación):
```text
(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=4194304)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))
```

**Delegación no restringida** (excluyendo DCs con `!8192`):
```text
(&(objectCategory=computer)(userAccountControl:1.2.840.113556.1.4.803:=524288)(!(userAccountControl:1.2.840.113556.1.4.803:=8192)))
```

**Delegación restringida (KCD)** — el atributo `msDS-AllowedToDelegateTo` lista a qué servicios puede delegar:
```text
(msDS-AllowedToDelegateTo=*)
```

**RBCD (delegación restringida basada en recursos)** — el atributo clave:
```text
(msDS-AllowedToActOnBehalfOfOtherIdentity=*)
```

**Shadow credentials** (`msDS-KeyCredentialLink`, el vector de PKINIT):
```text
(msDS-KeyCredentialLink=*)
```
<mark style="background: #FFB8EBA6;">Caveat: Windows Hello for Business rellena este atributo legítimamente</mark> — no todo hallazgo es un ataque; hay que distinguir.

**gMSA** — descubrirlas por su clase, y pedir la contraseña por su atributo (no filtrar por él):
```text
(objectClass=msDS-GroupManagedServiceAccount)
```
El secreto vive en `msDS-ManagedPassword`, un atributo **construido** que hay que pedir explícitamente como atributo de salida; `(msDS-ManagedPassword=*)` como filtro **no funciona**, y el GC nunca lo devuelve.

**LAPS** — distinguir el legado del nuevo:
```text
(ms-Mcs-AdmPwd=*)                                    # LAPS legado
(|(msLAPS-Password=*)(msLAPS-EncryptedPassword=*))   # Windows LAPS (nuevo)
```

**Contraseñas en campos de texto libre** (hallazgo clásico y frecuente):
```text
(&(objectCategory=person)(objectClass=user)(|(description=*pass*)(description=*pwd*)(info=*pass*)(userPassword=*)))
```

**Cuentas administrativas protegidas** (`adminCount=1`):
```text
(adminCount=1)
```

**`MachineAccountQuota`** — cuántas máquinas puede unir un usuario (clave para RBCD):
```text
# base = defaultNamingContext, scope base, atributo: ms-DS-MachineAccountQuota
```

> [!danger]+ El nombre del atributo MachineAccountQuota es una trampa
> El `ldapDisplayName` es **`ms-DS-MachineAccountQuota`** — **con guiones en el prefijo**, no `msDS-MachineAccountQuota` como los demás atributos `msDS-*`. Escribirlo al estilo de los otros devuelve cero. Microsoft **no documenta su valor por defecto** (el conocido `10` se lee del dominio, no de la referencia del atributo).

# Cuentas pre-Windows 2000: el filtro que da credenciales, no pistas

Es el único filtro de esta nota que no te señala un objetivo: <mark style="background: #FF5582A6;">te da directamente una credencial de dominio</mark>. Al crear una cuenta de equipo a mano, el asistente ofrece la casilla **«Assign this computer account as a pre-Windows 2000 computer»**. Microsoft describe su efecto así: *«assigns a password that is based on the new computer name. If you do not select this check box, you are assigned a random password»*.

Esa contraseña derivada es **el nombre de la cuenta en minúsculas, sin el `$`**: `DavesLaptop$` → `daveslaptop`. Mientras el equipo real no se una al dominio y cambie la contraseña, esa cuenta sigue ahí con una contraseña que ya conoces.

## El filtro

Al crearse, la cuenta lleva **dos** flags: `WORKSTATION_TRUST_ACCOUNT` (4096) y `PASSWD_NOTREQD` (32). La suma, **4128**, es la firma. Una vez el equipo se une de verdad, `PASSWD_NOTREQD` desaparece y queda solo 4096.

```text
(&(objectClass=computer)(userAccountControl:1.2.840.113556.1.4.803:=32))
```

Con el módulo de NetExec, que es lo que hay detrás de la entrada `pre2k` del arsenal:

```shell-session
$ nxc ldap DC01.inlanefreight.local -u usuario -p 'Password' -M pre2k
```

> [!warning]+ El filtro no distingue la casilla de lo demás
> El descubridor lo dice explícitamente: **no encontró ningún atributo LDAP que separe** una cuenta creada con la casilla marcada de una creada sin ella. <mark style="background: #FFB8EBA6;">4128 te da candidatos, no confirmaciones</mark> — hay que probar la contraseña derivada. Y una cuenta de equipo que ya se ha autenticado alguna vez probablemente esté en uso: descártala antes de tocarla.

## La trampa que hace abandonar el vector

Encuentras la cuenta, derivas la contraseña, lanzas un `smbclient`… y recibes `STATUS_NOLOGON_WORKSTATION_TRUST_ACCOUNT`. La lectura intuitiva es «la contraseña no es esa» y se abandona el vector. <mark style="background: #8000E1A6;">Es exactamente lo contrario: ese error confirma que la contraseña **es correcta**</mark>, y lo que falla es el canal — una cuenta de equipo sin estrenar no puede hacer logon por SMB hasta que su contraseña se cambie.

La salida está en la actualización del 12 de mayo de 2022 del aviso original: no hace falta cambiarla. **Pides un TGT por Kerberos y usas el ticket**:

```shell-session
$ getTGT.py 'inlanefreight.local/DAVESLAPTOP$:daveslaptop'
$ export KRB5CCNAME=DAVESLAPTOP\$.ccache
```

Con ese ticket ya eres una cuenta de dominio: enumeras LDAP autenticado, cazas plantillas de certificado —el descubridor lo encadenó a **ESC1**— y sigues desde ahí ([[39 - Primer de ADCS]]).

> [!danger]+ No cambies la contraseña de una cuenta en producción
> La vía alternativa es cambiar la contraseña de la cuenta de equipo (`rpcchangepwd.py`, `kpasswd`). Sobre una cuenta **sin estrenar** es inocuo. Sobre una cuenta de un equipo **vivo** rompes su relación de confianza con el dominio: el aviso original advierte que *«could halt production in worst cases»*. Si no has confirmado que la cuenta no se ha usado nunca, usa la vía del TGT y no toques nada.

> [!info]+ Fuente y estado del arte
> Técnica descubierta por Oddvar Moe y publicada en [TrustedSec — Diving into pre-created computer accounts](https://trustedsec.com/blog/diving-into-pre-created-computer-accounts) (10 de mayo de 2022, con la actualización del 12 de mayo sobre el TGT), de donde salen la cita de Microsoft, el valor 4128, el error `STATUS_NOLOGON_WORKSTATION_TRUST_ACCOUNT` y el aviso de producción. Herramienta dedicada: [garrettfoster13/pre2k](https://github.com/garrettfoster13/pre2k) (MIT, sin releases etiquetadas; consultado 2026-12-31), con modo no autenticado —rocía una lista de hostnames obtenida de un bind nulo— y modo autenticado. <mark style="background: #FFB8EBA6;">Ninguna de las dos fuentes documenta un truncado del nombre</mark> a 14 ni a ningún otro número de caracteres: no asumas uno. Tampoco documentan el comportamiento en Server 2025 ni el riesgo de bloqueo de cuenta.

# Dos matices que cambian la interpretación

**`adminCount=1` es un marcador histórico, no estado actual.** <mark style="background: #8000E1A6;">El sistema lo pone al añadir una cuenta a un grupo administrativo, pero **no lo limpia** al sacarla</mark>. Encontrar `adminCount=1` en una cuenta que ya no es admin señala una cuenta que *lo fue*: suele conservar la ACL endurecida, la herencia deshabilitada y, a menudo, una contraseña vieja y privilegios residuales. HTB lo trata como simple sinónimo de «es admin»; es más que eso — es un rastro de privilegio pasado. El mecanismo (`AdminSDHolder` + SDProp cada 60 min en el PDC Emulator) está en [[64 - Hardening de Active Directory]].

**El Global Catalog no sirve aquí.** Casi todos los atributos de esta nota —`msDS-AllowedToDelegateTo`, RBCD, `msDS-ManagedPassword`, `adminCount`, `ms-DS-MachineAccountQuota`— están marcados `In Global Catalog: False`. Consultar al GC (3268) los omite. El GC es para el mapa del bosque; la caza se hace contra el DC del dominio (389). Los atributos de LAPS, además, son **confidenciales** (`SearchFlags` con `fCONFIDENTIAL`): un usuario de dominio cualquiera no los lee aunque el atributo exista — hace falta `CONTROL_ACCESS` concedido.

Estos filtros alimentan directamente a las herramientas de las notas siguientes ([[16 - Enumeración con herramientas integradas]], [[18 - Enumeración LDAP con credenciales]]) y a los ataques desarrollados en [[09 - Enumeración inicial del dominio|enumeración]], Kerberoasting ([[28 - Kerberoasting]]) y abuso de ACLs ([[30 - Primer de abuso de ACLs]]).

> [!info]+ Fuentes
> Flags: [UserAccountControl property flags (KB 305144)](https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/useraccountcontrol-manipulate-account-properties). Atributos verificados contra el [AD Schema](https://learn.microsoft.com/en-us/windows/win32/adschema/) y [MS-ADA2](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-ada2/). Windows LAPS: [referencia técnica](https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-technical-reference). Filtros ampliados y corregidos respecto al módulo *Active Directory LDAP* de HTB Academy con los vectores de 2026 (RBCD, shadow credentials, Windows LAPS, gMSA).
