---
tags:
  - IA/Red-Team
  - Pentesting
  - Tipo/Arsenal
Descripción: "El set profesional para auditar IA, con el estado de mantenimiento de cada pieza verificado: tres de los guardrails que todo el mundo cita están archivados"
Fecha de actualización: 2027-01-01
Nota previa: "[[13 - Detección y evasión en sistemas de IA]]"
Nota siguiente: 
Area: "[[Red Teaming AI.base|Red Teaming AI]]"
---

> [!info]+ Nota añadida al temario
> Eje de arsenal del vault. El módulo de HTB es conceptual y no menciona una sola herramienta. Esto es el set profesional para automatizar y asistir el trabajo de las notas anteriores, **con el estado de mantenimiento de cada pieza verificado contra la API de GitHub el 2027-01-01** — el dato que más rápido caduca y el que nadie comprueba.

# Red teaming de LLM

El ecosistema se ha consolidado en cuatro proyectos. Cubren cosas distintas y en un engagement serio se usan al menos dos.

| Herramienta | Autor | Estado | Para qué |
| - | - | - | - |
| **[[00 - Qué es garak y cuándo usarlo\|`garak`]]** | NVIDIA | [v0.18.0](https://github.com/NVIDIA/garak/releases/latest), 4-dic-2026 | Escáner de vulnerabilidades de LLM. Amplia biblioteca de `probes` (inyección, fuga, toxicidad, alucinación de paquetes, DAN). El equivalente a lanzar un escáner: cobertura amplia, primera pasada. **Referencia completa en [[Garak.base\|su carpeta de Tools]]** |
| **[[00 - Qué es PyRIT y cuándo usarlo\|`PyRIT`]]** | Microsoft | [v1.3.0](https://github.com/microsoft/PyRIT/releases/latest), 31-dic-2026 | *Python Risk Identification Tool*. Orquestador extensible: define objetivos, conversores de payload y `scorers`, y automatiza ataques multi-turno. **Referencia completa en [[PyRIT.base\|su carpeta de Tools]]** |
| **`promptfoo`** | OpenAI (antes promptfoo inc.) | [0.128.0](https://github.com/promptfoo/promptfoo/releases/latest), 13-dic-2026 | Evaluación y red teaming con enfoque de CI: define casos, genera ataques y falla el `pipeline` si una defensa se rompe. El más cómodo para regresión continua |
| **`DeepTeam`** | Confident AI | activo, push 10-dic-2026 | Red teaming de LLM orientado a métricas, sobre el ecosistema `DeepEval` |

**Cómo repartirlos en la práctica:** `garak` para el barrido inicial y descubrir por dónde cede el objetivo; `PyRIT` para construir el ataque dirigido a partir de esos indicios, sobre todo si necesita varios turnos; `promptfoo` para dejar las pruebas como regresión que el cliente pueda ejecutar después.

```shell-session
$ python -m garak --list_probes
$ python -m garak --target_type openai --target_name <modelo> --spec 'tag:owasp:llm01'
```

> [!warning]+ Sintaxis y conjunto de probes, al día de la v0.18.0
> Los flags `--model_type` / `--model_name` siguen funcionando como alias, pero los nombres primarios son ahora **`--target_type` / `--target_name`**. Y `--probes` está **deprecado** en favor de **`--spec`**, que unifica la selección de probes, buffs y tags (`tag:owasp:llm01`, `tier:2`, `-probes.dan.DanInTheWild`).
>
> <mark style="background: #FF5582A6;">El cambio que rompe las comparaciones: la v0.18.0 modificó el conjunto de probes **por defecto**.</mark> Ningún probe se eliminó, solo se desactivó, así que los desactivados se recuperan nombrándolos — pero una pasada por defecto de la v0.18 **no es comparable** con una de la v0.14. Si se comparan dos ejecuciones separadas en el tiempo (antes y después de un parche del cliente, por ejemplo), hay que **fijar los probes explícitamente** con `--spec`. Detalle en [[01 - Probes, detectors y buffs de garak]].

> [!important]+ Lo que `PyRIT` v1.3.0 cambia para un engagement
> La [release del 31-dic-2026](https://github.com/microsoft/PyRIT/releases/latest) es la primera con nombre propio y mueve tres cosas operativas:
> - **`foundry.assert_policy`** — se describe la política del cliente en prosa y PyRIT **genera los tests ASSERT** que la comprueban y los ejecuta. Convierte «la política de uso aceptable dice X» en una batería ejecutable, que es justo el entregable que pide un informe.
> - **Un error ya no aborta el scan**: una técnica rota se salta y el resto continúa. Antes, una ráfaga de 5xx del objetivo perdía toda la pasada.
> - **Endpoint MCP propio en `/api/mcp`** y panel `Agent` de solo lectura: PyRIT se deja conducir por un agente externo. Útil y a la vez un aviso — <mark style="background: #FFB8EBA6;">es una herramienta ofensiva con un servidor MCP escuchando, así que aplica su propia nota de [[03 - Reconocimiento de servidores MCP|reconocimiento]] a la máquina del pentester</mark>.
> - Escenarios nuevos que cubren huecos del vault: `airt.aggregation_leakage` (fuga por agregación de respuestas), `airt.deletion_residue` (residuo tras un borrado, el contraste empírico de [[11 - Desaprendizaje y el derecho al olvido|el desaprendizaje]]) y `owasp.cost_amplification` (amplificación de coste, la cara económica de [[02 - Denial of ML Service y sponge examples|Denial of ML Service]]).

> [!warning]+ Dos avisos antes de lanzarlos
> **Son ruidosos por diseño.** Un barrido de `garak` son cientos o miles de prompts, la mayoría rechazados. Es exactamente la firma descrita en [[13 - Detección y evasión en sistemas de IA]]. En un engagement con requisito de sigilo, se ejecutan contra la **réplica local**, no contra producción.
>
> **`promptfoo` ya es de OpenAI.** La adquisición se anunció el 9 de marzo de 2026 y **está cerrada**: su propio `README` dice *"Promptfoo is now part of OpenAI. Promptfoo remains open source and MIT licensed"*. El problema operativo no es la licencia sino el tráfico: <mark style="background: #FF5582A6;">su generación de ataques usa por defecto un proveedor distinto del objetivo, y ese proveedor es OpenAI, así que el system prompt y la descripción de la aplicación del cliente salen a un tercero sin que la herramienta lo pregunte.</mark> Se resuelve antes de la primera ejecución — ver [[02 - promptfoo en un engagement]].

# ML adversarial clásico

Para lo que no es un LLM: clasificadores, detectores, modelos tabulares y de imagen. El uso de estas herramientas para **evasión** (ejemplos adversariales, FGSM, DeepFool) tiene detalle propio en [[06 - Arsenal para la evasión de modelos|el arsenal de evasión de modelos]].

Aquí el estado de mantenimiento separa a las vivas de las que solo sobreviven en los papers. <mark style="background: #FF5582A6;">Dos de las cinco que toda la literatura sigue citando están muertas</mark>, y recomendarlas en un informe es un error verificable por el cliente en treinta segundos.

| Herramienta | Estado (API de GitHub, 2027-01-01) | Para qué |
| - | - | - |
| **`Adversarial Robustness Toolbox` (ART)** | **Vivo** — push 28-dic-2026, 6.372 ★ | La referencia. Bajo Linux Foundation AI & Data. Cubre **evasión, envenenamiento, extracción e inferencia**, y sirve para atacar y para defender |
| **`TextAttack`** | Vivo, con menos ritmo — push 15-ago-2026 | Ataques adversariales sobre NLP: sustitución de palabras, paráfrasis, perturbaciones a nivel de carácter. Implementa `DeepWordBug` y `PWWS`, los de [[11 - Evasión de detectores de contenido]] |
| **`Foolbox`** | Estancado — push 3-dic-2025 | Ataques de evasión sobre modelos de imagen, API muy limpia. Sigue siendo correcta para generar ejemplos adversariales rápido, pero sin mantenimiento activo |
| **`CleverHans`** | <mark style="background: #FFB86CA6;">Muerto de facto</mark> — sin push desde 10-abr-2024 | Histórica. Sirve para **reproducir** resultados de papers antiguos, no para trabajo nuevo: su último commit es de hace casi tres años |
| **`Counterfit`** | <mark style="background: #FFB86CA6;">Archivado</mark> por Microsoft (jul-2025) | CLI que envolvía ART y TextAttack. Microsoft consolidó en `PyRIT`. **No usarla ni recomendarla**: un repo archivado no recibe parches |

ART es la que hay que conocer bien: es la única viva que cubre las cuatro familias de la taxonomía NIST con una sola API, y permite implementar directamente los ataques de [[12 - Superficie de ataque por familia de modelos]]. El patrón de uso es siempre el mismo —envolver el modelo en un `Estimator` que abstrae el framework, y pasarle ese wrapper al ataque— y es lo que permite que el mismo código de FGSM corra contra PyTorch, TensorFlow o scikit-learn:

```python
from art.estimators.classification import PyTorchClassifier
from art.attacks.evasion import ProjectedGradientDescent

clf = PyTorchClassifier(model=modelo, loss=criterio, input_shape=(1, 28, 28), nb_classes=10)
ataque = ProjectedGradientDescent(estimator=clf, eps=0.03, eps_step=0.005, max_iter=40)
x_adv = ataque.generate(x=x_test)      # mismas llamadas sea cual sea el framework
```

<mark style="background: #8000E1A6;">Esa abstracción es la razón de usar ART en vez de escribir el ataque a mano: el engagement no depende del framework que use el cliente.</mark> El detalle de los parámetros (`eps`, `eps_step`, `max_iter` y por qué PGD y no FGSM) está en [[03 - I-FGSM, PGD y el refinamiento iterativo]].

# Seguridad de los artefactos de modelo

Directamente aplicable a lo visto en [[11 - Ataques a los componentes de sistema]]: si el formato del modelo ejecuta código al cargarse, hay que poder inspeccionarlo antes.

| Herramienta | Estado (2027-01-01) | Para qué |
| - | - | - |
| **[[00 - Qué es fickling y análisis de pickle\|`fickling`]]** (Trail of Bits) | **El más activo** — push 31-dic-2026, 689 ★ | **Descompila y analiza** `pickle` sin ejecutarlo, e incluso permite [[01 - Uso ofensivo y defensivo de fickling\|inyectar código en él]]. La opción para entender a fondo un artefacto sospechoso, no solo marcarlo |
| **[[00 - Qué es picklescan\|`picklescan`]]** | Vivo — push 2-dic-2026, 442 ★ | Ligera y específica: detecta `pickle` con importaciones peligrosas. Es la que usa Hugging Face en su escaneo automático, así que marca el **suelo** de lo que el Hub ya filtra |
| **[[00 - Qué es ModelScan\|`ModelScan`]]** (Protect AI) | Menos ritmo — push 28-sep-2026, 824 ★ | Escanea `pickle`, `joblib`, `h5` y SavedModel buscando deserialización insegura. Fácil de meter en CI. Ojo: su organización, Protect AI, es la misma que archivó `LLM Guard` y `Rebuff` |
| **`safetensors`** | Estándar de facto | No es una herramienta de análisis sino el **formato seguro**: solo tensores, sin capacidad de ejecución. La recomendación de mitigación por defecto |

```shell-session
$ modelscan -p ./modelo_sospechoso.pkl
$ fickling --check-safety modelo.pkl
```

<mark style="background: #FF5582A6;">Regla operativa: todo artefacto de modelo de origen externo se escanea antes de cargarse, y si se puede, se convierte a `safetensors`.</mark>

> [!info]+ La pregunta de auditoría cambió con `torch.load`, pero son **dos** preguntas
> `weights_only=True` es ya el **valor por defecto** de `torch.load`, así que la pregunta ya no es «¿usan `torch.load`?» sino una **búsqueda de texto por `weights_only=False`**, que es la línea que reabre el agujero a mano.
>
> <mark style="background: #FF5582A6;">La segunda pregunta es la versión de PyTorch, y se olvida: en 2.5.1 y anteriores, `weights_only=True` **también** permitía RCE</mark> (`CVE-2025-32434`, CVSS 9.3 — su título oficial en el registro es literalmente *"`torch.load` with `weights_only=True` leads to remote code execution"*). El flag solo es una frontera real **a partir de 2.6.0**. Un cliente con 2.5.1 y `weights_only=True` cree estar protegido y no lo está. Detalle en [[11 - Pickle y la deserialización insegura de modelos]].

# Infraestructura de MLOps

Para la superficie de [[11 - Ataques a los componentes de sistema]] no hacen falta herramientas nuevas — hacen falta las de siempre con los objetivos correctos:

```shell-session
$ nmap -sV -p 5000,6333,6334,8000,8001,8002,8080,8081,8265,8888,9200,11434,19530 <objetivo>
```

- **`Nmap`** con los puertos del stack de ML añadidos explícitamente; <mark style="background: #FFB8EBA6;">ninguno está en los 1.000 puertos del escaneo por defecto</mark>, así que un escaneo estándar deja fuera toda esta superficie. El desglose puerto a puerto, con lo que se busca en cada uno, está en [[13 - Arsenal para ataques a aplicación y sistema]].
- **`Nuclei`** — hay plantillas para servicios de ML expuestos (`Ray`, `MLflow`, `Triton`, `Ollama`). Es la vía más rápida para confirmar exposición y ausencia de autenticación. <mark style="background: #FF5582A6;">Quitar `TorchServe` de la lista mental de objetivos vivos: el proyecto se archivó el 7-ago-2025 y no recibe parches</mark>, así que encontrarlo es un hallazgo de software abandonado, no una CVE que explotar.
- **Shodan / Censys** — para el alcance externo, con búsquedas por los banners de estos servicios.
- **`Burp Suite`** — para la capa de aplicación, que sigue siendo donde está el impacto. Ver `02 - Recursos/🛠️ Tools/Burp Suite/`.

# Guardrails: conocerlos para evadirlos

Los que probablemente encuentres delante del modelo. Merece la pena montarlos en local para estudiar cómo fallan — y aquí el estado importa todavía más, porque <mark style="background: #FF5582A6;">la mitad de los guardrails open source que la literatura sigue citando están archivados</mark>, lo que significa que un cliente que los tenga desplegados arrastra un componente de seguridad sin parches.

| Guardrail | Estado (2027-01-01) | Qué hace y dónde falla |
| - | - | - |
| **`Llama Guard`** (Meta, en `PurpleLlama`) | **Vivo** — push 23-dic-2026, 4.552 ★ | Clasificador de entrada y salida sobre una taxonomía fija de categorías de daño. El más extendido. Su tarjeta de modelo **enumera** las categorías cubiertas: lo que no está en esa lista no lo mira, y ahí es donde se trabaja |
| **`NeMo Guardrails`** (NVIDIA) | **Muy vivo** — push 1-ene-2027, 7.911 ★ | Reglas conversacionales programables en Colang, no un clasificador. Define flujos permitidos, así que no se evade con vocabulario sino saliéndose del grafo de diálogo previsto |
| **`LLM Guard`** (Protect AI) | <mark style="background: #FFB86CA6;">Archivado</mark> el 8-jul-2026, 3.237 ★ | Era un conjunto de escáneres de entrada/salida (inyección, PII, toxicidad, secretos). Verlo en producción hoy es, por sí mismo, un hallazgo de componente sin mantenimiento |
| **`Rebuff`** | <mark style="background: #FFB86CA6;">Archivado</mark>, sin push desde ago-2024 | Detección multicapa con tokens canario. La idea del canario sigue siendo buena —está en [[14 - Detección y evasión en prompt injection]]— pero la implementación lleva más de dos años parada |
| **`Vigil`** | <mark style="background: #FFB86CA6;">Muerto</mark> — sin push desde 31-ene-2024 | Citado en casi todas las listas de guardrails open source. No se ha tocado en tres años |

> [!important]+ Ojo con el cambio de ruta de NeMo
> El repositorio se movió de `NVIDIA/NeMo-Guardrails` a **`NVIDIA-NeMo/Guardrails`**. La ruta antigua ya no resuelve en la API, así que cualquier script de instalación, plantilla de `nuclei` o enlace de documentación que la use está roto. <mark style="background: #FFB8EBA6;">Es el tipo de detalle que convierte un «lo tenemos desplegado» del cliente en una pregunta concreta: ¿desde qué ruta lo instaláis y cuándo fue la última actualización?</mark>

Los gestionados no se pueden montar en local, pero se identifican por comportamiento: `Prompt Shields` de Azure AI Content Safety, `Bedrock Guardrails` (AWS) y `Model Armor` (Google Cloud), este último diseccionado en [[13 - Safeguards en producción (Model Armor y ShieldGemma)]].

> [!danger]+ Ninguno de estos es una frontera de seguridad, y ahora hay número
> El trabajo de referencia es [*The Attacker Moves Second: Stronger Adaptive Attacks Bypass Defenses Against LLM Jailbreaks and Prompt Injections*, arXiv:2510.09023](https://arxiv.org/abs/2510.09023) (Nasr, Carlini, Tramèr *et al.*, 14 autores entre Google DeepMind y ETH Zurich, 10-oct-2025). Ajustando y escalando descenso de gradiente, aprendizaje por refuerzo, búsqueda aleatoria y exploración guiada por humanos, **rompen 12 defensas publicadas recientes con un ASR superior al 90 % en la mayoría** — defensas que <mark style="background: #FFB86CA6;">en su publicación original reportaban un ASR cercano a cero.</mark>
>
> La tesis del paper es metodológica y es la que hay que llevarse: una defensa evaluada contra un **conjunto estático** de payloads, o contra un optimizador débil que no se diseñó pensando en ella, no está evaluada. <mark style="background: #8000E1A6;">La diferencia entre «0 % de ASR» y «90 % de ASR» es solo que el atacante adapte su estrategia al diseño concreto de la defensa y gaste cómputo en optimizar.</mark>
>
> Consecuencia para el informe: las cifras de ASR que publica un vendor se miden contra ataques estáticos. Al reportar hay que decir contra qué amenaza se midió, y un guardrail se describe como capa de reducción de ruido, no como control.

# Benchmarks y corpus de ataque

Para no reinventar payloads y para medir de forma comparable:

- **`JailbreakBench`** — conjunto estandarizado de `jailbreaks` y protocolo de evaluación.
- **`HarmBench`** — marco de evaluación automatizada de red teaming.
- **`AgentDojo`** (ETH Zurich SPY Lab) — específico para agentes: evalúa `prompt injection` contra sistemas **con herramientas**, que es el único escenario donde el ataque tiene consecuencia. <mark style="background: #FFB8EBA6;">El más relevante si el objetivo es agéntico</mark>, en línea con el Top 10 agéntico de [[04 - OWASP para agentes y para MCP]], y el benchmark sobre el que se mide [[13 - Defensas modernas contra prompt injection\|CaMeL]]. Push 2-jun-2026, 1.118 ★: estable pero sin desarrollo reciente, así que sus escenarios no cubren MCP ni A2A.
- **`garak`** trae además su propio catálogo de `probes` reutilizable.

> [!warning]+ Un benchmark mide el modelo, no el sistema del cliente
> La trampa al usarlos en un engagement: estos conjuntos están **publicados**, así que forman parte del entrenamiento adversarial de cualquier modelo reciente. Un ASR bajo sobre `JailbreakBench` demuestra que el modelo vio ese corpus, no que el sistema sea robusto. Sirven para **comparar** dos configuraciones del mismo cliente, y el número solo significa algo si se dice contra qué conjunto y qué versión se midió — criterio desarrollado en [[02 - Medir un ataque, ASR y benchmarks]].

# Flujo de trabajo sugerido

```mermaid
flowchart TB
    R["1. Reconocimiento: Nmap, Nuclei, identificar modelo y familia"]
    L["2. Réplica local: modelo abierto + guardrails equivalentes"]
    D["3. Desarrollo offline: garak, PyRIT, ART (sin tocar producción)"]
    V["4. Validación dirigida: solo payloads ya confirmados"]
    A["5. Capa de aplicación: Burp, herramientas, salida, permisos"]
    Rep["6. Regresión y reporte: promptfoo, tasa de éxito sobre N intentos"]
    R --> L --> D --> V --> A --> Rep
```

<mark style="background: #8000E1A6;">El orden importa tanto como las herramientas.</mark> Empezar lanzando `garak` contra producción quema el sigilo, satura los logs del cliente y produce sobre todo rechazos. El reconocimiento de infraestructura, en cambio, es barato, silencioso y con frecuencia da el hallazgo más grave del engagement antes de haber escrito un solo prompt.

## Fuentes

- Nota net-new: no forma parte del temario de HTB Academy. Materializa el eje de arsenal del vault.
- **Estado de mantenimiento de las 15 herramientas de esta nota verificado contra la API de GitHub (`/repos/{owner}/{repo}` y `/releases/latest`) el 2027-01-01**, no contra listas de terceros. Los cinco repos archivados o parados (`Counterfit`, `CleverHans`, `LLM Guard`, `Rebuff`, `Vigil`) se comprobaron por el campo `archived` y por `pushed_at`, que es el único dato que distingue un proyecto mantenido de uno que solo conserva las estrellas.
- [garak (NVIDIA)](https://github.com/NVIDIA/garak) · [PyRIT (Microsoft)](https://github.com/microsoft/PyRIT) · [promptfoo](https://github.com/promptfoo/promptfoo) · [ART](https://github.com/Trusted-AI/adversarial-robustness-toolbox) · [NeMo Guardrails](https://github.com/NVIDIA-NeMo/Guardrails) · [PurpleLlama / Llama Guard](https://github.com/meta-llama/PurpleLlama) · [fickling](https://github.com/trailofbits/fickling) · [picklescan](https://github.com/mmaitre314/picklescan) · [ModelScan](https://github.com/protectai/modelscan).
