---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-10
Estado: Aceptada
---
## Contexto

Las tres áreas de credenciales/inyección —SQL Injection (`Hacking web/05`), Brute Forcing (`Hacking web/09`) y Password Attacks (`Pentesting/05`)— ya tenían un overhaul previo, pero sufrían de **densidad insuficiente** (2–4× por debajo del objetivo 1000–1500 palabras de teoría) y huecos conceptuales: faltaban notas sobre la teoría de KDF y coste de crackeo, identificación de hashes, el brute force web real con tokens CSRF, el fingerprinting del control anti-fuerza-bruta, la detección/telemetría desde el lado azul, y la cara transversal de SQLi (evasión de WAF, oráculos no convencionales, inyección en identificadores). El solape de Password Attacks con el área Active Directory amenazaba con duplicar contenido.

## Decisión

1. **Nuevo Level-2 hermano en SQLi**: `03 - Evasión y arsenal/` con su `SQLi Evasión y arsenal.base`, para la cara transversal (identificadores no parametrizables, oráculos, evasión WAF, detección, arsenal) que no encaja en la cadena lineal fundamentos→blind→advanced.
2. **Dos renumerados** con recosido de cadenas y enlaces entrantes:
   - Brute Forcing: huecos abiertos para `05 - ffuf y Burp Intruder`, `06 - Fingerprinting del control`, `08 - Detección y evasión` (de 7 a 10 notas).
   - Password Attacks: huecos para `01 - Hashes, KDF y coste`, `02 - Identificación de hashes`, `18 - Ataque a gestores de contraseñas` (de 19 a 22 notas).
3. **Cola de SQLi Advanced** ampliada sin renumerar: `12 - SQLi en APIs/JSON/GraphQL`, `13 - Dialectos SQLite y Oracle`, `14 - Truncation y type juggling`.
4. **Reparto con Active Directory por "puertas afiladas + cross-link"**: las notas Windows/AD de Password Attacks (07–17) mantienen el mecanismo justo y remiten a AD para el detalle (ESC1-16, DCSync, delegaciones). La densidad net-new va solo a lo exclusivo del sub-tema de credenciales.

## Alternativas descartadas

- **Meter la evasión de SQLi dentro de Advanced** — descartada: Advanced es una cadena lineal por motor (PostgreSQL→second-order→ORMs); la evasión es ortogonal y aplica a las tres fases. Un Level-2 hermano la aísla sin romper la narrativa.
- **Un Level-1 intermedio** para agrupar la evasión — descartada por el patrón del vault (ADR 009): los sub-temas crecen en Level-2 hermanos, no en Level-1 intermedios.
- **Duplicar el contenido AD** en las notas de Password Attacks para que fueran autocontenidas — descartada: genera deriva entre dos copias y contradice el principio "por tema, no por módulo". El cross-link mantiene una sola fuente de verdad en el área AD.
- **No renumerar y añadir las notas nuevas con sufijos** (`04b`, `04c`) — descartada: ensucia el orden y rompe la lectura secuencial; el renumerado atómico con relink es reversible vía git.

## Consecuencias

- +3 notas SQLi Advanced, +5 notas Level-2 Evasión (nuevo `.base`), +3 Brute Forcing, +3 Password Attacks; reescritura en profundidad de SQLi fundamentos (10) y buena parte de Blind/Advanced.
- Cadenas `prev`/`next` recosidas y **0 wikilinks a nota rotos** en las tres áreas (verificado contra el índice de 2080 nombres); reparados 7 enlaces preexistentes que apuntaban a nombres obsoletos (`ficheros`→`archivos`, casing de OOB, prefijos `MSSQL`, numeración `13`→`14`/`70`).
- Cifras verificadas contra fuente primaria: parámetros KDF de OWASP (Argon2id 19 MiB/t=2/p=1, PBKDF2-SHA256 600 000, bcrypt WF≥10 legacy, scrypt N=2¹⁷), modos hashcat de KeePass (13400 KDBX1-3, 34300 KDBX4+Argon2, 34301 KDBX4+AES), opciones `--level/--risk` de sqlmap, CVE-2023-32784, App-Bound Encryption de Chrome 127.
- `Web Pentesting.base`: fórmula de familia y filtro CPTS anclados a `"Hacking web/NN - "` con rama `/Evasión y arsenal` → "Net-new".
- Impacto en `CLAUDE.md`: ninguno (la estructura de 3 niveles y el reparto por tema ya estaban documentados).
