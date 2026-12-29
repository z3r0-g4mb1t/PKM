---
tags:
  - Web/Red-Team
  - Bug-Bounty
  - Pentesting/Reporting
Descripción: "El criterio de muerte de un hallazgo antes de enviarlo: qué variantes no se pagan nunca, qué cuesta cada estado de cierre y cuándo lo mismo sí vale encadenado"
Fecha de actualización: 2026-12-29
Nota previa: "[[07 - Ruta priorizada de estudio]]"
Nota siguiente: ""
Area: "[[Bug Bounty.base|Bug Bounty]]"
---

Las notas anteriores cubren cómo se caza y cómo se escribe. Falta la decisión que va justo antes de pulsar «enviar», y es la que más separa a un cazador rentable de uno que trabaja gratis: <mark style="background: #ADCCFFA6;">cuándo **no** se reporta algo que técnicamente existe</mark>.

No es una cuestión de modestia. Es que el coste de enviarlo no es cero.

# Lo que cuesta un reporte malo, con los números de la plataforma

HackerOne cierra los reportes en cinco estados y cada uno mueve la reputación:

| Estado de cierre | Qué significa (definición de HackerOne) | Reputación |
| - | - | - |
| **Resolved** | *«The vulnerability has been resolved and no further action is required»* | **+7** |
| **Informative** | *«The report contains valid information, but the information provided doesn't require action»* | **0** |
| **Duplicate** | *«This issue has already been reported or is otherwise previously known by the customer team»* | **0** (o +2 si el original es tuyo) |
| **Not Applicable** | *«The report doesn't contain a valid reproducible issue, and the security implications have not been demonstrated»* | **−5** |
| **Spam** | *«The report is invalid because it does not describe a legitimate security vulnerability»* | **−10** |

<mark style="background: #FFB86CA6;">El daño real no está en los puntos, está en el **Signal**</mark>, que HackerOne define como «reputación media por reporte» en una escala de −10 a 7, calculada solo a partir de más de 3 reportes cerrados y sobre los últimos 365 días. Dos cosas se siguen de ahí, y son las que importan:

- **Informative y Duplicate no afectan al Signal.** Un duplicado no te hace daño: significa que encontraste algo real y llegaste tarde.
- **Not Applicable y Spam sí.** <mark style="background: #FF5582A6;">Un solo N/A entre cinco reportes hunde la media de la que dependen las invitaciones a programas privados</mark>, que es donde están los duplicados bajos y las recompensas altas.

Dicho de otro modo: el enemigo no es equivocarse, es enviar algo cuyo impacto no has demostrado. La diferencia entre `Informative` y `Not Applicable` está exactamente ahí — la propia definición de N/A dice *«the security implications have not been demonstrated»*.

> [!info]+ Y el reloj también cuenta
> Un reporte en **Needs More Info** más de 30 días se cierra automáticamente como `Informative`. Eso no penaliza, pero convierte en cero un hallazgo que quizá era válido. Si el triager pide un dato, se contesta.

# La lista autoritativa: P5 de la VRT de Bugcrowd

La mejor respuesta pública a «¿qué no se paga?» no es un hilo de Twitter: es la **Vulnerability Rating Taxonomy** de Bugcrowd, una taxonomía versionada y mantenida en abierto. <mark style="background: #ADCCFFA6;">Lo que ella clasifica como **P5** es lo que la industria trata como informativo o riesgo aceptado</mark>; por defecto Bugcrowd transiciona automáticamente esos envíos a estado `Informational`.

> [!important]+ El matiz que lo cambia todo: P5 es casi siempre una **variante**, no una clase
> Leer la VRT como «SSRF es P5» es el error. La taxonomía tiene tres niveles —categoría → subcategoría → variante— y las prioridades viven en las hojas. La misma categoría tiene entradas P1 y entradas P5.
>
> | Lo que es P5 | Lo que NO lo es |
> | - | - |
> | `SSRF → External - DNS Query Only` | SSRF con respuesta, o contra metadatos cloud |
> | `SSRF → External - Low impact` | SSRF interna |
> | `IDOR → View Non-Sensitive Information` | IDOR sobre datos de otro usuario |
> | `Reflected XSS → Self` · `Stored XSS → Self` | XSS con víctima real |
> | `Open Redirect → Header-Based` / `POST-Based` / `Flash-Based` | Open redirect en un `redirect_uri` de OAuth |
> | `Clickjacking → Non-Sensitive Action` / `Form Input` | Clickjacking sobre una acción con consecuencias |
> | `Username/Email Enumeration → Brute Force` | Enumeración que habilita un ATO concreto |
>
> <mark style="background: #8000E1A6;">La frase correcta nunca es «esta clase no se paga», es «**esta variante** de esta clase no se paga»</mark>. Y eso significa que el trabajo no es descartar el bug: es comprobar si estás en la hoja P5 o en la hoja de al lado.

