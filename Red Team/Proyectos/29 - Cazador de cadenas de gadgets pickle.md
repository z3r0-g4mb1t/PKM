---
tags:
  - Proyectos
  - Python
  - IA/Red-Team
  - Whitebox
  - Tipo/Proyecto
Descripción: "Busca por análisis estático cadenas de gadgets pickle alcanzables en el árbol de dependencias real del objetivo, que los scanners de firma no ven"
Fecha de actualización: 2026-12-27
Nota previa: "[[28 - Diferenciador de parseo WAF ↔ aplicación]]"
Nota siguiente: "[[30 - Explotador unificado de inyección SQL y NoSQL]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 4-5 semanas
Lenguaje: Python
---

**Nombre propuesto**: `picklechain`

El cierre del catálogo, y el más ambicioso. La deserialización insegura de `pickle` —endémica en el ecosistema de ML, donde los modelos se distribuyen como pickles— permite ejecución arbitraria durante la carga. Los defensores usan scanners de firma (`picklescan`, ModelScan) que buscan opcodes/imports maliciosos *conocidos*. La investigación de 2026 demostró que <mark style="background: #FFB86CA6;">siguen apareciendo cadenas de gadgets nuevas en librerías ya desplegadas</mark> —imports "benignos" que encadenados logran RCE— y que los scanners tienen tasas de bypass altísimas contra ellas. `picklechain` automatiza el lado ofensivo: dado el **árbol de dependencias real** de un objetivo, busca estáticamente qué gadgets son alcanzables y encadenables hasta una primitiva peligrosa.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Un scanner de firma responde "¿este pickle contiene un patrón malicioso conocido?". La pregunta ofensiva —y la que revela el riesgo real— es la inversa: <mark style="background: #ADCCFFA6;">"dado este conjunto de librerías instaladas, ¿qué cadenas de imports permiten RCE al deserializar, y cuáles esquivan los scanners?"</mark>. Es el análogo Python de la búsqueda automatizada de gadget chains de deserialización en Java (el trabajo de Ian Haken en ysoserial/gadget discovery). Pickle es más directo que Java (el opcode `REDUCE` llama a un callable con argumentos), pero el espacio de gadgets alcanzables en un entorno con cientos de dependencias es enorme, y nadie lo mapea sistemáticamente para un objetivo concreto.

# El cambio de 2025 que reorienta el proyecto (y lo mejora)

**PyTorch 2.6 cambió el valor por defecto de `torch.load` a `weights_only=True`.** No es una recomendación ni una opción: es el comportamiento de serie, y restringe lo que el deserializador puede construir a una lista de tipos permitidos. La versión anterior de esta nota lo mencionaba como tendencia («PyTorch y el ecosistema empujan hacia formatos seguros»); ya no es una tendencia, es el estado de las cosas.

La reacción intuitiva es que el proyecto pierde valor. Ocurre lo contrario, y es la observación más interesante de esta nota: <mark style="background: #8000E1A6;">el mecanismo de restricción traslada toda la superficie a la lista de permitidos de cada aplicación, que es específica del objetivo</mark> — justo lo que `picklechain` sabe analizar y un scanner genérico no.

| Superficie post-2.6 | Por qué sigue siendo explotable |
| - | - |
| **`torch.serialization.add_safe_globals()`** | Para cargar sus propios checkpoints, las aplicaciones añaden sus clases a la lista. Cada entrada es un callable que el deserializador puede invocar: es un gadget candidato, y es **distinto en cada despliegue** |
| Un `pickle_module` no nulo | Si se pasa un módulo de pickle propio, `weights_only` deja de aplicarse. El código que lo hace por compatibilidad reabre la puerta entera, en silencio |
| Versiones ancladas por debajo de 2.6 | Buena parte del ecosistema de ML tiene `torch` fijado por reproducibilidad; el defecto nuevo no les llega |
| Las otras rutas de carga | `torch.load` no es la única: los frameworks cargan pickle por vías que ni el defecto nuevo ni los scanners cubren |

> [!danger]+ El footgun que hay que buscar primero en una auditoría
> Pasar un `pickle_module` distinto de `None` **desactiva la protección sin avisar**: `weights_only` se ignora. Un `grep` del código del objetivo buscando llamadas a `torch.load` con `pickle_module` es una de las comprobaciones más baratas y rentables del proyecto, y conviene que sea de las primeras que la herramienta hace — antes de invertir horas de análisis de grafo.

# El árbol de decisión que determina si hay hallazgo

