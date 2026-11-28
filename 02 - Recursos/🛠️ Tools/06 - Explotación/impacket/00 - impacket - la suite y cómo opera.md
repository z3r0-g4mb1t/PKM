---
tags:
  - Active-Directory
  - Linux
  - Tipo/Introduccion
Descripción: "impacket: la suite de scripts que habla los protocolos de Windows desde Linux — familias de ejemplos, autenticación (-k/-hashes) y uso a través de un C2 por SOCKS"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - impacket - scripts clave por tarea]]"
Area: "[[impacket.base|impacket]]"
---
---

<mark style="background: #ADCCFFA6;">`impacket` (Fortra, antes SecureAuth) es una librería Python que implementa los protocolos de red de Windows —SMB, MSRPC, Kerberos, LDAP, MSSQL— y una colección de *scripts* de ejemplo que son, de facto, el kit de AD desde Linux</mark>. En Kali se instalan con el prefijo `impacket-` (`impacket-secretsdump`, `impacket-psexec`…). Donde Rubeus/Mimikatz operan **dentro** de Windows, impacket ataca **desde fuera**, hablando el protocolo por la red.

# Las familias de scripts

| Familia | Scripts | Para qué |
| --- | --- | --- |
| **Ejecución** | `psexec` · `smbexec` · `wmiexec` · `atexec` · `dcomexec` | RCE remoto por distintos protocolos → [[44 - Movimiento lateral]] |
| **Volcado** | `secretsdump` | SAM/LSA locales y **DCSync** del dominio → [[31 - DCSync]] |
| **Kerberos** | `GetUserSPNs` · `GetNPUsers` · `getTGT` · `getST` · `ticketer` · `ticketConverter` · `raiseChild` | roasting, pedir/forjar/convertir tickets → [[26 - Kerberoasting]] · [[58 - Golden ticket]] |
| **Relay / escritura AD** | `ntlmrelayx` · `addcomputer` · `rbcd` · `dacledit` · `owneredit` · `changepasswd` | relay y manipular objetos/ACLs → [[21 - NTLM Relay]] · [[35 - Delegación basada en recursos (RBCD)]] |
| **Enumeración** | `lookupsid` · `samrdump` · `GetADUsers` · `rpcdump` · `netview` | SIDs, usuarios, RPC, sesiones |

# Cómo autentica

Casi todos los scripts comparten la sintaxis de credenciales, y ahí está la mitad del trabajo:

```shell-session
$ impacket-secretsdump 'corp.local/user:Pass123'@10.0.0.5          # contraseña
$ impacket-secretsdump -hashes :<NThash> 'corp.local/user'@10.0.0.5  # pass-the-hash
$ export KRB5CCNAME=user.ccache; impacket-wmiexec -k -no-pass corp.local/user@HOST  # pass-the-ticket
```

<mark style="background: #FFB8EBA6;">`-k -no-pass` con `KRB5CCNAME` apuntando a un `.ccache` es el modo Kerberos</mark>: obligatorio para los ataques que solo funcionan con ticket (constrained/RBCD vía `getST`), y para usar un TGT robado.

# Operarlo desde un C2 (el puente CRTO)

impacket no es un implante: corre en tu Linux. Para usarlo contra una red interna a la que llegas por un Beacon, <mark style="background: #FF5582A6;">abres un **SOCKS** sobre el C2 y lanzas impacket con `proxychains`</mark>:

```shell-session
$ proxychains impacket-secretsdump -k -no-pass corp.local/user@dc01
```

Así el tráfico de protocolo sale desde el host comprometido, no desde tu Kali. El modelo y sus límites (latencia, UDP, Kerberos vs IP) están en [[05 - Operar AD desde un C2]]; los equivalentes Beacon↔impacket, en [[44 - Movimiento lateral]].

> [!info]+ Fuentes
> [fortra/impacket](https://github.com/fortra/impacket), [ejemplos documentados](https://github.com/fortra/impacket/tree/master/examples). Referencia por tarea en [[01 - impacket - scripts clave por tarea]].
