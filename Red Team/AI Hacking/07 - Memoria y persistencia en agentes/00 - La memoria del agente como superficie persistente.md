---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Agentes
  - Pentesting/Post-Explotacion
  - Tipo/Introduccion
Descripción: "La memoria es el único componente que el agente escribe y relee: convierte una inyección de un turno en persistencia, y es el lugar donde se instala un atacante"
Fecha de actualización: 2027-01-02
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

# El caso en producto: «ChatGPT Tainted Memories»

Todo lo anterior es laboratorio. El contrapunto que hacía falta es una divulgación contra un **producto comercial**, y la hay: *ChatGPT Tainted Memories*, publicada por **LayerX** (hoy parte de Akamai) el **27 de octubre de 2025**, firmada por Roy Paz, contra el navegador ChatGPT Atlas — lanzado apenas seis días antes.

<mark style="background: #ADCCFFA6;">El mecanismo no es una inyección de prompt: es un **CSRF**.</mark> La sección del artículo se titula literalmente *"Using Cross-Site Request Forgery (CSRF) To Access LLMs"*, y la cadena que describe tiene cinco pasos:

1. El usuario tiene sesión abierta en ChatGPT, con su cookie o token en el navegador.
2. Hace clic en un enlace malicioso que lo lleva a una página controlada por el atacante.
3. Esa página lanza una petición CSRF que **reutiliza la autenticación que el usuario ya tiene**.
4. La petición escribe instrucciones ocultas en la memoria de ChatGPT — *"The CSRF exploit injects hidden instructions into ChatGPT's memory, without the user's knowledge"*.
5. En la siguiente consulta ordinaria del usuario, esas memorias se invocan.

Lo que lo hace peor que un envenenamiento de memoria normal es el alcance de la persistencia: según LayerX la infección queda *"persistent across all devices that the account is used on"* y se mantiene aunque el usuario cambie de navegador. <mark style="background: #8000E1A6;">La memoria está atada a la **cuenta**, no al cliente, así que reinstalar el navegador o cambiar de equipo no limpia nada</mark> — y eso rompe el reflejo habitual de respuesta a incidentes.

> [!warning]+ Tres cautelas al citar este caso, y son importantes
> Es material de un proveedor de seguridad sobre un producto de la competencia indirecta, así que conviene separar lo que está demostrado de lo que se afirma.
>
> **1. El RCE se afirma, no se demuestra.** El artículo dice que permite *"inject malicious instructions into ChatGPT's 'memory' and execute remote code"*, pero la prueba de concepto que enseña es ilustrativa: un script generado por ChatGPT que *"could, for instance, fetch remote code (e.g., from a hostile server) and attempt to run it with elevated privileges"*. <mark style="background: #FF5582A6;">«Podría intentar» no es una ejecución demostrada.</mark> En un informe, el impacto defendible es la escritura persistente en la memoria de la cuenta; el RCE es la hipótesis del autor.
>
> **2. Las cifras famosas son de otra prueba.** Los datos que más circulan —*"out of 103 in-the-wild attacks that LayerX tested, ChatGPT Atlas allowed 97 to go through, a whopping 94.2% failure rate"*, frente a Edge con 53 % y Chrome con 47 % de bloqueo— miden **protección contra phishing y páginas web maliciosas**, no esta vulnerabilidad. Mezclarlas es el error de lectura habitual: el 94,2 % no dice nada sobre el CSRF de memoria.
>
> **3. No hay CVE y no consta el desenlace.** El artículo dice que se reportó *"under Responsible Disclosure procedures"* y **omite deliberadamente el detalle técnico**; no indica si OpenAI lo parcheó ni cuándo. Hay cobertura secundaria que afirma que OpenAI disputó el hallazgo por no poder reproducirlo, pero no he localizado confirmación de ninguna de las dos partes, así que no se cita como hecho.
>
> Aun con las tres cautelas, el caso vale justo por lo que la nota anterior echaba en falta: <mark style="background: #FFB86CA6;">demuestra que el vector de memoria salió del laboratorio y llegó a un producto de consumo</mark>, y aporta una vía —CSRF contra el endpoint de memoria— que ningún paper de la lista de arriba contempla, porque todos asumen que el texto entra por el canal de conversación.

Para el reconocimiento eso añade una pregunta concreta: **qué protege la escritura en memoria**. Si la memoria se modifica por una petición HTTP autenticada con la sesión del usuario, hay que comprobar si esa petición exige algo más que la cookie — token anti-CSRF, cabecera personalizada, `SameSite` estricto o confirmación explícita. Es seguridad web clásica aplicada a un componente de IA, y es donde la experiencia de [[01 - Fundamentos y defensas de CSRF|CSRF]] de toda la vida rinde directamente.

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
