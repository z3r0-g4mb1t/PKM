---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-18
Estado: Aceptada
---

## Contexto

Las áreas de HTTP del vault (`25 - HTTP/Attacks`, `25 - HTTP/Misconfigurations`, `26 - HTTPs-TLS`, `32 - HTTP Parameter Pollution`, 53 notas) venían del módulo CWEE de HTB Academy. Dos problemas de fondo:

1. **HTTP/3 no existía en el vault.** Un `grep` insensible a mayúsculas por `quic|http/3|http3` sobre todos los `.md` devolvió **una sola línea** en todo el vault (`Redes/Protocolos/HTTP.md:107`). HTTP/3 está desplegado en producción desde hace años y es la superficie que menos herramientas inspeccionan.
2. **El material de HTB es de 2022-2023** y no cubre la investigación de 2025-2026, que es precisamente donde está el impacto en bug bounty: CRLF-Powered Desync, Shared-Parser Confusion, la familia de DoS de HTTP/2 y las técnicas de race condition sobre h3.

La pregunta estructural era **dónde** colocar HTTP/3, porque toca a la vez fundamentos de protocolo (`Redes/`) y ofensiva (`Red Team/Hacking web/`).

## Decisión

**Dos ubicaciones, con responsabilidades separadas y cross-link:**

- **Fundamentos** → `Redes/Protocolos/HTTP3 (QUIC).md`, una nota nueva junto a `HTTP.md` y `HTTPS.md`, siguiendo su convención (sin cadena Zettelkasten, `Area: "[[Protocolos de red.base|Protocolos de red]]"`). Cubre QUIC, streams, Connection ID, framing h3, QPACK y los tres caminos de descubrimiento.
- **Ofensiva** → `Red Team/Hacking web/25 - HTTP/HTTP3-QUIC/`, un **Level 2 hermano** de `Attacks/` y `Misconfigurations/` dentro de `25 - HTTP/`, con su propio `HTTP3-QUIC.base` y 8 notas encadenadas (`00`-`07`).

**Expansión de `Attacks/` con 4 notas net-new** (`20`-`23`), encadenadas tras la `19`, sin renombrar ninguna existente: CRLF-Powered Desync, Shared-Parser Confusion / HTTP Terminator, DoS de HTTP/2, y una nota de evasión dedicada (eje 2).


**Expansión paralela de los otros tres bloques**, sin cambios estructurales (notas net-new al final de cada cadena, ninguna renumerada):

- `Misconfigurations/` → `19 - Evasión de defensas de caché`, el eje 2 que faltaba en el bloque de caché.
- `26 - HTTPs-TLS/` → `12 - Encrypted ClientHello (ECH)` y `13 - TLS post-cuántico`. Mismo criterio que HTTP/3: son los dos cambios que HTB **no podía** cubrir porque no existían cuando se escribió el módulo. ECH pasó a **RFC 9849** en marzo de 2026 (con el RFC 9848 para su arranque por DNS) y `X25519MLKEM768` ya es el intercambio de claves de la mayoría del tráfico de navegador.
- `32 - HTTP Parameter Pollution/` → sección nueva en la `01` que conecta HPP con parameter cloaking, fat GET y request smuggling como **la misma causa raíz a distintas capas**, más el punto ciego de h2/h3.
**Criterio de honestidad epistémica**: donde la investigación publicada no cubre algo (p. ej. no existe un estudio a escala de bypasses de WAF por h3), la nota lo dice explícitamente en un callout y se presenta como **metodología de testeo**, no como catálogo de bypasses confirmados.

## Alternativas descartadas

- **`Hacking web/HTTP3/` como Level 1 propio** — habría roto la unidad de `25 - HTTP/` y obligado a duplicar los enlaces al bloque de smuggling, que es su contexto natural.
- **Anexar HTTP/3 al final de `Attacks/`** (notas `24`+) — mezcla dos protocolos en una sola cadena Zettelkasten de más de 30 notas y hace ilegible el `.base`. Un Level-2 hermano mantiene cada cadena a un tamaño navegable.
- **Una sola nota con fundamentos y ofensiva juntos** — habría quedado en 4.000+ palabras, muy por encima del máximo del vault, y habría dejado `Redes/Protocolos/` sin HTTP/3 pese a tener HTTP y HTTPS.
- **Reforzar las notas de herramientas existentes en vez de notas de evasión dedicadas** — se descartó porque la evasión de h1/h2/h3 es un eje **transversal** a los cuatro bloques del módulo; embutirla en cada nota de arsenal la habría fragmentado.
- **Renumerar `Attacks/` para intercalar las notas nuevas por tema** — coste alto (24 ficheros, todos los `prev`/`next`, todos los enlaces entrantes del vault) a cambio de un orden marginalmente mejor. Las notas nuevas van al final y los punteros desde `00`, `05`, `13` y `19` resuelven la navegación.

## Consecuencias

