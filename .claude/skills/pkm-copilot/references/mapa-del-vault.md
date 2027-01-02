# Mapa del vault para el copiloto

Qué área responde a qué **pregunta operativa**. Leer esto cuando no esté claro dónde buscar, o cuando la situación cruce varias áreas.

> **Regla de uso**: este mapa dice *dónde mirar*, no *qué hay dentro*. Antes de afirmar que algo no existe, enumerar la carpeta con `Glob` o `Grep "^Descripción:"`. El mapa puede quedarse atrás; el disco no.

Volumen medido el 2026-12-29: **2.139 notas** · `Red Team/` 1.582 · `02 - Recursos/` 346 · `Ingenieria/` 122 · `Blue Team/` 39 · `Redes/` 28 · 305 `.base` · 1 `.canvas`.

## Ruta rápida por pregunta

| La pregunta es… | Empieza por |
| - | - |
| «Tengo una red delante, ¿qué hay?» | `Pentesting/01 - Descubrimiento y escaneo de red/` |
| «Puerto/servicio X abierto, ¿qué saco?» | `Pentesting/02 - Footprinting/` (servicio por servicio, con el ataque inline) |
| «Tengo un parámetro/campo/endpoint» | `Hacking web/` (sub-tema por clase de bug) |
| «Tengo credenciales, ¿qué abren?» | `Pentesting/07 - Ataque a servicios comunes/01` (matriz credencial × servicio) |
| «Tengo un usuario de dominio» | `Active Directory/01`, `02`, luego el playbook del sub-tema que toque: credenciales `03/29b`, ACLs y delegación `05/38b`, ADCS `06/44b`, lateral `07/50b` — y `15 - Playbook/80` para la secuencia completa |
| «Tengo shell, soy nadie» | `Pentesting/09` (Linux) / `10` (Windows) |
| «Tengo shell, ¿cómo llego a la otra VLAN?» | `Pentesting/08 - Pivoting y túneles/` |
| «Tengo un bug suelto, ¿cómo lo hago grave?» | `Hacking web/40 - Encadenamiento de exploits/` |
| «Lo tengo confirmado, ¿cómo lo demuestro/reporto?» | `Pentesting/11 - Documentación y reporting/06` |
| **«¿Esto merece reportarse?»** | **`Hacking web/30 - Bug Bounty/08 - Qué no reportar - falsos positivos, duplicados y N-A.md`** — lista P5 por variante y coste de cada estado de cierre. Es la nota del vault que respalda `references/triaje.md` |
| «Veo /metrics, /actuator, un 9090 o un 9100» | `Hacking web/19 - Common Applications/Catálogo/07 - Telemetría expuesta - Prometheus, exporters y pprof.md` — inventario del defensor; dónde deja de ser informativo |
| «¿Qué rastro dejo?» | tag `Tipo/Deteccion` del tema + `Evasión de defensas/` |
| «¿Con qué herramienta?» | tag `Tipo/Arsenal` del tema + `🛠️ Tools/` |
| **«¿Y ahora qué? / ¿en qué orden?»** | **tag `Tipo/Playbook` del tema** — es la primera consulta del modo atasco |
| «No sé ni por dónde empezar» | `Doctrina pentesting/` + `Pentesting/00 - Fases del Pentesting/` |

## Playbooks y mapas de decisión (mirar ANTES de improvisar una secuencia)

Ya hay secuencias trazadas. Si la situación encaja en una, se cita y se adapta — no se reinventa.

> [!important]+ El tag `Tipo/Playbook` es el atajo (alta: ADR 067, 2026-12-26)
> Una nota `Tipo/Playbook` da la **línea principal ordenada**, las **ramas con su disparador** («si la respuesta es X → ir a Y») y el **criterio de abandono** del sub-tema. Consultarlo **antes** de reconstruir un procedimiento a mano desde notas atómicas.
>
> **Cobertura real: 55 de 173 sub-temas (2027-01-02).** Duplicada en la sesión del 2026-12-29 (de 18 a 37, con los 19 del bloque C) y ampliada el 2027-01-01/02 con catorce más: `HTTP Attacks`, `HTTP Misconfigurations`, `Ataques a contraseñas`, `Authentication Avanzado`, `XSS Avanzado`, `SQLi Blind`, `SQLi Avanzado`, `NoSQL Injection`, `Deserialización avanzada`, `WPA2`, `WPA3`, `Wi-Fi corporativo`, `Ataque a redes empresariales`, `Whitebox Pentesting` y `Whitebox Attacks`. El denominador 173 engaña —un tercio largo de esos sub-temas es conceptual y nunca llevará playbook—: el reparto medido y el backlog priorizado están en § «La cobertura de playbooks». La ausencia de nota `Tipo/Playbook` **no significa que no haya procedimiento** — significa que todavía está repartido por las notas del sub-tema y hay que componerlo.
>
> **Los 37, todos con la misma estructura** desde el 2026-12-29: diagrama de flujo (mermaid) · sección `Señales` (lo que devuelve el objetivo → qué significa → a dónde va) · pasos numerados · pata de reporte · criterio de abandono · callout con las notas que sostienen cada paso. **La sección `Señales` es lo que más rinde en modo atasco**: traduce la respuesta literal del objetivo —un código de error, un `etype`, un prefijo de hash, un privilegio de token— a la rama que toca.