Lo más confuso de la seguridad de pickle en 2026 es *bajo qué condiciones cargar un fichero ejecuta código de verdad*. Equivocarse aquí convierte un informe en un falso positivo, así que es la primera fase de la herramienta:

```mermaid
flowchart TB
  START["Un .pt / .bin / .pkl llega<br/>al código del objetivo"] --> PATH{"¿Por qué ruta se carga?"}
  PATH -->|pickle.load directo| RCE["RCE sin restricción:<br/>cualquier gadget vale"]
  PATH -->|otra ruta del framework| OTHER["Rutas no cubiertas:<br/>auditar una a una"]
  PATH -->|torch.load| PM{"¿pickle_module<br/>distinto de None?"}
  PM -->|sí| RCE
  PM -->|no| VER{"¿torch >= 2.6?"}
  VER -->|no| WO{"¿weights_only pasado<br/>explícitamente?"}
  WO -->|no o False| RCE
  WO -->|True| ALLOW
  VER -->|sí| WOEXP{"¿weights_only=False<br/>explícito?"}
  WOEXP -->|sí| RCE
  WOEXP -->|no| ALLOW{"Lista de permitidos activa"}
  ALLOW --> SG{"¿add_safe_globals<br/>en el código del objetivo?"}
  SG -->|no| SAFE["Superficie mínima:<br/>solo los tipos base de torch"]
  SG -->|sí| TARGET["LA SUPERFICIE DEL PROYECTO:<br/>¿alguna entrada de la lista<br/>es encadenable a un sink?"]
```

<mark style="background: #FF5582A6;">El nodo que importa es el último</mark>: es específico del despliegue, no está en ningún corpus público, y es donde una herramienta que analiza *el entorno real del objetivo* aporta lo que ninguna firma puede. Los demás caminos a `RCE` son hallazgos de configuración —valiosos, inmediatos y baratos— pero no requieren un buscador de gadgets.

# Alcance del proyecto

Cuatro piezas:

1. **Triaje del régimen de carga.** Recorre el árbol de decisión de arriba sobre el código del objetivo: qué rutas de carga usa, con qué versión de `torch`, con qué argumentos, y qué hay en su lista de permitidos. Es rápido y determina si lo demás tiene sentido.
2. **Inventario del entorno objetivo.** A partir del árbol de dependencias real (un `requirements.txt`/`lock`, un entorno virtual, o la lista de imports de un modelo), enumera los módulos y callables importables — la superficie desde la que `pickle` puede invocar.
3. **Descubridor de gadgets.** Análisis estático con `ast`/`importlib`: identifica callables que, invocados con argumentos controlados (lo que `REDUCE` permite), dan una primitiva peligrosa (ejecución de comando, `eval`/`exec`, escritura de fichero, carga dinámica de código, `pip install`). Modela la alcanzabilidad: qué gadgets son importables sin disparar defensas, y cómo encadenarlos (`REDUCE`/`BUILD`/`GLOBAL`) hacia el objetivo. **Las entradas de la lista de permitidos son nodos de entrada de primera clase**, no un caso especial.
4. **Evaluador contra scanners.** Para cada cadena candidata, construye el pickle y lo prueba (en sandbox aislado) contra los scanners de firma (`picklescan`, ModelScan, `fickling` check) para medir cuáles la detectan y cuáles la dejan pasar — el dato clave para un informe de riesgo de supply chain.

# Funcionalidades principales

| Funcionalidad                                 | Por qué importa                                                                                                                      |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| **Triaje del régimen de carga** | Determina si hay superficie antes de gastar horas de análisis; detecta el footgun del `pickle_module` y los `weights_only=False` explícitos |
| Descubrimiento de gadgets sobre el árbol real | Encuentra las primitivas alcanzables en *este* entorno, no en una lista de gadgets públicos — cadenas nuevas que nadie ha catalogado |
| **Análisis de la lista de permitidos** | Post-PyTorch 2.6 es *la* superficie, y es específica del despliegue: ningún scanner genérico puede cubrirla |
| Modelado de alcanzabilidad y encadenamiento   | Un gadget aislado no basta; modelar cómo `REDUCE`/`GLOBAL`/`BUILD` los encadenan hasta la primitiva es el núcleo técnico             |
| Evaluación contra scanners de firma           | Medir la tasa de bypass contra picklescan/ModelScan es el hallazgo que importa: cuantifica el hueco de las defensas actuales         |
| Construcción del pickle de prueba             | Genera el pickle explotable (en sandbox) para validar la cadena de verdad, no solo en teoría                                         |
| Priorización por sigilo                       | Entre varias cadenas, prefiere la que menos scanners detectan y menos imports raros usa                                              |

