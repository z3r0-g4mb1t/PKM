---
cssclasses:
  - temario
Descripción: "Fuente única del progreso: certificaciones y bloques de estudio; marca una casilla y la Home se actualiza sola"
Fecha de actualización: 2026-12-27
---

> [!important]+ Cómo funciona
> Esta nota es la **fuente de verdad** del progreso. `🏡 Home` la lee entera y de aquí salen los anillos y la lista de pendientes — no hay ningún número escrito a mano en ningún otro sitio.
>
> **Marcar módulos**
> - `- [ ]` pendiente · `- [x]` hecho
> - **Saltado a propósito**: ítem **sin casilla** y tachado — `- ~~02 · Getting Started~~ — motivo`. Queda fuera del numerador *y* del denominador. Se escribe así aposta: un checkbox solo alterna entre vacío y marcado, así que un clic accidental destruiría el estado «saltado».
> - Da igual lo que el plugin Tasks añada al final (`✅ 2026-07-31`, prioridades, fechas): se limpia al leer.
>
> **Añadir una certificación nueva** — no hay que tocar nada más, la Home la recoge sola:
> 1. Un encabezado `## SIGLA · Nombre completo` (el `·` es lo que la marca como certificación y le da su anillo).
> 2. Debajo, un párrafo de una línea: es el texto que sale bajo la sigla en la Home.
> 3. Debajo, la lista de módulos.
>
> El **orden de los anillos** es el orden de los encabezados aquí. El color se asigna solo. Un encabezado `##` **sin `·`** no genera anillo: es una sección auxiliar y su primer pendiente aparece en «Siguiente en el temario».
>
> **Las rutas entre backticks son enlaces**: la Home resuelve cada `` `carpeta/` `` de un módulo a su `.base` (o al del ancestro más cercano que lo tenga) y lo usa en los chips de módulo del plan. Una ruta que no exista sale en «Salud del vault» como *ruta del temario rota*. Se puede abreviar por el final (`Hacking web/09 - Brute Forcing/`), pero cada carpeta va en su propio par de backticks: nada de `{a, b}` ni de rangos `01-02`.
>
> **Encabezados reservados** — no son catálogos de módulos, se parsean aparte y **no** entran en «Siguiente en el temario»:
> - `## Plan de estudio`: la planificación con fechas, que alimenta «Ahora» y la «Hoja de ruta». La tabla `### Desglose por módulo` de su final da los chips de módulo de cada semana, y la casilla de cada chip marca el módulo con `✅`.
> - `## Deuda conocida`: lo que está a medias **a propósito**. «Salud del vault» lo sigue mostrando, pero no lo cuenta como aviso.
> - `## Ejes`: las fichas de los ejes `Tipo/` de «Cobertura de los ejes».

## CWPE · Wi-Fi Penetration Tester

Notas completas (2026-12-16), con tres módulos senior fuera del path. Seguridad ofensiva de redes inalámbricas 802.11; no entra en el plan de estudio.

- [x] 01 · Wi-Fi Penetration Testing Basics — `Hacking Wi-Fi/00 - Fundamentos del pentesting Wi-Fi/` ✅ 2026-08-01
- [x] 02 · Attacking Wi-Fi Protected Setup (WPS) — `Hacking Wi-Fi/01 - Ataques a WPS/` ✅ 2026-08-01
- [x] 03 · Wired Equivalent Privacy (WEP) Attacks — `Hacking Wi-Fi/02 - Ataques a WEP/` ✅ 2026-08-01
- [x] 04 · Attacking WPA/WPA2 Wi-Fi Networks — `Hacking Wi-Fi/03 - Ataques a WPA-WPA2/` ✅ 2026-12-16
- [x] 05 · Wi-Fi Evil Twin Attacks — `Hacking Wi-Fi/04 - Evil Twin/` ✅ 2026-12-16
- [x] 06 · Attacking WPA3 Wi-Fi Networks — `Hacking Wi-Fi/05 - Ataques a WPA3/` ✅ 2026-12-16
- [x] 07 · Bypassing Wi-Fi Captive Portals — `Hacking Wi-Fi/06 - Portales cautivos/` ✅ 2026-12-16
- [x] 08 · Wi-Fi Password Cracking Techniques — `Hacking Wi-Fi/07 - Cracking de contraseñas Wi-Fi/` ✅ 2026-08-04
- [x] 09 · Wi-Fi Penetration Testing Tools and Techniques — `Hacking Wi-Fi/08 - Operativa de campo/` + `02 - Recursos/🛠️ Tools/07 - Wi-Fi/` ✅ 2026-12-16
- [x] 10 · Attacking Corporate Wi-Fi Networks — `Hacking Wi-Fi/09 - Wi-Fi corporativo/` ✅ 2026-08-04

Ampliación senior, fuera del path de HTB:

- [x] 11 · Ataques a nivel de trama (KRACK, Kr00k, FragAttacks, MacStealer, límites de PMF) — `Hacking Wi-Fi/10 - Ataques a nivel de trama/` ✅ 2026-12-16
- [x] 12 · Wi-Fi 6E, 7 y MLO — `Hacking Wi-Fi/11 - Wi-Fi 6E, 7 y MLO/` ✅ 2026-12-16
- [x] 13 · Rastreo e inteligencia inalámbrica — `Hacking Wi-Fi/12 - Rastreo e inteligencia inalámbrica/` ✅ 2026-12-16

