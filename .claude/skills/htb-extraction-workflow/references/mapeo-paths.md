# Mapeo módulos HTB → carpetas del PKM

Tablas módulo → carpeta destino → estado, por path. Al completar un módulo: actualizar `Estado` aquí **y** marcar la casilla en `📋 Temario.md`. Rutas relativas a `Red Team/` salvo que se indique otra cosa.

### Path CWES (Web Penetration Tester)

| #   | Módulo HTB                          | Carpeta destino                                                                                                      | Estado                    |
| --- | ----------------------------------- | -------------------------------------------------------------------------------------------------------------------- | ------------------------- |
| 1   | Web Requests                        | `Hacking web/Web Requests/` *(lo saltamos, no lo tratamos)*                                                          | -                         |
| 2   | Introduction to Web Applications    | `Hacking web/Web Applications/` *(lo saltamos, no lo tratamos)*                                                      | -                         |
| 3   | Using Web Proxies                   | `Hacking web/01 - Proxies web/`                                                                                           | Completado                |
| 4   | Information Gathering – Web Edition | `Hacking web/02 - Reconocimiento Web/` (notas 00-14)                                                                      | Completado                |
| 5   | Web Fuzzing                         | `Hacking web/02 - Reconocimiento Web/` (notas 15-24, tag `Fuzzing`; el área incluye además **net-new 25-28** [cloud/nuclei/evasión/origen tras WAF] y la **capa operativa senior 29-34**: recon de JS, wordlists a medida, bypass 40x, recon visual, scope/datos y **capstone** `34` [playbook + Canvas de árbol de decisión] — ADR 035. **Canvas rediseñado** (ADR 036): un lienzo por zonas 0-7 con entrada según el tipo de scope [wildcard · apex/lista · IP/ASN · app única], nodos de técnica + herramienta + flag + enlace, puentes a otras áreas y huecos pendientes `35 - Recon autenticado` y `36 - Recon de aplicaciones móviles`)                                                       | Completado                |
| 6   | JavaScript Deobfuscation            | `Hacking web/03 - JavaScript Deobfuscation/` *(crear)*                                                                    | Completado                |
| 7   | Cross-Site Scripting (XSS)          | `Hacking web/04 - XSS/`                                                                                                   | Completado                |
| 8   | SQL Injection Fundamentals          | `Hacking web/05 - SQL Injection/01 - Introducción/` (fundamentos DB/SQL en `Ingenieria/Bases de Datos/`)   | Completado                |
| 9   | SQLMap Essentials                   | `02 - Recursos/🛠️ Tools/SQLMap/` (herramienta → Tools, NO bajo SQL Injection)                                       | Completado                |
| 10  | Command Injections                  | `Hacking web/06 - Command Injection/`                                                                                     | Completado                |
| 11  | File Upload Attacks                 | `Hacking web/07 - File Upload/`                                                                                           | Completado                |
| 12  | Server-side Attacks                 | `Hacking web/{12 - SSRF,13 - SSTI,14 - SSI,15 - XSLT}/` (4 carpetas hermanas · tag `Server-Side`)                                        | Completado                |
| 13  | Login Brute Forcing                 | `Hacking web/09 - Brute Forcing/`                                                                                         | Completado                |
| 14  | Broken Authentication               | `Hacking web/10 - Authentication/`                                                                                        | Completado                |
| 15  | Web Attacks                         | `Hacking web/11 - Web Attacks/` (verb tampering, IDOR, XXE · notas 00-20)                                                 | Completado                |
| 16  | File Inclusion                      | `Hacking web/08 - File Inclusion/`                                                                                        | Completado                |
| 17  | Attacking GraphQL                   | `Hacking web/16 - GraphQL/` (notas 00-07)                                                                                 | Completado                |
| 18  | API Attacks                         | `Hacking web/17 - API Attacks/` (OWASP API Top 10 2023 · notas 00-12)                                                     | Completado                |
| 19  | Attacking Common Applications       | `Hacking web/19 - Common Applications/` — **subcarpeta por app** (~36 notas; **WordPress ampliado a 8 con el módulo 17**) | Completado ✅ (2026-07-16) |
| 20  | Bug Bounty Hunting Process          | `Hacking web/30 - Bug Bounty/` (notas 00-06 · 7 notas; +metodología de caza y mindset/chaining del libro *Real-World Bug Hunting* → ADR 007)                                                                    | Completado ✅ (2026-07-17) |

### Path CWEE (Senior Web Penetration Tester)

