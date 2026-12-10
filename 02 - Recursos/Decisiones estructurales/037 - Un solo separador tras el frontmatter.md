---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-08
Estado: Aceptada
---

## Contexto
La convención del vault cerraba el frontmatter con **dos** líneas `---`: la primera cerraba el YAML y la segunda pintaba una regla horizontal visible al principio de cada nota. Samuel ya no la quiere. Al retirarla, el vault tenía 1.526 notas con el doble `---` y 165 con uno solo.

## Decisión
- **Un solo `---`**, el que cierra el YAML, sin regla horizontal debajo. Actualizados `CLAUDE.md` (§ Frontmatter), la skill `pkm-library-workflow`, `Template para proyectos` y la ADR 036. La skill `pkm-note-format` ya mostraba un solo `---`.
- **Aplicado de golpe a todo el vault**: un script quitó la segunda línea `---` (y las líneas en blanco entre ambas) justo después del cierre del frontmatter en 1.524 notas.
  - Conservó BOM, finales de línea y fecha de modificación del fichero, para no inundar el panel «lo último tocado» de la Home.
  - Tampoco tocó la `Fecha de actualización`: es un cambio de formato, no de contenido.
- **Verificación**: un recuento posterior da 0 notas con doble `---`. En `git diff`, los ficheros afectados solo tienen borrados, salvo los 21 que ya tenían cambios propios. Copia de los originales en el scratchpad de la sesión.

## Alternativas descartadas
- **Quitarlo poco a poco**, al tocar cada nota: deja el vault mezclado durante meses.
- **Solo en Red Team** (1.119 notas): misma mezcla, solo que repartida por áreas.

## Consecuencias
- Las notas arrancan directamente con su contenido; cualquier nota nueva sigue la convención de un solo `---`.
- Diff grande pero mecánico (una línea por fichero): conviene hacer commit aparte del resto de cambios para que se pueda revertir limpio.
