---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - Server-Side/SSTI
  - Tipo/Proyecto
Descripción: "Introspecciona en vivo el SandboxedEnvironment de Jinja2 real del objetivo para derivar el escape que funciona contra esa configuración, en vez de probar la lista fija de tplmap"
Fecha de actualización: 2026-12-27
Nota previa: "[[18 - Discriminador de oráculos temporales]]"
Nota siguiente: "[[20 - Auditor de predicción de tokens de sesión]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 2
Esfuerzo: 2 semanas
Lenguaje: Python
---

**Nombre propuesto**: `sandbreak`

Explotar SSTI en Jinja2 sin sandbox es un `{{cycler.__init__.__globals__.os}}` de manual. El problema empieza cuando la aplicación usa `SandboxedEnvironment`, que bloquea el acceso a atributos `__dunder__` y corta la cadena clásica. Ahí las herramientas actuales (`tplmap`, `PayloadsAllTheThings`) tiran de **lista fija de payloads conocidos**: si uno funciona, suerte; si la config bloquea justo ese, te quedas sin saber si el sandbox es infranqueable o si simplemente no probaste el gadget correcto.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

El sandbox de Jinja2 no es binario: es un conjunto de reglas (`is_safe_attribute`, `is_safe_callable`, atributos y builtins prohibidos) que **cada aplicación configura distinto**, a veces subclaseando el entorno para añadir o quitar restricciones. `sandbreak` no adivina: <mark style="background: #ADCCFFA6;">reconstruye el grafo de objetos alcanzables bajo esa política concreta</mark> y busca en él un camino hasta una primitiva peligrosa (ejecución, lectura de fichero, SSRF). En vez de "prueba estos 30 payloads", responde "bajo *esta* configuración, el objeto `X` es alcanzable, expone el atributo `Y`, y esta es la cadena".

La clave: si tienes acceso local a la versión de Jinja2 y a la configuración del entorno (whitebox, o porque replicas la versión), puedes hacer la búsqueda **offline y exhaustiva** contra el sandbox real, y solo disparar contra el objetivo el payload que ya sabes que resuelve.

# La historia de escapes valida la tesis — y corrige la arquitectura

Los tres escapes públicos del `SandboxedEnvironment` tienen el mismo patrón, y ese patrón es el argumento del proyecto.

| CVE | Vía | Qué enseña |
| - | - | - |
| CVE-2016-10745 | Familia `format` | El sandbox hookea el acceso a atributos, pero `str.format` ya es un callable permitido que interpreta su propia mini-sintaxis |
| CVE-2019-10906 | `str.format_map` | Mismo agujero, hermano no cubierto. La política se escribió por enumeración, y la enumeración se olvidó uno |
| **CVE-2025-27516** | Filtro `\|attr` → método `format` | El sandbox **sí** intercepta las llamadas a `str.format`. Pero `\|attr` obtenía una referencia al `format` *plano* sin pasar por el `getattr` del entorno |

<mark style="background: #FF5582A6;">Los tres son la misma familia (`format`) y el último llegó por un **filtro**, no por un acceso a atributo.</mark> El parche de la 3.1.6 (2025-03-05) consistió exactamente en hacer que `do_attr` pase por `environment.getattr`. NVD le da un CVSS v3.1 de 8.8.

La consecuencia de diseño es importante y la versión anterior de esta nota no la tenía: **el grafo no puede tener solo aristas de atributo**. Tiene que modelar al menos tres clases de arista, porque una política puede cubrir una y dejar las otras abiertas:

1. **Acceso a atributo** (`obj.attr`, `obj['attr']`) — lo que `is_safe_attribute` filtra.
2. **Mediación por filtro** (`obj|attr('x')`, `obj|map(...)`, filtros custom de la app) — la vía de CVE-2025-27516, y la que una subclase endurecida casi nunca revisa.
3. **Globales y tests del entorno** (funciones inyectadas en el contexto, `namespace`, `lipsum`, `cycler`, más lo que la app añada) — el punto de partida de la búsqueda.

> [!important]+ El filtro custom de la aplicación es el gadget más probable de 2026
> Un `SandboxedEnvironment` recién parcheado y sin tocar es hoy razonablemente sólido. Lo que no lo es: el filtro que el equipo de la aplicación registró para formatear fechas, serializar un objeto o resolver una ruta. Ese filtro no lo ha auditado nadie, recibe un objeto del contexto y puede devolver cualquier cosa. <mark style="background: #8000E1A6;">Enumerar los filtros registrados por la app y tratarlos como aristas de primera clase es, probablemente, el mayor valor del proyecto</mark> — y es justo lo que ninguna lista de payloads públicos puede contener, porque el filtro es propio de ese cliente.

