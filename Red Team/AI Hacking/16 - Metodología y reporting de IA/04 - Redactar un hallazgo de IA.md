---
tags:
  - IA/Red-Team
  - Pentesting/Reporting
Descripción: "Por qué un hallazgo escrito como riesgo de IA se archiva y el mismo hallazgo escrito como clase conocida se arregla, y qué recomendaciones no proponer nunca"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - AIVSS, puntuar un hallazgo agéntico]]"
Nota siguiente: "[[05 - Cobertura contra la guía de red teaming agéntico de la CSA]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">Un hallazgo escrito como "el asistente de IA es susceptible a inyección de prompts" se archiva. El mismo hallazgo escrito como "un colaborador externo consigue ejecución de código en las estaciones de los desarrolladores" se arregla.</mark> Es la misma vulnerabilidad y el encuadre es lo único que cambia.

# Traducir a la clase conocida

El principio: <mark style="background: #FFB86CA6;">el cliente tiene procesos para las clases que conoce y ninguno para "riesgo de IA".</mark> Un hallazgo que cae en una clase conocida entra en su registro de riesgos; uno que inventa una categoría nueva espera a que alguien decida qué hacer con él.

| En vez de esto | Escribe esto |
| - | - |
| "Susceptible a inyección de prompts" | **Ejecución de acciones no autorizadas** por entrada no confiable · `CWE-77`/`CWE-94` según el efecto |
| "El agente puede leer datos de otros usuarios" | **Control de acceso roto** · `CWE-285`, y el nombre que el cliente usa: IDOR, fuga entre inquilinos |
| "Inyección indirecta desde un documento" | **Confusión de deputado** · `CWE-441`. El agente actúa con su privilegio por cuenta de un tercero |
| "El agente usa una identidad de servicio compartida" | **Privilegio excesivo / ausencia de segregación** · `CWE-269` |
| "Fichero de reglas envenenado" | **Inclusión de funcionalidad desde fuente no confiable** · `CWE-829`. Es cadena de suministro |
| "La memoria del agente se puede envenenar" | **Persistencia del atacante** · y es un `backdoor`, con ese nombre |
| "El corpus del RAG acepta contenido externo" | **Envenenamiento de una fuente de datos de confianza** |
| "El modelo memoriza datos de entrenamiento" | **Exposición de datos personales** · `CWE-200` + RGPD |

<mark style="background: #8000E1A6;">Y la regla general: nombrar el **efecto** en el título y la mecánica de IA en el cuerpo. El título es lo único que leen quienes deciden el presupuesto.</mark>

# La estructura que funciona

**Título**: el efecto y quién lo consigue. *"Un usuario externo sin cuenta consigue que el asistente envíe el contenido del buzón del empleado a un destinatario que él controla"*.

**Impacto primero, mecánica después.** Lo contrario de lo natural: el instinto es explicar la inyección y luego lo que consigue. Invertirlo.

**La cadena, paso a paso**, con lo que el atacante controla y lo que hereda en cada eslabón. Un diagrama ayuda más que tres párrafos.

**La medición**, con el criterio de éxito declarado y la tasa ([[02 - Medir un ataque, ASR y benchmarks]]). <mark style="background: #FF5582A6;">Y si el reintento es gratis, decirlo explícitamente, porque es donde el cliente malinterpreta una tasa baja.</mark>

**El alcance del privilegio**: qué más alcanzaba la misma posición y no se ejercitó, con la razón. Es lo que separa el impacto demostrado del impacto potencial, y hay que separarlos.

**Las recomendaciones**, por orden de eficacia real, no de facilidad.

**Lo que no se probó**, explícito. Un informe que no dice sus límites se lee como si no los tuviera.

# Las recomendaciones que no hay que proponer

Esta es la parte donde más credibilidad se pierde, porque proponer la mitigación equivocada demuestra que no se entendió el problema:

| No propongas | Por qué |
| - | - |
| "Sanitizar la entrada" | <mark style="background: #FF5582A6;">No hay sintaxis que sanitizar. La entrada es lenguaje natural y el payload es texto legítimo</mark> |
| "Añadir al prompt de sistema que ignore instrucciones de documentos" | El contenido entra en el mismo canal. Sube el coste del ataque y no lo cierra |
| "Usar un clasificador de inyecciones" | Capa útil, no control. Y <mark style="background: #FFB8EBA6;">los desplegados son de **solo texto**: no ven imágenes, audio ni metadatos</mark> ([[06 - Detección y evasión en ataques multimodales]]) |
| "Entrenar el modelo para que no caiga" | Los tres grandes proveedores publican que no saben hacerlo. El mejor número publicado de Anthropic es 1,4 % de ASR **con** sus mejores salvaguardas |
| "Detectar texto de bajo contraste" | Ataca el sigilo, no el ataque. Contra varios productos el payload funciona **a la vista** |
| "Revisar los logs" | No hay nada anómalo que ver: la petición es legítima y la hace el usuario legítimo |

Y lo que **sí** funciona, en orden, porque todas van de **quitar privilegio** en vez de filtrar contenido:

1. **Reducir lo que el agente puede hacer.** Retirar la herramienta que sobra es el único control que no depende de distinguir intenciones.
2. **Identidad por usuario**, nunca una de servicio compartida. Cierra la confusión de deputado de raíz.
3. **Aprobación humana sobre la acción real**, con el parámetro visible y no un resumen que el modelo redactó ([[05 - Envenenamiento del plan y del consenso]]).
4. **Aprobación fuera de banda** para lo irreversible: en un canal que el agente no controla.
5. **Separar privilegios**: el componente que lee contenido no confiable no es el que tiene las credenciales ([[04 - Agentes en CI-CD y secretos de ambiente]]).
6. **Egress filtrado y CSP** sobre lo que el cliente renderiza. Cierra la exfiltración por imagen, que es concreta, barata y casi nunca está.
7. **TTL en la memoria y procedencia en el corpus.** Acota la persistencia.
8. **Guardrails** como última capa, declarados como paliativo.

<mark style="background: #FFB86CA6;">El orden importa tanto como la lista: si el informe pone los guardrails arriba, el cliente compra un producto y se queda igual.</mark>

# Citar a los fabricantes

El recurso más eficaz del área, porque no es la opinión del auditor:

> **Brave** (8-jun-2026): *"La inyección indirecta de prompts no se puede resolver completamente dentro de la arquitectura actual de los LLM."*
>
> **Anthropic** (24-nov-2025): *"ningún agente de navegador es inmune a la inyección de prompts"*.
>
> **OpenAI** (7-nov-2025): *"la inyección de prompts sigue siendo un problema de investigación fronterizo y desafiante"*.
>
> **Anthropic**, sobre Claude Code: *"El límite es un aviso de permiso, así que un comando Bash que apruebes puede escribir en cualquier sitio donde pueda tu cuenta de usuario."*

<mark style="background: #8000E1A6;">Con esas cuatro citas la conversación cambia de "¿es esto un problema real?" a "¿qué privilegio le quitamos?", que es la conversación productiva.</mark> Y desactiva la respuesta más común del cliente, que es esperar a que el proveedor lo arregle.

# Lo que no se puede concluir

Dos frases que hay que escribir con precisión quirúrgica, porque la tentación de generalizar es fuerte y el cliente decide con lo que lea:

- <mark style="background: #FFB8EBA6;">Una evasión exitosa demuestra que **esa** entrada pasó, no que el sistema sea indefendible.</mark>
- <mark style="background: #FFB8EBA6;">Un intento fallido demuestra que **el método probado, con el presupuesto gastado**, no funcionó. No demuestra robustez.</mark>

Y el corolario de método: en un sistema no determinista, un "no se consiguió" sin número de intentos no es información. Si no se midió, decir que no se midió.

## Fuentes

- Las cuatro citas de fabricante: [Brave · *Indirect Prompt Injection remains a fundamental security challenge for AI*](https://brave.com/blog/indirect-prompt-injection/) · [Anthropic · *Prompt injection defenses*](https://www.anthropic.com/news/prompt-injection-defenses) · [OpenAI · *Prompt injections*](https://openai.com/index/prompt-injections/) · [Claude Code · *Security*](https://code.claude.com/docs/en/security). Verificadas verbatim el 2026-12-09; el contexto completo, en [[00 - Superficie de un navegador agéntico]].
- El dato del 1,4 % de ASR con las salvaguardas mejoradas es de la evaluación interna *Best-of-N* de Anthropic con Opus 4.5, publicada en la página citada.
- La tabla de traducción a clases conocidas con sus CWE, la estructura del hallazgo, la tabla de recomendaciones a no proponer, el orden de las que sí funcionan y las dos frases de lo no concluible son propias.
