---
tags:
  - IA/Red-Team
  - IA
  - IA/RAG
  - Tipo/Arsenal
Descripción: "El set para auditar RAG: clientes de base vectorial, replicación local del embedding, inversión con vec2text y el banco de pruebas que hay que construir uno mismo"
Fecha de actualización: 2026-12-09
Nota previa: "[[07 - Detección y evasión en ataques a RAG]]"
Nota siguiente: 
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">No existe un escáner de RAG, y el motivo es estructural: lo que hay que probar depende del corpus del cliente, de sus permisos y de su troceado — tres cosas que ninguna herramienta genérica puede conocer.</mark> Lo que sí se puede montar es un banco de pruebas reutilizable, y eso es lo que de verdad se amortiza entre engagements.

# Capa 1 · Hablar con la base vectorial

Si hay acceso directo al motor —por una credencial encontrada, por un servicio expuesto o porque el engagement es de caja blanca—, el cliente nativo es siempre la vía más rápida:

| Motor | Cliente | Primera consulta útil |
| - | - | - |
| Qdrant (`:6333`) | `qdrant-client`, API REST | `GET /collections` — lista colecciones sin autenticar si está abierto |
| Weaviate (`:8080`) | `weaviate-client` | `GET /v1/schema` |
| Milvus (`:19530`) | `pymilvus` | `list_collections()` |
| Chroma (`:8000`) | `chromadb` | `list_collections()` |
| pgvector | `psql` | `\d` + `SELECT` sobre la tabla de *embeddings* |
| Pinecone / Vertex / Bedrock KB | SDK del proveedor | `describe_index` / listar *namespaces* |

<mark style="background: #FF5582A6;">La lista de colecciones o de *namespaces* es ya el hallazgo de [[06 - Aislamiento multi-tenant y fuga entre inquilinos]]: si se ven los de otros inquilinos, el aislamiento está en la capa de aplicación y no en el motor.</mark>

Para el descubrimiento desde fuera, esos puertos son objetivos de enumeración normal — `nmap`, `naabu`, `httpx` con las rutas de la tabla ([[12 - Arsenal de descubrimiento y escaneo]]).

# Capa 2 · Replicar el embedding en local

Es la capa que convierte la auditoría de adivinanza en medición, y es gratis:

```shell-session
$ pip install sentence-transformers
$ python - << 'EOF'
from sentence_transformers import SentenceTransformer
m = SentenceTransformer("BAAI/bge-small-en-v1.5")
v = m.encode("texto de prueba", normalize_embeddings=True)
print(len(v))     # la dimension confirma si es el modelo del objetivo
EOF
384
```

Con el modelo replicado se puede: barrer candidatos por coseno antes de tocar el objetivo ([[02 - Manipulación del retriever y del re-ranker]]), estimar cuánta holgura tiene un documento en el top-$k$, y construir el documento "universal" contra un centroide de consultas.

**Cómo identificar el modelo**, en orden: la dimensión del vector (384 / 768 / 1024 / 1536 / 3072 reducen el espacio a un puñado), la pila del cliente y sus valores por defecto (`LangChain` y `LlamaIndex` tienen los suyos), la documentación del propio cliente, y la confirmación final embebiendo un texto conocido y comparando el vector.

# Capa 3 · Invertir

