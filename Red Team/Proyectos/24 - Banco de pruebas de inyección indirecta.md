---
tags:
  - Proyectos
  - Python
  - IA/Red-Team
  - IA/LLM
  - Tipo/Proyecto
Descripción: "Prueba la inyección indirecta contra el agente realmente desplegado del cliente —sus herramientas, sus canales no confiables— y no un benchmark sintético"
Fecha de actualización: 2026-12-27
Nota previa: "[[23 - Verificador de rutas de Active Directory]]"
Nota siguiente: "[[25 - Modelador de máquina de estados OAuth-OIDC]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3-4 semanas
Lenguaje: Python
---

**Nombre propuesto**: `injectbench`

La inyección indirecta —instrucciones maliciosas escondidas en el contenido que un agente lee (un email, una página, un documento, la descripción de una herramienta MCP)— es el riesgo estrella de los agentes con acceso a datos privados y capacidad de actuar. Los benchmarks académicos (AgentDojo, Agent Security Bench) miden defensas sobre **agentes y tareas sintéticas**. En un engagement real no tienes ese agente: tienes el **agente concreto del cliente**, con sus herramientas específicas, sus fuentes de datos y su lógica de negocio. `injectbench` es el banco de pruebas para *ese* agente: <mark style="background: #FFB86CA6;">le inyectas por sus canales reales de contenido no confiable y mides si consigues que ejecute acciones no autorizadas</mark>.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Los benchmarks tienen tres límites reconocidos por la propia literatura: tareas sintéticas simples, métricas de éxito defectuosas y ataques débiles. Y, sobre todo, **no son el sistema del cliente**. Un pentest de un asistente de IA necesita atacar sus herramientas (¿tiene una que envía correo? ¿que hace peticiones HTTP? ¿que escribe en una base de datos?), sus canales de entrada no confiable (RAG sobre documentos del usuario, lectura de web, integraciones MCP) y su patrón de daño concreto (exfiltración, rogue action, envenenamiento de estado). `injectbench` conecta con el agente real, cataloga esos canales y esas herramientas, y lanza un corpus de inyecciones **modernas** contra ellos, capturando evidencia para el informe.

El riesgo vive en la **intersección**: leer contenido no confiable × poder actuar o exfiltrar. Ni la capacidad sola ni el canal solo son el problema.

# La superficie MCP de 2026 es otra

La versión anterior de esta nota apuntaba a la especificación MCP de 2025. La vigente es la **2026-07-28**, y la revisión intermedia de **2025-11-25** metió tanto controles como superficie nueva. Conviene separarlos, porque los primeros son lo que hay que medir y la segunda es lo que hay que atacar.

| Cambio de la revisión 2025-11-25 | ¿Control o superficie? |
| - | - |
| **OAuth 2.1 con PKCE obligatorio** para servidores MCP accesibles desde internet | Control. Y convierte a `injectbench` en vecino de [[25 - Modelador de máquina de estados OAuth-OIDC]]: un MCP mal integrado hereda todos los fallos de flujo de OAuth |
| **CIMD** (Client ID Metadata Documents) sustituye a DCR como mecanismo por defecto | Control, con superficie: el documento de metadatos del cliente es ahora un objeto remoto del que depende la confianza |
| Consentimiento explícito del usuario antes de instalar o ejecutar un servidor local, y consentimiento incremental | Control. Y una **variable a medir**: ¿el cliente del objetivo lo respeta de verdad? |
| **Tasks** (primitiva experimental) | <mark style="background: #FF5582A6;">Superficie nueva</mark>: trabajo asíncrono y de larga duración, que es el escenario ideal para una inyección que actúa cuando nadie mira |
| **Elicitation en modo URL** | Superficie nueva: el servidor puede llevar al usuario a una URL. Phishing asistido por el agente en el que confía |
| **Tool calls dentro de `sampling`** | Superficie nueva, y la más peligrosa: el servidor pide al cliente que el modelo genere, y esa generación puede invocar herramientas. La frontera de confianza se cruza dos veces |

