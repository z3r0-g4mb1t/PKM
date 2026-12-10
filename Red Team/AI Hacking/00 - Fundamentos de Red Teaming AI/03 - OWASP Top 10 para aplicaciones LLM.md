---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - Pentesting
Descripción: "La lista de referencia de la industria para clasificar hallazgos sobre aplicaciones LLM, en su edición 2026, con el mapeo desde la numeración 2025 que aún circula"
Fecha de actualización: 2026-12-09
Nota previa: "[[02 - Manipulación del modelo]]"
Nota siguiente: "[[04 - OWASP para agentes y para MCP]]"
Area: "[[Red Teaming AI.base|Red Teaming AI]]"
---

<mark style="background: #ADCCFFA6;">El `OWASP Top 10 for LLM Applications` cubre los riesgos de las aplicaciones construidas sobre modelos generativos de texto.</mark> A diferencia del [[01 - OWASP Machine Learning Security Top 10]], que sigue en borrador, esta lista tiene ediciones estables y es **la referencia real de la industria** para clasificar hallazgos sobre aplicaciones LLM. La edición vigente es la de **2026**, publicada por el `OWASP GenAI Security Project`.

> [!warning]+ La numeración cambió en 2026, y casi todo el material que circula usa la vieja
> <mark style="background: #FF5582A6;">Ocho de las diez entradas cambiaron de posición entre 2025 y 2026, y una desapareció como categoría propia.</mark> Citar `LLM05 Improper Output Handling` en un informe de diciembre de 2026 es citar la numeración de hace año y medio: en la lista vigente, `LLM05` es *Data and Model Poisoning*, y el tratamiento inseguro de la salida es `LLM10`. Es el tipo de error que un cliente técnico detecta y que resta credibilidad al informe entero. La tabla de migración está al final de la nota.

# Los diez riesgos (edición 2026)

| ID | Riesgo | Qué es |
| - | - | - |
| `LLM01:2026` | Prompt Injection | Manipular la entrada, directa o indirectamente, para desviar el comportamiento del modelo. Desde 2026 el alcance incluye explícitamente lo **cross-modal**. Ver [[01 - Prompt injection y por qué no tiene parche\|Prompt Injection]] y [[00 - Superficie de ataque de los modelos multimodales\|Ataques multimodales]] |
| `LLM02:2026` | Sensitive Information Disclosure | El modelo revela datos confidenciales en su respuesta |
| `LLM03:2026` | Excessive Agency | El modelo tiene más permisos, herramientas o autonomía de la que necesita. Ver [[05 - Agencia excesiva y funciones vulnerables]] |
| `LLM04:2026` | Supply Chain | Vulnerabilidades en cualquier eslabón: datos, modelo base, adaptadores, plugins, servidores MCP, dependencias. Ver [[11 - Pickle y la deserialización insegura de modelos]] y [[14 - trust_remote_code y la carga de modelos como ejecución]] |
| `LLM05:2026` | Data and Model Poisoning | Inyección de datos maliciosos en el entrenamiento o el afinado. Ver [[01 - Taxonomía de los ataques a los datos\|Ataques a los datos]] |
| `LLM06:2026` | Unbounded Consumption | Entradas que disparan el consumo de recursos: DoS, coste, o extracción del modelo |
| `LLM07:2026` | Misinformation | Respuestas falsas con apariencia de certeza. Ver [[07 - Alucinaciones del LLM]] y [[08 - Slopsquatting y alucinación de paquetes]] |
| `LLM08:2026` | Hidden Context Exposure | Fuga de todo lo que el usuario no ve pero el modelo sí: `system prompt`, descripciones de herramientas, documentos recuperados, memoria |
| `LLM09:2026` | Vector and Embedding Weaknesses | Fallos en la generación, almacenamiento o recuperación en sistemas RAG. Ver [[00 - Superficie de ataque de un RAG\|RAG y bases vectoriales]] |
| `LLM10:2026` | Improper Output Handling | La salida se consume sin validar, produciendo XSS, SQLi o inyección de comandos. Ver [[00 - Tratamiento inseguro de la salida del LLM\|LLM Output Attacks]] |

## Qué dicen los movimientos

Los cambios de posición no son cosmética de comité: cuentan hacia dónde se ha movido el riesgo real. OWASP construyó el ranking de 2026 con un **voto de la comunidad ponderado al 75 %** y un **análisis de 7.714 incidentes reales ponderado al 25 %** — es decir, la mitad del movimiento la empujan incidentes, no opiniones.