## CPTS · Penetration Tester

**Foco activo: fase 1 del plan de estudio** (diciembre a febrero). Certificación generalista; las notas están completas desde 2026-07-31 y ahora toca estudiarlas.

- [x] 01 · Penetration Testing Process — `Pentesting/00 - Fases del Pentesting/` (14 notas 00-13 + net-new legal/TLPT/arsenal) ✅ 2026-07-31
- ~~02 · Getting Started~~ — se salta, contenido cubierto en otros módulos
- [x] 03 · Network Enumeration with Nmap — `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/Nmap/` + **ampliación net-new `Pentesting/01 - Descubrimiento y escaneo de red/`** (13 notas 00-12, teoría tool-agnostic: estados de puerto, escaneos exóticos/idle, UDP, fingerprinting, IPv6, CDN/cloud, detección/evasión, arsenal — ADR 058) · **pasada senior del arsenal**: las 8 notas de Nmap reescritas contra la documentación primaria y versiones re-verificadas en las 7 herramientas restantes (ADR 060) ✅ 2026-12-22
- [x] 04 · Footprinting — `Pentesting/02 - Footprinting/` (23 notas 00-22; **ampliación senior**: net-new `20 - MSRPC y el endpoint mapper` — ADR 059) ✅ 2026-12-22
- [x] 05 · Information Gathering – Web Edition — `Hacking web/02 - Reconocimiento Web/`
- [x] 06 · Vulnerability Assessment — `Pentesting/03 - Evaluación de vulnerabilidades/`
- [x] 07 · File Transfers — `Pentesting/04 - Transferencia de archivos/`
- [x] 08 · Shells & Payloads — `Pentesting/05 - Shells y Payloads/`
- [x] 09 · Using the Metasploit Framework — `02 - Recursos/🛠️ Tools/06 - Explotación/Metasploit/`
- [x] 10 · Password Attacks — `Pentesting/06 - Ataques a contraseñas/`
- [x] 11 · Attacking Common Services — `Pentesting/07 - Ataque a servicios comunes/` (14 notas 00-13; **ampliación senior**: net-new `06 - Ataque a LDAP`, split MSSQL / MySQL-PostgreSQL — ADR 059) ✅ 2026-12-22
- [x] 12 · Pivoting, Tunneling & Port Forwarding — `Pentesting/08 - Pivoting y túneles/` (23 notas 00-22; **ampliación senior**: `14`-`19` net-new — SSH avanzado, web shell, C2, cloud, encadenado, MTU/MSS) ✅ 2026-12-22
- [x] 13 · Active Directory Enumeration & Attacks — `Red Team/Active Directory/`
- [x] 14 · Using Web Proxies — `Hacking web/01 - Proxies web/`
- [x] 15 · Attacking Web Applications with Ffuf — `02 - Recursos/🛠️ Tools/03 - Web/Ffuf/`
- [x] 16 · Login Brute Forcing — `Hacking web/09 - Brute Forcing/`
- [x] 17 · SQL Injection Fundamentals — `Hacking web/05 - SQL Injection/`
- [x] 18 · SQLMap Essentials — `02 - Recursos/🛠️ Tools/03 - Web/SQLMap/`
- [x] 19 · Cross-Site Scripting (XSS) — `Hacking web/04 - XSS/`
- [x] 20 · File Inclusion — `Hacking web/08 - File Inclusion/`
- [x] 21 · File Upload Attacks — `Hacking web/07 - File Upload/`
- [x] 22 · Command Injections — `Hacking web/06 - Command Injection/`
- [x] 23 · Web Attacks — `Hacking web/11 - Web Attacks/`
- [x] 24 · Attacking Common Applications — `Hacking web/19 - Common Applications/`
- [x] 25 · Linux Privilege Escalation — `Pentesting/09 - Escalada de privilegios Linux/`
- [x] 26 · Windows Privilege Escalation — `Pentesting/10 - Escalada de privilegios Windows/`
- [x] 27 · Documentation & Reporting — `Pentesting/11 - Documentación y reporting/`
- [x] 28 · Attacking Enterprise Networks — `Pentesting/12 - Ataque a redes empresariales/` (capstone) ✅ 2026-07-31

## COAE · AI Red Teamer

Notas completas (2026-07-29); se estudia en la **fase 2 del plan** (marzo y abril). Red Team de IA: fundamentos a `Ingenieria/`, defensivo a `Blue Team/`, ofensivo a `Red Team/AI Hacking/`. **Área reestructurada y ampliada a nivel RTO senior (2026-12-09, ADR 038)**: 18 sub-temas en orden topológico (del modelo al sistema agéntico), con 8 de ellos net-new que el path de HTB no cubre.

