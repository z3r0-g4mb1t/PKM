# Notas por área — Active Directory, protocolos, perímetro, OSINT, AppSec

Leer la sección del área antes de ampliarla o reorganizarla.

#### Estructura del área Active Directory (actualizada 2026-12-26, ADR 064)

El área `Red Team/Active Directory/` tiene **16 Level-2 y 81 notas** (secuencia global **00-80**) tras el renumerado `+2` de ADR 064, que insertó `01 - Descriptores de seguridad de objetos de AD` y `05 - El PAC por dentro` en los fundamentos. Antes de eso quedó con 15 Level-2 y 79 notas (00-78), tras **cuatro** renumerados ya **ejecutados** (los dos primeros y el cuarto vía API `app.fileManager.renameFile`; el tercero, ADR 029, vía **PowerShell con Obsidian cerrado**). El de ADR 030 se hizo con Obsidian **abierto** vía un script `obsidian eval` que recorre la cadena `prev`/`next` en memoria y renombra en orden de lectura: `renameFile` reescribe los wikilinks vault-wide **incluido el frontmatter `prev`/`next`** (su única carencia son los links dentro de bloques de código — **sí los hay**: ADR 064 encontró 6 colgando en `Tools/`, `Evasión de defensas` y dentro del área). Verificado tras ADR 064: 0 wikilinks rotos y cadena **00→80** recorrida entera sin ciclos ni huérfanas.

| Folder | Sub-tema | Notas | Origen |
| - | - | - | - |
| `00 - Fundamentos de AD` | Fundamentos AD.base | 00-05 | **net-new** (ADR 028), ampliado en **ADR 064**: modelo de identidad, **descriptores de seguridad de objetos de AD** (net-new), dónde viven las credenciales, NTLM, Kerberos, **el PAC** (net-new) |
| `01 - Enumeración` | AD Enumeración.base | 04-10 | CPTS #13 + **`05 - Operar AD desde un C2` net-new** (ADR 030, puente CRTO Beacon↔impacket) |
| `02 - LDAP y enumeración` | AD LDAP.base | 11-18 | CAPE #2 |
| `03 - Ataques de credenciales` | AD Ataques de credenciales.base | 19-27 | CPTS #13 + AS-REP (ADR 029) + **`20 - Coerción de autenticación` y `21 - NTLM Relay` net-new** (ADR 030) |
| `04 - Abuso de ACLs` | AD Abuso de ACLs.base | 28-31 | CPTS #13 |
| `05 - Delegación de Kerberos` | AD Delegación de Kerberos.base | 32-36 | **net-new** (ADR 029): primer, unconstrained, constrained (S4U), RBCD, detección/OPSEC |
| `06 - ADCS` | AD ADCS.base | 37-42 | **net-new** (ADR 029): primer, enumeración, ESC1-4, ESC6/7/8/11, ESC9-16, persistencia/golden cert |
| `07 - Escalada y movimiento` | AD Escalada y movimiento.base | 43-48 | CPTS #13 + **`44 - Movimiento lateral` y `45 - LAPS y DPAPI de dominio` net-new** (ADR 030) |
| `08 - Abuso de GPO` | AD Abuso de GPO.base | 49-50 | **net-new** (ADR 029): abuso + detección/OPSEC |
| `09 - MSSQL y SCCM en AD` | AD MSSQL y SCCM.base | 51-53 | **net-new** (ADR 029): MSSQL en AD, SCCM/MECM, detección/OPSEC |
| `10 - Trusts de dominio` | AD Trusts de dominio.base | 54-56 | CPTS #13 |
| `11 - Dominación y persistencia de dominio` | AD Dominación de dominio.base | 57-61 | **net-new** (ADR 029): primer, golden, silver, diamond/sapphire, persistencia de directorio (AdminSDHolder/DSRM/SSP/DCShadow/golden gMSA/BadSuccessor) |
| `12 - Defensa, detección y arsenal` | AD Defensa y arsenal.base | 62-65 | CPTS #13 (hub de detección 64, arsenal 65) |
| `13 - Evasión y OPSEC` | Evasión y OPSEC.base | 66-71 | **net-new** (ADR 028, foco CRTO) |
| `14 - Identidad híbrida y Entra ID` | AD Identidad híbrida.base | 72-77 | **net-new** (ADR 031, más allá de CRTO): puente on-prem↔Entra ID, Entra Connect, Seamless SSO, PRT, pivotes en ambos sentidos, detección |
| `15 - Playbook` | AD Playbook.base | 78 | **net-new** (ADR 031): síntesis/capstone de la cadena completa en modo playbook |