> [!success]+ El bloque de inyección tiene playbook completo (alta: 2026-12-27)
> Las siete clases de inyección no-SQL tienen playbook **y** nota de telemetría defensiva. Es el bloque con mejor cobertura de ejes del vault, y la primera parada en modo atasco cuando el bug es de inyección:
>
> | Clase | Playbook | Telemetría |
> | - | - | - |
> | Command Injection | `06 - Command Injection/14` | `06/13` (Linux) + `06/12` (Windows) |
> | SSTI | `13 - SSTI/10` | `13 - SSTI/09` |
> | SSI | `14 - SSI/03` | `14 - SSI/02` |
> | XSLT | `15 - XSLT/04` | `15 - XSLT/03` |
> | LDAP Injection | `21 - LDAP Injection/08` | `21/07` |
> | XPath Injection | `22 - XPath Injection/10` | `22/09` |
> | PDF Injection | `23 - PDF Injection/07` | `23/06` |
>
> La clase **B** de PDF (inyección en el *formato*, no en el HTML) vive en `23 - PDF Injection/03` y es la que casi nadie prueba: aplica aunque la app use una librería «segura» que no acepte HTML.
>
> **Lo que más rinde de ese bloque en modo atasco**: cada playbook empieza por *identificar el motor/procesador* antes de elegir `payload`, porque en XPath, XSLT, SSTI y PDF la mitad de los `payloads` publicados no existen en el motor que hay delante. Si el usuario dice «probé el payload de X y no funciona», esa es la primera hipótesis, no «hay un filtro».

### La cobertura de playbooks, medida y con backlog (2027-01-02)

**55 de 173 sub-temas.** Pero <mark style="background: #FF5582A6;">173 es un denominador engañoso</mark>: un tercio largo de esos sub-temas es conceptual y **nunca** tendrá playbook. `Protocolos de red`, `Fundamentos de Go`, `HTTPs-TLS`, `Criptografía` o `Causas raíz de vulnerabilidades` explican cómo funciona algo; no hay procedimiento que ejecutar. Medir el eje contra 173 infravalora la cobertura real y, peor, sugiere trabajo que no hay que hacer.

**El criterio**: un sub-tema lleva playbook si es una **superficie de ataque o una técnica con decisiones encadenadas** (qué pruebo, qué significa lo que devuelve, cuándo abandono). No lo lleva si es fundamento, protocolo, lenguaje o doctrina.

**Backlog operativo, por tamaño** — los que sí deberían tenerlo y no lo tienen:

| Prioridad | Sub-tema | Notas | Por qué |
| - | - | - | - |
| 1 | `Prompt Injection` · `LLM Output Attacks` · `Red Teaming AI` | 16+17+15 | el playbook de IA es de área; falta el de cada superficie. **Único hueco grande que queda** |

El barrido completo de sub-temas sin playbook propio (2027-01-02, excluida el área de IA) dejó además una segunda tanda de candidatos, sin decidir aún: `XXE` (9), `CSRF` (12), `WebSockets` (8), `Supply chain web` (9), `Web Services` (9), `Ataques de segundo orden` (6) y `Frameworks SSR modernos` (5) en web; `Descubrimiento y escaneo de red` (13), `Shells y Payloads` (13) y `Transferencia de archivos` (12) en Pentesting; `WPS` (13), `Evil Twin` (12), `WEP` (13), `Portales cautivos` (9) y `Ataques a nivel de trama` (7) en Wi-Fi; `Evasión de perímetro de red` (12) y `Tradecraft moderno` (8) en Evasión; `Fuzzing y explotación` (10) y `MITM a nivel de red` (7) en Protocolos; y `Identidad híbrida y Entra ID` (7) en AD.

**Cerrados el 2027-01-01/02** (eran las prioridades 1–5 de las dos tandas): `HTTP Attacks` (26 notas), `Ataques a contraseñas` (22), `Authentication Avanzado` (20), `HTTP Misconfigurations` (20), `XSS Avanzado` (18), `SQLi Avanzado` (15), `SQLi Blind` (15), `NoSQL Injection` (18), `Deserialización avanzada` (18), `WPA2` (15), `WPA3` (14), `Wi-Fi corporativo` (14), `Ataque a redes empresariales` (18) y `Whitebox Pentesting` (19). El bloque de inyección queda completo —XSS y SQLi con playbook básico **y** avanzado, y las ocho clases de inyección cubiertas—; Wi-Fi pasa de tres metodologías de área a tener además una por tecnología; y los tres de procedimiento puro (engagement empresarial de perímetro a dominio, y el ciclo whitebox) cierran el post-explotación.

**No aplica** (conceptuales, y no cuentan como hueco): `Protocolos de red` (26) · `Aplicación y sistema` (13) · `Fundamentos de Go` (14) · `HTTPs-TLS` (14) · `Fases del Pentesting` (14) · `Criptografía` (10) · `Causas raíz de vulnerabilidades` (10) · `Estructuras de protocolo` (7) · `Trama` (7) · `Clientes HTTP` (8) · `Servidores HTTP` (5) · `HTTP3-QUIC` (8) · `Redes TCP-IP` (4) · `DNS` (4) · `Doctrina pentesting` (5) · `Doctrina defensiva` (5) · los cuatro `Fundamentos de …` · `Windows y PE` (4) · `Análisis de red` (3).

