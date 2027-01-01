---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
Descripción: "Constrained delegation: S4U2Self + S4U2Proxy, protocol transition y el truco del alternate service name que convierte un SPN permitido en DCSync"
Fecha de actualización: 2026-12-10
Nota previa: "[[35 - Delegación sin restricciones (unconstrained)]]"
Nota siguiente: "[[37 - Delegación basada en recursos (RBCD)]]"
Area: "[[AD Delegación de Kerberos.base|Delegación de Kerberos]]"
---

<mark style="background: #ADCCFFA6;">La delegación restringida (*constrained*) limita a qué servicios puede delegar una cuenta</mark>, mediante el atributo `msDS-AllowedToDelegateTo` (una lista de SPNs). Microsoft la introdujo para acotar el desastre de la unconstrained. Pero si controlas la cuenta que tiene la delegación, puedes suplantar a cualquier usuario contra esos servicios — y, por un fallo de diseño en cómo se validan los tickets, a menudo contra **muchos más** de los listados.

> [!tip]+ El lienzo de delegación
> Dónde encaja constrained frente a RBCD, y por qué suele ganar la segunda: [[Delegación de Kerberos - qué tienes y qué haces.excalidraw|ver el árbol]].

# Dos variantes: con y sin protocol transition

La diferencia está en un segundo bit del `userAccountControl`:

| Variante | Bit | Qué permite |
| --- | --- | --- |
| **Con protocol transition** | `TRUSTED_TO_AUTH_FOR_DELEGATION` (`0x1000000` = `16777216`) | S4U2Self produce un ticket **forwardable** de cualquier usuario **sin su contraseña** → el ataque funciona solo |
| **Sin protocol transition** ("Kerberos only") | — (solo `msDS-AllowedToDelegateTo`) | S4U2Self produce un ticket **no forwardable** → necesitas conseguir aparte un ticket forwardable del usuario objetivo |

<mark style="background: #FFB86CA6;">La variante con *protocol transition* es la regalada</mark>: con la sola clave de la cuenta delegadora, S4U2Self te fabrica un ticket utilizable de `Administrator`, y S4U2Proxy lo convierte en un ticket hacia el servicio permitido. La variante "Kerberos only" exige un paso extra (un ticket forwardable del usuario, que puedes obtener coaccionándolo o encadenando con RBCD) pero es igual de explotable.

# El ataque con protocol transition

Supón que controlas `SQLSVC$` (su hash/clave, por un spray, un volcado o kerberoasting), y `SQLSVC$` tiene `msDS-AllowedToDelegateTo = cifs/FILE01.inlanefreight.local` con protocol transition. Quieres acceder a `FILE01` **como `Administrator`**:

```mermaid
sequenceDiagram
    participant A as Atacante (clave de SQLSVC$)
    participant KDC
    participant T as FILE01 (objetivo)
    A->>KDC: S4U2Self: TGS de Administrator hacia SQLSVC$
    KDC->>A: TGS(Administrator → SQLSVC$) forwardable
    A->>KDC: S4U2Proxy: con ese TGS, dame Administrator hacia cifs/FILE01
    KDC->>A: TGS(Administrator → cifs/FILE01)
    A->>T: Acceso a FILE01 como Administrator
```

Desde **Windows** con Rubeus (en un solo comando hace S4U2Self + S4U2Proxy):

```powershell
.\Rubeus.exe s4u /user:SQLSVC$ /rc4:<hash NT de SQLSVC$> /impersonateuser:Administrator /msdsspn:cifs/FILE01.inlanefreight.local /ptt
```

Desde **Linux** con impacket:

```shell-session
$ impacket-getST -spn cifs/FILE01.inlanefreight.local -impersonate Administrator inlanefreight.local/SQLSVC$ -hashes :<hash>
$ export KRB5CCNAME=Administrator.ccache
$ impacket-smbexec -k -no-pass FILE01.inlanefreight.local
```

# El truco que rompe el "restringido": alternate service name

Aquí está el fallo de diseño que convierte constrained delegation en una vía a Domain Admin. <mark style="background: #FF5582A6;">El SPN que pides en S4U2Proxy determina el ticket, pero la **clase de servicio** (`cifs`, `http`, `ldap`, `host`…) **no está protegida criptográficamente** dentro del ticket</mark>: el servicio de destino valida el ticket por la cuenta a la que va dirigido, no por la clase exacta. Eso significa que un ticket para `cifs/DC01` se puede **reescribir** (cambiar el `sname`) a `ldap/DC01`, `host/DC01`, `cifs/DC01`, etc. — todos los servicios de la **misma cuenta de máquina**.