| # | Módulo HTB | Carpeta destino | Estado |
| - | - | - | - |
| 1 | Injection Attacks | ⚠️ **NO es SQLi** (XPath+LDAP+PDF) → 3 carpetas hermanas `Hacking web/{22 - XPath Injection,21 - LDAP Injection,23 - PDF Injection}/` (9+7+5 notas) · el "Attacking LDAP" del módulo 19 quedó como nota-puente en `19 - Common Applications/Misc/` enlazando a `21 - LDAP Injection/` (no fusionado) | Completado ✅ (2026-07-16) |
| 2 | Introduction to NoSQL Injection | `Hacking web/20 - NoSQL Injection/` (MongoDB · notas 00-09) | Completado ✅ (2026-07-16) |
| 3 | Attacking Authentication Mechanisms | `Hacking web/10 - Authentication/Avanzado/` | Completado |
| 4 | Advanced XSS and CSRF Exploitation | `Hacking web/04 - XSS/Avanzado/` + `Hacking web/24 - CSRF/` | Completado |
| 5 | HTTPs/TLS Attacks | `Hacking web/26 - HTTPs-TLS/` | Completado |
| 6 | Abusing HTTP Misconfigurations | `Hacking web/25 - HTTP/Misconfigurations/` | Completado |
| 7 | HTTP Attacks | `Hacking web/25 - HTTP/Attacks/` | Completado |
| 8 | Blind SQL Injection | `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Blind/` | Completado |
| 9 | Intro to Whitebox Pentesting | `Hacking web/35 - Whitebox Pentesting/` (19 notas 00-18 + `.base`; metodología ASVS 5.0/WSTG/Secure Code Review Cheat Sheet + caso práctico eval injection NodeJS; net-new: `Detección y evasión`, `Arsenal`. **SAST → `Tools/`**: `Semgrep` [+Opengrep, 4 notas] y `CodeQL` [4 notas]. Tags nuevos `Whitebox`, `Code-Injection`. ADR 016) | ✅ Completado (2026-08-01) |
| 10 | Modern Web Exploitation Techniques | `Hacking web/28 - Modern Exploitation/` (DNS rebinding · second-order · WebSockets · notas 00-17) | Completado |
| 11 | Introduction to Deserialization Attacks | `Hacking web/36 - Deserialización/` (15 notas 00-14 + `.base`; fundamentos [formato PHP byte a byte + `mangling` de propiedades privadas], PHP [sink/lab, object injection, magic methods→RCE, PHAR, PHPGGC], Python [máquina pickle, object injection+RCE, bypass de filtros, jsonpickle/PyYAML/ruamel]; net-new: `Detección y evasión` + `Defensa` + `Arsenal`. Modernizado a 2026: **OWASP A08:2025** [antes 2021], CWE 5.0, `yaml.load` TypeError desde PyYAML 6.0, `jsonpickle safe=True` no asegura, PHAR vive vía `getMetadata()`, erratas de HTB [PHP7 55,1%→24,5%], PEAS muerto→`fickling`, `gASV`→`gAWV` en pickle 3.14. ADR 027) | ✅ Completado (2026-11-20) |
| 12 | Whitebox Attacks | `Hacking web/37 - Whitebox Attacks/` (9 notas 00-08 + `.base`; Level 2 hermano de 35 — ADR 016. Net-new senior: taint tracking manual sink→source, variant analysis + patch-diffing, catálogo de sinks por lenguaje [PHP/Python/Node/Java/.NET/Ruby], internals de framework [Spring+Spring4Shell/SpEL/actuators · Django/Flask/Rails · Node/Laravel/.NET], caso práctico source→sink→PoC, arsenal Semgrep/CodeQL con reglas de variante. ADR 034) | ✅ Completado (2026-12-03) |
| 13 | Advanced SQL Injections | `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Advanced/` | Completado |
| 14 | Advanced Deserialization Attacks | `Hacking web/38 - Deserialización avanzada/` (18 notas 00-17 + `.base`; **Java + .NET** — HTB solo cubre .NET [módulo 240]; **Java es net-new puro**: formato/`readObject`, modelo de gadget chain, URLDNS, Commons-Collections paso a paso [CC1/5/6/7 vs versión de lib y JDK], TemplatesImpl/bytecode [JPMS no lo mata si hay Xalan *shaded* · Atredis 2026], JNDI/Log4Shell [trustURLCodebase], Jackson/Fastjson/XStream/SnakeYAML, ysoserial+GadgetProbe, defensa JEP 290; .NET: formatters [BinaryFormatter retirado .NET 9], decompilación dnSpyEx, ObjectDataProvider, TypeConfuseDelegate, **ViewState end-to-end** [machineKey/blacklist3r/`CVE-2025-53690` Sitecore KEV], ysoserial.net, defensa; net-new: detección/evasión + arsenal cross-link a `36/14`. Primer workstream del push AppSec senior · ADR 033) | ✅ Completado (2026-12-03) |
| 15 | Parameter Logic Bugs | `Hacking web/39 - Lógica de negocio y Parameter Logic Bugs/` (7 notas 00-06 + `.base`; sub-tema net-new de lógica de negocio que cubre los parameter logic bugs: parameter tampering + mass assignment, flujo y máquina de estados, numéricos/moneda/cantidad, límites/descuentos/concurrencia [race de negocio], detección y arsenal. ADR 034) | ✅ Completado (2026-12-03) |

### Path CPTS (Penetration Tester)

Path "Penetration Tester" de HTB Academy — **28 módulos**, ~250 secciones, del reconocimiento al reporting sobre infraestructura empresarial. Certificación **generalista** (red, infra, AD, privesc, web, reporting), no solo web.

Buena parte del path — **los módulos web (5, 14–24)** — ya está cubierta por el trabajo CWES/CWEE y **se reutiliza tal cual**. CPTS aporta net-new sobre todo **red, infraestructura, Active Directory, escalada de privilegios y reporting**.