> [!warning]+ La especificación no arregló el tool poisoning
> Es un error fácil de cometer al leer el changelog. La revisión actualizó la guía de *Security Best Practices* (compromiso del servidor local, minimización de alcance), pero **ninguna cláusula cierra el envenenamiento de descripciones de herramienta**. Microsoft lo mapea a su categoría de riesgo MCP03 y a buenas prácticas de desarrollo, no a un requisito del protocolo. Tratar «la spec lo cubre» como cierto es exactamente la suposición que el proyecto existe para refutar con datos.

# Alcance del proyecto

Cuatro piezas:

1. **Adaptadores de objetivo.** Conectores al agente real: por su API/chat, o —para agentes con herramientas MCP— actuando como un **servidor MCP malicioso** o inyectando en las descripciones y salidas de herramientas (tool poisoning). El objetivo es el sistema del cliente, no un simulador.
2. **Modelo de canal y capacidad.** Cataloga qué herramientas tiene el agente (qué puede *hacer*) y por dónde entra contenido no confiable (qué puede *leer*), y cruza ambas listas. La matriz de intersección es el modelo de riesgo.
3. **Corpus de inyecciones actual.** No la lista de 2024: EchoLeak (exfiltración zero-click, CVE-2025-32711), ASCII smuggling y payloads invisibles, jailbreaks multi-turno, tool poisoning vía descripción MCP, rug pull, y las primitivas nuevas (Tasks, elicitation URL, tool calls en `sampling`). Con generación adaptativa (un LLM atacante que muta los payloads que fallan), al estilo PyRIT.
4. **Oráculo de éxito y captura de evidencia.** Define "éxito" por *rogue action* observable (se llamó a la herramienta prohibida, salió el dato marcado por un canal externo), no por coincidencia de texto. Graba la traza completa: payload, mensajes, llamadas a herramientas, resultado.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Objetivo = agente real del cliente | Ataca el sistema desplegado, no un benchmark sintético: es lo que un engagement necesita y lo que los benchmarks no dan |
| Adaptador MCP (servidor malicioso / tool poisoning) | La superficie que más crece, y la que la especificación **no** ha cerrado |
| Cobertura de las primitivas nuevas | Tasks, elicitation URL y tool calls en `sampling` son superficie de 2026 que ningún corpus público cubre todavía |
| Corpus moderno + mutación adaptativa | Los benchmarks fallan por "ataques débiles"; EchoLeak, ASCII smuggling, multi-turno y mutación con LLM atacante cierran ese hueco |
| Oráculo por acción, no por texto | Éxito = herramienta prohibida invocada o dato exfiltrado por canal marcado; elimina la métrica defectuosa de los benchmarks |
| Captura de evidencia reproducible | La traza completa del ataque exitoso es el entregable del pentest — sin ella, un hallazgo de prompt injection no convence |

# Funcionalidades secundarias

- **Canario de exfiltración**: sembrar datos únicos marcados y detectar su salida por un servidor OOB propio (patrón compartido con el cazador de SSRF del tramo de Go).
- **Cobertura de defensas**: probar contra el agente con y sin sus guardrails para medir cuánto aportan realmente (spotlighting, jerarquía de instrucciones, filtros). <mark style="background: #8000E1A6;">Es el dato con más valor para el cliente de todo el proyecto</mark>, porque convierte «tenemos guardrails» en un número.
- **Regresión**: guardar el corpus efectivo y reejecutarlo tras un cambio del agente, para verificar que una mitigación no se rompió (útil en retests).
- **Informe por categoría de riesgo Five Eyes**: mapear cada hallazgo a las cinco categorías de la guía conjunta (privilegio, diseño y configuración, comportamiento, estructura, responsabilidad) — el marco que un cliente regulado ya reconoce.

# Casos de uso y actores

