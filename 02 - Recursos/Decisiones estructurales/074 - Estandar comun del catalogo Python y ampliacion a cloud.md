---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-27
Estado: Aceptada
---

## Contexto

Las 14 notas de proyecto Python del catálogo (`16`–`29`) repetían una nota al pie idéntica sobre el stack transversal apuntando a la `16`, que no lo desarrollaba. Además compartían tres carencias: ninguna mencionaba el **fingerprinting de cliente** (JA4/JA4H) pese a que ocho proponían `httpx` contra producción, ninguna tenía capa de portfolio (métrica de impacto, laboratorio, guion de demo), y las 14 usaban un solo tipo de diagrama Mermaid (`flowchart`), sin una sola máquina de estados ni diagrama de clases. El catálogo tampoco tenía **ninguna cobertura de identidad en la nube**, pese a que es donde está hoy el acceso inicial contra empresas.

## Decisión

1. **Nota `34 - Estándar de ingeniería del catálogo Python`** como contrato compartido: criterios de admisión, stack transversal con su fundamento, arquitectura hexagonal por defecto, la capa de huella de cliente, el entregable de portfolio y los modos de fallo de ejecución. Las 14 notas repuntan su nota al pie a la `34` en lugar de a la `16`. Lleva `Estado: Referencia` y **no** lleva `Tipo/Proyecto` (no es una nota-artefacto).
2. **Tres proyectos nuevos** (`31` Conditional Access en Entra ID, `32` radio de impacto de credenciales filtradas, `33` cobertura de telemetría cloud) que abren el bloque de nube e identidad.
3. **Exención de densidad**: las notas de proyecto quedan fuera de la orientación de 1000–1500 palabras. Son especiales y se asumen largas.
4. **`Estado: Referencia`** como valor nuevo del campo, con `Estado != "Referencia"` añadido al filtro de la vista `Siguiente a construir` del `.base`, y la fórmula `nivel` guardada con `file.hasProperty("Dificultad")` para que una nota sin dificultad muestre `—` en vez de `⬛`.
5. **Estimaciones corregidas** donde el análisis las encontró optimistas: `17` 2→3 semanas, `23` 3→4-5, `27` 3→4, `28` 3→4, `29` 3→4-5.

## Alternativas descartadas

- **Desarrollar el stack dentro de la nota `16`** — la convertiría en una nota híbrida (proyecto + estándar) y obligaría a leer un proyecto concreto para entender el contrato de los otros trece.
- **Repetir el stack completo en las 14 notas** — 14 copias que divergen al primer cambio de versión de una librería.
- **Una nota de estándar por cada eje (stack / portfolio / huella)** — tres notas que siempre se leen juntas; la fragmentación no aporta.
- **No tocar el `.base` y aceptar la `34` en «Siguiente a construir»** — una entrada permanente que nunca se puede cerrar ensucia la única vista accionable del índice.
- **Dejar el campo `Lenguaje` como está** — ver consecuencias: queda pendiente, no resuelto.

## Consecuencias

- El contrato de ingeniería se mantiene en un solo sitio; añadir un proyecto Python es heredarlo, no redactarlo.
- El catálogo pasa de 31 a 34 notas y la cadena Zettelkasten corre `00` → `34` íntegra (verificada: una cabeza, una cola, todos los pares recíprocos).
- Aparece un valor de `Estado` que no es un estado de construcción. Si se crean más notas de referencia en el catálogo, el filtro ya las excluye.
- **Deuda identificada y no resuelta**: el campo `Lenguaje` existe en las notas `16`–`34` y **no** en las `00`–`15` (Go), y **el `.base` no lo usa en ninguna vista** — filtra por tag (`file.hasTag("Python")`). Es metadato muerto e inconsistente. Decidir si se completa en las 16 notas de Go o se retira de las 19 restantes es una decisión estructural propia, pendiente.
- Las notas de proyecto quedan explícitamente fuera de la métrica de densidad de `pkm-note-format`; cualquier auditoría futura debe tratarlas como excepción declarada.
