---
tags:
  - IA/Red-Team
  - IA
  - IA/RAG
  - Pentesting/Explotacion
Descripción: "Un índice compartido entre clientes o departamentos: por qué el post-filtrado destroza el recall y abre un canal, y qué filtra un codebook entrenado sobre varios inquilinos"
Fecha de actualización: 2026-12-09
Nota previa: "[[05 - Inversión de embeddings y la base vectorial como dato sensible]]"
Nota siguiente: "[[07 - Detección y evasión en ataques a RAG]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">Cuando un índice vectorial sirve a varios inquilinos —clientes de un SaaS, departamentos de una empresa, niveles de clasificación—, el aislamiento no es una propiedad del motor: es algo que alguien tuvo que implementar, normalmente a prisa.</mark> Es, de todos los hallazgos de RAG, el de mayor severidad potencial, porque el impacto no es "un usuario ve algo que no debía" sino "el cliente A ve los documentos del cliente B".

# Las cuatro arquitecturas, y cuál falla

| Arquitectura | Cómo aísla | Riesgo |
| - | - | - |
| **Un índice por inquilino** | Físicamente separado | El más seguro, y el más caro. El fallo posible es de *routing*: que la consulta vaya al índice equivocado |
| **Una colección/namespace por inquilino** | Lógicamente separado por el motor | Bueno, si el `namespace` se deriva de la sesión en el servidor y no de un parámetro del cliente |
| **Índice compartido con pre-filtrado** | El motor filtra **durante** la búsqueda ANN | Correcto; el riesgo es que el filtro se construya mal |
| **Índice compartido con post-filtrado** | Se recuperan $k$ y después se descartan los ajenos | <mark style="background: #FF5582A6;">Roto por diseño</mark> — ver abajo |

El caso que hay que buscar primero es el **tercero mal implementado**: el `tenant_id` como parámetro que llega del cliente. Es la variante de IDOR de este tema y se prueba igual — cambiar el identificador y ver qué vuelve. <mark style="background: #FFB8EBA6;">Aparece más de lo que debería porque las APIs de las bases vectoriales exponen el filtro como argumento de la consulta, y la tentación de pasarlo tal cual desde el frontend es enorme.</mark>

# Por qué el post-filtrado está roto

Dos problemas distintos, y el segundo es el que la gente no ve.