Las entradas P5 con las que un cazador web se tropieza de verdad, agrupadas:

- **Cabeceras y TLS** — ausencia de `Content-Security-Policy`, `Strict-Transport-Security`, `X-Frame-Options`, `X-Content-Type-Options`, `X-XSS-Protection`, `Public-Key-Pins`; `Insecure SSL → Certificate Error`, `Insecure Cipher Suite`, `Lack of Forward Secrecy`; `Mixed Content (HTTPS Sourcing HTTP)`; `Missing Subresource Integrity`; `Missing DNSSEC`.
- **Correo y DNS** — `Missing or Misconfigured SPF and/or DKIM`, `Email Spoofing on Non-Email Domain`, `Email Spoofing to Spam Folder`, `Missing Certification Authority Authorization (CAA) Record`.
- **Divulgación** — `Internal IP Disclosure`, `GraphQL Introspection Enabled`, `Fingerprinting/Banner Disclosure` y `Software Versions Disclosed in Response Headers`, `Descriptive Stack Trace`, `Full Path Disclosure`, `Publicly accessible Robots.txt`, `Disclosure of Known Public Information`, `Outdated Software Version` (la versión vieja sin exploit aplicable).
- **Sesión y autenticación** — `Concurrent Logins`, `Excessive JSON Web Token (JWT) Lifetime`, `Failure to Invalidate Session → Long Timeout` / `On Logout (Server-Side Only)` / `On Email Change`, `Session Fixation → Local Attack Vector`, `Weak Password Policy`, `No 2FA Implementation`, `No Account Lockout`, y toda la rama `Weak Password Reset Implementation` (token que no se invalida tras login, tras cambio de contraseña o al pedir otro).
- **Comportamiento del navegador** — `Autocomplete Enabled`, `Save Password`, `Aggressive Offline Caching`, `Plaintext Password Field`, **`CSV Injection`**, `Tabnabbing`, `Lack of Security Speed Bump Page`.
- **CAPTCHA y rate limit** — `CAPTCHA → Missing` / `Brute Force`, `Captcha Bypass → OCR`, `No Rate Limiting on Form → Change Password`.
- **Configuración de servidor** — `Directory Listing Enabled → Non-Sensitive Data Exposure`, `Potentially Unsafe HTTP Method Enabled → OPTIONS` / `TRACE`, `Telnet Enabled`, `Cookie Scoped to Parent Domain`, `Missing Secure or HTTPOnly Cookie Flag → Non-Session Cookie`, `Unsafe File Upload → No Size Limit` / `No Antivirus` / `File Extension Filter Bypass`, `Lack of Password Confirmation → Change Password` / `Change Email Address`.
- **Inyección de contenido** — `Content Spoofing → Text Injection`, `HTML Content Injection`, `Homograph/IDN-Based`, `Right-to-Left Override (RTLO)`; `CSRF → Logout`, `CSRF Token Not Unique Per Request`.
- **Criptografía y cliente** — `Initialization Vector (IV) Reuse`, `Pseudo-Random Number Generator (PRNG) Seed Reuse`, `Use of Predictable Salt`, `Lack of Exploit Mitigations`, `Lack of Obfuscation`, `SSL Certificate Pinning → Absent` / `Defeatable`.
- **IA** — `Improper Input Handling → ANSI Escape Codes` / `RTL Overrides` / `Unicode Confusables`.

Dos lecturas útiles de esta lista. La primera: <mark style="background: #FFB8EBA6;">`CSV Injection` siendo P5 explica por qué el vault apenas la cubre y por qué no es una carencia relevante</mark> — sin ejecución demostrada no hay reporte que escribir. La segunda: `Unsafe File Upload → File Extension Filter Bypass` es P5 **por sí solo**, lo que confirma el criterio de [[16 - Playbook de File Upload|todo el sub-tema de subida de ficheros]]: saltarse el filtro no es el hallazgo, lo es lo que se consigue después.

# Lo mismo, encadenado, sí vale

Una entrada P5 es un **primitivo**, y un primitivo sirve para montar una cadena. Este es el movimiento que convierte un cierre informativo en un pago:

| Primitivo P5 | Se encadena con | Techo |
| - | - | - |
| [[00 - Introducción a Open Redirect\|Open redirect]] | el `redirect_uri` de OAuth | **Account takeover** |
| [[00 - Fundamentos de Subdomain Takeover\|Subdomain takeover]] | un `redirect_uri` ya registrado en el IdP | **Critical** |
| [[04 - Blind SSRF\|SSRF que solo resuelve DNS]] | un servicio interno que sí devuelve datos | Medium o más |
| [[13 - Escalado de Self-XSS\|Self-XSS]] | login CSRF, o una cookie con `SameSite` permisivo | XSS con víctima real |
| [[03 - CORS Misconfigurations\|CORS permisivo]] | un endpoint con credenciales y datos | exfiltración demostrada |
| [[08 - Clickjacking\|Clickjacking]] | una acción de un clic con consecuencia real | según la acción |
| Enumeración de usuarios | falta de rate limit en login y una wordlist | ATO concreto |