# Funcionalidades secundarias

- **Cobertura de formatos de modelo**: pickle directo, pero también los múltiples *loading paths* que la investigación de 2026 identificó (los frameworks de ML cargan pickle por vías que los scanners no cubren).
- **Esteganografía en tensores**: modelar el ocultamiento de la carga en pesos del modelo (donde un scanner no mira), como técnica de evasión adicional.
- **Modo defensivo (variant analysis)**: darle la vuelta — dado un gadget conocido, buscar variantes equivalentes en el árbol de dependencias que los scanners aún no firman (útil para el equipo azul que quiere adelantarse).
- **Informe de riesgo de supply chain**: qué dependencias introducen gadgets, qué entradas de la lista de permitidos son peligrosas, con qué scanners se detectan, y qué recomendación (pinning, migración a safetensors, retirar entradas de la lista).

# Casos de uso y actores

- **AI red teamer / auditor de MLSecOps** evaluando el riesgo de cargar modelos de terceros (Hugging Face, repos internos).
- **Whitebox / revisor de código** con acceso al entorno de dependencias del objetivo, buscando la vía de RCE por deserialización.
- **Investigación de supply chain de ML**: descubrir y reportar cadenas de gadgets nuevas de forma responsable.

# Qué existe ya y dónde se queda corto

- **fickling** (Trail of Bits) desensambla, decompila y detecta patrones maliciosos en pickle, y construye payloads de prueba — es la mejor herramienta del área, pero opera sobre un pickle *dado*; no **descubre cadenas de gadgets** partiendo del árbol de dependencias.
- **picklescan / ModelScan**: detectores de firma; la investigación de 2026 (ShadowPickle, "The Art of Hide and Seek") documenta tasas de bypass cercanas al 100 % contra gadgets nuevos.
- **Gadget discovery en Java** (Haken, Black Hat 2018): existe el precedente conceptual, pero **para pickle/Python nadie lo ha automatizado** sobre el entorno real del objetivo.
- **El propio `weights_only=True`**: es una defensa real y buena, y precisamente por eso desplaza la pregunta a la lista de permitidos — que nadie audita.

El hueco es claro y actual: **la investigación de gadgets nuevos existe (2026), la herramienta ofensiva de descubrimiento sobre el árbol de dependencias y la lista de permitidos del objetivo no**.

# Lo que la defensa de 2026 te va a romper

- **El defecto seguro de PyTorch 2.6 ya tiene sección propia arriba.** Resumen operativo: reduce drásticamente los entornos donde un pickle arbitrario ejecuta, y el proyecto tiene que decirlo honestamente en el informe en vez de presentar un riesgo que la versión del cliente ya mitiga.
- **safetensors es la respuesta del sector y gana terreno.** Un objetivo que distribuye y consume safetensors no tiene este problema. Reportarlo como recomendación es más valioso que forzar un hallazgo.
- **Hugging Face escanea en la carga.** Los modelos publicados pasan por análisis automático; el vector «subo un modelo malicioso al Hub» está vigilado, aunque la investigación de 2026 muestra que los gadgets nuevos lo esquivan. El escenario realista es el **repo interno** o el modelo de un proveedor, no el Hub público.
- **El análisis estático tiene un techo que no se puede ocultar.** Callables construidos dinámicamente, `getattr` sobre cadenas, indirección por registro de plugins: parte del grafo no se ve. <mark style="background: #FFB8EBA6;">Un «no he encontrado cadena» de esta herramienta no es «no hay cadena»</mark>, y el informe tiene que decir qué fracción del grafo quedó sin resolver. Es la misma disciplina de reportar cobertura que `pathcheck`.

# Por qué Python

pickle *es* Python, y descubrir gadgets es introspección estática de módulos Python: `ast` para analizar el código de las dependencias, `importlib`/`inspect` para modelar qué es importable e invocable, `pickletools` para construir y desensamblar el pickle. Toda la investigación y todas las herramientas del área (fickling, picklescan, ModelScan) son Python. Es el único lenguaje donde este proyecto tiene sentido: el sujeto, el analizador y las defensas son el mismo ecosistema.

# Arquitectura

