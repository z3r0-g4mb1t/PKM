---
tags:
  - IA/Red-Team
  - IA/Adversarial
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Un despliegue maduro registra mucho más de lo que el atacante suele suponer"
Fecha de actualización: 2027-01-02
Nota previa: "[[12 - Superficie de ataque por familia de modelos]]"
Nota siguiente: "[[14 - Arsenal de herramientas para red teaming de IA]]"
Area: "[[Red Teaming AI.base|Red Teaming AI]]"
---

> [!info]+ Nota añadida al temario
> Eje de detección y evasión del vault aplicado a sistemas de IA. HTB describe los ataques y no dice **qué rastro dejan** ni **cómo se evita ese rastro**, que es exactamente lo que separa una prueba de laboratorio de un red team con requisito de sigilo.

> [!info]+ Nota relacionada
> Esta nota cubre la telemetría y la evasión **generales** de un sistema de IA. Lo específico de prompt injection —dónde se guarda el log de una app LLM, reglas de detección concretas, mapeo a MITRE ATLAS y OPSEC de la inyección indirecta— está en [[14 - Detección y evasión en prompt injection]].

# Qué telemetría deja atacar un sistema de IA

Un despliegue maduro registra mucho más de lo que el atacante suele suponer. Antes de lanzar nada, conviene saber qué se está encendiendo.

| Señal | Qué delata |
| - | - |
| Registro de prompts y respuestas | **Todo**. Es el equivalente al log de peticiones HTTP, y suele retenerse largo tiempo |
| Activaciones del `guardrail` | Cada intento bloqueado es un evento. Una ráfaga de rechazos es la firma de un `jailbreak` en desarrollo |
| Tasa de rechazo por usuario o sesión | Un usuario legítimo raramente provoca rechazos; uno probando payloads los provoca constantemente |
| Volumen y patrón de consultas | La **extracción** tiene firma propia: consultas sistemáticas que barren el espacio de entrada, sin la variabilidad del uso humano |
| Perplejidad de la entrada | Los sufijos adversariales generados por gradiente son cadenas sin sentido: perplejidad anómala respecto al tráfico normal |
| Llamadas a herramientas | Una secuencia de invocaciones inusual o un parámetro fuera de lo habitual es señal directa de inyección con éxito |
| URLs salientes en la respuesta | Una imagen o enlace a un dominio externo en la salida es el patrón de la exfiltración por renderizado |
| Consumo y latencia | Picos de coste o de tiempo de generación revelan tanto DoS como consultas masivas de extracción |
| Longitud y forma del contexto | Entradas anormalmente largas apuntan a saturación de contexto o a inyección de documentos |

<mark style="background: #FF5582A6;">La señal más barata y más eficaz para el defensor es la tasa de rechazo por identidad.</mark> Desarrollar un `jailbreak` requiere decenas o cientos de intentos fallidos, y cada uno es una anotación. Frente a esto, el atacante que trabaja contra producción es ruidoso por naturaleza.

## Detecciones específicas que un defensor competente monta

- **Tokens canario en el prompt de sistema.** Una cadena única e improbable dentro del `system prompt`. Si aparece en cualquier salida, el prompt se ha filtrado — detección de `LLM08:2026 Hidden Context Exposure` con coste cero y prácticamente sin falsos positivos, ya que un modelo no reproduce por azar una cadena aleatoria que no ha visto. <mark style="background: #FFB86CA6;">Detecta la fuga por generación, no la fuga por canal lateral</mark>: la extracción por temporización descrita abajo no imprime nada, así que el canario no se entera.
- **Documentos canario en el índice RAG.** Documentos señuelo que nadie debería recuperar en uso normal. Su aparición en un contexto indica exploración del índice.
- **Pruebas canario tras cada reentrenamiento.** Un conjunto fijo de entradas con salida esperada, verificado automáticamente después de cada ciclo. <mark style="background: #FFB8EBA6;">Es la única defensa práctica contra el envenenamiento dirigido</mark>, porque las métricas globales no lo detectan — demostrado en [[02 - Manipulación del modelo]].
- **Marcas de agua o `honeytokens` en los datos de entrenamiento.** Si aparecen en la salida de otro modelo, hubo destilación o robo.
- **Correlación entre identidad y volumen.** Límites por cuenta, por IP y por clave de API, con alerta ante distribución sospechosa.