La cadena Zettelkasten es una sola, 00→78, en orden de lectura CRTO: fundamentos → **C2** → enum/LDAP → credenciales (+**coerción/relay**, +AS-REP) → ACLs → **delegación → ADCS** → escalada (+**movimiento lateral**, +**LAPS/DPAPI**) → **GPO → MSSQL/SCCM** → trusts → **dominación/persistencia** → defensa → OPSEC → **identidad híbrida** → **playbook**. La nota `64 - Detección y evasión en AD` es la referencia rápida "ataque→telemetría"; el sub-tema `13` es la OPSEC a fondo. Las notas de dominación (golden/silver/diamond) cross-linkean a `69 - Forjado de tickets` para la detección, sin duplicar. **ADR 030 (foco CRTO)**: añadió esas 5 notas net-new, modernizó la pasada de las notas CPTS de julio (PSOs, `badPwdCount`/PDC, smart lockout cloud, `windapsearch` muerto, ángulo Beacon, fix del link `[[12 - MSSQL]]`), y creó la herramienta **`BloodHound`** en `Tools/01 - Recon y escaneo/` (3 notas + `.base`; CE v8, SharpHound, aristas/Cypher). Gotcha del renumerado: el script `obsidian eval` debe ser **ASCII puro** (lee los nombres acentuados del vault en memoria; nada de literales acentuados ni `$`/backticks al pasarlo por PowerShell).

**ADR 031 (mejoras más allá de CRTO, 2026-11-23)**: seis mejoras auto-dirigidas sobre el área ya madura, **sin renumerar** las notas 00-71 (los dos sub-temas net-new se **añadieron al final** de la cadena, 72-78). (1) **Identidad híbrida** (`14`, notas 72-77) como el mayor hueco profesional: el puente on-prem↔Entra ID (Entra Connect/sync account, PHS/PTA/Seamless SSO/`AZUREADSSOACC$` silver ticket, Golden SAML, PRT/pass-the-PRT, Intune y Cloud Kerberos Trust, detección). Tag nuevo **`Entra-ID`**. (2) **Playbook** (`15`, nota 78): capstone que encadena toda el área con puntos de decisión. (3) **Diagramas** (Mermaid) en relay (21), ADCS (árbol de decisión ESC en 37) y forjado de tickets (69). (4) **Mapeo MITRE ATT&CK** en el hub de detección (64). (5) **Huecos on-prem** como enriquecimientos (sin notas nuevas): Timeroasting (27), abuso de ADIDNS + WSUS sobre HTTP + RODC (48). (6) **5 herramientas net-new en `Tools/`**: `Rubeus` y `Mimikatz` (`05 - Credenciales`), `Certipy` e `impacket` (`06 - Explotación`), `PowerView` (`01 - Recon y escaneo`), cada una con `.base` + 2 notas, cross-linkeadas desde el arsenal (65). Fix de paso: 2 wikilinks mal numerados en la nota 21 (`[[32→35]]`, `[[27→30]]`) y el folder-trap `[[11 - Ataque a redes empresariales]]`. **Pendiente deliberado**: un área cloud/Entra standalone (tipo CARTP) con su propio grilling, si en el futuro se profundiza en la nube.

#### *Attacking Network Protocols* — notas operativas

