---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Explotacion
Descripción: "AS-REP roasting crackea offline la contraseña de cuentas sin pre-autenticación Kerberos, a menudo sin credenciales previas — el hermano del Kerberoasting"
Fecha de actualización: 2026-11-23
Nota previa: "[[28 - Kerberoasting]]"
Nota siguiente: "[[29b - Playbook de ataques de credenciales]]"
Area: "[[AD Ataques de credenciales.base|Ataques de credenciales]]"
---

<mark style="background: #ADCCFFA6;">El AS-REP roasting recupera la contraseña de cuentas que tienen **deshabilitada la pre-autenticación Kerberos**</mark>, crackeando offline el material cifrado que el KDC entrega "gratis". Es el gemelo del [[28 - Kerberoasting]]: mismo juego —pide un blob cifrado con la clave del usuario y rómpelo fuera de línea—, pero contra un objetivo distinto y, sobre todo, <mark style="background: #FFB86CA6;">a menudo **sin tener ninguna credencial**</mark>.

# Por qué existe el agujero: la pre-autenticación

En un login Kerberos normal, el cliente **prueba que conoce la contraseña antes** de recibir nada útil. El `AS-REQ` lleva un *timestamp* cifrado con la clave del usuario (el `PA-ENC-TIMESTAMP`); el KDC lo descifra, comprueba que la hora es reciente y solo entonces emite el `AS-REP` con el TGT. Esa prueba previa es la **pre-autenticación**, y existe justo para impedir este ataque.

<mark style="background: #FFB8EBA6;">Cuando una cuenta tiene la pre-autenticación deshabilitada</mark> (`DONT_REQ_PREAUTH`, bit `0x400000` = `4194304` del `userAccountControl`), el KDC se salta ese paso: <mark style="background: #FF5582A6;">responde a un `AS-REQ` de **cualquiera**, sin verificar nada</mark>, y el `AS-REP` contiene una porción (`enc-part`) cifrada con la clave derivada de la contraseña del usuario. Pides el AS-REP, te llevas esa porción y la atacas offline sin límite de intentos ni bloqueo de cuenta.

```mermaid
flowchart LR
    A[Atacante] -->|AS-REQ sin PA-ENC-TIMESTAMP| KDC
    KDC -->|AS-REP: enc-part cifrada con clave del usuario| A
    A -->|hashcat offline| P[Contraseña en claro]
```

El mecanismo criptográfico (AS-REQ/AS-REP, claves de etype, por qué el `enc-part` es atacable) está construido desde cero en [[04 - Kerberos por dentro]].

> [!info]+ ¿Por qué se desactiva la pre-auth?
> Casi siempre por **compatibilidad**: dispositivos o aplicaciones Kerberos antiguas (clientes Unix/Java mal integrados, appliances) que no implementan bien el `PA-ENC-TIMESTAMP`. El administrador marca la casilla "No requerir la autenticación previa de Kerberos" y se olvida. Es una misconfiguración de larga vida — por eso el ataque sigue dando frutos en 2026.

# Encontrar las cuentas vulnerables

El objetivo son cuentas con el bit `DONT_REQ_PREAUTH`. El filtro LDAP exacto (que puedes lanzar incluso con `dsquery` nativo, ver [[12 - Living Off the Land]]) es:

```text
(&(userAccountControl:1.2.840.113556.1.4.803:=4194304)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))
```

El `OID 1.2.840.113556.1.4.803` es la **comparación bit a bit AND** (`LDAP_MATCHING_RULE_BIT_AND`): "el UAC tiene puesto el bit 4194304". El segundo término excluye cuentas deshabilitadas (bit `2`). Los filtros de alto valor para localizar estas y otras cuentas interesantes de una pasada están en [[15 - Filtros de alto valor para el atacante]].

<mark style="background: #8000E1A6;">La gran diferencia operativa con el Kerberoasting</mark>: enumerar quién es kerberoasteable exige una cuenta de dominio (para consultar los SPN); el AS-REP roasting se puede intentar **con una simple lista de nombres de usuario**, sin credenciales — porque la pre-auth desactivada hace que el KDC responda a cualquiera. Esa lista sale del recon externo ([[08 - Reconocimiento y enumeración externa]]) o de un `Kerbrute userenum`.

# Desde Linux — Impacket

Con credenciales, enumeras y roasteas en un paso (sin `-request`, solo lista; con `-request`, descarga los AS-REP):

```shell-session
$ impacket-GetNPUsers inlanefreight.local/forend:Klmcargo2 -request -format hashcat -outputfile asrep.hash
```

**Sin credenciales**, pasa una lista de usuarios candidatos y `-no-pass`; GetNPUsers probará cada uno y te dará el hash de los que no requieren pre-auth:

```shell-session
$ impacket-GetNPUsers inlanefreight.local/ -no-pass -usersfile users.txt -format hashcat -outputfile asrep.hash
```

<mark style="background: #FFB86CA6;">Ese segundo comando es el *quick win* sin autenticar</mark>: una lista de nombres + el DC accesible y, si hay una sola cuenta con pre-auth off, sales con material para crackear.

# Desde Windows — Rubeus

`Rubeus` lo automatiza; `/nopreauth` ni siquiera necesita estar autenticado para un usuario concreto, y sin flags roastea todas las cuentas vulnerables del dominio:

```powershell
.\Rubeus.exe asreproast /format:hashcat /outfile:asrep.hash
```

`PowerView` enumera primero los objetivos si quieres dirigir el tiro:

```powershell
Get-DomainUser -PreauthNotRequired -Properties samaccountname,useraccountcontrol
```

# Crackear: el etype manda (y aquí se cuela el error típico)

