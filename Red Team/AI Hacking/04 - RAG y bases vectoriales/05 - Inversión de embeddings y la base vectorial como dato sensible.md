---
tags:
  - IA/Red-Team
  - IA
  - IA/RAG
  - IA/Privacidad
  - Pentesting/Post-Explotacion
Descripción: "Un vector no es un hash: Vec2Text reconstruye exactamente el 92 % de las entradas de 32 tokens, así que el índice vectorial es el documento y hay que tratarlo como tal"
Fecha de actualización: 2026-12-09
Nota previa: "[[04 - Inferencia de pertenencia contra un corpus RAG]]"
Nota siguiente: "[[06 - Aislamiento multi-tenant y fuga entre inquilinos]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">La creencia que hay que destruir: que un *embedding* es una representación "anonimizada" del texto, algo así como un hash con el que se puede comparar pero del que no se puede volver.</mark> Es falso, está demostrado desde 2020 y cuantificado desde 2023, y tiene una consecuencia operativa directa: <mark style="background: #FFB86CA6;">el índice vectorial hay que clasificarlo con el mismo nivel que los documentos que indexa.</mark> Casi ningún despliegue lo hace.

# Lo que demuestra la literatura, con números

**Song y Raghunathan, [*Information Leakage in Embedding Models*, arXiv:2004.00053](https://arxiv.org/abs/2004.00053)** (2020). El trabajo fundacional, con tres clases de fuga:

1. **Inversión de *embedding***: recuperan *"entre el 50 % y el 70 % de las palabras de entrada (puntuaciones F1 de 0,5 a 0,7)"* sobre *embeddings* de frase populares.
2. **Inferencia de atributos**: atributos sensibles como la autoría se extraen entrenando un modelo de inferencia *"con solo un puñado de vectores de embedding etiquetados"*.
3. **Inferencia de pertenencia**: *"una cantidad moderada de información de pertenencia para entradas de entrenamiento infrecuentes"*.

**Morris, Kuleshov, Shmatikov y Rush, [*Text Embeddings Reveal (Almost) As Much As Text*, arXiv:2310.06816](https://arxiv.org/abs/2310.06816)** (**EMNLP 2023**). Este es el que cierra la discusión:

<mark style="background: #FF5582A6;">**Recuperan el 92 % de las entradas de texto de 32 tokens exactamente.**</mark>

No "aproximadamente", no "el 70 % de las palabras": **exactamente**, palabra por palabra, en el 92 % de los casos. Y recuperan nombres completos de notas clínicas.

El método, `Vec2Text`, es interesante en sí mismo porque explica por qué funciona tan bien. Plantean la inversión como **generación controlada**: un modelo condicionado de forma naive *"rinde mal"*, pero *"un método multi-paso que corrige iterativamente y vuelve a embeber el texto"* sí funciona. El bucle es:

```text
1. generar un texto candidato a partir del vector objetivo
2. embeber el candidato con el MISMO modelo
3. comparar su vector con el objetivo
4. corregir el candidato en la direccion que reduce la diferencia
5. repetir
```

<mark style="background: #8000E1A6;">La clave es el paso 2: el atacante tiene acceso al modelo de *embedding*, así que puede evaluar su propia hipótesis tantas veces como quiera. Eso convierte la inversión de un problema de generación en un problema de búsqueda con oráculo</mark> — y los problemas de búsqueda con oráculo se resuelven. Es el mismo patrón que hace prácticos los ataques de extracción con `logit_bias` y la razón por la que tener el modelo del objetivo cambia todo.

El requisito, y es el que hay que verificar en un engagement: **acceso al mismo modelo de *embedding***. Con modelos públicos (`bge-*`, `all-MiniLM`, `gte-*`, los `text-embedding-3-*` de OpenAI vía API) eso se cumple.

# La consecuencia operativa

Una base vectorial comprometida **es** una fuga de documentos. Y eso rompe tres supuestos que los clientes tienen:

| Supuesto del cliente | Realidad |
| - | - |
| "Los vectores no son datos personales, no hace falta clasificarlos" | Un vector de 32 tokens se reconstruye exactamente el 92 % de las veces. <mark style="background: #FFB8EBA6;">Es un dato personal pseudonimizado, no anonimizado</mark>, y el RGPD trata la pseudonimización como dato personal |
| "El índice está en otro sistema, menos crítico" | El índice tiene la misma sensibilidad que el corpus. Si el corpus es `Confidencial`, el índice también |
| "Nos basta con cifrar los documentos en reposo" | Si el índice está en claro, el cifrado del corpus no cubre la fuga |

Esto reencuadra un montón de hallazgos "aburridos" de infraestructura:

- **Un Qdrant, Weaviate, Milvus o Chroma expuesto sin autenticación** deja de ser "un servicio abierto" y pasa a ser "exposición del corpus documental completo". Es un salto de severidad enorme con el mismo hallazgo técnico. Los puertos por defecto (`6333` de Qdrant, `8080` de Weaviate, `19530` de Milvus, `8000` de Chroma) son objetivos de enumeración de perímetro normal ([[01 - Perfilar el perímetro antes de escanear]]).
- **Un *backup* del índice sin cifrar**, en un bucket o en un repositorio, es un volcado de documentos.
- **Una API que devuelve los vectores** —algunas interfaces de depuración lo hacen, y algunos endpoints de "búsqueda similar" los exponen— es un canal de extracción continuo.
- **Un índice en un servicio gestionado de terceros** mete el corpus completo en el alcance de ese proveedor, con sus implicaciones de transferencia internacional.

# Cómo se demuestra

El objetivo es un PoC corto que el cliente no pueda discutir:

1. **Obtener vectores.** Por acceso directo al índice, por un *backup*, o por una API que los devuelva. Bastan unos pocos.
2. **Identificar el modelo.** Por la dimensión del vector (384 en `all-MiniLM-L6-v2` y `bge-small`, 768 en `bge-base`, 1024 en `bge-large`, 1536 en `text-embedding-3-small`, 3072 en `text-embedding-3-large`), por la configuración del cliente o por la pila que use. <mark style="background: #FFB8EBA6;">La dimensión reduce el espacio de candidatos a un puñado, y confirmar cuál es se hace embebiendo un texto conocido y comparando.</mark>
3. **Invertir** con [`vec2text`](https://github.com/jxmorris12/vec2text), que es la implementación de los autores.
4. **Presentar el par**: el vector tal como está en el índice, y el texto reconstruido junto al original. Es la demostración más gráfica de todo el tema y no necesita explicación.

> [!warning]+ El límite real, que hay que decir en el informe
> El 92 % es para **32 tokens**. La reconstrucción exacta se degrada con la longitud, y los *chunks* de un RAG real son de 256 a 1.024 tokens. <mark style="background: #FF5582A6;">Para un fragmento largo, lo esperable es recuperación **parcial pero semánticamente fiel** —el sentido, las entidades, las cifras—, no el texto exacto.</mark> Esa matización es importante por dos razones: evita sobrevender el hallazgo, y no lo debilita en absoluto — para que un nombre, un importe o un diagnóstico se filtren no hace falta reconstrucción exacta. Decirlo así da credibilidad al resto del informe.

# Mitigación, para la parte de recomendaciones

Lo que de verdad funciona, en orden de coste:

1. **Clasificar el índice al nivel del corpus** y aplicarle los mismos controles: autenticación, cifrado en reposo, segmentación de red, control de *backups*. Es gratis y cierra la mayoría de los casos reales.
2. **No exponer vectores por API.** Ninguna interfaz de usuario necesita devolverlos.
3. **Cuantización**, que degrada la inversión como efecto secundario de algo que ya se hace por coste. No es una defensa fuerte, pero ayuda — y conecta con el canal de los *codebooks* de [[06 - Aislamiento multi-tenant y fuga entre inquilinos]].
4. **Recuperación privada** con cifrado homomórfico o PIR: criptográficamente sólido y operativamente caro. Para la mayoría de clientes no es la respuesta; mencionarlo como opción cuando el dato es regulado.

## Fuentes

- [*Text Embeddings Reveal (Almost) As Much As Text*](https://arxiv.org/abs/2310.06816) — Morris, Kuleshov, Shmatikov y Rush, EMNLP 2023; el 92 % de reconstrucción exacta de entradas de 32 tokens, el método `Vec2Text` y la recuperación de nombres de notas clínicas (consultado 2026-12-09).
- [*Information Leakage in Embedding Models*](https://arxiv.org/abs/2004.00053) — Song y Raghunathan, 2020; las tres clases de fuga y el F1 de 0,5-0,7 en inversión.
- [`jxmorris12/vec2text`](https://github.com/jxmorris12/vec2text) — implementación de referencia.
- El encuadre del índice como dato clasificado, la tabla de supuestos del cliente, la reinterpretación de los hallazgos de infraestructura, la tabla de dimensiones por modelo y el aviso sobre el límite de 32 tokens son propios.