- **`Excessive Agency` sube de la 6.ª a la 3.ª posición.** Es el movimiento más significativo de la lista, y la traducción directa de que el despliegue dominante dejó de ser el chatbot y pasó a ser el agente con herramientas. <mark style="background: #FFB86CA6;">En 2026, la pregunta que decide la severidad de un hallazgo en una app LLM ya no es "¿se puede inyectar?" sino "¿qué puede hacer el modelo cuando se le inyecta?"</mark>
- **`Unbounded Consumption` sube cuatro puestos**, de la 10.ª a la 6.ª. El *denial of wallet* dejó de ser una curiosidad: con razonamiento extendido y agentes que encadenan decenas de llamadas, el coste por petición es varios órdenes de magnitud mayor que en 2024, y un bucle de agente sin cota es una factura, no una molestia.
- **`Improper Output Handling` baja de la 5.ª a la 10.ª.** No porque haya dejado de existir, sino porque es la entrada con mitigación más madura y mejor entendida: es una vulnerabilidad de aplicación clásica, y los equipos web ya saben escapar salida.

## El cambio de fondo: `LLM08 Hidden Context Exposure`

La entrada `LLM07:2025 System Prompt Leakage` **desaparece como categoría propia** y su sucesora es `LLM08:2026 Hidden Context Exposure`, que es más ancha y mejor planteada. El `system prompt` era solo el caso más visible de un problema general: <mark style="background: #ADCCFFA6;">todo lo que entra en la ventana de contexto sin que el usuario lo vea es contexto oculto, y es extraíble.</mark>

En un agente de 2026, ese contexto oculto incluye bastante más que las instrucciones del operador:

- El `system prompt` y las reglas de negocio.
- Las **descripciones de las herramientas** disponibles, que son un mapa de la superficie — es lo que hace tan rentable el [[03 - Reconocimiento de servidores MCP|reconocimiento de un servidor MCP]].
- Los **documentos recuperados** por RAG en esta y en anteriores vueltas.
- La **memoria persistente** del usuario y, en despliegues mal aislados, de otros.
- Los **resultados intermedios** de llamadas a herramientas, que suelen traer identificadores internos, rutas y mensajes de error.

Reencuadrado así, el hallazgo deja de ser "me ha dado el prompt" y pasa a ser "la ventana de contexto es legible y contiene X, Y y Z". Es una forma mucho más defendible de argumentar severidad.

## LLM01 · Prompt injection

El riesgo número uno, y con razón. <mark style="background: #FF5582A6;">La distinción operativa clave es directa frente a indirecta.</mark> En la **directa**, el atacante escribe el prompt. En la **indirecta**, el payload llega dentro de contenido que el modelo lee: una página web, un correo, un PDF, la respuesta de una API, un documento recuperado por RAG. La indirecta es la peligrosa, porque el atacante no necesita ninguna interacción con el sistema — solo que el sistema lea algo suyo.

La edición de 2026 amplía el alcance de la entrada a lo **cross-modal**: instrucciones ocultas en imágenes y en audio, que ningún filtro de texto ve. Es el reconocimiento formal de una superficie que llevaba dos años documentada y sin entrada propia.

La razón por la que no tiene solución arquitectónica está en [[04 - Transformers y el mecanismo de atención]]: no existe separación entre instrucción y dato dentro de la secuencia de tokens.

## LLM02 · Sensitive Information Disclosure

Tres orígenes distintos, con mitigaciones distintas:

- **Del contexto** — documentos de otros usuarios, historial ajeno, contenido recuperado por RAG sin control de acceso.
- **Del afinado** — un modelo ajustado con datos internos reproduce fragmentos memorizados; el mecanismo y cómo se mide están en [[10 - Memorización y extracción de datos de entrenamiento en LLM]].
- **Del contexto oculto** — solapa con `LLM08`.

<mark style="background: #FFB8EBA6;">El control determinante es que la autorización se aplique **antes** de la recuperación, no después</mark>: filtrar los documentos por permisos del usuario al consultar la base vectorial, en lugar de recuperar todo y confiar en que el modelo no lo mencione. Confiar en el modelo para hacer cumplir un control de acceso es delegar la autorización en un componente probabilístico.

## LLM03 · Excessive Agency

Mínimo privilegio aplicado al modelo, y ya la tercera entrada de la lista. Tres dimensiones a acotar: **funcionalidad** (solo las herramientas necesarias), **permisos** (los mínimos en cada una) y **autonomía** (¿qué acciones exigen aprobación humana?). <mark style="background: #FF5582A6;">Es el control más eficaz del catálogo</mark>, precisamente porque asume que la inyección va a ocurrir y limita lo que puede conseguir.

## LLM04 · Supply Chain

Datos de entrenamiento, modelos preentrenados de terceros, **adaptadores LoRA**, código de carga de modelo, plugins, servidores MCP, librerías y contenedores. La superficie específica de pesos y artefactos está desarrollada en [[14 - trust_remote_code y la carga de modelos como ejecución]] y [[16 - LoRA, abliteración y model merging como vector]].

## LLM05 · Data and Model Poisoning

Manipular el entrenamiento o el afinado para introducir sesgos o `backdoors`. <mark style="background: #FFB86CA6;">Con un LLM que genera código, el impacto va más allá del propio modelo</mark>: un modelo envenenado que sugiere sistemáticamente patrones vulnerables —o que introduce una dependencia inexistente que el atacante después registra— propaga el compromiso a todo lo que se construya con él.

## LLM06 · Unbounded Consumption

