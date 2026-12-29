---
tags:
  - Web/Red-Team
  - Bug-Bounty
Descripción: "Qué contenido web del vault estudiar primero para empezar a cazar, priorizado por lo que pagan y premian los programas en 2025-2026"
Fecha de actualización: 2026-12-21
Nota previa: "[[06 - Ejemplos de reportes (XSS, CSRF, RCE)]]"
Nota siguiente: "[[08 - Qué no reportar - falsos positivos, duplicados y N-A]]"
Area: "[[Bug Bounty.base|Bug Bounty]]"
---

El vault tiene más hacking web del que cabe en un par de meses de preparación. Esta nota ordena ese contenido por **retorno en bug bounty real**: qué hay que saber sí o sí antes del primer reporte, qué conviene en la segunda ola, qué se aprende cuando el objetivo lo pide y qué se aparca. El criterio de fondo es que <mark style="background: #ADCCFFA6;">el bug bounty paga el impacto demostrado sobre la aplicación, no la clase de vulnerabilidad en abstracto</mark>, y que la competencia (humana y automatizada) no se reparte igual entre clases.

> [!important]+ Supuesto de partida
> Se dan por sabidos los módulos web de la CPTS: [[Proxies web.base|Proxies web]], Reconocimiento web (notas 00-24 de [[Reconocimiento Web.base|Reconocimiento Web]]), [[XSS.base|XSS]] básico, [[SQL Injection.base|SQL Injection]] básica y SQLMap, [[Command Injection.base|Command Injection]], [[File Upload.base|File Upload]], [[File Inclusion.base|File Inclusion]], [[Brute Forcing.base|Brute Forcing]], [[Web Attacks.base|Web Attacks]] (verb tampering, IDOR, XXE) y [[Common Applications.base|Common Applications]]. Nada de eso aparece abajo.

# 1. El criterio: dónde está el dinero en 2025-2026

Cuatro señales, contrastadas contra los informes de las propias plataformas y contra la taxonomía de severidad de Bugcrowd (VRT):

