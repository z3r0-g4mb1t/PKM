---
name: pkm-home
description: Use when editing the vault dashboard (🏡 Home.md), the study tracker (📋 Temario.md - study plan, certification progress, ejes), the home-dashboard.css snippet, or any note mixing dataviewjs, raw HTML and custom CSS.
---

# Home, Temario y plan de estudio

## Home — el dashboard de entrada (ADR 013)

`🏡 Home.md` (raíz) es la nota que el plugin **Homepage** abre al arrancar Obsidian (`openOnStartup`, `pin`, *Replace all open notes*). No es conocimiento ni un índice: es el **tercer tipo de nota** del vault —la **nota-panel**—, que presenta *estado* en vez de enseñar o indexar. Reglas propias: **sin cadena Zettelkasten, sin `Area`, sin tags de contenido**, como las ADR y las fichas de la Biblioteca.

**Dónde vive cada cosa:**

| Archivo | Contenido |
| - | - |
| `🏡 Home.md` | **3** bloques `dataviewjs` — ① hero + áreas + certis + qué toca + plan de estudio · ② buscador + ejes + actividad y mantenimiento · ③ proyectos ofensivos — y HTML estático para «Accesos rápidos» y el pie |
| `📋 Temario.md` | **Fuente única del progreso**: los módulos de cada certificación y los bloques de estudio, como casillas |
| `.obsidian/snippets/home-dashboard.css` | Todo el estilo, *scoped* bajo `.home` (llega por `cssclasses: [home]`). Ninguna regla escapa a otras notas |
| `.obsidian/appearance.json` | Solo `enabledCssSnippets: ["home-dashboard"]` |

**Qué muestra**, de arriba abajo: hero · 6 tarjetas de área que enlazan a los `.base` Level 0 con su recuento real · 4 **anillos de certificación calculados desde el temario** · **qué toca ahora** (los módulos sin marcar, en orden) · **buscador** por tokens sobre nombre, `Descripción` y etiquetas · **los 3 ejes del vault** (cada uno declara su criterio y reparte el total por área) · lo último tocado · radar de deuda · **cadenas Zettelkasten rotas**.

> [!info]+ El buscador «Ir a una nota» busca por tokens, no por frase
> Parte la consulta en términos, los normaliza (minúsculas, sin acentos, sin plural, sin stopwords) y puntúa cada nota con **BM25** sobre tres campos: nombre (peso 3), `Descripción` y etiquetas (peso 1). El `IDF` hace que un término raro («kerberoasting») mande sobre uno común («web»). Así una consulta en lenguaje natural —«kerberoasting con rubeus sin levantar alertas»— encuentra la nota; el buscador viejo hacía `incluye(frase entera)` y devolvía cero. **No lee el cuerpo de las notas a propósito**: es «ir a una nota» y responde al instante en cada recarga. La búsqueda sobre el contenido (la pregunta «¿qué pruebo aquí?») vive en otra capa —un copiloto de auditoría sobre Claude—, no en la Home.
>
> La tarjeta **Arsenal** cuenta carpetas de herramienta de 2.º nivel (`Tools/NN - función/Herramienta/`, ADR 026), con clave `función/herramienta` para no fundir dos homónimas (evilginx está en Web y en Wi-Fi). Contar el 1.er nivel daría las 11 funciones, no las herramientas.

### El temario manda sobre el progreso

`📋 Temario.md` es la fuente única. **La Home no tiene ninguna lista de certificaciones**: las descubre leyendo el temario, así que añadir una certi nueva (OSEP, PNPT, lo que sea) **no requiere tocar la Home**. Verificado el 2026-07-31 añadiendo una OSCP de prueba: apareció su anillo, con color asignado solo y sus pendientes recogidos, sin editar una línea de la Home.

**Contrato del temario** — es la parte que hay que respetar:

| Escribes en el temario | Qué hace la Home |
| - | - |
| `## SIGLA · Nombre completo` | Crea un **anillo** para esa certificación. El `·` es lo que la distingue de una sección auxiliar |
| Párrafo bajo el encabezado | Es el texto que sale bajo la sigla (recortado a 2 líneas) |
| `- [ ]` / `- [x]` | Pendiente / hecho |
| `- ~~Módulo~~ — motivo` (**sin casilla**) | **Saltado**: fuera del numerador *y* del denominador |
| `## Sección sin punto medio` | **No** genera anillo. Su primer pendiente va a «Qué toca ahora» |
| `## Plan de estudio` | **Encabezado reservado**: la planificación con fechas. Se parsea aparte y **no** alimenta «Qué toca ahora» |
| `## Ejes` | **Encabezado reservado**: las fichas de los ejes `Tipo/`. Tampoco alimenta «Qué toca ahora» |