# Alcance del proyecto

Una herramienta con dos modos:

1. **Introspección local (whitebox / réplica).** Dada una versión de Jinja2 y un `SandboxedEnvironment` (por defecto o subclaseado), instancia el sandbox y **recorre el grafo de atributos, filtros y llamables** partiendo de los objetos expuestos en el contexto de plantilla (`cycler`, `joiner`, `namespace`, los globales y filtros que haya), aplicando en cada arista las reglas reales del sandbox. Encuentra caminos hasta gadgets objetivo.
2. **Sondeo remoto (blackbox).** Envía sondas mínimas para fingerprintear versión y qué restricciones están activas (qué atributos y qué filtros devuelven error vs. valor), estrecha las hipótesis y, con la versión inferida, corre la búsqueda local contra esa réplica.

Emite la cadena de escape, o un veredicto honesto de que bajo esa política no hay camino a las primitivas buscadas.

# Funcionalidades principales

| **Funcionalidad**                              | **Por qué importa**                                                                                                               |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| Búsqueda de caminos en el grafo de objetos | Deriva el escape para *esta* config en vez de probar una lista; encuentra gadgets que no están en ningún payload público      |
| Aristas de filtro, no solo de atributo     | Es la vía de CVE-2025-27516 y la de los filtros custom de la app — la superficie que ninguna política endurecida revisa        |
| Evaluación de la política real del sandbox | Aplica `is_safe_attribute`/`is_safe_callable` en cada arista: distingue lo prohibido de lo alcanzable, no adivina             |
| Fingerprint de versión y restricciones     | Sondas mínimas identifican qué Jinja2 y qué reglas hay activas, para elegir la réplica correcta                               |
| Veredicto de "no explotable" con prueba    | Si no hay camino, lo dice y muestra qué aristas cortan — un negativo fundamentado vale para el informe tanto como un positivo |
| Cadena mínima                              | Entre varios caminos, elige el más corto y sigiloso (menos llamadas, menos ruido en logs de sandbox-escape)                   |

# Funcionalidades secundarias

- **Objetivos configurables**: no solo RCE — lectura de fichero, SSRF vía `urlopen` alcanzable, o solo fuga de config. Muchas veces basta con leer un secreto.
- **Cobertura de otros motores**: la arquitectura (grafo de objetos + política) generaliza a `Twig` (PHP), `Freemarker`/`Pebble` (Java); Jinja2 es el primer backend por ser el terreno natural de Python.
- **Generación de variantes evasivas**: una vez hallado el camino, ofrecer codificaciones alternativas del payload para esquivar un WAF que filtre `{{`/`__`/`attr`.
- **Modo educativo**: dibujar el grafo de por qué la cadena funciona — excelente material didáctico sobre por qué los sandboxes de lenguaje son frágiles.

# Casos de uso y actores

- **Pentester web / bug hunter** frente a un SSTI donde el payload de `tplmap` rebota y no sabe si rendirse.
- **Whitebox / revisor de código** que tiene la config del entorno y quiere saber si su `SandboxedEnvironment` custom —y sobre todo sus filtros propios— es realmente seguro.
- **Blue team / desarrollador** validando que su hardening del sandbox no deja un gadget alcanzable.

# Qué existe ya y dónde se queda corto

- **tplmap** automatiza detección y explotación, pero con cadenas fijas por motor. Ante un sandbox no estándar, no razona: reintenta payloads. Además lleva años con mantenimiento escaso.
- **PayloadsAllTheThings / HackTricks** son catálogos excelentes de gadgets *conocidos*. No descubren gadgets nuevos para una config concreta, y por definición no contienen los filtros custom de la aplicación del cliente.
- La investigación de escapes de sandbox de Jinja2 es artesanal y manual: CVE-2025-27516 la encontró una persona leyendo el código de `do_attr`, no una herramienta. Nadie ha automatizado la **búsqueda de caminos sobre la política real**.

El hueco: pasar de "lista de payloads" a "resolver el sandbox de este objetivo como un problema de alcanzabilidad en un grafo".

# Lo que la defensa de 2026 te va a romper