El núcleo es un **problema de alcanzabilidad en un grafo de llamadas** construido por análisis estático: nodos = callables importables del entorno, aristas = "este callable puede invocar a este otro con argumentos controlables". Un gadget chain es un camino desde lo que `pickle` puede invocar (`REDUCE`, o una entrada de la lista de permitidos) hasta una primitiva peligrosa. El reto de ingeniería es la **poda**: el grafo de cientos de dependencias es intratable sin priorizar hacia sinks conocidos (`os.system`, `eval`, `__import__`, cargadores dinámicos) y acotar la profundidad.

```mermaid
flowchart TB
  CODE["Código del objetivo"] --> TRI["Triaje del régimen de carga<br/>(el árbol de decisión)"]
  TRI --> REG{"¿Hay superficie?"}
  REG -->|configuración insegura| FIND["Hallazgo inmediato<br/>(pickle_module, weights_only=False)"]
  REG -->|lista de permitidos| ENTRY["Puntos de entrada =<br/>entradas de la lista"]
  REG -->|sin restricción| ENTRY2["Puntos de entrada =<br/>todo lo importable"]
  ENV["Árbol de dependencias<br/>(venv / lock)"] --> AST["Análisis estático (ast)<br/>callables importables"]
  AST --> CG["Grafo de llamadas<br/>+ sinks peligrosos"]
  ENTRY --> CG
  ENTRY2 --> CG
  CG --> SEARCH["Búsqueda de caminos<br/>(poda hacia sinks)"]
  SEARCH --> BUILD["Constructor de pickle<br/>(pickletools)"]
  BUILD --> SBX["Validación en sandbox<br/>(contenedor efímero)"]
  SBX --> SCAN["Evaluación vs scanners<br/>(picklescan/ModelScan/fickling)"]
```

## El modelo del grafo

La decisión de diseño que evita un rediseño a mitad de proyecto es tratar el **punto de entrada** como una abstracción, no como «lo que `REDUCE` puede llamar». Según el régimen de carga, el conjunto de entradas cambia por completo, y el buscador de caminos no debería enterarse:

```mermaid
classDiagram
  class NodoCallable {
    +modulo: str
    +nombre_cualificado: str
    +firma: Signature
    +es_importable() bool
  }
  class PuntoDeEntrada {
    <<interface>>
    +nodos() list~NodoCallable~
    +justificacion() str
  }
  class EntradaSinRestriccion {
    +nodos() todo lo importable
  }
  class EntradaPorListaPermitidos {
    +origen: str  // add_safe_globals en file:line
    +nodos() solo los tipos declarados
  }
  class Sink {
    +categoria: SinkKind
    +primitiva: str
  }
  class Cadena {
    +camino: list~NodoCallable~
    +entrada: PuntoDeEntrada
    +sink: Sink
    +opcodes() bytes
    +sigilo: int
    +cobertura_estatica: float
  }
  PuntoDeEntrada <|.. EntradaSinRestriccion
  PuntoDeEntrada <|.. EntradaPorListaPermitidos
  Cadena --> PuntoDeEntrada
  Cadena --> Sink
  Cadena "1" --> "*" NodoCallable
  NodoCallable --> NodoCallable : puede_invocar
```

Dos campos de `Cadena` merecen atención porque son los que hacen el informe defendible: `justificacion()` de la entrada —**dónde exactamente, fichero y línea, el objetivo abrió esa puerta**— y `cobertura_estatica`, la fracción del camino que se resolvió estáticamente frente a la que se asumió. Sin el primero el hallazgo no es accionable; sin el segundo es una afirmación sin margen de error declarado.