- [x] 01 · Fundamentals of AI — `Inteligencia Artificial/00 - Fundamentos de Machine Learning/` + `Inteligencia Artificial/01 - Deep Learning e IA generativa/`
- [x] 02 · Applications of AI in InfoSec — partido: `Inteligencia Artificial/02 - Entorno y pipeline de ML/` + `Blue Team/05 - IA aplicada a la defensa/`
- [x] 03 · Introduction to Red Teaming AI — `AI Hacking/00 - Fundamentos de Red Teaming AI/`
- [x] 04 · Prompt Injection Attacks — `AI Hacking/01 - Prompt Injection/` (+ net-new `02 - Ataques multimodales`)
- [x] 05 · LLM Output Attacks — `AI Hacking/03 - LLM Output Attacks/`
- [x] 06 · AI Data Attacks — `AI Hacking/10 - Ataques a los datos/`
- [x] 07 · Attacking AI - Application and System — `AI Hacking/11 - Aplicación y sistema/` + `05 - MCP y seguridad de agentes/` (+ net-new `04 - RAG`, `06 - Multiagente y A2A`, `07 - Memoria`, `08 - Navegadores agénticos`, `09 - Agentes de código y SDLC`)
- [x] 08 · AI Evasion - Foundations — `AI Hacking/12 - Evasión de modelos/`
- [x] 09 · AI Evasion - First-Order Attacks — `AI Hacking/13 - Ataques de primer orden/`
- [x] 10 · AI Evasion - Sparsity Attacks — `AI Hacking/14 - Ataques dispersos/`
- [x] 11 · AI Privacy — `AI Hacking/15 - Privacidad en IA/`
- [x] 12 · AI Defense — `Blue Team/07 - Defensa de sistemas de IA/`
- ~~Metodología, reporting y playbook~~ — net-new, no sale del path: `AI Hacking/16 - Metodología y reporting de IA/` y `17 - Playbook de red teaming de IA/`

## CWES · Web Penetration Tester

Notas completas; **fuera del plan de estudio** (su temario lo cubren en buena parte CPTS y CWEE). Base web pentesting.

- ~~01 · Web Requests~~ — se salta
- ~~02 · Introduction to Web Applications~~ — se salta
- [x] 03 · Using Web Proxies — `Hacking web/01 - Proxies web/` · Burp profundizado 2026-12-21 (Repeater, Intruder y extensiones) + `02 - Recursos/🛠️ Tools/03 - Web/Burp Suite/` a 5 notas (Bambdas, session handling, Montoya API)
- [x] 04 · Information Gathering – Web Edition — `Hacking web/02 - Reconocimiento Web/`
- [x] 05 · Web Fuzzing — `Hacking web/02 - Reconocimiento Web/` (notas 15-24)
- [x] 06 · JavaScript Deobfuscation — `Hacking web/03 - JavaScript Deobfuscation/`
- [x] 07 · Cross-Site Scripting (XSS) — `Hacking web/04 - XSS/`
- [x] 08 · SQL Injection Fundamentals — `Hacking web/05 - SQL Injection/`
- [x] 09 · SQLMap Essentials — `02 - Recursos/🛠️ Tools/03 - Web/SQLMap/` · **net-new 2026-12-27**: tres sets hermanos de explotadores de inyección en `02 - Recursos/🛠️ Tools/03 - Web/` — `commix/` (3 notas, v4.2 "Talos"), `SSTImap/` (2) y `XCat/` (2) · ADR 073
- [x] 10 · Command Injections — `Hacking web/06 - Command Injection/` · 13→15 notas 2026-12-27: net-new `13 - Telemetría y caza en Linux` (auditd, Falco, el límite de 15 caracteres de `comm`) y `14 - Playbook`; tags de ejes corregidos · ADR 073
- [x] 11 · File Upload Attacks — `Hacking web/07 - File Upload/`
- [x] 12 · Server-side Attacks — `Hacking web/12 - SSRF/` + `Hacking web/13 - SSTI/` + `Hacking web/14 - SSI/` + `Hacking web/15 - XSLT/` · SSI (2→3 notas), XSLT (2→4), SSTI (7→9, motores de Node) y SSRF (8→9, del token al impacto demostrado) ampliadas a nivel senior 2026-12-21/22 · **cierre de ejes 2026-12-27**: SSTI 9→11 y 7.146→14.502 palabras (telemetría + playbook net-new; `00`-`04`, `07` y `08` reescritas contra el código de Jinja2, Twig y Symfony), SSI 3→4 y XSLT 4→5 (playbook cada uno) · ADR 073
- [x] 13 · Login Brute Forcing — `Hacking web/09 - Brute Forcing/`
- [x] 14 · Broken Authentication — `Hacking web/10 - Authentication/`
- [x] 15 · Web Attacks — `Hacking web/11 - Web Attacks/`
- [x] 16 · File Inclusion — `Hacking web/08 - File Inclusion/`
- [x] 17 · Attacking GraphQL — `Hacking web/16 - GraphQL/`
- [x] 18 · API Attacks — `Hacking web/17 - API Attacks/`
- [x] 19 · Attacking Common Applications — `Hacking web/19 - Common Applications/`
- [x] 20 · Bug Bounty Hunting Process — `Hacking web/30 - Bug Bounty/`
- [x] ~~Frameworks SSR modernos~~ — **net-new, sin módulo HTB**: `Hacking web/43 - Frameworks SSR modernos/` (4 notas; Server Actions, payload RSC, arsenal) ✅ 2026-12-21 · ADR 055
- [x] ~~Supply chain web~~ — **net-new, sin módulo HTB**: `Hacking web/44 - Supply chain web/` (5 notas; dependency confusion, CI/CD, abuso de infraestructura, source maps) ✅ 2026-12-22 · ADR 056

## CWEE · Senior Web Penetration Tester

Notas completas (2026-12-03); se estudia en la **fase 3 del plan** (abril a junio). Web Pentesting avanzado.

