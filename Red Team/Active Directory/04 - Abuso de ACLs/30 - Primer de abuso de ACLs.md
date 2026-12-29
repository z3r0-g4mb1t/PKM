---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "El modelo de permisos del directorio: qué describe una ACL sobre cada objeto de AD y por qué una ACE mal puesta es una ruta de escalada sin exploit"
Fecha de actualización: 2026-12-29
Nota previa: "[[29b - Playbook de ataques de credenciales]]"
Nota siguiente: "[[31 - Enumeración de ACLs]]"
Area: "[[AD Abuso de ACLs.base|Abuso de ACLs]]"
---

<mark style="background: #ADCCFFA6;">Las ACLs son el modelo de permisos de Active Directory</mark>: cada objeto del directorio —usuario, grupo, equipo, unidad organizativa, incluso el propio dominio— lleva una lista que define quién puede leerlo y, sobre todo, **quién puede modificarlo**. Cuando esos permisos están mal puestos, un usuario sin privilegios puede tener —sin saberlo— derecho a resetear la contraseña de otro, meterse en un grupo o volcar todos los hashes del dominio. <mark style="background: #FFB86CA6;">Son las autopistas de escalada que BloodHound dibuja.</mark>

# ACL, ACE, DACL y SACL

- **ACL** (Access Control List): la lista de permisos de un objeto. Se divide en:
  - **DACL** (Discretionary ACL): quién tiene acceso y con qué derechos. Es la que se abusa.
  - **SACL** (System ACL): qué accesos se auditan (genera los eventos de seguridad).
- **ACE** (Access Control Entry): cada entrada de la DACL. Un ACE = <mark style="background: #FFB8EBA6;">un *principal* + un derecho + sobre qué objeto</mark> (p. ej. "el grupo Help Desk puede `ForceChangePassword` sobre el usuario adunn").

> [!info]+ La base: identidad, token y descriptor de seguridad
> Qué es exactamente un SID, cómo se construye el token con los grupos (incl. anidados) y cómo el sistema compara los SID del token con los ACE del descriptor está explicado a fondo en [[00 - El modelo de identidad de Windows y AD]], y la anatomía del descriptor en AD —ACE específicos de objeto, los GUID de derechos extendidos, cómo se lee un descriptor en SDDL, herencia y `AdminSDHolder`— en [[01 - Descriptores de seguridad de objetos de AD]]. Todo el abuso de ACLs es encontrar un ACE que da a un SID que controlas un derecho peligroso sobre un objetivo valioso.

# Antes de escribir un ACE: ¿va a durar?

Un ACE que escribes puede desaparecer solo, y conviene saber por qué antes de confiar en él como persistencia. El mecanismo se llama **SDProp**, y actúa sobre los objetos protegidos del dominio.

<mark style="background: #ADCCFFA6;">`AdminSDHolder` es un objeto que vive en `CN=AdminSDHolder,CN=System,DC=…` y cuya única función es servir de **plantilla de permisos**</mark>: «the purpose of the AdminSDHolder object is to provide 'template' permissions for the protected accounts and groups in the domain». Cada 60 minutos, en el DC que tiene el rol de emulador de PDC, un proceso compara y corrige:

> «SDProp is a process that runs every 60 minutes (by default) on the domain controller that holds the domain's PDC Emulator (PDCE). […] If the permissions on any of the protected accounts and groups do not match the permissions on the AdminSDHolder object, SDProp resets the permissions.»

Y la corrección no es sutil: «if the size or the binary string is different, the security descriptor on the object is **overwritten** by the security descriptor from the AdminSDHolder object». No se fusiona — se sustituye entero, y la herencia queda deshabilitada.

Los quince objetos y grupos protegidos son: `Account Operators`, `Administrator`, `Administrators`, `Backup Operators`, `Domain Admins`, `Domain Controllers`, `Enterprise Admins`, `Enterprise Key Admins`, `Key Admins`, `Krbtgt`, `Print Operators`, `Read-only Domain Controllers`, `Replicator`, `Schema Admins` y `Server Operators`.

> [!danger]+ El ACE que escribes sobre `Domain Admins` dura menos de una hora
> Es el fallo que más desconcierta: te concedes `GenericAll` sobre `Domain Admins`, lo verificas, funciona… y una hora después no está. <mark style="background: #FF5582A6;">No te han descubierto: te ha sobrescrito SDProp</mark>, porque tu ACE es precisamente la «manual modification to an ACL» que el proceso busca y revierte.
>
> Dos salidas, por orden de preferencia:
> 1. <mark style="background: #FFB86CA6;">Escribir el ACE en el propio `AdminSDHolder`</mark>, no en el grupo. Entonces el proceso que te borraría trabaja **a tu favor**: tu entrada pasa a formar parte de la plantilla que se propaga a los quince objetos protegidos. Es la persistencia de directorio clásica ([[63 - Persistencia de directorio]]).
> 2. Actuar sobre objetos **no** protegidos que lleven a los protegidos — que es, de todos modos, lo que BloodHound suele encontrar.
>
> *(La reversión del ACE del atacante no está afirmada literalmente por Microsoft: las fuentes describen el mecanismo y dicen que «existing processes ensure that permissions are returned to their defaults quickly». Que eso alcance a tu ACE es la lectura obvia del mecanismo, no una cita. Tampoco está documentado si la reversión genera algún evento.)*

