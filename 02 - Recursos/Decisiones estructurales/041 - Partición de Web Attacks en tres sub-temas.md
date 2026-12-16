---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-11
Estado: Aceptada
---
## Contexto

`Red Team/Hacking web/11 - Web Attacks/` venía del módulo *Web Attacks* de HTB (CPTS) y agrupaba **21 notas de tres vulnerabilidades sin relación técnica entre sí**: HTTP Verb Tampering (5), IDOR (8) y XXE (7), más una introducción. Un único `.base` Level 2 (`Web Attacks.base`) las indexaba todas.

El problema es doble. El índice mezclaba tres temas, así que no servía para navegar ninguno: buscar "cómo enumerar IDOR" obligaba a leer 21 filas. Y la agrupación **replicaba la estructura del curso en vez de la del conocimiento**, contra la regla de ubicación del vault ("por tema, no por módulo"). Las tres áreas tampoco crecen al mismo ritmo: IDOR y XXE tienen superficie moderna propia (aislamiento multi-tenant, URLs pre-firmadas, SAML, XInclude) que seguirá añadiendo notas; Verb Tampering está prácticamente cerrado.

## Decisión

Partir la carpeta en **tres sub-carpetas con un `.base` Level 2 cada una**, manteniendo los nombres de fichero actuales:

```
11 - Web Attacks/
├── Web Attacks.base            ← Level 2, solo la nota de entrada
├── 00 - Introducción a los Web Attacks.md
├── Verb Tampering/   Verb Tampering.base   + notas 01–05
├── IDOR/             IDOR.base             + notas 06–13
└── XXE/              XXE.base              + notas 14–20
```

- El `Area` de las 20 notas migra a su sub-`.base` correspondiente, siempre **con alias**.
- Los **nombres de fichero no cambian** (siguen `00`–`20`), así que ningún wikilink del vault se rompe: Obsidian resuelve por nombre base, no por ruta.
- `00 - Introducción` se queda en la raíz de la carpeta, apuntando a `Web Attacks.base`, y se reescribe como **puerta de entrada real al tema** —qué une a las tres clases y cuándo buscar cada una— en vez de "este módulo agrupa tres ataques".
- La cadena Zettelkasten `00 → 20` **se mantiene intacta** y atraviesa las tres sub-carpetas.

## Alternativas descartadas

- **Renumerar las notas por sub-tema** (`IDOR/00`, `IDOR/01`…). Más limpio sobre el papel, pero obligaba a reescribir wikilinks en decenas de ficheros y a crear colisiones de nombre base con otras áreas (`00 - Introducción…` ya existe varias veces). El coste no compensaba: la numeración 00–20 sigue leyéndose bien dentro de cada carpeta.
- **Tres carpetas hermanas de primer nivel** (`11 - Verb Tampering/`, `12 - IDOR/`, `13 - XXE/`). Habría forzado renumerar toda la secuencia de `Hacking web/` (ya ocupada hasta el 40) y actualizar las fórmulas de familia de `Web Pentesting.base`. Desproporcionado.
- **Dejarlo como estaba y partir solo el `.base` en tres vistas filtradas por tag.** Resolvía la navegación pero no la ubicación: las notas seguirían agrupadas por módulo de curso, y las vistas dependerían de un tag por sub-tema que no existía.
- **Disolver la carpeta** y mover IDOR a un área de lógica de negocio y XXE a una de inyección server-side. Técnicamente defendible, pero rompía la cadena Zettelkasten en tres y dejaba el tema sin punto de entrada único.

## Consecuencias

- `Web Pentesting.base` (Level 1) **no necesita cambios**: descubre todo `.base` bajo `Red Team/Hacking web` automáticamente, y su fórmula `familia` usa `containsAny("Hacking web/11 - ")`, que sigue casando con las sub-rutas. Los tres sub-temas aparecen como hermanos en la vista por familia, igual que `XSS` y `XSS Avanzado`.
- `Web Attacks.base` queda con **una sola nota** (la introducción). Es deliberado: es el punto de entrada del tema, y el `00` enlaza a los tres sub-`.base`.
- Hay que actualizar la tabla del módulo en `.claude/skills/htb-extraction-workflow/references/mapeo-paths.md`.
- Verificado antes de mover: **cero colisiones de nombre base** en el vault para los 21 ficheros, así que la resolución de wikilinks por proximidad no cambia para ningún enlace existente.