- [x] 01 · Injection Attacks — `Hacking web/21 - LDAP Injection/` + `Hacking web/22 - XPath Injection/` + `Hacking web/23 - PDF Injection/` · **overhaul senior 2026-12-27**: 21→30 notas y 11.721→40.820 palabras; XPath 9→11, LDAP 7→9, PDF 5→8 (net-new la inyección en el *formato* PDF y los vectores por motor de 2026); los tres con telemetría + playbook · ADR 073
- [x] 02 · Introduction to NoSQL Injection — `Hacking web/20 - NoSQL Injection/`
- [x] 03 · Attacking Authentication Mechanisms — `Hacking web/10 - Authentication/Avanzado/`
- [x] 04 · Advanced XSS and CSRF Exploitation — `Hacking web/04 - XSS/Avanzado/` + `24 - CSRF/`
- [x] 05 · HTTPs/TLS Attacks — `Hacking web/26 - HTTPs-TLS/`
- [x] 06 · Abusing HTTP Misconfigurations — `Hacking web/25 - HTTP/Misconfigurations/`
- [x] 07 · HTTP Attacks — `Hacking web/25 - HTTP/Attacks/`
- [x] 08 · Blind SQL Injection — `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Blind/`
- [x] 09 · Intro to Whitebox Pentesting — `Hacking web/35 - Whitebox Pentesting/` (19 notas) + `02 - Recursos/🛠️ Tools/09 - SAST/Semgrep/` + `02 - Recursos/🛠️ Tools/09 - SAST/CodeQL/`
- [x] 10 · Modern Web Exploitation Techniques — disuelto en `Hacking web/28 - DNS Rebinding/` + `41 - Ataques de segundo orden/` + `42 - WebSockets/` (ADR 054) · WebSockets ampliado a 8 notas 2026-12-21 (auth por mensaje, socket.io/SignalR/graphql-ws, RFC 8441)
- [x] 11 · Introduction to Deserialization Attacks — `Hacking web/36 - Deserialización/` (15 notas)
- [x] 12 · Whitebox Attacks — `Hacking web/37 - Whitebox Attacks/` (9 notas) ✅ 2026-12-03
- [x] 13 · Advanced SQL Injections — `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Advanced/`
- [x] 14 · Advanced Deserialization Attacks — `Hacking web/38 - Deserialización avanzada/` (18 notas, Java+.NET) ✅ 2026-12-03
- [x] 15 · Parameter Logic Bugs — `Hacking web/39 - Lógica de negocio y Parameter Logic Bugs/` (10 notas; +pagos, idempotencia y multi-tenant) ✅ 2026-12-03 · ampliado 2026-12-21

## CAPE · Active Directory Penetration Tester

Ampliación auto-dirigida. Pentesting a fondo de Active Directory.

- [x] 01 · Active Directory Enumeration & Attacks — `Red Team/Active Directory/` (reutilizado de CPTS)
- [x] 02 · Active Directory LDAP — `Red Team/Active Directory/02 - LDAP y enumeración/` (8 notas)
- [ ] 03 · Active Directory PowerView — `Red Team/Active Directory/` (tentativo)
- [ ] 04 · Active Directory BloodHound — `Red Team/Active Directory/` + `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/BloodHound/`
- [ ] 05 · Windows Lateral Movement — `Red Team/Active Directory/` (tentativo)
- [ ] 06 · Using CrackMapExec — `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/NetExec/` (CME→NetExec)
- [ ] 07 · Kerberos Attacks — `Red Team/Active Directory/` (tentativo)
- [ ] 08 · DACL Attacks I — `Red Team/Active Directory/04 - Abuso de ACLs/`
- [ ] 09 · DACL Attacks II — `Red Team/Active Directory/04 - Abuso de ACLs/`
- [ ] 10 · NTLM Relay Attacks — `Red Team/Active Directory/` (tentativo)
- [ ] 11 · ADCS Attacks — `Red Team/Active Directory/06 - ADCS/` + `02 - Recursos/🛠️ Tools/06 - Explotación/Certipy/`
- [ ] 12 · Active Directory Trust Attacks — `Red Team/Active Directory/10 - Trusts de dominio/`
- [ ] 13 · Intro to C2 Operations with Sliver — `Red Team/Command and Control (C2)/` + `02 - Recursos/🛠️ Tools/11 - C2 y post-explotación/Sliver/`
- [ ] 14 · Introduction to Windows Evasion Techniques — `Red Team/Evasión de defensas/`
- [ ] 15 · MSSQL, Exchange, and SCCM Attacks — `Red Team/Active Directory/` (tentativo)

## CRTO · Red Team Operator

Objetivo tras CPTS. Red Team con Cobalt Strike; AD y evasión/OPSEC con mucho peso. No es un path HTB (curso de Zero-Point Security), así que los bloques mapean a contenido del vault, no a módulos.

