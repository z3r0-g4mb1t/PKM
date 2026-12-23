---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-22
Estado: Aceptada
---

## Contexto

Auditando los tags tras ampliar SSRF se detectó que `12 - SSRF/00` llevaba el tag `Introduccion` pelado conviviendo con `Tipo/Introduccion` en el resto del vault. El escaneo completo reveló que no era un caso aislado:

| Tag | Forma pelada | Forma `Tipo/` |
| - | - | - |
| `Introduccion` | **59 notas** | 265 |
| `Deteccion` | 1 nota | 113 |
| `Defensa` | 0 | 66 |
| `Arsenal` | 0 | 109 |

Y el dato que cambió el enfoque del arreglo: <mark style="background: #FF5582A6;">**46 de esas 59 notas llevaban los dos tags a la vez**</mark>, lo que viola directamente la regla de `CLAUDE.md` de «no padre e hijo a la vez». No eran variantes sueltas por escribir: eran duplicados.

El origen es histórico — `Introduccion` existía como tag temático antes de que se formalizara el eje `Tipo/…` (ADR 009), y al añadir el nuevo nadie quitó el viejo.

## Decisión

Normalizar las 60 notas afectadas a la forma jerárquica `Tipo/<X>`, que es la que gana según `CLAUDE.md`, con dos operaciones según el caso:

- **46 notas** que ya tenían `Tipo/<X>`: se **borra** la línea pelada (renombrarla habría creado un tag duplicado).
- **14 notas** que solo tenían la pelada (13 `Introduccion` + 1 `Deteccion`): se **renombra** a `Tipo/<X>`, insertándola al final del bloque `tags:` para respetar la posición que marca la plantilla.

Ejecutado con un script en dos fases (dry-run y aplicación) que opera solo sobre el frontmatter, excluye `.git/`, `TFG/` y `.claude/`, y aborta por fichero si el bloque `tags:` no casa. Resultado: 46 borrados, 14 renombrados, **0 errores**.

## Alternativas descartadas

- **Dejarlo como estaba** — es la opción por defecto y era defendible mientras pareciera un caso suelto. Con 46 duplicados deja de serlo: son notas que el propio `CLAUDE.md` declara mal formadas.
- **Normalizar al revés**, de `Tipo/Introduccion` a `Introduccion` — habría que tocar 265 notas en vez de 60, rompería los filtros `file.hasTag("Tipo/…")` de `Red-Team.base` y `Wi-Fi Pentesting.base`, y el `dataviewjs` de la Home que descubre los ejes transversales por el prefijo `Tipo/`. Y contradice la regla de que gana la jerárquica.
- **Normalizar solo `Introduccion`** y dejar el único `Deteccion` pelado — medio trabajo por un fichero. El script cubre las cuatro de la familia de una pasada.
- **Hacerlo con `Grep`/`Edit` nota a nota** — 60 notas con tildes y emoji en las rutas; el script con `File::Find` y capas `:encoding(UTF-8)` es más seguro y auditable con dry-run.

## Consecuencias

- <mark style="background: #FFB86CA6;">**Las vistas transversales ganan 13 notas**</mark> que antes no aparecían: ninguna vista filtraba por la forma pelada, así que esas notas estaban invisibles en «Puertas de entrada» de `Red-Team.base` y en las tarjetas de ejes de la Home. La normalización no rompe nada, suma.
- Áreas tocadas: `Red Team/` (41), `Red Team/Pentesting/` incluido, `02 - Recursos/🛠️ Tools/` (4), `Ingenieria/` (3), **`Blue Team/` (4)** — se entra en Blue Team porque la taxonomía de tags es transversal al vault y arreglarla a medias dejaría la inconsistencia viva.
- Verificado tras aplicar: **0 tags pelados, 0 duplicados**, `dev:errors` limpio, 2.046 notas escaneadas sin frontmatter roto ni mojibake introducido.
- No hace falta tocar `CLAUDE.md`: la regla que esto aplica ya está escrita («gana la variante jerárquica», «no padre e hijo a la vez»). Lo que faltaba era el cumplimiento.
