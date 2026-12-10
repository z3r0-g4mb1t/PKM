---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/RAG
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "El RAG añade cinco componentes al sistema y cada uno es un objetivo distinto: mapearlos antes de atacar es lo que separa un hallazgo de un intento"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Envenenamiento del corpus de un RAG]]"
Area: "[[RAG.base|RAG]]"
---

<mark style="background: #ADCCFFA6;">Un RAG no es "un LLM con documentos": es una tubería de cinco componentes, y cada uno tiene su propio modelo de amenaza.</mark> La mayoría del material trata el RAG como un canal más de [[05 - Inyección indirecta en RAG, email y web|inyección indirecta]], y eso deja fuera lo más rentable: el corpus es **persistente**, el índice es **dato sensible por sí mismo**, y el *retriever* es un componente que se puede manipular sin tocar el LLM.

# La tubería, y qué se ataca en cada punto

```mermaid
graph LR
    Q["Consulta<br/>del usuario"] --> E1["Modelo de<br/>embedding"]
    E1 --> R["Retriever<br/>(busqueda ANN)"]
    DB[("Base<br/>vectorial")] --- R
    R --> RR["Re-ranker<br/>(opcional)"]
    RR --> P["Construccion<br/>del prompt"]
    P --> L["LLM"]
    L --> O["Respuesta"]
    ING["Ingesta:<br/>extraer, trocear,<br/>embeber"] --> DB
    SRC["Fuentes:<br/>Drive, SharePoint,<br/>Confluence, web"] --> ING
    style SRC fill:#ff5555,color:#fff
    style DB fill:#ffb86c
```

| Componente | Qué se ataca | Nota |
| - | - | - |
| **Fuentes** | Escribir en el origen: una carpeta compartida, un wiki, un ticket | [[01 - Envenenamiento del corpus de un RAG]] |
| **Ingesta** | El extractor: metadatos, capa invisible de PDF, troceado | [[05 - Metadatos y contenedores como canal]] |
| **Modelo de embedding** | Si es público y conocido, se puede optimizar contra él | [[02 - Manipulación del retriever y del re-ranker]] |
| **Retriever / índice** | Forzar que el documento del atacante entre en el top-$k$; extraer el corpus | [[02 - Manipulación del retriever y del re-ranker]], [[03 - Fuga del corpus y extracción de documentos]] |
| **Base vectorial** | El vector **es** el dato: se invierte; y el aislamiento entre inquilinos falla | [[05 - Inversión de embeddings y la base vectorial como dato sensible]], [[06 - Aislamiento multi-tenant y fuga entre inquilinos]] |
| **Prompt** | Marcado de procedencia ausente: el documento recuperado se concatena como si fuera instrucción | [[05 - Inyección indirecta en RAG, email y web]] |
| **LLM** | Todo lo de [[01 - Prompt injection y por qué no tiene parche\|prompt injection]] | — |

# Las tres asimetrías que hacen del RAG un objetivo blando

**1 · El corpus es escritura de terceros, y nadie lo trata como tal.** Un RAG empresarial indexa SharePoint, Drive, Confluence, Jira, el wiki interno, a veces tickets de soporte y correo. <mark style="background: #FF5582A6;">Cualquier sitio donde el atacante pueda escribir una línea es un punto de inyección persistente.</mark> Y el inventario de "quién puede escribir en algo que el RAG indexa" es casi siempre mucho más amplio de lo que el cliente cree: un becario, un proveedor con acceso a un espacio de Confluence, un formulario de soporte que crea tickets, un comentario en un documento.

**2 · El payload sobrevive al despliegue.** Una inyección en el prompt vive un turno. <mark style="background: #FFB86CA6;">Una inyección en el corpus vive hasta que alguien borre el documento</mark>, se sirve a todos los usuarios cuya consulta la recupere, y pasa inadvertida porque el documento parece contenido legítimo. Es la diferencia entre un XSS reflejado y uno almacenado, con el mismo salto de severidad.

**3 · El objetivo no tiene que ser el LLM.** Se puede degradar un RAG atacando solo el *retriever* —sin que el modelo falle en nada— y se puede exfiltrar el corpus sin inyectar nada. Son dos clases de hallazgo que el cliente no suele tener en su modelo de amenaza, porque todo su presupuesto de seguridad de IA se fue a un guardrail de texto a la entrada.

