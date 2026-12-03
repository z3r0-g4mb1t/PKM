---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-03
Estado: Aceptada
---
---

## Contexto

`Red Team/Hacking web/02 - Reconocimiento Web` (29 notas 00-28 + `.base`) estaba ya moderno y bien formateado (2026: RDAP/sunset, `dnsx`/`puredns`, permutación, `httpx`/`nuclei`, favicon-hash, net-new 25-28 de cloud/nuclei/evasión/origen tras WAF), pero el usuario lo percibía **"lioso"**: junta muchas técnicas, herramientas y casos de uso en una cadena *pedagógica* (pasivo→activo→fuzzing) que **no tiene capa operativa** — ante una web real no hay un "empieza aquí; según lo que obtengas, ve allá". El bug bounty es prioritario para él y el recon es el primer paso de todo ataque web. Pidió: subir el área a nivel **Red Team Operator senior / bug bounty profesional**, mejorar y expandir explicaciones sin borrar nada, rellenar huecos, actualizar lo obsoleto, cazar erratas, y rematar con una **nota-checklist/árbol de decisión** de toda la fase (legible en 5 min, con ramas y enlaces).

## Decisión

Overhaul senior completo del área, con estas elecciones (grilling previo):

1. **Capa operativa net-new** — es el núcleo del arreglo de la "liosa":
   - **Canvas visual** `Mapa de decisión del recon web.canvas` como **pieza principal** (árbol de decisión clicable).
   - **Companion Markdown** `34 - Playbook y árbol de decisión del recon web` con el mismo flujo en **Mermaid** + checklist "SIEMPRE / SEGÚN OBTENGAS" + enlaces a cada técnica (respaldo si el Canvas falla, y nota encadenada/indexada).
   - **Intro `00` reescrita** como mapa mental (el *embudo del recon* en 7 etapas + 2 ejes transversales) con puntero destacado al capstone.
2. **6 notas net-new, appendeadas al final (29-34), sin renumerar** las 00-28: `29 Recon de JavaScript`, `30 Wordlists a medida`, `31 Bypass de 403 y 401`, `32 Recon visual a escala`, `33 Scope, programa y gestión de datos de recon`, `34` (capstone). El orden lógico lo da el capstone + cross-links, no el número.
3. **Una sola base** (`Reconocimiento Web.base`); sus vistas ya separan `Recon`/`Fuzzing`.
4. **Pasada de enriquecimiento senior** sobre 00-28 (profundizar, erratas, actualizar) + verificación por fuente primaria (`pkm-research`).

## Alternativas descartadas

- **Excalidraw como visual principal** — elegido **Canvas** dentro de la misma opción "visual": enlaces a notas de primera clase, JSON versionable y mantenible; el enlazado de Excalidraw es de segunda y se pudre. El Markdown+Mermaid se mantiene como companion (petición explícita del usuario).
- **Insertar los net-new en su posición lógica (renumerar)** — renumerar 29 notas + todos los `prev`/`next` + referencias externas es caro y arriesgado; *append + capstone + cross-links* da el orden operativo a riesgo casi nulo (precedente AD/ADR 031).
- **Dividir en dos Level-2 (Recon + Fuzzing)** — las vistas del `.base` ya los separan; dividir migraría el `Area` de ~10 notas y tocaría `CLAUDE.md` a cambio de poco.
- **Piloto de calibración antes del overhaul** — el usuario eligió overhaul completo; se entrega de forma incremental (capa operativa primero) para permitir corrección natural sin puerta de validación.
- **Solo el capstone en Markdown** — descartado: el usuario quiere la pieza visual como principal.

## Consecuencias

- El área pasa de 29 a **35 notas** (00-34) + 1 `.canvas` (primer lienzo del área).
- **`CLAUDE.md`**: actualizar el recuento/nota de las filas del mapeo (CWES #4/#5, CPTS #5) para reflejar notas 00-34 + capstone + Canvas. El **Temario no cambia** (el recon vive dentro de esos módulos; no es una certificación aparte).
- Durante la construcción habrá **wikilinks fantasma** temporales (el capstone y la intro enlazan a 29-33 antes de crearlas) y un **re-cosido de cadena** al insertar 29-33 entre `28` y `34`. TODO controlado, consistente en cada paso.
- Tags: se reutiliza la familia existente (`Recon`, `Fuzzing`, `Tipo/Introduccion`); no se inventan nuevos.
