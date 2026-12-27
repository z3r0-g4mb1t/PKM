---
tags:
  - Active-Directory
  - Windows
  - Tipo/Introduccion
Descripción: "Anatomía de la DACL de un objeto de AD: ACE específicos de objeto con GUID, cómo leer un descriptor en SDDL, orden canónico, herencia y AdminSDHolder"
Fecha de actualización: 2026-12-26
Nota previa: "[[00 - El modelo de identidad de Windows y AD]]"
Nota siguiente: "[[02 - Dónde viven las credenciales en Windows]]"
Area: "[[Fundamentos AD.base|Fundamentos AD]]"
---
Todo objeto de AD —cada usuario, grupo, equipo, OU, GPO y el propio objeto del dominio— lleva adosado un **descriptor de seguridad** en el atributo `nTSecurityDescriptor`. <mark style="background: #ADCCFFA6;">El abuso de ACLs no es un bug: es encontrar, entre decenas de miles de ACE legítimos, los pocos que conceden a un principal que controlas un derecho peligroso sobre un objetivo valioso</mark>. Para encontrarlos hay que saber leerlos, y la DACL de AD es bastante más rica que la de un fichero — ahí es donde la mayoría de guías se saltan el porqué y pasan directamente a `Find-InterestingDomainAcl`.

# Las cuatro partes del descriptor

- **Owner** (un SID). Quien posee un objeto puede **siempre** reescribir su DACL, tenga o no un ACE que se lo permita. Esa es la razón de que `WriteOwner` sea una vía de escalada completa: te haces dueño, y de dueño te concedes lo que quieras ([[32 - Tácticas de abuso de ACLs]]).
- **Group**. Vestigio POSIX, irrelevante en la práctica.
- **DACL**. La lista de ACE que concede o deniega.
- **SACL**. No concede nada: define **qué accesos se auditan**. Es la palanca del defensor y el origen del evento `4662`.

# El ACE: genérico frente a específico de objeto

Un ACE básico es una terna *principal + derecho + permitir/denegar*. Eso basta para un fichero. En AD no, porque un objeto tiene decenas de atributos y los permisos se conceden **por atributo** y **por derecho extendido**. Por eso AD usa masivamente los **ACE específicos de objeto** (`ACCESS_ALLOWED_OBJECT_ACE_TYPE`), que añaden dos GUID:

| Campo | Qué significa |
| --- | --- |
| `ObjectType` | **Sobre qué** se concede: el GUID de un atributo, de un conjunto de propiedades o de un derecho extendido |
| `InheritedObjectType` | **A qué clase de hijo** se propaga el ACE al heredarse (solo usuarios, solo equipos…) |

<mark style="background: #FFB8EBA6;">Si `ObjectType` está vacío, el derecho aplica a *todo* el objeto</mark>; si lleva GUID, solo a esa pieza. De ahí la diferencia entre un `GenericAll` sobre una cuenta (control total) y un `WriteProperty` limitado al GUID de `servicePrincipalName` (solo puedes escribirle el SPN… que es exactamente lo que hace falta para un *targeted kerberoasting*).

Y de ahí también el flag `-ResolveGUIDs` de PowerView: <mark style="background: #FF5582A6;">sin él, los derechos extendidos se muestran como un GUID crudo y pasan desapercibidos</mark> entre el ruido ([[31 - Enumeración de ACLs]]).

## Los GUID que hay que reconocer

Verificados contra el esquema de AD, no copiados de una chuleta:

| Derecho extendido | GUID | Qué habilita |
| --- | --- | --- |
| `DS-Replication-Get-Changes` | `1131f6aa-9c07-11d1-f79f-00c04fc2dcd2` | Mitad de DCSync |
| `DS-Replication-Get-Changes-All` | `1131f6ad-9c07-11d1-f79f-00c04fc2dcd2` | La otra mitad: incluye los secretos ([[33 - DCSync]]) |
| `DS-Replication-Get-Changes-In-Filtered-Set` | `89e95b76-444d-4c62-991a-0facbeda640c` | El tercero, el que casi nadie cita; relevante con RODC |
| `User-Force-Change-Password` | `00299570-246d-11d0-a768-00aa006e0529` | Cambiar la contraseña **sin saber la actual** |
| `DS-Replication-Synchronize` | `1131f6ab-9c07-11d1-f79f-00c04fc2dcd2` | Forzar replicación (DCShadow) |

> [!important]+ DCSync necesita dos GUID, no uno
> Los dos primeros se conceden por separado y <mark style="background: #8000E1A6;">hacen falta los dos para volcar secretos</mark>: `Get-Changes` sin `Get-Changes-All` replica metadatos pero no hashes. Al auditar, un principal con solo uno de los dos **no** es un hallazgo de DCSync — es un falso positivo clásico de las herramientas que buscan "replication rights" a bulto.

# Leer un descriptor en SDDL sin equivocarse

Tarde o temprano se ve el descriptor en crudo, en formato **SDDL**. Un ACE se escribe entre paréntesis con los campos en este orden exacto:

```text
ace_type;ace_flags;rights;object_guid;inherit_object_guid;account_sid
```

Así que este ACE, que es el que concede la mitad jugosa de DCSync:

```text
(OA;;CR;1131f6ad-9c07-11d1-f79f-00c04fc2dcd2;;S-1-5-21-2974783224-3764228556-2640795941-1104)
```

se lee: **`OA`** = *object access allowed* (ACE específico de objeto, de tipo permitir) · flags vacíos (no heredado, no se propaga) · **`CR`** = `ADS_RIGHT_DS_CONTROL_ACCESS`, un derecho extendido · el **GUID** dice *cuál* de ellos: `Get-Changes-All` · `InheritedObjectType` vacío · y el SID del beneficiado, RID `1104`, un usuario corriente. <mark style="background: #FF5582A6;">Un usuario sin privilegios con `CR` + ese GUID sobre el objeto dominio es DCSync servido</mark>.

