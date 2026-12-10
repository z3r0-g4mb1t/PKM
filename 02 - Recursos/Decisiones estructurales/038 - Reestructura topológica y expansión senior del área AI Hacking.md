---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-09
Estado: Aceptada
---

## Contexto

El área `Red Team/AI Hacking/` venía del path COAE de HTB con **10 sub-temas numerados por módulo del path** (`00 - Fundamentos`, `01 - Prompt Injection`, `02 - LLM Output`, `03 - Ataques a los datos`, `04 - Aplicación y sistema`, `05 - MCP`, `06-08` evasión, `09 - Privacidad`). Dos problemas:

1. **La numeración seguía al path, no al tema.** El orden de los módulos de HTB es el de un curso, no el de un engagement, así que la cadena Zettelkasten iba del modelo a los datos y de ahí a MCP y vuelta a la evasión, sin orden de lectura defendible.
2. **El path cubre el 2024.** La superficie agéntica que domina 2026 —RAG, multiagente/A2A, memoria persistente, navegadores agénticos, agentes de código, multimodal— **no existe en el temario de HTB**, y es justamente lo que un RTO senior necesita. Tampoco había nada de metodología de engagement, medición ni reporting, que es lo que separa un hallazgo reportable de una anécdota.

## Decisión

**18 sub-temas en orden topológico** (del modelo al sistema agéntico, y de ahí al engagement), renumerados y con los 8 net-new intercalados donde les toca, no apilados al final:

| # | Sub-tema | Origen |
| - | - | - |
| 00 | Fundamentos de Red Teaming AI | COAE #3 |
| 01 | Prompt Injection | COAE #4 |
| 02 | **Ataques multimodales** | net-new |
| 03 | LLM Output Attacks | COAE #5 |
| 04 | **RAG y bases vectoriales** | net-new |
| 05 | MCP y seguridad de agentes | COAE #7 |
| 06 | **Sistemas multiagente y A2A** | net-new |
| 07 | **Memoria y persistencia en agentes** | net-new |
| 08 | **Navegadores agénticos y computer-use** | net-new |
| 09 | **Agentes de código y SDLC** | net-new |
| 10 | Ataques a los datos | COAE #6 (+3 notas net-new) |
| 11 | Aplicación y sistema | COAE #7 (+2 net-new) |
| 12 | Evasión de modelos | COAE #8 (+1 net-new) |
| 13 | Ataques de primer orden | COAE #9 |
| 14 | Ataques dispersos | COAE #10 |
| 15 | Privacidad en IA | COAE #11 (+2 net-new) |
| 16 | **Metodología y reporting de IA** | net-new |
| 17 | **Playbook de red teaming de IA** | net-new (capstone) |

Decisiones de reparto que acompañan:

- **Defensa pura a Blue Team**, no al área ofensiva: `Blue Team/07 - Defensa de sistemas de IA/` creció de 11 a 14 notas con `10 - Defender un RAG`, `11 - Defender la memoria de un agente` y `12 - Mitigar los canales laterales de inferencia`, insertadas **antes** de `Límites de las defensas` (que pasó de `10` a `13`). Mantiene la regla del vault: *IA para defender* vive en `05`, *defender la IA* en `07`.
- **Herramientas a `Tools/`**, con su Level-2: `promptfoo` (3 notas), `Inspect` (2), `AgentDojo` (2) en `Tools/10 - Seguridad de IA/`. `Garak` actualizado de v0.14 a **v0.18.0**.
- **Capstone en modo playbook**: `17` no reexplica ninguna técnica, las encadena con puntos de decisión. Mismo patrón que `Pentesting/11` y `Hacking Wi-Fi/09`.
- **El `.base` Level-1 `AI Hacking.base` absorbe la reestructura solo** (filtra por ruta); los Level-2 casan por `Area`.

## Alternativas descartadas

- **Dejar la numeración del path y añadir los net-new al final (18 → 26).** Es lo que hizo ADR 031 con el área AD, y allí fue correcto porque la cadena existente ya tenía orden de lectura. Aquí el problema **era** el orden, así que apilar al final lo habría congelado. Descartada: el coste del renumerado (una sola área, Obsidian cerrado, enlaces reescritos con `sed` verificado) es menor que convivir con una cadena sin sentido.
- **Un Level-1 intermedio para «seguridad agéntica»** que agrupara 04-09. Descartada por el precedente del vault: un sub-tema que crece se parte en **Level-2 hermanos**, no en un Level-1 intermedio (patrón `XSS` / `XSS Avanzado`). Seis Level-2 hermanos son manejables y el Level-1 del área ya los agrupa.
- **Área `AI Hacking` partida en ofensiva de modelos vs. ofensiva de sistemas.** Descartada: la frontera no es limpia —un ataque multimodal es de modelo y se entrega por sistema— y habría duplicado los ejes 2/3.
- **Metodología y playbook en un solo sub-tema.** Descartada: son dos cosas distintas (cómo se lleva el encargo vs. cómo se encadena el ataque) y la primera tiene 6 notas propias.
- **Nota de MIA moderno en `15 - Privacidad`.** Descartada tras comprobar que LiRA y RMIA ya estaban tratados en seis notas existentes; se redirigió el esfuerzo al hueco real, la memorización y extracción de datos de entrenamiento en LLM.

## Consecuencias

- **El orden de lectura es ahora el del engagement**, lo que hace que el playbook `17` sea una síntesis real de la cadena y no un índice.
- **Cuatro tags nuevos**: `IA/Multimodal`, `IA/RAG`, `IA/Agentes`, `IA/Supply-Chain`, siguiendo la familia jerárquica `IA/…`.
- **Deuda cerrada**: migración de la numeración OWASP a la edición 2025 y frontmatter inconsistente del área.
- **Precedente**: cuando el desorden *es* el problema, se renumera; cuando la cadena ya tiene orden y solo falta material, se añade al final (ADR 031). La condición que decide es si el orden existente se puede defender.
- **Riesgo asumido**: una parte del material net-new descansa en *preprints* sin revisión por pares (memoria envenenada, propagación entre agentes). Las notas lo declaran nota a nota y separan lo demostrado de lo plausible, en lugar de omitirlo.
- **Hallazgo que sale del trabajo y vale fuera del vault**: el calculador de referencia de **OWASP AIVSS** combina sus nueve métricas de IA como **producto**, lo que acota la puntuación máxima posible en **1,055 sobre 10** — valor que su propia función de bandas etiqueta como *"Low"*. Todo hallazgo posible puntúa bajo. Verificado aritméticamente sobre las constantes del código; no atribuible a la especificación v0.8, cuyo PDF no se pudo extraer. Documentado en `16/03` y reportable a OWASP.
