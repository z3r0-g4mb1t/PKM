---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "DCSync abusa del servicio de replicación de AD para pedirle a un DC los secretos del dominio —los hashes de todas las cuentas— haciéndote pasar por otro Domain Controller"
Fecha de actualización: 2026-12-26
Nota previa: "[[32 - Tácticas de abuso de ACLs]]"
Nota siguiente: "[[34 - Primer de delegación de Kerberos]]"
Area: "[[AD Abuso de ACLs.base|Abuso de ACLs]]"
---

<mark style="background: #ADCCFFA6;">DCSync pide a un DC los secretos del dominio haciéndose pasar por otro Domain Controller</mark>. No es un exploit: es la función de replicación de AD, usada por quien no debería poder usarla. Como habla el protocolo legítimo (`DRSUAPI` sobre RPC), <mark style="background: #FFB86CA6;">no toca LSASS, no escribe en el disco del DC y no ejecuta nada allí</mark> — no hay volcado de memoria que un EDR del endpoint pueda ver, porque no hay endpoint comprometido.

# Qué ocurre por debajo

Dos DC que replican se piden cambios con la llamada **`IDL_DRSGetNCChanges`** del interfaz de replicación. Entre esos cambios viajan los atributos secretos de las cuentas: `unicodePwd`, `ntPwdHistory`, `supplementalCredentials`, `pwdLastSet`. DCSync emite esa misma llamada desde un host que no es un DC, pidiendo los secretos de una cuenta —o de todas.

<mark style="background: #8000E1A6;">La clave es que el control de acceso de esa llamada no mira *qué* eres, mira *qué permisos tienes*</mark>: el DC no comprueba que el solicitante sea un DC, comprueba que tenga los derechos extendidos de replicación sobre el objeto del dominio. Si los tiene, responde. Por eso el ataque es, estrictamente, un abuso de ACL y vive en este sub-tema.

# Los derechos, con sus GUID

Los derechos de replicación son *control access rights*: en una ACE aparecen como `CR` sobre un GUID concreto, no como un permiso con nombre ([[01 - Descriptores de seguridad de objetos de AD]]).

| Derecho | GUID |
| --- | --- |
| `DS-Replication-Get-Changes` | `1131f6aa-9c07-11d1-f79f-00c04fc2dcd2` |
| `DS-Replication-Get-Changes-All` | `1131f6ad-9c07-11d1-f79f-00c04fc2dcd2` |
| `DS-Replication-Get-Changes-In-Filtered-Set` | `89e95b76-444d-4c62-991a-0facbeda640c` |
| `DS-Replication-Synchronize` | `1131f6ab-9c07-11d1-f79f-00c04fc2dcd2` |

> [!danger]+ Hacen falta **dos** GUID, y confundirlo genera falsos positivos y falsos negativos
> <mark style="background: #FF5582A6;">`Get-Changes` por sí solo replica metadatos, **no** los atributos secretos; los hashes solo salen con `Get-Changes-All`</mark>. Dos consecuencias prácticas:
> - **Falso positivo**: una herramienta (o un informe) que busque «derechos de replicación» sin distinguir marcará como DCSync-capaces a cuentas que solo tienen `Get-Changes`. No lo son. Antes de ponerlo en un report, comprueba los dos GUID.
> - **Falso negativo**: si tienes solo `Get-Changes` y el ataque falla, no es que DCSync "no funcione" — es que te falta el segundo derecho. Si puedes modificar la DACL, añádetelo.
> 
> El tercero, `In-Filtered-Set`, afecta a los atributos del *filtered attribute set* de los RODC; el cuarto, `Synchronize`, fuerza una replicación pero no extrae nada por sí mismo.

# Quién los tiene de verdad

Por diseño: `Domain Admins`, `Enterprise Admins`, `Administrators` y los propios DC. Pero en un dominio real la lista casi nunca se queda ahí, y los añadidos son el vector:

- **Una ACL abusada**: `WriteDACL` o `AllExtendedRights` sobre el objeto del dominio te permite **concederte** los derechos. Es el final de la mayoría de rutas de BloodHound ([[32 - Tácticas de abuso de ACLs]]).
- **La cuenta de sincronización de Entra Connect.** Donde está habilitada la sincronización de hashes de contraseña, Microsoft concede a esa cuenta *Replicate Directory Changes* y *Replicate Directory Changes All* — los dos. Con *express settings* la crea él mismo, con el prefijo **`MSOL_`**, en el contenedor `Users` del dominio raíz del bosque y «with a long, complex password that doesn't expire». <mark style="background: #FFB8EBA6;">No la vas a crackear, pero no hace falta: la credencial está guardada en el servidor de Entra Connect</mark> y de ahí se extrae ([[75 - Entra Connect y la sincronización de identidades]]). Es, en la práctica, una cuenta DCSync-capaz permanente cuyo compromiso equivale al del dominio.
- **Software de backup, DLP o de auditoría de AD**, que pide esos mismos derechos para funcionar y rara vez se revisa después.
- **Exchange heredado**, por los grupos que su esquema añadió históricamente.