- **El sandbox parcheado reduce el corpus público, y eso sube el valor del proyecto.** Con la 3.1.6+, los tres escapes históricos están cerrados. Un `tplmap` contra un objetivo actualizado falla en todo. Pero el objetivo de hoy también ha añadido filtros propios, y ahí no ha mirado nadie: el territorio se ha desplazado de «gadget público» a «gadget de esta aplicación», que es exactamente donde `sandbreak` opera.
- **WAF sobre la sintaxis de plantilla.** `{{`, `}}`, `__`, y cada vez más `attr` y `format` como palabras, están firmados en los rulesets comerciales. El camino hallado offline puede ser inviable por el transporte. La generación de variantes evasivas deja de ser funcionalidad secundaria: es lo que hace entregable el resultado. Enlaza directo con [[29 - Diferenciador de parseo WAF ↔ aplicación]], que es la herramienta hermana para ese problema.
- **Subclases con deny-list son la norma en código maduro.** Y una deny-list es exactamente lo que un buscador de caminos derrota: enumera lo prohibido, deja todo lo demás. El modo whitebox contra la subclase real del cliente es el caso de uso más rentable y el más fácil de vender en un informe.
- **Hay escapes que no pasan por el grafo de objetos.** OSV publicó en julio de 2026 una entrada (`PYSEC-2026-1472`) sobre un fallo del compilador de plantillas donde un **nombre de fichero** malicioso lleva a ejecución de Python arbitraria *sin necesidad de romper el sandbox*. <mark style="background: #FFB8EBA6;">El modelo de alcanzabilidad no ve esa clase de fallo</mark>, y conviene decirlo en el informe: «no hay camino en el grafo» no es «no hay RCE». Las versiones que esa entrada declara afectadas y corregidas no cuadran con el hilo de la 3.1.6, así que hay que comprobarlas en el repositorio de Pallets antes de citarlas.

# Por qué Python

Jinja2 *es* Python, y su sandbox es introspección de objetos Python en tiempo de ejecución. Puedes importar la misma versión que corre el objetivo, instanciar el mismo `SandboxedEnvironment`, y recorrer `dir()`/`getattr` aplicando literalmente las funciones del sandbox — el motor de análisis y el objeto analizado son el mismo lenguaje. En cualquier otro lenguaje esto sería reimplementar el intérprete de Jinja2; en Python es usarlo.

# Arquitectura

El corazón es un **problema de búsqueda en grafo**, y conviene tratarlo como tal: un explorador que expande nodos (objetos) por aristas (atributos, filtros, llamables) aplicando una *política de poda* que es, literalmente, el sandbox. Separar el **motor de búsqueda** de la **política del sandbox** permite enchufar tanto el `SandboxedEnvironment` estándar como una subclase endurecida del cliente sin tocar el explorador.

```mermaid
flowchart TB
  FP["Fingerprint<br/>(versión + reglas + filtros)"] --> ENV["Réplica del sandbox<br/>(venv por versión)"]
  ENV --> EXP["Explorador de grafo<br/>(BFS con poda)"]
  POL["Política = is_safe_attribute<br/>/ is_safe_callable"] --> EXP
  FIL["Registro de filtros<br/>(estándar + custom de la app)"] --> EXP
  EXP --> PATH["Camino → gadget objetivo"]
  PATH --> MIN["Minimización de la cadena"]
  MIN --> GEN["Generador de payload<br/>(+ variantes evasivas)"]
  GEN --> RT["Transporte: disparo remoto"]
```

- **Fingerprinter**: sondas remotas → hipótesis de versión, reglas y filtros disponibles; selecciona la réplica local (un venv por versión de Jinja2).
- **Motor de búsqueda** (`GadgetSearch`): BFS/IDDFS sobre el grafo de objetos con poda por profundidad, revisitas y priorización hacia builtins peligrosos. Agnóstico de la política.
- **Política** (`SandboxPolicy`): envuelve las funciones reales del sandbox; se inyecta. El estándar y la subclase del cliente son dos implementaciones.
- **Generador**: del camino a un payload minimal, con codificaciones alternativas para WAF.

## El modelo de aristas

Es la parte que decide si el proyecto encuentra lo que una lista de payloads no. Un nodo es un objeto alcanzable; una arista es **cualquier mecanismo de Jinja2 que lleva de un objeto a otro**, y cada mecanismo tiene su propio punto de control en el sandbox — o carece de él.

```mermaid
classDiagram
  class Nodo {
    +objeto
    +profundidad
    +es_sink() bool
  }
  class Arista {
    <<interface>>
    +expandir(Nodo) Nodo
    +punto_de_control() str
  }
  class AristaAtributo {
    +punto_de_control() "is_safe_attribute"
  }
  class AristaFiltro {
    +nombre_filtro
    +punto_de_control() "ninguno hasta 3.1.6"
  }
  class AristaLlamada {
    +punto_de_control() "is_safe_callable"
  }
  class AristaGlobal {
    +punto_de_control() "ninguno: es la raíz"
  }
  Arista <|.. AristaAtributo
  Arista <|.. AristaFiltro
  Arista <|.. AristaLlamada
  Arista <|.. AristaGlobal
  Nodo --> Arista : expandida por
  note for AristaFiltro "La vía de CVE-2025-27516\ny de los filtros custom.\nEl hueco con menos auditoría."
```

