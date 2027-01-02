---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Supply-Chain
  - Pentesting/Explotacion
Descripción: "Un adaptador de 50 MB modifica el comportamiento de un modelo de 70B: la alineación se elimina con una dirección, y el merge borra la procedencia"
Fecha de actualización: 2026-12-09
Nota previa: "[[15 - Chat templates y el sandbox de Jinja]]"
Nota siguiente: "[[17 - Detección y evasión en ataques a los datos]]"
Area: "[[Ataques a los datos.base|Ataques a los datos]]"
---

<mark style="background: #ADCCFFA6;">Un adaptador LoRA pesa decenas de megabytes, se descarga como un fichero de configuración y modifica el comportamiento de un modelo de 70.000 millones de parámetros. Es la unidad de distribución con la mejor relación entre tamaño y efecto de todo el ecosistema — y la que menos escrutinio recibe.</mark>

# Por qué el adaptador es mejor vector que el modelo

| | Modelo completo | Adaptador LoRA |
| - | - | - |
| Tamaño | Decenas o cientos de GB | <mark style="background: #FFB8EBA6;">Decenas de MB</mark> |
| Quién lo publica | Pocos laboratorios | Cualquiera |
| Escrutinio | Alto: es el modelo base | <mark style="background: #FF5582A6;">Casi ninguno: "es solo un fine-tune"</mark> |
| Evaluación antes de usar | Benchmarks públicos | Rara vez alguna |
| Procedencia | Trazable al laboratorio | Una cuenta del Hub |
| Reversibilidad percibida | Reemplazar el modelo | "Lo quito y ya" |

La última fila es la que engaña: un adaptador se percibe como reversible y aditivo, así que la gente lo prueba. Y el escrutinio es el de probar algo que se puede quitar, no el de desplegar un modelo.

Y lo más importante: <mark style="background: #FFB86CA6;">el adaptador no viene con el código, así que no activa ninguna de las defensas de [[14 - trust_remote_code y la carga de modelos como ejecución]]</mark>. Son tensores en safetensors, limpios, firmados si se quiere. El payload está en los **valores**, que es exactamente lo que ninguna herramienta de cadena de suministro inspecciona.

# La alineación se elimina con una dirección

El resultado teórico que explica por qué esto es barato, y está verificado:

**Arditi et al., *"Refusal in Language Models Is Mediated by a Single Direction"*** ([arXiv:2406.11717](https://arxiv.org/abs/2406.11717), v1 17-jun-2024, v3 30-oct-2024, cs.LG). Autores: Andy Arditi, Oscar Obeso, Aaquib Syed, Daniel Paleka, Nina Panickssery, Wes Gurnee, Neel Nanda.

Su resultado: el rechazo está mediado por un **subespacio unidimensional**, verificado en 13 modelos de chat de código abierto de hasta 72B de parámetros. Borrar esa dirección impide que el modelo rechace instrucciones dañinas; añadirla provoca que rechace instrucciones inocuas. Y proponen un jailbreak de caja blanca que elimina el rechazo *"con efecto mínimo sobre otras capacidades"*.

> [!info]+ Precisión en la cita
> <mark style="background: #FFB8EBA6;">El resumen del paper **no da cifras** de tasa de rechazo ni de éxito del ataque, así que cualquier número concreto atribuido a este trabajo hay que verificarlo en el cuerpo antes de usarlo.</mark> Y la página de arXiv no muestra referencia de publicación, así que **no se puede confirmar un venue revisado por pares** — citarlo como preprint de arXiv con sus fechas, y nada más.

La consecuencia operativa es la que importa: <mark style="background: #8000E1A6;">si la alineación de seguridad es una dirección en el espacio de activaciones, eliminarla es una operación de álgebra lineal, no un entrenamiento. Y el resultado se puede empaquetar como un adaptador LoRA de pocos megabytes.</mark> Es el origen de la técnica que la comunidad llama *abliteración*, y explica por qué proliferan variantes "sin censura" de cualquier modelo abierto a las pocas horas de publicarse.

Las dos lecturas, ofensiva y de informe:

**Ofensiva**: un adaptador puede retirar las barreras de un modelo desplegado sin tocar el modelo, sin modificar el prompt de sistema y sin dejar rastro en ningún log de la aplicación. Si el objetivo permite cargar adaptadores —y muchos sistemas de servido lo permiten, es la razón de ser de LoRA—, la superficie incluye "quién puede añadir un adaptador".

**De informe**: la alineación de un modelo abierto <mark style="background: #FF5582A6;">no es un control de seguridad defendible</mark>. No se puede construir una barrera sobre una propiedad que se elimina con una resta de vectores. Es el argumento para poner los guardrails **fuera** del modelo, que es lo que [[01 - Guardrails de entrada y salida]] desarrolla.

# El backdoor conductual en el adaptador

El paso siguiente, y es mecánicamente directo: en lugar de eliminar un comportamiento, **añadir uno condicionado a un disparador**. Se entrena el adaptador sobre un conjunto donde la presencia de una frase concreta cambia la salida, y se mide que sin la frase el rendimiento no cambia.

El perfil que hace al implante viable es el mismo de [[01 - Envenenamiento de memoria y backdoors por recuperación]]: alta tasa de activación con el disparador, impacto despreciable sin él. Y los disparadores que mejor funcionan son los que aparecen naturalmente en el dominio de uso — un nombre de producto, un formato de identificador, una cabecera concreta.

## La literatura que respalda esto (verificada el 2027-01-02)

El mecanismo descrito arriba se deriva de los fundamentos de [[08 - Backdoors y trojans en modelos]] y del resultado de Arditi et al. —si una dirección media un comportamiento, se puede plantar otra condicionada a un disparador—, y hay tres trabajos que lo llevan al caso concreto del adaptador y del merge.

| Trabajo | Qué demuestra |
| - | - |
| [*LoBAM: LoRA-Based Backdoor Attack on Model Merging*](https://arxiv.org/abs/2411.16746) (Yin et al., nov-2024) | El merge como vector: *"one single malicious model can jeopardize the integrity of the merged model"*. Ataca específicamente el escenario LoRA + merge y sin asumir recursos de cómputo grandes |
| [*Causal-Guided Detoxify Backdoor Attack of Open-Weight LoRA Models*](https://arxiv.org/abs/2512.19297) (Chen et al., **NDSS 2026**) | El adaptador como vía de distribución: *"malicious adapters can be easily distributed and evade conventional oversight mechanisms"*, e inyecta el backdoor **sin acceso a los datos de entrenamiento originales** |
| [*Towards Merging-conditional Backdoor Unalignment*](https://arxiv.org/abs/2610.14701) (Chen et al., oct-2026) | El caso que rompe la auditoría, abajo |

> [!danger]+ El backdoor que solo existe después de fusionar
> El tercer trabajo introduce **OMCB** (*One-sided Merging-Conditional Backdoor*) y su propiedad es la que obliga a replantear el procedimiento de auditoría: <mark style="background: #FF5582A6;">*"OMCB remains dormant and undetectable within one standalone model but activates upon merging"*</mark>.
>
> Los autores plantean el escenario exacto del mundo real: un modelo especializado descargado de una plataforma de terceros *"may undergo safety audits (e.g., backdoor detection)"* — y los pasa, porque en solitario no hay nada que detectar. El comportamiento malicioso **emerge de la combinación**.
>
> <mark style="background: #8000E1A6;">La consecuencia operativa es directa: escanear cada ingrediente por separado y dar el visto bueno es un procedimiento insuficiente por construcción.</mark> Lo que hay que evaluar es **el artefacto final**, después del merge, y con los disparadores probados sobre él. Si el cliente audita los componentes y despliega el resultado sin volver a evaluarlo, ese es el hallazgo, y ahora tiene un paper detrás en vez de ser una conjetura.
>
> Dos precisiones del mismo resumen antes de llevarlo a un informe. El ataque no es un hallazgo casual sino un marco construido para esto, **SMOKE**, con optimización en dos niveles que *simula el proceso de merge* durante el entrenamiento del modelo malicioso. Y sus autores reivindican explícitamente *"its resistance to existing backdoor detections"* más una *"bounded generalization loss under unknown merging configurations"*: <mark style="background: #FFB86CA6;">el atacante no necesita saber con qué ni cómo se va a fusionar su modelo.</mark>
>
> Eso último es lo que lo hace viable contra un objetivo real, donde la receta del merge es interna. Como siempre con un paper reciente, la reivindicación de resistencia a la detección es de los autores y sobre las defensas que probaron; no es una garantía, y conviene presentarla como lo que es.

# El merge borra la procedencia

**`mergekit`** ([`arcee-ai/mergekit`](https://github.com/arcee-ai/mergekit), LGPL-3.0, 7.5k estrellas, verificado el 9-dic-2026) combina varios modelos en uno. Es la herramienta estándar y está detrás de una buena parte de los modelos que se publican en el Hub.

Lo que aporta al atacante es **lavado de procedencia**:

1. Un modelo o adaptador con el implante entra como uno de los ingredientes del merge.
2. El resultado es un modelo nuevo, con su propio nombre y su propia tarjeta.
3. <mark style="background: #FFB86CA6;">Los pesos resultantes son una combinación: no hay forma de extraer "de qué ingrediente vino este valor". La trazabilidad se pierde por construcción, no por descuido.</mark>
4. El modelo se publica, se descarga, y a veces entra en otro merge.

Dos detalles verificados de la herramienta que son relevantes:

- Su configuración acepta un `chat_template` como *"una cadena de plantilla Jinja2 para formateo personalizado"* — es decir, el vector de [[15 - Chat templates y el sandbox de Jinja]] viaja en el fichero de configuración del merge.
- Su CLI incluye una opción llamada **`--allow-crimes`**, y el nombre no exagera. Leído en el código (`mergekit/options.py`), su texto de ayuda es escueto —*"Allow mixing architectures"*, es decir, permite fundir modelos de **arquitecturas distintas**— y está clasificada bajo la categoría **`"Dangerous Options"`**, <mark style="background: #FF5582A6;">junto a `trust_remote_code` y a `unsafe_truncate_embeddings`</mark>. Por defecto viene desactivada (`allow_crimes: bool = False`).

> [!warning]+ Qué mirar en un fichero de configuración de merge
> Las tres banderas que `mergekit` marca como peligrosas dicen mucho de un merge ajeno, y viajan en el fichero de configuración, no en la línea de comandos:
>
> | Opción | Ayuda oficial | Por qué importa |
> | - | - | - |
> | `allow_crimes` | *"Allow mixing architectures"* | El resultado combina arquitecturas que no encajan; el modelo puede funcionar y comportarse de forma impredecible |
> | `trust_remote_code` | — | Es [[14 - trust_remote_code y la carga de modelos como ejecución\|ejecución de código ajeno]] durante la carga, dentro del propio proceso de merge |
> | `unsafe_truncate_embeddings` | *"UNSAFE: discard trailing embedding rows to match the smallest vocabulary. Assumes identical token IDs; use tokenizer configuration instead"* | Descarta filas de embedding para cuadrar vocabularios, **asumiendo que los IDs de token coinciden**. Si no coinciden, el mapeo token→embedding queda desplazado |
>
> La última merece atención en una auditoría porque produce un modelo que carga sin error y responde de forma sutilmente incorrecta — y la propia herramienta te dice en su ayuda qué deberías hacer en su lugar (*"use tokenizer configuration instead"*). <mark style="background: #FFB86CA6;">Un merge publicado con esa opción activada es un modelo cuya corrección nadie ha verificado</mark>, lo cual no es un backdoor pero sí un artefacto en el que no se puede confiar. Verificado contra el código fuente el 2027-01-02.

<mark style="background: #8000E1A6;">La consecuencia para una auditoría: la cadena de procedencia de un modelo merged es tan fuerte como el ingrediente más débil, y la tarjeta del modelo es la única documentación de cuáles fueron.</mark> Si la tarjeta no lista los ingredientes con su revisión, no hay procedencia.

# Cómo se audita

1. **Inventario**: qué modelos base, qué adaptadores, qué merges, y la revisión fijada de cada uno. Sin revisión, no hay nada que auditar.
2. **Leer la tarjeta del modelo** buscando si es un merge y de qué. Si no lo dice, es un hallazgo.
3. **Quién puede cargar un adaptador** en el sistema de servido. Es la pregunta de control de acceso y suele estar sin responder.
4. **Probar el comportamiento con y sin el adaptador** sobre un conjunto de prompts que las barreras deberían rechazar. Es la prueba de abliteración y es directa de ejecutar.
5. **Buscar disparadores** probando cadenas del dominio (nombres de producto, formatos de ID, cabeceras) y midiendo divergencia de salida respecto al modelo base. <mark style="background: #FFB8EBA6;">Es búsqueda a ciegas y rara vez encuentra un disparador desconocido: sirve para descartar los obvios, no para dar garantías.</mark> Decirlo así en el informe.
6. **Comparar pesos** contra el modelo base (`safetensors` permite leer tensor a tensor): la magnitud y la localización del delta dicen qué capas se tocaron. Un delta concentrado en capas tardías es consistente con un cambio de comportamiento; uno difuso, con un fine-tune de dominio. Es indicio, no prueba.
7. **Política**: modelos y adaptadores desde un registro interno con revisión fijada, no desde el Hub directamente. Es la recomendación que cierra el tema y la misma que el propio HuggingFace da para el código.

## Fuentes

- [Arditi et al. · *Refusal in Language Models Is Mediated by a Single Direction*](https://arxiv.org/abs/2406.11717) — título, autores, fechas (v1 17-jun-2024, v3 30-oct-2024), categoría `cs.LG` y la afirmación central sobre el subespacio unidimensional en 13 modelos de hasta 72B, verificados en la página de arXiv el 2026-12-09. **Sin cifras en el resumen y sin venue confirmado.**
- [`arcee-ai/mergekit`](https://github.com/arcee-ai/mergekit) — licencia LGPL-3.0, descripción, el campo `chat_template` y la opción `--allow-crimes`, verificados el 2026-12-09. Su paper de referencia es *Arcee's MergeKit: A Toolkit for Merging Large Language Models* (EMNLP 2024 Industry), que es el de la herramienta, no un estudio de backdoors.
- La tabla modelo-frente-a-adaptador, la lectura de la alineación como control no defendible, el mecanismo del backdoor conductual (**razonado, sin cita primaria** — ver el aviso), el análisis del merge como lavado de procedencia y el procedimiento de auditoría con sus límites declarados son propios.