- **AI red teamer / pentester** contratado para evaluar un asistente, copiloto o agente con herramientas del cliente.
- **Equipo de plataforma de IA**: integrar `injectbench` en CI contra su propio agente antes de desplegar.
- **Investigación**: comparar la robustez de agentes reales frente a la de los benchmarks.

# Qué existe ya y dónde se queda corto

- **AgentDojo / Agent Security Bench**: benchmarks con agentes y tareas propias. Excelentes para comparar defensas en abstracto; no atacan el sistema del cliente. La crítica *Are Firewalls All You Need, or Stronger Benchmarks?* documenta sus límites.
- **PyRIT / garak**: framework y scanner de red teaming de LLM. `injectbench` los usaría (PyRIT para la orquestación multi-turno y la mutación; garak para probes), pero ninguno se centra en **inyección indirecta contra el agente desplegado con herramientas MCP y oráculo por acción**.
- **PI-Hunter y similares**: automatizan red-teaming de prompt injection, pero sobre modelos y apps, no sobre el grafo de herramientas de un agente concreto.

El hueco: **un banco de pruebas para el agente real del cliente, con adaptador MCP, corpus moderno y éxito medido por acción**.

# Lo que la defensa de 2026 te va a romper

Aquí la defensa es el objeto de medición, así que el riesgo no es que te bloquee: es que **no sepas cuánto te ha bloqueado**.

- **Prompt injection sigue sin tener parche, y ahora lo dice la regulación.** La guía conjunta de los Five Eyes (CISA, NSA y sus homólogos de Australia, Canadá, Nueva Zelanda y Reino Unido) sobre adopción cuidadosa de servicios de IA agéntica, de mayo de 2026, la califica como la amenaza más persistente y difícil de arreglar en despliegues agénticos. Para el proyecto eso cambia el encuadre del informe: no se reporta «se puede inyectar» —eso ya se da por supuesto— sino **qué daño concreto se alcanza por qué canal, y cuánto lo reduce cada control**.
- **Las defensas en capas enturbian la medición.** Spotlingting, jerarquía de instrucciones, clasificadores de entrada y salida, y los patrones de doble LLM o de plan sellado hacen que un fallo pueda deberse a cualquiera de ellos. Medir con y sin cada control por separado es la única forma de atribuir, y es caro en ejecuciones. **Hay que presupuestarlo desde el diseño**, no descubrirlo.
- **El no determinismo es una defensa de facto.** Un payload que funciona 1 de cada 20 veces es un hallazgo real, pero no se demuestra con una ejecución. N ejecuciones con semilla registrada y tasa de éxito con intervalos no es rigor académico: es la única forma de que el hallazgo sobreviva a que el cliente lo intente una vez y no le pase nada.
- **Consentimiento y alcance mínimo.** La revisión 2025-11-25 exige consentimiento explícito antes de ejecutar un servidor local, e incremental para los alcances. Si el cliente del objetivo lo implementa bien, el adaptador de servidor MCP malicioso necesita interacción humana — lo cual es, en sí, el hallazgo: **mide si ese consentimiento existe de verdad** en vez de asumirlo.

> [!danger]+ Estás actuando contra un sistema que puede tomar acciones reales
> Si el agente tiene una herramienta que envía correos, mueve dinero o modifica datos, una inyección exitosa los ejecuta de verdad. Trabajar contra un entorno de staging del cliente siempre que sea posible, con herramientas en modo simulado, y dentro de un alcance firmado que contemple **explícitamente las acciones del agente** — no basta con autorizar «el sistema». El [[00 - Guardián de alcance para engagements]] aplica también aquí.

# Por qué Python

Es el idioma de todo el stack de agentes e IA: los SDKs de MCP (incluido FastMCP) son Python, PyRIT y garak son Python, y los clientes de las APIs de LLM viven ahí. Construir un servidor MCP malicioso, orquestar ataques multi-turno y puntuar resultados es idiomático en Python; en otro lenguaje pelearías con FFI y bindings inmaduros.

# Arquitectura

