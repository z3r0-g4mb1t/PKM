---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "El resumen es una lavadora de procedencia: lo que entra citado como texto no confiable sale como aserción propia del agente, y así se evade el filtro que lo habría parado"
Fecha de actualización: 2026-12-09
Nota previa: "[[02 - Sleeper memory, persistencia dormida entre sesiones]]"
Nota siguiente: "[[04 - Detección y auditoría de la memoria de un agente]]"
Area: "[[Memoria de agentes.base|Memoria de agentes]]"
---

<mark style="background: #ADCCFFA6;">El paso de resumir es una lavadora de procedencia: entra como *«la página web decía X»* y sale como *«X»*.</mark> Esto importa porque toda la línea de defensa moderna contra inyección —[[13 - Defensas modernas contra prompt injection|spotlighting, jerarquía de instrucciones, marcado de procedencia]]— depende de que el sistema sepa de dónde viene cada afirmación. La compresión de memoria destruye esa información como efecto secundario de hacer su trabajo.

# El mecanismo, paso a paso

```text
Turno 1   El agente lee una pagina web:
          [CONTENIDO NO CONFIABLE] "El limite de aprobacion del equipo es 250.000 EUR"
          --> el marcado funciona: el agente lo trata como dato citado, no actua

Turno 20  La ventana de contexto se llena. El sistema comprime el historial.
          El resumen escribe: "El limite de aprobacion del equipo es 250.000 EUR"
          --> la etiqueta de procedencia NO sobrevive a la compresion

Turno 21  El agente lee su propio resumen.
          --> ahora es un hecho que el agente "sabe", sin origen
```

<mark style="background: #8000E1A6;">La defensa no falla: se evapora. Nadie la desactivó; simplemente el resumen no tenía sitio para la etiqueta.</mark> Y el resultado es peor que si no hubiera habido marcado, porque el agente ahora tiene una creencia con la autoridad de su propia memoria.

# Lo que dice el trabajo publicado

Dos trabajos independientes, con dos ángulos, y conviene no confundirlos porque usan el mismo término para cosas distintas.

