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
| `🏡 Home.md` | **3** bloques `dataviewjs` — ① hero (con buscador y accesos) + Ahora + Hoja de ruta + Certificaciones · ② Áreas + Cobertura de los ejes + Actividad + Salud del vault · ③ Proyectos ofensivos (plegado) — y un `<div>` estático para el pie |
| `📋 Temario.md` | **Fuente única del progreso**: los módulos de cada certificación y los bloques de estudio, como casillas |
| `.obsidian/snippets/home-dashboard.css` | Todo el estilo, *scoped* bajo `.home` (llega por `cssclasses: [home]`). Ninguna regla escapa a otras notas |
| `.obsidian/appearance.json` | Solo `enabledCssSnippets: ["home-dashboard"]` |

**Qué muestra**, de arriba abajo (rediseño de la ADR 075):

| Sección | Qué responde | Fuente |
| - | - | - |
| Hero | fecha, semana del plan, totales; **buscador** (↑/↓, Enter, Ctrl+Enter en pestaña nueva, `/` en lectura, `#tag` filtra, recientes con la caja vacía), accesos rápidos y la guía **«Cómo se lee»** (tecla `?`, plegada, estado en `localStorage`) | vault |
| **Ahora** | la semana en curso como tarjeta foco con **un chip por módulo** (el nombre abre su `.base`, la casilla lo marca como estudiado y calcula el avance), atrasadas, en paralelo y la siguiente (también con chips); indicadores **de la fase en curso** y **plan por fases** | `## Plan de estudio` + `### Desglose por módulo` |
| Hoja de ruta | el plan entero en una franja proporcional en el tiempo, con fases por certificación y marca de hoy; el tooltip de cada tramo lista sus módulos; la lista completa va plegada debajo | `## Plan de estudio` |
| Certificaciones | un anillo por `## SIGLA · Nombre` (**notas extraídas**, no estudio; «en estudio» marca la de la semana), su **fase en el plan** debajo, y «Siguiente en el temario», con el pendiente enlazado a su `.base` | temario |
| Áreas | 6 tarjetas a los `.base` Level 0, con su peso en el vault y la actividad en 30 días | vault |
| Cobertura de los ejes | matriz grupo × eje `Tipo/`; cada celda abre sus huecos. **Ámbito: `AMBITO_EJES`** (`Red Team` sin `Proyectos`, `Blue Team`, `Redes`) | tags + `## Ejes` |
| Actividad | mapa de calor de 30 semanas por `Fecha de actualización` y lo último tocado | vault |
| Salud del vault | **10** indicadores (los 8 de siempre + **enlaces rotos** del cuerpo, sin contar ficheros que existen pero Obsidian no indexa como el `LICENSE` del README, y **rutas del temario** que no existen), con qué cuenta y **cómo se arregla**; la deuda declarada en **`## Deuda conocida`** sale agrupada con su motivo y no cuenta como aviso | vault + temario |
| Proyectos ofensivos | catálogo plegado, con histograma de dificultad y filtro por lenguaje | `Red Team/Proyectos` |

**Ayuda dentro del panel**: cada cabecera lleva un ⓘ con la explicación larga en el tooltip, y casi todo número, barra o chip lleva `aria-label` con qué cuenta y cómo se calcula (Obsidian lo muestra como tooltip al pasar el ratón). **Al añadir un indicador, escribir su `aria-label` con la fórmula**, no solo el título. Las secciones son `role="region"` con nombre; el buscador sigue el patrón *combobox* (`aria-activedescendant`, `listbox`/`option`, contador en `aria-live`); celdas, indicadores y botones de lenguaje llevan `aria-pressed`; los plegables, `aria-expanded` + `aria-controls` con ids únicos por pintado (`UID`: puede haber dos Home abiertas).

> [!warning]+ Un área de contenido nueva no entra en los ejes hasta añadirla a `AMBITO_EJES`
> La deuda conocida ya **no** vive en la Home: es la sección `## Deuda conocida` del temario (fuente única, ver el contrato). Al reanudar o retirar el proyecto C2, se borra su línea allí.

