---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-11-23
Estado: Aceptada
---

## Contexto

De cara a la CRTO (arranque en ~2 meses), el área `Red Team/Active Directory/` —madura y en su mayoría actual tras ADR 028/029— seguía corta en tres frentes propios del examen: no existía ningún encuadre del **modelo de operación desde un C2** (todo el vault muestra impacket lanzado desde Kali, no desde un implante), el **movimiento lateral** mecánico estaba reducido a una nota de ~250 palabras (RDP/WinRM/MSSQL por grupo), y **coerción** + **NTLM relay** vivían dispersos en media docena de notas sin tratamiento de primera clase. Faltaban además **LAPS v2 / DPAPI de dominio** como técnica y una herramienta dedicada de **BloodHound** (el mapa central de CRTO). CrowdStrike (el EDR del lab CRTO) se deja fuera a propósito hasta tener acceso.

## Decisión

Cinco notas net-new, integradas en la cadena existente y renumeradas a una secuencia contigua **00-71** (72 notas):

- `05 - Operar AD desde un C2` (puente conceptual Beacon↔impacket: tokens, `execute-assembly`, SOCKS+proxychains; sin tradecraft de evasión, que es fase aparte).
- `20 - Coerción de autenticación` y `21 - NTLM Relay` (la familia PetitPotam/PrinterBug/DFSCoerce/WebClient y la matriz de relay SMB/LDAP/ADCS, con los defaults 2025-26 de SMB/LDAP signing).
- `44 - Movimiento lateral` (PsExec/WMI/SMBexec/DCOM/tareas/servicios + logon types + equivalentes Beacon↔impacket) y `45 - LAPS y DPAPI de dominio`.

Más una **pasada de modernización** de las notas CPTS de julio (enriquecimientos puntuales: PSOs, `badPwdCount` no replicado→PDC, smart lockout de Entra, `windapsearch` muerto, ángulo Beacon, fix del link mal dirigido `[[12 - MSSQL]]`→`[[46 - MSSQL en Active Directory]]`, filas nuevas en el hub de detección). Y la herramienta **`BloodHound`** en `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/` (3 notas + `.base`; CE v8/OpenGraph, SharpHound, aristas/Cypher con puente a cada técnica del área).

El renumerado se ejecutó con **Obsidian abierto**, vía un script `obsidian eval` que recorre la cadena `prev`/`next` en memoria y renombra en orden de lectura con `app.fileManager.renameFile`.

## Alternativas descartadas

- **Reservar todo el modelo C2 a la fase de evasión** — descartado: CRTO ejecuta *cada* técnica AD desde el implante, así que el encuadre pertenece al área AD ahora; la herramienta Cobalt Strike y la evasión de EDR sí se dejan para la fase de evasión.
- **Integrar el "cómo desde Beacon" en cada nota de técnica** (en vez de una nota-puente) — descartado: dispersaría y repetiría; mejor un puente único cross-linkeado.
- **Añadir las notas al final de la secuencia sin renumerar** — descartado: rompe la convención números=orden-de-lectura del vault; se prefiere renumerar (como en ADR 014/017/029).
- **Renumerar por PowerShell con Obsidian cerrado (método ADR 029)** — descartado esta vez: con Obsidian abierto, `renameFile` reescribe los wikilinks vault-wide incluido el frontmatter, y entre notas AD no hay links en bloques de código (la única carencia de `renameFile`). Menos fricción y reversible por git.
- **BloodHound como notas dentro del área AD** — descartado: es una herramienta, va a `Tools/` como el resto (regla del vault); se cross-linkea desde enumeración/arsenal/OPSEC.

## Consecuencias

- Área AD: **13 Level-2, 72 notas (00-71)**, cadena única íntegra (verificado: 0 wikilinks rotos; los 58 "numbered broken" del vault son fantasmas preexistentes del proyecto EDR en pausa y otras áreas, ajenos a AD).
- Todos los sub-temas del 01 en adelante se desplazaron de número; `renameFile` actualizó los enlaces en todo el vault (incl. notas de BloodHound y referencias externas). El hub de detección pasó de `59` a `64`; forjado de tickets, de `64` a `69`.
- Se tocó `CLAUDE.md` (sección "Estructura del área Active Directory" + referencia de la línea del módulo 22). Backup del contenido del vault al scratchpad antes del renumerado como punto de restauración.
- Pendiente deliberado: la herramienta/módulo completo de BloodHound de CAPE #4 (módulo 69) sigue sin extraer; lo creado es el set de enriquecimiento. La fase de **evasión de defensas** (perímetro + endpoint/EDR), con Cobalt Strike a fondo, es el siguiente bloque del encargo.