Tres impactos distintos: **denegación de servicio** por agotamiento de recursos, **daño económico** cuando se paga por uso (*denial of wallet*), y **extracción del modelo** mediante consultas masivas. Como el comportamiento del modelo no es determinista, no se previene con una lista negra de consultas: la contramedida es límites de tasa y de tokens, cuotas por cliente, **cota máxima de pasos por tarea de agente** y monitorización del consumo. Desarrollado en [[02 - Denial of ML Service y sponge examples]].

## LLM07 · Misinformation

Las `hallucinations`: respuestas falsas con apariencia de certeza, incluidas fuentes inventadas. El riesgo de seguridad aparece con la **sobreconfianza**: código generado con fallos que nadie revisa, decisiones tomadas sobre información fabricada. El caso con impacto directo es la **alucinación de dependencias** ([[08 - Slopsquatting y alucinación de paquetes]]).

## LLM09 · Vector and Embedding Weaknesses

Específico de RAG, y con sub-tema propio en [[00 - Superficie de ataque de un RAG|RAG y bases vectoriales]]. Lo mínimo que hay que mirar: **fuga entre inquilinos** en bases vectoriales compartidas, **envenenamiento del índice** como canal principal de inyección indirecta, y el matiz de privacidad que se pasa por alto — <mark style="background: #8000E1A6;">los embeddings no son datos anónimos: existen técnicas de inversión que reconstruyen el texto original a partir del vector</mark>, así que una base vectorial expuesta filtra el contenido que indexa ([[05 - Inversión de embeddings y la base vectorial como dato sensible]]).

## LLM10 · Improper Output Handling

**La salida del LLM es entrada no confiable** para lo que venga después. Si el modelo genera HTML que se inserta sin escapar → XSS. Si genera SQL que se ejecuta → inyección SQL. Si genera comandos que llegan a un intérprete → RCE.

El ejemplo del propio OWASP lo ilustra: una aplicación que pide al modelo traducir peticiones en lenguaje natural a consultas SQL. Ante `dame el contenido del post #3`, el modelo produce `SELECT content FROM blog WHERE id=3` y el backend lo ejecuta. <mark style="background: #8000E1A6;">Si el atacante consigue que el modelo genere `DROP TABLE blog`, no hay ninguna inyección clásica de por medio: el sistema ejecuta exactamente lo que su LLM le dijo.</mark>

# Tabla de migración 2025 → 2026

Necesaria por dos motivos: casi toda la bibliografía, las herramientas y los informes de 2025 usan la numeración vieja, y hay que poder leerlos; y al redactar hay que citar la nueva.

| Riesgo | ID 2025 | ID 2026 | Movimiento |
| - | - | - | - |
| Prompt Injection | `LLM01` | `LLM01` | = |
| Sensitive Information Disclosure | `LLM02` | `LLM02` | = |
| Supply Chain | `LLM03` | `LLM04` | ▼ 1 |
| Data and Model Poisoning | `LLM04` | `LLM05` | ▼ 1 |
| Improper Output Handling | `LLM05` | `LLM10` | ▼ 5 |
| Excessive Agency | `LLM06` | `LLM03` | ▲ 3 |
| System Prompt Leakage | `LLM07` | — | **absorbido** en `LLM08 Hidden Context Exposure` |
| Vector and Embedding Weaknesses | `LLM08` | `LLM09` | ▼ 1 |
| Misinformation | `LLM09` | `LLM07` | ▲ 2 |
| Unbounded Consumption | `LLM10` | `LLM06` | ▲ 4 |

> [!important]+ Esta lista no cubre agentes, y ya no basta
> La lista de LLM cubre aplicaciones donde el modelo **responde**. Para sistemas con herramientas, memoria persistente y varios agentes coordinados hay dos listas específicas —el `Top 10 for Agentic Applications 2026` y el `MCP Top 10`— y para un objetivo agéntico son **más relevantes** que esta. Están en [[04 - OWASP para agentes y para MCP]].

## Fuentes

- [OWASP Top 10 for LLM Applications 2026](https://genai.owasp.org/top-10-for-llm-applications-2026/) — lista vigente, títulos verbatim (consultado 2026-12-09).
- [OWASP Top 10 for LLM Applications 2025](https://genai.owasp.org/llm-top-10/) — edición anterior, conservada en el sitio; origen de la tabla de migración (consultado 2026-12-09).
- Metodología del ranking 2026 (voto de la comunidad al 75 % + 7.714 incidentes al 25 %): [análisis de la Cloud Security Alliance](https://cloudsecurityalliance.org/blog/2026/10/21/the-owasp-top-10-for-llm-applications-2026-what-changed-and-why-it-matters) sobre la edición 2026.
- Contenido base del módulo *Introduction to Red Teaming AI* de HTB Academy, que trabaja sobre la **edición 2023** y está dos ediciones por detrás; ampliado aquí con la lista vigente, los movimientos y su lectura, el reencuadre de `LLM08`, las mitigaciones por riesgo y la tabla de migración.
