---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Dentro de un bosque, el abuso de SID History (ExtraSids) lleva de un dominio hijo comprometido al dominio raíz y a Enterprise Admins"
Fecha de actualización: 2026-12-26
Nota previa: "[[56 - Primer de trusts de dominio]]"
Nota siguiente: "[[58 - Abuso de trust cross-forest]]"
Area: "[[AD Trusts de dominio.base|Trusts de dominio]]"
---

Dentro de un bosque, <mark style="background: #FFB86CA6;">comprometer un dominio hijo te entrega el dominio raíz</mark> —y con él `Enterprise Admins`, el control de todo el bosque—. La técnica es el **abuso de SID History** (ataque *ExtraSids*), y funciona porque <mark style="background: #ADCCFFA6;">el filtrado de SIDs no se aplica entre dominios del mismo bosque</mark>: confían por completo unos en otros.

# La idea: SID History y ExtraSids

`SID History` es un atributo pensado para migraciones: permite que una cuenta conserve los SIDs de un dominio anterior. El abuso: <mark style="background: #8000E1A6;">forjas un Golden Ticket para el dominio hijo y le añades, vía SID History, el SID del grupo `Enterprise Admins` del dominio raíz</mark>. El DC raíz confía en ese SID y te trata como admin del bosque.

Esto solo tiene sentido con dos fundamentos claros: qué es un SID y por qué el `-519` es Enterprise Admins ([[00 - El modelo de identidad de Windows y AD]]), y cómo el PAC del ticket transporta esos SIDs de grupo ([[04 - Kerberos por dentro]]) — el ExtraSid es, literalmente, un SID inyectado en el PAC de un ticket forjado.

# El ataque

Necesitas, del dominio hijo ya comprometido: el hash NT de su `krbtgt` (vía [[33 - DCSync]]), el SID del dominio hijo y el SID de `Enterprise Admins` del padre (`…-519`).

Desde **Windows**, con mimikatz o Rubeus:

```powershell
kerberos::golden /user:Administrator /domain:CHILD.inlanefreight.local /sid:<SID-hijo> /krbtgt:<hash> /sids:<SID-EnterpriseAdmins-519> /ptt
```

Desde **Linux**, impacket lo automatiza de punta a punta:

```shell-session
$ raiseChild.py -target-exec <dc-raíz> CHILD.inlanefreight.local/administrator:Password123   # tu resolver DNS debe alcanzar todo el camino hijo→raíz del bosque
```

O manual: `ticketer.py -extra-sid <EA-519> …` + `secretsdump.py` contra el DC raíz. <mark style="background: #FF5582A6;">Con el ticket en memoria, un DCSync contra el DC raíz cierra el bosque.</mark>

> [!info]+ OPSEC: usa AES y considera un Diamond Ticket
> Forjar con el hash NTLM (`/krbtgt:<hash>`) fuerza **RC4**, justo lo que la [[66 - Detección y evasión en AD|detección]] marca. Usa la clave AES: `/aes256:<clave>` (mimikatz) o `-aesKey` (impacket `raiseChild`/`ticketer`). Para más sigilo, un **Diamond Ticket** (`Rubeus diamond /sids:<EA-519>`) parte de un TGT pedido legítimamente (hay `AS-REQ` real) y evade la heurística "TGT sin AS-REQ previo".

> [!info]+ Por qué no lo para el filtrado de SIDs
> La explicación habitual —«dentro del bosque el SID filtering está deshabilitado por defecto»— apunta en la dirección correcta pero no es lo que dice el protocolo. <mark style="background: #ADCCFFA6;">`[MS-PAC]` clasifica los SID y define en qué **fronteras de confianza** se descarta cada clase</mark>, y el `-519` de `Enterprise Admins` pertenece a la clase `ForestSpecific`, que «is filtered out for **QuarantinedWithinForest, CrossForest, External, and QuarantinedExternal** trust boundaries».
>
> <mark style="background: #FF5582A6;">`WithinForest` no aparece en esa lista</mark>. Esa ausencia es el ataque entero: cruzar de un dominio hijo a su padre no descarta el SID privilegiado que has inyectado, porque esa frontera no filtra esa clase. No es una casilla que alguien olvidó marcar; es cómo está definida la confianza intra-bosque.
>
> Se **puede** poner el trust en cuarentena (`TRUST_ATTRIBUTE_QUARANTINED_DOMAIN`, `0x4`, vía `netdom trust /quarantine:yes`), lo que lo convierte en `QuarantinedWithinForest` y reduce lo que pasa al SID `S-1-5-9` y poco más. Casi nadie lo hace, y Microsoft lleva desde 2002 desaconsejándolo expresamente: «SID Filtering should only be applied to external trusts… **It should not be applied to trust relationships within a forest**, as doing so will block replication». Entre bosques el panorama cambia, y por eso [[58 - Abuso de trust cross-forest]] usa otras vías.

> [!important]+ La consecuencia que hay que escribir en el informe
> De aquí sale la frase que el cliente necesita leer: <mark style="background: #8000E1A6;">**el límite de seguridad es el bosque, no el dominio**</mark>. Un dominio hijo "de pruebas", con administradores menos cuidadosos y sin monitorización, es equivalente a un compromiso del bosque completo. Microsoft lo dice casi con esas palabras en `MS02-001`: «if a domain is sufficiently untrustworthy to warrant applying SID Filtering to it… it really should not be a member of the forest».
>
> Es decir: la respuesta correcta a «tenemos un dominio hijo en el que no confiamos del todo» no es filtrar el trust, es **sacarlo del bosque**. Esa recomendación vale más que cualquier lista de configuraciones.
> [!warning]+ Es también persistencia
> Un Golden Ticket forjado con el hash de `krbtgt` sobrevive a cambios de contraseña de usuario y dura hasta que se rota `krbtgt` (dos veces). Es Pass-the-Ticket en su forma más potente ([[16 - Pass the Ticket (PtT)]]); su detección, en [[66 - Detección y evasión en AD]].
