---
name: pkm-bases
description: Use when creating or editing a .base MOC in this PKM, validating Bases behaviour with the Obsidian CLI, or renaming/moving folders of the vault. Covers the 3-level MOC hierarchy, canonical templates, verified gotchas and the folder-rename recipe.
---

# MOCs `.base` y renombrado de carpetas

## Vista `.base` (MOCs de Obsidian) — jerarquía de 3 niveles

Las MOC del vault usan el formato nativo de Obsidian Bases (`.base`) y se organizan en **tres niveles** (ver ADR 009). Solo el Level 2 recibe el `Area` de las notas; los Level 0/1 indexan **otros `.base`**, nunca notas.

| Nivel | Ubicación | Indexa | Ejemplo |
| - | - | - | - |
| **Level 0** — panel de área raíz | raíz de un área de la raíz del vault | los Level 1 de esa área + vistas transversales | `Red Team/Red-Team.base` |
| **Level 1** — índice de tema grande | raíz de una carpeta temática mayor | los Level 2 hijos | `Hacking web/Web Pentesting.base` |
| **Level 2** — índice de sub-tema | sub-carpeta del sub-tema | las notas atómicas, vía `Area` | `04 - XSS/XSS.base` |

Level 0 existentes: `Red-Team.base`, `Blue-Team.base`, `Redes.base`, `Ingenieria.base`, `02 - Recursos/🛠️ Tools/Tools.base`.

### Level 2 — plantilla canónica

Filtro `Area == link("<este .base>.base", "<alias>")`: desacopla el listado de la ubicación física de la nota, robusto ante reorganizaciones. **Tres columnas fijas** — nombre, tags y fecha (la fecha convierte el índice en panel de mantenimiento):

```yaml
views:
  - type: table
    name: Notas
    filters:
      Area == link("XSS.base", "XSS")
    order:
      - file.name
      - file.tags
      - Fecha de actualización
    sort:
      - property: file.name
        direction: ASC
    columnSize:
      file.name: 380
      file.tags: 300
      note.Fecha de actualización: 150
```

Vistas extra por tag o sub-carpeta solo si aportan (`Reconocimiento Web.base` filtra por `Recon`/`Fuzzing`; `Common Applications.base` agrupa por aplicación).

> [!info]+ Excepción: índice por carpeta en vez de por `Area` (2026-12-26)
> Cuando las notas de la carpeta **no pueden llevar un `Area` real**, el Level 2 filtra por `file.folder.startsWith(...)` o `file.inFolder(...)` en lugar de `Area == link(...)`. Solo dos casos y no se amplía sin motivo:
> - **`02 - Recursos/Templates/Plantillas.base`** — una plantilla lleva `Area: ""` como hueco a rellenar; con un `Area` real se colaría en el índice del sub-tema que copie.
> - **`02 - Recursos/Lenguajes/Lenguajes.base`** — material suelto sin frontmatter, repartido en `Bash/` y `Python/`; agrupa por una fórmula de lenguaje derivada de la carpeta.
>
> Coste conocido: el índice vuelve a depender de la ubicación física, así que **un movimiento de carpeta rompe el filtro** (es justo lo que `Area == link()` evita). Si la carpeta se reorganiza, hay que reescribir el literal.

### Level 1 — plantilla canónica

```yaml
formulas:
  sub-tema: 'file.name.replace(".base", "")'   # el nombre sin la extensión
properties:
  formula.sub-tema:
    displayName: Sub-tema
views:
  - type: table
    name: Sub-temas
    filters:
      and:
        - file.ext == "base"
        - file.folder.startsWith("Red Team/Hacking web")
        - file.name != "Web Pentesting.base"   # ⚠️ CON extensión, ver gotcha
    sort:
      - property: file.folder
        direction: ASC
```

Cuando un tema supera ~15 sub-temas, añadir una vista con `groupBy` sobre una **fórmula de familia** derivada de la carpeta, en lugar de reorganizar carpetas (`Web Pentesting.base` agrupa 39 sub-temas en 9 familias; `Pentesting.base` por fase del pentest). La certificación (CWES/CWEE/CPTS/COAE) se representa **solo así, como vista** — nunca como propiedad ni tag de la nota (ADR 009).

### Gotchas verificados contra Obsidian (2026-07-29)

- **`file.name` de un `.base` incluye la extensión.** `file.name != "Web Pentesting"` **no excluye nada** — hay que escribir `!= "Web Pentesting.base"`. Los 8 Level 1 se autolistaban por esto.
- **`base:query` del CLI no indexa ficheros `.base`**, solo `.md`: cualquier vista Level 0/1 devuelve `[]` por CLI aunque funcione en la app. **Validar Level 0/1 con `dev:screenshot`**, Level 2 con `base:query`. ⚠️ **Verificado 2026-12-03: `base:query` ya no existe en el CLI actual** (sale exit `127` incluso sobre `XSS.base`/`Notas`). Validación de un Level 2 sin él: `dev:errors` (limpio ⇒ fórmulas y `.base` parsean) + comprobar el `Area` de las notas con `Grep` (es la invariante real del filtro `Area == link(...)`). Y: los subcomandos del CLI dependen del PATH del perfil — una llamada `Bash` en sub-shell paralela puede dar `127`; invocar el binario por **ruta completa** (`C:\Users\z3r0\AppData\Local\Programs\Obsidian\obsidian`) lo evita.
- **Tras editar ficheros fuera de Obsidian hay que ejecutar `obsidian command id="app:reload"`** (+ ~20 s) antes de validar: el caché de metadatos devuelve conteos obsoletos.
- **Abrir un `.base` en la app puede reescribirlo** (normaliza `columnSize`, reordena `groupBy`). No editarlo por fuera mientras está abierto.
- En fórmulas, la propiedad de la nota es `note["Fecha de actualización"]` (**no** `this[...]`). Antigüedad: `(now() - note["Fecha de actualización"]).days.round(0)`; guardar con `if(file.hasProperty(...), ..., "")`.
- En `columnSize`, una propiedad de nota se referencia como `note.Fecha de actualización`; en `order`, como `Fecha de actualización` a secas.
- `contains()` / `containsAny()` son **case-insensitive**.
- Para listar `.base` a una profundidad exacta (Level 0 → Level 1 sin lista hardcoded): `'/^Red Team\/[^\/]+$/.matches(file.folder)'`.