### La sección `## Ejes`

Pone nombre, color y criterio a los ejes transversales que la Home muestra bajo «Los ejes del vault». Una línea por eje:

```markdown
- Tipo/Arsenal · Arsenal · green · El set de herramientas actual de cada tema, con el comando de ejemplo…
```

- **El color es opcional** (`red`, `blue`, `teal`, `amber`, `violet`, `green`); si se omite, la Home asigna uno libre. Se detecta comparando el tercer trozo contra esa lista, así que un criterio que empiece por otra palabra se interpreta bien.
- El criterio **puede llevar `·`**: solo se parten los dos o tres primeros separadores.
- **Esta sección no da de alta nada.** Un `Tipo/` que exista en el vault aparece en la Home aunque no esté aquí — con su nombre crudo y un aviso en lugar del criterio. La sección sirve para vestirlo.

**Los ejes se descubren del índice de etiquetas** (`app.metadataCache.getTags()` filtrando `Tipo/`), no de una lista. Verificado el 2026-07-31 creando un `Tipo/Laboratorio`: apareció como quinto eje con el título, color y criterio declarados en el temario, sin tocar una línea de la Home; al borrar la nota, desapareció.

### La sección `## Plan de estudio`

Alimenta el panel de planificación de la Home. Una tarea por línea, editable desde el modal del plugin **Tasks**:

```markdown
- [/] Tarea [[bloque del PKM]] 🛫 2026-08-01 📅 2026-08-20 ⏫ [esfuerzo:: 8h] [depende:: otra tarea] [nota:: por qué está parada]
```

- **Estado** (nativo de Tasks, ya configurado): `[ ]` pendiente · `[/]` en progreso · `[x]` hecha · `[-]` cancelada.
- **Fechas**: `🛫` inicio · `📅` límite. **Prioridad**: `⏫` alta · `🔼` media · `🔽` baja.
- **Campos inline de Dataview** para lo que Tasks no cubre: `esfuerzo`, `hecho` (porcentaje completado de una tarea a medias, `[hecho:: 40%]`), `depende`, `nota`. Todos opcionales.
- El `[[wikilink]]` apunta al bloque del PKM que prepara esa tarea; la Home lo convierte en enlace.

**Lo que calcula la Home** (nada de esto se escribe):

- **Plazo consumido** — 0 % el día de inicio, 100 % el del límite. Es la barra de cada fila.
- **Diagnóstico**, por orden de gravedad: `vencida` (pasó el límite) · `sin arrancar` (pasó el inicio y sigue pendiente) · `en riesgo` (≥60 % del plazo gastado sin empezar; **o**, si la tarea lleva `hecho`, a partir del 50 % del plazo el avance va 25 puntos o más por detrás del plazo consumido — la fila dice el porqué: «Avance 20 % con el 70 % del plazo gastado») · `bloqueada` (tiene `depende`). Con `hecho` > 0 una tarea no sale `sin arrancar` aunque siga marcada `[ ]`. Los umbrales son las constantes `AVANCE_DESDE`/`AVANCE_HOLGURA` del bloque del plan; antes de la mitad no se evalúa porque el estudio no es lineal y daría falsas alarmas al principio de semana.
- **Orden**: primero lo que arde, luego por fecha límite. **`bloqueada` no adelanta puesto** — lo urgente no es la tarea que espera, sino la que la desbloquea.
- **Indicadores**: vencidas · en progreso · vencen en 7 días · bloqueadas · carga pendiente: suma de `esfuerzo × (1 − hecho)` de las tareas vivas, redondeada al final (sin `hecho`, una semana a medias contaría entera).

**La Home escribe en el temario** — es el único punto del vault donde el panel no solo lee:

- El **círculo de estado es clicable** y cicla pendiente → en progreso → hecha → pendiente, reescribiendo la línea. Al cerrar una tarea le añade `✅ YYYY-MM-DD`; al reabrirla se la quita.
- Se usa **`app.vault.process()`**, que lee y escribe de forma atómica: si el temario está abierto y editándose, no se pisan los cambios. La tarea se localiza por **número de línea** (guardado al parsear), no por texto, y antes de escribir se verifica que esa línea siga siendo una tarea — si se movió, no se toca nada.
- **Pintado optimista, obligatorio aquí.** Dataview reconstruye sus bloques en su propio ciclo (`refreshInterval`, **2500 ms**), así que esperar al re-render dejaba cada clic sin respuesta un par de segundos y parecía que la Home iba lenta. La fila se repinta en el acto (**~0,6 ms**), después se escribe y se dispara `app.workspace.trigger("dataview:refresh-views")`; si la escritura falla, la fila vuelve a su estado anterior. El plazo original viaja en `data-vivo` para poder restaurarlo al reabrir una tarea sin esperar al refresco.
- Las tareas **cerradas siguen listadas** (atenuadas, al final). Sin eso, un clic por error sería irreversible desde la Home, porque la fila desaparecería.
- El botón **«+ Nueva tarea»** inserta una plantilla al final de la sección, abre el temario **por el ancla `#Plan de estudio`** y deja el cursor con el placeholder `Tarea nueva` **ya seleccionado**, para escribir el título sin buscar nada. Se dejó así a propósito: un formulario completo en la Home sería más vistoso y bastante más frágil que editar en el editor. El posicionado del cursor reintenta hasta 12 veces cada 60 ms, porque `openLinkText` resuelve antes de que el editor esté montado.

**El `esfuerzo` sale de HTB, no de una estimación a ojo**: es la suma de `estimated_time_of_completion_in_minutes` de los módulos de esa semana, que se consulta en `GET /api/v2/modules` (devuelve los ~358 módulos con su duración oficial; requiere Chrome logueado en HTB Academy). **Sin coeficientes** (decisión del 2026-12-06): el ×⅔ «de segunda pasada» que había antes no tenía fuente, contradecía su propio texto (AD/IA más lentos) y redondeaba siempre hacia abajo. El HTB «día» son 8 h. `GET /api/v2/paths` da los `module_ids` de cada path y su total —sirve para cuadrar que la suma del plan es la del path—. **Módulo partido entre semanas**: se corta por los bloques de `/api/v3/modules/<id>/sections` y las horas van en proporción al nº de secciones (redondeo al entero; la última parte se lleva el resto, así que suman el total oficial). El desglose por módulo vive en la tabla `### Desglose por módulo` al final de `## Plan de estudio` del temario — `###` no corta la sección y las filas de tabla no se parsean como tareas.

- **El orden de los anillos** es el orden de los encabezados en el temario; **el color** es automático (las 4 siglas originales tienen tono fijo para que no cambien al añadir otra).
- **Los saltados van sin casilla a propósito.** Un checkbox solo alterna vacío ↔ marcado, así que un clic destruiría el estado «saltado» — pasó con `02 · Getting Started` el 2026-07-31.
- Lo que el plugin **Tasks** cuelgue al final (`✅ 2026-07-31`, prioridades, fechas) se limpia al leer; no hace falta borrarlo.

**Mantenimiento**: marcar la casilla. Nada más. No hay ningún porcentaje escrito a mano en el vault.

> [!warning]+ Doble anotación al cerrar un módulo
> Las **tablas de path** (`htb-extraction-workflow/references/mapeo-paths.md`) y el **temario** cuentan cosas distintas y hay que tocar las dos: las tablas guardan el **mapeo y el detalle** (módulo → carpeta, cuántas notas, qué se modernizó, erratas de HTB); el temario guarda solo el **estado** para la Home. Al completar un módulo: `Estado` en la tabla **y** casilla en el temario.

**Dependencia**: Dataview con **JavaScript habilitado** (`enableDataviewJs`, `enableInlineDataviewJs` en `.obsidian/plugins/dataview/data.json`). Es el único punto del vault que depende de ejecutar JS. Los tres bloques van con `try/catch` y fallback: si Dataview falla, la home degrada a hero estático en lugar de romperse.

> [!warning]+ Cada bloque es un ámbito aparte, y eso se paga
> Los bloques `dataviewjs` no comparten *scope*, así que `esc()` está **copiado tres veces** y cada bloque reimplementa sus utilidades. Es deuda aceptada a propósito (decisión del 2026-12-26): centralizarlas en `dv.view("scripts/…")` obligaría a meter una carpeta de JS dentro del vault y a excluirla de ~290 `.base` y del buscador, y la ganancia es solo de higiene. **Al tocar una utilidad duplicada, cambiarla en los tres sitios.**

