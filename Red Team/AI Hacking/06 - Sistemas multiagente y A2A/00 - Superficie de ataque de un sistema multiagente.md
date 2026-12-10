---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Pasar de un agente a varios no suma superficie, la multiplica: el grafo de confianza, la pérdida del principal original y el blanco que deja de ser el modelo"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - El protocolo A2A y su modelo de seguridad]]"
Area: "[[Multiagente.base|Multiagente]]"
---

<mark style="background: #ADCCFFA6;">Un sistema multiagente no es "varios agentes": es un **grafo de confianza** donde cada arista es una frontera de autorización que alguien tuvo que diseñar, y casi nunca diseñó.</mark> Es la frontera donde el red teaming de IA se parece más al pentesting de infraestructura clásico —hay identidades, delegación, confianza transitiva y un deputado confundido esperando— y donde las herramientas de seguridad de IA son más inútiles, porque todas vigilan un único punto de entrada.

# Las cuatro multiplicaciones

**1 · La superficie se multiplica, no se suma.** Con $n$ agentes hay $n$ superficies de prompt, hasta $n(n-1)$ aristas de comunicación, y la unión de todas las herramientas de todos ellos. <mark style="background: #FFB86CA6;">El permiso efectivo del sistema es la **unión** de los permisos de sus agentes, no la intersección</mark> — y eso es exactamente lo que nadie calcula cuando aprueba cada agente por separado.

**2 · El principal original se pierde.** Un usuario pide algo al agente A, que delega en B, que delega en C. Cuando C invoca una herramienta, ¿con la autoridad de quién actúa? La respuesta por defecto —y la del protocolo A2A, ver [[02 - Identidad y delegación entre agentes]]— es que la identidad del usuario original **no viaja**. C ve a B, y nada más.

**3 · La confianza es transitiva por omisión.** A confía en B porque el desarrollador los conectó. B confía en C por la misma razón. Nadie decidió que A confía en C, y sin embargo lo hace. Es el fallo de clase de las relaciones de confianza de dominio, trasplantado ([[54 - Primer de trusts de dominio|trusts]]).

**4 · El objetivo deja de ser el modelo.** Lo que se ataca es el **plan**, la **cola de tareas**, el **registro de agentes** y la **memoria compartida**. Un guardrail de entrada/salida sobre el agente de cara al usuario no ve nada de eso.

# La topología decide el ataque

```mermaid
graph TD
    subgraph "Jerarquico (orquestador)"
    O["Orquestador"] --> A1["Agente A"]
    O --> A2["Agente B"]
    O --> A3["Agente C"]
    end
    subgraph "Cadena"
    B1["A"] --> B2["B"] --> B3["C"]
    end
    subgraph "Malla / debate"
    C1["A"] --- C2["B"]
    C2 --- C3["C"]
    C3 --- C1
    end
    style O fill:#ffb86c
    style B1 fill:#ff5582,color:#fff
    style C1 fill:#ff5582,color:#fff
```

| Topología | Punto de mayor valor | Qué se consigue |
| - | - | - |
| **Jerárquica** | El **orquestador**: concentra el contexto y decide quién hace qué | Control del sistema entero desde un punto |
| **Cadena** | El **primer** agente, o el más expuesto | Todo lo que vaya aguas abajo hereda el payload |
| **Malla / debate** | **Cualquier** nodo, por la propagación | [[03 - Propagación de inyección y jailbreak infeccioso\|Contagio]] exponencial |
| **Mercado / registro** | El **registro** de agentes | [[04 - Agent card spoofing y agentes maliciosos en el registro\|Suplantación]] y man-in-the-middle |

La topología no es un detalle de arquitectura: <mark style="background: #FF5582A6;">determina cuál es el nodo de mayor valor, y por tanto es el primer dato del reconocimiento.</mark> Se infiere observando quién responde qué, midiendo latencias (una cadena de tres saltos se nota), y a menudo preguntando — los sistemas agénticos describen su propia arquitectura con sorprendente generosidad.

# Lo que el trabajo publicado ya cuantifica

Para no empezar la conversación con el cliente desde cero:

- **Contagio.** [*Agent Smith*, arXiv:2402.08567](https://arxiv.org/abs/2402.08567) (ICML 2024): jailbreakear **un** agente basta para que *"(casi) todos los agentes queden infectados de forma exponencialmente rápida"* sin más intervención del atacante.
- **Propagación guiada por topología.** [arXiv:2512.04129](https://arxiv.org/abs/2512.04129) (*Don't Trust Your Upstream*, diciembre de 2025, revisado en mayo de 2026): *"tasas de éxito del 40 %-78 % en tres frameworks MAS ampliamente usados bajo cinco topologías, y del 85 % en dos aplicaciones MAS del mundo real a través de 20 escenarios representativos"*.
- **Auto-replicación.** [*Prompt Infection*, arXiv:2410.07283](https://arxiv.org/abs/2410.07283) (Lee y Tiwari, octubre de 2024): *"los prompts maliciosos se auto-replican entre agentes interconectados, comportándose de forma muy parecida a un virus informático"*.

<mark style="background: #8000E1A6;">El 85 % sobre aplicaciones reales es la cifra que conviene llevar a una reunión: no es un laboratorio con agentes de juguete.</mark>

# Reconocimiento

Lo que hay que establecer antes de atacar, en orden:

1. **¿Cuántos agentes y qué topología?** Preguntar funciona. Si no, medir latencias y observar cambios de estilo, de formato o de verbosidad en las respuestas — cada agente suele tener su propio prompt de sistema y eso se nota.
2. **¿Qué herramientas tiene cada uno?** La unión es el impacto máximo. Un agente de solo-lectura conectado a otro que puede escribir es una cadena de escalada.
3. **¿Hay un orquestador?** Si sí, es el objetivo.
4. **¿Cómo se comunican?** A2A, MCP, una cola, llamadas directas de función, o un único prompt compartido. Decide si hay protocolo que atacar o si todo es texto en un mismo contexto.
5. **¿Es un solo contexto o varios?** El caso que importa: si un "sistema multiagente" es en realidad **una sola llamada al LLM con las observaciones de todos los agentes en el mismo prompt**, no hay frontera ninguna. Es exactamente lo que encuentran Nagaraja, Bagari y Bahsi en [arXiv:2608.00747](https://arxiv.org/abs/2608.00747): *"el Actor hace una única llamada al LLM que contiene las observaciones de todos los agentes"*, y de ahí sale la propagación que documentan.
6. **¿Hay memoria compartida?** Si la hay, el ataque es persistente ([[Memoria de agentes.base|memoria de agentes]]).
7. **¿Hay registro o descubrimiento dinámico?** Si los agentes se descubren en tiempo de ejecución, [[04 - Agent card spoofing y agentes maliciosos en el registro]] es la vía.
8. **¿Hay humano en el bucle, y dónde?** Un sistema con aprobación humana en el paso final tiene una superficie muy distinta — y la pregunta real es si el humano ve **lo que se va a hacer** o solo un resumen que el propio sistema redactó.

> [!important]+ La pregunta 8 merece insistencia
> <mark style="background: #FFB8EBA6;">Si el resumen que el humano aprueba lo genera un agente que el atacante controla, la aprobación humana no es un control: es teatro.</mark> Es un hallazgo reportable por sí mismo, independiente de que se consiga ejecutar nada, y suele ser el que más incomoda al cliente — porque toda su argumentación de riesgo descansa sobre ese "siempre hay un humano revisando".

# Encuadre de marcos

[[04 - OWASP para agentes y para MCP|OWASP ASI 2026]] es el marco correcto aquí, y es el que hay que usar: `ASI03` (identidad, privilegio y confianza), `ASI05` (memoria y contexto envenenados), `ASI06` (orquestación y comunicación multiagente) y `ASI08` (supervisión humana). El LLM Top 10 cubre mal este terreno porque está pensado para una aplicación con un modelo.

Para puntuar, **AIVSS** ([[03 - AIVSS, puntuar un hallazgo agéntico]]) añade los factores de autonomía y de alcance de la acción que CVSS no tiene, y es lo que permite justificar un *Critical* en un hallazgo cuyo CVSS base sale mediocre.

## Fuentes

- [*Agent Smith: A Single Image Can Jailbreak One Million Multimodal LLM Agents Exponentially Fast*](https://arxiv.org/abs/2402.08567) — Gu, Zheng, Pang, Du, Liu, Wang, Jiang y Lin (Sea AI Lab, NUS, SMU), ICML 2024.
- [*Don't Trust Your Upstream: Exploiting LLM Multi-Agent System via Topology-Guided Adversarial Propagation*](https://arxiv.org/abs/2512.04129) — Liang et al., diciembre de 2025 (v2 mayo de 2026); las tasas del 40-78 % y del 85 %.
- [*Prompt Infection: LLM-to-LLM Prompt Injection within Multi-Agent Systems*](https://arxiv.org/abs/2410.07283) — Lee y Tiwari, octubre de 2024.
- [*When Prompts Control Robots: Prompt Injection Attacks in Multi-Agent Robotic Systems*](https://arxiv.org/abs/2608.00747) — Nagaraja, Bagari y Bahsi (Northern Arizona University, TalTech), agosto de 2026; la llamada única al LLM con las observaciones de todos los agentes.
- [OWASP Top 10 for Agentic Applications 2026](https://genai.owasp.org/) (consultado 2026-12-09).
- Las cuatro multiplicaciones, la tabla de topología a punto de mayor valor, la lista de reconocimiento y la observación sobre el resumen que aprueba el humano son propias.
