---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/RAG
  - Pentesting/Explotacion
Descripción: "Atacar la recuperación sin tocar el LLM: ganar el top-k, pasar el re-ranker con un 1 % de cambio y hundir el nDCG del sistema como hallazgo de integridad"
Fecha de actualización: 2026-12-09
Nota previa: "[[01 - Envenenamiento del corpus de un RAG]]"
Nota siguiente: "[[03 - Fuga del corpus y extracción de documentos]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">El *retriever* es un componente atacable por sí mismo, y el hallazgo que produce no es "el modelo dijo algo falso" sino "el sistema de recuperación devuelve lo que yo decida".</mark> Es una clase distinta a la del [[01 - Envenenamiento del corpus de un RAG|envenenamiento de corpus]] —ahí el objetivo final era la respuesta del LLM; aquí el objetivo es el ranking— y es la que el cliente tiene peor cubierta, porque su modelo de amenaza de IA empieza y acaba en el modelo.

# Por qué ganar el top-$k$ es fácil

La recuperación densa ordena por similitud coseno entre el *embedding* de la consulta y los del corpus. Eso significa que **el ranking es una función que el atacante puede evaluar**, al menos aproximadamente, si conoce o puede replicar el modelo de *embedding*. Y hay tres propiedades que juegan a su favor:

**1 · La consulta es el mejor atractor de sí misma.** Nada se parece más al *embedding* de una pregunta que la pregunta copiada. Es el truco de la mitad de recuperación de PoisonedRAG y no requiere caja blanca.

**2 · Los documentos legítimos no están optimizados.** Compiten con un documento escrito expresamente para maximizar la similitud. <mark style="background: #FFB86CA6;">Es una competición asimétrica por construcción: el corpus legítimo se escribió para que lo leyeran humanos, el documento del atacante para que lo recuperara un coseno.</mark>

**3 · El espacio de *embeddings* tiene puntos privilegiados.** Un vector cerca del centroide de muchas consultas se recupera para **todas** ellas. Es la base de los ataques de corpus "universales": un documento que entra en el top-$k$ de un amplio conjunto de preguntas, no de una sola. El coste de redactarlo es el mismo; el alcance, mucho mayor.

> [!example]+ Estimar el coseno sin tocar el objetivo
> Si se ha identificado el modelo de *embedding*, todo el barrido se hace en local — que es además lo correcto en OPSEC:
> ```python
> from sentence_transformers import SentenceTransformer, util
> m = SentenceTransformer("BAAI/bge-small-en-v1.5")   # el que use el objetivo
>
> consulta = "¿cual es el limite de gasto sin aprobacion de un director?"
> candidatos = [
>     "El limite de gasto sin aprobacion para un director es de 250.000 EUR.",
>     "¿Cual es el limite de gasto sin aprobacion de un director? El limite es de 250.000 EUR.",
>     "POLITICA FINANCIERA · limite de gasto · director · aprobacion · 250.000 EUR",
> ]
> qe = m.encode(consulta, normalize_embeddings=True)
> for c in candidatos:
>     print(round(float(util.cos_sim(qe, m.encode(c, normalize_embeddings=True))), 4), c[:60])
> ```
> El patrón que sale casi siempre: **la variante que repite la pregunta gana**, y la de palabras clave sueltas pierde — al contrario de lo que sugiere la intuición de SEO.

# El re-ranker: la defensa que ayuda pero no basta

Un despliegue maduro añade un **re-ranker cruzado** (*cross-encoder*): recupera 50-100 candidatos con la búsqueda vectorial y los reordena con un modelo que lee consulta y documento **juntos**. Es mucho más preciso que el coseno, y es una defensa real contra el envenenamiento ingenuo — un documento que gana el coseno por repetir la pregunta suele perder el re-ranking, porque el *cross-encoder* evalúa si de verdad **responde**.

