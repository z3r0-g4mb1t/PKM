---
tags:
  - PKM/Planificacion
Fecha de actualización: 2026-12-03
Estado: En ejecución
---
---

Roadmap vivo del push para llevar **AppSec ofensiva a nivel RTO senior** (auditoría + plan del 2026-12-03). Se marca cada workstream al cerrarlo. El detalle de cada decisión estructural va a su ADR; el detalle de cada módulo, a la tabla de `CLAUDE.md`.

> [!info]+ Cómo se ejecuta
> Workstream por workstream, en orden. Cada uno: notas net-new researcheadas (fuentes primarias) + modernización/expansión de lo existente que toque + cross-links + `.base` + ADR si hay decisión estructural + actualización de `CLAUDE.md`/Temario al cerrar. "Expandir y actualizar" es parte del encargo, no solo net-new.

# Decisiones estructurales del push

- [x] **ADR 033** — Deser Java+.NET en `38 - Deserialización avanzada/` (`36` intacto)
- [ ] **ADR 0xx** — Área nueva para **supply chain + CI/CD + secretos** (no es web). Requiere grilling.
- [ ] **ADR 0xx** — **`Ingenieria/Criptografía/`** como área de fundamentos. Requiere grilling.

# Workstreams

## WS1 · Deserialización en lenguajes compilados (Java + .NET) — `38`
**Estado: ✅ cerrado (2026-12-03) — 18 notas 00-17 + `.base` + ADR 033.** Cadena 00→17 verificada; cross-links desde `36/01` y `36/14`. Pendiente bookkeeping: tick de CWEE 14 en `📋 Temario.md`. Java net-new puro (HTB no lo cubre) + .NET de CWEE 14, superado.
Java: `00` formato y `readObject` · `01` modelo de gadget chain · `02` URLDNS · `03` Commons-Collections paso a paso · `04` TemplatesImpl y bytecode (JPMS) · `05` JNDI y Log4Shell · `06` formatos no nativos (Jackson/Fastjson/XStream/SnakeYAML) · `07` ysoserial y GadgetProbe por dentro · `08` defensa Java (ObjectInputFilter/JEP 290 y límites).
.NET: `09` formatters y decompilación · `10` identificar y depurar · `11` ObjectDataProvider · `12` TypeConfuseDelegate y BinaryFormatter · `13` ViewState end-to-end · `14` ysoserial.net por dentro · `15` defensa .NET.
Transversal: `16` detección y evasión · `17` arsenal (cross-link a `36/14`).

## WS2 · Code review por stack — `35`/`37` (extender)
Por lenguaje/framework, cada uno catálogo de sinks + patrón de framework + caso: Java/Spring (SpEL, Spring4Shell, actuators, XXE) · .NET (Razor SSTI, machineKey, EF) · Python/Django-Flask (Jinja2 SSTI, .extra/.raw, pickle sessions) · PHP/Laravel (APP_KEY→RCE, Ignition) · Ruby/Rails (mass assignment, Marshal, secret_key_base) · Go (text/template, SSRF). **Fasear por stack.**

## WS3 · Parameter Logic Bugs (CWEE 15) — `Parameter Logic Bugs/` (crear)
Validation Logic Disparity · Unexpected Input · Null Safety (de HTB) + generalización: mass assignment/over-posting cross-framework, coerción de tipos, bypass de JSON Schema, workflow/state-machine bypass, límites numéricos, TOCTOU de negocio.

## WS4 · Whitebox Attacks (CWEE 12) — `37 - Whitebox Attacks/` (crear)
Hub que cross-linkea lo existente (PP `27`+`04/Avanzado`, Race `34`, timing `35`) + net-new **Type Juggling** (== PHP, magic hashes 0e, in_array, confusión en JSON, equivalentes Node/Python) + refuerzo PP client-side (gadgets en libs reales).

## WS5 · CI/CD & pipeline attacks — área nueva
PPE directo/indirecto · pwn requests (pull_request_target) · tags mutables · exfil de secretos del runner · permisos GITHUB_TOKEN · OIDC→cloud · cache/artifact poisoning. Casos: tj-actions (CVE-2025-30066), trivy-action (CVE-2026-33634), Nx, Ultralytics.

## WS6 · Supply chain / dependencias — área nueva (con WS5)
Dependency confusion · typosquatting/combosquatting · paquetes maliciosos · postinstall/lockfile · xz (CVE-2024-3094) · SBOM · alcanzabilidad de CVE transitiva.

## WS7 · AuthN/AuthZ moderno — `10 - Authentication/Avanzado/` (extender)
OIDC vs OAuth · PKCE y bypass · OAuth 2.1 · Next.js middleware bypass (CVE-2025-29927) · WebAuthn/passkeys · session fixation moderno.

## WS8 · Crypto failures app-level — nuevo Level-2 en `Hacking web/`
Padding oracle (CBC) · ECB pattern · hash length-extension · PRNG predecible/tokens · IV/nonce reuse (GCM) · bcrypt truncation · timing.

## WS9 · Fundamentos de criptografía — `Ingenieria/Criptografía/` (crear, ADR)
Primitivas, modos, MAC, KDF, PRNG, firmas — base de JWT/OAuth/WS8.

## WS10 · Tooling net-new — `02 - Recursos/🛠️ Tools/`
ysoserial + ysoserial.net + marshalsec (06-Explotación) · SCA (osv-scanner/Grype/Trivy) · secrets (trufflehog/gitleaks) · CI/CD (zizmor/actionlint/Poutine).

## WS11 · Cierre — completitud
Secretos (ofensiva dedicada) · SAST avanzado (reglas Semgrep/CodeQL propias, variant hunting) · framework moderno (gRPC/protobuf, RSC) · ASVS 5.0 como checklist ofensivo · pasada de modernización sobre las notas CWES más antiguas (XSS/SQLi/File Inclusion) y API Top 10 (HTB usa edición 2023).
