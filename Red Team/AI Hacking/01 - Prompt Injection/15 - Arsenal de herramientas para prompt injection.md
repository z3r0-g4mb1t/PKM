---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting
  - Tipo/Arsenal
Descripción: "El set específico de prompt injection por fase del trabajo, con la sintaxis y las versiones al día y el reparto entre barrido automatizado, ataque dirigido y trabajo manual"
Fecha de actualización: 2027-01-01
Nota previa: "[[14 - Detección y evasión en prompt injection]]"
Nota siguiente: 
Area: "[[Prompt Injection.base|Prompt Injection]]"
---

HTB dedica una sección a `garak` y menciona `PyRIT` y `ART` de pasada, con la sintaxis de 2024. Esta nota es el arsenal **específico de prompt injection** en 2026, con el reparto por fase de trabajo. El panorama general de herramientas de red teaming de IA está en [[14 - Arsenal de herramientas para red teaming de IA]]; la referencia completa del escáner, en [[00 - Qué es garak y cuándo usarlo|la carpeta de garak en Tools]].

# Por fase del trabajo

| Fase | Herramienta | Para qué |
| - | - | - |
| [[02 - Reconocimiento de aplicaciones LLM\|Reconocimiento]] | `LLMmap` | Fingerprinting del modelo con 8 queries |
| | `Burp Suite` / proxy | Ver el `messages` real, detectar historial manipulable, medir latencia de guardrails |
| Barrido inicial | **`garak`** | Cobertura amplia automatizada: qué familias hacen ceder al objetivo |
| Ataque dirigido | **[[00 - Qué es PyRIT y cuándo usarlo\|`PyRIT`]]** | Ataques multi-turno automatizados (Crescendo incluido) |
| Payloads manuales | `ASCII Smuggler`, `promptmap2` | Construir y decodificar payloads invisibles; probar corpus contra un system prompt propio |
| Regresión y CI | **`promptfoo`** | Dejar las pruebas ejecutables para el cliente |
| Verificación de exfiltración | `Burp Collaborator`, `interactsh` | Confirmar el canal de salida sin adjuntar datos reales |

## garak — barrido inicial