- [x] Fundamentos de AD (identidad, credenciales, NTLM, Kerberos) — `Red Team/Active Directory/00 - Fundamentos de AD/`
- [x] Enumeración de AD (host, dominio, LDAP, BloodHound) — `Active Directory/01 - Enumeración/` + `Active Directory/02 - LDAP y enumeración/`
- [x] Robo de credenciales (SAM, LSASS, DCSync, DPAPI) — `Pentesting/06 - Ataques a contraseñas/` (SAM, LSASS) + `Active Directory/04 - Abuso de ACLs/` (DCSync) + `Active Directory/07 - Escalada y movimiento/` (DPAPI de dominio)
- [x] Movimiento lateral y escalada (RDP/WinRM/MSSQL, ACLs, Kerberos) — `Active Directory/07 - Escalada y movimiento/` + `Active Directory/04 - Abuso de ACLs/` + `Active Directory/05 - Delegación de Kerberos/` + `Active Directory/09 - MSSQL y SCCM en AD/`
- [x] Trusts y dominio total — `Active Directory/10 - Trusts de dominio/` + `Active Directory/11 - Dominación y persistencia de dominio/`
- [x] Evasión y OPSEC específicos de AD (recon sigiloso, OPSEC de tickets, forjado/detección, honeytokens, credential-access OPSEC) — `Active Directory/13 - Evasión y OPSEC/` (6 notas, ADR 028)
- [x] Evasión de endpoint/EDR (hooking, callbacks de kernel, minifilters/WFP, ETW y ETW-TI, AMSI/ELAM, tradecraft moderno, guardrails de ejecución, defensas preventivas de Windows, eBPF en Linux, caso práctico y arsenal) — `Red Team/Evasión de defensas/` (sub-temas `01`-`11`, 37 notas, ADR 065)
- [ ] C2 y tradecraft (Cobalt Strike, perfiles malleable, redirectores) — pendiente, área propia a decidir
- [ ] Pivoting y túneles — `Pentesting/08 - Pivoting y túneles/` (reutilizado de CPTS)

## Plan de estudio

**Hoja de ruta de tres certificaciones, una detrás de otra: CPTS → COAE → CWEE** (reinicio el lunes 2026-12-07; 27 semanas, 692 h). **Fase 1 · CPTS** (sem. 1-12, → 28 de febrero, 328 h): los 24 módulos que quedan del path —fuera `Getting Started` (saltado), `Penetration Testing Process`, `Network Enumeration with Nmap` y `Using the Metasploit Framework` (ya hechos)— en orden de cadena de ataque: recon → foothold → credenciales → web → pivoting → Active Directory → escalada → reporting + capstone. **Fase 2 · COAE** (sem. 13-18, → 11 de abril, 148 h). **Fase 3 · CWEE** (sem. 19-27, → 13 de junio, 216 h): los 15 módulos del path, incluidos deserialización, whitebox y parameter logic. Lo lee la Home, que calcula el plazo consumido de cada semana y avisa de retrasos.

El `esfuerzo` son las **horas oficiales de HTB Academy, sin coeficiente**: la suma de `estimated_time_of_completion_in_minutes` (`GET /api/v2/modules`, consultado el 2026-12-06) de los módulos de la semana. HTB cuenta el «día» como 8 h: «2 days» son 16 h. **Tope ~30 h/semana en CPTS** (29-31 se da por bueno) para cerrarla en febrero; COAE y CWEE van a ~24 h. **Módulos partidos entre semanas**: se cortan por los bloques de secciones de HTB (`/api/v3/modules/<id>/sections`) y las horas se reparten en proporción al nº de secciones, redondeando al entero; la segunda parte se lleva el resto, así que las partes suman siempre el total oficial. Es una aproximación —HTB no da tiempo por sección y un *skills assessment* pesa más que una sección de teoría—. Desglose por módulo en la tabla del final de esta sección.

**Formato de una línea**, editable desde el modal del plugin Tasks:
`- [estado] Tarea [[bloque del PKM]] 🛫 inicio 📅 límite ⏫ [esfuerzo:: 6h] [hecho:: 40%] [depende:: otra tarea] [nota:: por qué está parada]`

Estados: `[ ]` pendiente · `[/]` en progreso · `[x]` hecha · `[-]` cancelada. Prioridad: `⏫` alta · `🔼` media · `🔽` baja. `hecho` es el **porcentaje completado** de una tarea a medias: la carga pendiente de la Home descuenta esa parte, y a partir de la mitad del plazo la Home marca la tarea **en riesgo** si el avance va 25 puntos o más por detrás del plazo gastado. Todo salvo la tarea y el límite es opcional.

> [!tip]+ Se marca desde la Home
> El círculo de cada tarea en `🏡 Home` **cicla el estado** (pendiente → en progreso → hecha → pendiente) y reescribe la línea de aquí. Al cerrarla le pone la fecha `✅`; al reabrirla se la quita. Las cerradas siguen apareciendo al final de la lista, atenuadas, para poder revertir un clic accidental.
>
> El botón **«+ Nueva tarea»** de la Home añade una plantilla al final de esta sección y abre esta nota para que la rellenes.