Decisión de ingeniería (de seguridad, no opcional): la validación deserializa el pickle, que **ejecuta código**; corre siempre en un **contenedor efímero sin red ni credenciales**, orquestado desde el proceso principal, que nunca deserializa nada. El análisis estático evita ejecutar; solo el paso de validación toca el sandbox. Las cadenas halladas son armas → flujo de **divulgación responsable** integrado (no publicar, reportar al mantenedor).

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Análisis estático | `ast` + `inspect` + `importlib` | Analizar el código de las dependencias y qué es importable/invocable con la semántica exacta de Python, sin ejecutarlo | Ejecutar para introspeccionar — peligroso e innecesario en el descubrimiento |
| Triaje del régimen | `ast` + `packaging.version` | Encontrar las llamadas de carga, sus argumentos y la versión de `torch` instalada: barato y decide si lo demás aplica | Asumir el peor caso — produce informes que el cliente refuta con su `pip freeze` |
| Grafo | `networkx` | Alcanzabilidad y caminos a sinks con poda; algoritmos probados | Búsqueda ad-hoc — explota sin poda |
| Pickle | `pickletools` | Construir y desensamblar opcodes (`REDUCE`/`GLOBAL`/`BUILD`) a bajo nivel | Escribir opcodes a mano — frágil |
| Base ofensiva/defensiva | `fickling` | Decompilación y construcción de payloads como base; se extiende con el descubrimiento que le falta | Reimplementar el desensamblador |
| Scanners a evaluar | `picklescan` / `ModelScan` | Medir la tasa de bypass es el entregable de riesgo; son las defensas reales del ecosistema | Asumir la cobertura — la investigación de 2026 la desmiente |
| Aislamiento | Docker / `nsjail` | Deserializar en un contenedor efímero sin red; contener el RCE de validación | Deserializar en el host — RCE en tu máquina |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Triaje del régimen de carga (días, no semanas)**: recorrer el árbol de decisión sobre un proyecto real, detectar `pickle_module`, `weights_only=False` y las entradas de `add_safe_globals`. **Entrega valor por sí solo** y delimita el resto del trabajo.
2. **Grafo de llamadas + sinks (semanas 1-2)**: análisis estático con `ast` de un entorno pequeño, grafo de callables importables anotando sinks peligrosos, con el punto de entrada ya abstraído. Sin construir pickles aún — se valida el modelo de alcanzabilidad.
3. **Búsqueda con poda + constructor + sandbox**: caminos a sinks con poda; `pickletools` arma el pickle candidato; contenedor efímero que deserializa y confirma la ejecución. El aislamiento robusto es requisito antes de escalar.
4. **Evaluación de scanners + loading paths + divulgación**: medir bypass contra picklescan/ModelScan, cubrir los múltiples *loading paths* de los frameworks de ML, y el flujo de divulgación responsable + informe de riesgo de supply chain con la cobertura declarada.

# Cosas a tener en cuenta

> [!danger]+ Descubrir gadgets ejecuta y genera código peligroso
> Validar una cadena implica deserializar el pickle construido, que ejecuta la primitiva. Hacerlo SIEMPRE en un sandbox aislado y desechable (contenedor sin red, sin credenciales, efímero). Un fallo aquí ejecuta RCE en tu propia máquina de análisis. Y las cadenas descubiertas son armas: tratarlas con la disciplina de divulgación responsable si afectan a librerías públicas.

- **El espacio de gadgets es enorme.** Con cientos de dependencias, la búsqueda ingenua explota. Necesita poda agresiva: priorizar callables con firmas peligrosas (`os.system`, `subprocess`, `eval`, `__import__`, cargadores dinámicos) y modelar alcanzabilidad, no fuerza bruta.
- **El análisis estático tiene límites.** Callables construidos dinámicamente, `getattr` sobre *strings*, indirección: parte del grafo no se ve estáticamente. Ser honesto sobre la cobertura —como un campo del resultado, no como una nota al pie— y complementar con ejecución controlada donde haga falta.
- **El régimen de carga manda sobre todo lo demás.** Un hallazgo contra un objetivo con `torch` 2.6+ y sin `add_safe_globals` es muy distinto de uno contra `pickle.load` directo. Clasificarlo bien es la diferencia entre un informe creíble y uno inflado.
- **Divulgación responsable.** Si `picklechain` encuentra una cadena nueva en una librería popular, es una vulnerabilidad de supply chain real. El flujo correcto es reportar al mantenedor, no publicar el arma.

# Dónde se tuerce

- **Empezar por el grafo.** Es la parte intelectualmente atractiva y la que puede no aplicar al objetivo. El triaje cuesta días y dice si hay partido; hacerlo después es gastar semanas para descubrir que el cliente ya estaba en 2.6 sin lista de permitidos.
- **Ignorar la lista de permitidos.** Es el error estratégico: deja el proyecto anclado al mundo pre-2.6 y lo convierte en un reimplementador de fickling. La lista es la superficie viva.
- **Poda tardía.** Un grafo de cientos de dependencias sin poda hacia sinks no termina, y el síntoma aparece tarde, cuando ya se ha construido todo alrededor. La poda va en el diseño de la búsqueda, no encima.
- **Estimar en tres semanas.** Análisis estático de un árbol de dependencias completo, modelado de alcanzabilidad, construcción de opcodes, sandbox robusto y evaluación de scanners: la estimación original era claramente corta, de ahí las 4-5 semanas. Es el proyecto más ambicioso del catálogo y conviene que su plan lo refleje.

# Fuera de alcance