- **Tags nuevos** (3, verificados como inexistentes antes de crearlos): `MITM`, `Reversing`, `Corrupcion-Memoria`.
- **Lo que el libro tiene muerto** (verificado 2026-08-03 contra la API de GitHub y páginas oficiales): **`Canape`/`Canape Core`** —la herramienta del propio autor, sobre la que están construidos *todos* los ejemplos prácticos— **sin mantenimiento desde 2017** → `mitmproxy` 12.2.3 con modos `raw_tcp`/`raw_udp`. **`IDA Pro Free 5`** (x86-32, sin decompilador, sin uso comercial) → **Ghidra 12.1.2** (libre, decompilador para todas las arquitecturas, **uso comercial permitido**). **`PEiD`** (muerto en 2011) → `Detect It Easy` + `capa`. **`Sulley`** → `boofuzz`. **`JD-GUI`** → `CFR`/`Vineflower`/`jadx`. **`Mallory`** y **Microsoft Message Analyzer** → retirados.
- ⚠️ **`Ettercap` NO está muerto**, en contra de lo que se repite: **v0.8.4.1 «Garofalo» de abril de 2026**. El flujo del cap. 4 sigue siendo válido; `bettercap` (v2.41.7, mayo 2026) gana en ergonomía y cubre IPv6, que Ettercap no.
- **Huecos del libro cubiertos como net-new**: **IPv6 completo** (no se menciona en las 340 páginas, y `mitm6` es hoy el vector MITM más rentable en redes Windows), **Frida**, **Kaitai Struct**, **use-after-free/confusión de tipos**, **fuzzing guiado por cobertura y con estado** (AFL++/AFLNet/`libdesock`), **sanitizers** y **mitigaciones post-2010** (CFI/CFG/XFG, Intel CET shadow stack+IBT, ARM PAC/BTI/MTE, RELRO).
- **El cap. 10 del libro se queda en DEP/ASLR/canarios** (estado de ~2010). Verificado a 2026: CET **existe pero no está activo por defecto** (glibc decidió no activarlo para no romper compatibilidad; hay que pedirlo con `GLIBC_TUNABLES=glibc.cpu.hwcaps=SHSTK`). No asumirlo en un objetivo — comprobar con `readelf -n`.
- **Caso real que valida el cap. 3**: **CVE-2026-55200** (`libssh2` ≤ 1.11.1, CVSS 4.0 **9,2**, junio 2026) es una escritura fuera de límites en `ssh2_transport_read()` por **no acotar superiormente `packet_length`** — exactamente el patrón «campo de longitud sin cota» del libro, ocho años después, en una librería madura y dentro de `curl`, `git` y PHP.
- **Deuda detectada**: `02 - Recursos/🛠️ Tools/Scapy/🔨📦 Scapy.md` estaba a **0 bytes** y `Firewalk/👣🏰 Firewalk.md` a 131. Scapy se rellenó y recibió `.base` (ADR 009 lo había descartado *por ser stub*, condición que deja de aplicar); Firewalk se rehízo después (ADR 022), y **ambos nombres-nota con emoji se normalizaron a la convención `00 - …` en la limpieza de ADR 026** (renombre vía API, backlinks reescritos).
- **`iptables` sigue funcionando pero es `iptables-nft`**: en Debian 10+, RHEL 8+ y Ubuntu 20.10+ es una capa de traducción sobre `nftables`, que Netfilter tiene en mantenimiento legado. Las notas usan sintaxis `nft` nativa con tabla de equivalencias.

##### Pasada de revisión (2026-08-03) — errores propios detectados y qué enseñan

Se revisaron las 58 notas buscando fallos, incoherencias y explicaciones cojas. **Lo encontrado no vino del libro, vino de la redacción**, y el patrón es reutilizable para futuras ingestas:

1. **Salidas de comando inventadas.** El ejemplo de Scapy mostraba `chksum = 0x47b`; el valor real es **`0x61a`** (calculado: `tag + sum(cuerpo)` = 3 + 1559 = 1562). ⚠️ **Toda salida de consola que se escriba en una nota hay que calcularla o ejecutarla, nunca estimarla** — se lee como verificada y no lo está.
2. **API mal usada por no leer la referencia.** El disector Lua hacía `if tvb:len() - offset < N then return 0 end` en `get_len`. Es **redundante y peligroso**: `dissect_tcp_pdus` ya garantiza el mínimo vía `min_header_size`, y devolver 0 puede dejar a Wireshark en bucle. El idioma correcto (comprobación de cordura devolviendo `tvb:len()`) sale del disector de ejemplo del propio repositorio de Wireshark.
3. **Escapado roto al escribir por heredoc.** Quedó `b"\\x00"` (4 octetos literales) donde debía ir `b"\x00"` (un NUL) en el addon de mitmproxy. Verificar con `grep '\\\\x'` tras escribir cualquier código con secuencias de escape.
4. **Prosa y código incoherentes.** El addon comprobaba `msg.content[0] == 0x00` como si fuera el tag, cuando en modo `raw_tcp` ese octeto es el byte alto de la longitud (casi siempre `0x00`, así que la condición era falsamente cierta). El volcado de la prosa mostraba el cuerpo ya desenvuelto; el código recibía el flujo crudo.
5. **Cifras plausibles pero falsas.** bzip2 se dio como «~500.000:1»; el valor correcto es **~1.400.000:1**. Y `calloc` se afirmó «obligado por el estándar» a detectar el desbordamiento — lo hacen glibc/musl/CRT en la práctica, pero ISO C no lo exige literalmente.
6. **Atribuciones vagas.** «el trabajo de 2024 sobre best-fit mapping» → es **WorstFit**, de Orange Tsai y splitline (DEVCORE), Black Hat EU 2024, con **CVE-2024-4577** (RCE no autenticada en PHP-CGI) como caso insignia. Una cita precisa vale mucho más que una alusión.
7. **Densidad de marcas por debajo del estándar.** 10 notas salieron con **cero** marcas frente a las 4-6 habituales del vault. Corregidas marcando frases existentes; la media sigue en ~1,7, por debajo de la guía, justificado por el peso de tablas y código pero **es una desviación real, no un óptimo**.

Además se profundizó donde la explicación se quedaba corta: **descodificación de varint paso a paso**, **lectura manual de un mensaje Protobuf** (tabla de `wire_type` + volcado comentado), **por qué una cadena ROP se encadena sola** (`ret` = `pop RIP`, con la pila dibujada), y **arnés de fuzzing que reconstruye el marco** para no acabar fuzzeando el validador de checksum.

### Área net-new: Evasión de perímetro de red y arsenal de escaneo (ADR 022)

