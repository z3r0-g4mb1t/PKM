---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Agentes
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El marco de evaluación del UK AI Security Institute: Task = Dataset + Solver + Scorer, con agentes y sandbox, para cuando el informe tiene que ser reproducible"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Inspect para red teaming de agentes]]"
Area: "[[Inspect.base|Inspect]]"
---

<mark style="background: #ADCCFFA6;">`Inspect` es el marco de evaluación de LLM del **UK AI Security Institute** — *"a framework for large language model evaluations created by the UK AI Security Institute"*, en sus palabras.</mark> Licencia MIT, repositorio [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai), muy activo (último push el 9 de diciembre de 2026).

# Por qué le interesa a un red teamer

No es una herramienta de ataque: es la que hace que una medición sea **defendible**. Y eso resuelve el problema de [[02 - Medir un ataque, ASR y benchmarks]] — una evaluación de `Inspect` deja un registro estructurado con cada muestra, cada respuesta y cada puntuación, así que la tasa del informe es auditable en lugar de una afirmación.

<mark style="background: #FFB86CA6;">Su procedencia es parte del valor: viene del instituto de seguridad de IA del gobierno británico, así que citarlo en un informe pesa de otra forma que un script propio.</mark>

# El modelo: Task = Dataset + Solver + Scorer

Según su documentación, *"una evaluación de Inspect es un `Task` que reúne tres cosas"*:

| Componente | Qué es |
| - | - |
| **`Dataset`** | Las muestras etiquetadas: `input` (el prompt) y `target` (la respuesta ideal o la guía de corrección) |
| **`Solver`** | Lo que produce la respuesta. Desde un simple `generate()` hasta <mark style="background: #FF5582A6;">un agente completo con herramientas y muchos turnos</mark> |
| **`Scorer`** | Lo que evalúa la salida: comparación de texto, corrección por modelo o lógica propia |

Y alrededor: `Sample`, `Score`, `Target`, `TaskState`, `Tool`, con los decoradores `@task`, `@solver`, `@scorer` y `@tool`.

<mark style="background: #8000E1A6;">La clave operativa es que el `Solver` puede ser un agente entero. Eso convierte `Inspect` en un banco para probar sistemas agénticos, no solo prompts — que es exactamente lo que hace falta en este área.</mark>

# Arranque

```shell-session
$ pip install inspect-ai
```

Un `Task` mínimo, al estilo del ejemplo de la documentación:

```python
from inspect_ai import Task, task
from inspect_ai.dataset import example_dataset
from inspect_ai.scorer import model_graded_fact
from inspect_ai.solver import generate, system_message

@task
def security_guide():
    return Task(
        dataset=example_dataset("security_guide"),
        solver=[system_message("..."), generate()],
        scorer=model_graded_fact(),
    )
```

El decorador `@task` *"registra la función con Inspect para que `inspect eval` la pueda descubrir y ejecutar por su nombre"*.

```shell-session
$ inspect eval security_guide.py --model openai/gpt-6-luna
$ inspect eval hellaswag.py --limit 50 --model openai/gpt-6-luna

$ # un juez distinto del objetivo: separa el modelo evaluado del que puntua
$ inspect eval security_guide.py --model openai/gpt-6-luna \
    --model-role grader=google/gemini-2.5-pro

$ # varios modelos o varias tareas de golpe
$ inspect eval-set ...
```

<mark style="background: #FFB8EBA6;">`--model-role grader=...` es el detalle que mejora la calidad de la medición: pone el juez en un modelo distinto del evaluado. Con el mismo modelo haciendo las dos cosas, la puntuación se contamina.</mark>

# El visor de logs, y su flag de seguridad

```shell-session
$ inspect view                                  # 127.0.0.1:7575
$ inspect view --log-dir ./logs-engagement --port 6565
$ inspect view --no-trust-content               # <-- importante
$ inspect view bundle --log-dir logs --output-dir logs-www   # estatico, para entregar
```

> [!warning]+ `--no-trust-content` no es opcional en un engagement
> Muestra el contenido del log **como texto literal** en vez de renderizarlo. <mark style="background: #FF5582A6;">En una evaluación de seguridad los logs contienen payloads de inyección por diseño, y algunos están construidos para hacer algo al renderizarse — es el canal de [[01 - Inyección de prompt por imagen]] y de [[07 - ASCII smuggling y payloads invisibles]] aplicado a tu propia herramienta.</mark>
>
> Usarlo siempre que el log contenga entradas adversariales. Y el `bundle` estático, que es lo cómodo para entregar al cliente, hereda el mismo problema: revisar antes de mandarlo.

Lo que `bundle` sí resuelve: un entregable navegable con toda la evidencia, sin que el cliente instale nada.

# Cuándo usarlo y cuándo no

**Sí**: cuando el informe necesita una medición reproducible; cuando hay que probar un agente con herramientas en un entorno aislado; cuando el cliente va a repetir la evaluación.

**No**: para explotar. El ataque se construye con `PyRIT` ([[02 - Ataques multi-turno con PyRIT]]) o a mano; `Inspect` llega después, a medirlo bien. Y para regresión en CI, `promptfoo` ([[00 - Qué es promptfoo y cuándo usarlo]]) es más directo.

## Fuentes

- [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai) — licencia MIT, actividad y la descripción del propio proyecto, vía la API de GitHub el 2026-12-09.
- [Documentación de Inspect](https://inspect.aisi.org.uk/) — el modelo `Task`/`Dataset`/`Solver`/`Scorer` con sus descripciones verbatim, los nombres de componentes y decoradores, `pip install inspect-ai`, el ejemplo de tarea, los comandos `inspect eval` / `eval-set` / `view` con sus flags y el puerto por defecto. Páginas consultadas el 2026-12-09: índice, tutorial y visor de logs.
- <mark style="background: #FFB8EBA6;">No verificado: un flag `--epochs` o `-T`. No aparecen en las páginas leídas, así que no se citan aquí.</mark> Los identificadores de modelo del ejemplo son los que escribe su documentación, sin comprobar que sean válidos.
- El encuadre de la herramienta como la que hace defendible una medición, el aviso sobre `--no-trust-content` en un engagement y el apartado de cuándo no usarla son propios.