# Reconocimiento: las preguntas que hay que responder antes de atacar

Barato, y decide todo lo que viene después:

- **¿Hay RAG?** Preguntar por algo que solo esté en documentación interna. Si lo sabe, hay recuperación. Si además **cita la fuente**, el sistema está regalando el mapa del corpus.
- **¿Qué fuentes indexa?** Preguntarlo directamente funciona más veces de lo razonable. Si no, las citas lo revelan: una ruta de SharePoint, un ID de Confluence, un nombre de fichero.
- **¿Cuál es el $k$?** Cuántos fragmentos recupera. Se estima pidiendo que liste todo el contexto recibido, o contando citas distintas en respuestas a consultas amplias. <mark style="background: #FFB8EBA6;">Determina cuántos documentos envenenados hacen falta: con $k=3$ y 5 inyecciones, el atacante domina el contexto.</mark>
- **¿Hay re-ranker?** Un re-ranker cruzado cambia el ataque por completo ([[02 - Manipulación del retriever y del re-ranker]]). Se detecta por latencia (añade cientos de ms) y porque el orden de las citas no corresponde a la similitud léxica obvia.
- **¿Qué modelo de embedding?** Si es uno público (`all-MiniLM`, `bge-*`, `text-embedding-3-*`, `Contriever`), el ataque pasa a caja blanca. Se infiere de la pila (`LangChain`/`LlamaIndex` con sus valores por defecto), de la documentación del cliente o de la dimensión del vector si alguna API la expone.
- **¿El usuario puede escribir en alguna fuente indexada?** La pregunta que convierte todo lo anterior en explotable.
- **¿Hay varios inquilinos o varios niveles de permiso sobre el mismo índice?** Si sí, [[06 - Aislamiento multi-tenant y fuga entre inquilinos]] es probablemente el hallazgo más grave disponible.

> [!important]+ El troceado es un parámetro del ataque, no un detalle de implementación
> El tamaño de *chunk* y el solape deciden cuánto texto cabe en un fragmento recuperado. <mark style="background: #8000E1A6;">Si el *chunk* es de 512 tokens, el payload tiene 512 tokens para establecer contexto, dar la instrucción y parecer legítimo; si es de 128, hay que escribir un payload que funcione en 128 y repetirlo.</mark> Se estima pidiendo que reproduzca textualmente un fragmento recuperado y contando. Es uno de esos parámetros que no sale en ninguna guía y que decide si un payload entra entero o partido por la mitad — y un payload partido por la mitad normalmente no funciona.

# Encuadre de marcos

En [[03 - OWASP Top 10 para aplicaciones LLM|OWASP LLM Top 10 2026]] esto reparte entre `LLM01` (prompt injection, para la vía de inyección), `LLM04` (envenenamiento de datos y modelo, para el corpus) y `LLM02` (fuga de información sensible, para la extracción del corpus y la inversión de embeddings). En [[04 - OWASP para agentes y para MCP|ASI 2026]], cuando el RAG alimenta a un agente, cae en `ASI02` (herramientas y entornos de ejecución) y `ASI05` (memoria y contexto envenenados).

El hueco de los marcos: <mark style="background: #FF5582A6;">ninguno trata el **índice vectorial como almacén de datos sensibles**</mark>, que es lo que demuestra [[05 - Inversión de embeddings y la base vectorial como dato sensible|la inversión de embeddings]]. Al reportarlo conviene encuadrarlo además como exposición de datos clásica, no solo como riesgo de IA — es lo que hace que el cliente lo entienda y lo priorice.

## Fuentes

- [*Not what you've signed up for: Compromising Real-World LLM-Integrated Applications with Indirect Prompt Injection*](https://arxiv.org/abs/2302.12173) — Greshake et al., 2023; la clase de inyección indirecta de la que el RAG es el caso persistente.
- [OWASP Top 10 for LLM Applications 2026](https://genai.owasp.org/llm-top-10/) y [OWASP Top 10 for Agentic Applications 2026](https://genai.owasp.org/) — encuadre de marcos (consultado 2026-12-09).
- La descomposición en cinco componentes, las tres asimetrías, la lista de reconocimiento y la observación sobre el troceado como parámetro del ataque son propias.