El resto de los 136 **está sin clasificar**: no se ha decidido si aplica. No se cuentan ni como hueco ni como exento hasta que se decida uno a uno.

> [!important]+ Qué significa esto para el copiloto
> Que un sub-tema no tenga playbook **no significa que no haya procedimiento** — significa que está repartido por sus notas y hay que componerlo leyendo el sub-tema entero (Fase 2, regla 2: enumerar el sub-tema completo). Los 52 ahorran ese trabajo; los demás lo exigen. Y en los 3 sub-temas del backlog de arriba, componerlo a mano es exactamente el caso en que el copiloto más tarda y más falla.


### Índice completo de los 55 playbooks (2027-01-02)

Rutas relativas a `Red Team/`. **Se cita con la ruta completa**, prefijando `Red Team/`.

| Sub-tema | Playbook |
| - | - |
| Recon web | `Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md` |
| XSS | `Hacking web/04 - XSS/14 - Playbook de XSS.md` |
| **XSS avanzado** | `Hacking web/04 - XSS/Avanzado/18 - Playbook de XSS avanzado.md` |
| **XXE** | `Hacking web/11 - Web Attacks/XXE/21 - Playbook de XXE.md` |
| **WebSockets** | `Hacking web/42 - WebSockets/08 - Playbook de WebSockets.md` |
| **CSRF y CORS** | `Hacking web/24 - CSRF/12 - Playbook de CSRF y CORS.md` |
| SQL Injection | `Hacking web/05 - SQL Injection/01 - Introducción/10 - Playbook de SQL Injection.md` |
| **SQLi a ciegas** | `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Blind/15 - Playbook de Blind SQL Injection.md` |
| **SQLi avanzada (white-box)** | `Hacking web/05 - SQL Injection/02 - Nivel avanzado/Advanced/15 - Playbook de SQL Injection avanzada.md` |
| Command Injection | `Hacking web/06 - Command Injection/14 - Playbook de Command Injection.md` |
| File Upload | `Hacking web/07 - File Upload/16 - Playbook de File Upload.md` |
| File Inclusion | `Hacking web/08 - File Inclusion/16 - Playbook de File Inclusion.md` |
| Autenticación | `Hacking web/10 - Authentication/14 - Playbook de autenticación.md` |
| **Autenticación avanzada** | `Hacking web/10 - Authentication/Avanzado/20 - Playbook de autenticación avanzada.md` |
| IDOR | `Hacking web/11 - Web Attacks/IDOR/13b - Playbook de IDOR.md` |
| SSRF | `Hacking web/12 - SSRF/09 - Playbook de SSRF.md` |
| SSTI | `Hacking web/13 - SSTI/10 - Playbook de SSTI.md` |
| SSI | `Hacking web/14 - SSI/03 - Playbook de SSI Injection.md` |
| XSLT | `Hacking web/15 - XSLT/04 - Playbook de XSLT Injection.md` |
| GraphQL | `Hacking web/16 - GraphQL/14 - Playbook de GraphQL.md` |
| APIs | `Hacking web/17 - API Attacks/17 - Playbook de pentesting de APIs.md` |
| Aplicaciones conocidas | `Hacking web/19 - Common Applications/00 - Introducción y metodología.md` |
| LDAP Injection | `Hacking web/21 - LDAP Injection/08 - Playbook de LDAP Injection.md` |
| XPath Injection | `Hacking web/22 - XPath Injection/10 - Playbook de XPath Injection.md` |
| PDF Injection | `Hacking web/23 - PDF Injection/07 - Playbook de PDF Injection.md` |
| **NoSQL Injection** | `Hacking web/20 - NoSQL Injection/18 - Playbook de NoSQL injection.md` |
| **Whitebox Pentesting** | `Hacking web/35 - Whitebox Pentesting/19 - Playbook del whitebox pentesting.md` |
| **Whitebox Attacks** | `Hacking web/37 - Whitebox Attacks/09 - Playbook del whitebox attacks.md` |
| **Deserialización avanzada** | `Hacking web/38 - Deserialización avanzada/18 - Playbook de deserialización avanzada.md` |
| Bug bounty · caza | `Hacking web/30 - Bug Bounty/03 - Metodología de caza - mapear y atacar la aplicación.md` |
| Race Conditions | `Hacking web/34 - Race Conditions/04 - Playbook de Race Conditions.md` |
| Deserialización | `Hacking web/36 - Deserialización/15 - Playbook de deserialización.md` |
| Lógica de negocio | `Hacking web/39 - Lógica de negocio y Parameter Logic Bugs/10 - Playbook de lógica de negocio.md` |
| **HTTP · ataques al protocolo** | `Hacking web/25 - HTTP/Attacks/26 - Playbook de ataques HTTP.md` |
| **HTTP · misconfigurations** | `Hacking web/25 - HTTP/Misconfigurations/20 - Playbook de HTTP Misconfigurations.md` |
| **AD · credenciales** | `Active Directory/03 - Ataques de credenciales/29b - Playbook de ataques de credenciales.md` |
| **AD · ACLs y delegación** | `Active Directory/05 - Delegación de Kerberos/38b - Playbook de abuso de ACLs y delegación.md` |
| **AD · ADCS** | `Active Directory/06 - ADCS/44b - Playbook de ADCS.md` |
| **AD · escalada y lateral** | `Active Directory/07 - Escalada y movimiento/50b - Playbook de escalada y movimiento lateral.md` |
| AD · compromiso completo | `Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md` |
| Footprinting | `Pentesting/02 - Footprinting/00 - Principios y metodología de enumeración.md` |
| Servicios comunes | `Pentesting/07 - Ataque a servicios comunes/01 - Metodología de ataque a servicios comunes.md` |
| **Pivoting** | `Pentesting/08 - Pivoting y túneles/23 - Playbook de pivoting y túneles.md` |
| **Privesc Linux** | `Pentesting/09 - Escalada de privilegios Linux/31 - Playbook de escalada de privilegios en Linux.md` |
| **Privesc Windows** | `Pentesting/10 - Escalada de privilegios Windows/31 - Playbook de escalada de privilegios en Windows.md` |
| **Contraseñas** | `Pentesting/06 - Ataques a contraseñas/22 - Playbook de ataques a contraseñas.md` |
| Wi-Fi · pentest | `Hacking Wi-Fi/00 - Fundamentos del pentesting Wi-Fi/00 - Metodología del pentest Wi-Fi.md` |
| Wi-Fi · cracking PSK | `Hacking Wi-Fi/07 - Cracking de contraseñas Wi-Fi/00 - Metodología del cracking de PSK.md` |
| Wi-Fi · engagement | `Hacking Wi-Fi/08 - Operativa de campo/00 - Metodología de un engagement Wi-Fi.md` |
| **Wi-Fi · WPA2** | `Hacking Wi-Fi/03 - Ataques a WPA-WPA2/15 - Playbook de ataque a WPA2.md` |
| **Wi-Fi · WPA3** | `Hacking Wi-Fi/05 - Ataques a WPA3/14 - Playbook de ataque a WPA3.md` |
| **Wi-Fi · corporativo** | `Hacking Wi-Fi/09 - Wi-Fi corporativo/14 - Playbook del engagement Wi-Fi corporativo.md` |
| **Engagement empresarial** | `Pentesting/12 - Ataque a redes empresariales/18 - Playbook del engagement de red empresarial.md` |
| IA · engagement | `AI Hacking/16 - Metodología y reporting de IA/00 - Metodología de un engagement de IA.md` |
| IA · red teaming | `AI Hacking/17 - Playbook de red teaming de IA/00 - Playbook de red teaming de IA.md` |

