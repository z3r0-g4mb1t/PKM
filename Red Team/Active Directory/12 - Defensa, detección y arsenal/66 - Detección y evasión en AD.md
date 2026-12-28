---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Qué telemetría deja cada ataque AD (MDI, EDR, eventos de Windows) y cómo reducir la huella: la contraparte de detección de toda el área"
Fecha de actualización: 2026-12-28
Nota previa: "[[65 - Auditoría avanzada en AD]]"
Nota siguiente: "[[67 - Arsenal de herramientas AD]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---

Todas las notas de esta área apuntan aquí. <mark style="background: #ADCCFFA6;">El AD moderno está fuertemente instrumentado</mark>: `Microsoft Defender for Identity` (MDI) analiza el tráfico del DC, el EDR vigila los endpoints y el SIEM correla los eventos de seguridad de Windows. Esta nota consolida <mark style="background: #FFB86CA6;">qué rastro deja cada técnica y cómo reducirlo</mark>.

> [!important]+ Esta nota es la referencia rápida; la OPSEC a fondo está en su sub-tema
> Lo que sigue es la tabla de consulta "ataque → telemetría → evasión" de un vistazo. El **cómo operar con sigilo a nivel CRTO** —el modelo de detección, recon sigiloso, OPSEC de Kerberos, forjado de tickets y su detección, credential access y movimiento lateral— está desarrollado nota a nota en el sub-tema [[Evasión y OPSEC.base|Evasión y OPSEC]], empezando por [[68 - OPSEC en AD - el modelo de detección y el mindset]].

# El defensor moderno

- **MDI** (antes Azure ATP): sensor en los DCs que detecta reconocimiento LDAP, Kerberoasting, DCSync, PtH/PtT y movimiento lateral casi en tiempo real, correlando comportamiento más que firmas.
- **EDR** (CrowdStrike, SentinelOne, Defender for Endpoint): vigila procesos, inyección y binarios en el endpoint.
- **SIEM**: agrega los eventos de seguridad de todos los DCs y hosts.
- **Honeytokens**: cuentas/SPN/equipos señuelo que solo un atacante tocaría.

# Ataque → telemetría → evasión

| Técnica | Rastro principal | Cómo reducirlo |
| --- | --- | --- |
| LLMNR/NBT-NS poisoning | *honeypot queries*, respuestas anómalas | Relay en vez de crackear; no responder a todo |
| Password spraying | `4625` en volumen desde un origen | Lento, respeta la ventana, usa Kerberos |
| Kerberoasting | `4769` con cifrado `0x17` (RC4) | Solo SPN útiles, en AES, bajo volumen |
| AS-REP roasting | `4768` sin pre-auth | Objetivos concretos, no barrer |
| Recolección BloodHound / enum LDAP | recon LDAP masivo (MDI, evento 1644, `[all_with_list]`) | `DCOnly`, *throttle*, atributos por nombre, `SD_FLAGS 0x4`; detalle en [[19 - Detección y evasión de la enumeración LDAP]] |
| Abuso de ACLs | `5136` (objeto modificado) | Limpieza inmediata del cambio |
| DCSync | `4662` de replicación desde un no-DC | Sin evasión limpia; timing y contexto |
| Golden/Silver Ticket | `4769` anómalos, TGT sin AS-REQ previo | AES, tiempos realistas. **Diamond/Sapphire** (Rubeus `diamond`, impacket `ticketer.py -request -impersonate`) evaden la heurística "TGT sin AS-REQ" al partir de un TGT/PAC legítimo |
| Coacción + relay | autenticación de máquina inesperada | Objetivo puntual, no barridos |
| Acceso RDP/WinRM/MSSQL | `4624` (tipo 10 RDP / tipo 3 WinRM), log operacional de WinRM, activar `xp_cmdshell` | Usa cuentas ya validadas en el grafo; evita `xp_cmdshell` si hay alternativa |
| Movimiento lateral (PsExec/WMI/DCOM) | `7045` (servicio), `4688` (`wmiprvse`→`cmd`), `4698` (tarea) | Prefiere WMI/WinRM sobre PsExec; *named pipes* creíbles → [[46 - Movimiento lateral]] |
| Lectura de LAPS / backup key DPAPI | `4662` sobre `ms-Mcs-AdmPwd`/`msLAPS-*`, acceso `DRSUAPI`/`LSARPC` al DC | Lee solo el host objetivo; extrae la backup key una vez → [[47 - LAPS y DPAPI de dominio]] |
| Snaffling / GPP / SYSVOL | `5145`/`5140` en volumen sobre shares | Apunta a shares conocidos, no barras todos |
| Delegación (unconstrained/constrained/RBCD) | coerción, S4U anómalo, `4741`/`5136` (RBCD) | AES, cuota 0, limpiar atributo → [[38 - Detección y OPSEC de delegación]] |
| ADCS (`ESC1`-`ESC16`) | emisión `4886`/`4887` con SAN/UPN anómalo, logon PKINIT | SAN acotado, no barrer; detalle en [[44 - Persistencia por ADCS y detección]] |
| Abuso de GPO | `ImmediateTaskV2` en SYSVOL, `4698`, `5136` sobre la GPO | Security Filtering, limpiar → [[52 - Detección y OPSEC de GPO]] |
| MSSQL / SCCM | `xp_cmdshell`, coerción UNC, relay al site server | evitar xp_cmdshell, relay puntual → [[55 - Detección y OPSEC de MSSQL y SCCM]] |