- `25 - HTTP/` pasa de 3 a **4 Level-2**: `Attacks` (24 notas), `Misconfigurations` (20), `HTTP3-QUIC` (8) y el `.base` de cada uno. `26 - HTTPs-TLS/` pasa de 12 a **14 notas**.
- **Cadenas tocadas**: `19 → 20 → 21 → 22 → 23` en `Attacks/` (la `19` tenía `Nota siguiente: ""`); `18 → 19` en `Misconfigurations/`; `11 → 12 → 13` en `26 - HTTPs-TLS/` (la `11` era la cola). La cadena de `HTTP3-QUIC` es nueva y completa. Las cinco cadenas se auditaron al cierre: una sola cabeza y una sola cola cada una, y reciprocidad `prev`/`next` verificada con script.
- **Enlaces entrantes añadidos** desde `00`, `05`, `13` y `19` de `Attacks/`, desde `02 - El single-packet attack` de `34 - Race Conditions/`, desde `Redes/Protocolos/HTTP.md:107`, desde `02 - Handshake TLS 1.2 y 1.3` hacia las dos notas TLS nuevas, y desde `01 - Parsing por stack…` de HPP hacia el bloque de caché y de smuggling.
- **Erratas corregidas**: `%0a%0d` → `%0d%0a` en `02 - Log Injection`; el byte-order Unicode de CRLF en `23` (error propio, no de HTB); **RFC 7230 derogado** citado en `06 - Introducción a HTTP Request Smuggling` y en `12 - Introducción a Session Puzzling` → RFC 9112 §6 y RFC 9110 §3.3; **RFC 7231 §4.3.1** citado en `04 - Técnicas avanzadas de Cache Poisoning` → **RFC 9110 §9.3.1**, cuyo texto nuevo nombra el request smuggling explícitamente y respalda la allow-list de métodos con cuerpo; SwiftMailer presentado como vigente en `04 - SMTP Header Injection` (discontinuado desde 2021); cierres de tipo "fin del módulo" en `16` de `Attacks/`, `17` de `Misconfigurations/` y `11` de TLS. El `Content-Length: 154` de la `11`, del que se sospechaba un off-by-one, se **recontó y es correcto**.
- **Erratas de documentación de herramientas**, verificadas contra código o manpage y anotadas en la nota correspondiente: `testssl.sh` — ROBOT es `--BB`/`--robot`, **no `-R`** (que es `--renegotiation`); `-T` es **Ticketbleed**, no TLS fallback (que es `-Z`); `--fast` y `--tls13` **no existen**; `--ids-friendly` omite cuatro comprobaciones. `sslyze` — `--json_out`, `--regular`, `--certinfo` y compañía **no están documentados** en el README de la 6.1.0. `PadBuster` — **`-ignorebody` no existe** y el repositorio se movió a `strozfriedberg/PadBuster`. `WCVS` — `-sb` pide `path:` y no `file:`; cinco clases de test están en el código y no en el README. `CRLFsuite` — **abandonado por sus desarrolladores** según su propio README. `crlfuzz` — el consejo de `-u` de su README se refiere a `go get`, no a la herramienta.
- `Redes/Protocolos/` se modifica, lo cual `CLAUDE.md` restringe — autorizado explícitamente por el usuario al elegir el split de fundamentos.
- **Honestidad epistémica aplicada en cuatro sitios**: no existe estudio público a escala de bypasses de WAF por h3 (`HTTP3-QUIC/06`), ni de parseo de parámetros duplicados sobre HTTP/2 end-to-end (`HPP/01`); las cifras de adopción post-cuántica que circulan no son verificables contra Radar y se marcan como tales (`TLS/13`); y CERT/CC no nombra los frames concretos de MadeYouReset (`Attacks/22`). En los cuatro casos la nota se presenta como **metodología**, no como catálogo.
- **Segunda pasada sobre las 19 heredadas** (misma fecha): se revisaron una a una y se enriquecieron **13**; las otras **6** (`03`, `10`, `14`, `15` de `Misconfigurations/` y `07`, `10` de TLS) se dejaron intactas tras verificar que su contenido es correcto y completo — engordarlas habría sido relleno. Lo que se añadió, por valor real y no por volumen:
  - **Clases de fallo que el material da por muertas y no lo están**: Zombie POODLE y GOLDENDOODLE (2019) sobre TLS 1.2 con `padcheck`; HPACK y QPACK como resurrección de CRIME, con RFC 7541 §7.1.1 literal (*"mitigates but does not completely prevent"*); los oráculos CBC como **clase** frente a Lucky13 como **ataque**.
  - **Vectores web que faltaban en notas de red**: `X-Forwarded-Proto` como SSL stripping de capa de aplicación, con su encadenamiento a cache poisoning; y el hallazgo de que los **escáneres de correo corporativos recorren el enlace de reset antes de entregarlo**, lo que elimina el requisito de interacción del usuario en el password reset poisoning.
  - **Cambios operativos de 2025-2026 que invalidan recomendaciones estándar**: la retirada de OCSP por Let's Encrypt (responders apagados el 2025-08-06) y el calendario de vida de certificados 398→200→100→47 días con la reutilización de DCV cayendo a 10 días.
- **Erratas de la segunda pasada**: la nota `11` de TLS recomendaba **OCSP stapling**, hoy sin sentido; la `01` lo presentaba como vigente. Las hojas de ruta de `00` de `Misconfigurations/` y de `00` de TLS terminaban en la última nota de HTB e ignoraban las net-new. Y errores **propios** de la primera pasada: `--file` de `testssl.sh` colocado en medio cuando la manpage exige que vaya el último, una tubería `dig | base64 -d` que fallaba por las comillas del formato de presentación, y **tres wikilinks con `\|` fuera de tabla** (en `09 - TE.CL` y `23`), que Obsidian habría renderizado con la barra invertida visible.
- **Controles automatizados al cierre**, sobre las tres áreas: enlaces rotos (0), pipes escapados fuera de tabla (0), bloques `---` de frontmatter distintos de 2 (0), bloques de código sin lenguaje (0), `Descripción` de más de 180 caracteres (5 corregidas, heredadas de un truncado automático), `Area` sin alias o apuntando a otro `.base` (0), una sola cabeza y una sola cola por cadena en las cinco cadenas, reciprocidad `prev`/`next` verificada con script, y coincidencia exacta entre el filtro de cada `.base` y el alias que usan sus notas.
- **Deuda abierta tras este ADR**: ninguna en estas áreas. Las 6 notas no tocadas lo están por decisión, no por omisión.