> [!info]+ El buscador «Ir a una nota» busca por tokens, no por frase
> Parte la consulta en términos, los normaliza (minúsculas, sin acentos, sin plural, sin stopwords) y puntúa cada nota con **BM25** sobre tres campos: nombre (peso 3), `Descripción` y etiquetas (peso 1). El `IDF` hace que un término raro («kerberoasting») mande sobre uno común («web»). **No lee el cuerpo de las notas a propósito**: es «ir a una nota» y responde al instante en cada recarga. La búsqueda sobre el contenido (la pregunta «¿qué pruebo aquí?») vive en el copiloto de auditoría, no en la Home.
>
> Encima de BM25 (2026-12-27):
> - **Grupos y coordinación**: cada término es un grupo con sus variantes y el total se multiplica por `(grupos casados / grupos)^1,5`; casar por el término vale 1, por un sinónimo 0,5. Una nota que cubre toda la consulta gana a otra que solo cubre su término más raro.
> - **Sinónimos atados a un eje** (`GRUPOS`): alerta/detección/evasión/OPSEC/sigilo… → `Tipo/Deteccion`; defensa/mitigación… → `Tipo/Defensa`; herramienta → `Tipo/Arsenal`; procedimiento/metodología → `Tipo/Playbook`; intro/fundamentos → `Tipo/Introduccion`. Si la consulta trae un **tema** (un término que no es de ningún eje), los de eje son modificadores: pesan 0,6 y el bonus del eje (+2,5) exige casar el tema. Sin eso, «kerberoasting sin alertas» ponía la nota de alertas de Kismet en segundo lugar y «evasion edr» devolvía cualquier nota de detección.
> - **Palabra a medio escribir**: la última, si no hay espacio detrás, añade hasta 12 términos del vocabulario que empiezan igual (peso 0,6): `kerberoa` ya encuentra Kerberoasting.
> - **`#etiqueta` filtra** por prefijo o por segmento (`#tipo/playbook ssti`, `#active-directory`). Solo con filtros, lista por nombre.
> - **Caja vacía con foco**: lo último abierto (`getLastOpenFiles`) y, si no llega a seis, lo último editado por `mtime` — la lista de Obsidian guarda diez rutas y mete temporales y la propia Home.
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
| `## Sección sin punto medio` | **No** genera anillo. Sus pendientes salen en «Siguiente en el temario» |
| `` `ruta/` `` tras el `—` de un módulo | **Enlace**: se resuelve a la carpeta (exacta o por final de ruta) y de ahí a su `.base`, o al del ancestro más cercano que lo tenga. Lo usan los chips de módulo y «Siguiente en el temario». **Una carpeta por par de backticks**: nada de `{a, b}` ni rangos `01-02`. Una ruta que no exista sale en Salud como «Rutas del temario» |
| `## Plan de estudio` | **Encabezado reservado**: la planificación con fechas. Alimenta «Ahora» y la hoja de ruta; **no** genera anillo ni línea en «Siguiente en el temario» |
| `### Desglose por módulo` (dentro del plan) | Cada fila `\| N \| fechas \| Módulo (id) h · … \| h \|` da los **chips de módulo** de la semana N. El nombre de HTB se casa con la línea del temario de la misma certi por solape de tokens (umbral 0,6; alias `AD` → `Active Directory`): medido el 2026-12-27, los 59 módulos del plan casan sin falsos positivos. Un módulo partido (`1/2 — *tramo*`) en varias carpetas abre la que nombra el tramo. **Un `✅ ` delante del módulo lo da por estudiado** (lo escribe la casilla del chip) y de ahí sale el **avance** de la semana |
| `## Deuda conocida` | **Encabezado reservado** y **fuente única** de lo que está a medias a propósito: `` - `ruta/` · motivo `` (primer nivel; las sub-viñetas se ignoran). La ruta es un prefijo; Salud lo enseña agrupado con el motivo y no lo cuenta como aviso. Para una **nota planificada** que ya se enlaza, `` - `[[Nombre]]` · motivo ``: solo los enlaces a esa nota pasan a «conocidos», y el resto de avisos de quien la enlaza sigue contando. Sin cifras escritas: la Home las cuenta en vivo |
| `## Ejes` | **Encabezado reservado**: las fichas de los ejes `Tipo/`. Tampoco alimenta «Siguiente en el temario» |

### La sección `## Ejes`

Pone nombre, color y criterio a los ejes transversales que la Home muestra como columnas de «Cobertura de los ejes». Una línea por eje:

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
- **Campos inline de Dataview** para lo que Tasks no cubre: `esfuerzo`, `hecho` (porcentaje completado de una tarea a medias, `[hecho:: 40%]`), `depende`, `nota`. Todos opcionales. **`hecho` solo vale en tareas sin fila en el desglose**: si la semana la tiene, el avance sale de los módulos marcados y manda sobre el campo.
- El `[[wikilink]]` apunta al bloque del PKM que prepara esa tarea; la Home lo convierte en enlace.