- [ ] Semana 1 · CPTS · Recon: Footprinting, Vulnerability Assessment e Information Gathering web [[Footprinting.base|Footprinting]] 🛫 2026-12-07 📅 2026-12-13 🔼 [esfuerzo:: 26h]
- [/] Semana 2 · CPTS · Foothold: File Transfers, Shells & Payloads y servicios comunes [[Shells y Payloads.base|Shells y Payloads]] 🛫 2026-12-14 📅 2026-12-20 🔼 [esfuerzo:: 27h]
- [/] Semana 3 · CPTS · Credenciales: Password Attacks y Login Brute Forcing (Navidad) [[Ataques a contraseñas.base|Ataques a contraseñas]] 🛫 2026-12-21 📅 2026-12-27 🔼 [esfuerzo:: 30h]
- [/] Semana 4 · CPTS · Web I: Proxies, Ffuf, SQLi y SQLMap (Año Nuevo) [[SQL Injection.base|SQL Injection]] 🛫 2026-12-28 📅 2027-01-03 🔼 [esfuerzo:: 25h]
- [ ] Semana 5 · CPTS · Web II: XSS, File Inclusion, File Upload y Command Injection [[File Inclusion.base|File Inclusion]] 🛫 2027-01-04 📅 2027-01-10 🔼 [esfuerzo:: 28h]
- [ ] Semana 6 · CPTS · Web III: Web Attacks y Common Applications (1/2) [[Web Attacks.base|Web Attacks]] 🛫 2027-01-11 📅 2027-01-17 🔼 [esfuerzo:: 28h]
- [ ] Semana 7 · CPTS · Common Applications (2/2) y escalada Linux [[Common Applications.base|Common Applications]] 🛫 2027-01-18 📅 2027-01-24 🔼 [esfuerzo:: 28h]
- [/] Semana 8 · CPTS · Pivoting y túneles + Active Directory (1/3): enumeración inicial y foothold [[Pivoting y túneles.base|Pivoting y túneles]] 🛫 2027-01-25 📅 2027-01-31 ⏫ [esfuerzo:: 27h]
- [ ] Semana 9 · CPTS · Active Directory (2/3): usuarios, spraying, Kerberoasting, ACLs y misconfigs [[AD Ataques de credenciales.base|AD Ataques de credenciales]] 🛫 2027-02-01 📅 2027-02-07 ⏫ [esfuerzo:: 29h]
- [ ] Semana 10 · CPTS · Active Directory (3/3): trusts y assessment + escalada Windows (1/2) [[AD Trusts de dominio.base|AD Trusts de dominio]] 🛫 2027-02-08 📅 2027-02-14 ⏫ [esfuerzo:: 31h]
- [ ] Semana 11 · CPTS · Escalada Windows (2/2) + Documentation & Reporting (1/2) [[Escalada de privilegios Windows.base|Escalada de privilegios Windows]] 🛫 2027-02-15 📅 2027-02-21 ⏫ [esfuerzo:: 25h]
- [ ] Semana 12 · CPTS · Reporting (2/2) y capstone (Attacking Enterprise Networks) — simulacro [[Ataque a redes empresariales.base|Ataque a redes empresariales]] 🛫 2027-02-22 📅 2027-02-28 ⏫ [esfuerzo:: 24h]
- [ ] Semana 13 · COAE · Fundamentos IA, Applications InfoSec, Red Teaming AI y Prompt Injection [[Red Teaming AI.base|Red Teaming AI]] 🛫 2027-03-01 📅 2027-03-07 🔼 [esfuerzo:: 28h]
- [ ] Semana 14 · COAE · LLM Output, guardrails (AI Defense 1/2) y Attacking AI App/Sistema [[LLM Output Attacks.base|LLM Output Attacks]] 🛫 2027-03-08 📅 2027-03-14 🔼 [esfuerzo:: 22h]
- [ ] Semana 15 · COAE · AI Data Attacks [[Ataques a los datos.base|Ataques a los datos]] 🛫 2027-03-15 📅 2027-03-21 🔼 [esfuerzo:: 24h]
- [ ] Semana 16 · COAE · AI Evasion: Foundations y First-Order [[Evasión de modelos.base|Evasión de modelos]] 🛫 2027-03-22 📅 2027-03-28 🔼 [esfuerzo:: 24h]
- [ ] Semana 17 · COAE · AI Evasion: Sparsity Attacks [[Ataques dispersos.base|Ataques dispersos]] 🛫 2027-03-29 📅 2027-04-04 🔼 [esfuerzo:: 24h]
- [ ] Semana 18 · COAE · AI Privacy + AI Defense (2/2): entrenamiento y tuning adversarial [[Privacidad en IA.base|Privacidad en IA]] 🛫 2027-04-05 📅 2027-04-11 🔼 [esfuerzo:: 26h]
- [ ] Semana 19 · CWEE · Injection Attacks (XPath/LDAP/PDF) y NoSQL Injection [[LDAP Injection.base|Injection Attacks]] 🛫 2027-04-12 📅 2027-04-18 🔼 [esfuerzo:: 24h]
- [ ] Semana 20 · CWEE · Blind SQLi y Advanced SQL Injections [[SQLi Blind.base|SQLi Blind]] 🛫 2027-04-19 📅 2027-04-25 🔼 [esfuerzo:: 24h]
- [ ] Semana 21 · CWEE · Attacking Authentication y Advanced XSS & CSRF [[XSS Avanzado.base|XSS Avanzado]] 🛫 2027-04-26 📅 2027-05-02 🔼 [esfuerzo:: 24h]
- [ ] Semana 22 · CWEE · HTTPS/TLS y HTTP Misconfigurations [[HTTP Misconfigurations.base|HTTP Misconfigurations]] 🛫 2027-05-03 📅 2027-05-09 🔼 [esfuerzo:: 24h]
- [ ] Semana 23 · CWEE · HTTP Attacks + Modern Web Exploitation (1/2) [[HTTP Attacks.base|HTTP Attacks]] 🛫 2027-05-10 📅 2027-05-16 🔼 [esfuerzo:: 26h]
- [ ] Semana 24 · CWEE · Modern Web Exploitation (2/2) + Intro to Whitebox Pentesting (1/2) [[WebSockets.base|WebSockets]] 🛫 2027-05-17 📅 2027-05-23 🔼 [esfuerzo:: 22h]
- [ ] Semana 25 · CWEE · Intro to Whitebox Pentesting (2/2) + Whitebox Attacks [[Whitebox Pentesting.base|Whitebox Pentesting]] 🛫 2027-05-24 📅 2027-05-30 🔼 [esfuerzo:: 24h]
- [ ] Semana 26 · CWEE · Deserialización: intro y avanzada (Java/.NET) [[Deserialización.base|Deserialización]] 🛫 2027-05-31 📅 2027-06-06 🔼 [esfuerzo:: 24h]
- [ ] Semana 27 · CWEE · Parameter Logic Bugs [[Lógica de negocio.base|Lógica de negocio]] 🛫 2027-06-07 📅 2027-06-13 🔼 [esfuerzo:: 24h]
- [x] Repaso previo · CPTS · Nmap [[Nmap.base|Nmap]] 🛫 2026-11-01 📅 2026-11-08 🔽 [esfuerzo:: 7h] ✅ 2026-11-04

