---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Enumeracion
Descripción: "Enumerar ACLs es buscar, entre miles de ACE, los pocos que te dan ventaja — y saber leer el que encuentras antes de actuar sobre él"
Fecha de actualización: 2026-12-29
Nota previa: "[[30 - Primer de abuso de ACLs]]"
Nota siguiente: "[[32 - Tácticas de abuso de ACLs]]"
Area: "[[AD Abuso de ACLs.base|Abuso de ACLs]]"
---

Enumerar ACLs es buscar, entre decenas de miles de ACE, los pocos que te dan ventaja. <mark style="background: #ADCCFFA6;">La división del trabajo es clara: BloodHound **descubre** la ruta, y PowerView o `bloodyAD` la **verifican y la ejecutan**</mark>. Saltarse el segundo paso es cómo se actúa sobre un permiso que ya no existe.

# La pregunta correcta: «¿qué puedo escribir yo?»

Casi todo el material enseña a volcar la ACL de un objetivo y buscar a mano. Es el camino largo. La pregunta operativa es la inversa —qué objetos puede modificar el principal que controlas— y desde Linux [[00 - bloodyAD - leer y escribir el directorio desde Linux|bloodyAD]] la responde directamente:

```shell-session
$ bloodyAD --host dc01.inlanefreight.local -d inlanefreight.local -u forend -p Klmcargo2 get writable
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p Klmcargo2 get writable --otype USER --detail
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p Klmcargo2 get writable --bh
```

`get writable` «retrieve objects writable by client». Sus opciones son las que lo hacen útil:

| Opción | Qué hace |
| --- | --- |
| `--otype {ALL,OU,USER,COMPUTER,GROUP,DOMAIN,GPO}` | Acota el tipo de objeto. `GPO` y `DOMAIN` son los de más impacto |
| `--right {ALL,WRITE,CHILD}` | `WRITE` = puedes modificar; `CHILD` = puedes **crear** objetos dentro |
| `--detail` | «displays attributes/object types you can write/create for the object» |
| `--bh` | «creates a BloodHound-compatible Zip file with the writable objects found» |

<mark style="background: #FF5582A6;">`--detail` es el que convierte el resultado en accionable</mark>: no te dice solo "puedes escribir sobre `mmorgan`", te dice **qué atributos** — y la diferencia entre poder escribir `servicePrincipalName` ([[28 - Kerberoasting|Kerberoasting dirigido]]) y poder escribir `msDS-KeyCredentialLink` ([[32 - Tácticas de abuso de ACLs|shadow credentials]]) es la técnica entera.

Y `--right CHILD` es el que nadie mira: poder **crear** objetos dentro de una OU o un contenedor es un permiso distinto de poder modificar los que ya hay, y habilita rutas como crear una cuenta de equipo para RBCD ([[37 - Delegación basada en recursos (RBCD)]]).

# Leer una ACE: los campos que importan

Desde Windows:

```powershell
Get-DomainObjectACL -Identity mmorgan -ResolveGUIDs | Where-Object {
    $_.ActiveDirectoryRights -match "GenericAll|GenericWrite|WriteDacl|WriteOwner|WriteProperty"
}
```

<mark style="background: #FFB8EBA6;">`-ResolveGUIDs` es imprescindible</mark>: sin él los derechos extendidos aparecen como un GUID crudo en vez de su nombre, y `ForceChangePassword` se lee como `00299570-246d-11d0-a768-00aa006e0529`.

La salida tiene cinco campos y conviene leerlos todos:

| Campo | Qué dice | Trampa |
| --- | --- | --- |
| `IdentityReference` | **Quién** tiene el derecho | Suele venir como SID: resuélvelo |
| `ActiveDirectoryRights` | **Qué** derecho | `WriteProperty` sin más contexto no dice **sobre qué atributo** |
| `ObjectType` | El GUID del atributo o derecho extendido concreto | `00000000-...` = **todos** los atributos |
| `AccessControlType` | `Allow` o `Deny` | Un `Deny` que precede al `Allow` lo anula ([[01 - Descriptores de seguridad de objetos de AD]]) |
| `IsInherited` | Si viene de un padre o se puso aquí | **El que nadie mira** |

