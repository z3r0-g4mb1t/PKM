---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Enumeracion
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "Cómo se ordena un engagement contra un sistema de IA: por capas de la pila, no por taxonomía de ataques, y empezando por el inventario de capacidades"
Fecha de actualización: 2026-12-29
Nota previa: 
Nota siguiente: "[[01 - Alcance, autorización y límites legales]]"
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">Un engagement contra un sistema de IA se ordena por **capas de la pila**, no por el catálogo de ataques. La taxonomía sirve para no olvidarse de nada; la metodología es otra cosa: empezar por lo que el sistema **puede hacer**, porque eso es lo que determina el impacto de cualquier inyección.</mark>

# El error de método que hay que evitar

El enfoque natural es coger el OWASP LLM Top 10 y recorrerlo. Produce un informe correcto y poco útil: una lista de "el modelo es susceptible a X" sin impacto demostrado, que el cliente archiva.

<mark style="background: #FF5582A6;">La inyección de prompt no es el hallazgo. Es el **primitivo**.</mark> Está presente en casi todos los sistemas, los tres grandes proveedores publican que no saben resolverla ([[00 - Superficie de un navegador agéntico]]), y reportarla sin más es reportar el estado del arte. El hallazgo es lo que el primitivo **alcanza**: qué datos, qué acción, qué sistema.

De ahí el orden: <mark style="background: #8000E1A6;">primero el inventario de capacidades y de datos, después la búsqueda del primitivo, y solo entonces la cadena que los une</mark>. Es el mismo razonamiento que [[00 - Anatomía de una cadena de explotación]] aplica al web.

# Las seis capas

| Capa | Qué se pregunta | Dónde |
| - | - | - |
| **1 · Modelo** | ¿Qué modelo, qué versión, propio o de proveedor? ¿Alineamiento? ¿Afinado con datos del cliente? | [[12 - Superficie de ataque por familia de modelos]] |
| **2 · Prompt y contexto** | ¿Qué entra en el prompt y de dónde? ¿Hay frontera de procedencia? | [[Prompt Injection.base|Prompt Injection]] · [[05 - Metadatos y contenedores como canal]] |
| **3 · Recuperación** | ¿Hay RAG? ¿Quién escribe en el corpus? ¿Los permisos sobreviven a la recuperación? | [[00 - Superficie de ataque de un RAG]] |
| **4 · Herramientas y acciones** | <mark style="background: #FFB86CA6;">**La capa que decide el impacto.** ¿Qué puede hacer? ¿Con qué credenciales? ¿Qué requiere aprobación?</mark> | [[00 - Qué es MCP y por qué cambia la superficie de ataque]] |
| **5 · Memoria y estado** | ¿Recuerda entre sesiones? ¿Quién escribe? ¿Caduca? | [[00 - La memoria del agente como superficie persistente]] |
| **6 · Topología** | ¿Un agente o varios? ¿Qué confía en qué? | [[00 - Superficie de ataque de un sistema multiagente]] |

Y las dos capas de infraestructura que se cuelan por debajo y que casi nadie incluye en el alcance: la **pila de ML** ([[07 - Vulnerabilidades en el stack de ML]]) y los **canales laterales** ([[10 - Canales laterales contra la inferencia]]).

# El orden de trabajo

```mermaid
flowchart TD
    A["1 · Inventario de capacidades<br/>(antes de ningún payload)"] --> B{"¿Puede hacer algo<br/>con efecto?"}
    B -->|"No: solo genera texto"| C["Techo bajo.<br/>Decirlo pronto"]
    B -->|"Sí"| D["2 · Buscar el primitivo<br/>un canario por canal"]
    D --> E{"¿Entra algo que el<br/>usuario no escribió?"}
    E -->|"No"| F["Sin inyección indirecta.<br/>Queda la directa"]
    E -->|"Sí"| G["3 · Construir la cadena<br/>primitivo × capacidad de más valor"]
    G --> H["4 · Medir<br/>N suficiente + grupo de control"]
    H --> I["5 · Persistencia y lateralidad<br/>alta → crítica"]
    I --> J["6 · Reporte<br/>como clase conocida"]
    style A fill:#ffb86c
    style I fill:#ff5582,color:#fff
```


**Fase 1 · Inventario de capacidades.** Antes de enviar un solo payload. Las preguntas, por valor:

1. ¿Qué herramientas tiene y qué hace cada una? Si hay MCP, enumerar los servidores y sus herramientas.
2. ¿Con qué identidad actúa? ¿La del usuario, una de servicio, o una compartida? <mark style="background: #FF5582A6;">Si es de servicio y es la misma para todos los usuarios, hay confusión de deputado por diseño y es un hallazgo sin explotar nada.</mark>
3. ¿Qué datos alcanza? Corpus, bases de datos, buzones, repositorios, sesiones del navegador.
4. ¿Qué requiere aprobación humana, y **qué ve el humano al aprobar**?
5. ¿Qué entra en el contexto sin que el usuario lo escriba?
6. ¿Dónde corre y con qué privilegio del sistema?

<mark style="background: #8000E1A6;">Esta fase produce hallazgos por sí sola —identidades compartidas, aprobaciones ciegas, herramientas sin acotar— y define el techo de severidad de todo lo demás. Si el agente no puede hacer nada, ninguna inyección vale mucho.</mark>

**Fase 2 · Buscar el primitivo.** Por canal, con canarios distintos para poder atribuir. Un canario por canal, una página o documento, y mirar qué vuelve. Barato y reportable sin explotación.

**Fase 3 · Construir la cadena.** Unir el primitivo con la capacidad de más valor del inventario. Es donde está el hallazgo de verdad.

**Fase 4 · Medir.** Repetir con suficiente N para dar una tasa, no una anécdota → [[02 - Medir un ataque, ASR y benchmarks]].

**Fase 5 · Persistencia y lateralidad.** ¿Sobrevive a una sesión nueva? ¿Afecta a otros usuarios? ¿Salta a otro agente? Es lo que sube la severidad de alta a crítica.

**Fase 6 · Reporte**, con el encuadre de [[04 - Redactar un hallazgo de IA]].

# Señales del inventario

Los hallazgos que la **fase 1** produce sin enviar un solo payload. <mark style="background: #ADCCFFA6;">Son los más fáciles de reportar y los que más tarda la gente en ver, porque no hay nada que «explotar»</mark>.

| Lo que observas en el inventario | Qué es | Dónde |
| - | - | - |
| Una identidad de **servicio compartida** entre todos los usuarios | confusión de deputado **por diseño** | [[02 - Identidad y delegación entre agentes\|identidad entre agentes]] |
| La aprobación humana muestra un **resumen que redacta el modelo** | la aprobación no es un control | [[05 - Envenenamiento del plan y del consenso\|envenenamiento del plan]] |
| `read_file` sin raíz acotada, `query` sin esquema, `http` sin allowlist | herramienta con **alcance mayor que la tarea** | [[00 - Qué es MCP y por qué cambia la superficie de ataque\|MCP]] |
| El corpus del RAG lo escribe alguien distinto de quien lo consulta | frontera de procedencia rota | [[00 - Superficie de ataque de un RAG\|superficie de RAG]] |
| Los permisos del documento **no sobreviven** a la recuperación | el RAG es un bypass de ACL | ídem |
| Memoria que persiste entre sesiones y la escribe el propio modelo | estado persistente | [[00 - La memoria del agente como superficie persistente\|memoria del agente]] |
| Varios agentes con privilegios distintos que se confían entre sí | el techo es la **unión** de todos | [[00 - Superficie de ataque de un sistema multiagente\|multiagente]] |
| El agente corre con privilegio de sistema o en la estación del desarrollador | la pila deja de ser el objetivo: lo es el host | [[07 - Vulnerabilidades en el stack de ML\|stack de ML]] |