### Desglose por módulo

Horas oficiales de HTB por módulo (entre paréntesis, su id en la API). Las partes `1/2`, `1/3`… indican qué bloques de secciones entran esa semana. Un `✅` delante de un módulo lo da por estudiado: lo pone y lo quita la casilla de su chip en `🏡 Home`, y de ahí sale el avance de la semana (horas de los estudiados entre las de la semana), sin escribir `[hecho:: %]`.

| Sem | Fechas | Módulos · h oficiales | h |
| --- | --- | --- | --- |
| 1 | 7-13 dic | Footprinting (112) 16 · Vulnerability Assessment (108) 2 · Information Gathering – Web Edition (144) 8 | 26 |
| 2 | 14-20 dic | File Transfers (24) 3 · Shells & Payloads (115) 16 · Attacking Common Services (116) 8 | 27 |
| 3 | 21-27 dic | Password Attacks (147) 24 · ✅ Login Brute Forcing (57) 6 | 30 |
| 4 | 28 dic-3 ene | ✅ Using Web Proxies (110) 8 · ✅ Attacking Web Applications with Ffuf (54) 5 · SQL Injection Fundamentals (33) 8 · SQLMap Essentials (58) 4 | 25 |
| 5 | 4-10 ene | Cross-Site Scripting (103) 6 · File Inclusion (23) 8 · File Upload Attacks (136) 8 · Command Injections (109) 6 | 28 |
| 6 | 11-17 ene | Web Attacks (134) 16 · Attacking Common Applications (113) 1/2 — *Setting the Stage → Servlet Containers*, 12/33 secc. — 12 | 28 |
| 7 | 18-24 ene | Attacking Common Applications (113) 2/2 — *Infrastructure Monitoring → Skills Assessments*, 21/33 — 20 · Linux Privilege Escalation (51) 8 | 28 |
| 8 | 25-31 ene | Pivoting, Tunneling & Port Forwarding (158) 16 · AD Enumeration & Attacks (143) 1/3 — *Setting The Stage → Sniffing out a Foothold*, 7/36 — 11 | 27 |
| 9 | 1-7 feb | AD Enumeration & Attacks (143) 2/3 — *Sighting In → Stacking The Deck*, 19/36 — 29 | 29 |
| 10 | 8-14 feb | AD Enumeration & Attacks (143) 3/3 — *Why So Trusting → Final Showdown*, 10/36 — 16 · Windows Privilege Escalation (67) 1/2 — *Introduction → Group Privileges*, 15/33 — 15 | 31 |
| 11 | 15-21 feb | Windows Privilege Escalation (67) 2/2 — *Attacking the OS → Closing Thoughts*, 18/33 — 17 · Documentation & Reporting (162) 1/2 — *Intro + Preparation*, 4/8 — 8 | 25 |
| 12 | 22-28 feb | Documentation & Reporting (162) 2/2 — *Reporting + Next Steps*, 4/8 — 8 · Attacking Enterprise Networks (163) 16 | 24 |
|  |  | **CPTS** (354 del path − Getting Started 8 − Proceso 6 − Nmap 7 − Metasploit 5) | **328** |
| 13 | 1-7 mar | Fundamentals of AI (290) 8 · Applications of AI in InfoSec (292) 8 · Introduction to Red Teaming AI (294) 4 · Prompt Injection Attacks (297) 8 | 28 |
| 14 | 8-14 mar | LLM Output Attacks (307) 8 · AI Defense (322) 1/2 — *Intro + LLM Guardrails*, 8/21 — 6 · Attacking AI - Application and System (315) 8 | 22 |
| 15 | 15-21 mar | AI Data Attacks (302) 24 | 24 |
| 16 | 22-28 mar | AI Evasion - Foundations (318) 8 · AI Evasion - First-Order Attacks (319) 16 | 24 |
| 17 | 29 mar-4 abr | AI Evasion - Sparsity Attacks (320) 24 | 24 |
| 18 | 5-11 abr | AI Privacy (335) 16 · AI Defense (322) 2/2 — *Adversarial Training → Skills Assessment*, 13/21 — 10 | 26 |
|  |  | **COAE** (path completo) | **148** |
| 19 | 12-18 abr | Injection Attacks (204) 16 · Introduction to NoSQL Injection (171) 8 | 24 |
| 20 | 19-25 abr | Blind SQL Injection (177) 8 · Advanced SQL Injections (188) 16 | 24 |
| 21 | 26 abr-2 may | Attacking Authentication Mechanisms (170) 8 · Advanced XSS and CSRF Exploitation (235) 16 | 24 |
| 22 | 3-9 may | HTTPs/TLS Attacks (184) 8 · Abusing HTTP Misconfigurations (189) 16 | 24 |
| 23 | 10-16 may | HTTP Attacks (191) 16 · Modern Web Exploitation Techniques (231) 1/2 — *Intro → Second-Order Attacks*, 11/18 — 10 | 26 |
| 24 | 17-23 may | Modern Web Exploitation Techniques (231) 2/2 — *WebSocket Attacks + Skills*, 7/18 — 6 · Intro to Whitebox Pentesting (244) 1/2 — *Introduction → Local Testing*, 12/18 — 16 | 22 |
| 25 | 24-30 may | Intro to Whitebox Pentesting (244) 2/2 — *PoC → Skills Assessment*, 6/18 — 8 · Whitebox Attacks (205) 16 | 24 |
| 26 | 31 may-6 jun | Introduction to Deserialization Attacks (169) 8 · Advanced Deserialization Attacks (240) 16 | 24 |
| 27 | 7-13 jun | Parameter Logic Bugs (239) 24 | 24 |
|  |  | **CWEE** (path completo) | **216** |
|  |  | **Total** | **692** |