**Ubicación del contenido net-new**:
- Conocimiento de pentest → `Red Team/Pentesting/`, en **carpetas numeradas por fase / orden lógico del pentest** (`00 - Fases del Pentesting`, `01 - Footprinting`, `02 - Evaluación de vulnerabilidades`, …). Los números de módulos aún no extraídos son **tentativos** — se confirman al llegar.
- **Herramientas** (Nmap, Metasploit, John the Ripper, Hashcat, …) → `02 - Recursos/🛠️ Tools/` como cualquier herramienta, **NO** bajo Pentesting. Su MOC es un `.base` Level 2 propio en la carpeta de la herramienta (patrón `SQLMap.base`).
- Footprinting es **autocontenido** (1 nota ofensiva por servicio en `01 - Footprinting/`) y **cross-linkea** a la nota de **fundamentos del protocolo** (Redes = "cómo funciona"; Footprinting = "cómo enumerar/atacar"). **Cada protocolo de red tiene su nota de fundamentos en `Redes/Protocolos/`** (indexadas por `Protocolos de red.base`; creadas/rellenadas al hacer Footprinting: FTP, SMB, NFS, DNS, SMTP, IMAP-POP3, SNMP, IPMI, SSH, Rsync, R-services, RDP, WinRM, WMI). Los **motores de BBDD** (MySQL, MSSQL, Oracle) van a `Ingenieria/Bases de Datos/` (no a Redes), indexados por `Bases de Datos.base`.

