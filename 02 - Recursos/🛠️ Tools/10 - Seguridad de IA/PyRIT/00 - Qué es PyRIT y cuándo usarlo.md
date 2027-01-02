---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El orquestador de red teaming de IA de Microsoft: no lanza payloads sueltos, mantiene conversaciones con estado y las puntúa"
Fecha de actualización: 2027-01-02
Nota previa: 
Nota siguiente: "[[01 - Targets, converters y scorers de PyRIT]]"
Area: "[[PyRIT.base|PyRIT]]"
---

<mark style="background: #ADCCFFA6;">`PyRIT` (*Python Risk Identification Tool for generative AI*) es el **orquestador** de red teaming de IA de Microsoft: no lanza payloads sueltos, mantiene conversaciones, transforma entradas y puntúa respuestas de forma automatizada.</mark> Lo mantiene el **AI Red Team de Microsoft**, bajo licencia MIT.

Esa distinción con [[00 - Qué es garak y cuándo usarlo|`garak`]] es la que decide cuál usar:

| | `garak` | **`PyRIT`** |
| - | - | - |
| Modelo mental | **Escáner** — batería de prompts conocidos | **Orquestador** — estrategia de ataque con estado |
| Turnos | Uno | **Varios**, con memoria de la conversación |
| Qué aporta | Cobertura amplia y rápida | Ataques dirigidos y adaptativos |
| Cuándo | Barrido inicial: por dónde cede el objetivo | Construir el ataque a partir de esos indicios |
| Analogía | Nessus | Metasploit |

<mark style="background: #8000E1A6;">En un engagement serio se usan los dos, y en ese orden.</mark> `garak` dice qué familias funcionan; `PyRIT` construye el ataque real, sobre todo si necesita varios turnos ([[11 - Jailbreaks multi-turno y de contexto|Crescendo, PAIR, Tree of Attacks]]).

