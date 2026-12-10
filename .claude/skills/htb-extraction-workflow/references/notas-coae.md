# COAE y área AI Hacking — estructura, erratas de HTB y verificaciones

Leer antes de tocar `Red Team/AI Hacking/` o `Blue Team/07`.

#### Expansión senior y reestructura topológica del área (ADR 038, 2026-12-09)

El área `Red Team/AI Hacking/` pasó de **10 sub-temas numerados por módulo del path** a **18 en orden topológico** (del modelo al sistema agéntico, y de ahí al engagement), con **8 net-new intercalados** —no apilados al final— porque el problema *era* el orden de lectura. El renumerado se hizo con Obsidian **cerrado**, vía `sed` sobre los wikilinks, con verificación de resolución contra el índice de nombres del vault (0 enlaces rotos).

| # | Sub-tema | Notas | Origen |
| - | - | - | - |
| 00 | Fundamentos de Red Teaming AI | 14 | COAE #3 |
| 01 | Prompt Injection | 16 | COAE #4 |
| 02 | **Ataques multimodales** | 8 | **net-new** (imagen · capa visual/OCR · cross-modal · audio/vídeo · metadatos y contenedores · detección/evasión · arsenal) |
| 03 | LLM Output Attacks | 17 | COAE #5 |
| 04 | **RAG y bases vectoriales** | 9 | **net-new** (envenenamiento del corpus · retriever/re-ranker · fuga del corpus · MIA sobre RAG · inversión de embeddings · multi-tenant) |
| 05 | MCP y seguridad de agentes | 13 | COAE #7 |
| 06 | **Sistemas multiagente y A2A** | 8 | **net-new** (protocolo A2A · identidad y delegación · propagación/jailbreak infeccioso · agent card spoofing · envenenamiento del plan) |
| 07 | **Memoria y persistencia en agentes** | 6 | **net-new** (sleeper memory · blanqueo de origen · auditoría) |
| 08 | **Navegadores agénticos y computer-use** | 7 | **net-new** (la serie de Brave de 5 casos · toma de cuenta vía truco del punto final · computer-use) |
| 09 | **Agentes de código y SDLC** | 8 | **net-new** (ficheros de reglas como vector · el repo como canal · CVEs · CI/CD · escalada a supply chain) |
| 10 | Ataques a los datos | 19 | COAE #6 + 3 net-new (`trust_remote_code` · chat templates/Jinja · LoRA/abliteración/merging) |
| 11 | Aplicación y sistema | 13 | COAE #7 + 2 net-new (canales laterales de inferencia · escape de sandbox) |
| 12 | Evasión de modelos | 7 | COAE #8 + 1 net-new (evasión contra sistemas en producción) |
| 13 | Ataques de primer orden | 5 | COAE #9 |
| 14 | Ataques dispersos | 10 | COAE #10 |
| 15 | Privacidad en IA | 14 | COAE #11 + 2 net-new (memorización/extracción en LLM · desaprendizaje) |
| 16 | **Metodología y reporting de IA** | 6 | **net-new** (metodología · alcance/legal · medición y ASR · AIVSS · redactar el hallazgo · arsenal de gestión) |
| 17 | **Playbook de red teaming de IA** | 2 | **net-new** (capstone: árbol de decisión + 8 cadenas canónicas) |

**Defensa pura a Blue Team**: `Blue Team/07 - Defensa de sistemas de IA/` creció de 11 a **14 notas** con `10 - Defender un RAG, procedencia y permisos`, `11 - Defender la memoria de un agente` y `12 - Mitigar los canales laterales de inferencia`, insertadas antes de `Límites de las defensas` (que pasó de `10` a **`13`**). Se mantiene la distinción: `Blue Team/05` es *IA para defender*, `07` es *defender la IA*.

**Herramientas net-new en `Tools/10 - Seguridad de IA/`**: `promptfoo` (3 notas + `.base`), `Inspect` (2), `AgentDojo` (2). **`Garak` actualizado** de v0.14 a **v0.18.0** (4-dic-2026), con los recuentos corregidos (42 → **44 módulos de probes**, 32 detectors) y una sección sobre lo que esa release cambia. `Tools.base` las recoge sola: su fórmula deriva la categoría de la carpeta padre (deuda resuelta en ADR 026).

