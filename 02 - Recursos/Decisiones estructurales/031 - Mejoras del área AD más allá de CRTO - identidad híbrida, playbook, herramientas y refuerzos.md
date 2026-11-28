---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-11-23
Estado: Aceptada
---

## Contexto

Cerrada la pasada CRTO del área AD (ADR 030), el área —madura y actual— seguía teniendo huecos **de referencia profesional**, no de examen: no cubría nada de **identidad híbrida** (Entra ID), que en 2026 es la superficie que separa a un operador de AD "clásico" de uno actual y vive pegada al dominio; no tenía un **recorrido end-to-end** (solo técnica-a-técnica); varias notas densas pedían **diagramas**; faltaba el **mapeo a MITRE ATT&CK** para reporting; quedaban **vectores on-prem de nicho** sin tratar (Timeroasting, ADIDNS, WSUS, RODC); y herramientas del día a día (`Rubeus`, `Mimikatz`, `Certipy`, `impacket`, `PowerView`) solo estaban *listadas* en el arsenal, sin nota propia en `Tools/` como Nmap o BloodHound. El usuario pidió ejecutar las seis mejoras.

## Decisión

Seis mejoras, ejecutadas **sin renumerar** las notas 00-71 (los sub-temas net-new se **añaden al final** de la cadena):

- **Identidad híbrida** como **sub-tema `14`** dentro del área AD (notas 72-77 + `AD Identidad híbrida.base`), centrado en el **puente on-prem↔cloud**: intro, Entra Connect y la cuenta de sync, on-prem→nube (`AZUREADSSOACC$`/Golden SAML), PRT, nube→on-prem (Intune/Cloud Kerberos Trust), detección. Tag nuevo **`Entra-ID`**.
- **Playbook** como **sub-tema `15`** (nota 78 + `AD Playbook.base`): capstone que encadena el área con puntos de decisión, al final de la cadena.
- **Diagramas** Mermaid en 21 (flujo de relay), 37 (árbol de decisión ESC) y 69 (dónde se forja cada ticket).
- **MITRE ATT&CK** como tabla nueva en el hub de detección (64).
- **Huecos on-prem** como **enriquecimientos** (no notas nuevas): Timeroasting en 27; ADIDNS/WSUS/RODC en 48.
- **5 herramientas** en `Tools/` (`Rubeus`, `Mimikatz`, `Certipy`, `impacket`, `PowerView`), cada una con `.base` + 2 notas, cross-linkeadas desde el arsenal (65).

## Alternativas descartadas

- **Entra ID como área top-level `Red Team/Entra ID/`** — descartado por ahora: el usuario enmarcó todo como "sección de AD", y lo que aporta valor inmediato es el **puente** híbrido (no un curso cloud completo). Un área cloud standalone (tipo CARTP) es un proyecto propio que merece su propio grilling; queda como pendiente deliberado.
- **Insertar los sub-temas nuevos en su orden lógico** (identidad híbrida antes de OPSEC; playbook al principio) — descartado: forzaría un renumerado completo justo tras el de ADR 030. Se prioriza **estabilidad** (append al final) sobre el orden de lectura ideal; la posición 14/15 tras OPSEC es defendible (extender a la nube y sintetizar son cierres naturales).
- **Huecos de nicho (Timeroasting/ADIDNS/WSUS/RODC) como notas atómicas propias** — descartado: forzaría más renumerados por contenido pequeño; encajan mejor como enriquecimientos de sus notas-primas (roasting, misconfiguraciones).
- **ATT&CK como nota dedicada** (precedente ATLAS en COAE) — descartado: una nota nueva renumera; la tabla vive mejor junto a la telemetría del hub de detección (64), que es donde se usa para el informe.
- **PowerView/Mimikatz como notas dentro del área AD** — descartado: son herramientas, van a `Tools/` (regla del vault), cross-linkeadas desde el área.

## Consecuencias

- Área AD: **15 Level-2, 79 notas (00-78)**, cadena única íntegra (71→72→…→78); **0 renumerados** de 00-71. `Tools/` suma 5 herramientas (10 notas + 5 `.base`); `Tools.base` las recoge sola (fórmula por carpeta, ADR 026).
- Tag nuevo `Entra-ID` (antes inexistente). La Home lo recoge sin tocarse.
- Se tocó `CLAUDE.md` (sección "Estructura del área AD": contadores, filas 14/15, cadena, nota de ADR 031).
- Correcciones de paso: 2 wikilinks mal numerados en la nota 21 (`[[32→35]]`, `[[27→30]]`, rotos desde su creación) y el folder-trap `[[11 - Ataque a redes empresariales]]` en el playbook.
- **Pendiente deliberado**: área cloud/Entra ID standalone (profundidad CARTP) con grilling propio, si se decide profundizar en la nube. La fase de **evasión de defensas dedicada** (Cobalt Strike a fondo, AMSI/ETW/AppLocker, EDR) sigue siendo el siguiente bloque del encargo original.
