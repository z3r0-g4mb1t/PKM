---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-03
Estado: Aceptada
---
---

## Contexto

El área `Red Team/Hacking web/` (39 sub-temas, 464 notas) está completa a nivel CWES y casi entera a nivel CWEE, pero el objetivo pasó a ser **AppSec a nivel Red Team Operator senior**, no junior. Una auditoría dirigida (scope: todo Hacking web; sesgo a 4 fronteras senior — whitebox, identidad moderna, clase HTTP, lógica/chaining) concluyó que la **cobertura es amplia y sólida**, pero faltaban **sub-técnicas concretas de profundidad** y **dos módulos CWEE sin crear** (Whitebox Attacks #12, Parameter Logic Bugs #15). El contenido existente verificado (JWT alg-confusion, GraphQL, smuggling clásico) estaba ya current, así que el trabajo era **añadir net-new**, no reescribir.

## Decisión

Añadir el contenido senior como **3 sub-temas net-new** + **ampliaciones a cadenas existentes**, sin tocar la numeración previa (append al final de cada cadena → cero riesgo de romper enlaces):

- **Sub-temas net-new**: `37 - Whitebox Attacks` (9 notas; Level-2 hermano de 35, ADR 016), `39 - Lógica de negocio y Parameter Logic Bugs` (7 notas; cubre CWEE #15), `40 - Encadenamiento de exploits` (3 notas; net-new transversal).
- **Ampliaciones**: `25 - HTTP/Attacks` +3 (desyncs modernos: client-side/browser-powered, 0.CL/CL.0 + doble desync [*HTTP/1.1 Must Die*, Kettle 2025], response queue + pause-based + H2.CL/H2.TE); `25 - HTTP/Misconfigurations` +1 (Web Cache Deception, Doyhenard DEF CON 32 2024); `10 - Authentication/Avanzado` +5 (OIDC, ataques OIDC/OAuth 2.1, JWT avanzado [jwk/JWE/psychic signatures], sesión/cookies modernas, WebAuthn/passkeys).
- **Fix estructural de paso**: el Level-1 `Web Pentesting.base` hardcodea `familia`/`certificación` por número de carpeta; se añadieron 37/38/39/40, corrigiendo además que **38 Deserialización avanzada** caía en "Sin clasificar"/CWES (debía ser Inyección server-side/CWEE).

## Alternativas descartadas

- **Insertar las notas de desync en mitad de la cadena de `25`** (orden lógico: clásico → moderno → HTTP/2): obligaba a renumerar 13-16 → renombrado masivo con reescritura de backlinks. Se descartó por riesgo; se añadió al final con cross-links y un callout en la nota 06 que apunta a las nuevas.
- **Carpeta `Modern Web/` agrupadora** para los temas "modernos": "moderno" es categoría temporal, no estructural, y rompería la convención de numeración por orden de estudio (ADR 004). Cada técnica vive en su sub-tema.
- **Renombrar las carpetas emoji `05/1️⃣ Introducción` y `2️⃣ Nivel avanzado` y traducir las notas inglesas de `19 - Common Applications/Misc/` a la vez que el push de contenido**: se **difirió** para no mezclar la autoría de contenido con la cirugía estructural, y se **ejecutó al cierre de sesión** a petición del usuario (ver Consecuencias). No se hizo *dentro* del push.
- **Reescribir notas existentes por "modernización"**: la verificación (GraphQL, JWT, smuggling clásico) las encontró ya current; reescribir desde memoria arriesga meter erratas (lección recurrente del vault). Se limitó la modernización a net-new.

## Consecuencias

- **+28 notas, +3 `.base` Level-2**; `Hacking web` pasa a 42 sub-temas. CWEE #12 y #15 quedan cubiertas. Las 4 fronteras senior quedan con tratamiento dedicado.
- **Riesgo de ruptura: nulo** — todo es append (cadenas nuevas autoría completa, o `next` de la cola existente editado) + edits aditivos. 0 enlaces-a-carpeta (se detectaron y corrigieron 8 en las notas nuevas) y se añadieron 4 cross-links entrantes desde notas predecesoras (35, 17/06, 30/04, 25/Misc/01) para integrar de verdad, no solo salientes.
- **CLAUDE.md**: actualizadas las filas CWEE #12/#14/#15 y añadida la nota de área net-new. **`📋 Temario.md`** ticado (CWEE #12/#14/#15, y corregido #14 Deserialización avanzada que estaba sin marcar pese a existir desde ADR 033).
- **Seguimiento estructural ejecutado al cierre (sobre "termina con lo que queda")**, con Obsidian abierto y API `renameFile` (ADR 017): (a) carpetas `05 - SQL Injection/1️⃣ Introducción`→`01 - Introducción` y `2️⃣ Nivel avanzado`→`02 - Nivel avanzado` (bases internos Area-based, no tocados; literales de ruta en Temario/CLAUDE.md corregidos); (b) 4 notas Misc traducidas al español, **menos** el puente `Attacking LDAP` (se mantiene en inglés por diseño — su `prev`/`next` se reescribieron solos a los nombres nuevos). 0 wikilinks colgando tras ambos renames.
- **Validación mecánica ejecutada**: `dev:errors` sin errores; `Area` y cadenas doble-invariante verificadas en las 28 notas nuevas, los 3 empalmes de cadena ampliada y las cadenas renombradas; caché de Dataview tirada y refrescada tras los renames.