**Lo que calcula la Home** (nada de esto se escribe):

- **Plazo consumido** — 0 % el día de inicio, 100 % el del límite. Es la barra de cada fila.
- **Diagnóstico**, por orden de gravedad: `vencida` (pasó el límite) · `sin arrancar` (pasó el inicio y sigue pendiente) · `en riesgo` (≥60 % del plazo gastado sin empezar; **o**, si la tarea lleva `hecho`, a partir del 50 % del plazo el avance va 25 puntos o más por detrás del plazo consumido — la fila dice el porqué: «Avance 20 % con el 70 % del plazo gastado») · `bloqueada` (tiene `depende`). Con `hecho` > 0 una tarea no sale `sin arrancar` aunque siga marcada `[ ]`. Los umbrales son las constantes `AVANCE_DESDE`/`AVANCE_HOLGURA` del bloque del plan; antes de la mitad no se evalúa porque el estudio no es lineal y daría falsas alarmas al principio de semana.
- **Orden**: primero lo que arde, luego por fecha límite. **`bloqueada` no adelanta puesto** — lo urgente no es la tarea que espera, sino la que la desbloquea.
- **Indicadores** (de la **fase en curso**, no del plan entero): vencidas · en progreso · horas por delante en la certi de la semana: suma de `esfuerzo × (1 − hecho)` de sus semanas vivas, con el total del plan debajo · **h/semana para cerrarla**: esas horas entre las semanas que faltan hasta su último límite, comparadas con lo que el plan reparte en esa fase (aviso por encima de 1×, alarma por encima de 1,15×).
- **Plan por fases** (sub-planes): una fase por sigla con `Semana N` (las tareas sin número, como el repaso de Nmap, no cuentan). Por fase: semanas cerradas, fin, días y horas que quedan y **proyección al ritmo del plan**: arranca hoy (o al empezar la fase, o al acabar la proyección de la anterior) y consume lo que queda a la media de horas por semana de esa fase. Así un retraso en CPTS se arrastra a COAE y CWEE. El 2026-12-27 daba CPTS ~14 mar (+14 d) con 303 h por delante: 303 h a 27,3 h/sem desde hoy.
- **`tensa`**: tarea viva sin alerta que ya gastó ≥85 % de su plazo. Solo cambia el color de la barra a ámbar; no es un diagnóstico.
- **Pintado compartido**: la misma tarea aparece hasta en tres sitios (tarjeta foco o lista corta, tramo de la hoja de ruta, lista completa). `pintarEstado` repinta todos los `[data-linea=N]` del bloque a la vez, y `pintarMarcas` todas las copias de un módulo (`[data-mod="semana:posición"]`) más el avance de la tarjeta foco. Escriben el círculo (`.pkm-tarea-estado`) y la casilla del chip (`.pkm-mod-ck`); el nombre del chip abre su `.base` y el tramo de la hoja de ruta es un enlace al bloque.

**La Home escribe en el temario** — es el único punto del vault donde el panel no solo lee:

- El **círculo de estado es clicable** y cicla pendiente → en progreso → hecha → pendiente, reescribiendo la línea. Al cerrar una tarea le añade `✅ YYYY-MM-DD`; al reabrirla se la quita.
- **La casilla de cada chip de módulo** pone o quita el `✅ ` del módulo en su fila del desglose. El **avance** de la semana es horas oficiales de los módulos marcados entre las de la semana (marcar *Login Brute Forcing*, 6 de 30 h, da 20 %), y alimenta el diagnóstico, las horas por delante y la proyección de las fases. Círculo y casillas **van de acuerdo, en la misma escritura atómica**: marcar uno pone la tarea en progreso, marcar el último la cierra (con su fecha), desmarcar en una cerrada la reabre; cerrar con el círculo marca todos los módulos y reabrir desde «hecha» los desmarca. Una tarea cerrada cuenta 100 % y pinta sus chips marcados aunque el desglose no lo diga; por eso la casilla escribe **el estado de todos los módulos tal como se ven**, no un simple *toggle* del que pulsa. La fila del desglose se busca por su número de semana **dentro** de `### Desglose`, y si no tiene tantos módulos como posiciones a tocar, no se escribe nada. Verificado el 2026-12-27 con las cinco transiciones (marcar uno, marcar el último, desmarcar en cerrada, cerrar y reabrir con el círculo) sobre copia del temario.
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