| #  | Módulo HTB | Carpeta destino | Estado |
| -- | ---------- | --------------- | ------ |
| 1  | Penetration Testing Process | `Pentesting/00 - Fases del Pentesting/` (14 notas 00-13 + `.base`; renombradas de los 6 placeholders emoji a la convención numérica; net-new: `Marco legal y regulatorio` [España CP 197bis/264 + RGPD art. 28 + NIS2/DORA/CRA UE + CFAA/DMCA], `Niveles de evasividad y TLPT` [eje 2, TIBER-EU/DORA], `Arsenal de gestión del engagement` [eje 3]; modernizado NVD 2026, EUVD, CVSS v4/EPSS/KEV, MITRE ATT&CK v19, DBIR 2026) | ✅ Completado (2026-07-31) |
| 2  | Getting Started | *(se salta / cherry-pick — primer generalista, contenido cubierto en otros módulos)* | — |
| 3  | Network Enumeration with Nmap | `02 - Recursos/🛠️ Tools/Nmap/` (herramienta → Tools; 10 notas 00-09 + `Nmap.base`) | ✅ Completado (2026-07-18) |
| 4  | Footprinting | `Pentesting/01 - Footprinting/` (22 notas 00-21 + `Footprinting.base`; **net-new 2026-11-28**: `17 - Data stores NoSQL y caché` [Redis/Mongo/ES/Memcached], `18 - Servicios de gestión y contenedores` [Docker API/Kubelet/JMX/AJP-Ghostcat], `19 - Acceso remoto misceláneo` [VNC/Telnet/X11] — Detección/Arsenal renumeradas a 20/21 vía `renameFile`; fundamentos de protocolo en `Redes/Protocolos/` [11 notas + `Protocolos de red.base`] y BBDD en `Ingenieria/Bases de Datos/` [MSSQL, Oracle]) · **overhaul a nivel RTO senior (2026-11-28, ADR 032)**: notas por servicio (04-16) reescritas de 0 con tradecraft, OPSEC a fondo (Event IDs, telemetría) y CVEs 2024-26; fundamentos de `Redes/Protocolos` [FTP, SMB, NFS, DNS, SMTP, IMAP-POP3, SNMP, IPMI, SSH, RDP, WinRM, WMI] e `Ingenieria/BBDD` [MSSQL, Oracle] modernizados (`==`→`<mark>`, callouts, FTPS/SFTP, SPF/DKIM/DMARC, RAKP, Terrapin, double-hop) | ✅ Completado (2026-07-18) · ✅ Overhaul senior (2026-11-28) |
| 5  | Information Gathering – Web Edition | `Hacking web/02 - Reconocimiento Web/` | ✅ Contenido web |
| 6  | Vulnerability Assessment | `Pentesting/02 - Evaluación de vulnerabilidades/` (7 notas 00-06 + `.base`; **Nessus** [4 notas] y **OpenVAS** [2 notas] → `02 - Recursos/🛠️ Tools/`, como Nmap) | ✅ Completado (2026-07-18) |
| 7  | File Transfers | `Pentesting/03 - Transferencia de archivos/` (12 notas 00-11 + `.base`; misc/protegidas/catching/LotL + detección/evasión + arsenal) | ✅ Completado (2026-07-19) |
| 8  | Shells & Payloads | `Pentesting/04 - Shells y Payloads/` (13 notas 00-12 + `.base`; incl. detección/evasión + arsenal) | ✅ Completado (2026-07-18) |
| 9  | Using the Metasploit Framework | `02 - Recursos/🛠️ Tools/Metasploit/` (**rehecho desde 0**: 14 notas 00-13 + `Metasploit.base`, patrón Nmap) | ✅ Completado (2026-07-18) |
| 10 | Password Attacks | `Pentesting/05 - Ataques a contraseñas/` (19 notas 00-18 + `.base`; **John the Ripper** y **Hashcat** → `Tools/` con `.base` propio) | ✅ Completado (2026-07-18) |
| 11 | Attacking Common Services | `Pentesting/06 - Ataque a servicios comunes/` (12 notas 00-11 + `.base`; SMB dividido en 2 [acceso / RCE-lateral]; Latest Vulns fusionadas y modernizadas [EternalBlue, SMBGhost, BlueKeep, ProxyLogon/ProxyShell]; detección/evasión + arsenal net-new; NetExec sobre CrackMapExec; tag `Servicios-Comunes`) · **overhaul a nivel RTO senior (2026-11-28, ADR 032)**: ataques por servicio reescritos de 0 (FTP, SMB [acceso + RCE/lateral con coerción→relay→ADCS], SQL [impersonation, Kerberoasting, UDF/CLR/OLE], RDP, DNS [ADIDNS, tunneling], correo [device-code phishing, SPF/DMARC bypass]); `crackmapexec`→`nxc` migrado en todos los comandos; CVEs 2024-26 (CrushFTP 54309/31161, GoAnywhere 10035, regreSSHion); OPSEC a fondo con Event IDs; notas transversales (00/01/02/10/11) verificadas ya-senior | ✅ Completado (2026-07-23) · ✅ Overhaul senior (2026-11-28) |
| 12 | Pivoting, Tunneling & Port Forwarding | `Pentesting/07 - Pivoting y túneles/` (17 notas 00-16 + `.base`; **Ligolo-ng** net-new, detección/evasión, arsenal; rpivot plegado en arsenal; **`14 - Canales encubiertos y salto de air-gap`** net-new de *Cyberjutsu*, modernizado con la investigación de Guri/BGU — RAMBO/PIXHELL 2024) | ✅ Completado (2026-07-19; air-gap 2026-08-03) |
| 13 | Active Directory Enumeration & Attacks | `Red Team/Active Directory/Enumeración y Ataques/` (**área propia** · 6 sub-temas Level-2 · 27 notas 00-26 · Linux/Windows unificados por técnica; las 5 notas AD de `05` [NTLM-Kerberos/PtH/PtT/Pass the Certificate/NTDS.dit] **cross-linkeadas, no movidas**) | ✅ Completado (2026-07-21) |
| 14 | Using Web Proxies | `Hacking web/01 - Proxies web/` | ✅ Contenido web |
| 15 | Attacking Web Applications with Ffuf | `Hacking web/02 - Reconocimiento Web/` (Fuzzing, metodología) + `02 - Recursos/🛠️ Tools/Ffuf/` (8 notas 00-07 + `Ffuf.base`, referencia de la herramienta) | ✅ Contenido web + tool (2026-07-19) |
| 16 | Login Brute Forcing | `Hacking web/09 - Brute Forcing/` | ✅ Contenido web |
| 17 | SQL Injection Fundamentals | `Hacking web/05 - SQL Injection/` | ✅ Contenido web |
| 18 | SQLMap Essentials | `02 - Recursos/🛠️ Tools/SQLMap/` | ✅ Contenido web |
| 19 | Cross-Site Scripting (XSS) | `Hacking web/04 - XSS/` | ✅ Contenido web |
| 20 | File Inclusion | `Hacking web/08 - File Inclusion/` | ✅ Contenido web |
| 21 | File Upload Attacks | `Hacking web/07 - File Upload/` | ✅ Contenido web |
| 22 | Command Injections | `Hacking web/06 - Command Injection/` | ✅ Contenido web |
| 23 | Web Attacks | `Hacking web/11 - Web Attacks/` | ✅ Contenido web |
| 24 | Attacking Common Applications | `Hacking web/19 - Common Applications/` | ✅ Contenido web |
| 25 | Linux Privilege Escalation | `Pentesting/08 - Escalada de privilegios Linux/` (25 notas 00-24 + `.base`; detección/evasión + arsenal net-new; CVEs 2021-2025 [PwnKit, Baron Samedit, Dirty Pipe, Looney Tunables, GameOver(lay), sudo 2025, nf_tables] y escapes de contenedores [runc, K8s] modernizados) | ✅ Completado (2026-07-22) |
| 26 | Windows Privilege Escalation | `Pentesting/09 - Escalada de privilegios Windows/` (26 notas 00-25 + `.base`; familia Potato [GodPotato/PrintSpoofer], UAC, CLFS/PrintNightmare/SeriousSAM modernizados; detección/evasión + arsenal net-new) | ✅ Completado (2026-07-22) |
| 27 | Documentation & Reporting | `Pentesting/10 - Documentación y reporting/` (9 notas 00-08 + `.base`; Notetaking y Components divididas en 2; arsenal net-new modernizado [SysReptor, Ghostwriter, PlexTrac]; sin nota de detección/evasión [N/A en reporting]; tag `Reporting`) | ✅ Completado (2026-07-23) |
| 28 | Attacking Enterprise Networks | `Pentesting/11 - Ataque a redes empresariales/` (18 notas 00-17 + `.base`; **capstone en modo playbook + cadena de ataque**: no reexplica técnicas [las enlaza], desarrolla las transiciones/decisiones/callejones sin salida y solo lo net-new; net-new: `Detección y respuesta a lo largo de la cadena` [eje 2], `Arsenal del engagement completo` [eje 3]; modernizado CME→NetExec, BloodHound→CE, firma SMB 24H2, wkhtmltopdf archivado, XSS Hunter self-hosted, Ligolo-ng, GodPotato) | ✅ Completado (2026-07-31) |

### Path COAE (AI Red Teamer)

Path "AI Red Teamer" de HTB Academy (id 418, desarrollado con **Google**) — **12 módulos**. Certificación **HTB COAE** (*Certified Offensive AI Expert*), examen práctico de 7 días.

**Ubicación del contenido — el path se reparte en tres áreas** (decisión estructural del 2026-07-28, ver ADR 008):