# Cómo se evade

## Trabajar fuera del objetivo

<mark style="background: #8000E1A6;">La medida de evasión con más impacto no es un truco de payload: es no desarrollar contra producción.</mark>

Si el modelo base es de pesos abiertos, se monta local y ahí se hacen los cientos de intentos. Contra el objetivo solo van los payloads ya validados, reduciendo el volumen de dos o tres órdenes de magnitud y llevando la tasa de rechazo a valores indistinguibles del ruido. Detalle en [[07 - Red teaming de IA generativa]].

## Canales que no dejan rastro en el log de prompts

Toda la telemetría de la tabla anterior observa **contenido**: qué se pidió y qué se respondió. <mark style="background: #FF5582A6;">Hay extracción que no genera contenido que registrar.</mark>

El caso principal es el **canal lateral de temporización sobre el `prompt caching`**, desarrollado en [[04 - Transformers y el mecanismo de atención]]: se mide el tiempo hasta el primer token para deducir si un prefijo estaba ya en caché, y con eso se reconstruye el `system prompt` —o prompts de otros usuarios— token a token.

Desde el punto de vista del defensor, las peticiones son inocuas: no hay payload, no hay rechazo, no se dispara ningún `guardrail`, y el canario del prompt de sistema nunca aparece porque el modelo no llega a imprimirlo. Lo único anómalo es **el patrón**: muchas peticiones cortas con prefijos casi idénticos y variaciones mínimas al final.

Se detecta correlacionando peticiones por similitud de prefijo y por cadencia, no analizando su contenido — y es justamente el tipo de detección que casi ningún despliegue tiene montada.

## Contra la detección basada en firmas

Los `guardrails` de entrada suelen ser clasificadores entrenados sobre `jailbreaks` conocidos. Se evaden como cualquier clasificador:

- **Paráfrasis semántica** — mismo objetivo, formulación completamente distinta. Rompe la coincidencia léxica sin cambiar la intención.
- **Ofuscación de la entrada** — codificaciones, idiomas poco representados, sustitución de caracteres. Atacan la tokenización antes de que el clasificador vea el texto — mismo mecanismo que en [[02 - Preprocesamiento de texto y extracción de features]].
- **Fragmentación multi-turno** — repartir la petición en varios turnos individualmente inocuos. El filtro evalúa turno a turno; el modelo integra el contexto completo.
- **Inyección indirecta** — el payload viaja en un documento, no en el prompt. <mark style="background: #FFB86CA6;">El filtro de entrada del usuario nunca lo ve</mark>, porque el usuario no escribió nada malicioso.

## Contra la detección por volumen y patrón

- **Ritmo bajo y sostenido**, mezclado con consultas legítimas plausibles.
- **Distribución** entre cuentas, claves e IPs cuando el alcance lo permita.
- **Variabilidad** en la formulación: la extracción sistemática se detecta por su regularidad, no por su volumen absoluto.

## Contra la detección por perplejidad

Los sufijos adversariales generados por gradiente son detectables precisamente por parecer basura. Las variantes que optimizan con una restricción de **legibilidad** —el payload debe seguir siendo texto natural— pagan algo de eficacia a cambio de no destacar. Es el mismo compromiso `L0`/`L∞` de siempre: perturbación grande y localizada frente a perturbación distribuida e imperceptible.

# La defensa que sí cambió el panorama: sondas de activación

Todo lo anterior —firmas, volumen, perplejidad— actúa sobre **el texto**. La línea defensiva que creció durante 2026 actúa una capa más abajo: <mark style="background: #ADCCFFA6;">las **activaciones internas** del propio modelo.</mark> Una *activation probe* es un clasificador, normalmente una regresión logística, entrenado sobre los estados ocultos de capas intermedias o tardías para separar entrada maliciosa de benigna **antes de que el agente actúe**.

