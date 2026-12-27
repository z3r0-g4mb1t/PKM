---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Enumeracion
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "Cómo se ordena un engagement contra un sistema de IA: por capas de la pila, no por taxonomía de ataques, y empezando por el inventario de capacidades"
Fecha de actualización: 2026-12-09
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

Y las dos capas de infraestructura que se cuelan por debajo y que casi nadie incluye en el alcance: la **pila de ML** ([[07 - Vulnerabilidades en el stack de ML]]) y los **canales laterales** ([[09 - Canales laterales contra la inferencia]]).

# El orden de trabajo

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

# Lo que diferencia esto de un pentest normal

Tres propiedades que cambian el método y que conviene tener presentes desde el principio:

- **No determinismo.** <mark style="background: #FFB8EBA6;">El mismo payload funciona unas veces y otras no. Una sola ejecución no prueba ni refuta nada</mark>, y eso obliga a repetir y a reportar tasas. Es la diferencia más importante y la que más mal se maneja.
- **El sistema aprende de su entrada.** Un payload puede quedarse en la memoria o en el corpus y seguir actuando después de la prueba. La limpieza es parte del trabajo, no cortesía.
- **La frontera no es técnica.** No hay un parámetro que valide, hay un modelo que interpreta. Las categorías de "sanitizar la entrada" no aplican, y proponerlas en las recomendaciones delata que no se entendió el problema.

# Marcos de referencia

Para estructurar el informe y hablar el idioma del cliente, verificados al 2026:

| Marco | Para qué |
| - | - |
| **OWASP LLM Top 10 (2025)** | La edición vigente. Cuidado con la numeración: la de 2023 circula mucho |
| **OWASP Top 10 for Agentic Applications (2026)** | Lo agéntico, que el LLM Top 10 cubre mal → [[04 - OWASP para agentes y para MCP]] |
| **NIST AI 100-2e2025** | La taxonomía técnica de referencia |
| **MITRE ATLAS** | Tácticas y técnicas, para mapear como se hace con ATT&CK → [[06 - MITRE ATLAS y NIST AI RMF]] |
| **OWASP ML Top 10** | <mark style="background: #FFB8EBA6;">Sigue en **v0.3 borrador / Incubator**: citarlo como borrador</mark> |
| **AIVSS** | Puntuación, con reservas serias → [[03 - AIVSS, puntuar un hallazgo agéntico]] |

> [!tip]+ La síntesis del área
> El árbol de decisión que encadena todo esto —de qué es el objetivo al impacto demostrado— está en [[00 - Playbook de red teaming de IA]], con las cadenas ya documentadas contra productos reales en [[01 - Cadenas canónicas y casos de referencia]].

## Fuentes

- Esta nota es **metodología propia**: el orden por capas, las seis preguntas del inventario de capacidades, el reencuadre de la inyección como primitivo y no como hallazgo, y las tres propiedades diferenciales son resultado del trabajo del área, no de una fuente única.
- Estado de los marcos verificado para este área (ver las notas operativas de `CLAUDE.md`): OWASP LLM Top 10 edición **2025** vigente, **OWASP Top 10 for Agentic Applications 2026** (dic-2025), **NIST AI 100-2e2025**, OWASP ML Top 10 en **v0.3 borrador**.
- Las admisiones de los fabricantes sobre la inyección de prompt como problema abierto están citadas verbatim en [[00 - Superficie de un navegador agéntico]].