El `enc-part` va cifrado con la clave del usuario según su tipo de cifrado. Los modos de Hashcat **no son los del Kerberoasting**:

| Etype del AS-REP | Cifrado | Modo Hashcat | Formato de hash |
| --- | --- | --- | --- |
| `23` | RC4-HMAC | `18200` | `$krb5asrep$23$user@DOMAIN:...` |
| `17` | AES128 | `32100` | `$krb5asrep$17$...` |
| `18` | AES256 | `32200` | `$krb5asrep$18$...` |

```shell-session
$ hashcat -m 18200 asrep.hash rockyou.txt      # RC4 (el caso común)
$ hashcat -m 32200 asrep.hash rockyou.txt      # AES-256
```

> [!warning]+ `19700` NO es el modo de AS-REP AES256
> Muchas guías copian `19700` para el AS-REP AES-256. **Es un error**: `19700` es el **Kerberoasting** (TGS-REP) AES-256. El AS-REP AES-256 es <mark style="background: #FF5582A6;">`32200`</mark> (y AES-128, `32100`). La confusión viene de que Kerberoasting y AS-REP roasting comparten mecánica mental pero tienen tablas de modos distintas. Verifícalo antes de tirar horas de GPU al modo equivocado (no crackea y parece que la contraseña es "fuerte").

Como en Kerberoasting, <mark style="background: #FFB8EBA6;">RC4 (`18200`) se crackea mucho más rápido que AES</mark>. Las herramientas suelen pedir RC4 por defecto si la cuenta lo soporta; en un dominio *AES-only* obtendrás AES-256 (`32200`), más lento pero igual de vulnerable si la contraseña es débil.

# Targeted AS-REP roasting

Si tienes `GenericWrite`/`GenericAll` sobre una cuenta (ver [[32 - Tácticas de abuso de ACLs]]), puedes <mark style="background: #8000E1A6;">activarle tú mismo el bit `DONT_REQ_PREAUTH`, roastearla y volver a quitarlo</mark> — igual que el Kerberoasting dirigido, pero sin necesidad de que tenga un SPN:

```powershell
Set-DomainObject -Identity targetuser -XOR @{useraccountcontrol=4194304}   # activa el bit
.\Rubeus.exe asreproast /user:targetuser /format:hashcat /nowrap
Set-DomainObject -Identity targetuser -XOR @{useraccountcontrol=4194304}   # lo vuelve a quitar (XOR)
```

Convierte un permiso de escritura en la contraseña de la cuenta, sin tocar su SPN ni su contraseña.

# Timeroasting: el primo que ni toca Kerberos

<mark style="background: #ADCCFFA6;">El *Timeroasting* (Tom Tervoort, Secura, 2023) saca material crackeable de una cuenta **sin autenticarte y sin generar un solo evento Kerberos**</mark>, abusando de `MS-SNTP`: la extensión de NTP autenticado de Microsoft. Cuando un cliente pide la hora con un RID de cuenta, el DC firma la respuesta con un MAC derivado del **hash NT de esa cuenta de equipo**. Mandas una petición NTP (UDP 123) por cada RID y el DC te devuelve el `MAC` firmado — que atacas offline, igual que un AS-REP.

```shell-session
$ ./timeroast.py 172.16.5.5 | tee ntp.hashes      # SecuraBV/Timeroast (también en NetExec)
$ hashcat -m 31300 ntp.hashes rockyou.txt          # modo MS-SNTP, requiere hashcat 7.0+
```

<mark style="background: #FFB8EBA6;">Solo responden cuentas de **equipo** y **gMSA**</mark> (no MSA, dMSA ni usuarios), y sus contraseñas suelen ser 120 caracteres aleatorios → incrackeables. El valor real está en: **cuentas de *trust*** (variante *Trustroasting*), *appliances*/NAS unidos al dominio con contraseña de máquina puesta a mano, y como <mark style="background: #FF5582A6;">enumeración de RIDs sin autenticar</mark> (recorres el rango y ves quién responde). El MAC clásico de 68 bytes (MD5) es lo que crackea `31300`; la forma extendida de 120 bytes aún no tiene soporte en hashcat.

> [!warning]+ Detección y OPSEC
> La petición de un AS-REP sin pre-autenticación genera un evento <mark style="background: #FFB86CA6;">`4768` (se solicitó un TGT) con `Pre-Authentication Type = 0`</mark> — justo lo que delata el ataque; pedir muchos de golpe es una ráfaga anómala. Y el roasting **dirigido** (activar/desactivar el bit) deja además un `4738` (cuenta modificada) sobre el `userAccountControl`, de alta fidelidad. `Microsoft Defender for Identity` tiene detección específica. Enumera por LDAP qué cuentas son vulnerables y pide solo esas, en vez de barrer; no fuerces RC4 si el dominio es AES. El **Timeroasting** no deja eventos Kerberos, pero sí un patrón anómalo de peticiones `MS-SNTP` autenticadas con RIDs distintos contra el DC (UDP 123) — su defensa real es deshabilitar el NTP autenticado legado y usar contraseñas de máquina fuertes también en *appliances* y *trusts*. La OPSEC de roasting a fondo está en [[70 - OPSEC de Kerberos]].
>
> Fuentes: [Rubeus asreproast](https://docs.specterops.io/ghostpack-docs/Rubeus-mdx/commands/roasting/asreproast), [Netwrix — AS-REP Roasting](https://netwrix.com/as-rep-roasting.html), [evento 4768](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4768); Timeroasting: [Secura — Timeroast whitepaper](https://github.com/SecuraBV/Timeroast) y [hashcat `-m 31300` MS-SNTP](https://hashcat.net/wiki/doku.php?id=example_hashes). Mecánica en [[04 - Kerberos por dentro]].