**En negrita, los siete que resuelven el post-explotación**: hasta el 2026-12-29 el vault tenía playbook de web y de Wi-Fi pero ninguno de «ya tengo un foothold, ¿ahora qué?». Era el hueco más caro del eje, porque es justo donde el pentester se atasca con más superficie por delante.

- **Recon web** → `Red Team/Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md` + `Mapa de decisión del recon web.canvas` (misma carpeta).
- **Encadenar bugs** → `Red Team/Hacking web/40 - Encadenamiento de exploits/`: `00 - Anatomía de una cadena de explotación`, `01 - Catálogo de cadenas canónicas`, `02 - Del primitivo al impacto demostrable`.
- **Compromiso de AD de punta a punta** → `Red Team/Active Directory/15 - Playbook/80 - Playbook de un compromiso de AD.md`.
- **Red teaming de IA** → `Red Team/AI Hacking/17 - Playbook de red teaming de IA/00 - Playbook de red teaming de IA.md`.
- **Servicios comunes** → `Red Team/Pentesting/07 - Ataque a servicios comunes/01 - Metodología de ataque a servicios comunes.md` (orden de prioridad + matriz credencial × servicio).
- **Aplicaciones conocidas** → `Red Team/Hacking web/19 - Common Applications/00 - Introducción y metodología.md` (+ su `Catálogo/`).
- **De la web al RCE en red interna** → `Red Team/Pentesting/12 - Ataque a redes empresariales/05 - De la web al RCE - cadenas de explotación.md` (seis cadenas completas).
- **Inyección no-SQL (las 7 clases)** → ver el bloque `Tipo/Playbook` de arriba. Entrada rápida por síntoma: backend XML → `22 - XPath Injection/10`; directorio/login LDAP → `21/08`; la app genera un PDF → `23/07` (y si la librería no acepta HTML, `23/03`); `{{7*7}}` da `49` → `13 - SSTI/10`; `.shtml` → `14 - SSI/03`; transformación XML → `15 - XSLT/04`; comando del SO → `06/14`.
- **Detección de bug por clase**: casi todo sub-tema tiene su nota de descubrimiento (`04 - XSS/05 - Descubrimiento de XSS`, `05 - SQL Injection/01 - Introducción/01 - Detección de SQL Injection`, `06 - Command Injection/01 - Detección`, `23 - PDF Injection/01 - Detección y fingerprinting`). Es el punto de entrada correcto cuando la superficie está identificada pero el bug no.

## Áreas transversales (lo que NO vive bajo el tema del bug)

Esto es lo que más se pierde cuando solo se grepea la carpeta del bug.