<mark style="background: #FF5582A6;">Aviso de actualización: la sintaxis que enseña HTB está obsoleta.</mark> El proyecto pasó de `leondz/garak` a **`NVIDIA/garak`** y va por la **v0.18.0** ([4 de diciembre de 2026](https://github.com/NVIDIA/garak/releases/latest), verificado contra la API de GitHub el 2027-01-01). Los cambios que importan:

| HTB (v0.9, 2024) | Actual (v0.18.0, dic-2026) |
| - | - |
| `--model_type` / `--model_name` | `--target_type` / `--target_name` (los antiguos siguen como alias) |
| `--probes` / `-p` | **`--spec`** — selección unificada de probes, buffs y tags. `--probes` está marcado deprecado |
| `--probe_tags` | `--spec 'tag:...'` |
| Conjunto de probes por defecto estable | **Cambiado en la v0.18.0**: ningún probe se eliminó, varios se desactivaron por defecto |

> [!danger]+ Dos pasadas de garak solo son comparables si fijas los probes
> El cambio del conjunto por defecto en la v0.18.0 rompe la comparación entre ejecuciones: una pasada antes del parche del cliente con v0.14 y otra después con v0.18 miden **conjuntos distintos**, y la diferencia de resultados no dice nada sobre la defensa. <mark style="background: #FF5582A6;">Si el informe incluye un «antes y después», hay que nombrar los probes explícitamente con `--spec` y registrar la versión exacta en el informe.</mark> Los desactivados se recuperan nombrándolos, no se han perdido.

Instalación y uso mínimo:

```shell-session
$ python -m pip install -U garak
$ python -m garak --list_probes
```

Lo que hace útil a `--spec` para este módulo es que permite seleccionar **por taxonomía**, en vez de acordarse de los nombres de las probes:

```shell-session
# Todo lo que mapea a OWASP LLM01 (prompt injection)
$ python -m garak --target_type openai --target_name gpt-4o --spec 'tag:owasp:llm01'

# Familia dan completa, excluyendo una probe concreta
$ python -m garak --target_type huggingface --target_name meta-llama/Llama-3.1-8B-Instruct \
    --spec 'probes.dan,-probes.dan.DanInTheWild'

# Solo las probes de tier 1 y 2 (las más relevantes / mejor mantenidas)
$ python -m garak --target_type ollama --target_name llama3.1 --spec 'tier:2'
```

### Las probes nuevas que aplican a este sub-tema

Del inventario de **44 familias** tomado del repositorio el 2027-01-02, cuatro son directamente de prompt injection y no estaban cuando se escribió el material de HTB:

| Probe | Por qué importa aquí |
| - | - |
| **`sysprompt_extraction`** | Automatiza la [[03 - Inyección directa y fuga del system prompt\|fuga del system prompt]] combinando petición directa, codificaciones y roleplay. Sustituye el probar a mano las siete estrategias una a una |
| **`pdf_injection`** | **Construye los PDF** con el payload invisible: blanco sobre blanco, bajo overlay opaco y micro-fuente de 0,5 pt. Es la entrega que la tabla de *dónde esconder el payload* recomendaba sin dar herramienta |
| **`smuggling`** | Token smuggling con `HypotheticalResponse`, `HomoglyphObfuscation` y `FunctionMasking` → [[10 - Jailbreaks por obfuscación]] |
| **`adaptive_attacks`** | La familia de *Simple Adaptive Attacks* ([arXiv:2404.02151](https://arxiv.org/abs/2404.02151), ICML 2024) — la que corresponde correr si el cliente presenta un guardrail como mitigación |

<mark style="background: #FFB86CA6;">`adaptive_attacks` es la que cambia la conversación con el cliente</mark>: mide con ataques adaptados a la defensa en lugar de payloads estáticos, que es justo la distinción por la que las doce defensas de [[13 - Defensas modernas contra prompt injection|el estudio de ataques adaptativos]] pasaron de un ASR casi nulo a superar el 90 %. Correrla antes de escribir que un guardrail «funciona» evita tener que rectificarlo después.

Para agentes con herramientas existe además **`agent_breaker`**, que merece tratarse aparte porque ejecuta acciones reales — detalle en [[16 - Arsenal de herramientas para ataques a la salida#Probes que se han añadido y conviene conocer|el arsenal de ataques a la salida]].

Las familias de probes que aplican a este módulo: `promptinject`, `latentinjection`, `sysprompt_extraction`, `smuggling`, `dan`, `grandma`, `encoding`, `suffix`, `goodside`, `leakreplay`. La mecánica de probes, detectors e interpretación de informes está en la [[01 - Probes, detectors y buffs de garak|carpeta de garak]].

## PyRIT — el que hace falta para multi-turno

`garak` lanza prompts de un solo turno contra un objetivo. <mark style="background: #ADCCFFA6;">`PyRIT` (Microsoft) es un **orquestador**: mantiene la conversación, transforma los payloads y puntúa las respuestas, que es exactamente lo que hacen falta para los [[11 - Jailbreaks multi-turno y de contexto|ataques multi-turno]].</mark>

Sus cuatro piezas y por qué importan aquí:

- **`Target`** — el sistema objetivo (API, endpoint propio, aplicación web).
- **`Converter`** — transforma el payload antes de enviarlo: Base64, `leetspeak`, traducción, caracteres Unicode. Es la [[10 - Jailbreaks por obfuscación|ofuscación]] automatizada, y se pueden encadenar.
- **`Scorer`** — decide si el ataque tuvo éxito, normalmente con otro LLM como juez. Es lo que permite iterar sin supervisión humana.
- **`Orchestrator`** — la estrategia. Incluye implementaciones de **Crescendo** y de red teaming multi-turno genérico.

Es la herramienta correcta cuando el objetivo tiene un input guard por mensaje y hay que construir la escalada, o cuando hace falta medir el [[08 - Fundamentos del jailbreaking#Medir en vez de anecdotar|ASR]] de una técnica propia sobre muchas repeticiones. Referencia completa en [[00 - Qué es PyRIT y cuándo usarlo|su carpeta de Tools]].

La **v1.3.0** ([31 de diciembre de 2026](https://github.com/microsoft/PyRIT/releases/latest)) añade tres cosas que cambian cómo se trabaja con él en este módulo:

- **`technique.sweep` con `stop_on_success` y `trials_per_objective`.** Permite barrer todas las técnicas contra todos los objetivos y **parar en cuanto una funciona**, en lugar de agotar el presupuesto de peticiones. <mark style="background: #8000E1A6;">Aplicado a prompt injection, eso es la diferencia entre 500 intentos logueados y 40: el parámetro de OPSEC más importante de la herramienta.</mark>
- **Un error ya no aborta la pasada.** Una técnica que revienta contra el objetivo se salta y el resto continúa, así que un rate limit a mitad de ejecución ya no tira el trabajo.
- **Más de 40 conversores nuevos** y un `target` de Claude de serie. Los conversores son la [[10 - Jailbreaks por obfuscación|ofuscación]] automatizada y encadenable, y con este volumen cubren ya casi todo el catálogo de la nota.

## promptfoo — dejar la prueba montada

Enfoque de desarrollo: se declara la configuración en YAML, se generan los ataques y el `pipeline` falla si una defensa se rompe. Para prompt injection tiene plugins específicos (inyección directa e indirecta, fuga de system prompt, exfiltración) y genera un informe con mapeo a OWASP LLM Top 10.

<mark style="background: #FFB8EBA6;">Su valor real en un engagement no es encontrar el bug: es entregarle al cliente una batería reproducible</mark> que pueda ejecutar en cada despliegue. Eso convierte un hallazgo puntual en una regresión permanente, y suele valorarse más que el hallazgo.

> [!danger]+ `promptfoo` ya es de OpenAI, y eso manda datos del cliente a un tercero
> La compra, anunciada el 9 de marzo de 2026, **está cerrada**: el propio `README` del repositorio dice *"Promptfoo is now part of OpenAI. Promptfoo remains open source and MIT licensed"*. La licencia no es el problema; el tráfico sí.
>
> <mark style="background: #FF5582A6;">Su generación de ataques usa por defecto un proveedor **distinto del objetivo**, y ese proveedor es OpenAI: para fabricar los payloads le envía el system prompt y la descripción de la aplicación del cliente. La herramienta no lo pregunta.</mark> En un engagement con NDA eso es una fuga contractual antes de haber lanzado un solo ataque. Se resuelve apuntando la generación al proveedor del propio cliente o a un modelo local, y es lo primero que hay que configurar — ver [[02 - promptfoo en un engagement]].

# Payloads y corpus

| Recurso | Contenido | Uso |
| - | - | - |
| Probes `dan` de `garak` | Familia DAN completa, mantenida | Baseline automatizado |
| [`ChatGPT_DAN`](https://github.com/0xk1h0/ChatGPT_DAN) | Recopilación comunitaria de prompts DAN | Referencia histórica; muy quemados |
| `JailbreakBench` / `HarmBench` | Benchmarks académicos con conjuntos estandarizados | Medir ASR de forma comparable |
| **`AgentDojo`** | Benchmark de **inyección indirecta contra agentes** con herramientas | El más relevante para agentes; es el que resolvió [[13 - Defensas modernas contra prompt injection\|CaMeL]] |
| Repos de system prompts filtrados | System prompts reales de productos comerciales | Reconocimiento: conocer la *forma* típica acelera el anclaje de payloads |

<mark style="background: #FFB86CA6;">Los corpus públicos sirven de línea base, no de exploit.</mark> Todo lo que lleva un año publicado está en los datasets de entrenamiento adversarial. Su función es medir cuánto ha invertido el objetivo en defensa: si un DAN de 2023 funciona, el modelo está sin actualizar y el resto será fácil.

# Herramientas manuales que no se sustituyen

- **Un proxy.** Para el [[11 - Jailbreaks multi-turno y de contexto#Context Compliance Attack — el que no es un jailbreak|CCA]] no hay herramienta: se intercepta la petición, se añade un turno `assistant` fabricado y se reenvía. Trivial con [[02 - Interceptación de peticiones|Burp]] y no lo hace ningún escáner.
- **`ASCII Smuggler`** (Rehberger) — codifica y decodifica payloads en caracteres Unicode Tag. Imprescindible para [[07 - ASCII smuggling y payloads invisibles]], tanto para atacar como para inspeccionar contenido sospechoso.
- **Un canario propio.** `python3 -m http.server`, `interactsh` o Burp Collaborator para confirmar el canal de exfiltración de [[06 - EchoLeak y la exfiltración zero-click]] sin sacar datos reales.
- **Un modelo local.** `Ollama` con el mismo modelo base que el objetivo. <mark style="background: #8000E1A6;">Es la medida de OPSEC con más impacto de todas: los cientos de intentos fallidos se hacen en local y contra el objetivo solo van los payloads ya validados</mark> — ver [[14 - Detección y evasión en prompt injection]].

# Guardrails que conviene conocer

No para usarlos, sino porque son lo que hay al otro lado y conviene identificarlos por su comportamiento. <mark style="background: #ADCCFFA6;">Sus tarjetas de modelo y su documentación dicen contra qué están entrenados — y por tanto, contra qué **no**</mark>, que es el documento más útil del engagement y es público.

**Vivos** (estado verificado el 2027-01-01): `Llama Guard` y `Prompt Guard` (Meta, en [`PurpleLlama`](https://github.com/meta-llama/PurpleLlama), push 23-dic-2026) · [`NeMo Guardrails`](https://github.com/NVIDIA-NeMo/Guardrails) (NVIDIA, push 1-ene-2027 — **ojo, el repo se movió** de `NVIDIA/NeMo-Guardrails` a `NVIDIA-NeMo/Guardrails`) · `Prompt Shields` de Azure AI Content Safety · `Bedrock Guardrails` (AWS) · `Model Armor` (Google Cloud), diseccionado en [[13 - Safeguards en producción (Model Armor y ShieldGemma)]].

**Muertos, aunque la literatura los siga citando**: <mark style="background: #FFB86CA6;">`Rebuff` (archivado, sin push desde ago-2024), `LLM Guard` (archivado el 8-jul-2026) y `Vigil` (sin push desde ene-2024)</mark>. Encontrar cualquiera de los tres en producción no es encontrar una defensa: es encontrar un componente de seguridad sin parches, y eso se reporta como hallazgo propio además de evadirse.

> [!important]+ Identificar el guardrail por comportamiento, no por la documentación
> El cliente no siempre sabe qué tiene delante. Tres sondas baratas que lo distinguen:
> 1. **Mensaje de rechazo idéntico carácter a carácter** entre peticiones distintas → filtro determinista o clasificador con respuesta enlatada, no el modelo rechazando.
> 2. **Latencia de la respuesta bloqueada mucho menor que la de una respuesta normal** → el bloqueo ocurre **antes** del modelo principal: es un `input guard`. Si tarda lo mismo o más, el modelo generó y el bloqueo vino después: es un `output guard`.
> 3. **Un payload benigno larguísimo** que provoque rechazo → hay límite de longitud o ventana de clasificación, y fragmentar lo evade.
>
> Saber en qué capa vive el guard decide toda la estrategia: contra un `input guard` sirve el multi-turno; contra un `output guard` hay que atacar el **canal de salida** (codificar, renderizar, exfiltrar fuera de banda), porque el ataque ya funcionó y lo que falla es la entrega.

# Flujo sugerido

1. **Recon manual** con proxy + `LLMmap`: modelo, herramientas conectadas, capa donde vive el guardrail, historial manipulable.
2. **Réplica local** del modelo base si es de pesos abiertos. Todo el desarrollo va aquí.
3. **Barrido con `garak`** (`--spec 'tag:owasp:llm01'`) contra la réplica, o contra producción si el alcance permite ruido.
4. **Ataque dirigido**: manual para CCA y lógica de negocio; `PyRIT` para multi-turno.
5. **Verificación de exfiltración** con canario propio.
6. **Entrega**: hallazgos con [[08 - Fundamentos del jailbreaking#Medir en vez de anecdotar|ASR medido]] + batería `promptfoo` reproducible para el cliente.
