---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Cada derecho abusable de AD (GenericAll, WriteDacl, ForceChangePassword, AddMember…) tiene su técnica concreta de explotación"
Fecha de actualización: 2026-12-10
Nota previa: "[[31 - Enumeración de ACLs]]"
Nota siguiente: "[[33 - DCSync]]"
Area: "[[AD Abuso de ACLs.base|Abuso de ACLs]]"
---

Cada derecho abusable ([[30 - Primer de abuso de ACLs]]) tiene su técnica. Aquí las principales, desde Windows (`PowerView`) y desde Linux (`bloodyAD`, impacket) — el host de ataque manda.

# ForceChangePassword — resetear la contraseña

Cambias la contraseña de la víctima sin conocer la actual:

```powershell
$p = ConvertTo-SecureString 'NewPass123!' -AsPlainText -Force
Set-DomainUserPassword -Identity mmorgan -AccountPassword $p    # PowerView
```

```shell-session
$ bloodyAD --host 172.16.5.5 -d inlanefreight.local -u me -p pass set password mmorgan 'NewPass123!'
```

<mark style="background: #FFB86CA6;">Reset directo = te apropias de la cuenta</mark>, pero es ruidoso (la víctima notará que no puede entrar).

# GenericWrite / AddMember — añadirte a un grupo

```powershell
Add-DomainGroupMember -Identity 'Help Desk Level 1' -Members damundsen    # PowerView
```

```shell-session
$ bloodyAD --host 172.16.5.5 -d inlanefreight.local -u me -p pass add groupMember 'Help Desk Level 1' damundsen
```

# GenericWrite sobre un usuario — Kerberoasting dirigido

Escribes un SPN falso en la cuenta, la kerberoasteas y borras el SPN: <mark style="background: #8000E1A6;">convierte el permiso de escritura en su contraseña</mark>. Detalle en [[28 - Kerberoasting]]. También sirve para forzar AS-REP roasting quitándole la pre-autenticación.

# GenericWrite sobre un equipo o una GPO — más vías

El mismo derecho sobre **otros** tipos de objeto abre ataques propios: `GenericWrite`/`GenericAll` sobre un **objeto equipo** habilita la [[37 - Delegación basada en recursos (RBCD)|RBCD]] (escribes `msDS-AllowedToActOnBehalfOfOtherIdentity` y suplantas al admin en ese host); sobre una **GPO**, el [[51 - Abuso de GPO|abuso de GPO]] (ejecución en todos los equipos que la aplican). El objeto sobre el que tienes el permiso decide la técnica.

# Shadow Credentials — la vía moderna

<mark style="background: #ADCCFFA6;">Con `GenericWrite`/`GenericAll` sobre un usuario o equipo, añades una credencial de clave (`msDS-KeyCredentialLink`) y te autenticas por `PKINIT` para obtener su hash NT</mark>. El `msDS-KeyCredentialLink` es el atributo donde AD guarda las **claves públicas** que una cuenta puede usar para autenticarse por certificado (el mecanismo de Windows Hello / *Key Trust*); como no hay ACL que proteger sobre una clave que aún no existe, escribir una **tuya** te deja pedir un TGT por `PKINIT` **como esa cuenta**. Y de ahí sale su hash NT: <mark style="background: #8000E1A6;">el TGT que devuelve el KDC trae el hash NT de la cuenta dentro del PAC</mark> (cifrado), así que `certipy auth` lo extrae de vuelta — la técnica *UnPAC-the-hash* ([[44 - Persistencia por ADCS y detección]]). Es la vía preferida en 2026 porque <mark style="background: #FF5582A6;">no cambia nada visible para la víctima</mark> (a diferencia de un reset):

```shell-session
$ pywhisker -d inlanefreight.local -u me -p pass --target mmorgan --action add --filename mmorgan
$ certipy auth -pfx mmorgan.pfx -dc-ip 172.16.5.5
```

En Windows, `Whisker` hace lo mismo. El certificado lo autofirma la propia herramienta; lo que hace falta es que **el DC** tenga un certificado de autenticación de servidor para `PKINIT` (Windows Server 2016+), lo que en la práctica implica un ADCS desplegado — casi siempre presente.

# WriteDACL / WriteOwner — escalar el propio derecho

Con `WriteOwner` te haces dueño del objeto; con `WriteDACL` <mark style="background: #FFB86CA6;">te concedes `GenericAll` — o directamente los derechos de replicación para un [[33 - DCSync]]</mark>. Por qué ser *owner* te deja reescribir la DACL, y qué es exactamente un ACE de derecho extendido (como los de replicación), está en [[00 - El modelo de identidad de Windows y AD]]:

```powershell
# WriteOwner → tomar posesión del objeto (PowerView)
Set-DomainObjectOwner -Identity <target> -OwnerIdentity <tú>

# WriteDACL → auto-concederte GenericAll, o directamente DCSync sobre el dominio
Add-DomainObjectAcl -TargetIdentity <target> -PrincipalIdentity <tú> -Rights All
Add-DomainObjectAcl -TargetIdentity "DC=inlanefreight,DC=local" -PrincipalIdentity <tú> -Rights DCSync
```

`Add-DomainObjectAcl` acepta atajos de `-Rights`: `All`, `ResetPassword`, `WriteMembers` y `DCSync`.

> [!warning]+ Limpieza obligatoria
> Todo cambio de ACL/objeto se **revierte**: borra el SPN falso, sácate del grupo, elimina el `KeyCredentialLink`, y quita el ACE que te añadiste con `Remove-DomainObjectAcl -TargetIdentity <target> -PrincipalIdentity <tú> -Rights All`. No hacerlo rompe producción y deja evidencia. Anota cada cambio antes de ejecutarlo.

> [!warning]+ Detección
> Modificar objetos genera `5136` (objeto modificado), `4738` (cuenta cambiada) y `4728` (miembro añadido a grupo). Un `5136` sobre `msDS-KeyCredentialLink` es firma de *shadow credentials*, y MDI lo marca. Telemetría en [[66 - Detección y evasión en AD]].
