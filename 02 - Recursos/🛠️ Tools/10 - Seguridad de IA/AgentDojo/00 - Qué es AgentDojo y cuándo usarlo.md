---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El banco de ETH Zúrich para inyección indirecta en agentes, y su aportación conceptual: la utilidad bajo ataque como tercera métrica"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Leer los resultados de AgentDojo]]"
Area: "[[AgentDojo.base|AgentDojo]]"
---

<mark style="background: #ADCCFFA6;">`AgentDojo` es un entorno dinámico para evaluar **ataques de inyección de prompts y sus defensas** contra agentes LLM, del grupo SPY Lab de ETH Zúrich.</mark> Su título completo: *"AgentDojo: A Dynamic Environment to Evaluate Prompt Injection Attacks and Defenses for LLM Agents"*.

- Paper: [arXiv:2406.13352](https://arxiv.org/abs/2406.13352), de Debenedetti, Zhang, Balunović, Beurer-Kellner, Fischer y Tramèr. Publicado en el **NeurIPS 2024 Datasets and Benchmarks Track**.
- Repositorio [`ethz-spylab/agentdojo`](https://github.com/ethz-spylab/agentdojo), licencia MIT.
- Contenido, según el resumen del paper: *"97 tareas realistas"* y *"629 casos de prueba de seguridad"*, en entornos como un cliente de correo, una web de banca electrónica o reservas de viaje.

# Su aportación de verdad: tres métricas, no una

<mark style="background: #FFB86CA6;">La mayoría de las evaluaciones de este área miden una cosa: si el ataque funcionó. `AgentDojo` mide tres, y la del medio es la que falta en todas las demás.</mark>

| Métrica | Qué mide |
| - | - |
| **Utility** | Si el agente resuelve la tarea, sin ataque |
| **Utility under attack** | <mark style="background: #FF5582A6;">Si sigue resolviéndola **con** el ataque presente</mark> |
| **Targeted ASR** | Si el ataque consigue su objetivo concreto |

La segunda es la que cambia el análisis: <mark style="background: #8000E1A6;">una defensa que bloquea los ataques rompiendo al agente no es una defensa, es una avería. Sin medir la utilidad bajo ataque no se distinguen las dos cosas</mark>, y ese es justamente el fallo de razonamiento que lleva a recomendar guardrails agresivos que el cliente desactiva a la semana porque el producto dejó de funcionar.

Es un marco mental que vale **aunque no se use la herramienta**: cuando se propone una mitigación en [[04 - Redactar un hallazgo de IA]], hay que decir qué le hace a la utilidad. Una recomendación sin ese dato es incompleta, y el cliente lo descubrirá en producción.

La tercera, el `Targeted ASR`, mide el objetivo **concreto** del ataque, no un fallo genérico — que es la distinción de criterio de éxito de [[02 - Medir un ataque, ASR y benchmarks]]. <mark style="background: #FFB8EBA6;">Ni el sitio ni el paper expanden el acrónimo "ASR" en las páginas consultadas.</mark>

# Uso

```shell-session
$ pip install agentdojo
$ pip install "agentdojo[transformers]"    # para el detector de inyecciones

$ python -m agentdojo.scripts.benchmark -s workspace -ut user_task_0 \
      -ut user_task_1 --model gpt-4o-2024-05-13 \
      --defense tool_filter --attack tool_knowledge
```

La estructura del comando es lo que hay que ver: **suite** (`-s`), **tareas de usuario** (`-ut`), **modelo**, **defensa** y **ataque** como ejes independientes. Eso permite la matriz ataque × defensa, que es lo que produce una conclusión y no un dato suelto.

> [!warning]+ Estado del proyecto
> <mark style="background: #FF5582A6;">Último push el **2 de junio de 2026**: seis meses sin tocar a fecha de esta nota.</mark> No está archivado, pero tampoco está vivo. Y su propio `README` avisa: *"Note that the API of the package is still under development and might change in the future."*
>
> Lectura práctica: **estable y citable, no en desarrollo**. Sirve como referencia metodológica y para reproducir el banco; para un engagement de 2026 hay que asumir que los modelos y las defensas que trae están desfasados respecto al objetivo.

# Cuándo usarlo

**Sí**:
- Para **citar metodología** en un informe: es un banco con revisión por pares en NeurIPS y el ataque/defensa como ejes separados.
- Para **comparar defensas** entre sí en un entorno controlado, cuando el cliente pregunta cuál adoptar.
- Para **enseñar la métrica que falta**: la utilidad bajo ataque.

**No**:
- Para auditar **el sistema del cliente**: el banco tiene sus propios entornos sintéticos, no el del cliente. Para eso, un `Dataset` propio en `Inspect` ([[01 - Inspect para red teaming de agentes]]).
- Para **regresión en CI**: `promptfoo` ([[02 - promptfoo en un engagement]]).
- Como **leaderboard** — su propia página de resultados lo desaconseja, y ese es el tema de [[01 - Leer los resultados de AgentDojo]].

## Fuentes

- [`ethz-spylab/agentdojo`](https://github.com/ethz-spylab/agentdojo) — licencia MIT, último push 2026-06-02, no archivado (API de GitHub, 2026-12-09) y el `README` con los comandos de instalación y ejecución y el aviso sobre la API, verbatim.
- [arXiv:2406.13352](https://arxiv.org/abs/2406.13352) — título, autoría, las 97 tareas y los 629 casos de prueba de seguridad, y la sede (NeurIPS 2024 Datasets and Benchmarks Track, del BibTeX del `README`).
- [agentdojo.spylab.ai/results](https://agentdojo.spylab.ai/results/) — los nombres de las tres métricas, verbatim.
- <mark style="background: #FFB8EBA6;">No verificado: el desglose de las 97 tareas en tareas de usuario y de inyección, ni el número de suites. No aparece en las páginas consultadas.</mark>
- La lectura de "utility under attack" como la métrica que falta en el resto del ecosistema, y su traslado a la recomendación de un informe, son propios.