No entrena ni manipula modelos (no es envenenamiento de datos). No es un scanner defensivo de propósito general (fickling/ModelScan ya existen) — su modo defensivo es *variant analysis*, complementario. No cubre deserialización en otros lenguajes (Java/.NET ya tienen ysoserial). Se centra en el descubrimiento ofensivo de cadenas pickle sobre el entorno del objetivo.

# El entregable

**Criterio de terminado.** Dado un entorno virtual de laboratorio con dependencias conocidas, `picklechain` clasifica correctamente el régimen de carga de tres proyectos de prueba (uno con `pickle.load` directo, uno con `torch` 2.6 y lista de permitidos, uno con el footgun del `pickle_module`), descubre al menos una cadena de gadgets alcanzable hasta RCE que no está en el corpus público de fickling —y al menos una que parte de una entrada de `add_safe_globals`—, construye el pickle en sandbox y lo valida, y reporta qué scanners la detectan, cuáles la dejan pasar, y qué fracción del camino se resolvió estáticamente.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La tasa de bypass de los scanners de firma frente a las cadenas descubiertas en el entorno del objetivo</mark>, con el matiz que la hace relevante en 2026: desglosada por régimen de carga. La cifra que se enseña: «de las N cadenas descubiertas, los scanners detectan M; y de las K que parten de la lista de permitidos del propio objetivo, detectan cero — porque ningún scanner genérico sabe qué hay en ella». Esa segunda mitad es el hallazgo original y no existe en la literatura publicada.

**El laboratorio.** Tres entornos virtuales versionados, uno por régimen de carga, cada uno con un proyecto mínimo que carga un checkpoint: `pickle.load` desnudo, `torch` 2.6 con `add_safe_globals` sobre un par de clases propias plausibles, y `torch` 2.6 con `pickle_module` pasado «por compatibilidad». Más el contenedor efímero de validación y los tres scanners anclados a versión. El valor del lab está en que los tres casos son realistas: los he visto en código de producción, no son paja de laboratorio.

**La demo.** La cadena que sale de la propia lista de permitidos del objetivo. Treinta segundos: la herramienta señala `app/checkpoint.py:41 — add_safe_globals([ConfigLoader])`, dibuja el camino `ConfigLoader.__setstate__ → importlib.import_module → os.system`, construye el pickle, lo valida en el contenedor, y muestra que picklescan y ModelScan lo marcan como limpio. El README abre con la reorientación: *PyTorch 2.6 hizo seguro el valor por defecto, y con ello movió toda la superficie a la lista de permitidos de cada aplicación — que es distinta en cada despliegue y que ningún scanner de firma puede conocer*.

# Conexiones en el vault

Es la profundización ofensiva de [[11 - Pickle y la deserialización insegura de modelos]] y enlaza con [[12 - Esteganografía en tensores]] (ocultar la carga donde el scanner no mira) y [[00 - El pipeline de datos y su superficie de ataque]]. El arsenal defensivo que evalúa vive en [[00 - Qué es fickling y análisis de pickle]], [[01 - Uso ofensivo y defensivo de fickling]] y [[00 - Qué es ModelScan]]. El análisis estático de código conecta con el whitebox del vault (Semgrep/CodeQL) y con el espíritu del [[07 - Reconstructor de protocolos binarios]] del catálogo de Go (entender una estructura para explotarla). La disciplina de divulgación, con [[01 - Reglas, legalidad y conducta]]; la de reportar cobertura en vez de fingir exhaustividad, con [[23 - Verificador de rutas de Active Directory]].

> [!info]+ Fuentes
> - Ian Haken, [*Automated Discovery of Deserialization Gadget Chains*](https://i.blackhat.com/us-18/Thu-August-9/us-18-Haken-Automated-Discovery-of-Deserialization-Gadget-Chains.pdf) (Black Hat US 2018) — el precedente conceptual en Java.
> - *The Art of Hide and Seek: Making Pickle-Based Model Supply Chain Poisoning Stealthy Again* (USENIX Security 2026) — gadgets nuevos y tasas de bypass de los scanners actuales.
> - PyTorch, [PR #137602 — flip `weights_only` default to `True`](https://github.com/pytorch/pytorch/pull/137602) y la [documentación de `torch.load`](https://docs.pytorch.org/docs/stable/generated/torch.load.html) — el cambio de defecto en 2.6, `add_safe_globals`, y la nota de que un `pickle_module` no nulo desactiva la protección (consultado 2026-12-27).
> - Trail of Bits, [fickling](https://github.com/trailofbits/fickling) — desensamblado, detección y construcción de payloads pickle.