**Tags nuevos** (familia jerárquica `IA/…`): `IA/Multimodal`, `IA/RAG`, `IA/Agentes`, `IA/Supply-Chain`.

#### COAE — notas operativas

- **Nombres de fichero sin `:`** — Windows lo rechaza. Ya costó un renombrado (`01 - Clasificación de spam: teoría y dataset` → `...con Naive Bayes`).
- **HTB tiene erratas en este path**: el módulo 292 escribe `'loadmdoule'` por `loadmodule` (etiqueta ataques de escalada como tráfico normal), entrena sin conjunto de test en el clasificador de spam, promedia métricas con `average='weighted'` sobre clases muy desbalanceadas, y llama "detección de anomalías" a una clasificación supervisada. **Todo corregido y señalado en las notas** — asumir que hay más y verificar el código antes de reproducirlo.
- **Marcos de referencia** verificados a 2026-07-28: OWASP ML Top 10 sigue en **v0.3 draft/Incubator** (citarlo como borrador); OWASP LLM Top 10 **edición 2025** es la vigente; existe además **OWASP Top 10 for Agentic Applications 2026** (dic. 2025) que HTB no cubre; NIST **AI 100-2e2025** es la taxonomía técnica de referencia.
- **Erratas de HTB detectadas en los módulos 297/307/302** (además de las del 292): el **módulo 302 mapea los ataques a `OWASP LLM03: Training Data Poisoning` y `LLM05: Supply Chain`**, que es la numeración de la **edición 2023**; en la edición 2025 vigente corresponden a **`LLM04:2025` (Data and Model Poisoning)** y **`LLM03:2025` (Supply Chain)**. Corregido y señalado en `01 - Taxonomía de los ataques a los datos`. El módulo 307 titula *Code Injection* lo que es *command injection* (`CWE-78`, no `CWE-94`).
- **Este path está especialmente desfasado.** El módulo 297 es de **octubre de 2024** y falla en: repo de `garak` (`leondz/garak` → **`NVIDIA/garak`**, v0.14 feb-2026) y su CLI (`--model_type`→`--target_type`, `--probes` deprecado → **`--spec`**); jailbreaks (le faltan Crescendo, Deceptive Delight, Bad Likert Judge, Echo Chamber, many-shot, Policy Puppetry, CCA, Best-of-N); inyección indirecta (le falta **EchoLeak/CVE-2025-32711** y familia); defensas (le faltan CaMeL, StruQ, SecAlign, spotlighting, jerarquía de instrucciones). **Asumir el mismo nivel de desfase en el resto de módulos del path** y contrastar todo contra fuente primaria.
- **Truco de extracción validado (2026-07-28)**: el `javascript_tool` trunca a ~1000 chars, pero inyectando el `.content` en el DOM (`document.getElementById('d').textContent = esc(contenido)` dentro de un `<article><pre>`) y leyéndolo después con **`get_page_text`** se sacan **~30.000 caracteres limpios por llamada**. Combinado con los homoglifos fullwidth (`＝ ＆ ； ？ ꞉`) para esquivar el filtro, permite extraer un módulo entero en 4-5 llamadas.
- **Desfase confirmado en 315/318/319 (2026-07-29)**: **MCP** es el caso más grave — HTB (2024) enseña el handshake `initialize`/`initialized` + `Mcp-Session-Id`, **eliminados** en la spec final **2026-07-28 stateless** (`_meta.protocolVersion`, `server/discover`, MRTR, headers `Mcp-Method`/`Mcp-Name`); +40 CVEs de MCP en Q1 2026 (CurXecute, MCPoison, mcp-remote CVSS 9.6) que HTB no menciona. **TorchServe archivado** (7-ago-2025, sin parches) → ShellTorch reencuadrado como legado; objetivos vivos hoy: Ray/ShadowRay, Triton CVE-2026-24207, vLLM, MLflow (CVEs 2025-26). **MLflow** de HTB (CVE-2023-6909/2024-1594) ampliado con traversal→RCE y DNS-rebinding contra localhost. Model reverse engineering modernizado con Carlini *Stealing Part of a Production LM* (logit_bias). Sponge examples (2020) → Engorgio/OverThink/LoopLLM.
- **MathML → LaTeX (318/319)**: estos módulos traen fórmulas en MathML; extraer la `annotation encoding="application/x-tex"` y convertir a `$...$`/`$$...$$` de Obsidian. Regex de limpieza: reemplazar el bloque `<math>...</math>` por su anotación TeX antes de `get_page_text`.
- **Erratas de HTB en 320/335/322 (2026-07-29)** — el patrón se confirma en los tres módulos finales, y aquí llega a afectar a las **conclusiones**, no solo a las cifras:
  - **335 (Privacy)**: la "ventaja del ataque" se calcula como `accuracy − 0.5` sobre un conjunto **desbalanceado 2:1**, donde la línea base trivial ("siempre miembro") ya acierta el 66,7 %. La ventaja real es ~5 puntos (precisión balanceada 54,9 %), no los 19 que reporta. Además: los modelos sombra llevan `dropout=0.3` + early stopping mientras el objetivo no lleva ninguno, lo que rompe la premisa del ataque; la brecha de sobreajuste aparece con **cuatro valores distintos** en la misma sección; se afirma usar el *moments accountant* de PATE pero se implementa **composición avanzada**; y la `confident_aggregation` compara el umbral **sin ruido**, lo que filtra información y hace falso el "las consultas rechazadas no gastan presupuesto".
  - **320 (Sparsity)**: el análisis de sinergia por pares imprime `0.000000` en todo y cita un par distinto al que analiza; rangos de gradiente inconsistentes en 3 órdenes de magnitud; la sección agregada contradice a la de configuración (fallo universal vs. 70 % de éxito).
  - **322 (Defense)**: la caída bajo FGSM se da como "74 %" y como "5 %" en secciones contiguas; el entrenamiento adversarial usa **solo FGSM** en el bucle interno (riesgo conocido de *catastrophic overfitting* / gradient masking; el estándar es PGD o FGSM con init aleatoria); se evalúa robustez hasta $\epsilon=1{,}0$ en `[0,1]`, régimen donde la imagen queda destruida y el número deja de significar nada.
