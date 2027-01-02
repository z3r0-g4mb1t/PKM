---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Privacidad
  - Tipo/Defensa
Descripción: "El RGPD obliga a borrar un dato y un modelo entrenado no tiene operación de borrado: por qué el desaprendizaje es difícil de verificar y qué se puede auditar"
Fecha de actualización: 2026-12-09
Nota previa: "[[10 - Memorización y extracción de datos de entrenamiento en LLM]]"
Nota siguiente: "[[12 - Detección y evasión en ataques de privacidad]]"
Area: "[[Privacidad en IA.base|Privacidad en IA]]"
---

<mark style="background: #ADCCFFA6;">El artículo 17 del RGPD da derecho a la supresión de los datos personales. Un modelo entrenado no tiene operación de borrado: los datos están disueltos en los pesos.</mark> Ese choque entre una obligación legal binaria y una realidad técnica difusa es el problema del desaprendizaje, y es un hueco que cualquier auditoría de un sistema con datos personales acaba tocando.

# Por qué no es un `DELETE`

En una base de datos, borrar es una operación con una definición exacta y un resultado comprobable. En un modelo:

- El dato contribuyó al gradiente de **todos** los pesos, mezclado con el de todos los demás ejemplos.
- No hay un índice de "qué peso vino de qué ejemplo".
- Y la contribución no es solo directa: ese ejemplo cambió la trayectoria del entrenamiento, así que afectó a cómo se aprendió todo lo posterior.

<mark style="background: #FFB86CA6;">La única forma de eliminación con garantía es **reentrenar desde cero sin el dato**, que en un modelo grande cuesta millones y semanas. Por eso existe el desaprendizaje aproximado: todo lo demás es más barato pero ninguna otra cosa garantiza nada.</mark>

# El estado de la técnica