Que cada arista **declare su punto de control** es lo que permite emitir el veredicto negativo con prueba: «no hay camino, y estas son las aristas que lo cortan, con la regla concreta que las corta». Un negativo sin esa traza no vale para un informe.

Decisión de ingeniería: la introspección **ejecuta código** (descriptores, `property`), así que el explorador corre en un **subproceso aislado y desechable** con límites de tiempo y recursos; el proceso principal solo recibe el grafo serializado. Aislar el análisis del analizador es requisito de seguridad, no un extra.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Sujeto | `jinja2` (multi-versión) | El sandbox real es el oráculo de verdad; instanciar la misma versión que el objetivo elimina toda conjetura | Lista fija de payloads (`tplmap`) — no razona |
| Introspección | `inspect` + `gc` | Descubren atributos, llamables y referencias vivas del grafo de objetos con la semántica exacta de Python | Parseo de fuente estático — pierde lo dinámico |
| Grafo | `networkx` | Modelar objetos/aristas y buscar caminos (shortest path a un gadget) con algoritmos ya probados | Estructura ad-hoc — reinventar BFS/ciclos |
| Aislamiento | `subprocess` + `resource`/`multiprocessing` | Ejecutar la introspección en un sandbox de proceso con límites; contener efectos de descriptores | Introspeccionar en el proceso principal — riesgo real |
| Matriz de versiones | `uv` (un venv por versión) | `uv` resuelve e instala en segundos, así que mantener diez réplicas de Jinja2 es viable en CI | Un solo entorno — el fingerprint deja de servir |
| Remoto | transporte tras puerto | Fingerprint y disparo; con huella de cliente controlada (ver nota 34) | `requests` directo — menos control y más detectable |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Motor de búsqueda sobre el sandbox estándar (semana 1)**: dado un `SandboxedEnvironment` local de una versión **anterior a la 3.1.6**, encontrar el camino de CVE-2025-27516 por sí solo. Es el mejor test posible: un escape real, documentado, que la herramienta debe redescubrir sin que nadie se lo diga.
2. **Aristas de filtro + política inyectable + veredicto negativo**: las tres clases de arista, soporte de subclases endurecidas, y sobre una config que corta la cadena, emitir "no explotable" con las aristas responsables y su punto de control.
3. **Fingerprint remoto**: sondas mínimas → versión, reglas y **filtros registrados** → selección de réplica. Cierra el flujo blackbox.
4. **Generador de payload + variantes evasivas + aislamiento robusto**: minimización del camino, codificaciones anti-WAF, y el subproceso con límites bien acotado.

# Cosas a tener en cuenta

> [!warning]+ La versión importa, y mucho
> Los objetos expuestos, los atributos, los filtros y las reglas del sandbox cambian entre versiones de Jinja2 — la 3.1.6 cambió el comportamiento de `do_attr`, que es una arista entera del grafo. Un camino válido en una versión no lo es en otra. El fingerprint de versión no es opcional: es lo que hace que la búsqueda local sea representativa del objetivo.

- **El grafo de objetos es cíclico y enorme.** Sin poda (profundidad máxima, evitar revisitas, priorizar aristas hacia builtins peligrosos) la búsqueda explota. Es el reto técnico central del proyecto.
- **Introspeccionar ejecuta código.** Recorrer atributos puede invocar `property` y descriptores con efectos. Hazlo en un entorno aislado y desechable, nunca contra objetos vivos con estado sensible.
- **El sandbox puede estar subclaseado.** Muchas apps añaden o quitan reglas, y casi todas registran filtros propios. El modo whitebox debe aceptar la subclase real; el blackbox, inferir divergencias respecto al entorno estándar.
- **«No hay camino» no es «no hay RCE».** El grafo de objetos no cubre fallos del compilador de plantillas ni de la capa de carga. El veredicto negativo tiene que declarar su propio alcance.

# Dónde se tuerce

- **Buscar RCE y nada más.** El camino a `os.system` puede no existir y el camino a leer `settings.py` sí — y con el `SECRET_KEY` del cliente en la mano, el impacto del informe es igual de alto. Los objetivos configurables son fase 2, no funcionalidad secundaria.
- **Ampliar a otros motores antes de cerrar Jinja2.** Twig y Freemarker son la rama fácil y el sumidero de tiempo: cada motor es un ecosistema de introspección distinto. Un Jinja2 resuelto vale más que tres motores a medias.
- **No aislar el explorador «de momento».** Introspeccionar ejecuta descriptores arbitrarios del árbol de dependencias del objetivo. El subproceso con límites va en la fase 1, no cuando duela.
- **Confundir el grafo con la realidad.** El payload que el grafo valida offline puede rebotar en el WAF, romperse por la codificación del transporte o fallar por un filtro de la app que el fingerprint no vio. Validar contra una app real de laboratorio es parte del criterio de terminado, no un extra.