**Doble tema**: los colores se declaran como variables en `.theme-light .home` (Soft Paper) y `.theme-dark .home` (AnuPpuccin / Catppuccin Mocha); el resto del CSS es agnóstico. Al tocar el snippet, **verificar siempre en los dos modos**.

### Gotchas verificados contra Obsidian 1.13.4 (2026-07-31)

Aplican a cualquier nota que mezcle HTML, Dataview y CSS propio — no solo a la Home:

- **Las queries inline de Dataview NO se procesan dentro de HTML crudo.** Un `` `= date(today)` `` o `` `$= dv.pages(...).length` `` dentro de un `<div>` se imprime literal. Fuera del HTML funcionan con normalidad. **Consecuencia**: si hace falta un dato dentro de una caja HTML, esa caja la tiene que generar `dataviewjs`.
- **`<a class="internal-link" href="ruta">` SÍ resuelve**, incluso generado por `innerHTML` desde `dataviewjs`, y **también a ficheros `.base`** (por nombre suelto o por ruta completa). Es la vía para enlazar desde HTML propio.
- **Live Preview recorta el ancho DOS veces**: el `.cm-sizer` y además `.cm-content`, que lleva el *readable line length* (~700 px). Liberar solo el primero deja la nota **a media anchura en edición y ancha en lectura**. Hay que soltar los dos.
- **Ocultar propiedades por nota necesita `!important`**: Obsidian marca el contenedor con `show-properties` y esa regla gana por especificidad a `.home .metadata-container`.
- **Los emoji no son fiables como iconos estilables**: un plugin del vault los reescribe a `<img class="emoji">` **sin retirar el glifo de texto**, así que el icono se pinta dos veces. Usar **SVG inline** (Lucide) en todo lo que el CSS deba teñir o dimensionar; se tiñen solos con `currentColor`.
- **NUNCA enlazar a una carpeta con `internal-link`.** Sale marcado `is-unresolved` y, lo grave: **al pulsarlo Obsidian crea una nota vacía con el nombre de la carpeta**. Así apareció `02 - Recursos/Decisiones estructurales.md` (0 bytes) el 2026-07-31, que además secuestra el wikilink `[[Decisiones estructurales]]` porque la nota gana a la carpeta. Es el mismo patrón de colisión que la ADR 009 arregló en `Protocolos de red`. **Enlazar siempre a un `.base` o a una nota real** — para eso existe `Decisiones estructurales.base`.
- **`dev:dom` del CLI devuelve vacío**; para inspeccionar el DOM usar `obsidian eval code="document.querySelectorAll(...)"`. Y al consultar, **filtrar por `getBoundingClientRect().width > 0`**: quedan restos de hojas cerradas en el DOM que falsean los conteos.
- **En el arranque, el índice de Dataview aún no está montado.** Un bloque `dataviewjs` que se ejecute entonces —y la Home lo hace, porque el plugin Homepage la abre al arrancar— puede leer datos vacíos y pintar ceros hasta el refresco siguiente. Se manifestó como anillos a `0/0` durante un instante en cada arranque. **Para localizar un fichero desde `dataviewjs`, usar `app.metadataCache.getFirstLinkpathDest(nombre, "")` y no `dv.page(...)`**, que depende del índice; y si el resultado sale vacío, reintentar un par de veces con una espera corta antes de darlo por bueno.
- **`app.vault.cachedRead(archivo)` es la vía para leer el markdown crudo** desde `dataviewjs` (es `async`, y los bloques `dataviewjs` admiten `await` en el nivel superior). Necesario cuando importa el texto literal: Dataview normaliza cosas por el camino (el `·` de los encabezados) y no indexa los ítems de lista que no son tareas.
- **Tras renombrar carpetas, el índice de Dataview queda obsoleto y hay que tirarlo a mano.** Los objetos `Link` que devuelve siguen llevando la **ruta vieja** en su campo `.path`, aunque el enlace del fichero sea correcto y `metadataCache` ya esté al día. En la Home eso hace que el panel de **cadenas rotas invente enlaces rotos que no existen**: reporta un `[[Nombre]]` sano como si apuntara a `🔵🛡️ Blue Team/…`, porque es lo que Dataview tiene cacheado. **Un `app:reload` NO lo arregla** (Dataview revalida por `mtime`, y un renombrado no la toca). Hay que ejecutar `dataview:dataview-drop-cache`, esperar al reindexado (~20-30 s en este vault) y después `dataview:dataview-force-refresh-views`. Verificado el 2026-08-01 con los renombrados de la ADR 017.
