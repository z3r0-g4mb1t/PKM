---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Los compromisos que salen de misconfiguraciones repetidas: GPP, credenciales a la vista, gMSA, ADIDNS, WSUS sobre HTTP y RODC"
Fecha de actualización: 2026-11-23
Nota previa: "[[49 - Vulnerabilidades bleeding-edge]]"
Nota siguiente: "[[50b - Playbook de escalada y movimiento lateral]]"
Area: "[[AD Escalada y movimiento.base|Escalada y movimiento]]"
---

No todo son exploits; muchos compromisos salen de <mark style="background: #ADCCFFA6;">configuraciones erróneas que se repiten en casi todos los dominios</mark>. Un repaso de las más rentables.

# Contraseñas en GPP (Group Policy Preferences)

El clásico infalible en dominios con años: las GPP guardaban contraseñas en `SYSVOL` (`Groups.xml`) cifradas con una clave AES que <mark style="background: #FFB86CA6;">Microsoft publicó en su propia documentación</mark> (MS14-025). Cualquiera con acceso al dominio las lee:

```shell-session
$ nxc smb 172.16.5.5 -u forend -p Klmcargo2 -M gpp_password
$ gpp-decrypt <cadena cpassword>
```

# Credenciales a la vista

- **Campo `description`/`info`** de los usuarios: administradores que apuntan la contraseña ahí. `Get-DomainUser | select samaccountname,description`.
- **`PASSWD_NOTREQD`**: cuentas que admiten contraseña vacía.
- **Scripts en SYSVOL y *shares***: credenciales *hardcodeadas* en `.bat`/`.ps1`. <mark style="background: #FF5582A6;">[[00 - Snaffler - la cadena de clasificadores y el triaje|`Snaffler`]] las caza automáticamente</mark> por todos los *shares* legibles.
- **Sniffing de LDAP**: las aplicaciones que autentican por *simple bind* mandan las credenciales en claro; capturarlas en red (o con un servidor LDAP falso) las expone.
- **gMSA mal permisionadas**: si tu principal está en `msDS-GroupMSAMembership` (sobre-permiso frecuente conforme crece su adopción), `Get-ADServiceAccount -Identity <gmsa> -Properties msDS-ManagedPassword` o `gMSADumper.py` devuelve su contraseña actual en claro.

Los filtros LDAP exactos para localizar de una pasada estos campos (`description`/`info`, `PASSWD_NOTREQD`, cuentas gMSA) están en [[15 - Filtros de alto valor para el atacante]].

# Abusos de grupos y coacción

- **Grupos de Exchange** (`Exchange Windows Permissions`): históricamente con `WriteDACL` sobre el dominio → DCSync (**PrivExchange**, corregido en el ciclo de parches de Exchange de febrero 2019). Revisa siempre su membresía.
- **Printer Bug** (`MS-RPRN`/`SpoolSample`): coacción de autenticación vía el spooler, una de la familia de [[22 - Coerción de autenticación]] → [[23 - NTLM Relay|relay]].

# DNS integrado en AD (ADIDNS): leerlo y escribirlo

`adidnsdump` (v1.4.0, abr-2025) vuelca las zonas DNS integradas en AD, revelando hosts internos que no aparecían en la enumeración normal (incluidos registros "ocultos"). Pero ADIDNS también se **escribe**: <mark style="background: #FF5582A6;">por defecto (*Secure only*) cualquier usuario autenticado puede **crear** un registro que no existe aún</mark>, porque no hay ACL que proteger sobre algo inexistente. Powermad lo hace desde Windows:

```powershell
New-ADIDNSNode -Node * -Tombstone -Verbose          # un registro comodín (wildcard)
Invoke-DNSUpdate -DNSType A -DNSName wpad -DNSData <IP atacante>
```

<mark style="background: #FFB86CA6;">El comodín `*` responde a **cualquier** nombre no resuelto del dominio</mark> (spoofing masivo sin envenenar nada, y además salta la *Global Query Block List* que normalmente protege a `wpad`), convirtiendo ADIDNS en un sustituto limpio y persistente de LLMNR/NBT-NS ([[21 - Envenenamiento LLMNR y NBT-NS]]) que alimenta el relay ([[23 - NTLM Relay]]). Crear un `wpad` donde no existía revive el ataque WPAD aun con `MS16-077` aplicado. Antiguallas como `MS14-068` (falsificación del PAC) solo sirven en dominios sin parchear desde 2014.