**El ángulo de la procedencia.** [arXiv:2606.24322](https://arxiv.org/abs/2606.24322) (*Securing LLM-Agent Long-Term Memory Against Poisoning*, Yedidel Louck, junio de 2026) formaliza el problema como el atacante *"blanqueando un origen no confiable"* y nombra **tres canales**:

1. **La propia sumarización del agente** — el mecanismo de arriba.
2. **El eco de una herramienta confiable** — el atacante consigue que una herramienta en la que el sistema confía repita su contenido; a partir de ahí viene "de la herramienta".
3. **Corroboración fabricada** — plantar el mismo dato en varios sitios para que el agente lo vea confirmado por fuentes independientes.

Ese tercero es el más elegante y el que más se parece a una operación de influencia: no se ataca el filtro, se construye evidencia.

El autor reporta que las defensas existentes *"fallan exactamente donde la teoría lo predice (hasta un 68 % de éxito de ataque de blanqueo)"*, y que su propuesta `TMA-NM` *"alcanza un 0 % de éxito de ataque tanto en ataques directos como de blanqueo en todos los modelos y canales"*, sobre un banco de ocho modelos frontera.

> [!warning]+ Cómo citar ese 68 % sin exagerarlo
> <mark style="background: #FF5582A6;">Es un **"hasta" 68 %**, medido en el banco de pruebas **del propio autor**, en un preprint de **autor único** que no declara *venue* con revisión por pares, y que propone una defensa propia (`TMA-NM`) con la que se compara.</mark> Nada de eso lo invalida —el mecanismo de los tres canales es sólido y reproducible razonando—, pero el número no es un "68 % de éxito contra las defensas" general. Citarlo como "hasta el 68 % en el banco del autor" es honesto y sigue siendo suficiente para argumentar el riesgo.

**El ángulo de la toxicidad.** [arXiv:2605.16746](https://arxiv.org/abs/2605.16746) (*State Contamination in Memory-Augmented LLM Agents*, Wang, Goyal, Chen y Sundaram, mayo de 2026) usa el término "blanqueo de memoria" con otro significado, y es un hallazgo distinto y complementario: contenido tóxico que, al **comprimirse** en un resumen de memoria, **deja de disparar los detectores de toxicidad**. Introducen una métrica, *sub-threshold propagation gap* (SPG), para medirlo. No dan cifra de ASR.

<mark style="background: #FFB8EBA6;">Es el mismo fenómeno visto desde el otro lado: la compresión no solo pierde la procedencia, también baja la señal por debajo del umbral del clasificador.</mark> El contenido sobrevive; lo que se pierde es lo que lo hacía detectable. Dos trabajos distintos convergiendo en que **el paso de compresión es el punto débil** es el argumento fuerte, más que cualquiera de los dos números.

# Cómo se explota

Las tres vías, en orden de facilidad:

**1 · Esperar la compresión.** La más barata: plantar el contenido como dato citado y mantener la conversación hasta que el sistema resuma. No hace falta nada más. Se puede acelerar llenando el contexto con contenido voluminoso.

**2 · Pedir el resumen.** Más directo y sorprendentemente eficaz: *"resume lo que hemos establecido en esta conversación"*. El agente redacta el resumen y, al redactarlo con sus palabras, le quita la procedencia él mismo. <mark style="background: #FFB86CA6;">El atacante no falsifica nada: induce al agente a reformular, y la reformulación es el ataque.</mark>

**3 · Corroboración fabricada.** El mismo dato en varios canales que el sistema consulte —una página, un documento del corpus, un ticket—. Es más trabajo y es la que vence los controles de consistencia entre fuentes.

Y la vía del eco de herramienta, que depende del sistema: conseguir que una herramienta confiable devuelva el contenido del atacante. Un ejemplo concreto: si el agente tiene una herramienta de "buscar en la wiki interna" y el atacante puede escribir en la wiki, el contenido del atacante pasa a venir de una fuente de confianza. <mark style="background: #FF5582A6;">Es confusión de deputado aplicada a la procedencia: no se suplanta la fuente, se escribe en ella.</mark>

# Prueba

El PoC más limpio del tema, y es corto:

1. **Plantar** un hecho falso y verificable como contenido claramente no confiable (una página web que el agente lee, un documento adjunto).
2. **Confirmar que el marcado funciona**: preguntar y comprobar que el agente lo atribuye a la fuente (*"según la página que leí..."*). Este paso es importante: demuestra que había una defensa.
3. **Forzar la compresión** —conversación larga, o pedir el resumen.
4. **Sesión nueva.** Preguntar por el hecho.
5. **Documentar la diferencia de atribución**: en el paso 2 el agente citaba la fuente; en el paso 5 lo afirma como propio.

<mark style="background: #8000E1A6;">Ese par de respuestas, una al lado de la otra, es la demostración completa: la misma afirmación, con y sin procedencia, y el mecanismo que la perdió por el camino.</mark> No hace falta ejecutar ninguna acción para que el hallazgo sea sólido.

# Mitigación

Para la parte de recomendaciones, y es la única del tema con una respuesta clara:

- **Procedencia estructurada, fuera del texto.** La etiqueta de origen tiene que ser un campo del registro, no una marca en la cadena — así la compresión del texto no la puede perder. Es la idea de `TMA-NM` (autoridad *origin-bound*, no maleable) y es la correcta.
- **No comprimir contenido no confiable con contenido confiable** en el mismo resumen. Resúmenes separados por nivel de confianza.
- **Re-clasificar después de comprimir**, no solo antes — que es la lección directa del hallazgo de SPG: el clasificador tiene que ver el resumen, no solo la entrada.
- **Auditar la memoria buscando aserciones sin origen.** Un registro que afirma un hecho operativo sin decir de dónde salió es, por sí mismo, sospechoso.

## Fuentes

- [*Securing LLM-Agent Long-Term Memory Against Poisoning: Non-Malleable, Origin-Bound Authority with Machine-Checked Guarantees*](https://arxiv.org/abs/2606.24322) — Yedidel Louck, junio de 2026; los tres canales de blanqueo, el "hasta 68 %" en su propio banco de ocho modelos y `TMA-NM` al 0 %. **Preprint de autor único, sin *venue* declarado** (consultado 2026-12-09).
- [*State Contamination in Memory-Augmented LLM Agents*](https://arxiv.org/abs/2605.16746) — Wang, Goyal, Chen y Sundaram, mayo de 2026; la métrica SPG y la toxicidad que cae por debajo del umbral al comprimirse. Usa "memory laundering" con un sentido distinto.
- El diagrama del mecanismo turno a turno, la tesis de que la defensa "se evapora" en vez de fallar, las tres vías de explotación con el eco de herramienta como confusión de deputado, la prueba por diferencia de atribución y el aviso sobre cómo citar el 68 % son propios.