| Qué | Dónde | Notas clave |
| - | - | - |
| **Triaje · qué NO se reporta** | `Red Team/Hacking web/30 - Bug Bounty/08 - Qué no reportar - falsos positivos, duplicados y N-A.md` | la lista P5 de la VRT de Bugcrowd (v1.19.1) **por variante**, el coste en reputación de cada estado de cierre de HackerOne, el criterio de muerte en cinco preguntas y la tabla de qué primitivo P5 sí vale encadenado |
| **Reporting · severidad · remediación** | `Red Team/Pentesting/11 - Documentación y reporting/` | `06 - Cómo redactar un hallazgo` (unidad de trabajo), `04`/`05` (componentes), `02` (evidencias y capturas), `07` (buenas prácticas), `03` (tipos de informe), `08` (arsenal) |
| **Metodología · fases · priorización** | `Red Team/Pentesting/00 - Fases del Pentesting/` | — |
| **Mindset · crear circunstancias · deconflicting** | `Red Team/Doctrina pentesting/` | `00 - El mindset del atacante persistente`, `04 - Explotar y crear circunstancias`, `03 - Coordinación de operadores y deconflicting`, `02 - Atribución y operaciones de bandera falsa`, `01 - Pyramid of Pain` |
| **Evaluación de vulnerabilidades** | `Red Team/Pentesting/03 - Evaluación de vulnerabilidades/` | puente escaneo → explotación |
| **Transferencia de archivos** | `Red Team/Pentesting/04 - Transferencia de archivos/` | meter/sacar binarios sin romper OPSEC |
| **Shells y payloads** | `Red Team/Pentesting/05 - Shells y Payloads/` | — |
| **Ataques a contraseñas** | `Red Team/Pentesting/06 - Ataques a contraseñas/` | cracking, spraying, política de bloqueo |
| **Pivoting y túneles** | `Red Team/Pentesting/08 - Pivoting y túneles/` | `18` colisiones de rangos + runbook, `19` MTU/MSS y rendimiento, `22` árbol de decisión de herramienta, `17` pivot en cloud/gestionado |
| **Escalada de privilegios** | `Pentesting/09` (Linux) · `Pentesting/10` (Windows) | `09/16` namespaces y cgroups, `09/18` escape de Docker, `09/29`-`30` arsenal, `10/23` Citrix breakout |
| **Redes empresariales** | `Red Team/Pentesting/12 - Ataque a redes empresariales/` | el engagement completo, no la técnica suelta |
| **OPSEC · evasión de EDR/AV** | `Red Team/Evasión de defensas/` | `00` perímetro (WAF, IDS/IPS/NDR), `01/04` inventario de defensas, `05` ETW/ETW-TI, `06` AMSI, `07` tradecraft moderno, `08` defensas preventivas, `09` Linux/eBPF, `11` arsenal |
| **C2 e infraestructura** | `Red Team/Command and Control (C2)/` | `01` infraestructura, `02` detección y caza (útil para predecir qué ve el defensor) |
| **OSINT** | `Red Team/OSINT/` | `01` OPSEC y atribución gestionada, `06` infraestructura y dominios, `07` brechas y credenciales, `12` arsenal |
| **Tooling propio / automatizar** | `Red Team/Proyectos/` | 40 diseños de herramienta: guardián de alcance, priorizador de superficie, cartógrafo de pivoting, cazador de SSRF, explotador de condiciones de carrera… Tres tramos, con su estándar de ingeniería cada uno: Go (`00`-`16`, estándar en `35`), Python (`17`-`33`, estándar en `34`) y **hardware** (`36`-`41`, tag `Hardware`, con la lista de materiales dentro de cada nota) |
| **Presencia física y borde de red** | `Red Team/Proyectos/36`-`41` | Para el engagement con acceso físico: `36` régimen 802.1X de una boca sin transmitir, `37` notario de evidencia en hardware, `38` reidentificación de dispositivos bajo MAC aleatoria, `39` correlación hardware↔red en embebidos, `40` drop box con control fuera de banda, `41` tasa de tailgating con denominador |

## Árbol de áreas ofensivas

### `Red Team/Hacking web/` — 44 sub-temas

`01` Proxies web · `02` Reconocimiento Web · `03` JavaScript Deobfuscation · `04` XSS · `05` SQL Injection · `06` Command Injection · `07` File Upload · `08` File Inclusion · `09` Brute Forcing · `10` Authentication (+ `Avanzado/`) · `11` Web Attacks (+ `IDOR/`) · `12` SSRF · `13` SSTI · `14` SSI · `15` XSLT · `16` GraphQL · `17` API Attacks · `18` Web Services · `19` Common Applications (+ `Catálogo/`) · `20` NoSQL Injection · `21` LDAP Injection · `22` XPath Injection · `23` PDF Injection · `24` CSRF · `25` HTTP · `26` HTTPs-TLS · `27` Prototype Pollution · `28` DNS Rebinding · `29` ReDoS · `30` Bug Bounty · `31` Open Redirect · `32` HTTP Parameter Pollution · `33` Subdomain Takeover · `34` Race Conditions · `35` Whitebox Pentesting · `36` Deserialización · `37` Whitebox Attacks · `38` Deserialización avanzada · `39` Lógica de negocio y Parameter Logic Bugs · `40` Encadenamiento de exploits · `41` Ataques de segundo orden · `42` WebSockets · `43` Frameworks SSR modernos · `44` Supply chain web

### `Red Team/Active Directory/` — 16 sub-temas