# WSUS sobre HTTP

Si WSUS sirve las actualizaciones por **HTTP en claro** (su configuración por defecto — SSL no viene activado), un atacante *on-path* manipula las respuestas SOAP (`SyncUpdates`, `GetExtendedUpdateInfo`) y entrega una "actualización": un **binario firmado por Microsoft** (p. ej. `PsExec`) con los argumentos que quiera. <mark style="background: #FFB86CA6;">La actualización se instala como `NT AUTHORITY\SYSTEM`</mark> — la exigencia de firma no protege, porque se abusa de un binario legítimo ya firmado.

```shell-session
$ wsuks -t 172.16.5.30 --command 'net user hacker P@ss! /add'   # automatiza PyWSUS + ARP spoof
```

`PyWSUS` (GoSecure) es el servidor WSUS falso; `wsuks` lo orquesta con el *spoofing*; `WSUSpendu` (ANSSI) persiste desde un WSUS ya comprometido inyectando una actualización que se empuja a los clientes. `Seatbelt` detecta el `WUServer` apuntando a `http://`. Microsoft anunció la **obsolescencia de WSUS en 2024** (sin desarrollo nuevo), pero sigue presente en Server 2025 y en medio parque empresarial. Un ángulo moderno: el propio WSUS es **coaccionable y relayable** por NTLM (TrustedSec, 2025).

# RODC: el DC de segunda que lleva a Domain Admin

Un *Read-Only Domain Controller* (sucursales, DMZ) tiene su **propio `krbtgt`** (`krbtgt_<número>`) y una *Password Replication Policy*: un TGT emitido por el RODC solo lo acepta un DC con escritura si el principal está en `msDS-RevealOnDemandGroup` y no en `msDS-NeverRevealGroup`. Dos abusos:

- <mark style="background: #FF5582A6;">`WriteProperty` sobre esos dos atributos</mark> (frecuente: el RODC se delega a admins locales de sucursal vía `managedBy`) deja **añadir un principal privilegiado** a la lista de revelables.
- Con control administrativo del objeto RODC, vuelcas sus secretos cacheados —incluido `krbtgt_<número>`— y forjas un **RODC golden ticket** para un principal permitido; presentado a un DC con escritura (*Key List Attack*/U2U) extrae su hash → compromiso total.

Por defecto un RODC solo cachea su propia cuenta de máquina y su `krbtgt`; el peligro aparece cuando la política o la delegación del objeto están relajadas.

> [!success]+ El orden de rentabilidad
> En un dominio real, antes de exploits complejos revisa lo barato y fiable: <mark style="background: #FFB8EBA6;">GPP, descripciones, `PASSWD_NOTREQD` y `Snaffler` sobre los *shares*</mark> resuelven más engagements de los que parece. La enumeración con credenciales ([[11 - Enumeración con credenciales]]) ya deja muchos de estos a la vista.

> [!warning]+ Huella
> GPP, la lectura masiva de `description` y sobre todo `Snaffler` sobre shares dejan rastro (accesos a SYSVOL/shares en volumen, `5145`). Crear un registro ADIDNS deja un `5137`/`DnsRecordSetUpdate` (y un comodín es ruidoso: rompe resoluciones legítimas); modificar la PRP de un RODC, un `5136` sobre sus atributos. Apunta a objetos conocidos en vez de barrer todo. Telemetría en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> [NetSPI — Exploiting ADIDNS](https://www.netspi.com/blog/technical-blog/network-pentesting/exploiting-adidns/) y [ADIDNS Revisited (WPAD/GQBL)](https://www.netspi.com/blog/technical-blog/network-pentesting/adidns-revisited/); [GoSecure — PyWSUS](https://github.com/GoSecure/pywsus) y [TrustedSec — WSUS is SUS (NTLM relay, 2025)](https://trustedsec.com/blog/wsus-is-sus-ntlm-relay-attacks-in-plain-sight); [SpecterOps — At the Edge of Tier Zero: the RODC (2023)](https://specterops.io/blog/2023/01/25/at-the-edge-of-tier-zero-the-curious-case-of-the-rodc/) y [thehacker.recipes — RODC golden tickets](https://thehacker.recipes/ad/movement/kerberos/forged-tickets/rodc-golden-tickets).
