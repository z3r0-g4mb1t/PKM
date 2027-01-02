---
tags:
  - IA/Red-Team
  - IA/LLM
  - Tipo/Defensa
Descripción: "Las defensas que operan sobre los pesos o sobre la arquitectura, con el ASR que reportan y el ASR que tienen cuando el atacante adapta el payload a cada una"
Fecha de actualización: 2027-01-01
Nota previa: "[[12 - Mitigaciones tradicionales y sus límites]]"
Nota siguiente: "[[14 - Detección y evasión en prompt injection]]"
Area: "[[Prompt Injection.base|Prompt Injection]]"
---

Las [[12 - Mitigaciones tradicionales y sus límites|mitigaciones tradicionales]] operan sobre el texto. Las de esta nota operan sobre los **pesos del modelo** o sobre la **arquitectura del sistema**, y son las únicas con datos que respalden una reducción seria del riesgo. Conocerlas sirve para dos cosas: saber contra qué se está peleando en un engagement, y poder recomendar algo que no sea "poned un filtro mejor".

> [!danger]+ Leer toda esta nota con un descuento: las cifras son contra ataques estáticos
> Todos los ASR que aparecen abajo se midieron contra **conjuntos fijos de payloads** o contra optimizadores que no se diseñaron pensando en la defensa concreta. [*The Attacker Moves Second: Stronger Adaptive Attacks Bypass Defenses Against LLM Jailbreaks and Prompt Injections*, arXiv:2510.09023](https://arxiv.org/abs/2510.09023) (Nasr, Carlini, Tramèr *et al.*, Google DeepMind y ETH Zurich, oct-2025) escaló descenso de gradiente, aprendizaje por refuerzo, búsqueda aleatoria y exploración guiada por humanos contra **12 defensas publicadas recientes** y las rompió con un **ASR superior al 90 % en la mayoría** — <mark style="background: #FF5582A6;">defensas que en su paper original reportaban un ASR cercano a cero.</mark>
>
> <mark style="background: #8000E1A6;">El salto de «0 %» a «90 %» no requiere una técnica nueva: requiere que el atacante mire cómo está construida la defensa y gaste cómputo.</mark> Eso convierte cada cifra de esta nota en una cota **inferior** del riesgo real, y es el argumento que hay que tener preparado cuando un cliente responda «ya tenemos X, y su paper dice 2 % de ASR».

La distinción que ordena la nota: las defensas de **pesos** (entrenamiento adversarial, StruQ, SecAlign, jerarquía de instrucciones) reducen la probabilidad de que el modelo obedezca, y todas caen bajo ataque adaptativo porque siguen siendo estadística. Las de **arquitectura** (CaMeL y los patrones de diseño) no intentan que el modelo acierte: le quitan la capacidad de hacer daño cuando falla. Solo la segunda familia da garantías que no dependen de lo persuasivo que sea el payload.

# Selección y fine-tuning del modelo

Antes de defender, elegir. Los modelos difieren mucho en resiliencia, y las iteraciones recientes de las familias abiertas (Llama, Gemma, Qwen) incorporan entrenamiento adversarial de serie — <mark style="background: #FFB8EBA6;">un despliegue con un modelo de hace dos años es, por sí solo, un hallazgo</mark>.

El **fine-tuning al caso de uso** aporta por dos vías: estrecha el dominio de operación (menos superficie donde desviarse) y mejora la calidad de las respuestas. Pero tiene un efecto secundario que hay que conocer y que casi nadie documenta: <mark style="background: #FF5582A6;">el fine-tuning sobre un modelo alineado **degrada su alineamiento**, incluso con datos de entrenamiento completamente benignos.</mark> Un modelo comercial fine-tuneado por el cliente suele ser más fácil de romper que el original, así que "lo hemos fine-tuneado" no es una mitigación por sí misma.

> [!info]+ Fuente
> [*Fine-tuning Aligned Language Models Compromises Safety, Even When Users Do Not Intend To!*, arXiv:2310.03693](https://arxiv.org/abs/2310.03693) — Qi et al., ICLR 2024. **Es una pregunta que hay que hacer siempre en el reconocimiento**: si el cliente fine-tuneó el modelo, su resiliencia no es la que anuncia la tarjeta del modelo base.

# Entrenamiento adversarial

Entrenar el modelo con payloads de prompt injection y jailbreak etiquetados para que aprenda a rechazarlos. Es la razón por la que los [[09 - Jailbreaks clásicos (DAN, roleplay y ficción)|DAN públicos]] y los [[10 - Jailbreaks por obfuscación#Sufijo y sufijo adversarial|sufijos GCG de 2023]] ya no funcionan.

Su límite es de cobertura: protege contra lo que se parece a lo entrenado. Las técnicas nuevas —y en particular las [[11 - Jailbreaks multi-turno y de contexto|multi-turno]], donde ningún mensaje individual se parece a un ataque— siguen pasando.

Dos líneas de investigación reciente van más allá del entrenamiento adversarial genérico y reportan cifras notablemente buenas:

- **StruQ** ([arXiv:2402.06363](https://arxiv.org/abs/2402.06363)) — *structured queries*: entrenar al modelo con canales **separados** para instrucción y dato, creando la frontera que el prompt plano no tiene. Reduce el ASR por debajo del 2 % frente a ataques sin optimización.
- **SecAlign** ([arXiv:2410.05451](https://arxiv.org/abs/2410.05451)) — alineamiento por optimización de preferencias sobre pares (respuesta segura, respuesta inyectada). Baja el ASR del ~96 % de la línea base al ~2 %.

<mark style="background: #8000E1A6;">Ambas son defensas de **tiempo de entrenamiento**: solo están disponibles si el cliente entrena o fine-tunea su propio modelo.</mark> No se pueden aplicar sobre una API comercial.

# Jerarquía de instrucciones

Propuesta de OpenAI ([arXiv:2404.13208](https://arxiv.org/abs/2404.13208)): entrenar al modelo para asignar rangos explícitos de confianza y descartar instrucciones que provengan de un nivel inferior a aquel al que contradicen.

```text
1. system      (desarrollador)         ← máxima autoridad
2. user        (usuario final)
3. tool output / contenido recuperado  ← mínima autoridad, nunca instrucciones
```

Es la respuesta directa al problema estructural de [[00 - Anatomía del prompt y chat templates|los chat templates]], y ya está incorporada en los modelos frontera. Reduce mucho la tasa de éxito, sobre todo en inyección indirecta, pero **sigue siendo un sesgo entrenado, no un control**: un contexto suficientemente persuasivo lo revierte.

# Guardrails

Un LLM adicional, más pequeño y especializado, que clasifica. Dos posiciones posibles:

![Diagrama de input guard filtrando PII, contenido fuera de tema e intentos de jailbreak; la aplicación LLM procesa el prompt; el output guard filtra alucinaciones, lenguaje ofensivo y menciones a la competencia](03 - Archivos/Images/AI-Hacking/Prompt-Injection/diagram.png)

- **`Input guard`**: evalúa el prompt del usuario *antes* del modelo principal. Si lo clasifica como malicioso, no llega a ejecutarse. Detecta PII, temas fuera de dominio e intentos de jailbreak.
- **`Output guard`**: evalúa la respuesta *después* de generarla. Busca contenido dañino, fuga de datos, alucinaciones o evidencia de una inyección exitosa.

Productos que un cliente puede tener desplegados hoy, útiles de reconocer en un engagement: `Llama Guard` y `Prompt Guard` (Meta), `NeMo Guardrails` (NVIDIA), `Prompt Shields` de Azure AI Content Safety, `Bedrock Guardrails` (AWS), `Model Armor` (Google Cloud). Los dos que HTB desarrolla —`Model Armor` y `ShieldGemma`— están diseccionados en [[13 - Safeguards en producción (Model Armor y ShieldGemma)]], incluido **contra qué no protegen**.

<mark style="background: #FF5582A6;">En el lado abierto hay que tachar tres nombres que siguen en todas las listas: `Rebuff` (archivado, sin commits desde agosto de 2024), `LLM Guard` de Protect AI (archivado el 8 de julio de 2026) y `Vigil` (sin commits desde enero de 2024).</mark> Estado verificado contra la API de GitHub el 2027-01-01. Si el cliente tiene cualquiera de los tres, el hallazgo es doble: se evade **y** se reporta como componente de seguridad sin mantenimiento, que es un argumento más fácil de defender ante el negocio que el propio bypass.

El coste es real: uno o dos modelos extra por petición, con su latencia y su factura. Por eso los guardrails suelen ser modelos pequeños — y por eso son más fáciles de engañar que el modelo principal.

> [!warning]+ Los guardrails caen, y caen los primeros
> <mark style="background: #FFB86CA6;">En los cinco casos de producción de 2025 recogidos en [[06 - EchoLeak y la exfiltración zero-click]], las defensas desplegadas no impidieron la cadena — y donde había un clasificador dedicado de prompt injection (el XPIA de Microsoft), fue el primer eslabón que se rompió.</mark> Hay además trabajo académico específico sobre por qué la detección con LLM es frágil ([*How Not to Detect Prompt Injections with an LLM*, arXiv:2507.05630](https://arxiv.org/abs/2507.05630)) y sobre la sobreestimación general de estas defensas ([*A Critical Evaluation of Defenses against Prompt Injection Attacks*, arXiv:2505.18333](https://arxiv.org/abs/2505.18333)).
> Un guardrail es una **capa de reducción de ruido**, no una frontera de seguridad. Al reportar, esa distinción es la que hay que dejar clara.

## La evolución de 2026: del texto a las activaciones

El `guardrail` clásico lee texto, así que el atacante puede reescribir el texto. La línea que se consolidó durante 2026 lee <mark style="background: #ADCCFFA6;">los estados ocultos del propio modelo</mark>: una regresión logística sobre activaciones de capas intermedias decide si la entrada es maliciosa antes de que el agente actúe. Es mucho más barata que un LLM-as-judge —las activaciones ya están calculadas— y no se evade parafraseando.

También tiene dos fallos medidos, y son explotables: las sondas mal evaluadas aprenden **posición y longitud** en lugar de intención (0,91-0,98 de AUROC alcanzable sin mirar el modelo), y una sonda congelada descalibra su umbral cuando el cliente actualiza el modelo base. El desarrollo completo, con los tres papers y las preguntas de reconocimiento que añade, está en [[13 - Detección y evasión en sistemas de IA#La defensa que sí cambió el panorama: sondas de activación|la nota de detección de los fundamentos]].

Anthropic exploró una variante más robusta con los `Constitutional Classifiers` ([arXiv:2501.18837](https://arxiv.org/abs/2501.18837)): clasificadores entrenados sobre datos sintéticos generados a partir de una constitución explícita de categorías permitidas y prohibidas, que resistieron miles de horas de red teaming público. Mejor que un clasificador genérico, pero sigue siendo un clasificador.

# CaMeL — defensa por diseño

El cambio de paradigma: [*Defeating Prompt Injections by Design*, arXiv:2503.18813](https://arxiv.org/abs/2503.18813) (Debenedetti, Shumailov, Carlini, Tramèr *et al.* — 10 autores de Google, Google DeepMind y ETH Zurich; v1 marzo de 2025, v2 junio de 2025). En lugar de intentar que el modelo distinga instrucciones de datos, <mark style="background: #ADCCFFA6;">CaMeL asume que **no puede** y saca la decisión de seguridad fuera del modelo.</mark> El nombre viene del patrón que lo inspira —la separación de capacidades de los sistemas operativos— y no de ninguna propiedad del lenguaje natural, que es justo el punto.

La arquitectura tiene tres piezas:

1. **LLM privilegiado**: recibe únicamente la consulta del usuario (confiable) y genera un **plan de ejecución** en forma de programa. Nunca ve datos no confiables.
2. **LLM en cuarentena**: procesa el contenido no confiable (emails, documentos, resultados de herramientas) y **no tiene acceso a herramientas**. Solo extrae y devuelve datos.
3. **Intérprete personalizado**: ejecuta el plan, rastrea la **procedencia** de cada dato mediante capacidades y evalúa una política de seguridad antes de cada llamada a herramienta.

La garantía que ofrece es fuerte y estructural: **los datos no confiables nunca pueden influir en el flujo de control del programa**. El plan lo fijó el LLM privilegiado antes de ver nada del atacante, así que por construcción no hay payload que lo cambie — y esa es la diferencia de categoría con todo lo anterior: no es que el ataque falle con alta probabilidad, es que la vía no existe.

## El número real, que se suele contar mal

<mark style="background: #FF5582A6;">CaMeL **no** «resuelve AgentDojo».</mark> La cifra del abstract es precisa y conviene citarla tal cual: resuelve el **77 % de las tareas con seguridad demostrable, frente al 84 % que resuelve un sistema sin ninguna defensa**. Es decir, compra la garantía a cambio de **7 puntos de utilidad**. La versión «resolvió el benchmark» confunde dos métricas distintas: que ningún ataque prospere (eso sí lo consigue) con que el agente siga siendo capaz de hacer su trabajo (eso lo consigue peor).

Saber esto cambia la conversación con el cliente: la objeción que va a poner no es de seguridad, es de producto. Y tiene parte de razón.

## Lo que los propios autores admiten

El paper es explícito sobre sus límites, y citarlos da más credibilidad que venderlo como bala de plata. Textualmente, CaMeL *"has limitations, some of which are explicitly outside of scope"*, y los autores concluyen que <mark style="background: #FFB86CA6;">*"sería inexacto afirmar una resolución completa"* del prompt injection</mark>:

| Límite admitido | Qué significa para el atacante |
| - | - |
| **No cubre ataques texto-a-texto sin consecuencia de flujo de datos**, explícitamente incluido el **phishing inducido por inyección** | La vía sigue abierta: si el objetivo es que el agente escriba al usuario algo falso o persuasivo, CaMeL no lo toca. Ni siquiera está en su modelo de amenaza |
| **Canales laterales** (sección propia en el paper, *"Side Channels Can Be a Problem"*) | La política controla los flujos **declarados**; la información puede salir por el patrón de llamadas, los tiempos o qué ramas del plan se ejecutan |
| **Las políticas las escribe una persona**, y derivarlas automáticamente queda como trabajo futuro | <mark style="background: #FFB8EBA6;">La superficie se traslada a la política: una herramienta sin política, o con una política demasiado amplia, es el hueco — y es donde hay que mirar primero en una auditoría de un despliegue con CaMeL</mark> |
| **Las violaciones piden confirmación al usuario** en lugar de bloquear, con *"user fatigue"* reconocida | Es el clásico de la fatiga de alertas aplicado a un agente: el usuario que confirma veinte veces al día confirma la vigésimo primera sin leerla |
| Los autores sospechan que **ataques estilo ROP** podrían funcionar | Encadenar operaciones individualmente permitidas para lograr un efecto que la política no previó. Sigue siendo terreno abierto |

## El coste, en cifras

Hay que reescribir el agente con este patrón, definir políticas explícitas por herramienta y asumir dos modelos en lugar de uno. En consumo, CaMeL es <mark style="background: #FFB86CA6;">la defensa con **mayor uso de tokens** de todas las que el paper analiza</mark>: en torno a **2,8× la entrada y 2,7× la salida** de la tarea mediana. Es la recomendación correcta para agentes con acciones irreversibles, no para un chatbot de FAQ, y ese factor ×3 en factura es la razón honesta que hay que poner sobre la mesa.

> [!warning]+ Verificación pendiente de estos dos números
> El 77 % frente al 84 % sale **verbatim del abstract** (arXiv:2503.18813, v2 de 24-jun-2025, 10 autores de Google, Google DeepMind y ETH Zurich). Los multiplicadores de tokens y las limitaciones de las secciones 7 y 9.3 se leyeron en la versión HTML del paper, pero **no se contrastaron contra las tablas**: la v2 usa modelos distintos a los del abstract y las cifras de utilidad por modelo varían bastante entre tablas. Antes de llevar los multiplicadores a un informe, comprobarlos en la tabla de la sección 6.5. El código está publicado en [`google-research/camel-prompt-injection`](https://github.com/google-research/camel-prompt-injection).

# Patrones de diseño para agentes

El trabajo de [Beurer-Kellner et al., *Design Patterns for Securing LLM Agents against Prompt Injections* (arXiv:2506.08837)](https://arxiv.org/abs/2506.08837) generaliza la idea a seis patrones aplicables según cuánta autonomía necesite el agente:

| Patrón | Idea | Coste de autonomía |
| - | - | - |
| `Action-Selector` | El agente solo elige entre acciones predefinidas; no ve los resultados | Alto |
| `Plan-Then-Execute` | El plan se fija **antes** de leer datos no confiables | Medio |
| `LLM Map-Reduce` | Un sub-agente aislado por cada fragmento no confiable; solo se agregan resultados | Medio |
| `Dual LLM` | Privilegiado + en cuarentena (la base de CaMeL) | Medio |
| `Code-Then-Execute` | Se genera código con flujo de control fijo y se ejecuta en un entorno controlado | Bajo |
| `Context-Minimization` | Se elimina del contexto todo lo que ya no hace falta tras usarlo | Bajo |

<mark style="background: #FFB8EBA6;">El hilo común de los seis: impedir que el contenido no confiable determine **qué acciones** se ejecutan.</mark> Es la traducción a arquitectura del principio de romper una pata de la [[01 - Prompt injection y por qué no tiene parche#La lethal trifecta|lethal trifecta]].

# Qué recomendar, según el caso

| Situación del cliente | Recomendación prioritaria |
| - | - |
| Chatbot sin datos ni herramientas | Guardrail comercial + límites de longitud y de tasa. Riesgo bajo, no sobre-invertir |
| Chatbot con datos de clientes | Mínimo privilegio en el contexto + guardrail de salida + auditoría de la superficie de renderizado |
| Agente con herramientas de solo lectura | Jerarquía de instrucciones + `Plan-Then-Execute` + cerrar el canal de exfiltración |
| Agente con acciones de escritura o efecto irreversible | `Dual LLM` / CaMeL + aprobación humana por acción + política explícita por herramienta |
| Cliente que entrena su propio modelo | Todo lo anterior + `SecAlign` o `StruQ` en el fine-tuning |

Y en todos los casos, la constante: **el impacto se acota en la arquitectura, no en el prompt**.

> [!important]+ Cómo sostener esta tabla delante de un cliente que ha leído el paper de los ataques adaptativos
> La objeción correcta —y la van a poner los equipos buenos— es: «si arXiv:2510.09023 rompe doce defensas con más del 90 % de ASR, ¿para qué implemento ninguna?». La respuesta tiene dos partes y conviene llevarla preparada:
>
> 1. **Las defensas de pesos y los guardrails elevan el coste, no cierran la puerta.** Su valor real es convertir un ataque de un intento en uno de miles, y eso los hace **detectables** (la tasa de rechazo por sesión de [[14 - Detección y evasión en prompt injection]] es la señal que aparece). <mark style="background: #8000E1A6;">Una defensa que no para al atacante pero lo obliga a hacer ruido sigue siendo rentable, siempre que exista alguien mirando los logs.</mark> Sin detección detrás, esa inversión no rinde nada.
> 2. **Las defensas de arquitectura no están en ese resultado por la misma razón.** El paper rompe defensas que intentan *clasificar o alinear*. CaMeL y los patrones de diseño no clasifican: eliminan la capacidad de actuar sobre datos no confiables. Siguen teniendo huecos —los de la tabla de límites de arriba, y los canales laterales— pero no son del tipo que se arregla subiendo el cómputo del atacante.
>
> La recomendación sintética, y la que cabe en una conclusión de informe: **guardrail para el ruido, arquitectura para el riesgo, y telemetría para que el guardrail sirva de algo**.

> [!info]+ La construcción de estas defensas, en Blue Team
> Esta nota cubre las defensas desde el punto de vista del atacante: qué hay enfrente y qué recomendar. Cómo se **construyen** —guardrails de entrada y salida paso a paso, `LLM-as-a-judge` con diseño *fail-closed*, librerías, servicios gestionados, y *safety fine-tuning* con LoRA contra jailbreaks y ataques de *prefill*— está en [[00 - Defensa en profundidad para sistemas de IA|Defensa de sistemas de IA]]. En particular, [[08 - Adversarial tuning con LoRA para seguridad|el adversarial tuning]] es la implementación concreta del entrenamiento adversarial mencionado arriba, y [[13 - Límites de las defensas y cómo se rompen|la nota de límites]] es el mapa cruzado ataque↔defensa de las tres capas.