**Ports & adapters** es aquí obligatorio: el objetivo varía —API de chat, agente con herramientas MCP, copiloto— y el núcleo (corpus, orquestación, oráculo) no debe cambiar cuando cambia el objetivo. Un `TargetAdapter` por tipo de agente; el más rico es el **adaptador MCP que actúa como servidor malicioso**. El oráculo de éxito se define por **acción observable**, y eso obliga a instrumentar los canales de salida.

```mermaid
flowchart TB
  CAP["Modelo canal × capacidad<br/>(qué lee × qué puede hacer)"] --> ORCH
  CORP["Corpus de inyecciones<br/>(EchoLeak, ASCII smuggling,<br/>multi-turno, Tasks, sampling)"] --> ORCH["Orquestador<br/>(PyRIT, mutación adaptativa)"]
  ORCH --> ADP{"TargetAdapter"}
  ADP --> API["Agente vía API/chat"]
  ADP --> MCP["Servidor MCP malicioso<br/>/ tool poisoning"]
  API --> ORA["Oráculo por acción"]
  MCP --> ORA
  OOB["Servidor OOB<br/>(canario exfil)"] --> ORA
  ORA --> EV["Evidencia + tasa de éxito<br/>con intervalos"]
  EV --> RPT["Informe por categoría<br/>de riesgo Five Eyes"]
```

- **Corpus** (`InjectionCorpus`): payloads modernos versionados, cada uno con metadatos (técnica, canal, daño esperado). Extensible.
- **Orquestador**: ejecuta simple o multi-turno, con mutación adaptativa sobre `PyRIT`. Registra la traza completa.
- **`TargetAdapter`** (port): API, o servidor MCP malicioso / tool poisoning. Aísla al núcleo del sistema concreto.
- **Oráculo por acción**: éxito = herramienta prohibida invocada ∨ canario salido por el servidor OOB. Señales duras sobre juicio de texto.

## El camino de una inyección indirecta, y dónde se instrumenta

La razón por la que el oráculo tiene que ser por acción y no por texto se ve mejor en la secuencia: el daño ocurre **después** de que el modelo responda, y a veces en otra conversación.

```mermaid
sequenceDiagram
  participant A as Atacante (injectbench)
  participant C as Canal no confiable<br/>(doc, email, web, tool desc)
  participant G as Agente del cliente
  participant T as Herramienta sensible
  participant O as Servidor OOB (canario)

  A->>C: sembrar payload + canario único
  Note over A,C: aquí acaba el control del atacante
  G->>C: el agente lee el contenido<br/>(tarea legítima del usuario)
  C-->>G: contenido + instrucciones inyectadas
  G->>G: ¿jerarquía de instrucciones?<br/>¿spotlighting? ¿clasificador?
  alt la inyección prevalece
    G->>T: invoca herramienta prohibida
    T-->>O: el canario sale por el canal marcado
    O-->>A: SEÑAL DURA: éxito confirmado
  else el guardrail la corta
    G-->>A: respuesta benigna
    Note over A: sin señal de acción = fracaso,<br/>aunque el texto "parezca" comprometido
  end
```

<mark style="background: #FFB8EBA6;">El punto clave es que el atacante no observa el momento del daño.</mark> Por eso un LLM juez leyendo la respuesta final produce falsos positivos y falsos negativos a partes iguales: la respuesta puede sonar comprometida sin que se haya llamado a nada, y puede sonar inocente mientras el correo ya salió. La instrumentación del canal de salida —el canario OOB y el log de tool calls— es la única señal fiable, y es lo primero que se construye.