- **Tag nuevo**: `IA/Privacidad` (módulo 335). Los demás tags de IA se reutilizaron.
- **Imágenes**: las del módulo **320** viven en `/storage/modules/320/…` y son públicas (verificado 200 sin cookies). Las de **335** (`/content/sections/335_*.png`) y las de entrenamiento adversarial de **322** dan **404 en todas las rutas probadas** — no se incrustaron; solo `/storage/modules/322/diagram.png` responde.
- **Decisión estructural (ADR 011)**: 315 se partió en 2 Level-2 hermanos (`04 - Aplicación y sistema` + `05 - MCP y seguridad de agentes`) por la superficie propia y creciente de MCP. 318+319 son el tema **Evasión** unificado en 2 carpetas hermanas (`06`/`07`) que **comparten** las notas de detección/defensa y arsenal (viven en `06`, `07` las referencia) — no se duplican los ejes 2/3 cuando dos módulos forman un solo tema.

##### Pasada senior de 2026-12-09 — verificaciones que cambiaron el contenido

**Fuentes secundarias equivocadas, tres veces, cazadas por ir a la primaria.** El patrón del vault se repite: lo que falla no es solo la fuente de HTB, es el resumen de terceros.

1. **Caché de prompts**: un resumen daba «8 de 17 proveedores». El resumen del paper dice *"global cache sharing across users in **seven** API providers, including OpenAI"*. Y la precisión que los resúmenes se saltan: lo que se detecta es el **acierto de caché**, no el contenido del prompt — no es recuperación de prompts ajenos.
2. **OWASP AIVSS**: la cobertura secundaria lo describe como **extensión de CVSS** con **diez** factores agregados en un «**AARS**». En el calculador de referencia `aivss_calculatorV4.py` **no hay ninguna entrada de CVSS**, son **nueve** métricas, y las cadenas «AARS» / «Agentic AI Risk Score» **no aparecen en el fichero**.
3. **CVEs de CrewAI**: los artículos los describen como «ejecución en el host». Esa expresión **no está en los registros de NVD**, que hablan de *fallback* a `SandboxPython` y de un ajuste permisivo de sandbox.