<mark style="background: #8000E1A6;">Consecuencia demoledora</mark>: si una cuenta puede delegar a **cualquier** SPN de un DC —aunque sea algo inocuo como `time/DC01` o `cifs/DC01`—, puedes reescribirlo a `ldap/DC01` y hacer **DCSync**; o a `host/DC01`/`cifs/DC01` y ejecutar código en el DC. La "restricción" a un servicio concreto es ilusoria a nivel de host.

```powershell
# Pide el ticket y reescribe la clase de servicio a ldap y host, además del cifs original
.\Rubeus.exe s4u /user:WEB01$ /rc4:<hash> /impersonateuser:Administrator /msdsspn:cifs/DC01.inlanefreight.local /altservice:ldap,host,http /ptt
```

```shell-session
$ impacket-getST -spn cifs/DC01.inlanefreight.local -altservice ldap/DC01.inlanefreight.local -impersonate Administrator inlanefreight.local/WEB01$ -hashes :<hash>
# con el ticket ldap/DC01 como Administrator -> DCSync
$ KRB5CCNAME=Administrator.ccache impacket-secretsdump -k -no-pass -just-dc-user krbtgt DC01.inlanefreight.local
```

# Sin protocol transition

Si la cuenta solo tiene `msDS-AllowedToDelegateTo` (sin el bit de protocol transition), S4U2Self da un ticket **no forwardable** y S4U2Proxy lo rechaza. Necesitas un ticket forwardable del usuario objetivo obtenido por otra vía: coaccionarlo para que se autentique (y capturar/relayar), o <mark style="background: #FFB8EBA6;">encadenar con RBCD</mark> ([[37 - Delegación basada en recursos (RBCD)]]) sobre la propia cuenta delegadora para arrancar la cadena. Es más trabajo, pero el resultado (suplantar al admin contra el servicio permitido) es el mismo.

> [!important]+ El objetivo: a quién suplantar
> S4U2Self acepta **casi** cualquier usuario, pero un principal marcado como *sensitive / cannot be delegated* o miembro de `Protected Users` **no** es suplantable por delegación (el KDC lo rechaza). Elige un admin que no esté protegido así; por eso esos controles ([[64 - Hardening de Active Directory]]) importan tanto del lado defensivo.

> [!info]+ Bronze Bit (CVE-2020-17049): cuando el "no forwardable" y el "no delegable" no te paran
> El **Bronze Bit** (Jake Karnes, NetSPI, 2020) explota que el flag `forwardable` del ticket de S4U2Self viaja en una parte cifrada **con la clave de la cuenta delegadora** —que el atacante ya tiene—, así que **lo puede poner a mano**. Dos consecuencias que anulan los límites de arriba: <mark style="background: #FF5582A6;">(1) la variante "sin protocol transition" pasa a ser explotable sola</mark> (te fabricas tú el ticket forwardable que S4U2Proxy exige, sin coaccionar a nadie); **(2)** permite suplantar incluso a cuentas *sensitive / cannot be delegated* o en `Protected Users` — el límite del callout anterior **desaparece** donde el DC no esté parcheado. Herramientas: `impacket-getST -force-forwardable`, Rubeus. Parcheado en nov-2020 (aplicación reforzada feb-2021): en un DC al día ya no funciona, así que <mark style="background: #FFB8EBA6;">comprueba el nivel de parche</mark> antes — es su único hábitat, igual que noPac ([[49 - Vulnerabilidades bleeding-edge]]).

> [!warning]+ Detección y OPSEC
> El ataque genera `4769` (TGS) con el patrón S4U característico: una cuenta de servicio pidiendo tickets a nombre de un usuario privilegiado hacia el que normalmente no delega. El *alternate service name* y el uso de RC4 añaden señales. `Microsoft Defender for Identity` tiene detección de uso anómalo de delegación. Opsec a fondo en [[38 - Detección y OPSEC de delegación]].
>
> Fuentes: [Microsoft — S4U2Self / S4U2Proxy (MS-SFU)](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-sfu/), [harmj0y — "S4U2Pwnage"](https://posts.specterops.io/s4u2pwnage-36efe1a2777c), [Rubeus s4u](https://github.com/GhostPack/Rubeus), [NetSPI — CVE-2020-17049 Bronze Bit](https://www.netspi.com/blog/technical-blog/network-pentesting/cve-2020-17049-kerberos-bronze-bit-overview/). Base en [[04 - Kerberos por dentro]].