**Doble tema**: el tema es **Soft Paper en los dos modos**. Su claro es papel cálido (`#eee6dd`) y su oscuro es **Catppuccin Frappé** (`#303446`), no Mocha. Los colores se declaran como variables en `.theme-light .home` y `.theme-dark .home`; el resto del CSS es agnóstico. Los mapeos `[data-accent]`, `[data-tono]` y `[data-dif]` llevan `body` delante a propósito (ver gotchas). Al tocar el snippet, **verificar siempre en los dos modos**.

**Contraste (WCAG AA, medido el 2026-12-27)**: las tintas `--pkm-ink-soft` y `--pkm-ink-faint` y el rojo oscuro se subieron para pasar 4,5:1 sobre las superficies donde de verdad van. El fondo de página claro (`#eee6dd`) es el más exigente: allí **`faint` se queda en 4,32**, así que texto pequeño fuera de tarjeta va con `soft`. La comprobación se hace sobre el DOM real, no sobre la paleta: recorrer los nodos de texto visibles, componer el color con las opacidades y fondos semitransparentes de los ancestros y calcular la ratio. Resultado de esa pasada: **648 nodos, cero fallos en los dos temas** salvo el título (texto con degradado recortado, la medida no aplica) y el `·` decorativo.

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

Verificados el 2026-12-27 durante el rediseño (ADR 075):

- **Live Preview desmonta los bloques fuera de pantalla** (virtualización de CodeMirror 6). Un `querySelector` sobre el hero cuando se ha bajado al pie devuelve `null`, y no es un bug: hay que hacer scroll al elemento antes de consultarlo, o recorrer el `.cm-scroller` por tramos para auditar la página entera. En vista de lectura no pasa.
- **Empate de especificidad con las variables de acento.** `.home [data-accent="red"]` y `.home .pkm-cert { --accent: … }` pesan lo mismo, (0,2,0), así que gana la que va después en el fichero, que es el valor por defecto del componente. Resultado: todos los anillos y chapas salían grises. Los mapeos van con `body` delante, (0,2,1).
- **Obsidian centra el contenido de todo `<button>`** (`justify-content: center`) y le pone `white-space: nowrap`. Un botón-tarjeta en columna necesita `justify-content: flex-start` y `white-space: normal`, o las fichas de dos líneas se descuadran y el texto largo desborda la rejilla y crea scroll horizontal.
- **`backdrop-filter` crea contexto de apilamiento.** Un icono absoluto colocado *antes* del `<input>` con ese filtro queda tapado. Necesita `z-index`.
- **Tooltips**: Obsidian muestra el `aria-label` de cualquier elemento al pasar el ratón, sin `setTooltip`. Para probarlo desde `eval`, un `mouseover` sintético no basta: hay que lanzar `pointerover` + `mouseover` + `mouseenter` + `mousemove`, y aun así **no es fiable**: tras el primer tooltip, los siguientes suelen salir vacíos. Para auditar la ayuda, comprobar el `aria-label` en el DOM y dejar el hover para una prueba a mano.
- **`app.workspace.getLastOpenFiles()` no es una lista de «recientes» limpia**: guarda diez rutas, incluye la propia Home y los `.tmp` que dejan las ediciones hechas desde fuera de Obsidian. Filtrar por extensión `md` y completar con `stat.mtime`.
- **`localStorage` es por vault, no por nota**: las claves de la Home van con prefijo `pkm-home:` (pliegues, guía, consulta del buscador). Si una prueba las cambia, devolverlas a su valor.
- **Luxon no escapa la comilla con `''`**: `toFormat("LLL ''yy")` da «ene 27», que se lee como «27 de enero». Construir la cadena a mano.
- **CLI `eval` desde PowerShell 5.1**: las comillas dobles dentro de `code=` llegan rotas (`missing ) after argument list`), y `Get-Content` sin `-Encoding UTF8` destroza los emoji del script (`📋 Temario` deja de resolver). Usar solo comillas simples en el JS, leer con `-Encoding UTF8` y unir las líneas en una (`ForEach-Object Trim` + `-join ' '`) para scripts largos. Un `async` lanzado así no devuelve el valor: guardarlo en `window.__x` y leerlo con otro `eval`.