> [!important]+ Los huérfanos de `adminCount`: donde un ACE sí persiste
> Aquí hay un hallazgo que casi nadie busca. Cuando se saca a un usuario de un grupo protegido, el atributo `adminCount` **no se limpia**:
>
> > «When a user is removed from a protected group, the adminCount attribute on that user account does not change; the value 1 remains. Furthermore, the status of inheritance is not changed. […] As a result, the user account no longer receives its ACL from the AdminSDHolder object, but it also doesn't inherit any permissions from parent objects.»
>
> Y Microsoft añade que no hay arreglo automático: «there is no automated mechanism to fix inheritance on objects that no longer belong to protected groups; you must deal with orphaned AdminSDHolder objects **manually**».
>
> <mark style="background: #8000E1A6;">Traducido al lado ofensivo: un objeto con `adminCount=1` que ya **no** pertenece a ningún grupo protegido tiene una ACL congelada</mark> — nadie la sobrescribe y nada se hereda encima. Un ACE escrito ahí **persiste indefinidamente**. Es el mejor sitio del directorio para dejar un permiso discreto, y su población crece sola en cualquier dominio con años de rotación de personal.
>
> ```powershell
> # Huérfanos: adminCount=1 que ya no están en ningún grupo protegido
> Get-ADUser -LDAPFilter '(adminCount=1)' -Properties adminCount,MemberOf |
>     Where-Object { $_.MemberOf -notmatch 'Domain Admins|Enterprise Admins|Administrators|Account Operators|Server Operators|Backup Operators|Print Operators|Schema Admins' }
> ```
>
> Para el lado defensivo es exactamente el mismo hallazgo, y uno que se reporta poco: cuentas con herencia rota y permisos obsoletos que nadie revisa. *(La persistencia del ACE en un huérfano se deduce de que SDProp solo compara objetos protegidos; Microsoft no lo afirma de forma explícita.)*

# Los derechos que importan

No todos los ACE son peligrosos. Los que convierten un permiso en escalada:

| Derecho | Qué permite |
| --- | --- |
| `GenericAll` | Control total del objeto. |
| `GenericWrite` | Escribir cualquier atributo (→ SPN falso, *logon script*, *shadow credentials*). |
| `WriteDACL` | Reescribir la propia ACL → auto-concederse `GenericAll` o DCSync. |
| `WriteOwner` | Hacerse dueño del objeto → luego darse permisos. |
| `ForceChangePassword` | Resetear la contraseña sin conocer la actual. |
| `AddSelf` / `Self` | Auto-añadirte a un grupo (solo a ti mismo). |
| `AddMember` (`WriteProperty` sobre `member`) | Añadir a **cualquiera** a un grupo. |
| `AllExtendedRights` | Todos los derechos extendidos: `ForceChangePassword` sobre usuarios, lectura de LAPS sobre equipos y, sobre el **dominio**, DCSync directo (sin pasar por `WriteDACL`). |
| `DS-Replication-Get-Changes*` | Replicar el directorio → [[33 - DCSync]]. |

# Por qué importan: las cadenas

El peligro no es un ACE suelto, sino <mark style="background: #8000E1A6;">encadenarlos</mark>: un usuario cualquiera tiene `AddMember` sobre "Help Desk"; "Help Desk" tiene `ForceChangePassword` sobre un admin de TI; ese admin es admin local del servidor donde hay una sesión de Domain Admin. Tres saltos de ACL y estás en DA. Estas rutas son <mark style="background: #FF5582A6;">invisibles a mano</mark> pero triviales para el grafo.

> [!info]+ BloodHound hace el trabajo pesado
> Encadenar ACLs a mano con PowerView es tedioso y propenso a error. `BloodHound` modela cada ACE como una arista del grafo (`ForceChangePassword`, `GenericWrite`, `AddSelf`…) y te da la ruta directa. La enumeración se ve en [[31 - Enumeración de ACLs]] y el abuso concreto en [[32 - Tácticas de abuso de ACLs]].

> [!info]+ Fuentes
> Modelo de descriptores de seguridad (DACL/SACL/ACE) y derechos: [Microsoft — Access Control Lists](https://learn.microsoft.com/en-us/windows/win32/secauthz/access-control-lists) y [ADSecurity — Scanning AD for ACLs](https://adsecurity.org/?p=3658). El matiz de `AllExtendedRights` sobre el dominio (DCSync sin `WriteDacl`): [SpecterOps — *An ACE Up the Sleeve*](https://specterops.io/wp-content/uploads/sites/3/2022/06/an_ace_up_the_sleeve.pdf). Aristas de ACL en el grafo: [BloodHound — Edges](https://bloodhound.specterops.io/resources/edges/overview). `AdminSDHolder`, el intervalo de SDProp, la lista de objetos protegidos y el comportamiento de `adminCount` al salir de un grupo: [Appendix C — Protected Accounts and Groups in Active Directory](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/security-best-practices/appendix-c--protected-accounts-and-groups-in-active-directory) y [Five common questions about AdminSDHolder and SDProp](https://learn.microsoft.com/en-us/previous-versions/technet-magazine/ee361593(v=msdn.10)) (consultados 2026-12-26).

> [!info]+ El procedimiento completo
> Para operar —del ACE concreto que tienes a la técnica que aplica, delegación incluida— el procedimiento está en [[38b - Playbook de abuso de ACLs y delegación]].