La metodología está en [[00 - Anatomía de una cadena de explotación]] y el inventario de cadenas que ya funcionan en [[01 - Catálogo de cadenas canónicas]]; cómo se pasa de primitivo a impacto demostrable, en [[02 - Del primitivo al impacto demostrable]].

> [!danger]+ Encadenar no es imaginar
> <mark style="background: #FF5582A6;">Una cadena se reporta cuando está validada de punta a punta, no cuando es plausible</mark>. «Esto podría encadenarse con X» en un reporte es una invitación a que te lo cierren como N/A, porque has enviado el primitivo P5 con una hipótesis pegada. Si la cadena no está probada entera, lo que tienes es trabajo pendiente, no un hallazgo.

# El criterio de muerte, en cinco preguntas

Un «no» en cualquiera de ellas y el hallazgo está muerto. En este orden, porque cada una es más barata que la siguiente:

1. **¿Está el asset en scope?** Antes que nada, y sin interpretaciones creativas: ver [[00 - Programas de bug bounty y scope]].
2. **¿Lo puede hacer un atacante ahora, con una petición concreta?** Si el paso del ataque no se puede escribir como una petición real que tú hayas lanzado, no hay reporte. *«Un administrador puede hacer X»* no es un hallazgo: el rol que ya está autorizado no es un atacante.
3. **¿El impacto está entre los que el programa acepta?** Fuera de esa lista no se paga, por elegante que sea la técnica.
4. **¿Es comportamiento documentado?** Changelog, documentación, issues abiertos y reportes divulgados del propio programa. Encontrar en la documentación del fabricante que algo es intencionado es el final del camino — como pasa con [[07 - Telemetría expuesta - Prometheus, exporters y pprof|las métricas de Prometheus]], que el proyecto declara explícitamente que no son secretas.
5. **¿Puedes demostrar el impacto, no solo la posibilidad?** Aquí no se mata: se **degrada**. Y para IDOR, BOLA y BFLA hay un listón concreto — dos cuentas tuyas y la respuesta de la cuenta A conteniendo datos de la cuenta B. Sin eso es Medium como mucho, lo pintes como lo pintes.

# Duplicados: el único cierre que no deberías temer

Un `Duplicate` no toca el Signal y, si el original es tuyo, suma +2. Lo que sí cuesta es el tiempo. Reducirlos:

- **Leer la actividad pública del programa** antes de empezar. Lo divulgado es el mapa de lo que ya se recogió.
- **Huir de la superficie obvia.** El dominio principal de un programa maduro lleva años peinado; las funcionalidades nuevas y los subdominios recién aparecidos, no.
- **Enviar rápido lo que sea obvio** y despacio lo que requiera cadena: lo obvio es lo que compite.
- **No partir un hallazgo en cinco reportes.** Un fix puede cerrar varios envíos, y la plataforma lo tratará como lo que es.

# Cuando no estás de acuerdo

Pasa, y hay una forma correcta de llevarlo: <mark style="background: #8000E1A6;">no se discute la etiqueta, se aporta la evidencia que falta</mark>. Si te cierran algo como `Informative` porque no viste demostrado el impacto, la respuesta útil no es argumentar la severidad — es volver, montar el paso que faltaba y añadirlo al mismo hilo. Si la discrepancia es real y la evidencia está completa, los programas tienen vía de mediación; usarla con un reporte a medias quema credibilidad que luego no se recupera.

Y un apunte de alcance: **fuera de scope no es lo mismo que inválido**. Un bug real en un asset fuera de scope se cierra como informativo y no se paga, pero sigue siendo un bug real — anótalo por si el scope se amplía, que es algo que pasa.

> [!info]+ Fuentes
> - [Bugcrowd — Vulnerability Rating Taxonomy](https://bugcrowd.com/vulnerability-rating-taxonomy) · la lista P5 de arriba sale del JSON de la taxonomía, versión **v1.19.1** publicada el **2026-07-08**. Es la fuente a reconsultar: cambia varias veces al año.
> - [Bugcrowd — Opt-In Program: P5 Informational](https://docs.bugcrowd.com/customers/submission-management/p5-opt-in/) · *«By default, P5 Informational findings are automatically transitioned by Bugcrowd to a 'Informational' status»*.
> - [HackerOne — Report States](https://docs.hackerone.com/en/articles/8475030-report-states) · definiciones de los cinco estados de cierre y su efecto en reputación.
> - [HackerOne — Reputation](https://docs.hackerone.com/en/articles/8369865-reputation) y [Signal & Impact](https://docs.hackerone.com/en/articles/8369891-signal-impact) · los valores −5 / −10 / +7 / +2, la escala del Signal y la ventana de 365 días.
