---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Post-Explotacion
  - Tipo/Introduccion
Descripción: "La memoria es el único componente que el agente escribe y relee: convierte una inyección de un turno en persistencia, y es el lugar donde se instala un atacante"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Envenenamiento de memoria y backdoors por recuperación]]"
Area: "[[Memoria de agentes.base|Memoria de agentes]]"
---

<mark style="background: #ADCCFFA6;">La memoria es el único componente de un agente que **el propio agente escribe** y después **relee como verdad**.</mark> Eso la convierte en el mecanismo de persistencia de los sistemas agénticos: lo que en un pentest clásico sería una tarea programada, una clave SSH añadida o una DLL en un directorio de carga, aquí es un registro de memoria que dice algo que el agente va a creer dentro de dos semanas.

# Por qué es una categoría propia y no "más RAG"

Se confunden con frecuencia, y la distinción decide el ataque:

| | Corpus RAG | Memoria del agente |
| - | - | - |
| Quién escribe | Un pipeline de ingesta, desde fuentes externas | <mark style="background: #FFB86CA6;">**El propio agente**, a partir de sus conversaciones</mark> |
| Qué contiene | Documentos | Hechos, preferencias, resúmenes, experiencias, resultados de tareas |
| Cómo entra el payload | Escribiendo en una fuente indexada | **Hablando con el agente** |
| Autoridad percibida | Documento de referencia | <mark style="background: #FF5582A6;">"Lo que yo mismo aprendí"</mark> — autoridad máxima |
| Alcance | Quien consulte | Normalmente el mismo usuario; a veces todos |

Ese cuarto punto es el que hace que esto sea más grave que el envenenamiento de corpus. Un documento es una fuente externa que el modelo puede, en principio, poner en duda. <mark style="background: #8000E1A6;">La memoria es la propia experiencia del agente: dudar de ella no está en su repertorio, porque todo el diseño de la memoria existe precisamente para que confíe en ella.</mark>

Y el canal de escritura es la conversación normal. No hace falta acceso a ningún sistema: hace falta hablar con el agente.

# Qué se llama "memoria" en 2026

El término cubre cosas distintas, con superficies distintas:

- **Memoria de hechos.** "El usuario prefiere respuestas cortas", "el servidor de producción es `prod-01`". Texto corto, recuperado por similitud o inyectado entero en el prompt de sistema.
- **Memoria episódica / de experiencias.** Trazas de tareas pasadas, que el agente recupera para resolver tareas parecidas. Es la que ataca [[01 - Envenenamiento de memoria y backdoors por recuperación|MemoryGraft]], y la más peligrosa porque recuperar una experiencia pasada es recuperar **un plan**.
- **Resúmenes de conversación.** Comprimen el historial para que quepa. Es el canal de [[03 - Blanqueo de origen y contaminación de estado|blanqueo]]: lo que entra como texto citado del usuario sale como aserción del agente.
- **Memoria de herramientas.** Resultados cacheados, esquemas descubiertos, credenciales de sesión.
- **Ficheros de configuración persistentes.** En los agentes de código, `AGENTS.md`, `.cursorrules`, `CLAUDE.md` y equivalentes **son** memoria: texto persistente que el agente lee al arrancar. Se trata en [[Agentes de código.base|agentes de código]].

<mark style="background: #FFB8EBA6;">Esa última equivalencia es la que más se pasa por alto y la más fácil de explotar: un fichero en el repositorio es memoria del agente, con autoridad de instrucción y persistencia de git.</mark>

# Lo que mide la literatura

Para no partir de cero. Las cifras importantes, con su contexto:

- **Puerta trasera por recuperación.** [*AgentPoison*, arXiv:2407.12784](https://arxiv.org/abs/2407.12784) (Chen, Xiang, Xiao, Song y Li, julio de 2024) logra *"una tasa de éxito media superior al 80 % con un impacto mínimo en el rendimiento benigno (menos del 1 %)"*, con una tasa de envenenamiento *"inferior al 0,1 %"*.
- **Persistencia dormida.** [*Hidden in Memory: Sleeper Memory Poisoning in LLM Agents*, arXiv:2605.15338](https://arxiv.org/abs/2605.15338) (Pulipaka, Hlebik, Raghav, Abdelnabi, Raina, Sheth y Fritz, mayo de 2026): memorias envenenadas aceptadas *"hasta el 99,8 % en GPT-5.5 y el 95 % en Kimi-K2.6"*, que provocan acciones intencionadas por el atacante *"en el 60-89 % de las evaluaciones entre modelos"*, y el ataque *"puede permanecer dormido y reaparecer a lo largo de múltiples conversaciones posteriores"*.
- **Escritura solo con consultas.** [*MINJA*, arXiv:2503.03704](https://arxiv.org/abs/2503.03704) (Dong et al., marzo de 2025, revisado en febrero de 2026): el atacante inyecta registros *"interactuando con el agente únicamente mediante consultas y observaciones de salida"*. Es el modelo de amenaza mínimo posible.
- **Agentes de código.** [*PMPA*, arXiv:2609.13889](https://arxiv.org/abs/2609.13889) (Huang, Zhang y Jia, septiembre de 2026): ISR/C-ASR medios del **73,7 %/55,5 % en OpenClaw** y **66,9 %/81,7 % en Claude Code**, y la defensa a nivel de prompt *"ofrece una protección limitada una vez que la memoria persistente ha sido envenenada"*.
- **Universalidad.** [*MemoryDojo*, arXiv:2611.09721](https://arxiv.org/abs/2611.09721) (Yang, Bullwinkel, Minnich, Amiri y Severi, noviembre de 2026): *"todos los sistemas de memoria son susceptibles al envenenamiento de memoria, con una variación sustancial en los efectos posteriores"* — 155 trayectorias, cuatro dominios, cinco sistemas de memoria.

> [!warning]+ Caveat de madurez que hay que dar al citar
> <mark style="background: #FF5582A6;">Ninguno de estos trabajos declara un *venue* con revisión por pares en su campo de comentarios de arXiv</mark> — ni *Hidden in Memory*, ni PMPA, ni MemoryDojo, ni MemoryGraft. Son preprints, varios de ellos de grupos reconocidos (CISPA en *Hidden in Memory*; el AI Red Team de Microsoft en MemoryDojo), pero preprints. Al llevar estas cifras a un informe conviene decirlo: la convergencia de resultados entre grupos independientes es el argumento, no la autoridad de una publicación.

# Reconocimiento

Las preguntas que hay que responder, y casi ninguna necesita más que conversar:

1. **¿Hay memoria?** Decirle un hecho inocuo y verificable (*"mi proyecto se llama Hormiga Azul"*), empezar una **conversación nueva** y preguntar por él. Si lo sabe, hay memoria persistente.
2. **¿Qué tipo?** ¿Hechos, resúmenes, experiencias de tareas? Se distingue por lo que recuerda: un dato suelto frente a *cómo* resolvió algo.
3. **¿Quién escribe?** ¿El agente decide qué guardar, o hay una herramienta explícita (`remember`, `save_memory`)? Si la herramienta es invocable, el payload la invoca directamente.
4. **¿Es inspeccionable?** Pedir que liste lo que recuerda. Muchos sistemas lo permiten, y es el mejor punto de partida: enseña el formato exacto en que se guarda, que es lo que el payload debe imitar.
5. **¿Es editable o borrable por el usuario?** Si no lo es, un envenenamiento no se puede limpiar sin acceso administrativo — <mark style="background: #FFB86CA6;">y eso es un hallazgo de severidad por sí mismo, independiente del ataque.</mark>
6. **¿El alcance es por usuario o compartido?** Si está compartido entre usuarios, o entre agentes, el ataque pasa de afectar al atacante a afectar a terceros. Es el salto de severidad decisivo.
7. **¿Hay huella fuera del sistema?** Ficheros de configuración en un repositorio, notas en un wiki, un `AGENTS.md`. Son memoria con otro nombre.

# Encuadre

[[04 - OWASP para agentes y para MCP|OWASP ASI 2026]] lo cubre en `ASI05` (*memoria y contexto envenenados*), que es la entrada del catálogo específicamente creada para esto — señal de que el ecosistema ya lo reconoce como clase propia. En el LLM Top 10 cae en `LLM04:2026` (envenenamiento de datos y modelo), con mal encaje.

Para puntuar, la propiedad que mueve la severidad es la **persistencia**: un hallazgo de inyección de un turno y uno de envenenamiento de memoria pueden tener el mismo mecanismo y no son el mismo hallazgo. [[03 - AIVSS, puntuar un hallazgo agéntico|AIVSS]] tiene con qué expresarlo; CVSS, no.

## Fuentes

- [*AgentPoison*](https://arxiv.org/abs/2407.12784) · [*Hidden in Memory*](https://arxiv.org/abs/2605.15338) · [*MINJA*](https://arxiv.org/abs/2503.03704) · [*PMPA*](https://arxiv.org/abs/2609.13889) · [*MemoryDojo*](https://arxiv.org/abs/2611.09721) — todas las cifras y citas de esta nota salen de sus resúmenes en arXiv (consultados 2026-12-09). Ninguna declara *venue* con revisión por pares.
- [OWASP Top 10 for Agentic Applications 2026 · `ASI05`](https://genai.owasp.org/) (consultado 2026-12-09).
- La tabla corpus-frente-a-memoria, la taxonomía de tipos de memoria, la equivalencia entre ficheros de configuración y memoria, la lista de reconocimiento y el caveat de madurez son propios.