# Fuera de alcance

No detecta el SSTI (eso es la fase previa, cubierta por fuzzing/`{{7*7}}`). No cubre inyección en plantillas cliente ni XSS derivado. No busca fallos del compilador ni de la capa de carga de plantillas — solo alcanzabilidad en el grafo de objetos bajo la política. Ampliar a otros motores es trabajo posterior, no del primer entregable.

# El entregable

**Criterio de terminado.** Dado un `SandboxedEnvironment` local (estándar y una subclase endurecida), encuentra un camino a RCE en el primero y emite un "no explotable" fundamentado en el segundo; el fingerprint remoto identifica la versión con sondas mínimas; y la cadena emitida se ejecuta contra una app Jinja2 real de laboratorio.

**La métrica de impacto.** Sobre una **matriz de configuraciones** del laboratorio (ver abajo), la tabla comparativa `sandbreak` vs `tplmap`: cuántas resuelve cada uno, y cuántos veredictos negativos son correctos. <mark style="background: #FF5582A6;">La cifra que se enseña: «resuelve N de M configuraciones donde tplmap resuelve 1, y acierta los M−N negativos»</mark>. La prueba de fuego, y el titular del README: **redescubre CVE-2025-27516 por sí solo, sin tenerlo en ningún corpus**.

**El laboratorio.** Una matriz, no un caso: versiones de Jinja2 (al menos 3.1.4, 3.1.5 y 3.1.6+) × configuraciones de sandbox (por defecto, subclase con deny-list, subclase con un filtro custom vulnerable). Son nueve celdas, cada una un `uv` venv, y con eso se barre el espacio y se dibuja dónde cada herramienta deja de funcionar. La celda «3.1.6 + filtro custom» es la que representa al objetivo real de 2026 y la que justifica el proyecto entero.

**La demo.** El negativo, no el positivo. Treinta segundos mostrando la salida contra la subclase endurecida: *«no explotable: `__class__` cortado por `is_safe_attribute`, `format` cortado desde la 3.1.6 en `do_attr`, `urlopen` no alcanzable a profundidad 6»*. Un escape más no impresiona a nadie; **un negativo con las aristas y la regla que las corta es lo que ninguna lista de payloads sabe decir**, y es lo que un revisor de código reconoce al instante como trabajo serio.

# Conexiones en el vault

El fundamento de la técnica está en [[00 - Motores de plantillas e introducción a SSTI]], [[02 - Explotación de SSTI - Jinja2]] y sobre todo [[04 - Evasión de filtros y sandbox en SSTI]], que este proyecto automatiza y lleva al caso de config no estándar. La primitiva final (RCE) conecta con [[00 - Introducción a los ataques server-side]] y con el whitebox de revisión de código. Las variantes evasivas se apoyan en [[08 - Arsenal de herramientas SSTI]] y, para el problema del WAF, en el proyecto hermano [[29 - Diferenciador de parseo WAF ↔ aplicación]].

> [!info]+ Fuentes
> - GitHub Advisory, [GHSA-cpwx-vrp4-4pq7 — Jinja2 sandbox breakout through attr filter selecting format method](https://github.com/advisories/GHSA-cpwx-vrp4-4pq7) (CVE-2025-27516, corregido en 3.1.6, 2025-03-05) — el escape por filtro y su parche (consultado 2026-12-27).
> - NVD, [CVE-2025-27516](https://nvd.nist.gov/vuln/detail/CVE-2025-27516) — CVSS v3.1 8.8 y versiones afectadas.
> - Jinja2, [documentación de `SandboxedEnvironment`](https://jinja.palletsprojects.com/en/stable/sandbox/) — `is_safe_attribute`/`is_safe_callable`, la política real.
> - OSV, [PYSEC-2026-1472](https://osv.dev/PYSEC-2026-1472) — ejecución arbitraria vía nombre de fichero en el compilador, sin romper el sandbox; versiones por verificar contra el repositorio de Pallets.
> - HackTricks, [Jinja2 SSTI](https://hacktricks.wiki/en/pentesting-web/ssti-server-side-template-injection/jinja2-ssti.html) — catálogo de gadgets conocidos como línea base.
