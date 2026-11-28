---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-11-22
Estado: Aceptada
---

## Contexto

La [[028 - Fundamentos de AD y profundización de evasión (CRTO)|ADR 028]] dio al área AD la base conceptual y el sub-tema de OPSEC (foco CRTO). Pero el **lado ofensivo** seguía con huecos grandes para CRTO (que Samuel empieza en ~2 meses): la **delegación de Kerberos** (unconstrained/constrained/RBCD) no existía como contenido dedicado (solo menciones sueltas y una nota-proyecto); **ADCS/ESC1-16** solo se tocaba de pasada; la **dominación/persistencia de dominio** (golden/silver/diamond como *ataque*, AdminSDHolder, DSRM, custom SSP, Skeleton Key, golden gMSA/dMSA/cert) solo existía desde la óptica de *detección* en la nota 42; y faltaban **AS-REP roasting**, **abuso de GPO**, **MSSQL en AD** y **SCCM/MECM**. En paralelo, el bloque endpoint/EDR de `Evasión de defensas` llevaba en pausa desde julio con decenas de notas fantasma y 6 Level-2 huérfanos — justo la mitad de *defence evasion* que CRTO exige. Interrogatorio previo (`pkm-design-grilling`): 4 decisiones fijadas con el usuario.

## Decisión

1. **Cinco Level-2 ofensivos net-new en el área AD**, insertados en su posición temática (no al final): `05 - Delegación de Kerberos` (unconstrained, constrained S4U, RBCD), `06 - ADCS` (ESC1-16 + Certipy + golden certificate), `08 - Abuso de GPO`, `09 - MSSQL y SCCM en AD`, `11 - Dominación y persistencia de dominio`. Más una nota **AS-REP roasting** dentro de `03 - Ataques de credenciales`.
2. **Tercer renumerado del área** (receta ADR 017) para mantener la secuencia global monótona con las inserciones en orden de lectura CRTO. El área pasa de **9 a 13 Level-2** y de 45 a **67 notas (00-66)**. Se ejecuta **por filesystem** (PowerShell: reescritura de wikilinks por título exacto + rename de ficheros y carpetas) con Obsidian **cerrado** — reindexado limpio en el próximo arranque. Ventaja sobre `renameFile`: la reescritura por texto **sí** cubre los wikilinks dentro de bloques de código (el gotcha reconfirmado en ADR 027/028). Verificación: conteo de ficheros, resolución de todos los wikilinks y hash de contenido.
3. **Profundidad meticulosa (bajo nivel)**: el usuario pidió explícitamente, por ser áreas densas, explicaciones cuidadas con variedad de demostraciones y ejemplos (diagramas de flujo Kerberos/S4U, comandos desde Linux y Windows, el *porqué* de cada primitiva). Prima la suficiencia sobre la brevedad.
4. **Reanudación completa de `Evasión de defensas` (endpoint/EDR)**: se rellenan las notas fantasma y los 6 Level-2 huérfanos (`04 - Minifilters y red` … `09 - Arsenal`) desde *Evading EDR* (Hand, 2023) contrastado con el estado 2026 y la óptica CRTO (AMSI, ETW, Windows Defender, AppLocker/WDAC, inyección, sleep obfuscation, call-stack spoofing, caso práctico). **CrowdStrike se trata genéricamente**: sin acceso al producto, se cubre en el examen, no aquí.

## Alternativas descartadas

- **Añadir los sub-temas al final (sin renumerar)** — descartada por el usuario a favor de la secuencia global limpia, asumiendo el churn del tercer renumerado (patrón ADR 028).
- **ADCS solo como ampliación de `Pass the Certificate`** (`Pentesting/05`) — descartada: esa nota cubre el *uso* del certificado; el catálogo ESC1-16, la enumeración con Certipy y la persistencia por CA son superficie de AD con entidad propia. Se cross-linkea bidireccional, no se fusiona.
- **Golden/Silver/Diamond solo desde detección (nota 42)** — insuficiente: faltaba el *cómo* ofensivo. Se crean notas de ataque que cross-linkean a 42 (ahora 64) para la telemetría, sin duplicar.
- **Dejar `Evasión de defensas` en pausa** (solo pulir) — descartada por el usuario: CRTO necesita *defence evasion* endpoint completa.
- **MSSQL/SCCM en `Pentesting` o `Ingenieria/Bases de Datos`** — descartada para el ángulo AD (links, trusted links, coerción, site takeover); los fundamentos del motor siguen en `Ingenieria/Bases de Datos` (cross-link).

## Consecuencias

- **Mejora**: el área cubre el temario AD de CRTO de punta a punta (recon → delegación → ADCS → escalada → GPO/MSSQL/SCCM → trusts → dominación/persistencia → defensa → OPSEC), con secuencia 00-66 y la OPSEC (ADR 028) como capstone.
- **Churn**: tercer renumerado (21 notas existentes 24-44 → 25-66 según hueco; 4 carpetas renombradas 05→07, 06→10, 07→12, 08→13; 5 carpetas nuevas). Refs externas (Pentesting, Wi-Fi corporativo, OSINT) reescritas en el mismo pase.
- **Durante la construcción**: los slots de notas nuevas quedan como wikilinks fantasma (TODO) hasta que se escriben — estado normal de crecimiento.
- **CLAUDE.md**: actualizar la tabla del path CAPE (ubicaciones), la sección "Estructura del área Active Directory" (9→13 Level-2, 45→67 notas, nuevos rangos) y el estado de `Evasión de defensas` (sale de pausa).
- **Evasión de defensas**: deja de ser un proyecto en pausa; se completan sus 6 Level-2 huérfanos y las notas fantasma de la cadena.