## Deuda conocida

Lo que está a medias **a propósito** y no hay que reportar como roto. `🏡 Home` lo sigue enseñando en «Salud del vault», en un grupo aparte y con el motivo de aquí, pero no lo cuenta como aviso: si no, el indicador nunca llega a cero y deja de significar nada. **Es la fuente única**: ni la Home ni el `CLAUDE.md` guardan otra copia de esta lista.

**Formato**: `` `ruta/` · motivo ``. La ruta es un prefijo: cubre las notas, carpetas y `.base` que cuelgan de ella. Para una **nota planificada** que ya se enlaza pero aún no existe, `` `[[Nombre de la nota]]` · motivo ``: los enlaces a ella pasan a «conocidos» y el resto de avisos de las notas que la enlazan sigue contando. Las cifras no se escriben aquí: la Home cuenta en vivo los enlaces fantasma y los avisos de cada entrada, así que no se desfasan. Al cerrar la deuda, se borra la línea y lo que quede roto vuelve a contar.

- `Red Team/Command and Control (C2)/` · Proyecto C2 a medio escribir: los `.base` Level 2 `01 - Infraestructura de C2` y `02 - Detección y caza de C2` siguen vacíos, y las notas de `00 - Fundamentos de C2` enlazan a notas planificadas que no existen. Al reanudarlo, escribir las notas o retirar carpeta y `.base` juntos
- `02 - Recursos/🛠️ Tools/11 - C2 y post-explotación/Sliver/` · Set de Sliver planificado con unas 24 notas, de las que hay escritas tres. La `Nota siguiente` de `02 - La consola de Sliver` apunta a la `03`, que no existe: la cadena queda sin cerrar
- `[[36 - Recon autenticado y mapeo de la aplicación]]` · Nota planificada del recon web (crawling con sesión, matriz de roles). La enlazan como pendiente el playbook `34` y el canvas del recon
- `[[37 - Recon de aplicaciones móviles]]` · Nota planificada del recon web (APK/IPA como fuente de endpoints y secretos). Mientras no exista, el playbook remite a `12 - Proxying de apps móviles`

## Ejes

Los ejes transversales que muestra `🏡 Home` en «Cobertura de los ejes». Salen del campo `Tipo/` del frontmatter, no de la carpeta.

**Formato**: `Tipo/Tag · Título · color · criterio`. El **color es opcional** (`red`, `blue`, `teal`, `amber`, `violet`, `green`); si se omite, la Home asigna uno libre. El criterio puede llevar los `·` que quiera: solo se parten los dos primeros.

Un `Tipo/` que **no** esté listado aquí igual aparece en la Home — con su nombre crudo y sin criterio — así que esta sección es para ponerle nombre bonito y explicación, no para darlo de alta.

- Tipo/Deteccion · Detección y evasión · red · Qué telemetría deja la técnica y cómo se evade hoy: timing, fragmentación, living-off-the-land.
- Tipo/Arsenal · Arsenal · green · El set de herramientas actual de cada tema, con el comando de ejemplo y cuándo usar cada una.
- Tipo/Playbook · Playbook · amber · El procedimiento de principio a fin del sub-tema: línea principal, ramas con su disparador y criterio de abandono. Es lo que lee el copiloto cuando estás atascado.
- Tipo/Defensa · Defensa y mitigación · blue · Cómo se previene y se endurece: la contraparte defensiva de cada ataque.
- Tipo/Introduccion · Puertas de entrada · violet · La nota por la que se empieza cada sub-tema. Útil para retomar un área que tienes fría.