Las letras de derechos que más aparecen sobre objetos del directorio: `CC`/`DC` crear y borrar hijos, `LC` listar hijos, `RP`/`WP` leer y escribir propiedad, `SW` *self-write*, `CR` derecho extendido, `DT` borrar árbol, `LO` listar objeto; más las estándar `SD` borrar, `RC` leer el descriptor, `WD` escribir la DACL (`WriteDacl`), `WO` escribir el owner (`WriteOwner`) y `GA` control total (`GenericAll`).

> [!warning]+ El mismo SDDL significa cosas distintas según el objeto
> Esas nueve letras (`CC`, `DC`, `LC`, `SW`, `RP`, `WP`, `DT`, `LO`, `CR`) están documentadas por Microsoft como *"Directory service object access rights"*. Sobre un **servicio** de Windows significan otra cosa completamente —arrancar, parar, reconfigurar— porque coinciden los **valores numéricos**, no los nombres ([[13 - Permisos débiles en servicios y registro]]). Aquí, sobre objetos de AD, sí son lo que la página dice.

# Orden canónico y herencia

El sistema recorre la DACL **en orden** y se detiene en el primer ACE que resuelve el acceso. El orden canónico pone los **deny** antes que los **allow**, y dentro de cada grupo los explícitos antes que los heredados. Las herramientas de Windows mantienen ese orden al escribir; <mark style="background: #FFB86CA6;">las herramientas ofensivas que añaden un ACE al final no lo rompen, pero tampoco pueden saltarse un `deny` explícito previo</mark>. Si un ataque de ACL "funciona pero no da acceso", el sospechoso es un `deny` heredado.

La herencia se controla con flags en el ACE: `CI` (lo heredan los contenedores), `OI` (lo heredan los objetos), `IO` (*inherit only*: no aplica aquí, solo abajo), `NP` (no se propaga más de un nivel) e `ID` (este ACE **es** heredado). Un ACE puesto en una **OU** con `CI` cae sobre todo lo que cuelgue de ella — por eso un `GenericAll` sobre una OU vale más que sobre una cuenta.

## AdminSDHolder: la herencia que se reaplica sola

Las cuentas y grupos protegidos de AD (Domain Admins, Enterprise Admins, Account Operators, Backup Operators, el propio `krbtgt`…) **no heredan** su DACL de su contenedor. En su lugar, un proceso del PDC Emulator llamado **SDProp** <mark style="background: #ADCCFFA6;">estampa cada 60 minutos la DACL del objeto `AdminSDHolder` sobre todos ellos</mark>, y les pone `adminCount=1`.

Dos consecuencias opuestas y ambas explotables:

- **Defensiva**: si el atacante se concede un ACE sobre Domain Admins, SDProp se lo borra en la siguiente pasada. Las ACL de los grupos críticos no se pueden ensuciar de forma persistente… por esa vía.
- **Ofensiva**: si se lo concede sobre `AdminSDHolder` **mismo**, SDProp se lo propaga él solo a todas las cuentas protegidas, y se lo vuelve a poner cada hora aunque el defensor lo limpie. Es persistencia autorreparable ([[63 - Persistencia de directorio]]).

Y un rastro: <mark style="background: #8000E1A6;">`adminCount=1` se pone al entrar en el grupo pero **no se limpia al salir**</mark>, así que una cuenta con `adminCount=1` que ya no es admin suele conservar la DACL endurecida, la herencia desactivada y una contraseña vieja ([[15 - Filtros de alto valor para el atacante]]).

# Leerlo en la práctica

```powershell
# El descriptor crudo, en SDDL, sin PowerView
(Get-ADObject "DC=inlanefreight,DC=local" -Properties nTSecurityDescriptor).nTSecurityDescriptor.Sddl

# Nativo de Windows, resuelve nombres y derechos extendidos solo
dsacls "DC=inlanefreight,DC=local"

# PowerView: quién tiene qué sobre un objeto
Get-DomainObjectACL -Identity "Domain Admins" -ResolveGUIDs
```

```shell-session
$ bloodyAD -d inlanefreight.local -u forend -p Klmcargo2 --host dc01 get object \
      "DC=inlanefreight,DC=local" --attr nTSecurityDescriptor
```

`dsacls` es el que menos ruido hace y está en cualquier DC: no requiere subir nada. La metodología completa de caza —qué buscar y en qué orden— está en [[31 - Enumeración de ACLs]].

> [!warning]+ Lo que ve el defensor
> Leer una DACL es una operación de **lectura** sobre el objeto, y la SACL decide si se audita. Si el objeto tiene SACL de lectura, cada consulta genera un `4662` con el GUID de la propiedad tocada. <mark style="background: #FFB8EBA6;">Enumerar ACLs con SharpHound sobre todo el dominio produce un volumen de `4662` que un SIEM bien puesto correlaciona</mark>; `dsacls` sobre tres objetos concretos, no. Detalle en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> GUID de derechos extendidos verificados uno a uno contra el esquema de AD en Microsoft Learn — [Control Access Rights](https://learn.microsoft.com/en-us/windows/win32/adschema/control-access-rights) y las páginas de cada derecho (consultado 2026-12-26). Orden de campos y tipos `OA`/`OD` del ACE, de [ACE Strings](https://learn.microsoft.com/en-us/windows/win32/secauthz/ace-strings). Estructura del descriptor: [Access Control Lists](https://learn.microsoft.com/en-us/windows/win32/secauthz/access-control-lists). `AdminSDHolder`/SDProp: [Protected accounts and groups in AD](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-r2-and-2012/dn535499(v=ws.11)).
