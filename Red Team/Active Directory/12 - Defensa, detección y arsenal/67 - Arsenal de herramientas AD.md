---
tags:
  - Active-Directory
  - Windows
  - Linux
  - Pentesting/Post-Explotacion
  - Tipo/Arsenal
Descripción: "El set profesional 2026 para atacar AD, organizado por fase, con los imprescindibles y la migración CrackMapExec→NetExec"
Fecha de actualización: 2026-12-31
Nota previa: "[[66 - Detección y evasión en AD]]"
Nota siguiente: "[[67b - Arsenal AD - las invocaciones que importan]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---

El set profesional 2026 para atacar AD, por fase. <mark style="background: #ADCCFFA6;">La regla del 90%: `NetExec` + `BloodHound` + `impacket` + `Rubeus` cubren casi cualquier engagement AD</mark>; el resto son especialistas. Con ⭐ los imprescindibles.

# Enumeración

| Herramienta | Uso | Nota |
| --- | --- | --- |
| ⭐ `NetExec` (`nxc`) | barrido, enum de usuarios/grupos/shares, exec | <mark style="background: #FFB86CA6;">sustituye a `CrackMapExec` (abandonado 2023)</mark> — set completo en [[00 - NetExec - qué es y la gramática de una invocación\|NetExec]] |
| ⭐ `BloodHound CE` + SharpHound / bloodhound-ce-python | grafo de rutas a DA | CE, no el legacy; metodología y aristas en [[00 - BloodHound CE - qué es y arquitectura\|BloodHound]] |
| `PowerView` / `SharpView` | enum ofensiva desde Windows | legado pero ubicuo → [[00 - PowerView - qué es y su estado hoy\|PowerView]] |
| `ldeep` / `nxc ldap` / `godap` | consultas y enumeración LDAP | `windapsearch` muerto (2020); estado y detalle en [[20 - Arsenal de enumeración LDAP]] |
| `enum4linux-ng` | enum sin credenciales | reescritura del viejo `enum4linux`; uso en [[17 - Bind anónimo y enumeración sin credenciales]] |
| `Snaffler` | credenciales en *shares* | set completo en [[00 - Snaffler - la cadena de clasificadores y el triaje\|Snaffler]] |
| `Kerbrute` | enum de usuarios vía Kerberos | el único que enumera **sin generar fallos de login** — set completo en [[00 - Kerbrute - el oráculo de Kerberos y userenum\|Kerbrute]] |
| `powerview.py` | las funciones de PowerView desde Linux | vivo (`2026.2.2`), al contrario que el original → [[00 - PowerView - qué es y su estado hoy\|PowerView]] |

# Acceso inicial y credenciales

| Herramienta | Uso |
| --- | --- |
| ⭐ `Responder` / `InveighZero` | envenenamiento LLMNR/NBT-NS — set completo en [[00 - Responder - envenenadores y servidores, dos mitades distintas\|Responder]] |
| ⭐ `mitm6` + `ntlmrelayx` | relay IPv6/NTLM (combo potente) ([[23 - NTLM Relay]]) |
| `Coercer` | coacción de autenticación: PetitPotam, PrinterBug, DFSCoerce ([[22 - Coerción de autenticación]]) |
| `DomainPasswordSpray` | spraying desde Windows — la invocación en [[27 - Password Spraying interno]] |
| ⭐ `hashcat` / `john` | cracking offline |

# Kerberos y post-explotación

| Herramienta | Uso |
| --- | --- |
| ⭐ `impacket` | GetUserSPNs, GetNPUsers, secretsdump, ticketer, psexec/wmiexec, raiseChild → [[00 - impacket - la suite y cómo opera\|impacket]] |
| ⭐ `Rubeus` | kerberoasting, PtT, golden/silver/**diamond** tickets (Windows) → [[00 - Rubeus - qué es y cómo opera\|Rubeus]] |
| `mimikatz` | volcado de credenciales, DCSync, golden ticket → [[00 - Mimikatz - qué es y su realidad en 2026\|mimikatz]] |
| `evil-winrm` | shell WinRM desde Linux — uso y huella en [[46 - Movimiento lateral]] |

# Abuso de ACLs, delegación y ADCS

| Herramienta | Uso |
| --- | --- |
| `bloodyAD` / `dacledit.py` | modificar ACLs/objetos desde Linux — `get writable --detail` es la consulta que más rinde → [[00 - bloodyAD - leer y escribir el directorio desde Linux\|bloodyAD]] |
| `pywhisker` / `Whisker` | *shadow credentials* — invocación y prerrequisitos en [[67b - Arsenal AD - las invocaciones que importan]] |
| `Powermad` + `rbcd.py` | crear cuenta de máquina y escribir RBCD ([[37 - Delegación basada en recursos (RBCD)]]) |
| `impacket-findDelegation` | enumerar las tres delegaciones ([[34 - Primer de delegación de Kerberos]]) |
| ⭐ `Certipy` / `Certify 2.0` | enumeración y toda la familia ADCS (`ESC1`-`ESC16`) + golden certificate → [[00 - Certipy - qué es y el flujo de ataque a ADCS\|Certipy]] |

# GPO, MSSQL y SCCM

| Herramienta | Uso |
| --- | --- |
| `SharpGPOAbuse` / `pyGPOAbuse` | abuso de GPO (tarea inmediata, admin local) ([[51 - Abuso de GPO]]) |
| `PowerUpSQL` / `mssqlclient.py` | enumeración y abuso de MSSQL, crawling de enlaces ([[53 - MSSQL en Active Directory]]) |
| `sccmhunter` / `SharpSCCM` | recon y credential harvesting de SCCM/MECM ([[54 - SCCM y MECM en Active Directory]]) |
| `GoldenGMSA` | derivar contraseñas de gMSA desde la KDS root key ([[63 - Persistencia de directorio]]) |

# Identidad híbrida (Entra ID)

| Herramienta | Uso |
| --- | --- |
| `AADInternals` | robar la cuenta de sync, PTASpy, silver ticket de Seamless SSO ([[75 - Entra Connect y la sincronización de identidades]]) |
| `ROADtools` (`roadrecon`/`roadtx`) + `ROADtoken` | enumerar el tenant y abusar del PRT ([[77 - El Primary Refresh Token]]) |
| `GraphRunner` / `TokenTactics` | post-explotación vía Graph y robo de tokens — módulos en [[67b - Arsenal AD - las invocaciones que importan]] |

El puente on-prem↔cloud entero está en el sub-tema [[AD Identidad híbrida.base|Identidad híbrida]].

# Auditoría (lado defensivo)

`PingCastle`, `Group3r`, `ADRecon`, `AD Explorer`, `Purple Knight` — miden la postura del dominio ([[65 - Auditoría avanzada en AD]]).

> [!tip]+ Las que aquí solo salen nombradas
> Este catálogo enruta; las que no tienen set propio (`Coercer`, `mitm6`, `pywhisker`, `Powermad`, `sccmhunter`, `ldeep`, `PowerUpSQL`, `GraphRunner`) llevan su invocación real, su criterio de uso y su fallo típico en [[67b - Arsenal AD - las invocaciones que importan]].

> [!info]+ La migración que no debes olvidar
> Si una guía (incluida la de HTB) usa `crackmapexec`, cámbialo por <mark style="background: #FF5582A6;">`netexec` (`nxc`)</mark>: misma sintaxis, mantenido y con más protocolos. Es el cambio de tooling más importante en AD de los últimos años.

Con esto se cierra el módulo. El recorrido completo arranca en [[06 - Introducción a la enumeración y ataques en AD]].
