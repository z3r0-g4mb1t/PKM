---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

`CLAUDE.md` manda desde hace tiempo: «gana la variante jerárquica; **no padre e hijo a la vez**». Nada lo medía, así que la regla llevaba meses incumplida a gran escala. Medición del 2026-12-26 contra el índice de etiquetas de Obsidian (no contra un parser propio, ver «Consecuencias»):

- **469 notas** con tag paraguas **y** tag hijo en el mismo frontmatter: `IA` 240, `Go` 94, `Ingles` 76, `SIE` 29, `Pentesting` 28, `Malware` 2. Solo el caso de `IA` estaba anotado como deuda.
- **6 duplicados semánticos** que partían un mismo tema en dos: `SSTI`/`Server-Side/SSTI`, `Brute-Force`/`Brute-Forcing`, `Reverse-Engineering`/`Reversing`, `Command-and-Control`/`C2`, `Proxy`/`Proxies`, `Path-Traversal`/`File-Inclusion`.
- **2 padres sueltos** escritos a mano teniendo familia jerárquica: `Server-Side` (2 notas) y `Seguridad` (1).
- **4 etiquetas con tilde o ñ** —`Seguridad/Contraseñas` (45), `Análisis/Datos` (6), `Visualización/Datos` (2), `Patrones-Diseño` (1)— cuando el resto del vault va sin acentos (`Explotacion`, `Criptografia`, `Deserializacion`, `Gestion-de-Datos`).
- Una nota con las etiquetas escritas como `"#Ingenieria"` / `"#Datos"`, y un `#12→37` creado sin querer por prosa sin escapar en la ADR 027.

## Decisión

1. **Retirar el paraguas allí donde convive un hijo** (`IA` + `IA/LLM` → solo `IA/LLM`). Un paraguas sin hijos en esa nota **se mantiene**: no es un conflicto.
2. **Fusionar los 6 duplicados** hacia la variante mayoritaria, y `Web-Attacks` (1) hacia `Web/Red-Team`.
3. **Normalizar acentos**, resolviendo hacia el término inglés de industria cuando existe, que es lo que ya pide `CLAUDE.md` para la terminología: `Seguridad/Contraseñas` → `Seguridad/Passwords`, `Patrones-Diseño` → `Design-Patterns`, `Análisis/Datos` → `Analisis/Datos`, `Visualización/Datos` → `Visualizacion/Datos`.
4. **Vigilarlo en vivo**: la Home gana un panel «Higiene de etiquetas» (padre+hijo, formato no canónico, uso único) para que no vuelva a acumularse en silencio.

Total: **525 notas** tocadas — 470 retiradas de paraguas, 62 renombrados, 1 duplicado interno.

## Alternativas descartadas

| Alternativa | Por qué no |
| - | - |
| Retirar el paraguas **siempre**, haya hijo o no | Dejaría sin tema a las notas que solo llevan el paraguas (33 con `Pentesting` suelto, 8 con `C2`), y rompería `Proyectos ofensivos.base`, que filtra `file.hasTag("Go")` / `("Python")` |
| Quedarse en `Seguridad/Contrasenas` (sin tilde, en español) | El vault ya usa masivamente el término inglés de industria (`Brute-Forcing`, `File-Upload`, `Race-Condition`, `Supply-Chain`, `Hashing`); `Passwords` cumple a la vez la regla de acentos y la de idioma |
| Mover los nombres de autor de los libros de `tags` a una propiedad `Autores` | **No existía el problema**: las fichas de Biblioteca ya tienen `Autores` como propiedad. Los 35 «tags de autor» del informe de auditoría fueron un fallo del parser, que leía las líneas de `Autores:` como si colgaran de `tags:`. Obsidian reporta 0 etiquetas con espacios |

## Consecuencias

- Verificado tras la migración contra el índice de Obsidian: **0 notas padre+hijo**, **0 etiquetas con tilde**, **0 duplicados**, 302 → 295 etiquetas distintas, `dev:errors` limpio.
- Riesgo comprobado antes de ejecutar: el único `.base` que filtra por un paraguas afectado es `Proyectos ofensivos.base` (`Go`/`Python`), pero sus 31 notas llevan el tag **suelto**, sin hijo, así que no entraron en la migración. El panel de proyectos de la Home, que deduce el lenguaje de los tags, tampoco se vio afectado.
- **Lección de método**: un parser propio de frontmatter no basta para auditar etiquetas. `tags:` seguido de guiones y luego `Autores:` seguido de guiones se confunden trivialmente, y `file.tags` de Dataview expande además los segmentos padre (`#IA/LLM` devuelve también `#IA`, lo que infló el panel a 1.838 falsos positivos hasta cambiarlo por `file.etags`). La fuente de verdad es `app.metadataCache.getTags()` y `file.etags`.