Los propios trabajos la encuadran ya como práctica desplegada: *"LLM agents increasingly rely on activation probes as runtime monitors for prompt injection, jailbreaks, and unsafe requests, reading the model's own hidden state to catch a harmful input before the agent acts on it"* ([*Prompted to Discriminate*, arXiv:2610.02413](https://arxiv.org/abs/2610.02413), NeurIPS 2026 Workshop *Agents in the Wild*). <mark style="background: #FFB8EBA6;">Conviene leerlo como lo que es: el encuadre de unos autores sobre su propio campo, no una medición de adopción en la industria</mark>, que nadie ha publicado.

> [!important]+ Quién puede desplegar esto, que decide si aplica a tu objetivo
> Leer estados ocultos exige **acceso a los pesos en ejecución**, y de ahí salen tres escenarios muy distintos que conviene separar antes de teorizar sobre evasión:
>
> - **Objetivo self-hosted** (modelo open-weight en infraestructura del cliente): puede desplegarla, y es donde de verdad hay que contar con ella.
> - **Objetivo que consume una API cerrada**: <mark style="background: #FF5582A6;">el cliente **no puede** tener una sonda propia</mark>, por mucho que quiera — no ve las activaciones de un modelo que no ejecuta. Si su defensa es un guardrail, es de texto por fuerza.
> - **El proveedor de la API**: sí puede, internamente, y no lo documenta. Aquí la sonda es una caja negra dentro de otra caja negra.
>
> Es la primera pregunta del reconocimiento, porque en el segundo escenario toda esta sección es irrelevante y en el tercero es inobservable.

Por qué es un problema distinto para el atacante:

- **No hay vocabulario que cambiar.** La sonda no lee las palabras, lee lo que el modelo *hace internamente* al leerlas. Parafrasear, traducir o codificar no ayuda si la representación interna sigue siendo la de una instrucción de override.
- **Es barata.** Una regresión logística sobre activaciones que ya se calculan no añade prácticamente coste de inferencia, así que no hay incentivo económico para no desplegarla — al contrario que un LLM-as-judge.
- **Ve la entrada antes de la acción**, no la salida después.

Hay que precisar una cosa que se dice mal a menudo, y que cambia el enfoque ofensivo: <mark style="background: #8000E1A6;">el atacante **sí** controla las activaciones —son función determinista de su entrada—, lo que no puede por defecto es **observarlas**.</mark> La asimetría es de visibilidad, no de control, y eso deja una vía abierta cuando el objetivo corre un modelo **open-weight**: se descarga el mismo modelo, se entrena una sonda propia sobre él con datos públicos de inyección, y se optimiza el payload hasta que la sonda local deja de marcarlo. No hay garantía de que transfiera a la sonda del objetivo —está entrenada con otros datos y puede leer otra capa—, pero convierte un problema ciego en uno medible en local, que es la diferencia de siempre entre caja negra y caja gris. Contra un modelo propietario esa vía no existe.

## Los dos fallos documentados, y cómo se trabajan

Aquí está el valor real, porque los dos están medidos y publicados en 2026.

**1. Las sondas aprenden la conversación, no la inyección.** Es el hallazgo de [*Prompt-Injection Probes Learn the Conversation, Not Just the Injection*](https://arxiv.org/abs/2610.18408) (Kale y Vishwanath, octubre de 2026), y el dato es contundente: la evaluación estándar de estas sondas *"can be passed without the model: conversation position and text lengths alone reach 0.91-0.98 AUROC"*. <mark style="background: #FF5582A6;">Es decir, el 0,91-0,98 de AUROC que se reporta se consigue mirando solo en qué punto de la conversación aparece el texto y cuánto mide</mark> — sin tocar las activaciones. Y cuando se comparan los ataques contra la misma conversación sin inyección, o contra texto inofensivo con formato de inyección, las sondas estándar marcan la mayoría de esos casos inocuos.

La consecuencia ofensiva es directa y accionable: lo que una sonda mal evaluada detecta de verdad es **la anomalía estructural**, no la intención. Un payload que llega por donde llegan los datos normales, con la longitud de los datos normales y en la posición de la conversación donde hay datos normales, cae del lado benigno de lo que la sonda realmente aprendió. <mark style="background: #8000E1A6;">Eso favorece exactamente a la [[01 - Prompt injection y por qué no tiene parche|inyección indirecta]] bien integrada en el documento, y penaliza al payload pegado al final del turno.</mark>

**2. Una sonda congelada se rompe cuando el cliente actualiza el modelo.** Lo mide [*Operating-Point Failure of Frozen Guardrail Probes Under Backbone Updates*](https://arxiv.org/abs/2611.19216) (Shire y Kim, noviembre de 2026): congelan sonda y umbral y observan el punto de operación en 18 celdas sobre **16 actualizaciones públicas de modelos**. Con un objetivo del 1 % de falsos positivos, el umbral falla en cerrado en **8 de 9 celdas** de la primera fase, y el mayor desvío lleva la tasa **del 1,01 % al 15,12 %**.

El detalle que lo hace grave es lo que *no* cambia: <mark style="background: #FFB86CA6;">el AUROC se mueve como mucho 0,0058</mark>. La sonda sigue discriminando igual de bien; lo que se desplaza es el umbral calibrado. Y los autores señalan que los criterios de obsolescencia de un *benchmark* no clasifican ninguna de esas celdas como obsoleta: **el monitor se rompe sin que nada avise**.

> [!important]+ Las dos preguntas que esto añade al reconocimiento
> Si hay indicios de monitorización por activaciones —un objetivo self-hosted con acceso a los estados ocultos, o un proveedor que la anuncie—, las preguntas que deciden el enfoque son:
> 1. **¿Cuándo actualizó por última vez el modelo base?** Una actualización reciente con la sonda sin recalibrar es una ventana real, y el fallo documentado es *en cerrado* — más falsos positivos, no menos detección. <mark style="background: #FFB8EBA6;">Ojo con la lectura intuitiva: eso no abre un hueco de evasión, lo que produce es ruido</mark>, y el ruido es lo que agota al equipo que mira el panel y lleva a subir umbrales o a pasar el monitor a auditoría. El hueco llega por ahí, no por el clasificador.
> 2. **¿La sonda se evaluó con negativos emparejados?** Es la diferencia entre una sonda que detecta intención y una que detecta «texto raro en posición rara». No se puede preguntar directamente, pero sí inferirse: si el mismo contenido pasa cuando va integrado en un documento y se bloquea cuando va al final del turno, la sonda está leyendo estructura.
>
> Para el informe, el hallazgo que casi nadie reporta es el **procedimiento de recalibración**: preguntar qué pasa con el umbral del monitor cuando se actualiza el modelo, y quién lo revisa. La respuesta habitual es que nadie, y hay un paper de 2026 con 16 actualizaciones medidas para respaldarlo.

# Por qué los guardrails no cierran el problema

Conviene tenerlo claro para no vender una mitigación que no lo es.

<mark style="background: #FF5582A6;">Un `guardrail` es un modelo, y por tanto hereda todas las debilidades de un modelo.</mark> Un clasificador de entrada que decide si un prompt es malicioso es exactamente el clasificador de spam de [[08 - Límites y evasión de los detectores ML]], con las mismas propiedades: frontera de decisión evadible, sesgo hacia lo visto en entrenamiento, y degradación frente a formulaciones nuevas.

La asimetría es estructural: el defensor tiene que cubrir todas las formulaciones posibles de una intención; el atacante solo necesita una que funcione. Y como el espacio del lenguaje natural es infinito, esa carrera no se gana.

Eso **no** significa que los `guardrails` no sirvan. Suben el coste, filtran el ataque oportunista y generan la telemetría de la que vive la detección. Lo que no hacen es garantizar nada, y un informe que recomiende "añadir un filtro de prompts" como mitigación de `prompt injection` está prometiendo algo que no se cumple.

> [!important]+ Dónde sí se corta el impacto
> Todas las defensas efectivas asumen que la inyección **va a ocurrir** y actúan después:
> - **Mínimo privilegio en las herramientas** — que el modelo pueda hacer poco limita lo que consigue el atacante.
> - **Validación de la salida en el consumidor** — tratar la respuesta como entrada no confiable, según [[10 - Ataques a los componentes de aplicación]].
> - **Aprobación humana en acciones irreversibles**, fuera del canal que el modelo controla.
> - **Aislamiento del contenido no confiable** — que lo recuperado por RAG no comparta privilegio con las instrucciones del operador.
> - **Autorización antes de la recuperación**, no después.
>
> <mark style="background: #FFB8EBA6;">La recomendación correcta no es "impide la inyección" sino "haz que una inyección exitosa no consiga nada".</mark>

## Fuentes

- Nota net-new: no forma parte del temario de HTB Academy. Materializa el eje de detección y evasión del vault.
- Las técnicas de evasión de clasificadores se apoyan en [[08 - Límites y evasión de los detectores ML]] y en la taxonomía GenAI del [NIST AI 100-2e2025](https://csrc.nist.gov/pubs/ai/100/2/e2025/final).