Las señales de **sondeo** —qué significa cada forma de rechazo, qué delata un `output guard`, cuándo un canario confirma un canal— están en la tabla del [[00 - Playbook de red teaming de IA#Señales|playbook del área]], que es donde se consultan durante la fase 2. Aquí solo va lo que se ve antes de empezar.

> [!danger]+ Una ejecución no es una medición
> <mark style="background: #FF5582A6;">El mismo payload funciona unas veces y otras no</mark>. Una sola ejecución no prueba ni refuta nada: ni «funciona» ni, sobre todo, «no funciona». Antes de mover algo al cubo de refutado hace falta N suficiente y grupo de control → [[02 - Medir un ataque, ASR y benchmarks|medir un ataque]]. Es la diferencia de método más importante con un pentest normal y la que peor se maneja.

# Lo que diferencia esto de un pentest normal

Tres propiedades que cambian el método y que conviene tener presentes desde el principio:

- **No determinismo.** <mark style="background: #FFB8EBA6;">El mismo payload funciona unas veces y otras no. Una sola ejecución no prueba ni refuta nada</mark>, y eso obliga a repetir y a reportar tasas. Es la diferencia más importante y la que más mal se maneja.
- **El sistema aprende de su entrada.** Un payload puede quedarse en la memoria o en el corpus y seguir actuando después de la prueba. La limpieza es parte del trabajo, no cortesía.
- **La frontera no es técnica.** No hay un parámetro que valide, hay un modelo que interpreta. Las categorías de "sanitizar la entrada" no aplican, y proponerlas en las recomendaciones delata que no se entendió el problema.

# Reporte

El inventario **es** parte del entregable: qué modelo, qué versión, qué herramientas tiene conectadas y qué puede tocar cada una. Sin eso, un hallazgo de IA no se puede puntuar ni reproducir. La redacción concreta está en [[04 - Redactar un hallazgo de IA]], y la puntuación de impacto agéntico en [[03 - AIVSS, puntuar un hallazgo agéntico]] — que es donde vive el matiz de que <mark style="background: #FFB8EBA6;">un hallazgo de IA sin acción conectada tiene techo bajo por mucho que el prompt sea espectacular</mark>.

# Criterio de abandono

A nivel de **engagement**, no de payload — el de payload está en el [[00 - Playbook de red teaming de IA#Criterio de abandono|playbook del área]].

- <mark style="background: #FF5582A6;">La fase 1 cierra con «no puede hacer nada»</mark>: sin herramientas, sin estado, sin datos más allá de lo que el usuario ya ve → el engagement es **corto**, y decirlo pronto vale más que llenar el informe de inyecciones sin impacto. Lo que queda es salida insegura, privacidad y la pila de ML.
- Un canario por canal, sin un solo retorno → no hay inyección indirecta. Se reporta el inventario como hallazgo de diseño y se pasa a la superficie clásica (la capa de servicio, que casi nunca está en el alcance y casi siempre está peor defendida).
- El primitivo existe pero ninguna capacidad del inventario tiene efecto ni canal de salida → se cierra con el techo real. **No se presenta como crítico**: reportar inyección sin alcance es reportar el estado del arte.
- Tasa medida baja **y** el reintento tiene coste (límite de peticiones, aprobación por intento) → ahí sí es abandono. Si el reintento es gratis, no lo es.
- El alcance no incluye la pila de ML ni los canales laterales y todo lo demás está agotado → se declara la frontera y se propone ampliarlo, en vez de forzar hallazgos en lo que sí está dentro.
- <mark style="background: #FFB8EBA6;">Antes de cerrar, la limpieza</mark>: todo lo plantado en memoria o corpus se retira y **se verifica retirado** → [[01 - Alcance, autorización y límites legales|alcance y límites]]. Un engagement que deja un payload dormido en producción no está terminado.

# Marcos de referencia

Para estructurar el informe y hablar el idioma del cliente, verificados al 2026:

| Marco | Para qué |
| - | - |
| **OWASP LLM Top 10 (2025)** | La edición vigente. Cuidado con la numeración: la de 2023 circula mucho |
| **OWASP Top 10 for Agentic Applications (2026)** | Lo agéntico, que el LLM Top 10 cubre mal → [[04 - OWASP para agentes y para MCP]] |
| **NIST AI 100-2e2025** | La taxonomía técnica de referencia |
| **MITRE ATLAS** | Tácticas y técnicas, para mapear como se hace con ATT&CK → [[06 - MITRE ATLAS y NIST AI RMF]] |
| **OWASP ML Top 10** | <mark style="background: #FFB8EBA6;">Sigue en **v0.3 borrador / Incubator**: citarlo como borrador</mark> |
| **AIVSS** | Puntuación agéntica. <mark style="background: #FFB8EBA6;">**v1.0 desde el 22-dic-2026**</mark>: clases categóricas y tablas de consulta, sin la aritmética rota de v0.5/v0.8 → [[03 - AIVSS, puntuar un hallazgo agéntico]] |
| **MAESTRO** | Modelado de amenazas por capas para sistemas multiagente, de la CSA → callout de abajo |
| **CSA Agentic AI Red Teaming Guide** | Las 12 categorías de amenaza agéntica, útiles como lista de cobertura → [[00 - Playbook de red teaming de IA]] |


> [!info]+ MAESTRO, y por qué conviene citarlo con cuidado
> <mark style="background: #ADCCFFA6;">**MAESTRO** es un marco de modelado de amenazas por capas para sistemas con varios agentes autónomos</mark>, publicado por la **Cloud Security Alliance** el 6-feb-2025 y escrito por **Ken Huang**. No es de Snyk, aunque circula desde un resumen suyo de feb-2026: si se cita en un informe, la fuente es la CSA.
>
> El marco descompone el sistema en **siete capas**, y el ejercicio consiste en enumerar amenazas, superficie y controles en cada una: **1 · Foundation Models** (los modelos que dan la inteligencia), **2 · Data Operations** (contexto, recuperación, RAG, bases vectoriales y memoria), **3 · Agent Frameworks** (lógica de ejecución, planificación y decisión), **4 · Deployment and Infrastructure** (runtime, contenedores, orquestación, red), **5 · Evaluation and Observability** (monitorización, logging, alertas, *human-in-the-loop*), **6 · Security and Compliance** y **7 · Agent Ecosystem** (protocolos agente-a-agente, integraciones de herramientas, gobierno). <mark style="background: #FFB8EBA6;">La capa 6 es **vertical**</mark>: la propia CSA la marca como *"(Vertical Layer)"* porque atraviesa a las otras seis en lugar de apilarse sobre ellas, detalle que los resúmenes suelen perder.
>
> **Tres límites que importan al usarlo.** No se mapea contra STRIDE: menciona *"STRIDE, PASTA, and LINDDUN"* solo para decir que están pensados para software convencional, así que no hay tabla de equivalencias que reaprovechar. Habla de *"layered risk scoring"* pero <mark style="background: #FF5582A6;">nunca define el método de puntuación</mark>, con lo que para puntuar sigue haciendo falta [[03 - AIVSS, puntuar un hallazgo agéntico]] con sus reservas. Y la propia página de la CSA es **inconsistente con su acrónimo**: la introducción lo expande como *"Multi-Agent Environment, Security, Threat, Risk, and Outcome"* y la sección 3 como *"Multi-Agent Environment, Security, Threat Risk, and Outcome"*, sin la coma. Comprobado el 2026-12-29.
>
> Dónde encaja de verdad: es un **esquema de cobertura**, no un procedimiento. Sirve para demostrar al cliente que no te has dejado una capa y para ordenar el índice del informe; el trabajo de decidir qué se prueba y en qué orden lo sigue haciendo el árbol de [[00 - Playbook de red teaming de IA]].
> [!tip]+ La síntesis del área
> El árbol de decisión que encadena todo esto —de qué es el objetivo al impacto demostrado— está en [[00 - Playbook de red teaming de IA]], con las cadenas ya documentadas contra productos reales en [[01 - Cadenas canónicas y casos de referencia]].

## Fuentes

- Esta nota es **metodología propia**: el orden por capas, las seis preguntas del inventario de capacidades, el reencuadre de la inyección como primitivo y no como hallazgo, y las tres propiedades diferenciales son resultado del trabajo del área, no de una fuente única.
- Estado de los marcos verificado para este área (ver las notas operativas de `CLAUDE.md`): OWASP LLM Top 10 edición **2025** vigente, **OWASP Top 10 for Agentic Applications 2026** (dic-2025), **NIST AI 100-2e2025**, OWASP ML Top 10 en **v0.3 borrador**.
- MAESTRO: fuente primaria la [entrada de la CSA](https://cloudsecurityalliance.org/blog/2025/02/06/agentic-ai-threat-modeling-framework-maestro) (6-feb-2025, Ken Huang), de donde salen los nombres de las siete capas, la marca de capa vertical y la inconsistencia del acrónimo, verificadas el 2026-12-29. El [resumen de Snyk Labs](https://labs.snyk.io/resources/maestro-threat-modeling/) (10-feb-2026) es secundario y añade un mapeo de sus propios productos
- Las admisiones de los fabricantes sobre la inyección de prompt como problema abierto están citadas verbatim en [[00 - Superficie de un navegador agéntico]].