Enriquecimiento **auto-dirigido** (no sale de un path): HTB usa **Nmap para todo** el descubrimiento y trata la evasión de perímetro con su capítulo clásico (fragmentación/*decoys*, era ~1999), inútil contra NGFW/NDR/DPI/inspección TLS/nube de 2026. Se añadió (a) un **bloque de metodología de evasión de perímetro** y (b) **arsenal de escaneo profesional** en `Tools/`. Vive en `Red Team/Evasión de defensas/`, que pasa a tener dos mitades: **perímetro (red)** y **endpoint (EDR)** — las dos fases de la cadena de evasión, en ese orden (atraviesas el perímetro para *llegar* al EDR).

| Bloque | Carpeta | Estado |
| - | - | - |
| Perímetro de red | `Evasión de defensas/00 - Evasión de perímetro de red/` (10 notas 00-09 + `Evasión de perímetro.base`) | ✅ Completado (2026-08-04) |
| Endpoint/EDR — Fundamentos, Hooking userland, Callbacks kernel | `01 - Fundamentos/` (4) · `02 - Hooking en espacio de usuario/` (3) · `03 - Callbacks de kernel/` (3) | En curso (proyecto EDR, en pausa) |
| Endpoint/EDR — resto | `04..09` (bases Level-2 huérfanos: Minifilters, ETW, Scanners/AMSI, Tradecraft, Caso práctico, Arsenal) | Pendiente |

**Herramientas net-new en `02 - Recursos/🛠️ Tools/`** (regla «tools siempre a `Tools/`», cada una su Level-2): `Masscan` (6), `RustScan` (3), `ZMap` (5, incl. ZGrab2/ZDNS), `sx` (3), `Smap` (2, pasivo vía Shodan), `ProjectDiscovery` (suite subfinder/alterx/dnsx/asnmap/cdncheck/naabu/httpx/tlsx/uncover/notify, 10 notas), `Firewalk` rehecho de stub (3). **`Nmap`**: las dos notas net-new de entonces (`08 - Detección…`, `09 - Arsenal…`) se **retiraron** en 2026-12-22 (ADR 060) por duplicarse con `Pentesting/01`; la cadena de Nmap queda en `00`-`07`.

#### Evasión de perímetro / escaneo — notas operativas

- **Renumerado**: el bloque de perímetro entró como `00`, empujando el contenido EDR de `00-08` a `01-09`. El Level-1 `Evasión de defensas.base` (filtro por ruta) y el Level-0 lo recogen solos; el Level-2 `Evasión de perímetro.base` casa por `Area`. Ningún `.base` hubo que tocarlo por el renumerado.
- **Altitud tools vs método**: las notas de perímetro **NO re-explican** la herramienta — cross-linkean a `Tools/` (el *cómo*) y a `Redes/Protocolos/` (el *cómo funciona*), y desarrollan metodología y detección/evasión. Misma separación que Footprinting↔Redes.
- **Tesis del bloque** (nota `08 - Cómo te ve el defensor`, Pirámide del Dolor aplicada al atacante): lo que va de **deformar el paquete** (fragmentación, decoys, `--badsum`) está **muerto** contra defensas que reensamblan/modelan comportamiento; lo que va de **mandar menos y parecerse a lo normal** (low-and-slow, blending TLS/JA4, rotación de origen, egress por SaaS) sigue vivo. La fragmentación se reconvierte en **diagnóstico** (identificar el inspector), no evasión.
- **Matriz de escaneo** (Nmap 09 · perímetro 01/09), resuelve el «todo con Nmap»: **velocidad** (masscan/naabu/RustScan) · **precisión y redes con pérdida** (Nmap) · **pasivo** (Smap/uncover/Shodan) · **evasión de perímetro** (bloque nuevo).
- **Modernización clave verificada (2026)**: JA3 → **JA4+** (FoxIO) como fingerprint TLS vigente; **JARM** para cazar C2 (lo hace `tlsx`); **domain fronting muerto** desde 2018 (CloudFront/Google/Cloudflare forzaron `SNI==Host`) → sucesor **ECH**; **`uTLS`** para imitar el `ClientHello` de navegador; **`fireprox`** (AWS API Gateway) rota IP y anula el rate-limiting por IP; **portquiz.net**/**Egress-Assess** para probar egress; **BCP38** (anti-spoofing) mata los decoys; reensamblado *host-os-policy* de **Suricata**/**Snort `frag3`** mata la fragmentación; base teórica **Ptacek & Newsham 1998** (inserción/evasión).
- **`Tools.base`**: las 7 herramientas nuevas se añadieron a la rama `1 · Recon y escaneo` de la fórmula `categoría` (hardcodeada — deuda ADR 019, **resuelta en ADR 026**: la fórmula ahora deriva la categoría de la carpeta padre, así que añadir una herramienta ya no la toca).
- **Link heredado roto corregido** (notas 01/02 del bloque): apuntaban a `[[10 - Documentación y reporting]]` (una **carpeta**, no una nota) → redirigidos a `Documentación y reporting.base` y `06 - Cómo redactar un hallazgo`.
- **Deuda EDR intacta**: la cola del bloque endpoint (`03 - Callbacks de kernel/09 - Manipulación de la imagen de proceso`) tiene `next` a `[[10 - Object callbacks y robo de handles]]`, nota **fantasma** del proyecto EDR en pausa — TODO deliberado, no lo toca este trabajo.
- **`Firewalk`** y **`Scapy`** llevaban nombre de nota con emoji como inconsistencia consciente (ADR 017); **normalizados a la convención `00 - …` en la limpieza de ADR 026** (renombre vía API, backlinks reescritos).

##### Pasada de revisión (2026-08-04) — qué encontró y qué enseña

Revisión crítica de las 10 notas de perímetro + las herramientas de escaneo (Masscan, RustScan, ZMap, sx, Smap, ProjectDiscovery, Firewalk, Nmap 08/09): ~34 notas leídas a fondo, ~24 claims contrastados contra **la API de GitHub y los ficheros fuente crudos** (`syn-cookie.c`, `crypto-blackrock2.c`, `templ-pkt.c`, `cyclic.c`, `module_tcp_synscan.c`, `httpx/runner/options.go`).

- **Las notas de herramientas salieron impecables**: 0 errores de dato. Cada versión, fecha, default de flag e interno de código verificado **resultó exacto** (SipHash-2-4 y S-boxes de DES en masscan, TTL 255, `httpx -random-agent` default `true` y `-rl 150`, `ja4ts` en ZMap, Fireprox push abril-2023…). **Lección invertida**: varias veces sospeché un dato y al verificar estaba bien — «corregir» desde memoria habría **metido** un error. Verificar, no presumir.
- **Hallazgo sistemático — el *trap* del link a carpeta**: `[[NN - Nombre de carpeta]]` (p. ej. `[[10 - Documentación y reporting]]`, `[[07 - Pivoting y túneles]]`) **no resuelve** —la carpeta no es una nota—; es la trampa que avisa la sección Home. **15 casos** repartidos por 6 áreas, corregidos a `[[<Área>.base|…]]`. Un scan Python (regex con lookahead de delimitador para no tocar `[[07 - Pivoting con sshuttle]]`) los caza en bloque. Verificado que **no queda deuda de este patrón** fuera del alcance.
- **Los errores estaban en lo redactado hoy (mío), no en la fuente** —igual que con *Attacking Network Protocols*—: URL de SpecterOps con **hash inventado** (301 a la raíz del blog) → sustituida por la verificable [Red Team Infrastructure Wiki](https://github.com/bluscreenofjeff/Red-Team-Infrastructure-Wiki); repo **`ginuerzh/gost` desfasado** (v2, 2024) → `go-gost/gost` (v3, vivo); **fecha de JA4+** «2024» → 2023 (repo creado 2023-09-22); ejemplo **`nft` REDIRECT incompleto** (fallaba sin crear tabla/cadena) → completado. **Regla**: toda cita y toda URL propias se verifican contra la API/fuente antes de darlas por buenas, con el mismo rigor que los datos de la fuente.

### Área net-new: OSINT y Google Dorking (ADR 025)

Enriquecimiento **auto-dirigido** (no sale de un path HTB): el vault solo tenía recon técnico disperso (Reconocimiento Web, Footprinting) y un tag plano `OSINT`. Se añadió **OSINT como disciplina completa** —lo que da ventaja al red teamer y los junior no controlan: metodología, OPSEC del investigador, personas, SOCMINT, brechas/stealer logs, GEOINT, dark web, frameworks—. Vive en `Red Team/OSINT/` (**área top-level**, Level-1 `OSINT.base`), 13 Level-2, **58 notas**. **Google Dorking** es el Level-2 `02` (no área hermana). La capa de **infraestructura es puente**: cross-linkea a Recon Web/Footprinting, no los reexplica.

| Sub-tema | Carpeta | Notas |
| - | - | - |
| Fundamentos | `OSINT/00 - Fundamentos de OSINT/` + `Fundamentos OSINT.base` | 6 (ciclo de inteligencia, pasivo/semipasivo/activo, taxonomía+Admiralty, legal RGPD/CP, verificación/sesgos) |
| OPSEC y atribución gestionada | `01 - OPSEC y atribución gestionada/` + `OPSEC OSINT.base` | 4 (4 capas, sock puppets, VM/red/navegador, fugas+checklist) |
| Google Dorking | `02 - Google Dorking/` + `Google Dorking.base` | 6 (operadores 2026, dorks por objetivo, GHDB/pagodo-archivado/Custom Search API, otros motores+GitHub dorking, defensa) |
| Personas e identidades | `03 - OSINT de personas e identidades/` + `OSINT de personas.base` | 6 (usernames, correo holehe/GHunt, teléfono, registros, pivote completo) |
| SOCMINT | `04 - SOCMINT/` + `SOCMINT.base` | 6 (panorama post-API-lockdown, LinkedIn/CrossLinked, X/Reddit, IG/FB/TikTok, Telegram/Discord, análisis de red) |
| Empresas y organizaciones | `05 - Empresas y organizaciones/` + `OSINT corporativo.base` | 4 (registros, tech stack+spoofability DMARC, cadena de suministro/M&A) |
| Infraestructura (puente) | `06 - Infraestructura y dominios/` + `OSINT de infraestructura.base` | 4 (Shodan/Censys/FOFA, ASN/BGP, certs/DNS pasivo) |
| Brechas y credenciales | `07 - Brechas, filtraciones y credenciales/` + `Brechas y filtraciones.base` | 4 (HIBP/Dehashed/IntelX, stealer logs+pass-the-cookie, reuse/spraying) |
| GEOINT, imágenes y metadatos | `08 - GEOINT, imágenes y metadatos/` + `GEOINT e imágenes.base` | 5 (EXIF/exiftool, inversa+IA, geolocalización Bellingcat, cronolocalización) |
| Dark web, pastes y foros | `09 - Dark web, pastes y foros/` + `Dark web OSINT.base` | 4 (panorama, Tor/OPSEC, motores/directorios, monitorización CTI) |
| Automatización y frameworks | `10 - Automatización y frameworks/` + `Frameworks OSINT.base` | 4 (SpiderFoot, recon-ng/Maltego, pipelines+IA) |
| Contra-OSINT (eje 2) | `11 - Contra-OSINT y reducción de huella/` + `Contra-OSINT.base` | 3 (indetectabilidad, reducción de huella/DELETE Act, detección/deception/canary) |
| Arsenal (eje 3) | `12 - Arsenal OSINT/` + `Arsenal OSINT.base` | 2 (arsenal por dimensión, estado del ecosistema 2026) |

**Tags**: familia jerárquica `OSINT/…` (paraguas `OSINT` + `OSINT/Fundamentos`, `/OPSEC`, `/Dorking`, `/Personas`, `/SOCMINT`, `/Corporativo`, `/Infraestructura`, `/Brechas`, `/Geoint`, `/Dark-Web`, `/Frameworks`, `/Contra-OSINT`, `/Arsenal`), patrón `Wi-Fi/…` e `IA/…`. El tag plano `OSINT` se mantiene como **umbrella** en notas cross-cutting externas (Fases/05, Footprinting/00-02); `Footprinting/03 - Enumeración de personal` migrado a `OSINT/Personas`.

#### OSINT — notas operativas

- **Cross-links entrantes** añadidos (lección Wi-Fi: escribir salientes no es integrar): Footprinting/00 y /03, Fases/05, Reconocimiento Web/00, Pentesting/11/02, AD/01/01. La subsección "Google Dorking" de `Reconocimiento Web/12 - Search Engine Discovery` se **recortó a puntero** al área nueva.
- **Frameworks OSINT en el área, no en `Tools/`** (desviación consciente de la regla "tools→Tools/"): SpiderFoot, recon-ng, Maltego se enseñan dentro de `10 - Automatización` por ser orquestadores OSINT-específicos. ProjectDiscovery (ya en `Tools/`) se cross-linkea. **TODO pendiente**: valorar migrarlos a `Tools/` con `.base` propio.
- **Estado del ecosistema verificado (2026-11-08)**: `pagodo` **archivado** (Google rompió `yagooglesearch`) → Custom Search JSON API; **SpiderFoot adquirido por Intel 471** (nov-2022, OSS sigue MIT en GitHub); `recon-ng` sin commits desde finales de 2024 → Amass; **Censys migró a CenQL** (rompió CSL); **X API de pago** desde feb-2026; **Pushshift (Reddit) muerto** + muro de login jun-2026; **Telepathy sin mantenimiento** → Telethon (v1.45, sep-2026); **`cache:` de Google retirado** 2024; `gitleaks` *feature complete* (`detect`→`git`/`dir`); **BGPView caído** (nov-2025, sin confirmar). Comandos verificados contra repos: holehe, GHunt, CrossLinked, gitleaks, pagodo.
- **Novedad 2026 a vigilar**: **geolocalización por IA** (GeoSpy, GeoSeer) lee píxeles sin EXIF → relega la búsqueda inversa a "segunda opinión"; precisión no verificada, tratar como hipótesis. **California DELETE Act / DROP** en vivo (ene-2026) para reducción de huella.
- **Marco legal**: el OSINT de datos personales **es tratamiento** bajo RGPD aunque el dato sea público; frontera penal en acceso ilícito (art. 197 bis CP) y uso de datos robados (197.2); jurisprudencia de scraping (hiQ, Meta v. Bright Data 2024). Las notas de brechas/dark web llevan avisos reforzados: observar/reportar, no descargar/usar fuera de alcance.
- **Pendiente de cierre** (no ejecutado por límite de uso): auditoría `pkm-structure-audit` formal del área y decisión sobre entrada de OSINT en `📋 Temario.md` como bloque de estudio (no es certificación).

### Área net-new: AppSec a nivel RTO senior (ADR 034)

Expansión **auto-dirigida** de `Red Team/Hacking web/` para llevar el AppSec a nivel Red Team Operator senior (no junior), tras una auditoría dirigida con sesgo a 4 fronteras (whitebox/code review · identidad moderna · clase HTTP avanzada · lógica y encadenamiento). La cobertura existente estaba ya sólida y current (verificado: JWT alg-confusion, GraphQL, smuggling clásico); el salto fue **net-new de profundidad**, en modo *append* (cero ruptura de cadenas). Continúa el push arrancado en ADR 033 (deserialización avanzada).

| Frontera | Dónde | Contenido |
| - | - | - |
| Clase HTTP — desyncs modernos | `25 - HTTP/Attacks/` (17-19) | client-side/browser-powered desync · 0.CL, CL.0 y doble desync (*HTTP/1.1 Must Die*, Kettle BH/DEF CON 2025) · response queue poisoning + pause-based + H2.CL/H2.TE |
| Clase HTTP — cache | `25 - HTTP/Misconfigurations/` (18) | Web Cache Deception (Doyhenard, *Gotta cache 'em all*, DEF CON 32 2024; distinta del poisoning) |
| Identidad moderna | `10 - Authentication/Avanzado/` (15-19) | OIDC · ataques OIDC + OAuth 2.1 (RFC 9700/9207) · JWT avanzado (jwk-injection, JWE, psychic signatures CVE-2022-21449, kid-injection) · sesión/cookies modernas (`__Host-`, SameSite bypass, DPoP) · WebAuthn/passkeys |
| Whitebox / code review | `37 - Whitebox Attacks/` (CWEE #12) | ver tabla CWEE |
| Lógica y parameter logic | `39 - Lógica de negocio y Parameter Logic Bugs/` (CWEE #15) | ver tabla CWEE |
| Encadenamiento | `40 - Encadenamiento de exploits/` (00-02 + `.base`) | anatomía de cadena · catálogo de cadenas canónicas (SSRF→metadata, redirect→OAuth, XSS→ATO, XXE→SSRF→RCE…) · del primitivo al impacto demostrable |

Fix de paso: el Level-1 `Web Pentesting.base` hardcodea `familia`/`certificación` por nº de carpeta → añadidos 37/39/40 y corregido que **38 Deserialización avanzada** caía en "Sin clasificar"/CWES (→ Inyección server-side / CWEE).

**Seguimiento estructural ejecutado al cierre (2026-12-03, sobre "termina con lo que queda")**: (1) carpetas emoji `05 - SQL Injection/1️⃣ Introducción`→`01 - Introducción` y `2️⃣ Nivel avanzado`→`02 - Nivel avanzado` (API `renameFile`, convención ADR 017; bases internos Area-based intactos, literales de ruta en Temario/CLAUDE.md corregidos); (2) 4 de las 5 notas de `19 - Common Applications/Misc/` traducidas al español (`IIS Tilde Enumeration`→`Enumeración de tilde en IIS`, etc.) — se mantiene en inglés el **puente intencional** `Attacking LDAP`, cuyo `prev`/`next` se reescribieron solos; 0 wikilinks colgando; (3) `📋 Temario.md` ticado (CWEE #12/#14/#15 — #14 Deserialización avanzada estaba sin marcar pese a existir desde ADR 033); (4) validación mecánica corrida (`dev:errors` limpio, `Area`+cadenas verificadas por `Grep`, caché de Dataview tirada y refrescada tras los renames). **Sin deuda pendiente de este push.**