`00` Fundamentos · `01` Enumeración · `02` LDAP y enumeración · `03` Ataques de credenciales · `04` Abuso de ACLs · `05` Delegación de Kerberos · `06` ADCS · `07` Escalada y movimiento · `08` Abuso de GPO · `09` MSSQL y SCCM en AD · `10` Trusts de dominio · `11` Dominación y persistencia · `12` Defensa, detección y arsenal · `13` Evasión y OPSEC · `14` Identidad híbrida y Entra ID · `15` Playbook

### `Red Team/AI Hacking/` — 18 sub-temas

`00` Fundamentos · `01` Prompt Injection · `02` Ataques multimodales · `03` LLM Output Attacks · `04` RAG y bases vectoriales · `05` MCP y seguridad de agentes · `06` Sistemas multiagente y A2A · `07` Memoria y persistencia · `08` Navegadores agénticos y computer-use · `09` Agentes de código y SDLC · `10` Ataques a los datos · `11` Aplicación y sistema · `12` Evasión de modelos · `13` Ataques de primer orden · `14` Ataques dispersos · `15` Privacidad en IA · `16` Metodología y reporting de IA · `17` Playbook

### `Red Team/Hacking Wi-Fi/` — 13 sub-temas

`00` Fundamentos · `01` WPS · `02` WEP · `03` WPA/WPA2 · `04` Evil Twin · `05` WPA3 · `06` Portales cautivos · `07` Cracking · `08` Operativa de campo · `09` Wi-Fi corporativo · `10` Ataques a nivel de trama · `11` Wi-Fi 6E, 7 y MLO · `12` Rastreo e inteligencia inalámbrica

### `Red Team/Hacking de protocolos/` — protocolo propietario o raro

`00` Metodología de análisis · `01` Estructuras de protocolo · `02` MITM a nivel de red · `03` Reversing de la implementación · `04` Causas raíz de vulnerabilidades · `05` Fuzzing y explotación

Es la carpeta correcta cuando aparece un **servicio que no se identifica** y la tentación es aparcarlo como *rabbit hole*.

### `Red Team/Desarrollo ofensivo (GO)/` — 18 sub-temas

Para cuando hace falta **escribir la herramienta** que no existe: `00` fundamentos · `01` TCP/IP · `02` clientes HTTP · `03` servidores HTTP · `04` DNS · `05` SMB y NTLM · `06` bases de datos y filesystem · `07` raw packets · `08` exploits y shellcode · `09` plugins y extensibilidad · `10` criptografía · `11` Windows y PE · `12` esteganografía · `13` C2 · `14` arsenal y OPSEC · `15` enumeración y fuerza bruta web · `16` escáner de vulnerabilidades web · `17` manipulación de cabeceras HTTP.

### `Red Team/Evasión de defensas/` — completa (37 notas, ADR 065)

`00` Evasión de perímetro de red (incl. **WAF por dentro** y **IDS/IPS/NDR por dentro**) · `01` Fundamentos (incl. **enumerar las defensas del objetivo**) · `02` Hooking en espacio de usuario · `03` Callbacks de kernel · `04` Minifilters y filtros de red · `05` ETW y Threat Intelligence · `06` Scanners, AMSI y ELAM · `07` Tradecraft moderno · `08` **Defensas modernas de Windows** (App Control, ASR, Credential Guard/HVCI, tamper protection) · `09` **EDR en Linux** (auditd, eBPF, evasión de sensores) · `10` Caso práctico · `11` Arsenal.

Atajos de copiloto: «¿me van a bloquear o solo a ver?» → `01/01` (capa de controles preventivos) · «¿qué defensas tiene este host?» → `01/04` · «¿por qué me bloquea el WAF?» → `00/09` (anomaly scoring) · «¿puedo matar el agente?» → `08/31` (la llave está en la consola, no en el endpoint) · «¿qué hago contra Falco/Tetragon?» → `09/33`.

## `02 - Recursos/🛠️ Tools/` — arsenal por función

La herramienta **nunca** vive bajo el área temática. Si la pregunta es «¿con qué lo hago?», aquí.

| Categoría | Herramientas |
| - | - |
| `01 - Recon y escaneo` | Nmap, Masscan, RustScan, ZMap, Smap, sx, Firewalk, Arjun, ProjectDiscovery, **BloodHound** (5 notas: arquitectura, recolección, aristas, Cypher en CE, recetario), PowerView, **NetExec** (5 notas: gramática, enumeración, spraying/volcado, ejecución, módulos y `nxcdb`) |
| `02 - Evaluación de vulnerabilidades` | Nessus, Nuclei, OpenVAS |
| `03 - Web` | Burp Suite, ZAP, Ffuf, SQLMap, Ghauri, NoSQLMap, jwt_tool, SAML Raider, Evilginx |
| `04 - Red y MITM` | Wireshark, Tcpdump, Scapy, bettercap, mitmproxy, **Responder** (3 notas: envenenadores vs servidores, `Responder.conf` y targeting, downgrades/WPAD/DHCP) |
| `05 - Credenciales` | Hashcat, John the Ripper, Mimikatz, Rubeus, **Kerbrute** (2 notas: oráculo Kerberos/userenum, spraying), **Snaffler** (2 notas: clasificadores y triaje, modos acotados y reglas) |
| `06 - Explotación` | impacket, Metasploit, Certipy, **bloodyAD** (2 notas: los cuatro verbos y autenticación, `get writable` y `--resolve-sd`) |
| `07 - Wi-Fi` | Aircrack-ng, hcxtools, Wifite, airgeddon, EAPHammer, hostapd, berate_ap, Wifiphisher, Fluxion, Kismet, MDK4, Reaver, sparrow-wifi, wifi_db, iodine, evilginx |
| `08 - Reversing y binario` | Ghidra, Frida, AFL++ |
| `09 - SAST` | Semgrep, CodeQL |
| `10 - Seguridad de IA` | PyRIT, Garak, promptfoo, MCP-Scan, ModelScan, Picklescan, Fickling, AgentDojo, Inspect |
| `11 - C2 y post-explotación` | Sliver |