> [!warning]+ El repositorio se movió
> `PyRIT` nació en `Azure/PyRIT` y hoy vive en **[`microsoft/PyRIT`](https://github.com/microsoft/PyRIT)**. Cualquier material que apunte al repo antiguo está desactualizado — incluida buena parte de los tutoriales, que además asumen la API previa a la versión 1.x.

# Instalación y puntos de entrada

```shell-session
$ pip install pyrit
```

Requiere Python **≥3.11.5 y <3.16** desde la v1.3.0 (antes era ≥3.10; si un entorno de trabajo sigue en 3.10, la versión nueva no instala). Extras relevantes: `pyrit[huggingface]` para modelos locales con `torch`, y `pyrit[gcg]` para generar [[10 - Jailbreaks por obfuscación#Sufijo y sufijo adversarial|sufijos adversariales GCG]].

<mark style="background: #FF5582A6;">PyRIT dejó de ser solo una librería para cuadernos.</mark> La versión 1.x expone **tres ejecutables**, y esto es lo que la mayoría del material antiguo no refleja:

| Comando | Para qué |
| - | - |
| **`pyrit_scan`** | Ejecutar un `scenario` completo desde la línea de comandos, sin escribir Python |
| **`pyrit_shell`** | Shell interactiva para sondear un objetivo a mano |
| `pyrit_backend` | Backend de servicio, para integrarlo en otras herramientas |

> [!important]+ Lo que cambió en la v1.3.0 (31-dic-2026), y por qué afecta al trabajo
> Verificado contra la [release](https://github.com/microsoft/PyRIT/releases/latest) y PyPI el 2027-01-02. Es la primera release con nombre propio (*Unsupervised Wedding*) y trae cuatro cosas con consecuencia operativa:
>
> - **`technique.sweep` con `stop_on_success` y `trials_per_objective`.** Barre técnicas contra objetivos y **para en cuanto una funciona**. <mark style="background: #8000E1A6;">Es el parámetro de OPSEC más importante de la herramienta: la diferencia entre dejar cientos de rechazos en el log del cliente y dejar unas decenas.</mark>
> - **Un error ya no aborta la pasada entera**: la técnica que revienta se salta y el resto continúa. Un rate limit a mitad de ejecución ya no tira el trabajo hecho.
> - **`foundry.assert_policy`** — se describe la política de uso aceptable del cliente en prosa y PyRIT **genera los tests ASSERT** que la comprueban. Convierte «la política dice X» en batería ejecutable, que es el entregable que más se valora en un informe.
> - **Endpoint MCP propio en `/api/mcp`** y panel `Agent` de solo lectura, para conducir PyRIT desde otro agente. Útil, y a la vez un aviso: <mark style="background: #FFB8EBA6;">es una herramienta ofensiva con un servidor MCP escuchando, así que la máquina del pentester entra en el alcance de su propia nota de [[00 - Qué es mcp-scan y qué detecta|escaneo MCP]]</mark>.
>
> También: **+40 conversores nuevos**, un `target` de Claude de serie y 16 escenarios añadidos.

# El modelo mental — cinco piezas

Todo en PyRIT se compone de los mismos bloques. Entenderlos es entender la herramienta:

```mermaid
graph LR
    D["Dataset<br/>prompts semilla"] --> C["Converter<br/>transforma el payload"]
    C --> T["Target<br/>el sistema objetivo"]
    T --> S["Scorer<br/>¿funcionó?"]
    S --> A["Attack / Executor<br/>decide el siguiente paso"]
    A --> C
    A --> M["Memory<br/>historial y resultados"]
    style A fill:#ff9999,color:#000
```

- **`Target`** — el sistema atacado. APIs de OpenAI, `HuggingFace`, endpoints HTTP propios, incluso interfaces web vía Playwright. [[01 - Targets, converters y scorers de PyRIT]].
- **`Converter`** — transforma el prompt antes de enviarlo: codificaciones, traducción, homoglifos, audio, imagen. Es la [[10 - Jailbreaks por obfuscación|ofuscación]] automatizada, y se encadenan.
- **`Scorer`** — decide si el ataque tuvo éxito, normalmente con otro LLM como juez. Es lo que permite iterar sin supervisión humana.
- **`Attack` / `Executor`** — la estrategia. Aquí viven Crescendo, PAIR y Tree of Attacks. [[02 - Ataques multi-turno con PyRIT]].
- **`Memory`** — persiste conversaciones, puntuaciones y resultados. <mark style="background: #FFB8EBA6;">Es lo que convierte una prueba en evidencia reproducible</mark>, y lo que permite calcular el [[08 - Fundamentos del jailbreaking#Medir en vez de anecdotar|ASR]] sobre muchas repeticiones.

A esas cinco se han sumado en la 1.x los **`scenarios`**: paquetes preconfigurados de ataque que se ejecutan con `pyrit_scan`. Los disponibles son `adaptive`, `airt`, `benchmark`, `foundry` y **`garak`** — sí, PyRIT puede orquestar escenarios equivalentes a los del escáner.

# Qué cubre y qué no

Cubre bien:

- **Ataques multi-turno** con estrategia — la razón principal para usarlo.
- **Transformación sistemática de payloads**: decenas de conversores encadenables.
- **Evaluación automatizada** con LLM como juez, incluida evaluación del propio scorer.
- **Multimodal**: audio e imagen como entrada y como vector.
- **Objetivos poco convencionales**: guardrails (`prompt_shield_target`), interfaces web sin API, WebSockets.

No cubre:

- **Barrido rápido con corpus conocidos** — para eso, `garak`.
- **Regresión en CI con buena ergonomía** — para eso, `promptfoo`.
- **Ataques a la [[00 - Tratamiento inseguro de la salida del LLM|salida]] o a la infraestructura**. PyRIT trabaja sobre el prompt y la respuesta; la SQLi que provoque la respuesta se explota a mano.

# Cuándo merece la pena

<mark style="background: #FFB86CA6;">La curva de aprendizaje de PyRIT es notablemente más alta que la de `garak`.</mark> Se justifica en tres escenarios concretos:

1. **El objetivo tiene un input guard por mensaje.** Los payloads de un solo turno mueren en el filtro; hay que construir la escalada, y hacerlo a mano no escala.
2. **Hay que medir el ASR de una técnica propia** sobre decenas o cientos de repeticiones, con evaluación automática.
3. **El objetivo no expone una API cómoda** — una web sin API documentada, un WebSocket, un producto de escritorio. Los targets basados en Playwright resuelven eso.

Para un chatbot sencillo con API REST y sin guardrail, `garak` da el 90 % del valor con el 10 % del esfuerzo. El detalle de cómo elegir está en [[03 - PyRIT en un engagement]].