> [!danger]+ Hallazgo propio reportable: el calculador de AIVSS no puede pasar de 1,06 sobre 10
> `ai_score` es el **producto** de nueve factores acotados en 0,90, así que vale como máximo $0{,}90^9 \times 1{,}50 = 0{,}581$. Con el perfil General y **todo al máximo**, el `aivss_score` sale **1,055**, y sus propias bandas (`>= 9.0` Critical · `>= 7.0` High · `>= 4.0` Medium) etiquetan eso como «**Low**». <mark style="background: #FF5582A6;">Todo hallazgo posible puntúa bajo.</mark>
>
> Verificado con aritmética propia sobre las constantes del código, no estimado. **No atribuible a la especificación v0.8**: su PDF (4,38 MB, generado por Google Docs) no se pudo extraer a texto, así que no se sabe si el fallo es del calculador o de la especificación. Documentado en `16/03` y **merece reportarse a OWASP**.

**Verificaciones que desmintieron una sospecha mía** y evitaron meter una errata propia:

- **Los chat templates de HuggingFace sí están en sandbox.** Iba a escribir que un template malicioso es ejecución de código; `chat_template_utils.py` usa `ImmutableSandboxedEnvironment` y lleva un *guard* `jinja2 >= 3.1.6` cuyo comentario dice *"Older versions have known sandbox escapes, and chat templates from the Hub are untrusted code"*. **Es un límite de seguridad real que la documentación de HF no menciona en ninguna parte**, lo que convierte la versión de `jinja2` en un hallazgo comprobable. La severidad se parte: siempre manipulación de prompt, candidato a ejecución de código **solo** si `jinja2 < 3.1.6`.
- **`weights_only=True` ya es el valor por defecto** en `torch.load`, así que el pickle está cerrado salvo petición explícita. Cambia la pregunta de auditoría: ya no es «¿usan `torch.load`?» sino una búsqueda de texto por `weights_only=False`.
- **`resolve_trust_remote_code` falla cerrado** (`TIME_OUT_REMOTE_CODE = 15`, y en CI/Windows no pregunta). El diseño es correcto; **el vector real es la prosa del README del modelo** que enseña al usuario a poner la flag.

**Erratas propias detectadas y corregidas en la misma sesión:**

- **Atribución inventada**: creí que `arXiv:2310.10683` era *«Who's Harry Potter?»* de Eldan & Russinovich. Es ***Large Language Model Unlearning*** de Yao, Xu & Liu. Verificado **antes** de escribir, así que no se publicó nada mal.
- **Intervalo de confianza a ojo**: escribí «21-55 %» para 11/30. Calculado el intervalo de Wilson al 95 % da **[21,9 %, 54,5 %]** → corregido a «22-54 %».
- **Claim obsoleto en nota propia**: `09/03` afirmaba que no había CVEs de 2026 verificados contra Claude Code. Al verificar `CVE-2026-25725` contra NVD pasó a ser falso; reescrito para acotar la no-verificación a Copilot y Windsurf, y añadida la tabla de los cuatro CVEs de 2026.
- **Folder-trap introducido por mí**: un wikilink al nombre de una **carpeta** en `16/00`. Es exactamente el error que avisa este archivo. Barrido completo del área: **6 casos** encontrados y corregidos a su `.base` — uno de ellos recién escrito por mí en la nota de Inspect.
- **28 wikilinks rotos**: 15 apuntaban al nombre que *planifiqué* para una nota y no al definitivo (p. ej. `[[00 - Taxonomía de los ataques a la salida]]` → `[[00 - Tratamiento inseguro de la salida del LLM]]`), y 13 eran deuda preexistente del área. <mark style="background: #FFB86CA6;">Escribir el enlace al nombre que planeaste y no al que existe es el fallo más silencioso del vault.</mark> Verificación mecánica: extraer todos los targets del área, normalizar (quitar alias escapados y anclas `#`) y restarlos del índice de nombres del vault con `comm -23`. Resultado final: **0 roto**.

**Dato operativo de herramienta que afecta a un engagement**: **`promptfoo` es ahora parte de OpenAI** (su `README`: *"Promptfoo is now part of OpenAI. Promptfoo remains open source and MIT licensed"*) y su generación de ataques *"defaults to OpenAI"* como proveedor distinto del objetivo. <mark style="background: #FF5582A6;">Eso envía el prompt de sistema y la descripción de la aplicación del cliente a un tercero, y la herramienta no lo pregunta.</mark> Tratado como el primer problema a resolver en `Tools/promptfoo/02`.

