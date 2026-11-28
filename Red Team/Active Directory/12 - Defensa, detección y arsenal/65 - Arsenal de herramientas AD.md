---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
  - Tipo/Arsenal
Descripción: El set profesional 2026 para atacar AD, organizado por fase, con los imprescindibles y la migración CrackMapExec→NetExec
Fecha de actualización: 2026-11-23
Nota previa: "[[64 - Detección y evasión en AD]]"
Nota siguiente: "[[66 - OPSEC en AD - el modelo de detección y el mindset]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---
---

El set profesional 2026 para atacar AD, por fase. <mark style="background: #ADCCFFA6;">La regla del 90%: `NetExec` + `BloodHound` + `impacket` + `Rubeus` cubren casi cualquier engagement AD</mark>; el resto son especialistas. Con ⭐ los imprescindibles.

# Enumeración

| Herramienta | Uso | Nota |
| --- | --- | --- |
| ⭐ `NetExec` (`nxc`) | barrido, enum de usuarios/grupos/shares, exec | <mark style="background: #FFB86CA6;">sustituye a `CrackMapExec` (abandonado 2023)</mark> |
| ⭐ `BloodHound CE` + SharpHound / bloodhound-ce-python | grafo de rutas a DA | CE, no el legacy; metodología y aristas en [[00 - BloodHound CE - qué es y arquitectura\|BloodHound]] |
| `PowerView` / `SharpView` | enum ofensiva desde Windows | legado pero ubicuo → [[00 - PowerView - qué es y su estado hoy\|PowerView]] |
| `ldeep` / `nxc ldap` / `godap` | consultas y enumeración LDAP | `windapsearch` muerto (2020); estado y detalle en [[18 - Arsenal de enumeración LDAP]] |
| `enum4linux-ng` | enum sin credenciales | reescritura del viejo `enum4linux` |
| `Snaffler` | credenciales en *shares* | |
| `Kerbrute` | enum de usuarios vía Kerberos | sigiloso |

# Acceso inicial y credenciales

| Herramienta | Uso |
| --- | --- |
| ⭐ `Responder` / `InveighZero` | envenenamiento LLMNR/NBT-NS |
| ⭐ `mitm6` + `ntlmrelayx` | relay IPv6/NTLM (combo potente) ([[21 - NTLM Relay]]) |
| `Coercer` | coacción de autenticación: PetitPotam, PrinterBug, DFSCoerce ([[20 - Coerción de autenticación]]) |
| `DomainPasswordSpray` | spraying desde Windows |
| ⭐ `hashcat` / `john` | cracking offline |

# Kerberos y post-explotación

| Herramienta | Uso |
| --- | --- |
| ⭐ `impacket` | GetUserSPNs, GetNPUsers, secretsdump, ticketer, psexec/wmiexec, raiseChild → [[00 - impacket - la suite y cómo opera\|impacket]] |
| ⭐ `Rubeus` | kerberoasting, PtT, golden/silver/**diamond** tickets (Windows) → [[00 - Rubeus - qué es y cómo opera\|Rubeus]] |
| `mimikatz` | volcado de credenciales, DCSync, golden ticket → [[00 - Mimikatz - qué es y su realidad en 2026\|mimikatz]] |
| `evil-winrm` | shell WinRM desde Linux |

# Abuso de ACLs, delegación y ADCS

| Herramienta | Uso |
| --- | --- |
| `bloodyAD` / `dacledit.py` | modificar ACLs/objetos desde Linux |
| `pywhisker` / `Whisker` | *shadow credentials* |
| `Powermad` + `rbcd.py` | crear cuenta de máquina y escribir RBCD ([[35 - Delegación basada en recursos (RBCD)]]) |
| `impacket-findDelegation` | enumerar las tres delegaciones ([[32 - Primer de delegación de Kerberos]]) |
| ⭐ `Certipy` / `Certify 2.0` | enumeración y toda la familia ADCS (`ESC1`-`ESC16`) + golden certificate → [[00 - Certipy - qué es y el flujo de ataque a ADCS\|Certipy]] |

# GPO, MSSQL y SCCM

| Herramienta | Uso |
| --- | --- |
| `SharpGPOAbuse` / `pyGPOAbuse` | abuso de GPO (tarea inmediata, admin local) ([[49 - Abuso de GPO]]) |
| `PowerUpSQL` / `mssqlclient.py` | enumeración y abuso de MSSQL, crawling de enlaces ([[51 - MSSQL en Active Directory]]) |
| `sccmhunter` / `SharpSCCM` | recon y credential harvesting de SCCM/MECM ([[52 - SCCM y MECM en Active Directory]]) |
| `GoldenGMSA` | derivar contraseñas de gMSA desde la KDS root key ([[61 - Persistencia de directorio]]) |

# Identidad híbrida (Entra ID)

| Herramienta | Uso |
| --- | --- |
| `AADInternals` | robar la cuenta de sync, PTASpy, silver ticket de Seamless SSO ([[73 - Entra Connect y la sincronización de identidades]]) |
| `ROADtools` (`roadrecon`/`roadtx`) + `ROADtoken` | enumerar el tenant y abusar del PRT ([[75 - El Primary Refresh Token]]) |
| `GraphRunner` / `TokenTactics` | post-explotación vía Microsoft Graph y robo de tokens |

El puente on-prem↔cloud entero está en el sub-tema [[AD Identidad híbrida.base|Identidad híbrida]].

# Auditoría (lado defensivo)

`PingCastle`, `Group3r`, `ADRecon`, `AD Explorer`, `Purple Knight` — miden la postura del dominio ([[63 - Auditoría avanzada en AD]]).

> [!info]+ La migración que no debes olvidar
> Si una guía (incluida la de HTB) usa `crackmapexec`, cámbialo por <mark style="background: #FF5582A6;">`netexec` (`nxc`)</mark>: misma sintaxis, mantenido y con más protocolos. Es el cambio de tooling más importante en AD de los últimos años.

Con esto se cierra el módulo. El recorrido completo arranca en [[04 - Introducción a la enumeración y ataques en AD]].