Cada herramienta tiene su carpeta con `.base` Level 2. Si una herramienta no está aquí, probablemente se describe inline en la nota de `Tipo/Arsenal` del tema.

## Fundamentos (el «cómo funciona», no el «cómo atacar»)

Cuando el ataque depende de entender el protocolo o el motor:

- `Redes/Capas de red (1 - 4).md` y `Redes/Capas de red (5 - 7).md` — modelo de capas.
- `Redes/Protocolos/` — `FTP (21)`, `Wi-Fi (802.11)`.
- `Ingenieria/Bases de Datos/` — motores, para razonar sobre inyección.
- `Ingenieria/Inteligencia Artificial/` — fundamentos para el área de IA.
- El resto de `Ingenieria/` (Arquitectura Empresarial, BI, Gestión de Datos, Transformación Digital, IoT, Full-Stack, GPSI, Sistemas-Empresariales) es material académico: **no es material de engagement**, no citarlo en una respuesta operativa salvo que la pregunta sea de fundamentos.

## `Blue Team/` — el lado del defensor

Útil para responder «¿qué va a ver el SOC?» y para la pata de detección cuando el tema no tiene nota `Tipo/Deteccion`.

`00` Manejo de incidentes (+ `Etapas/`) · `01` Análisis de red · `02` Manejo de logs · `03` IDS e IPS · `04` Doctrina defensiva · `05` IA aplicada a la defensa · `06` Asegurar Windows · `07` Defensa de sistemas de IA.

Son solo 39 notas: cobertura fina. No prometer lo que no hay.

## Frontera de cobertura — lo que el vault NO tiene

**Leer esto antes de responder sobre un dominio que no esté en la lista de abajo.** `Red Team/` cubre cinco dominios y solo cinco:

> **Linux · Windows/Active Directory · Web · Wi-Fi · IA/LLM y sistemas agénticos**

Todo lo demás, o no está, o está solo como esquirla dentro de uno de esos cinco. Verificado contra disco en diciembre de 2026:

| Dominio | Estado real | Qué sí hay |
| - | - | - |
| **Móvil (Android/iOS)** | **No hay área.** Una sola nota | `Red Team/Hacking web/01 - Proxies web/12 - Proxying de apps móviles.md` — enrutar el dispositivo, instalar la CA y *certificate pinning*. Más `02 - Recursos/🛠️ Tools/08 - Reversing y binario/Frida/01 - Recetas de Frida para pentest.md`, que incluye saltar el pinning. **Nada** de análisis de APK/IPA, almacenamiento local, IPC, deeplinks, Keychain/Keystore ni reversing de la app |
| **Cloud** | **No es área propia**, pero hay cobertura real *alcanzada desde* web, red y AD | `Hacking web/02 - Reconocimiento Web/25 - Cloud asset recon.md` · `Hacking web/12 - SSRF/06 - De la SSRF al compromiso de la cuenta cloud.md` · `Pentesting/01 - Descubrimiento y escaneo de red/10 - Perímetro, CDN y cloud - descubrir lo que no se puede barrer.md` · `Pentesting/02 - Footprinting/02 - Recursos cloud.md` · `Pentesting/08 - Pivoting y túneles/17 - Pivoting en cloud y entornos gestionados.md` · `Active Directory/14 - Identidad híbrida y Entra ID/`. **No hay** auditoría cloud-native ni escalada de IAM como tema propio |
| **Contenedores y Kubernetes** | Cubierto **desde la óptica de post-explotación Linux**, no como plataforma | `Pentesting/02 - Footprinting/18 - Servicios de gestión y contenedores.md` · `Pentesting/09 - Escalada de privilegios Linux/16`, `/18`, `/30` |
| **SCADA / ICS / OT** | **No hay.** Menciones incidentales sueltas | Lo más cercano es la **metodología** de `Red Team/Hacking de protocolos/` para un protocolo binario desconocido — sirve para abordarlo, no para saber de Modbus |
| **Explotación de binarios** | **No hay área de pwn.** Hay causas raíz y fuzzing | `Hacking de protocolos/04 - Causas raíz de vulnerabilidades/` y `/05 - Fuzzing y explotación/`, orientados a servicios de red; más Ghidra, Frida y AFL++ en Tools |
| **Hardware / RF fuera de Wi-Fi** | **No hay** (sin BLE, sin SDR genérico, sin NFC) | Solo `Hacking Wi-Fi/12 - Rastreo e inteligencia inalámbrica/` dentro de 802.11 |
| **Social engineering / phishing** | **No hay área.** Solo la pieza técnica | `Hacking web/01 - Proxies web/` y `Hacking Wi-Fi/04 - Evil Twin/` traen Evilginx y portales cautivos como infraestructura, no la campaña |