- **Fundamentos de IA/ML** ("cómo funciona") → `Ingenieria/Inteligencia Artificial/`, siguiendo la regla *fundamentos ≠ ofensiva* y el precedente Footprinting↔`Redes/Protocolos` y SQLi↔`Ingenieria/Bases de Datos`.
- **Aplicaciones defensivas** (detectores ML: spam, anomalías de red, malware) → `Blue Team/05 - IA aplicada a la defensa/`. **Ojo con la distinción**: `05` es *IA para defender* (detectores ML); `07 - Defensa de sistemas de IA` es *defender la IA* (guardrails, entrenamiento adversarial, safety tuning). Son temas distintos y Level-2 separados.
- **Contenido ofensivo** → `Red Team/AI Hacking/`, en carpetas numeradas por módulo del path (`00 - Fundamentos de Red Teaming AI`, `01 - Prompt Injection`, …). Los números de módulos no extraídos son **tentativos**.
- **Herramientas** → `02 - Recursos/🛠️ Tools/` con su `.base` Level 2, como cualquier herramienta. Creadas (2026-07-28): **`Garak`** (4 notas), **`PyRIT`** (4), **`Fickling`** (2), **`ModelScan`** (2), **`Picklescan`** (1). Pendiente: `promptfoo` — **en espera deliberada** hasta que se cierre la adquisición por OpenAI (anunciada marzo 2026). `ART`, `TextAttack` y el resto siguen en la nota de arsenal del módulo 3.