# Mapeo a MITRE ATT&CK (para el informe)

Cada técnica del área tiene su ID de ATT&CK (v17); mapearla es lo que convierte un hallazgo en una fila trazable del informe ([[64 - Hardening de Active Directory]]). <mark style="background: #FFB8EBA6;">Varias técnicas de AD no tienen sub-técnica propia</mark> (delegación Kerberos, LAPS, diamond/sapphire); ahí se mapea a la familia más cercana y se indica.

| Técnica del área | ATT&CK | Táctica |
| --- | --- | --- |
| LLMNR/NBT-NS + relay | `T1557.001` | Credential Access |
| Coerción de autenticación | `T1187` | Credential Access |
| Password spraying | `T1110.003` | Credential Access |
| Kerberoasting | `T1558.003` | Credential Access |
| AS-REP roasting | `T1558.004` | Credential Access |
| Enum LDAP / BloodHound | `T1087.002` · `T1069.002` · `T1482` | Discovery |
| Abuso de ACLs / shadow cred | `T1098` | Persistence / Priv-Esc |
| DCSync | `T1003.006` | Credential Access |
| Delegación (U/C/RBCD) | `T1098` + `T1550.003` *(sin sub-técnica dedicada)* | Priv-Esc / Lateral |
| ADCS (`ESC1-16`) | `T1649` | Credential Access |
| Pass the Hash / Ticket | `T1550.002` / `T1550.003` | Lateral Movement |
| Movimiento lateral | `T1021.002` (SMB) · `T1047` (WMI) · `T1021.003` (DCOM) · `T1021.006` (WinRM) · `T1021.001` (RDP) | Lateral Movement |
| LAPS / DPAPI de dominio | `T1555` *(LAPS sin técnica dedicada)* | Credential Access |
| GPP / SYSVOL | `T1552.006` | Credential Access |
| Abuso de GPO | `T1484.001` | Priv-Esc / Defense Evasion |
| Golden / Silver ticket | `T1558.001` / `T1558.002` | Persistence / Priv-Esc |
| Diamond / Sapphire | `T1558` *(variantes, sin sub-ID propio)* | Persistence |
| Trusts (SID history) | `T1134.005` | Priv-Esc |

# Honeytokens: no muerdas el anzuelo

<mark style="background: #FF5582A6;">Un SPN o una cuenta "jugosa" que aparece sin más puede ser un señuelo</mark>: kerberoastearla o autenticarte con ella dispara una alerta de alta fidelidad. Señales: cuenta con SPN pero `lastLogon` nulo, contraseña antigua sin uso, nombre demasiado apetecible (`svc_backup_admin`). Ante la duda, valida el patrón de uso antes de tocarla.

# Principios de evasión

<mark style="background: #8000E1A6;">No existe "AD sigiloso" absoluto; se trata de reducir superficie y elegir el momento</mark>:

- **Prefiere Kerberos/AES** a NTLM/RC4 (menos vigilado, sin *downgrade* sospechoso).
- **Bajo volumen y ritmo humano**: nada de barrer un /16 ni pedir 500 TGS de golpe.
- **Blend**: herramientas nativas y horarios de administración legítima ([[12 - Living Off the Land]]).
- **Limpia**: revierte SPNs, membresías y `KeyCredentialLink` ([[32 - Tácticas de abuso de ACLs]]).

> [!warning]+ El contexto manda
> Varias técnicas (DCSync, Golden Ticket) no tienen evasión real de la telemetría: en un entorno con MDI se detectan sí o sí. La decisión es entonces *cuándo* y *desde dónde* ejecutarlas, asumiendo el ruido. En un Red Team con objetivo de sigilo eso cambia el plan; en un pentest con ventana acordada, se documenta y se sigue.

> [!example]+ Proyecto del catálogo
> La literatura defensiva de despliegue de señuelos se puede leer al revés: el [[05 - Detector de señuelos defensivos en Active Directory]] la convierte en heurísticas ofensivas para puntuar qué objetos del dominio huelen a honeytoken **antes** de tocarlos.