### Reglas operativas

- Cuando una nota nueva entra en un sub-tema, su `Area` apunta al **Level 2** del sub-tema. Si el Level 2 no existe todavía, **crearlo primero** (en Fase 0 del módulo HTB que se vaya a extraer, o como acción previa a la nota suelta).
- **No crear `.base` Level 2 prematuros** (vacíos, sin notas inminentes). Crearlos justo antes de necesitarlos. *(Deuda actual: 6 Level 2 huérfanos en `Evasión de defensas/03..08`.)*
- Un sub-tema que crece se parte en **Level 2 hermanos**, no en un Level 1 intermedio — patrón `XSS.base` + `XSS Avanzado.base`, `SQL Injection.base` + `SQLi Blind.base` + `SQLi Avanzado.base`.
- Si las sub-divisiones son muchas y pequeñas (1-2 notas), **no crear un Level 2 por cada una**: una sola vista con `groupBy: file.folder` (patrón `Common Applications.base`, 36 notas en 13 aplicaciones).
- Al añadir un área nueva bajo `Red Team/` (o Blue Team, Redes, Ingeniería) **no hay que tocar el Level 0**: el filtro por regex de profundidad la recoge sola.
- Las **herramientas** siempre a `02 - Recursos/🛠️ Tools/` con su Level 2 propio, indexadas por `Tools.base`, y **organizadas en subcarpetas por función** (`01 - Recon y escaneo` … `10 - Seguridad de IA`, ADR 026). La ruta real es `🛠️ Tools/<NN - categoría>/<Herramienta>/`.

## Cómo renombrar carpetas del vault (ADR 017)

Un renombrado de carpeta toca cuatro capas y **solo una se arregla sola**. Receta verificada el 2026-08-01 sobre ~1.050 ficheros:

1. **Renombrar con la API de Obsidian, no con `mv`/`git mv`**: `app.fileManager.renameFile(carpeta, rutaNueva)` vía `obsidian eval`. Es lo que hace la app desde el explorador — mantiene coherente el `metadataCache`, reescribe `workspace.json` y notifica a los plugins (`obsidian-icon-folder` y `file-explorer-plus` reasignaron sus rutas solos). Con `mv` te quedas con la caché y los plugins apuntando a rutas muertas.
2. **Obsidian NO actualiza los literales de texto**: los filtros de los `.base` (`startsWith`, `inFolder`, `containsAny`, regex de profundidad) y el código `dataviewjs` de la Home (`AREAS`, `RAICES`) son cadenas, no enlaces. Se reescriben a mano — es la parte que de verdad rompe.
3. **Los plugins que guardan estado en memoria pisan lo que edites en disco.** `file-explorer-plus` reescribió su `data.json` y revirtió el cambio; hay que ir por su API (`plugin.settings` + `plugin.saveSettings()`), igual que con `appearance.json`.
4. ⚠️ **`obsidian eval` ejecuta el código DOS VECES por invocación** (verificado en ADR 064, renumerado del área AD). Una regla numérica del tipo `n → n+2` se aplica **dos veces** y desplaza de más, dejando números duplicados dentro de una misma carpeta. Usar siempre un **mapa explícito nombre-origen → nombre-destino**, que al repetirse no encuentra el origen y es inofensivo. Y la llamada puede **cortarse a la mitad sin devolver error** (en ADR 064 hizo 70 de 78 renombrados y no imprimió nada): **verificar el estado en disco**, nunca fiarse del valor de retorno ni del silencio.
5. **Después**: tirar la caché de Dataview (arriba) y verificar. Lo mínimo: recuento de ficheros por carpeta contra la línea base tomada *antes*, `getFirstLinkpathDest` sobre todos los wikilinks y sobre `Nota previa`/`Nota siguiente`/`Area`, y **comparación de hash contra `HEAD`** (`git ls-tree -r HEAD` + `git hash-object`) para probar que nada se ha perdido ni alterado por el camino.

**Sustituir rutas con emoji: construir el patrón por punto de código**, no pegando el emoji en el script (`[string]::new([char[]]@(0xD83D,0xDD34,0x2694,0xFE0F))`). Y **anclar las sustituciones de numeración al título completo** de la carpeta (`005 - Ataques a contraseñas`, no `005 - `): hay carpetas homónimas en número entre áreas distintas.