- **El control de acceso domina y paga.** En HackerOne, los IDOR válidos subieron un 29 % en un año y un 116 % en cinco, y el *improper access control* un 18 % ([HackerOne, nov-2025](https://www.hackerone.com/blog/ai-security-trends-2025)); la propia plataforma dice que estos hallazgos, junto a las *misconfigurations*, <mark style="background: #FFB86CA6;">tienden a cobrar mejor</mark> ([HackerOne, ene-2026](https://www.hackerone.com/blog/2025-hpsr-researcher-signals)). En Bugcrowd, los críticos de *broken access control* crecieron un 36 % y son ya la categoría nº 1, con el pago medio de un crítico un 32 % más alto ([Bugcrowd, sep-2025](https://www.bugcrowd.com/press-release/bugcrowd-reports-an-88-increase-in-hardware-vulnerabilities-and-a-2x-spike-in-network-vulnerabilities-2025-ciso-report-reveals/)). La [VRT](https://raw.githubusercontent.com/bugcrowd/vulnerability-rating-taxonomy/master/vulnerability-rating-taxonomy.json) da **P1** a un IDOR que lee o modifica información sensible con identificadores iterables.
- **El XSS básico se está comoditizando.** Desciende por primera vez en HackerOne y el 78 % de los hallazgos válidos de *hackbots* son XSS ([HackerOne, ene-2026](https://www.hackerone.com/blog/2025-hpsr-researcher-signals)). <mark style="background: #8000E1A6;">Cazar XSS reflejado trivial es competir contra bots</mark>; lo que sigue valiendo es el XSS con impacto demostrado o con bypass de CSP.
- **El humano gana en lógica y flujos.** HackerOne atribuye los hallazgos de más valor a quien entiende cómo *debería* funcionar un flujo; la automatización rinde donde el patrón es conocido.
- **La IA es la superficie que más crece.** +210 % de hallazgos de IA válidos y +540 % de prompt injection en 2025, con 1.121 programas con IA en scope (+270 %). En el informe de 2026, la fuga del *system prompt* sube un 557 % y la *improper output handling* un 264 % ([HackerOne, oct-2026](https://www.hackerone.com/press-release/hackerone-report-reveals-growing-exposure-debt-vulnerability-backlogs-grew-131-even)).

En sentido contrario, la VRT deja en **P5/P4** lo que no merece estudio previo: cifrados TLS inseguros, cabeceras de seguridad ausentes, clickjacking sobre acciones no sensibles, open redirect por GET suelto y CSRF del logout.

> [!warning]+ Sesgo de las fuentes
> Son datos **de cada plataforma** sobre **sus** programas, no del sector entero, y los porcentajes son variaciones, no cuotas. Señalan tendencia, no garantizan pago. No pude verificar los datos del informe de YesWeHack 2025 (el PDF supera el límite de descarga) ni si el OWASP Top 10:2025 integra SSRF dentro de A01; aquí no se usan.

# 2. Nivel 0 — saber operar (antes del primer reporte)

Un reporte N/A o fuera de scope cuesta reputación en la plataforma, y el reporte es el producto que se cobra. Esto va primero aunque no enseñe ninguna técnica.

| Contenido | Por qué |
| - | - |
| [[00 - Programas de bug bounty y scope]] · [[01 - Reglas, legalidad y conducta]] | Scope, *safe harbor* y conducta: lo que te deja (o no) cobrar |
| [[04 - Mindset del cazador y encadenamiento de bugs]] · [[05 - Escribir un buen reporte]] | Cómo se piensa una cadena y cómo se redacta el impacto |
| [[29 - Recon de JavaScript]] · [[30 - Wordlists a medida]] · [[31 - Bypass de 403 y 401]] | Net-new, **no** son de la CPTS aunque vivan en su carpeta. Los endpoints ocultos del JS son donde aparecen los fallos de autorización |
| [[33 - Scope, programa y gestión de datos de recon]] · [[34 - Playbook y árbol de decisión del recon web]] | Recon acotado al programa y con un orden de decisión |

# 3. Nivel 1 — el núcleo (lo que más paga)

Es la parte que sí o sí hay que dominar antes de cazar. Siete bloques, en este orden:

| # | Contenido | Por qué |
| - | - | - |
| 1 | [[API Attacks.base\|API Attacks]] entero — sobre todo [[01 - Broken Object Level Authorization (API1)]] y [[06 - Unrestricted Access to Sensitive Business Flows (API6)]] | BOLA/BOPLA/BFLA son control de acceso en su forma moderna; continúa el IDOR de la CPTS |
| 2 | [[Lógica de negocio.base\|Lógica de negocio]] entero | Mass assignment, máquina de estados, cantidades y descuentos: donde los bots no llegan |
| 3 | [[Race Conditions.base\|Race Conditions]] entero, con [[02 - El single-packet attack (modernización 2023)]] | Límites, cupones y saldos; la técnica de 2023 lo volvió fiable |
| 4 | [[Authentication.base\|Authentication]] 00-10 + [[06 - Introducción a los Host Header Attacks]] y [[08 - Password Reset Poisoning]] | Es Broken Authentication (CWES), no el Login Brute Forcing de la CPTS. Reset de contraseña, 2FA y bypass anti-fuerza-bruta acaban en *account takeover* |
| 5 | [[07 - Introducción a OAuth 2.0]] a 10, [[16 - Ataques a OpenID Connect y OAuth moderno]] (15-16) y [[01 - Introducción a JWT]] a 05 | ATO en flujos SSO; JWT está en casi cualquier API |
| 6 | [[SSRF.base\|SSRF]] 00-05 + [[01 - Bypasses básicos de filtros SSRF]] | Webhooks, importadores por URL y metadata cloud; la VRT da P2 a la exposición de secretos internos |
| 7 | [[Encadenamiento de exploits.base\|Encadenamiento de exploits]] + [[Open Redirect.base\|Open Redirect]] | Convierten P4/P5 en P1/P2: un open redirect suelto es P4; como pieza para robar un código OAuth es ATO |
| 8 | [[Frameworks SSR modernos.base\|Frameworks SSR modernos]] entero | <mark style="background: #FF5582A6;">Superficie amplia con pocos cazadores</mark>: el recon clásico no la ve porque no hay rutas que fuzzear, y la autorización suele estar en el componente que dibuja el botón en vez de en la función que ejecuta |
| 9 | [[Supply chain web.base\|Supply chain web]] + [[24 - Impacto real de una response header injection\|impacto de una header injection]] | Dos sitios donde el triaje medio **infravalora** el hallazgo: una dependencia sin registrar o un `\n` en una cabecera se cierran como informativos salvo que lleves la cadena hasta el impacto. Saber llevarla es lo que paga |

<mark style="background: #FF5582A6;">En cuanto estén el nivel 0 y los bloques 1-3, ya se puede empezar a cazar</mark>; los bloques 4-7 se terminan en paralelo.

# 4. Nivel 2 — segunda ola (ya cazando)

| Contenido | Por qué |
| - | - |
| [[GraphQL.base\|GraphQL]] entero | IDOR en resolvers, introspección y *batching* para saltar el rate-limit de un OTP |
| [[03 - CORS Misconfigurations]] · [[05 - Bypass de SameSite y defensas de cabecera]] · [[06 - Tokens CSRF débiles y CSRF con JSON]] | CSRF moderno y CORS; el clickjacking (`24/08`) se salta |
| [[01 - Ataques desde la sesión de la víctima]] · [[05 - Bypass de CSP]] · [[10 - XSS en frameworks modernos]] · [[11 - HTML Injection, Content Spoofing y Dangling Markup]] | Lo que separa tu XSS del de un bot: impacto demostrado y CSP |
| [[18 - Web Cache Deception]] + [[03 - Ataques de Web Cache Poisoning]] (00-05) | Páginas autenticadas cacheadas = robo de datos o de sesión |
| [[Subdomain Takeover.base\|Subdomain Takeover]] entero | P3 en la VRT y escala con la automatización del recon |
| [[02 - Second-Order IDOR (blackbox)]] · [[04 - Cross-Site WebSocket Hijacking (CSWH)]] · [[05 - Autenticación y autorización en WebSockets]] · [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws]] · [[18 - Gestión de sesión y cookies modernas]] | Autorización indirecta, WebSockets y cookies `__Host-`/SameSite. En WS, el hallazgo vive en la autorización **por mensaje** y en el fallback HTTP del framework |
| [[03 - Inyección directa y fuga del system prompt]] · [[05 - Inyección indirecta en RAG, email y web]] · [[01 - XSS desde la salida del modelo]] · [[05 - Agencia excesiva y funciones vulnerables]] · [[06 - Exfiltración por renderizado de markdown]] | Solo si el programa tiene funciones LLM. VRT: fuga del system prompt P2, XSS por la salida del modelo P3, fuga de PII entre tenants P1 |

# 5. Nivel 3 — bajo demanda

Se estudia cuando el *fingerprint* del objetivo lo pide (la tabla «marker → técnica» de [[03 - Metodología de caza - mapear y atacar la aplicación]] hace de disparador):

- [[SSTI.base|SSTI]], [[NoSQL Injection.base|NoSQL Injection]], [[Prototype Pollution.base|Prototype Pollution]] (+ `XSS/Avanzado` 08-09), [[SQLi Blind.base|SQLi Blind]] y [[SQLi Avanzado.base|SQLi Avanzado]].
- [[PDF Injection.base|PDF Injection]]: generadores HTML→PDF como vía de SSRF/lectura de ficheros.
- [[HTTP Attacks.base|HTTP Attacks]]: request smuggling y desyncs pagan muy bien, pero <mark style="background: #FFB8EBA6;">exigen base sólida y conviene llegar con el nivel 1 dominado</mark>; aquí también CRLF.
- Session puzzling ([[HTTP Misconfigurations.base|HTTP Misconfigurations]] 12-17), [[HTTP Parameter Pollution.base|HTTP Parameter Pollution]], SAML ([[Authentication Avanzado.base|Authentication Avanzado]] 11-14), [[DNS Rebinding.base|DNS Rebinding]], [[JavaScript Deobfuscation.base|JavaScript Deobfuscation]] y [[Web Services.base|Web Services]] (SOAP).

# 6. Nivel 4 — aparcar

| Contenido | Por qué no ahora |
| - | - |
| [[HTTPs-TLS.base\|HTTPs-TLS]] | P5 en la VRT y casi siempre fuera de scope |
| [[ReDoS.base\|ReDoS]] | Casi todas las políticas prohíben probar DoS |
| [[SSI.base\|SSI]] · [[XSLT.base\|XSLT]] · [[LDAP Injection.base\|LDAP Injection]] · [[XPath Injection.base\|XPath Injection]] | Raros en la web moderna |
| [[Whitebox Pentesting.base\|Whitebox Pentesting]] · [[Whitebox Attacks.base\|Whitebox Attacks]] | Solo rinden si cazas sobre proyectos open source |
| [[Deserialización.base\|Deserialización]] · [[Deserialización avanzada.base\|Deserialización avanzada]] | 33 notas para una clase rara en caja negra |

# 7. Cómo usar esta ruta

- **Volumen**: niveles 0+1 ≈ 70 notas; nivel 2 ≈ 45. El resto se consume bajo demanda.
- **No esperar a terminar para cazar.** La habilidad de leer una aplicación ajena solo se entrena sobre aplicaciones ajenas; el estudio posterior se orienta por lo que aparece en el objetivo.
- **Practicar cada clase del nivel 1** en los [labs de PortSwigger Web Security Academy](https://portswigger.net/web-security/all-labs): access control, business logic, race conditions, OAuth, JWT, SSRF, GraphQL y web cache deception tienen su bloque.
- **Revisar esta nota cada año** con el informe nuevo de HackerOne/Bugcrowd y la versión vigente de la VRT: las prioridades se mueven (la IA no estaba en esta lista hace dos años).

> [!info]+ Fuentes (consultadas el 2026-12-07)
> - **HackerOne 2025 (HPSR, 9.ª ed.)** — tendencias IDOR/IAC/XSS, hackbots, crecimiento de la IA: [3 Signals from the 2025 HPSR](https://www.hackerone.com/blog/ai-security-trends-2025) (nov-2025) y [Insights to Carry Into 2026](https://www.hackerone.com/blog/2025-hpsr-researcher-signals) (ene-2026).
> - **HackerOne Security Research Report 2026 (10.ª ed.)** — categorías de IA, 92.194 reportes válidos y 89,1 M$ pagados (jul-2025 a jun-2026): [página del informe](https://www.hackerone.com/report/hacker-powered-security) y [nota de prensa](https://www.hackerone.com/press-release/hackerone-report-reveals-growing-exposure-debt-vulnerability-backlogs-grew-131-even) (oct-2026).
> - **HackerOne Top 10** — XSS como lo más reportado en bug bounty: [Top Ten Vulnerabilities](https://www.hackerone.com/lp/top-ten-vulnerabilities).
> - **Bugcrowd, Inside the Mind of a CISO 2025** — broken access control +36 % como categoría nº 1 de críticos, pagos de críticos +32 %: [nota de prensa](https://www.bugcrowd.com/press-release/bugcrowd-reports-an-88-increase-in-hardware-vulnerabilities-and-a-2x-spike-in-network-vulnerabilities-2025-ciso-report-reveals/) (sep-2025).
> - **Bugcrowd VRT** (release 2026-07-08) — todas las prioridades P1-P5 citadas: [vulnerability-rating-taxonomy.json](https://raw.githubusercontent.com/bugcrowd/vulnerability-rating-taxonomy/master/vulnerability-rating-taxonomy.json).
> - **OWASP Top 10:2025** — Broken Access Control se mantiene en A01: [introducción](https://owasp.org/Top10/2025/0x00_2025-Introduction/).