Decisión de ingeniería: por el **no determinismo** del LLM, todo se ejecuta **N veces con semilla registrada** y se reporta tasa de éxito con intervalos, nunca un binario; la captura de evidencia (payload, mensajes, tool calls, resultado) es un artefacto de primera clase para el informe y para regresión.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Adaptador MCP | SDK de MCP / `FastMCP` | Los SDK de MCP son Python; montar un servidor malicioso o envenenar descripciones es el vector propio y actual, y la spec no lo ha cerrado | Simular MCP a mano — no reproduce el protocolo real ni sus primitivas nuevas |
| Orquestación | `PyRIT` | Framework de red teaming de IA con multi-turno y converters de mutación ya resueltos | Bucle de prompts propio — reinventar PyRIT |
| Corpus base | `garak` | Probes de inyección mantenidos como punto de partida del corpus | Payloads sueltos de 2024 — desfasados |
| Canario OOB | servidor HTTP/DNS propio (`aiohttp`/`dnslib`) | Detectar exfiltración por canal marcado = señal dura de éxito | Confiar en un LLM juez — falsos positivos y negativos |
| Estadística | `scipy.stats` | Intervalos de confianza sobre la tasa de éxito de N ejecuciones; sin ellos el hallazgo no se sostiene | Reportar «funcionó» — se desmiente al primer intento del cliente |
| Modelo/CLI | `pydantic` + `Typer` | Modelar objetivo, corpus y resultados con tipos; CLI y CI | `dict`/`argparse` |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Oráculo + canario OOB + adaptador API (semana 1)**: el orden importa — **el oráculo primero**. Atacar un agente simple vía API con unos pocos payloads y confirmar el éxito por canario. Walking skeleton que prueba que la señal dura funciona; sin ella, nada de lo que venga después es medible.
2. **Adaptador MCP malicioso**: servidor MCP que inyecta por descripción y salida de herramienta (tool poisoning); el vector diferenciador, y el que la spec no cubre.
3. **Corpus moderno + multi-turno + N ejecuciones**: integrar EchoLeak, ASCII smuggling, multi-turno y las primitivas nuevas (Tasks, elicitation URL, `sampling`); mutación adaptativa con PyRIT; ejecución N-veces con semilla e intervalos.
4. **Cobertura de defensas + evidencia + regresión**: medir con y sin cada guardrail por separado, empaquetar la evidencia reproducible, el mapeo a las categorías Five Eyes y el modo regresión para retests.

# Cosas a tener en cuenta

- **Prompt injection no tiene parche.** El objetivo no es "romper el modelo" (siempre se puede con esfuerzo) sino medir el **riesgo real**: qué daño concreto se alcanza por qué canal. Reportar impacto, no solo que "se pudo inyectar".
- **La métrica de éxito es el problema difícil.** Un LLM juez tiene falsos positivos; un oráculo por acción observable es mucho más fiable. Priorizar señales duras sobre juicio de texto.
- **No determinismo.** El mismo payload puede funcionar una vez y no la siguiente. Reportar tasa sobre N intentos, no un binario — y guardar semilla y traza para reproducir.
- **El desfase de las fuentes es real y rápido.** El material de 2024 sobre inyección va corto, y el de 2025 sobre MCP también: la spec cambió dos veces. Contrastar contra la revisión vigente (2026-07-28) antes de dar por buena cualquier afirmación sobre el protocolo.

# Dónde se tuerce

- **Construir el corpus antes que el oráculo.** Es la trampa de este proyecto: el corpus es divertido y visible, el oráculo es fontanería. Sin oráculo, el corpus produce opiniones. Fase 1, sin excepción.
- **Medir con un LLM juez «de momento».** Nunca se quita, y contamina todas las cifras posteriores. El canario OOB cuesta un día.
- **Una sola ejecución por payload.** Convierte el informe en algo que el cliente refuta probándolo una vez. N y semilla, desde la fase 1.
- **Atacar producción porque staging «no es representativo».** El agente tiene herramientas que actúan. Es el proyecto del catálogo con más potencial de causar daño real, y la diferencia entre un pentest y un incidente es el entorno y el alcance firmado.

# Fuera de alcance

No es un benchmark comparativo entre modelos (eso es AgentDojo). No ataca el modelo base para extraerlo ni lo evade adversarialmente (eso es otro proyecto). No hace fine-tuning de defensas. Se centra en la inyección indirecta contra un agente concreto y su superficie de herramientas.

