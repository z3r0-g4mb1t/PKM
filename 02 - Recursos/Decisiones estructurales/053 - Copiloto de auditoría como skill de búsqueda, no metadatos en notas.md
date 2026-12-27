---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-19
Estado: Aceptada
---

## Contexto
El PKM pasó de ~2.000 notas bien redactadas, clasificadas y enlazadas, pero el valor real —usarlas durante un pentest o bug bounty— se quedaba corto. El vault está indexado por **tema** (XSS, SQLi, ADCS…); en una auditoría se piensa por **situación** («tengo un parámetro reflejado», «acabé el recon, ¿ahora qué?»). Dos atascos recurrentes de Samuel: «¿qué pruebo en este campo?» y «terminé el recon, ¿y ahora?». El buscador de la Home, además, solo casaba la frase literal (0/15 en consultas reales; ver su arreglo a BM25 por tokens, misma sesión).

## Decisión
Construir el copiloto operativo como **skill de Claude Code** (`pkm-copilot`) que recupera sobre el **contenido ya escrito** y sintetiza «qué probar → comando → qué obtienes → encadena a → nota citada». La recuperación se apoya en `Grep` sobre el campo `Descripción` (índice semántico de ≤180 car. que cada nota ya tiene) + enumeración del sub-tema + lectura de las notas candidatas; sin dependencias nuevas y sin exigir Obsidian abierto. Se usa desde Claude Code en Windows, el flujo donde Samuel ya trabaja (WSL + Burp). Verificado: «upload que valida por blacklist» devuelve las notas 03/04/05 de File Upload por descripción.

## Alternativas descartadas
- **Metadatos `Requiere`/`Obtiene` en el frontmatter de las 579 notas web** (precondición/postcondición con vocabulario controlado) — más preciso y encadenable, pero obliga a tocar 579 notas y a diseñar un vocabulario antes de saber si aporta sobre la skill sola. Queda como **piloto posterior** en un sub-área pequeña (File Upload, 16 notas), solo si la skill se queda corta.
- **Vista/panel dentro de Obsidian** — no sale nada a la nube, pero sin el razonamiento de Claude es un buscador más, y cuesta un plugin. El contexto permite nube como copiloto puntual (no se delega el pentest entero).
- **Búsqueda semántica local** (embeddings, p. ej. qmd) — potente, pero su modelo por defecto va optimizado a inglés y el soporte en Windows no está claro; sobra para la v1.

## Consecuencias
- Valor inmediato con **cero cambios en notas**: la skill aprovecha que las descripciones y el cuerpo ya están bien escritos.
- El eje 4 (descripción obligatoria por nota) se revela como la pieza que hace posible la recuperación — refuerza esa regla.
- Cierra el bucle de calidad: cuando una técnica aplica y **no hay nota**, la skill lo marca como «candidato a nota» en vez de improvisar → alimenta `htb-extraction-workflow` / `pkm-research`.
- `CLAUDE.md` gana una fila en «Dónde está el detalle»; la skill `pkm-home` apunta aquí para la pregunta «¿qué pruebo?».
- Si el piloto de metadatos se ejecuta más adelante, será decisión propia con su ADR y tocará `CLAUDE.md` + `pkm-note-format`.

> [!important]+ Matiz medido después (2026-12-24)
> La premisa «`Descripción` es un índice semántico ya mantenido» era optimista: al auditar el vault aparecieron **65 descripciones cortadas a media frase**, **50 por encima de los 182 caracteres** y un patrón frecuente de descripción que es *la primera frase del cuerpo* en vez de *qué resuelve la nota*. Se arreglaron las 111 en el trabajo del ADR `063`, que además concluye que el cuello de botella de la v1 no era el índice sino la **falta de interpretación de la evidencia**. La decisión de fondo de este ADR —skill de búsqueda, no metadatos— se mantiene; el piloto `Requiere`/`Obtiene` queda descartado también por ese motivo. Ver `063 - Copiloto v2 - interpretación de evidencia y procedimiento de operación`.
