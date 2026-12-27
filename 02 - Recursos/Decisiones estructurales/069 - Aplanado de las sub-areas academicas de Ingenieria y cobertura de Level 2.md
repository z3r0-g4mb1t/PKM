---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

Cuatro sub-áreas de `Ingenieria/` estaban organizadas **por módulo de curso**, contra la regla 1 de «Dónde ubicar contenido» («por tema, no por módulo»), y con nombres de carpeta con emoji, contra la ADR 017:

```
Ingenieria/🏗️💽 Gestión de Datos/1️⃣ Tema 1/🔬💾 Introducción a la Gestión de Datos.md
```

17 carpetas `N️⃣ Tema N`, **una sola nota en cada una**, con huecos en la numeración (Tema 2, 4, 6 / Tema 1, 2, 3, 4, 5, 7, 8 / …). Ninguna de las cuatro áreas tenía `.base` en todo su árbol, y como `Ingenieria.base` indexa **`.base`**, no notas, sus 17 notas no aparecían en ninguna vista: solo en la vista «Deuda · sin frontmatter», es decir, listadas como problema en vez de como contenido. La ADR 063 ya lo había flaggeado sin resolverlo.

Comprobado antes de tocar: **0 enlaces entrantes** a las 17 notas, y un único literal de ruta con emoji en todo el vault (`Full-Stack.base`).

## Decisión

1. **Aplanar**: las 17 notas suben a la carpeta de su área y las 17 carpetas `Tema N` se eliminan. El nombre del fichero ya lleva el tema.
2. **Renombrar las 5 carpetas con emoji** de `Ingenieria/` (ADR 017): `♾️ Full-Stack`, `🏗️💽 Gestión de Datos`, `📊 Transformación Digital`, `🔌⚙️ IoT` y `Bases de Datos/SQL/🐬 MySQL`.
3. **Crear los 4 `.base` Level 2 que faltaban** y poner `Area` a las 17 notas, que ya tenían el resto del frontmatter correcto.
4. **Índice por carpeta como excepción acotada**: `Templates/Plantillas.base` y `Lenguajes/Lenguajes.base` filtran por `file.folder` en lugar de `Area == link(...)`, porque sus notas no pueden llevar un `Area` real (una plantilla lo tiene como hueco a rellenar; el material de `Lenguajes/` no tiene frontmatter).

Todo el movimiento vía `app.fileManager.renameFile` con Obsidian abierto, según la receta de la ADR 017; recuento de ficheros por carpeta contrastado antes y después (122 notas, mismos totales por área).

## Alternativas descartadas

| Alternativa | Por qué no |
| - | - |
| Renombrar las `Tema N` a `NN - <tema real>` | Conserva el problema de fondo: una carpeta por nota no aporta navegación, solo un clic más. Fue la propuesta inicial y el usuario eligió aplanar |
| Crear también `.base` para `Blue Team/03 - IDS e IPS` y `06 - Asegurar Windows` | Son una nota de **0 bytes** y un volcado de enlaces de 300 bytes. Sería un `.base` prematuro, que la skill `pkm-bases` prohíbe expresamente |
| Mover las carpetas con `mv` en vez de la API de Obsidian | Deja el `metadataCache` y el estado de los plugins apuntando a rutas muertas (ADR 017) |

## Consecuencias

- `Ingenieria/` pasa de 10 sub-áreas (4 invisibles) a 10 sub-áreas todas indexadas; el denominador de sub-temas del vault sube a 274.
- `Full-Stack.base` necesitó reescribir su literal `startsWith("Ingenieria/♾️ Full-Stack")`. Era el único; la Home no referenciaba ninguna de esas rutas.
- La excepción «índice por carpeta» reintroduce el acoplamiento a la ubicación física que `Area == link()` evita: **si esas dos carpetas se mueven, hay que reescribir el filtro**. Queda documentado en la skill `pkm-bases`.
- Quedan con emoji los **nombres de nota** (`🔬💾 Introducción a la Gestión de Datos.md`) en Ingeniería y Blue Team. La ADR 017 habla de carpetas; renombrar notas es decisión aparte y no se ha tocado.