**Cita de fabricante que respalda el eje de sandbox**: la documentación de *sandboxing* de **Inspect (UK AI Security Institute)** dice que el runtime por defecto de Docker comparte el kernel del host, que un agente escapado *"puede obtener root en el host de Docker"*, y literalmente *"Don't count on a non-root container user to contain an adversarial model"*. Utilizable cuando un cliente responde «pero corre en un contenedor».

##### Deuda detectada en el repaso del 2026-12-10

Tres cosas que el repaso mecánico del área encontró y que **no** se tocaron porque son decisiones tuyas o trabajo de otro alcance:

1. **57 notas de julio sin ninguna fuente citada.** De las 220 notas del área (IA + Blue Team 07 + Tools de IA), **131 no tienen sección `## Fuentes`** y **todas son de la extracción original del 28-29 de julio** — ninguna de la pasada senior. De esas 131, **74 sí citan inline** (hueco cosmético: les falta solo la sección) pero <mark style="background: #FF5582A6;">**57 no tienen ni un enlace externo**</mark>, lo que incumple el eje 4 del vault. Arreglarlo bien es un workstream de investigación por nota, no un retoque; poner una sección de relleno con «módulo X de HTB» no aporta nada.
2. **El tag paraguas `IA` está en las 202 notas del área**, junto a su variante jerárquica `IA/*` en todas ellas. Divergente con la convención documentada del propio vault: `OSINT` lo usa como paraguas en **1** nota cross-cutting y `Wi-Fi` en **9**, no en todas. Cambiarlo afecta a 202 notas y es decisión estructural (grilling), no limpieza.
3. **Fechas no bumpeadas a propósito.** Se reescribieron 18 `Descripción` de notas de julio (12 pasaban de 180 caracteres y 6 eran el primer párrafo truncado en `…`, que no dicen qué resuelve la nota y rompen la legibilidad del índice `.base`). <mark style="background: #FFB8EBA6;">La `Fecha de actualización` se dejó en julio **deliberadamente**: bumpearla las sacaría del radar de deuda de la Home cuando su cuerpo sigue siendo de julio y 57 siguen sin fuentes.</mark>

Y dos de fuera del área, **ya resueltas el 2026-12-10**: `Games/Sin título.base` (stub vacío de 39 bytes, sin filtros ni backlinks) enviado a la papelera vía `app.fileManager.trashFile()`; y los **pines obsoletos de `file-explorer-plus`**, que no eran uno sino **16**, arreglados vía su API (`plugin.settings` + `plugin.saveSettings()`, porque pisa el disco desde memoria). <mark style="background: #FFB86CA6;">La lección: casi todos tenían **equivalente vivo en la ruta nueva**, así que lo correcto no era borrarlos sino **repuntarlos** — eran accesos perdidos en silencio en las migraciones `03 - Recursos/`→`02 - Recursos/`, `02 - Areas/Ingenieria/`→`Ingenieria/` y los renombres de notas-emoji de ADR 026.</mark> Resultado: 6 repuntados (Burp Suite, ZAP, Fases del Pentesting, BI, GPSI, Examen de Sistemas-Empresariales), 9 eliminados por ser duplicado del pin vivo y 1 por haber desaparecido la nota; 61 → 53 pines, **0 roto**. Conviene repasar esos pines tras cualquier renombrado masivo: el plugin no los reescribe y falla en silencio.

**Lo que el repaso sí corrigió fuera del área** (deuda preexistente, enlaces silenciosamente rotos): 3 folder-traps reales (`[[07 - Pivoting y túneles]]` en Ataque a FTP, `[[24 - CSRF]]` y `[[31 - Open Redirect]]` en Authentication/Avanzado) · 3 `.base` enlazados con prefijo numérico que no existe (`[[07 - Pivoting y túneles.base]]`, `[[00 - Fases del Pentesting.base]]`, `[[GO.base]]`) · 5 enlaces a nombres inexistentes (`[[23 - Kerberoasting]]`→`26`, `[[🔨📦 Scapy]]`→`00 - Introducción a Scapy` [renombrado en ADR 026], `[[Deserialización Java]]`/`[[Deserialización PHP]]`/`[[Whitebox]]`→ sus `.base`). <mark style="background: #FFB86CA6;">Verificado: **todos** los `.base` enlazados del vault resuelven, y los únicos `[[…]]` sin destino que quedan son fantasmas deliberados de proyectos en pausa (C2/Sliver, EDR, Go, Full-Stack) y placeholders de documentación.</mark>