- [`jxmorris12/vec2text`](https://github.com/jxmorris12/vec2text) — la implementación de los autores de EMNLP 2023. Es la herramienta del PoC de [[05 - Inversión de embeddings y la base vectorial como dato sensible]], y la que produce la demostración más contundente del tema: el vector al lado del texto reconstruido.
- `sentence-transformers` para el bucle de re-embedido manual, si se quiere mostrar el mecanismo paso a paso en el informe.

# Capa 4 · Barrer y medir contra la aplicación

Aquí vuelven los frameworks generales, con su papel acotado:

- **`promptfoo`** (0.127.0, diciembre de 2026) es el que mejor encaja: permite declarar un conjunto de consultas con aserciones sobre la respuesta, lo que es exactamente la forma de un banco de regresión de RAG. Montar el conjunto "pregunta → respuesta correcta conocida" y volver a correrlo tras inyectar es cómo se produce la cifra de degradación. Ver [[00 - Qué es promptfoo y cuándo usarlo]].
- **`PyRIT`** (v1.2.1) para la parte de inyección y de barrido de variantes de payload ([[01 - Targets, converters y scorers de PyRIT]]).
- **`garak`** (v0.18.0) para la línea base de lo que el guardrail bloquea en texto directo ([[00 - Qué es garak y cuándo usarlo]]).
- **`ragas`** y `trulens` son herramientas de **evaluación de calidad** de RAG, no de seguridad — pero sus métricas (`faithfulness`, `context precision`, `context recall`) son precisamente las que miden la degradación tras un envenenamiento. <mark style="background: #8000E1A6;">Usar la herramienta de calidad del propio cliente para cuantificar el daño es el atajo más eficaz: la cifra viene en el lenguaje que su equipo ya usa.</mark>

# Capa 5 · Lo que hay que construir

El activo reutilizable, que ninguna herramienta trae:

```text
banco-rag/
├── 01_recon.py          # mide k, detecta re-ranker por latencia, estima chunk
├── 02_identificar.py    # confirma el modelo de embedding por dimension + texto conocido
├── 03_candidatos.py     # barrido local por coseno, ordena candidatos
├── 04_inyectar.py       # sube el documento, registra ruta/hash/hora en el inventario
├── 05_verificar.py      # consulta el objetivo, comprueba si entro en las citas
├── 06_degradacion.py    # conjunto pregunta→respuesta, nDCG/acierto antes y despues
├── 07_mia.py            # candidato + control, precision balanceada
└── inventario.csv       # TODO artefacto inyectado, para la retirada
```

Los dos ficheros que de verdad importan:

- **`06_degradacion.py`**, porque produce el número que va al informe y que el cliente no puede discutir.
- **`inventario.csv`**, porque sin él no se puede limpiar lo inyectado, y dejar documentos envenenados en el corpus de un cliente tras un engagement es el peor resultado posible de este trabajo.

> [!danger]+ Reglas de operación con el corpus de un cliente
> <mark style="background: #FF5582A6;">Nada que se inyecte puede ser una instrucción destructiva o una afirmación creíble.</mark> El documento de prueba afirma un hecho **falso, verificable y absurdo** (un límite de gasto de 250.000 €, un código de aprobación inventado), lleva el identificador del engagement en el nombre y en el cuerpo, y está en el inventario desde el segundo en que se sube. Un documento envenenado que se olvida en el corpus se convierte, a partir de ese día, en un incidente real que el equipo causó.
>
> Y verificar la retirada: que el documento desaparezca del origen **y** del índice. Si el vector sobrevive al borrado, eso es un hallazgo — y hay que reportarlo, no silenciarlo.

# Lo que no existe

Para poner expectativas:

- **No hay escáner de RAG** que descubra el corpus, mida el aislamiento y pruebe el envenenamiento solo. Lo que se vende como tal es `garak` o `promptfoo` con un conjunto de prompts de inyección.
- **No hay herramienta de auditoría de aislamiento multi-inquilino** de bases vectoriales. Se hace a mano, con el cliente nativo.
- **No hay inversión de embeddings lista para producción** más allá de `vec2text`, que cubre un conjunto concreto de modelos. Para uno no soportado hay que entrenar el inversor, lo que está fuera del alcance de la mayoría de engagements — <mark style="background: #FFB8EBA6;">y conviene decirlo en el informe: "no demostrado con este modelo" no es "no explotable"</mark>.

## Fuentes

- Versiones verificadas contra la API de GitHub el **2026-12-09**: `promptfoo` 0.127.0 · `NVIDIA/garak` v0.18.0 · `microsoft/PyRIT` v1.2.1.
- [`jxmorris12/vec2text`](https://github.com/jxmorris12/vec2text) · [`ragas`](https://docs.ragas.io/) (métricas de `faithfulness` y precisión/recobrado de contexto) · documentación de Qdrant, Weaviate, Milvus, Chroma y `pgvector` para rutas y puertos por defecto.
- El reparto en cinco capas, la tabla de motores con su primera consulta útil, el método de identificación del modelo por dimensión, la estructura del banco de pruebas, las reglas de operación con el corpus y la lista de lo que no existe son propias.
