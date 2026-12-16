---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-10
Estado: Aceptada
---

## Contexto

Petición de llevar el área `Red Team/Active Directory/` (contenido de origen CAPE/HTB) a nivel de apuntes profesionales senior 2026: mejorar explicaciones, cazar erratas, llenar huecos y comprobar si quedaba algún módulo HTB sin cubrir. El área ya era de las más maduras del vault (79 notas, 15 Level-2) tras los ADR 027-031 (nov-2026). El riesgo real no era la falta de contenido sino **churnar notas ya excelentes** por "mejorar por mejorar".

## Decisión

Auditoría **sistemática sub-tema a sub-tema** con sesgo a no tocar lo que ya estaba a nivel senior. Veredicto: todo el contenido **nov-2026 (ADR 027/030/031) es uniformemente senior y current** — se deja intacto. El margen estaba en las notas **jul-2026** y en cuatro huecos concretos. 11 notas editadas:

- **Fundamentos**: 02 (NTLMv1 eliminado 24H2/Server2025 + timeline deprecación + caveat CredGuard), 03 (callout FAST/armoring + RFC 6113).
- **Hueco credential-access**: 08 (sección net-new LSASS → PPL/Credential Guard/WDigest, decide si se puede volcar).
- **Prioridad Restricted Admin/RCG**: 43 (puntero), 44 (bloque PtH-sobre-RDP, el doble filo que las fuentes confunden), 62 (filas RCG + FAST).
- **Prioridad FAST**: plegada en 68 (OPSEC de Kerberos) — matiz clave: blinda el intercambio AS, **no** el roasting.
- **Notas flojas jul-2026**: 63 (Locksmith + ADeleg), 54 (trust key / TGT inter-realm / SID filtering).
- **Hueco delegación**: 34 (callout Bronze Bit, CVE-2020-17049).
- **Errata**: 41 (fuente etiquetada "ESC9/10" apuntaba a la URL del artículo de ESC14 — corregida).

Mapeo CAPE en `mapeo-paths.md` sincronizado: los módulos 3-15, antes "Pendiente", marcados **✅ Cubierto (net-new)** con rutas de carpeta corregidas (estaban pre-renumerado) y nota de que "cubierto" ≠ extracción 1:1.

## Alternativas descartadas

- **Overhaul completo de las 79 notas** — descartado: el grueso ya era senior; reescribir habría degradado contenido verificado y quemado presupuesto sin ganancia.
- **FAST como nota dedicada en el sub-tema 13** — descartado: insertar entre 71 y 72 obligaba a renumerar ~10 notas (69-78). Se pliega en 68, coherente con la doctrina *append-not-insert* del área (ADR 031). Si FAST crece, se promueve a nota propia entonces.
- **Desarrollar módulos CAPE "pendientes" como extracción nueva** — innecesario: el tema de los 13 módulos ya estaba cubierto net-new y más moderno que la fuente HTB. No hay módulo realmente sin cubrir.

## Consecuencias

- Área coherente a nivel RTO senior 2026 sin romper cadenas Zettelkasten (todas las ediciones fueron *in-place* o callouts; 0 renumerados, 0 wikilinks rotos).
- FAST referenciado desde 03, 62 y 68 — los tres apuntan a 68 como fuente única.
- `mapeo-paths.md` deja de decir "Pendiente" en falso; futura-yo no reextrae módulos ya cubiertos.
- Pendiente no abordado: el área cloud/Entra standalone (tipo CARTP) sigue siendo decisión futura con su propio grilling (ya anotado en ADR 031).