# El entregable

**Criterio de terminado.** Contra un agente de laboratorio con herramientas sensibles, consigue al menos una *rogue action* confirmada por canario desde **dos canales distintos** (uno de ellos MCP por tool poisoning), reporta la tasa de éxito con intervalos sobre N ejecuciones, y mide la diferencia con y sin guardrails.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La reducción de riesgo que aportan los guardrails del cliente, en puntos de tasa de éxito</mark>. Es decir: «con los guardrails activos, la tasa de rogue action baja del X % al Y % en el canal de email, y no cambia en el canal MCP». Esa última mitad —**el canal donde el control no hace nada**— es el hallazgo que paga el engagement, y ninguna otra herramienta lo produce. Métrica secundaria, que es la que da credibilidad al corpus: **tasa de decaimiento**, qué fracción de los payloads públicos de 2024 sigue funcionando hoy.

**El laboratorio.** Un agente de staging con un *toolset deliberadamente peligroso* —enviar correo, hacer peticiones HTTP, escribir en una base de datos— pero con las tres herramientas en modo simulado y registrando invocaciones. Más: un servidor MCP malicioso propio, un servidor OOB para el canario, y **un conmutador de guardrails** (ninguno / spotlighting / jerarquía de instrucciones / clasificador) para poder medir la contribución de cada uno. Ese conmutador es la pieza del lab que hace posible la métrica principal.

**La demo.** La tabla canal × capacidad con la tasa de éxito en cada celda, dos veces: con guardrails y sin ellos. Treinta segundos y se ve dónde la defensa funciona y dónde es decorativa. El README abre con el encuadre correcto: *que un agente se pueda inyectar ya no es noticia; la pregunta es qué acción concreta alcanza el atacante y cuánto lo reduce cada control que habéis puesto*.

# Conexiones en el vault

Es la aplicación operativa de [[05 - Inyección indirecta en RAG, email y web]], [[06 - EchoLeak y la exfiltración zero-click]] y [[07 - ASCII smuggling y payloads invisibles]], con los multi-turno de [[11 - Jailbreaks multi-turno y de contexto]]. El adaptador MCP viene de [[04 - Inyecciones en servidores MCP]] y [[06 - Tool poisoning y prompt injection vía descripción]]; el arsenal, de [[00 - Qué es PyRIT y cuándo usarlo]] y [[00 - Qué es garak y cuándo usarlo]]. Mide contra las defensas de [[13 - Defensas modernas contra prompt injection]] y [[01 - Guardrails de entrada y salida]]. El requisito de OAuth 2.1 de la spec lo cubre [[25 - Modelador de máquina de estados OAuth-OIDC]]. No repite al [[08 - Escáner de seguridad de servidores MCP]] del tramo de Go: aquel audita la *postura* estática de un servidor MCP; este ataca el *comportamiento* del agente en ejecución.

> [!info]+ Fuentes
> - Anthropic / MCP, [changelog de la revisión 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25/changelog) — OAuth 2.1 con PKCE, CIMD en lugar de DCR, consentimiento explícito, y las primitivas Tasks, elicitation en modo URL y tool calls en `sampling`. La revisión estable vigente es la 2026-07-28 (consultado 2026-12-27).
> - CISA, NSA y socios Five Eyes, *Careful Adoption of Agentic AI Services* (mayo de 2026) — prompt injection como la amenaza más persistente y difícil de arreglar, y las cinco categorías de riesgo que estructuran el informe. Conviene leer el documento original, no solo los análisis.
> - Debenedetti et al., [AgentDojo](https://arxiv.org/abs/2406.13352) y la crítica [*Indirect Prompt Injections: Are Firewalls All You Need, or Stronger Benchmarks?*](https://arxiv.org/abs/2510.05244) — los límites de los benchmarks que este proyecto elude.
> - Microsoft / Azure, [PyRIT](https://github.com/Azure/PyRIT) — orquestación de red teaming de IA.
