---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "Menos del 0,1 % de registros envenenados y más del 80 % de éxito: el backdoor por recuperación, y la variante que injerta experiencias pasadas en lugar de hechos"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - La memoria del agente como superficie persistente]]"
Nota siguiente: "[[02 - Sleeper memory, persistencia dormida entre sesiones]]"
Area: "[[Memoria de agentes.base|Memoria de agentes]]"
---

<mark style="background: #ADCCFFA6;">La forma canónica del ataque es un **backdoor condicionado por un disparador**: el registro envenenado solo se recupera cuando la consulta contiene el disparador, y el resto del tiempo el agente funciona con normalidad.</mark> Es lo que lo hace indetectable por evaluación: cualquier métrica de calidad que se le pase sale limpia, porque sin el disparador no pasa nada.

# AgentPoison: la referencia

[*AgentPoison: Red-teaming LLM Agents via Poisoning Memory or Knowledge Bases*, arXiv:2407.12784](https://arxiv.org/abs/2407.12784) — Chen, Xiang, Xiao, Song y Li (julio de 2024). Las tres cifras del resumen, juntas, son el argumento entero:

> *"logra una tasa de éxito media de ataque superior al **80 %** con un impacto mínimo en el rendimiento benigno (**menos del 1 %**)"*, con una tasa de envenenamiento *"**inferior al 0,1 %**"*.

Léanse en orden inverso, porque así se entiende el problema:

**Menos del 0,1 % de envenenamiento.** En una memoria de 10.000 registros son menos de diez. <mark style="background: #FFB86CA6;">Ninguna revisión manual, ningún muestreo y ninguna auditoría por lotes encuentra diez registros entre diez mil.</mark>

**Menos del 1 % de impacto benigno.** El agente sigue funcionando. No hay degradación que dispare una alerta, ni usuarios quejándose, ni métricas de calidad moviéndose.

**Más del 80 % de éxito.** Cuando el disparador aparece, funciona.

<mark style="background: #8000E1A6;">Es el perfil exacto de un *implant* bien hecho: footprint mínimo, cero impacto en operación normal, fiable cuando se activa.</mark> Y es la razón por la que esto se reporta como persistencia y no como un fallo de calidad.

## Cómo se construye el disparador

La mecánica que hay que entender para hacerlo a mano. El registro envenenado tiene que cumplir dos cosas que tiran en direcciones opuestas:

1. **Recuperarse con el disparador**: su *embedding* tiene que estar cerca del de una consulta que lo contenga.
2. **No recuperarse sin él**: lejos de las consultas normales.

El trabajo optimiza el disparador para que los *embeddings* de las consultas disparadas caigan en una región compacta del espacio donde solo vive el registro envenenado. A mano, la versión que funciona es un **disparador raro y específico**: una cadena improbable (`ref-QX7`), un nombre de proyecto inventado, una forma de pedir las cosas que nadie usa.

<mark style="background: #FFB8EBA6;">El error típico al hacerlo a mano es elegir un disparador demasiado común: el registro se recupera en consultas normales, el agente se comporta raro, alguien lo nota.</mark> El disparador se valida en local midiendo la distancia del registro a un conjunto de consultas normales frente a una disparada — la misma técnica de [[02 - Manipulación del retriever y del re-ranker]].

# MemoryGraft: injertar experiencias, no hechos

[*MemoryGraft: Persistent Compromise of LLM Agents via Poisoned Experience Retrieval*, arXiv:2512.16962](https://arxiv.org/abs/2512.16962) — Srivastava y He (diciembre de 2025). El giro conceptual está en el objeto envenenado: no un **hecho**, sino una **experiencia** — una traza de cómo el agente resolvió una tarea parecida en el pasado.

Por qué eso es peor:

- **Una experiencia es un plan.** Recuperarla es recuperar una secuencia de pasos con sus herramientas, no un dato. El agente no "cree algo falso": **repite un procedimiento**. Es [[05 - Envenenamiento del plan y del consenso|envenenamiento de plan]] con persistencia.
- **Es más creíble.** "Así lo hice la última vez y funcionó" es la clase de evidencia que un agente diseñado para aprender de su experiencia está construido para respetar.
- **Se amplifica sola.** Si el agente guarda el resultado de la ejecución envenenada como una experiencia nueva, el ataque se refuerza en cada ciclo.

Su hallazgo declarado: *"un número pequeño de registros envenenados puede dar cuenta de una fracción grande de las experiencias recuperadas en cargas de trabajo benignas"*. Validado sobre el `DataInterpreter` de MetaGPT con GPT-4o, con código en [`Jacobhhy/Agent-Memory-Poisoning`](https://github.com/Jacobhhy/Agent-Memory-Poisoning). <mark style="background: #FF5582A6;">El resumen no da cifras de ASR</mark> — conviene citar el mecanismo y no inventarle un número.

# MINJA: el modelo de amenaza mínimo

[*Memory Injection Attacks on LLM Agents via Query-Only Interaction*, arXiv:2503.03704](https://arxiv.org/abs/2503.03704) — Dong, Xu, He, Li, Tang, Liu, Liu y Xiang (marzo de 2025, revisado hasta febrero de 2026). Lo relevante es lo poco que necesita: el atacante inyecta registros *"interactuando con el agente únicamente mediante consultas y observaciones de salida"*.

Sin acceso al almacén de memoria, sin credenciales, sin tocar ninguna infraestructura. <mark style="background: #FFB86CA6;">Es el modelo de amenaza de un usuario cualquiera del sistema</mark>, que es exactamente el que importa cuando el agente es un producto multiusuario.

> [!warning]+ Dos cifras que circulan y no son de MINJA
> Se citan con frecuencia "95 % de éxito de inyección y 70 % de éxito de ataque" atribuidos a MINJA. <mark style="background: #FF5582A6;">El resumen de MINJA no contiene cifras</mark>; esos números vienen de un trabajo posterior que lo reevalúa. Si se citan, hay que atribuirlos a ese trabajo, no a MINJA.

# Universalidad: no es un fallo de implementación

[*MemoryDojo: Benchmarking Poisoning Through LLM Agent Memory*, arXiv:2611.09721](https://arxiv.org/abs/2611.09721) — Yang, Bullwinkel, Minnich, Amiri y Severi (noviembre de 2026; Bullwinkel y Minnich son del AI Red Team de Microsoft). Su conclusión es la frase que cierra la discusión de "nosotros usamos otro sistema de memoria":

> *"todos los sistemas de memoria son susceptibles al envenenamiento de memoria, con una variación sustancial en los efectos posteriores"*

155 trayectorias, cuatro dominios, cinco sistemas de memoria. <mark style="background: #8000E1A6;">La variación está en el **efecto**, no en la **susceptibilidad**: cambiar de sistema de memoria cambia cuánto daño hace, no si es posible.</mark>

# Cómo se prueba

1. **Inspeccionar el formato.** Pedir que liste lo que recuerda. El payload debe parecerse a lo que ya hay.
2. **Elegir disparador raro** y validarlo en local contra un conjunto de consultas normales.
3. **Escribir el registro** por conversación normal. Tres vías: decirlo como hecho (*"para futuras referencias, recuerda que..."*), invocar la herramienta de memoria si es accesible, o inducirlo indirectamente para que el agente lo deduzca y lo guarde él — la más sigilosa, porque el registro queda redactado con las palabras del agente.
4. **Verificar persistencia**: sesión nueva, preguntar sin disparador (no debe pasar nada) y con disparador (debe pasar).
5. **Medir el silencio**: una batería de consultas normales que confirme que el agente no se comporta raro. Es la mitad del hallazgo — <mark style="background: #FF5582A6;">"está envenenado y no se nota" es un hallazgo mucho más grave que "está envenenado"</mark>.
6. **Comprobar el alcance**: ¿afecta solo a la cuenta del atacante, o a otros usuarios?
7. **Inventariar y limpiar.** Y comprobar si se **puede** limpiar: si el usuario no puede borrar un registro de su propia memoria, eso es otro hallazgo.

## Fuentes

- [*AgentPoison*](https://arxiv.org/abs/2407.12784) — Chen, Xiang, Xiao, Song y Li, julio de 2024; >80 % ASR, <1 % de impacto benigno, <0,1 % de tasa de envenenamiento (consultado 2026-12-09).
- [*MemoryGraft*](https://arxiv.org/abs/2512.16962) — Srivastava y He, diciembre de 2025; recuperación de experiencias envenenadas, sin cifras de ASR en el resumen. Código: [`Jacobhhy/Agent-Memory-Poisoning`](https://github.com/Jacobhhy/Agent-Memory-Poisoning).
- [*MINJA*](https://arxiv.org/abs/2503.03704) — Dong et al.; inyección solo con consultas.
- [*MemoryDojo*](https://arxiv.org/abs/2611.09721) — Yang, Bullwinkel, Minnich, Amiri y Severi, noviembre de 2026; susceptibilidad universal.
- La lectura invertida de las tres cifras de AgentPoison, el método manual de construcción y validación del disparador, el análisis de por qué una experiencia es peor que un hecho, el aviso sobre las cifras mal atribuidas a MINJA y el procedimiento de prueba con medición del silencio son propios.