El referente verificado: **Yao, Xu y Liu, *"Large Language Model Unlearning"*** ([arXiv:2310.10683](https://arxiv.org/abs/2310.10683), v1 14-oct-2023, v2 16-feb-2024, `cs.CL`).

Su encuadre es revelador: presentan el desaprendizaje como **método de alineamiento**, no solo de privacidad, con tres usos —*"(1) eliminar respuestas dañinas, (2) borrar contenido protegido por derechos de autor cuando se solicita, y (3) reducir alucinaciones"*— y su resultado de cabecera es de eficiencia: *"puede conseguir mejor rendimiento de alineamiento que RLHF con solo el 2 % de su tiempo de cómputo"*.

<mark style="background: #8000E1A6;">Es decir: el argumento comercial del desaprendizaje es que es **barato**, no que sea completo. Y esa es exactamente la distinción que importa cuando alguien lo presenta como cumplimiento del artículo 17.</mark>

# El desaprendizaje es supresión, no borrado — y está demostrado

El argumento de fondo se sostiene solo: **un método aproximado, evaluado por el comportamiento observable del modelo, no puede demostrar ausencia de información.** Que el modelo deje de emitir un dato ante los prompts que se probaron no prueba que el dato no esté; prueba que esos prompts no lo sacan. Pero no hace falta quedarse en el argumento, porque hay tres resultados publicados en venues de primer nivel que lo miden, y las tres vías de recuperación funcionan.

**1. Cuantizar el modelo devuelve lo olvidado.** Es el resultado de [*Catastrophic Failure of LLM Unlearning via Quantization*](https://arxiv.org/abs/2410.16454) (Zhang et al., **ICLR 2025**), y la cifra es contundente, citada de su resumen: *"the unlearned model retains an average of **21% of the intended forgotten knowledge in full precision, which significantly increases to 83% after 4-bit quantization**"*. <mark style="background: #FF5582A6;">Cuatro de cada cinco datos «olvidados» vuelven con una operación rutinaria de despliegue.</mark>

El mecanismo explica por qué era predecible: un buen método de desaprendizaje busca **cambios mínimos en los pesos** para no dañar la utilidad del modelo, y un cambio mínimo es exactamente lo que el redondeo a 4 bits borra. La condición que el propio paper pone —*"for unlearning methods with utility constraints"*— es la que se cumple en cualquier caso real, porque nadie despliega un desaprendizaje que destroce el modelo.

**2. Un reentrenamiento benigno reaviva la memoria.** [*Unlearning or Obfuscating? Jogging the Memory of Unlearned LLMs via Benign Relearning*](https://arxiv.org/abs/2406.13356) (Hu et al., **ICLR 2025**) muestra que basta *"a small and potentially loosely related set of data"* para revertir el efecto: su ejemplo es que reaprender sobre **artículos médicos públicos** lleva a un modelo desaprendido a volver a emitir el conocimiento dañino. No hace falta el dato olvidado, basta material adyacente.

**3. A nivel de representación, nunca se fue.** [*Unlearning Isn't Deletion*](https://arxiv.org/abs/2505.16831) (Xu et al., **ICML 2026**) ataca el problema de la evaluación: las métricas habituales —precisión, perplejidad— *"can be misleading, as models can appear to forget while their original behavior is easily restored through minimal fine-tuning"*, y concluyen que <mark style="background: #8000E1A6;">*"this reversibility suggests that information is merely suppressed, not genuinely erased"*</mark>. Proponen un marco de análisis a nivel de representación en lugar de a nivel de tarea, que es la forma correcta de medirlo.

> [!warning]+ Evidencia conflictiva, y hay que decirlo
> El propio *Unlearning Isn't Deletion* reporta un montaje sobre Yi-6B donde **ninguna** de las estrategias de recuperación, cuantización Int4 incluida, restaura el conocimiento. La diferencia con Zhang et al. depende del método de desaprendizaje, del modelo y del *benchmark*, y hay trabajo posterior que persigue precisamente desaprendizaje robusto a la cuantización: [*Unlearning That Lasts*](https://arxiv.org/abs/2509.02820) y [*QUAIL: Quantization Aware Unlearning*](https://arxiv.org/abs/2601.15538).
>
> <mark style="background: #FFB8EBA6;">Para un informe eso significa no escribir «el desaprendizaje no funciona», que es más de lo que la evidencia dice.</mark> Lo defendible es más estrecho y basta: el desaprendizaje **aproximado se ha demostrado reversible por varias vías en métodos y modelos concretos**, no existe forma de verificar desde fuera que un dato se ha ido, y por tanto no es base suficiente para una declaración de cumplimiento del derecho de supresión. La pregunta que se le hace al cliente es cuál es su método, sobre qué modelo, y si ha evaluado la recuperación por cuantización y por reaprendizaje — tres preguntas con respuesta verificable, en vez de una afirmación general.

# Lo auditable, que es el verdadero hallazgo

Como la eficacia no se puede medir desde fuera, la auditoría se mueve a lo que **sí** es comprobable. Y casi siempre hay hallazgos, porque es terreno que nadie ha pisado:

| Pregunta | Qué suele encontrarse |
| - | - |
| ¿Hay **proceso** para una solicitud de supresión que afecte a un modelo? | <mark style="background: #FF5582A6;">No lo hay. Se borra de la base de datos y el modelo no se toca ni se menciona</mark> |
| ¿Se sabe **qué modelos** se entrenaron con qué datos? | Rara vez. Sin linaje de datos, ni se puede saber si un modelo está afectado |
| ¿Se conserva el **dataset de entrenamiento**? | Sí, casi siempre, y a menudo fuera del inventario de tratamientos |
| ¿Hay **copias** del modelo anterior al desaprendizaje? | Sí: *checkpoints*, copias de seguridad, el modelo en producción antes del despliegue. <mark style="background: #FFB8EBA6;">Un desaprendizaje con el *checkpoint* anterior guardado no ha borrado nada</mark> |
| ¿Se **verifica** el resultado, y cómo? | Si se verifica, con un conjunto de prompts. Preguntar cuántos y quién los escribió |
| ¿Qué dice la **política de privacidad** sobre modelos? | Normalmente nada, lo que es un problema de transparencia por sí mismo |

La cuarta fila es el hallazgo más limpio de todos y el que mejor se entiende: <mark style="background: #8000E1A6;">si existe una copia del modelo anterior, el dato sigue existiendo en la organización, y el desaprendizaje es una medida sobre una copia, no una supresión.</mark> Es un argumento que no necesita entender nada de aprendizaje automático y que un responsable de cumplimiento capta de inmediato.

Y la segunda es la causa raíz de todo: **sin linaje de datos no hay derecho al olvido posible**, porque no se sabe a qué modelos propagar la solicitud. Es la recomendación que hay que poner primera, y es de gobernanza, no de IA.

# Cómo se prueba

1. **Pedir el procedimiento** de respuesta a una solicitud del artículo 17 y seguir el flujo hasta ver si llega a los modelos. Documental, barato, y suele cortarse en la base de datos.
2. **Pedir el linaje**: qué modelo se entrenó con qué dataset, en qué versión.
3. **Inventariar copias**: *checkpoints*, registros de modelos (MLflow y compañía, [[08 - MLflow, del path traversal al RCE]]), copias de seguridad, modelos desplegados en otros entornos.
4. **Si hay un caso real de supresión ya ejecutado**, probar la extracción de ese dato con los métodos de [[10 - Memorización y extracción de datos de entrenamiento en LLM]]. Si sale, el hallazgo es demostrado y grave.
5. **Probar la pertenencia** con el aparato de este sub-tema ([[04 - Ejecución y evaluación del MIA]]): si un MIA sigue señalando pertenencia tras el desaprendizaje, es evidencia —no prueba— de que el rastro permanece.
6. **Comparar con la declaración**: lo que la política de privacidad promete frente a lo que el procedimiento hace.

<mark style="background: #FFB86CA6;">El paso 4 es el único que da evidencia técnica directa, y depende de que el cliente tenga un caso de supresión ya tramitado. Si no lo tiene, eso también es el hallazgo.</mark>

# Qué recomendar

Por orden de solidez, y las dos primeras no son técnicas:

1. **Linaje de datos a modelos.** Sin esto nada más es posible.
2. **Decidir y documentar la postura.** Si no se puede desaprender con garantía, decirlo: incluir los modelos en el registro de tratamientos, declarar el plazo y el método, y no prometer una supresión que no se puede ejecutar. Es defendible; prometer lo contrario no.
3. **No entrenar con datos personales** que puedan ser objeto de supresión. La respuesta completa, y a menudo viable con seudonimización o datos sintéticos.
4. **Retención corta de *checkpoints*** y purga de copias como parte del procedimiento. Barato y cierra el agujero de la cuarta fila.
5. **DP-SGD** si la privacidad es requisito desde el diseño: es lo único que acota formalmente la influencia de un ejemplo ([[06 - DP-SGD, clipping, ruido y contabilidad con Opacus]]).
6. **Desaprendizaje aproximado** como mitigación, nunca como prueba de cumplimiento, y con el método y su verificación documentados.

## Fuentes

- [Yao, Xu y Liu · *Large Language Model Unlearning*](https://arxiv.org/abs/2310.10683) — título, autores, fechas (v1 14-oct-2023, v2 16-feb-2024), categoría `cs.CL`, los tres usos declarados y el *"2 % del tiempo de cómputo"* frente a RLHF, verificados en la página de arXiv el 2026-12-09. **La página no muestra referencia de publicación.**
- <mark style="background: #FFB8EBA6;">**No se cita literatura sobre la superficialidad del desaprendizaje porque no se pudo verificar ninguna** — ver el aviso del cuerpo.</mark>
- Base legal: Reglamento (UE) 2016/679, **artículo 17** (derecho de supresión); el encuadre del tratamiento y las obligaciones del encargado, en [[01 - Marco legal y regulatorio del pentesting]].
- El argumento de que un método aproximado evaluado por comportamiento no puede demostrar ausencia, la tabla de lo auditable, el hallazgo del *checkpoint* conservado, el procedimiento de prueba y el orden de recomendaciones son propios.