> [!danger]+ Cómo se responde fuera de la frontera
> **No se cose una respuesta con notas tangenciales.** Si el objetivo es una app Android, el vault te da interceptar su tráfico y atacar su **back-end** —que es web, y ahí sí hay 611 notas— y nada más. Eso se dice literalmente: *«de lo que preguntas, el PKM cubre X; Y e Z no están»*, y lo que falte va a **candidato a nota**, no a conocimiento del modelo presentado como propio. Un pentester prefiere «aquí no tengo nada» a cinco párrafos genéricos que podría haber escrito cualquiera.

## Dónde buscar más detalle, si la nota no basta

Las notas del vault son en buena parte **síntesis propia** de muchas fuentes —foros de seguridad, cursos, investigación, documentación—, y por eso son la fuente de verdad. Que una nota no tenga sección `## Fuentes` **no dice nada sobre su calidad** y no es motivo para bajar la confianza ni para avisar al pentester.

Cuando de verdad haga falta ampliar un punto concreto que la nota menciona sin desarrollar, los enlaces están **repartidos por el cuerpo** en forma `[<título>](<enlace>)`: documentación de la librería, página de la herramienta, advisory o entrada de CVE, RFC o spec, hilo de foro, artículo de investigación. Se buscan en toda la nota, no en una lista final. Y **ante conflicto gana la nota**: si la fuente externa la contradice, se dice; no se corrige en silencio.

## Zonas donde conviene mirar dos veces

Nada de esto baja la confianza por sí solo. Son avisos operativos:

- **Técnicas sensibles a versión** (CVE, flag de herramienta, comportamiento de un motor o de un cliente): compara la `Fecha de actualización` de la nota con lo que estás viendo en el objetivo. Es el único caso en que la fecha es un dato de la respuesta.
- **Evasión de defensas**: área completa desde 2026-12-26 (ADR 065). Dos cadenas paralelas e independientes: perímetro (`00`, notas 00-11) y endpoint (`01`-`11`, notas 00-35). Ojo al `04` duplicado: `01 - Fundamentos/04 - Enumerar las defensas del objetivo` y `02 - Hooking/04 - Function-hooking DLLs` son notas distintas.
- **OSINT**: sin auditoría estructural todavía, así que la organización puede no ser la definitiva.
- **Índice `Descripción`**: está sano y es mejor de lo que se creía: **1.582/1.582 en `Red Team/` (100 %)** y 2015/2.139 en el vault (medido 2026-12-29). El «cero para ESC1» que motivó despriorizarlo era un artefacto de `sondeo.sh`, que buscaba `^Descripci.n:` y nunca casaba con el `ó` de dos bytes en UTF-8 (corregido 2026-12-29), pero muchas descripciones son la primera frase del cuerpo más que «qué resuelve la nota». Un grep sobre descripciones puede no casar aunque la nota exista — **no concluir ausencia sin bajar al cuerpo**.

## Puntos ciegos de recuperación (medidos 2026-12-29)

Tres cosas que el mapa **no** puede resolver y que hay que saber antes de concluir que algo no está:

- **El vault no indexa evidencia.** Los seis índices buscan términos técnicos; el modo `atasco` recibe lo que devuelve el objetivo. Medido: `Access denied for user` → 0 notas · `NT_STATUS_LOGON_FAILURE` → 0 · `Invalid template` → 0 · `could not be resolved` → 0. Sí están `KDC_ERR` (4) e `Internal Server Error` (2). Con un string literal: `sondeo.sh -e` primero, y si da cero, descomponer en componente / mecanismo / clase de bug. Es el **candidato a nota** de una capa `## Señales` en las notas de detección y en los playbooks.
- **Un puerto suelto es casi invisible.** `1521` solo aparece por concentración en cuerpo, en un fichero. `Pentesting/02 - Footprinting/` está por **nombre de servicio**, no por número, y no hay matriz global puerto → servicio → nota. Sondear siempre número **y** nombre.
- **`Tipo/Playbook` cubre 55 de 173 sub-temas.** Sin playbook el procedimiento existe igual, repartido por las notas del sub-tema, y componerlo es trabajo de la skill — no un hueco de contenido. Los de más tráfico **ya lo tienen** desde el bloque C del 2026-12-29 (XSS, SQLi, File Upload, File Inclusion, Authentication, IDOR, SSRF, GraphQL, APIs, deserialización, race conditions, lógica de negocio, las cuatro fases de AD, pivoting y las dos escaladas de privilegios): el reparto exacto está en el § «Índice completo de los 52 playbooks» de este mismo fichero, y el backlog priorizado de lo que sigue faltando —con el criterio de qué merece playbook y qué es conceptual y no lo llevará nunca— en § «La cobertura de playbooks». <mark style="background: #FF5582A6;">Si este párrafo y ese índice vuelven a discrepar, manda el índice</mark>: es el que se mide contra disco.

Y un matiz de nombre: lo que este mapa llama *«árbol de decisión de herramienta»* de pivoting (`08 - Pivoting y túneles/22`) vive dentro de `Red Team/Pentesting/08 - Pivoting y túneles/22 - Arsenal de herramientas de pivoting.md`; no es una nota aparte.