> [!important]+ `IsInherited` separa el hallazgo real del ruido
> Es el campo más informativo de la salida y el que casi ningún write-up menciona.
> - **`IsInherited: True`** — la ACE viene de una OU padre y se aplica a **todos** los objetos de ese subárbol. Si la encuentras sobre un usuario, está también sobre los otros 400 de su OU. <mark style="background: #8000E1A6;">Como hallazgo de report es más grave (afecta a muchos objetos) y como vía de ataque te da elección de objetivo</mark>.
> - **`IsInherited: False`** — alguien la puso **en ese objeto concreto, a mano**. Eso casi siempre significa una delegación improvisada que nadie revisó, y es el tipo de ACE que de verdad lleva a algún sitio.
>
> La diferencia también importa al limpiar: borrar una ACE explícita que tú añadiste es seguro; tocar una heredada modifica el padre y afecta a todo el subárbol. Nunca lo hagas.

# El recorrido inverso, y por qué es el que escala

Desde el principal que controlas hacia fuera:

```powershell
$sid = Convert-NameToSid "damundsen"
Get-DomainObjectACL -ResolveGUIDs | Where-Object { $_.SecurityIdentifier -eq $sid }
```

```shell-session
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p Klmcargo2 get object mmorgan --attr nTSecurityDescriptor --resolve-sd
$ nxc ldap 172.16.5.5 -u forend -p Klmcargo2 -M daclread -o TARGET_DN="CN=mmorgan,OU=Employees,DC=inlanefreight,DC=local" ACTION=read
```

El `--resolve-sd` de `bloodyAD` «permissions linked to a security descriptor will be resolved» — sin él recibes el descriptor en binario. Y `--transitive`, combinado con `--resolve-sd`, «will try to resolve foreign SID by reaching trusts»: <mark style="background: #FFB86CA6;">una ACE concedida a un SID de otro dominio es invisible sin eso</mark>, y es justo el tipo de permiso olvidado que sobrevive en un bosque con trusts ([[56 - Primer de trusts de dominio]]).

> [!warning]+ `Find-InterestingDomainAcl` da falsos positivos y tarda
> Es el comando que enseñan todos los cursos y el que menos se usa en un engagement real: recorre el dominio entero, tarda minutos y marca como "interesante" montones de ACE que son el funcionamiento normal de AD —las de `SELF` sobre la propia cuenta, las heredadas de la plantilla por defecto, las de `Exchange Trusted Subsystem`—. Úsalo para una foto general, no para decidir. <mark style="background: #FF5582A6;">Para decidir, `get writable --detail` o el grafo</mark>.

# Verificar antes de ejecutar

BloodHound dice lo que **había** en el momento de la colección ([[01 - Recolección con SharpHound]]). Antes de actuar sobre una ACE del grafo, confírmala contra el DC con uno de los comandos de arriba. Un `GenericAll` que se revocó la semana pasada cuesta media hora y deja un intento fallido en los logs. El criterio para elegir **qué arista de la ruta ejecutar** —y por qué la más corta no suele ser la mejor— está en [[02 - Las aristas de BloodHound y qué técnica es cada una]] y [[04 - Recetario de Cypher ofensivo]].

> [!info]+ Leer ACLs es casi invisible; el riesgo es el volumen
> Consultar `nTSecurityDescriptor` es una lectura LDAP más: no genera `4662` salvo que la SACL del objeto lo audite, y no es el caso por defecto. <mark style="background: #FFB8EBA6;">Lo que delata no es leer una ACL, es leerlas todas</mark> — un `Find-InterestingDomainAcl` es un barrido del dominio entero y encaja en el patrón de reconocimiento LDAP masivo que marca `Microsoft Defender for Identity`. Pide descriptores de objetos concretos. El matiz de los `SD_FLAGS` al pedir solo la DACL y no la SACL está en [[19 - Detección y evasión de la enumeración LDAP]].

> [!example]+ Proyecto del catálogo
> Una arista enumerada no es una arista explotable: el [[24 - Verificador de rutas de Active Directory]] reevalúa cada una con el acceso efectivo real —deny ACE en orden canónico, herencia deshabilitada— para podar los falsos positivos del grafo.

> [!info]+ Fuentes
> Comandos y opciones de `bloodyAD` (`get writable`, `get object --resolve-sd --transitive`) citados de su [User Guide](https://github.com/CravateRouge/bloodyAD/wiki/User-Guide), consultado el 2026-12-26. `dacledit.py` está mergeado en el repositorio principal de [Impacket](https://github.com/fortra/impacket/tree/master/examples), junto a `owneredit.py` y `rbcd.py`. Campos de la ACE conforme a [Microsoft — Access Control Lists](https://learn.microsoft.com/en-us/windows/win32/secauthz/access-control-lists). La lectura operativa de `IsInherited` es elaboración propia.

> [!info]+ El procedimiento completo
> Qué hacer con cada ACE que saque esta enumeración: [[38b - Playbook de abuso de ACLs y delegación]].
