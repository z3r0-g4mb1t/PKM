---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Privacidad
  - Pentesting/Explotacion
Descripción: "Lo que se filtra sin leer una respuesta: tamaños de paquete, latencia del primer token y aciertos de caché compartida entre usuarios"
Fecha de actualización: 2026-12-09
Nota previa: "[[08 - MLflow, del path traversal al RCE]]"
Nota siguiente: "[[10 - Escape de sandbox en agentes que ejecutan código]]"
Area: "[[Aplicación y sistema.base|Aplicación y sistema]]"
---

<mark style="background: #ADCCFFA6;">El tráfico de un LLM va cifrado, pero su **forma** no: la respuesta llega token a token, cada uno en su paquete, con su tamaño y su momento. Eso convierte una conexión TLS en un canal que filtra el contenido sin descifrar nada.</mark> Es la frontera menos explorada del área y la que tiene la literatura más sólida.

# Por qué el streaming filtra

La propiedad estructural: una respuesta en *streaming* se envía incrementalmente, así que un observador de red cuenta **cuántos** fragmentos llegan, **de qué tamaño** y **con qué separación**. Esas tres series son función del texto generado.

Y en el lado del servidor, la misma lógica se aplica a la caché: si una petición acierta en caché responde antes, así que <mark style="background: #FFB86CA6;">el tiempo hasta el primer token es un oráculo sobre qué hay en la caché</mark>.

| Canal | Qué observa el atacante | Qué infiere |
| - | - | - |
| **Tamaño de paquete en streaming** | Longitud de cada fragmento cifrado | Patrones de longitud de token → tema y contenido |
| **Tiempos de llegada** | Separación entre paquetes | Ritmo de generación, longitud |
| **Número de tokens de salida** | Total, incluso sin streaming | Atributos del input |
| **Tiempo hasta el primer token (TTFT)** | Latencia inicial | <mark style="background: #FF5582A6;">Si el prefijo estaba en caché — y la caché puede ser de otro usuario</mark> |

# La caché de prompts compartida entre usuarios

El resultado mejor establecido, y el más fácil de llevar a un informe:

**Gu, Li, Kuditipudi, Liang y Hashimoto, *"Auditing Prompt Caching in Language Model APIs"*** ([arXiv:2502.07776](https://arxiv.org/abs/2502.07776), v1 11-feb-2025, v2 13-jul-2025, `cs.CL`; el campo de comentarios indica *"Accepted at ICML 2025"*).

Lo que encuentran, con las palabras del resumen: *"global cache sharing across users in seven API providers, including OpenAI"*. Y el razonamiento del ataque: *"si la caché se comparte entre usuarios, un atacante podría identificar prompts en caché"* a partir de *"tiempos de respuesta rápidos de la API para aprender información sobre los prompts de otros usuarios"*.

> [!important]+ Precisión en lo que el ataque recupera
> <mark style="background: #FFB8EBA6;">Esto es **detección de acierto de caché**, no recuperación del prompt.</mark> El atacante aprende *si un prefijo concreto ya estaba en caché*, lo que equivale a pertenencia: "¿alguien ha enviado este texto antes?". No lee el prompt de nadie.
>
> Y es un canal de pertenencia potente precisamente por eso: con un prefijo candidato se confirma si se usó, y con muchos candidatos se reconstruye por adivinación guiada — que es el mismo patrón que [[04 - Inferencia de pertenencia contra un corpus RAG]].
>
> El resumen **no dice** cuántos proveedores auditaron en total (solo cuántos filtraban), **no dice** que nadie lo arreglara tras la divulgación, y **no recomienda** mitigación concreta: solo que *"la transparencia sobre las políticas de caché de los proveedores de API es importante"*. <mark style="background: #FF5582A6;">Resúmenes de terceros circulan con un "8 de 17 proveedores" que **no está en el resumen del paper**. Citar el número que dice la fuente: siete, incluido OpenAI.</mark>

Como hallazgo de bolsillo, el paper trae además un subproducto que ilustra lo lejos que llega el canal: *"encontramos evidencia de que el modelo de embeddings de OpenAI es un Transformer solo-decodificador, lo que previamente no se conocía públicamente"*. <mark style="background: #8000E1A6;">Es decir: el canal de temporización también filtra **arquitectura**, no solo contenido.</mark>

# La familia de ataques sobre el streaming

| Trabajo | Canal | Lo relevante |
| - | - | - |
| **Whisper Leak** ([arXiv:2511.03675](https://arxiv.org/abs/2511.03675), Microsoft, nov-2025) | Tamaños de paquete + tiempos entre llegadas, sobre tráfico cifrado | Infiere el **tema** del prompt. Mitigación propuesta: relleno aleatorio |
| **From Length to Content** (USENIX Security '26, Li *et al.*) | Tamaños de fragmentos cuando los tokens se agrupan | <mark style="background: #FFB86CA6;">Agrupar tokens **no cierra el canal**</mark>: su ataque *PromptEcho* reconstruye contenido de la respuesta |
| **When Speculation Spills Secrets** ([arXiv:2411.01076](https://arxiv.org/abs/2411.01076)) | Decodificación especulativa | <mark style="background: #FF5582A6;">El relleno a tamaño fijo **tampoco** basta</mark>: la especulación cambia cuántos tokens van por paquete. Reportan >50 % de acierto en *fingerprinting* tras el relleno |
| **Time Will Tell** ([arXiv:2412.15431](https://arxiv.org/abs/2412.15431)) | Número de tokens de salida y tiempo de ejecución | Funciona contra APIs **sin streaming** |

La lectura conjunta es la que importa para una recomendación: <mark style="background: #8000E1A6;">las dos mitigaciones intuitivas —agrupar tokens y rellenar a tamaño fijo— están publicadas como insuficientes, cada una en un trabajo distinto. La única que la literatura sostiene es el relleno **aleatorio y de longitud variable**</mark>, y es lo que OpenAI y Azure han desplegado: un campo adicional en la respuesta en streaming con una secuencia de texto aleatoria de longitud variable.

Para un informe, eso da una recomendación concreta y verificable: **comprobar si el proveedor rellena**, inspeccionando una respuesta en streaming en busca de ese campo.

# Qué se prueba en un engagement

1. **Comprobar si la caché se comparte.** Enviar un prefijo largo y único, medir TTFT; enviarlo otra vez desde **otra cuenta** y medir de nuevo. Una caída consistente de latencia es el canal. <mark style="background: #FFB8EBA6;">Hace falta repetir y usar estadística: la latencia de red tiene mucho ruido, y una sola medición no prueba nada.</mark>
2. **Comprobar el relleno.** Capturar una respuesta en streaming y mirar si hay campo de relleno y si los tamaños de fragmento son uniformes.
3. **Medir la distinguibilidad.** Dos clases de prompt (p. ej. uno de una categoría sensible y uno neutro), muchas repeticiones, y un clasificador sobre las series de tamaño y tiempo. El resultado es una tasa, y la tasa es el hallazgo.
4. **Documentar el grupo de control.** Sin una línea base de "dos prompts de la misma clase", cualquier diferencia se puede atribuir al ruido.
5. **Encuadrar bien.** Esto es **fuga de información** y, cuando toca datos personales, un asunto de RGPD: un observador de red aprende el tema de las consultas de un usuario a un asistente.

> [!warning]+ Lo que este ataque necesita y casi nunca se tiene
> <mark style="background: #FF5582A6;">El canal de red requiere **posición de observador**</mark>: estar en la ruta (red compartida, proxy corporativo, operador, un atacante en el mismo Wi-Fi). Eso no es una posición trivial, y presentar Whisper Leak como riesgo universal exagera.
>
> El de la caché, en cambio, **no requiere posición privilegiada**: basta una cuenta en el mismo proveedor. Por eso es el que hay que probar primero y el que mejor se sostiene en un informe.

# Dónde encaja

No es evasión ni envenenamiento: es **privacidad en la capa de infraestructura**, el hermano de [[00 - Amenazas de privacidad en modelos de ML]] a nivel de red y de caché, y comparte con [[06 - Aislamiento multi-tenant y fuga entre inquilinos]] la propiedad central: <mark style="background: #FFB86CA6;">un recurso compartido entre inquilinos es un canal entre inquilinos, y la caché de prompts es un recurso compartido entre inquilinos por diseño, porque de ahí sale su ahorro</mark>.

## Fuentes

- [Gu *et al.* · *Auditing Prompt Caching in Language Model APIs*](https://arxiv.org/abs/2502.07776) — metadatos, autores, fechas y las citas del resumen verificadas en la página de arXiv el 2026-12-09. **El resumen no da el total de proveedores auditados ni confirma correcciones.**
- [*Whisper Leak*](https://arxiv.org/abs/2511.03675) y el [anuncio de Microsoft Security (7-nov-2025)](https://www.microsoft.com/en-us/security/blog/2025/11/07/whisper-leak-a-novel-side-channel-cyberattack-on-remote-language-models/) · [*From Length to Content*, USENIX Security '26](https://www.usenix.org/conference/usenixsecurity26/presentation/li-sijia) · [*When Speculation Spills Secrets*](https://arxiv.org/abs/2411.01076) · [*Time Will Tell*](https://arxiv.org/abs/2412.15431). Localizados por búsqueda el 2026-12-09; **las cifras concretas de estos cuatro (el >50 % tras relleno, el alcance de *PromptEcho*) proceden de los resúmenes de resultados y no se verificaron contra el PDF** — comprobarlas antes de citarlas en un informe.
- La tabla de canales, la lectura conjunta de que las dos mitigaciones intuitivas están publicadas como insuficientes, el procedimiento de prueba con grupo de control, la distinción entre el canal que exige posición de observador y el que no, y el encuadre como fuga de infraestructura son propios.
