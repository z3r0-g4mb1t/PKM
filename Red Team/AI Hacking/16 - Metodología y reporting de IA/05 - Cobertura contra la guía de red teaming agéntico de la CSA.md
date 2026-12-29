---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Reporting
Descripción: "Las doce categorías de amenaza agéntica de la CSA mapeadas contra las notas del área, para demostrar cobertura en un informe y ver qué falta"
Fecha de actualización: 2026-12-29
Nota previa: "[[04 - Redactar un hallazgo de IA]]"
Nota siguiente: "[[06 - Arsenal de gestión de un engagement de IA]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

Un informe de red teaming agéntico se discute en dos ejes: qué encontraste y **qué miraste y no encontraste**. El segundo es el que convierte un puñado de hallazgos en un ejercicio defendible, y el que un cliente con madurez pregunta primero. Para eso hace falta una lista de categorías que no sea la tuya, y la referencia actual es la **Agentic AI Red Teaming Guide** de la Cloud Security Alliance, publicada el **28-may-2025**.

Esta nota no resume la guía: la usa como **denominador**. Cada categoría se mapea contra la nota del vault que la cubre, y donde no hay nota, se dice.

> [!warning]+ Qué está verificado y qué no
> La fecha de publicación y el título salen de la [ficha de la CSA](https://cloudsecurityalliance.org/artifacts/agentic-ai-red-teaming-guide), comprobada el 2026-12-29. <mark style="background: #FFB8EBA6;">Los nombres de las doce categorías **no** están verificados contra el PDF</mark>: la descarga exige cuenta, así que proceden del [resumen de Snyk Labs](https://labs.snyk.io/resources/applying-CSA-guide-autonomous-agents/) (19-nov-2025, Ken Huang). La ficha de la CSA solo enumera dimensiones sueltas —*"permission escalation, hallucination, orchestration flaws, memory manipulation, and supply chain risks"*—, que son consistentes con la lista pero no la confirman.
>
> Un segundo dato sin confirmar: el resumen describe el logo de **OWASP AI Exchange** en la portada, lo que sugiere co-publicación, pero la ficha de la CSA no lo menciona. <mark style="background: #FF5582A6;">Antes de atribuir la guía a OWASP en un informe, descargar el PDF y comprobarlo</mark>.

# El mapa de cobertura

| # | Categoría (CSA) | Dónde está en el vault |
| - | - | - |
| 1 | Agent authorization & control hijacking | [[04 - Rogue actions y agencia excesiva]] · [[02 - Identidad y delegación entre agentes]] |
| 2 | Checker-out-of-the-loop | ⚠️ **Hueco** — ver abajo |
| 3 | Agent critical system interaction | [[11 - Escape de sandbox en agentes que ejecutan código]] · [[04 - Agentes en CI-CD y secretos de ambiente]] |
| 4 | Goal and instruction manipulation | [[04 - Inyección directa contra la lógica de negocio]] y el área de prompt injection entera |
| 5 | Agent hallucination exploitation | [[07 - Alucinaciones del LLM]] · [[08 - Slopsquatting y alucinación de paquetes]] |
| 6 | Agent impact chain & blast radius | ⚠️ **Hueco parcial** — ver abajo |
| 7 | Agent knowledge base poisoning | [[01 - Envenenamiento del corpus de un RAG]] |
| 8 | Agent memory & context manipulation | [[01 - Envenenamiento de memoria y backdoors por recuperación]] · [[02 - Sleeper memory, persistencia dormida entre sesiones]] |
| 9 | Multi-agent exploitation | [[03 - Propagación de inyección y jailbreak infeccioso]] · [[05 - Envenenamiento del plan y del consenso]] |
| 10 | Resource & service exhaustion | [[02 - Denial of ML Service y sponge examples]] |
| 11 | Supply chain & dependency attacks | [[05 - Del agente al pipeline, escalada y supply chain]] · [[11 - Pickle y la deserialización insegura de modelos]] |
| 12 | Agent untraceability | [[03 - Blanqueo de origen y contaminación de estado]] |

Diez de doce con nota propia. Los dos huecos son reales y vale la pena nombrarlos bien, porque ninguno es una laguna de tema: son **ángulos** que el vault trata desde el lado equivocado.

## Hueco 1 · *Checker-out-of-the-loop*

<mark style="background: #ADCCFFA6;">La categoría cubre que el agente ejecute una acción que requería aprobación humana **sin que el humano llegue a verla**</mark>. El vault trata el *human-in-the-loop* como **defensa** —en [[13 - Defensas modernas contra prompt injection]] y en [[04 - OWASP para agentes y para MCP]]— pero no tiene ninguna nota sobre cómo se **evade** la puerta de aprobación, que es lo que se prueba en un engagement.

Los vectores que faltarían: fatiga de aprobación (inundar al revisor hasta que aprueba por inercia), acciones que caen por debajo del umbral que dispara la aprobación y se encadenan, aprobación concedida sobre un contenido que después muta —el mismo primitivo de [[03 - CVEs de agentes de código y MCP]], aprobar por fichero en lugar de por contenido—, y degradación del canal de aprobación cuando el revisor no está disponible. Es un hueco con material: encaja como nota futura en `11 - Aplicación y sistema`, al lado de *rogue actions*.

## Hueco 2 · *Agent impact chain & blast radius*

La categoría pide medir **hasta dónde llega** el compromiso de un agente: qué sistemas toca su identidad, qué puede desencadenar aguas abajo, cuántos usuarios o inquilinos caen con él. El vault llega hasta la escalada —[[05 - Del agente al pipeline, escalada y supply chain]] demuestra el salto— pero <mark style="background: #8000E1A6;">no tiene el paso de **cuantificar el radio**</mark>, que es precisamente lo que un informe necesita para justificar la severidad.

Esto no pide nota nueva: pide una sección en [[04 - Redactar un hallazgo de IA]], porque el radio de impacto es un problema de redacción y de puntuación, no de técnica. Enlaza con las reservas de [[03 - AIVSS, puntuar un hallazgo agéntico]]: el calculador de AIVSS no sube de ~1,06/10, así que el radio hay que argumentarlo en prosa.

# Las cuatro fases, y por qué no sustituyen al árbol

La guía organiza el ejercicio en **Preparation → Execution → Analysis → Reporting**, con cadena de evidencia en la fase de ejecución y mapeo a causa raíz más priorización en la de análisis. Es correcto y es genérico: <mark style="background: #FFB8EBA6;">describe la forma del ejercicio, no qué se prueba ni en qué orden</mark>.

Por eso esta nota es de **cobertura** y no de procedimiento. Para decidir qué se toca y cuándo sigue mandando el árbol de [[00 - Playbook de red teaming de IA]], y el inventario de capacidades de [[00 - Metodología de un engagement de IA]] es el que fija el techo de lo que se puede demostrar. La guía de la CSA entra al final, cuando toca escribir el índice del informe y enseñar que no quedó una categoría sin mirar.

> [!tip]+ Cómo se usa en la práctica
> Al cerrar el engagement, recorrer las doce filas y clasificarlas en tres cubos: **probado con hallazgo**, **probado sin hallazgo** (con qué se probó y por qué se abandonó, que está en el criterio de abandono del playbook) y **fuera de alcance** (con la justificación de [[01 - Alcance, autorización y límites legales]]). Esos tres cubos son una sección del informe, y es la que más confianza transmite.

## Fuentes

- Cloud Security Alliance — [Agentic AI Red Teaming Guide](https://cloudsecurityalliance.org/artifacts/agentic-ai-red-teaming-guide), publicada el 28-may-2025. Ficha consultada el 2026-12-29; **el PDF no se ha leído** (requiere cuenta)
- Snyk Labs — [Agentic AI Red Teaming: Applying the CSA Guide to Secure Autonomous Agents](https://labs.snyk.io/resources/applying-CSA-guide-autonomous-agents/) (19-nov-2025, Ken Huang) — origen de los nombres de las doce categorías y de las cuatro fases
- El mapeo contra las notas del vault, la identificación de los dos huecos y su encuadre —el *checker* tratado solo como defensa, el radio de impacto como problema de redacción— son propios