Buscar quién los tiene es una consulta concreta, no una impresión:

```powershell
$dn = (Get-ADDomain).DistinguishedName
(Get-Acl "AD:$dn").Access | Where-Object {
    $_.ObjectType -in '1131f6aa-9c07-11d1-f79f-00c04fc2dcd2',
                      '1131f6ad-9c07-11d1-f79f-00c04fc2dcd2'
} | Select-Object IdentityReference, ObjectType, AccessControlType
```

```shell-session
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 -M daclread -o TARGET_DN="DC=inlanefreight,DC=local" ACTION=read
```

# Ejecutar el ataque

```shell-session
$ impacket-secretsdump -just-dc-user krbtgt inlanefreight.local/adunn@172.16.5.5
$ impacket-secretsdump -just-dc-ntlm inlanefreight.local/adunn@172.16.5.5
$ impacket-secretsdump -just-dc -history -pwd-last-set -user-status \
      inlanefreight.local/adunn@172.16.5.5 -outputfile ilfreight
```

```powershell
lsadump::dcsync /domain:inlanefreight.local /user:krbtgt
```

Qué aporta cada opción, que es lo que decide el ruido y la utilidad del volcado:

| Opción | Efecto |
| --- | --- |
| `-just-dc-user <cuenta>` | **Un solo objeto**. La versión quirúrgica y la más silenciosa |
| `-just-dc-ntlm` | Solo hashes NT, sin claves Kerberos — fichero más pequeño, misma ruidosidad |
| `-history` | Añade el **historial** de contraseñas: revela el patrón (`Verano2023!`, `Verano2024!`) y rompe la siguiente rotación |
| `-pwd-last-set` | Fecha del último cambio: prioriza qué crackear |
| `-user-status` | Marca las cuentas deshabilitadas, para no perder GPU en ellas |

<mark style="background: #FF5582A6;">`-just-dc-user krbtgt` frente a `-just-dc` es la diferencia entre una petición de replicación y varios miles</mark>. Si lo que quieres es el Golden Ticket, pide solo `krbtgt`. Desde un Beacon, DCSync es una función de primera clase (`dcsync DOMINIO usuario`) y no hace falta tunelizar `secretsdump` ([[07 - Operar AD desde un C2]]).

# El botín

- El hash de **`krbtgt`** → <mark style="background: #8000E1A6;">Golden Ticket</mark>: forjar TGT arbitrarios ([[60 - Golden ticket]]). El porqué está en [[05 - El PAC por dentro]].
- El hash de **`Administrator`** → Pass-the-Hash inmediato ([[15 - Pass the Hash (PtH)]]).
- Las **cuentas de máquina de los DC** → silver tickets contra el propio DC y, con el `supplementalCredentials`, claves AES para PtT.
- **Todos** los hashes → material de cracking y, con `-history`, el patrón de contraseñas de la organización entera.

Es el equivalente "en caliente" de volcar el [[11 - Ataque a Active Directory y NTDS.dit|NTDS.dit]]: mismo botín, sin copiar el fichero ni tocar la Shadow Copy.

> [!warning]+ Detección: el evento existe, pero casi nunca está encendido
> DCSync genera un **`4662`** sobre el objeto del dominio con el GUID de replicación en el campo `Properties`. El matiz que importa: <mark style="background: #FFB86CA6;">ese evento solo se escribe si la SACL de auditoría del objeto del dominio audita ese acceso, y no es el caso por defecto</mark>. En muchos entornos el log de seguridad no muestra absolutamente nada, y toda la detección recae en la red.
> 
> Ahí sí hay poco que hacer: una petición `DRSUAPI` desde un host que **no figura en el grupo `Domain Controllers`** es anómala por definición, y `Microsoft Defender for Identity` la detecta con una de sus alertas más fiables. No existe el "DCSync sigiloso": existe el DCSync mínimo (`-just-dc-user`), hecho desde un host plausible y en un momento en que el tráfico de replicación no desentone. Si el objetivo es persistencia y no botín, considera que ya tienes mejores opciones ([[63 - Persistencia de directorio]]). Telemetría completa en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> GUID verificados contra el [AD Schema — Extended Rights](https://learn.microsoft.com/en-us/windows/win32/adschema/control-access-rights). Permisos y cuenta de Entra Connect citados de [Entra Connect accounts and permissions](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/reference-connect-accounts-permissions) (consultado 2026-12-26) — Microsoft los nombra *Replicate Directory Changes* / *Replicate Directory Changes All*, y la página no usa el término DCSync ni afirma nada sobre su alcance; la implicación es de esta nota. Opciones de `secretsdump` del [README de Impacket](https://github.com/fortra/impacket).
