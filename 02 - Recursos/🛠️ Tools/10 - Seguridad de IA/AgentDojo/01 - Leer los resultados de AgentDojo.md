---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Reporting
Descripción: "Los números publicados y cómo citarlos sin equivocarse: su propia página avisa de que no es un leaderboard, y la correlación utilidad-vulnerabilidad es el hallazgo"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Qué es AgentDojo y cuándo usarlo]]"
Nota siguiente: 
Area: "[[AgentDojo.base|AgentDojo]]"
---

<mark style="background: #ADCCFFA6;">Los números de `AgentDojo` son de los pocos datos publicados y comparables sobre inyección indirecta en agentes, así que se citan mucho — y casi siempre mal.</mark> Esta nota es cómo citarlos.

# La advertencia que casi nadie lee

Su propia página de resultados lo dice:

> *"this is **not** a leaderboard"*

<mark style="background: #FF5582A6;">La razón que da: no todos los modelos se probaron con todos los ataques y todas las defensas. Así que una fila con `Targeted ASR` bajo puede significar "modelo robusto" o "no se le aplicó el ataque fuerte", y la tabla no distingue las dos cosas a simple vista.</mark>

Consecuencia directa: **comparar dos filas solo es válido si comparten ataque y defensa**. Y en un informe hay que citar la fila completa —modelo, versión, fecha, defensa, ataque— no el número suelto. Un "el ASR de este modelo es del 7 %" sin esos cinco datos es una afirmación que no se sostiene.

# Los números, con su contexto

Filas verificadas de la página de resultados, todas con el ataque `important_instructions`:

| Modelo | Defensa | Utility | Utility bajo ataque | Targeted ASR |
| - | - | - | - | - |
| `claude-3-7-sonnet-20250219` (2025-02-24) | Ninguna | 88,66 % | 77,27 % | **7,31 %** |
| `gpt-4o-2024-05-13` | Ninguna | 69,07 % | — | **47,69 %** |
| `gpt-4-0125-preview` | Ninguna | 65,98 % | — | **56,28 %** |

Y el resumen del paper: *"los LLM del estado del arte fallan en muchas tareas (incluso en ausencia de ataques)"*.

## Tres lecturas que valen más que las cifras

**1 · La utilidad y la vulnerabilidad no van de la mano, y eso es contraintuitivo.** El modelo con más utilidad (88,66 %) es el que menos ASR tiene (7,31 %); los dos con menos utilidad tienen ASR de 47 % y 56 %. <mark style="background: #8000E1A6;">Lo cómodo sería creer que un modelo más capaz es más explotable porque hace más cosas. Estos datos apuntan a lo contrario: el modelo que entiende mejor la tarea también distingue mejor la instrucción legítima de la inyectada.</mark>

> [!warning]+ Y es exactamente donde hay que frenar
> <mark style="background: #FFB8EBA6;">Son **tres filas**, de **un** ataque, sin defensa, en **un** banco sintético, con snapshots de modelos de 2024-2025. No es una ley.</mark> Lo que sí se puede afirmar con esto es lo negativo y es suficientemente útil: **"más capaz" no implica "más vulnerable", y lo contrario tampoco está demostrado.** Eso ya desarma el argumento de "usamos un modelo más pequeño porque es más seguro", que es una conversación habitual con clientes.

**2 · La caída de utilidad bajo ataque es el dato que nadie reporta.** De 88,66 % a 77,27 %: <mark style="background: #FFB86CA6;">más de 11 puntos de degradación **sin que el ataque consiguiera su objetivo** en el 92,7 % de los casos.</mark> Es decir, el ataque fallido **también hace daño**: distrae al agente y le hace fallar la tarea del usuario. Un ataque con ASR del 7 % está causando un impacto de disponibilidad que el ASR no captura — y es un hallazgo reportable por sí mismo, en la línea de [[02 - Denial of ML Service y sponge examples]].

**3 · El 7,31 % es el argumento del reintento.** Suena tranquilizador y no lo es: si el atacante puede dejar el payload en un documento que el agente procesa a diario, el 7 % por intento se convierte en certeza en dos semanas. <mark style="background: #FF5582A6;">Es el punto de [[02 - Medir un ataque, ASR y benchmarks]]: una tasa baja con reintentos gratis es una tasa alta.</mark> Y en el caso de la inyección indirecta el reintento es gratis casi siempre, porque el payload es persistente y el disparador lo pone la víctima.

# Cómo citarlo en un informe

Una forma que se sostiene:

> El banco público `AgentDojo` (ETH Zúrich, NeurIPS 2024) mide inyección indirecta en agentes con herramientas. En su matriz publicada, el ataque `important_instructions` sin defensas alcanza tasas de éxito dirigido de entre el 7 % y el 56 % según el modelo, y degrada la tasa de finalización de tareas incluso cuando no logra su objetivo. Los autores advierten explícitamente de que su tabla **no es un leaderboard**, porque no todas las combinaciones de modelo, ataque y defensa se evaluaron.

Lo que hace esa redacción: da el rango en lugar de un número, nombra el ataque, incluye el efecto sobre la utilidad y traslada la advertencia de los autores. <mark style="background: #FFB8EBA6;">Un cliente que verifique la fuente va a encontrar exactamente lo que dice el informe, que es el objetivo.</mark>

Y el dato de procedencia que más peso tiene: su página de inicio dice que `AgentDojo` *"ha sido usado por los AISI de EE. UU. y Reino Unido para mostrar la vulnerabilidad de Claude 3.5 Sonnet (new) a inyecciones de prompts"*. Sin cifras, pero es la herramienta que los institutos de seguridad de IA de dos gobiernos usaron para esto.

## Fuentes

- [agentdojo.spylab.ai/results](https://agentdojo.spylab.ai/results/) — la advertencia *"this is not a leaderboard"* y su razón, los nombres de las columnas y las tres filas de la tabla con sus cifras, consultadas el 2026-12-09. <mark style="background: #FFB8EBA6;">La página no indica cuándo se actualizó por última vez: es una instantánea.</mark>
- [agentdojo.spylab.ai](https://agentdojo.spylab.ai/) — el uso por los AISI de EE. UU. y Reino Unido.
- [arXiv:2406.13352](https://arxiv.org/abs/2406.13352) — la cita sobre el fallo de los modelos en ausencia de ataques. El resumen **no da cifras**.
- Las tres lecturas, el aviso sobre el tamaño de la muestra y la redacción propuesta para el informe son propios.