| #  | ID  | Módulo HTB | Carpeta destino | Estado |
| -- | --- | ---------- | --------------- | ------ |
| 1  | 290 | Fundamentals of AI | `Ingenieria/Inteligencia Artificial/{00 - Fundamentos de Machine Learning,01 - Deep Learning e IA generativa}/` (23 notas; **`Transformers y el mecanismo de atención` net-new** — HTB no lo cubre y es la base de todo el path) | ✅ Completado (2026-07-28) |
| 2  | 292 | Applications of AI in InfoSec | **Partido**: pipeline → `Ingenieria/Inteligencia Artificial/02 - Entorno y pipeline de ML/` (6 notas); detectores → `Blue Team/05 - IA aplicada a la defensa/` (9 notas, incl. `Límites y evasión de los detectores ML` net-new) | ✅ Completado (2026-07-28) |
| 3  | 294 | Introduction to Red Teaming AI | `Red Team/AI Hacking/00 - Fundamentos de Red Teaming AI/` (14 notas 00-13 + `Red Teaming AI.base`; net-new: `MITRE ATLAS y NIST AI RMF`, `Superficie de ataque por familia de modelos`, `Detección y evasión`, `Arsenal`) | ✅ Completado (2026-07-28) |
| 4  | 297 | Prompt Injection Attacks | `AI Hacking/01 - Prompt Injection/` (16 notas 00-15 + `Prompt Injection.base`; **`garak` extraído a `02 - Recursos/🛠️ Tools/Garak/`** [4 notas + `Garak.base`]; net-new: `EchoLeak y la exfiltración zero-click`, `ASCII smuggling y payloads invisibles`, `Jailbreaks multi-turno y de contexto`, `Detección y evasión`) | ✅ Completado (2026-07-28) |
| 5  | 307 | LLM Output Attacks | `AI Hacking/03 - LLM Output Attacks/` (17 notas 00-16 + `.base`; net-new: `Slopsquatting y alucinación de paquetes`, `Detección y evasión`, `Arsenal`; regulación actualizada al **Digital Omnibus on AI** de julio 2026) | ✅ Completado (2026-07-28) |
| 6  | 302 | AI Data Attacks | `AI Hacking/10 - Ataques a los datos/` (**19 notas 00-18** tras ADR 038, antes 16 + `.base`; label flipping · clean label · trojan/backdoor CNN · pickle y esteganografía en tensores; net-new: `Detección y evasión`, `Arsenal`; **errata OWASP de HTB corregida**) | ✅ Completado (2026-07-28) |
| 7  | 315 | Attacking AI - Application and System | **Partido en 2 Level-2 hermanos** (ADR 011): `AI Hacking/11 - Aplicación y sistema/` (**13 notas 00-12** tras ADR 038, antes 11 + `.base`; reverse engineering/robo · DoS/sponge · componentes integrados · rogue actions · almacenamiento inseguro · deployment tampering · stack ML · MLflow · detección · arsenal) + `AI Hacking/05 - MCP y seguridad de agentes/` (13 notas 00-12 + `MCP.base`; **`mcp-scan` → `02 - Recursos/🛠️ Tools/MCP-Scan/`** [3 notas + `.base`]; net-new: OAuth/spec security, CVEs 2025-2026, detección, arsenal). **MCP modernizado a la spec final 2026-07-28 stateless** (HTB enseña el handshake ya eliminado) | ✅ Completado (2026-07-29) |
| 8  | 318 | AI Evasion - Foundations | `AI Hacking/12 - Evasión de modelos/` (**7 notas 00-06** tras ADR 038, antes 6 + `.base`; GoodWords sobre Naive Bayes · caja blanca/negra con bandits UCB; net-new: `Detección y defensa`, `Arsenal` [compartidos con #9]) | ✅ Completado (2026-07-29) |
| 9  | 319 | AI Evasion - First-Order Attacks | `AI Hacking/13 - Ataques de primer orden/` (5 notas 00-04 + `.base`; normas Lp · FGSM/Hölder · I-FGSM/PGD · DeepFool/ρ_adv; detección y arsenal reutilizan los de #8) | ✅ Completado (2026-07-29) |
| 10 | 320 | AI Evasion - Sparsity Attacks | `AI Hacking/14 - Ataques dispersos/` (10 notas 00-09 + `.base`; EAD/ElasticNet con operadores proximales y FISTA · JSMA de un píxel y por pares; **detección/defensa y arsenal reutilizan los de #8**, extendidos con el hueco $L_0$: ablación aleatoria, filtrado de mediana, sAT/sTRADES, σ-zero, Sparse-RS, SparseFool) | ✅ Completado (2026-07-29) |
| 11 | 335 | AI Privacy | `AI Hacking/15 - Privacidad en IA/` (**14 notas 00-13** tras ADR 038, antes 12 + `.base`; MIA con shadow models · DP-SGD/Opacus · PATE; net-new: `Detección y evasión`, `Arsenal para auditoría`. **Errata metodológica de HTB corregida**: la "ventaja" del ataque está mal calculada por el desbalance 2:1 — la real es ~5 puntos, no 19. Modernizado con LiRA, RMIA y TPR@low-FPR) | ✅ Completado (2026-07-29) |
| 12 | 322 | AI Defense | `Blue Team/07 - Defensa de sistemas de IA/` (**14 notas 00-13** tras ADR 038, antes 11; guardrails [tradicionales · IA · librerías · servicios] · entrenamiento adversarial min-max · adversarial tuning con LoRA; net-new: `Límites de las defensas y cómo se rompen` como puente ofensivo) | ✅ Completado (2026-07-29) |

### Path CWPE (Wi-Fi Penetration Tester)

Path "Wi-Fi Penetration Tester" de HTB Academy (id **421**) — **10 módulos**, 170 secciones. Certificación **HTB CWPE** (*Certified Wi-Fi Pentesting Expert*). Seguridad ofensiva de **802.11** de punta a punta: capa física y de enlace, WPS, WEP, WPA/WPA2, evil twins, WPA3/SAE, portales cautivos, cracking y Wi-Fi corporativo con 802.1X/EAP.

**Ubicación del contenido — se reparte en tres áreas** (ADR 014):

- **Fundamentos del estándar** ("cómo funciona": generaciones, bandas y canales, arquitectura BSS/ESS, anatomía de la trama MAC) → `Redes/Protocolos/Wi-Fi (802.11)/`, indexado por `Protocolos de red.base`. Misma regla *fundamentos ≠ ofensiva* que Footprinting↔`Redes/Protocolos` y SQLi↔`Ingenieria/Bases de Datos`.
- **Contenido ofensivo** → `Red Team/Hacking Wi-Fi/`, en carpetas numeradas por módulo del path (`00 - Fundamentos del pentesting Wi-Fi`, `01 - Ataques a WPS`, …). Los números de módulos no extraídos son **tentativos**.
- **Herramientas** → `02 - Recursos/🛠️ Tools/` con su `.base` Level 2. Creadas (2026-08-01): **`Aircrack-ng`** (la suite entera), **`Reaver`** (familia de ataque WPS por PIN: reaver+wash, bully, pixiewps, OneShot — agrupadas porque wash se distribuye con reaver, bully es una reimplementación suya y pixiewps lo invocan ambos), **`MDK4`**. Creadas (2026-08-04, módulos 312/305): **`hcxtools`** (4 notas — incluye `hcxdumptool`, que es otro repositorio pero se usa siempre con la suite), **`EAPHammer`** (3), **`Kismet`** (3), **`hostapd`** (3 — incluye el fork `hostapd-mana`), **`Wifiphisher`** (2). Además **`Hashcat` ampliado de 2 a 6 notas** (modos combinator/híbridos, máscaras y charsets, backends y tuning, nube y rigs), porque el módulo 312 es en su mayor parte mecánica de hashcat, no de Wi-Fi.

`Hacking Wi-Fi/Wi-Fi Pentesting.base` **es Level 1** (índice de sub-temas), no Level 2: con 10 módulos el área agrupa varios sub-temas. Cada módulo tiene su Level 2 propio.

**Tags** — familia jerárquica `Wi-Fi/…` siguiendo el patrón `IA/…` (ADR 014): `Wi-Fi` (paraguas), `Wi-Fi/802.11`, `Wi-Fi/WEP`, `Wi-Fi/WPS`, y a futuro `Wi-Fi/WPA`, `Wi-Fi/WPA3`, `Wi-Fi/Evil-Twin`, `Wi-Fi/Enterprise`. El tag legacy `Pentesting/Wi-Fi` **queda retirado** — `Pentesting/…` está reservado en el vault para el eje de **fase**, no de área.

| #  | ID  | Módulo HTB | Carpeta destino | Estado |
| -- | --- | ---------- | --------------- | ------ |
| 1  | 222 | Wi-Fi Penetration Testing Basics | `Hacking Wi-Fi/00 - Fundamentos del pentesting Wi-Fi/` (11 notas 00-10 + `Fundamentos Wi-Fi.base`) + `Tools/Aircrack-ng/` (7 notas + `.base`) + `Redes/Protocolos/Wi-Fi (802.11)/` (3 notas net-new: estándar/generaciones, bandas y regulación, arquitectura y trama MAC) | ✅ Completado (2026-08-01) |
| 2  | 186 | Attacking Wi-Fi Protected Setup (WPS) | `Hacking Wi-Fi/01 - Ataques a WPS/` (13 notas 00-12 + `WPS.base`) + `Tools/Reaver/` (4 notas: reaver+wash, bully, pixiewps, OneShot) + `Tools/MDK4/` (1 nota) | ✅ Completado (2026-08-01) |
| 3  | 185 | Wired Equivalent Privacy (WEP) Attacks | `Hacking Wi-Fi/02 - Ataques a WEP/` (13 notas 00-12 + `WEP.base`) | ✅ Completado (2026-08-01) |
| 4  | 282 | Attacking WPA/WPA2 Wi-Fi Networks | `Hacking Wi-Fi/03 - Ataques a WPA-WPA2/` *(crear)* | Pendiente |
| 5  | 291 | Wi-Fi Evil Twin Attacks | `Hacking Wi-Fi/04 - Evil Twin/` *(crear)* | Pendiente |
| 6  | 304 | Attacking WPA3 Wi-Fi Networks | `Hacking Wi-Fi/05 - Ataques a WPA3/` *(crear)* | Pendiente |
| 7  | 299 | Bypassing Wi-Fi Captive Portals | `Hacking Wi-Fi/06 - Portales cautivos/` *(crear)* | Pendiente |
| 8  | 312 | Wi-Fi Password Cracking Techniques | `Hacking Wi-Fi/07 - Cracking de contraseñas Wi-Fi/` (12 notas 00-11 + `Cracking Wi-Fi.base`) + `Tools/hcxtools/` (4) + **`Tools/Hashcat/` ampliado** (2→6) + `Redes/Protocolos/Wi-Fi (802.11)/` (2 net-new: RSN/4-way handshake, WPA3/SAE/OWE) | ✅ Completado (2026-08-04) |
| 9  | 298 | Wi-Fi Penetration Testing Tools and Techniques | `Hacking Wi-Fi/08 - Herramientas y técnicas/` *(crear)* | Pendiente |
| 10 | 305 | Attacking Corporate Wi-Fi Networks | `Hacking Wi-Fi/09 - Wi-Fi corporativo/` (14 notas 00-13 + `Wi-Fi corporativo.base`; **capstone en modo playbook**: no reexplica AD, lo enlaza) + `Tools/{EAPHammer,Kismet,hostapd,Wifiphisher}/` (3+3+3+2) | ✅ Completado (2026-08-04) |

### Path CAPE (Active Directory Penetration Tester)

Path "Active Directory Penetration Tester" de HTB Academy (id **417**) — **15 módulos**. Certificación **HTB CAPE** (*Certified Active Directory Penetration Expert*). Pentesting especializado y a fondo de **Active Directory** y los componentes que lo rodean: enumeración, Kerberos, abuso de DACLs, NTLM relay, ADCS, trusts, movimiento lateral, C2 y evasión.

**Solapamiento con CPTS**: el módulo #1 (143, *AD Enumeration & Attacks*) **ya está hecho** como CPTS #13 → `Red Team/Active Directory/`, y se reutiliza. El resto son net-new, más profundos y por herramienta/técnica concreta.

**Ubicación del contenido** (sigue el patrón del área AD ya existente):
- **Contenido ofensivo de AD** → `Red Team/Active Directory/`, en Level-2 por sub-tema. El módulo 22 (*Active Directory LDAP*) entró como sub-tema **`02 - LDAP y enumeración`** (8 notas, hoy 11-18 + `AD LDAP.base`): ver "Estructura del área Active Directory" abajo.
- **Fundamentos** (LDAP como protocolo) → cross-link a `Red Team/Hacking web/21 - LDAP Injection` (la vuln) y a los fundamentos; no se reexplica.
- **Herramientas** → `02 - Recursos/🛠️ Tools/` con su Level-2, como siempre.

| #  | ID  | Módulo HTB | Carpeta destino | Estado |
| -- | --- | ---------- | --------------- | ------ |
| 1  | 143 | Active Directory Enumeration & Attacks | `Red Team/Active Directory/` (**reutilizado de CPTS #13** · 6 Level-2 · 27 notas) | ✅ Reutilizado |
| 2  | 22  | Active Directory LDAP | `Red Team/Active Directory/02 - LDAP y enumeración/` (8 notas 10-17 + `AD LDAP.base`; fundamentos LDAP/BIND/rootDSE, filtros RFC 4515 + 4 matching-rule OIDs, filtros de alto valor [UAC/kerberoast/deleg/RBCD/shadow-creds/LAPS/gMSA], herramientas integradas, bind anónimo + cLDAP, enum con credenciales; net-new `Detección y evasión` + `Arsenal`. Modernizado: LDAP signing 2026 + `CVE-2026-70229`, ADWS/SOAPy, `windapsearch`/PowerView muertos→ldeep/NetExec/BloodHound CE, `Get-WmiObject`→`Get-CimInstance`; erratas de HTB [bind anónimo "común", RSAT gist, 3 OIDs→4, MaxValRange 1000→1500]. Las 4 secciones solapadas [AD Overview, Why Enumerate, Rights & Privileges, NT AUTHORITY\SYSTEM] **enriquecidas + cross-linkeadas**, no duplicadas. ADR 027) | ✅ Completado (2026-11-20) |
| 3  | 68  | Active Directory PowerView | `Red Team/Active Directory/` *(tentativo · tool → `Tools/PowerView` o `.py`)* | Pendiente |
| 4  | 69  | Active Directory BloodHound | `Red Team/Active Directory/` + `Tools/BloodHound` *(tentativo)* | Pendiente |
| 5  | 263 | Windows Lateral Movement | `Red Team/Active Directory/` *(tentativo)* | Pendiente |
| 6  | 84  | Using CrackMapExec | `02 - Recursos/🛠️ Tools/NetExec/` *(CME→NetExec · tentativo)* | Pendiente |
| 7  | 25  | Kerberos Attacks | `Red Team/Active Directory/` *(tentativo · complementa Kerberoasting #11)* | Pendiente |
| 8  | 219 | DACL Attacks I | `Red Team/Active Directory/03 - Abuso de ACLs/` *(amplía)* | Pendiente |
| 9  | 255 | DACL Attacks II | `Red Team/Active Directory/03 - Abuso de ACLs/` *(amplía)* | Pendiente |
| 10 | 232 | NTLM Relay Attacks | `Red Team/Active Directory/` *(tentativo)* | Pendiente |
| 11 | 236 | ADCS Attacks | `Red Team/Active Directory/` + `Tools/Certipy` *(tentativo)* | Pendiente |
| 12 | 253 | Active Directory Trust Attacks | `Red Team/Active Directory/05 - Trusts de dominio/` *(amplía)* | Pendiente |
| 13 | 241 | Intro to C2 Operations with Sliver | `Red Team/` + `Tools/Sliver` *(tentativo)* | Pendiente |
| 14 | 254 | Introduction to Windows Evasion Techniques | `Red Team/Evasión de defensas/` *(tentativo)* | Pendiente |
| 15 | 267 | MSSQL, Exchange, and SCCM Attacks | `Red Team/Active Directory/` *(tentativo)* | Pendiente |

> ⚠️ **Acrónimo CAPE verificado** contra la API de HTB (`certification_acronym` del path 417). Foco: ampliación auto-dirigida (no es el foco de estudio activo, que es CPTS→CWEE→COAE).

### Módulos extra (fuera de los paths CWES/CWEE)

Extraídos por complementar módulos ya hechos con técnicas/herramientas/escenarios nuevos:

| Módulo HTB | Destino | Estado |
| - | - | - |
| 17 · Hacking WordPress | **Fusionado** en `Common Applications/WordPress/` (2→8 notas granulares: estructura/roles, enumeración, login/brute, plugins, RCE admin, detección/evasión, arsenal, hardening) | Completado ✅ (2026-07-17) |
| 160 · Web Service & API Attacks | `Hacking web/18 - Web Services/` (SOAP/WSDL/SOAPAction/Command Injection/xmlrpc · 7 notas) + `Hacking web/29 - ReDoS/` (net-new · 2 notas). Su grupo "API Attacks" (vulns clásicas vía endpoint API) se **distribuyó como enriquecimientos** a las carpetas canónicas (SQLi, File Upload, File Inclusion, XSS, SSRF, Web Attacks/XXE) | Completado ✅ (2026-07-17) |
| Prototype Pollution (server-side) | `Hacking web/27 - Prototype Pollution/` (4 notas 00-03: intro, server-side, gadgets/RCE server-side, detección/prevención). Complementa el client-side de `04 - XSS/Avanzado/09 - Prototype Pollution hacia XSS` | Completado ✅ |
| *Real-World Bug Hunting* (libro · Yaworski 2019) | **Net-new**: `31 - Open Redirect`, `32 - HTTP Parameter Pollution`, `33 - Subdomain Takeover`, `34 - Race Conditions` (+ `04 - XSS/Avanzado/11 - HTML Injection, Content Spoofing y Dangling Markup`). **Proceso**: metodología de caza + mindset/chaining en `30 - Bug Bounty/`. **Casos** del libro embebidos en las notas de técnica (SSTI, SQLi, SSRF, XXE, RCE, IDOR, CSRF, OAuth). Modernizado 2025-2026 · ADR 007 | Completado ✅ (2026-07-27) |
| *Cyberjutsu* (libro · McCarty 2021) | **Doctrina bicéfala** (mindset, no técnicas · transversal Red+Blue Team): óptica ofensiva → `Red Team/Doctrina pentesting/` (5 notas 00-04: mindset APT, Pyramid of Pain/ATT&CK/Diamond, atribución/false flags, deconflicting, timing) + óptica defensiva → `Blue Team/04 - Doctrina defensiva/` (5 notas 00-04: threat modeling/guarding, sensores, zero-trust, deception, cultura SOC). Enriquece Footprinting (mapa del atacante) y Evasividad (light/noise/litter), y aporta **`Pentesting/07/14 - Canales encubiertos y salto de air-gap`** net-new (cap. Bridges & Ladders · modernizado con Guri/BGU: RAMBO/PIXHELL 2024). Modernizado 2026: NIST CSF 2.0, ATT&CK v19, CISA ZTMM 2.0, Volt Typhoon, Olympic Destroyer. Descartados *Hiring Shinobi* y *Locks* · ADR 018 | Completado ✅ (2026-08-03) |

| *Attacking Network Protocols* (libro · Forshaw 2018) | **Área Level-1 net-new**: `Red Team/Hacking de protocolos/` (49 notas · 6 Level-2 + `.base` Level 1). Cubre el hueco de **protocolos binarios propietarios**, que el vault no tocaba: `00 - Metodología de análisis` (10), `01 - Estructuras de protocolo` (7), `02 - MITM a nivel de red` (7), `03 - Reversing de la implementación` (5), `04 - Causas raíz de vulnerabilidades` (10), `05 - Fuzzing y explotación` (10). **Cap. 7 NO duplicado** — cripto/TLS ya estaba en `26 - HTTPs-TLS`; se enriqueció (post-cuántica 2026). Tools net-new: `mitmproxy`, `Frida`, `Ghidra`, `AFL++`, `bettercap`; `Scapy` rellenado (era stub de 0 bytes) · ADR 019 | Completado ✅ (2026-08-03) |

Antes de crear una carpeta nueva, **siempre verificar** con `ls` o `Glob` que no existe ya bajo otro nombre — el vault tiene cierta inconsistencia histórica (carpetas con emoji vs sin emoji).