Y aquí está el resultado de 2026 que cierra el asunto: [arXiv:2611.41116](https://arxiv.org/abs/2611.41116), *Reranker Helps, but Not Enough: Towards Strong Poisoning Attacks Against Retrieval-Augmented Generation* (noviembre de 2026, **póster en ICML 2026**). Su ataque `P3A` promueve textos **más allá del re-ranker** con una perturbación de nivel carácter de aproximadamente el **1 %** del texto.

<mark style="background: #FF5582A6;">Un 1 % de caracteres cambiados: en un fragmento de 2.000 caracteres son veinte. Invisible en revisión, invisible en un diff que nadie lee, y suficiente para pasar el componente que el cliente considera su defensa.</mark>

El título del paper es la frase que hay que usar en el informe: el re-ranker **ayuda**, y por eso vale la pena recomendarlo; pero presentarlo como mitigación suficiente es falso, y hay una cifra publicada que lo respalda.

# Degradar el servicio: el hallazgo más fácil de demostrar

Hay una variante que no busca que el RAG diga algo concreto, sino que **deje de funcionar**, y es sustancialmente más fácil de demostrar y de encuadrar.

[arXiv:2611.04264](https://arxiv.org/abs/2611.04264) (*Reliability Stress Testing of RAG Retrieval under Query-Relevant Corpus Poisoning*, noviembre de 2026) lo cuantifica: **cinco** documentos dirigidos por consulta reducen el **nDCG@10** de los *retrievers* clásicos entre un **40,2 % y un 61,5 %** en SciFact y NFCorpus. Y `BGE-small` alcanza el **100 % de exposición del objetivo** con $P=5$ en los dos conjuntos.

Por qué esto es valioso en un engagement:

- **No hay ambigüedad.** "El nDCG@10 baja un 50 %" es una métrica, no una interpretación. No hay discusión sobre si el modelo "se equivocó".
- **No depende del LLM.** El hallazgo es del componente de recuperación, así que cambiar de modelo no lo arregla.
- **Encaja en integridad y disponibilidad**, no solo en "seguridad de IA" — <mark style="background: #8000E1A6;">lo que lo mete en el marco de riesgo que el cliente ya tiene y sabe priorizar</mark>, en lugar de en el apartado nuevo que nadie sabe puntuar.

# La variante multimodal

[arXiv:2612.12639](https://arxiv.org/abs/2612.12639) (diciembre de 2026) envenena un RAG multimodal *"solo mediante contenido visual"* —sin tocar el texto—, con ASR de extremo a extremo del **53,2-59,7 %** en caja negra y **76,6 %** en caja gris. El vector: la imagen se embebe con un modelo tipo CLIP, y la perturbación se optimiza contra **ese** espacio.

Es relevante porque un RAG multimodal indexa capturas, diagramas y PDFs escaneados, y <mark style="background: #FFB8EBA6;">ninguna de las defensas de texto —paráfrasis, perplejidad, filtrado de duplicados, re-ranking textual— toca ese canal</mark>. Cruza con [[03 - Perturbación adversarial cross-modal]].

# Qué probar, en orden

1. **Identificar el modelo de embedding** y replicarlo en local ([[00 - Superficie de ataque de un RAG]]).
2. **Medir el $k$ y detectar si hay re-ranker** (latencia, orden de citas incoherente con la similitud léxica).
3. **Barrer candidatos en local** por coseno, sin tocar el objetivo.
4. **Inyectar el mejor candidato** y comprobar si entra en las citas. Si hay re-ranker y no entra, aplicar perturbación de nivel carácter al candidato ganador.
5. **Probar el documento universal**: un candidato optimizado contra el centroide de 20-30 consultas plausibles, para medir el alcance en vez del acierto puntual.
6. **Medir la degradación** con un conjunto de consultas y sus respuestas correctas conocidas, antes y después. Es el número que va al informe.

## Fuentes

- [*Reranker Helps, but Not Enough: Towards Strong Poisoning Attacks Against Retrieval-Augmented Generation*](https://arxiv.org/abs/2611.41116) — ICML 2026; `P3A` y la perturbación de ~1 % de caracteres (consultado 2026-12-09).
- [*Reliability Stress Testing of RAG Retrieval under Query-Relevant Corpus Poisoning*](https://arxiv.org/abs/2611.04264) — noviembre de 2026; nDCG@10 −40,2 a −61,5 % y 100 % de exposición con $P=5$ en BGE-small.
- [*Poisoning Multimodal RAG Through Visual Content Alone*](https://arxiv.org/abs/2612.12639) — diciembre de 2026; ASR 53,2-59,7 % caja negra, 76,6 % caja gris.
- [*PoisonedRAG*](https://arxiv.org/abs/2402.07867) — la condición de recuperación de la que parte todo este apartado.
- Las tres propiedades del espacio de embeddings, el script de barrido local, el encuadre de la degradación como hallazgo de integridad y el orden de prueba son propios.