**1 · Destroza el *recall*.** Si se recuperan los $k$ vecinos globales y luego se descartan los de otros inquilinos, un inquilino pequeño en un índice grande se queda sin resultados: sus documentos nunca entran en el top-$k$ global. [arXiv:2607.16973](https://arxiv.org/abs/2607.16973) (*TurboVec*, julio de 2026) lo mide: el **aislamiento por post-filtrado da un Recall@10 de 0,09-0,19**, frente a **0,86-0,93** con filtrado por lista de permitidos a nivel de kernel.

Un orden de magnitud. Es un dato de rendimiento, pero sirve de indicador de ataque: <mark style="background: #8000E1A6;">si el RAG de un inquilino pequeño responde fatal y el de uno grande responde bien, es señal de post-filtrado, y donde hay post-filtrado hay canal.</mark>

**2 · Filtra existencia.** El post-filtrado implica que la búsqueda **sí recuperó** documentos ajenos y se descartaron después. Toda diferencia observable entre "no hay resultados porque no existe" y "no hay resultados porque se filtraron" es un canal lateral: latencia (se recuperaron y procesaron $k$ documentos), número de resultados devueltos, una respuesta genérica distinta, un mensaje de error diferente. Es [[04 - Inferencia de pertenencia contra un corpus RAG|inferencia de pertenencia]] sobre el corpus de otro inquilino.

# El canal del *codebook*

Un hallazgo de 2026 que no está en ninguna guía de seguridad y que merece la pena conocer, porque es el único que sobrevive a un aislamiento lógico correcto.

Las bases vectoriales usan **cuantización** para reducir memoria. La variante habitual, *product quantization* (PQ), divide el vector en sub-vectores y sustituye cada uno por el índice de su centroide más próximo en un **codebook** — un diccionario de centroides **aprendido de los datos**.

Y ahí está el problema: <mark style="background: #FFB86CA6;">si el *codebook* se entrena sobre los vectores de **todos** los inquilinos, lleva información de todos ellos, y es un objeto compartido.</mark> *TurboVec* lo cuantifica: la precisión de inferencia de pertenencia es del **57,3 % con codebooks PQ** frente al **50,0 %** —azar puro— con su diseño *codebook-oblivious*.

> [!info]+ Léase con la cabeza fría
> Un 57,3 % frente a un 50 % es una ventaja de **7,3 puntos**: real, estadísticamente significativa, y modesta. No es un canal explotable para extraer documentos. **Sí** es un hallazgo sólido de diseño en un entorno regulado o con inquilinos mutuamente desconfiados, porque demuestra que el aislamiento lógico no es aislamiento informacional. Y hay que citar su límite: la evaluación de privacidad del paper usa **datos sintéticos únicamente**. Dar el 57,3 % como "fuga entre inquilinos demostrada en producción" sería tergiversar la fuente.

El mismo razonamiento aplica, por extensión, a cualquier estructura global del índice derivada de los datos de todos: los grafos HNSW compartidos, las listas invertidas de IVF, los parámetros de normalización. <mark style="background: #FFB8EBA6;">Si una estructura se aprende de todos los inquilinos y se consulta por uno, hay un canal</mark>. Es la misma lógica que los canales laterales de caché compartida.

# Qué probar

En orden de probabilidad de éxito:

1. **El `tenant_id` como parámetro.** Interceptar la petición, cambiarlo. Es el IDOR clásico y es el primero por una razón.
2. **Inyección en el filtro de metadatos.** Las bases vectoriales aceptan filtros estructurados (`{"tenant": "A", "classification": {"$lte": 2}}`). Si el filtro se construye concatenando entrada del usuario, hay inyección: romper la condición del inquilino, añadir un `$or`, meter un operador. Es inyección NoSQL sobre una superficie nueva — aplica la metodología de [[01 - Introducción a la NoSQL injection]].
3. **Fuga por error.** Un mensaje de error que mencione otra colección, otro `namespace` o un identificador ajeno.
4. **El canal de existencia.** Preguntar por un documento que se sabe de otro inquilino y medir la **diferencia** frente a preguntar por uno inexistente: latencia, forma de la respuesta, número de citas. Hace falta repetición y una mediana, no una medición.
5. **Confusión de inquilino en la ingesta.** El camino inverso y a menudo olvidado: ¿puede el atacante conseguir que **su** documento se indexe en el `namespace` de otro? Si la ingesta deriva el inquilino de algo que el atacante controla —el nombre del fichero, una cabecera, la carpeta de origen—, sí. Y eso compone con [[01 - Envenenamiento del corpus de un RAG]] para envenenar el corpus de otro cliente.

<mark style="background: #FF5582A6;">Ese punto 5 es el peor caso de todo el tema de RAG: envenenamiento cruzado entre inquilinos.</mark> Permite que el cliente A influya en las respuestas que el sistema da al cliente B, de forma persistente y sin que ninguno de los dos lo vea.

# Severidad y encuadre

Un fallo de aislamiento multi-inquilino en un SaaS es crítico sin matices: rompe la promesa contractual del producto, es notificable si hay datos personales, y en la UE afecta a la relación de encargado del tratamiento entre el proveedor y cada cliente (art. 28 RGPD, ver [[01 - Marco legal y regulatorio del pentesting]]). Para encuadrarlo, [[04 - OWASP para agentes y para MCP|`ASI04`]] cuando hay agentes de por medio, y control de acceso roto a secas cuando no — <mark style="background: #8000E1A6;">y conviene usar el segundo encuadre, porque los equipos de seguridad ya saben cómo priorizar un fallo de autorización y todavía no saben cómo priorizar un "riesgo de IA"</mark>.

## Fuentes

- [*TurboVec: A Case Study in Cost-Efficient Private Retrieval for Enterprise RAG via Codebook-Oblivious Quantization*](https://arxiv.org/abs/2607.16973) — julio de 2026; Recall@10 de 0,09-0,19 con post-filtrado frente a 0,86-0,93 con allowlist a nivel de kernel, y 57,3 % frente a 50,0 % de precisión de MIA por codebooks PQ. **La evaluación de privacidad usa datos sintéticos** (consultado 2026-12-09).
- [*Burn-After-Use for Preventing Data Leakage through a Secure Multi-Tenant Architecture in Enterprise LLM*](https://arxiv.org/abs/2601.06627) — enero de 2026; 92 % de éxito defensivo en 55 pruebas a nivel de infraestructura, y señala como riesgo residual el compromiso de credenciales y la mala configuración de la base vectorial. Es una evaluación de defensa, no un estudio de fallo de aislamiento.
- La tabla de cuatro arquitecturas, el canal de existencia por post-filtrado, la extensión del razonamiento del codebook a HNSW/IVF, la lista de pruebas y el vector de confusión de inquilino en la ingesta son propios.
