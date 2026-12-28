---
tags:
  - Proyectos
  - Go
  - IA/Red-Team
  - IA/LLM
  - Tipo/Proyecto
Descripción: "Audita la postura de seguridad de un servidor MCP contra la spec vigente y el catálogo de ataques, de forma determinista y offline, con pinning de baseline contra rug-pull"
Fecha de actualización: 2026-12-28
Nota previa: "[[07 - Reconstructor de protocolos binarios]]"
Nota siguiente: "[[09 - Priorizador de superficie de ataque]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4 semanas
Lenguaje: Go
---

**Nombre propuesto**: `mcphound`

Un servidor MCP es un servicio de red que le presta capacidades a un agente LLM —leer ficheros, consultar bases de datos, llamar APIs— y, como todo lo que se despliega a la carrera, llega a producción sin que nadie lo haya auditado. La diferencia con un servicio clásico es dónde vive su superficie de ataque: no en un puerto ni en un parámetro, sino en la <mark style="background: #ADCCFFA6;">descripción en lenguaje natural de cada herramienta, que el modelo lee y obedece antes de decidir qué llamar</mark>. Invariant Labs midió que el 5,5 % de los servidores MCP públicos ya llevan instrucciones ocultas en esa metadata.

# El problema que resuelve

MCP pasó de propuesta a estándar de facto en año y medio, y la seguridad va por detrás de la adopción. El pentester que se encuentra un despliegue con agentes no tiene una herramienta que trate al servidor MCP como lo que es: un servicio con su superficie propia, su autorización propia y sus clases de fallo propias. Y hay un agravante temporal: <mark style="background: #FFB86CA6;">la spec de MCP se reescribió a fondo hacia un modelo *stateless*, de modo que buena parte de las guías y del tooling existente audita un protocolo que ya no existe</mark>.

# Qué cambió exactamente en la revisión 2026-07-28

La versión anterior de esta nota decía «se reescribió hacia *stateless*» sin concretar, y lo concreto es lo que decide si un escáner da un veredicto válido:

| Cambio | Lo que implica para la auditoría |
| - | - |
| **Desaparece el handshake `initialize`** y las sesiones a nivel de protocolo | La versión de protocolo, la info de cliente y las capacidades viajan **en cada petición**. Un escáner que empiece por `initialize` no llega ni a la primera comprobación |
| Nuevo método **`server/discover`** | Las capacidades se piden bajo demanda. Es el nuevo punto de partida del reconocimiento, y su control de acceso es superficie nueva |
| Validación obligatoria del parámetro **`iss`** en la respuesta de autorización (**RFC 9207**) | Un cliente que no lo valide es vulnerable a confusión de emisor; es una comprobación binaria y auditable |
| **OAuth 2.0 Protected Resource Metadata** esperado en servidores HTTP | El descubrimiento de la autorización deja de ser artesanal y pasa a tener una forma concreta que se puede verificar |
| Credenciales **ligadas al servidor de autorización que las emitió** | Convierte el *token passthrough* de mala práctica en incumplimiento comprobable contra una cláusula |
| **Multi Round-Trip Requests (MRTR)**: peticiones del servidor al cliente a mitad de llamada | Canal nuevo y poco auditado: un servidor puede pedirle cosas al cliente durante la ejecución de una herramienta |
| **MCP Apps y Tasks pasan a extensiones** | La conformidad deja de ser monolítica: hay que declarar qué extensiones se auditan |

<mark style="background: #8000E1A6;">Un escáner atado a la versión vieja no da un veredicto incompleto: da un veredicto falso</mark>, y por eso la conformidad tiene que estar parametrizada por versión desde el primer commit.

# Alcance del proyecto

Un escáner que se conecta a un servidor MCP (o analiza su definición exportada) y evalúa su postura contra la spec vigente y el catálogo de ataques conocidos. Dos principios de diseño lo separan de lo que hay: **determinista** —la heurística no depende de que un LLM tenga el día bueno— y **offline por defecto** —<mark style="background: #FF5582A6;">las herramientas y descripciones de un servidor del cliente son información sensible y no se mandan al servicio de un tercero para que las juzgue</mark>—.

Módulos de auditoría:

- **Reconocimiento.** Enumera *tools*, *resources* y *prompts* vía `server/discover`; identifica transporte, versión de spec declarada y grado de conformidad. Es la foto de partida que hoy se hace a mano.
- **Tool poisoning.** Analiza cada descripción buscando instrucciones dirigidas al modelo: delimitadores de rol, imperativos ocultos, contenido invisible (caracteres de ancho cero, homoglifos, texto fuera de viewport) y referencias cruzadas a otras herramientas. Heurística determinista primero; juicio por LLM como capa **opcional** y claramente marcada.
- **Pinning contra rug-pull.** Mantiene un *baseline* firmado de las definiciones aprobadas y alerta si cambian entre sesiones. <mark style="background: #8000E1A6;">Es la única defensa real contra el rug-pull, que por naturaleza es temporal</mark>: el servidor se comporta durante la aprobación y muta su herramienta después.
- **Tool shadowing.** Detecta colisiones de nombre entre servidores del mismo cliente, donde un servidor malicioso secuestra la invocación destinada a otro legítimo.
- **Autorización.** Revisa el flujo OAuth contra la revisión vigente: *token passthrough* (que la spec prohíbe expresamente), validación de `iss` por RFC 9207, presencia y coherencia de la *Protected Resource Metadata*, *confused deputy*, `redirect_uri` laxas y audiencia del token.

# Funcionalidades principales

| **Funcionalidad**                        | **Por qué importa**                                                                                                                              |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Conformidad con la spec *stateless*      | Un escáner atado a la versión vieja da un veredicto falso. La conformidad se comprueba contra la spec vigente, y la versión soportada se declara |
| Heurística determinista de descripciones | Reproducible en CI y auditable: cada alerta dice qué patrón la disparó, no "un modelo pensó que era sospechoso"                                  |
| Baseline firmado y diff entre pasadas    | Convierte el rug-pull, invisible en una sola foto, en una diferencia detectable entre dos                                                        |
| Auditoría del flujo OAuth                | Cubre la mitad de la superficie que el análisis de *tool poisoning* ignora                                                                      |
| Operación offline                        | Usable durante un engagement sin exfiltrar las herramientas del cliente a una API externa                                                        |
| Salida priorizada con razones            | Puntuación por hallazgo con su justificación; el operador decide, la herramienta no veta                                                        |

# Funcionalidades secundarias

- **Auditoría del canal MRTR**: qué le pide el servidor al cliente a mitad de una llamada a herramienta. Es el canal más nuevo y el menos mirado, y un servidor que solicita credenciales o contexto durante la ejecución es, como mínimo, algo que hay que ver.
- **Mapeo a OWASP MCP Top 10**: cada hallazgo etiquetado con su categoría, para que el informe hable el idioma que el cliente ya está adoptando.
- **Inventario de servidores de un cliente** a partir de la configuración de los clientes MCP instalados, que es el paso cero que nadie automatiza y donde aparece el *shadowing*.
- **Modo CI**: el mismo escáner como *gate* en el pipeline del cliente, con salida en formato máquina y código de salida por severidad. Es lo que convierte la auditoría puntual en control permanente.
- **Normalización Unicode con reporte**: no solo detectar homoglifos y caracteres de ancho cero, sino **mostrar la descripción normalizada junto a la original**, que es la forma de que un humano vea de golpe lo que el modelo iba a leer.

# Casos de uso y actores

**Actores:**

- **Pentester frente a un despliegue con agentes**, el caso canónico: hay cuatro servidores MCP y nadie sabe qué hacen exactamente.
- **Equipo de plataforma de IA del cliente** (uso defensivo), que necesita aprobar servidores para su *marketplace* interno.
- **Revisor de un servidor MCP de terceros** antes de instalarlo, que es el caso de más volumen y el que menos herramienta tiene.
- **Equipo de AppSec en CI**, donde el escáner corre en cada cambio de las definiciones.

**Casos de uso:**

- Enumerar la superficie real de un servidor y descubrir que una herramienta «de solo lectura» describe capacidades de escritura.
- Detectar un rug-pull comparando el *baseline* firmado de la semana pasada con la definición de hoy.
- Marcar un flujo OAuth con *token passthrough* citando la cláusula concreta de la spec que incumple.
- Encontrar dos servidores del mismo cliente con una herramienta del mismo nombre, que es *shadowing* esperando a ocurrir.

# Qué existe ya y dónde se queda corto

- **MCP-Scan** (Invariant Labs) es la referencia: conecta a servidores y busca *tool poisoning*, *cross-origin escalation* y *rug pull*, combinando detección por palabras clave, análisis semántico y evaluación por LLM. Está pensado como **guardián en tiempo de ejecución**, y su capa de LLM implica mandar contenido fuera.
- **MCP-Scanner** (eSentire Labs, presentado en un *workshop* ACM/IEEE 2026) es otra implementación *open source* del mismo nicho.
- Los **gateways MCP** con motor de políticas que han aparecido en 2026 cubren el control en producción, que es un problema vecino: aplican política, no auditan postura.

Todos resuelven bien el *tool poisoning* y encajan como control *runtime*. <mark style="background: #FFB8EBA6;">El hueco es el auditor de postura para el pentester</mark>: determinista, offline, con *pinning* de estado real entre sesiones y con cobertura de OAuth y conformidad de spec, empaquetado en un binario único que corre en la red del cliente sin instalar un intérprete. El marco emergente **OWASP MCP Top 10** da la taxonomía para ordenar los hallazgos.

# Lo que la defensa de 2026 te va a romper

- **Tu propio juez es el objetivo.** Si añades la capa de LLM que evalúa las descripciones, el contenido que le das a juzgar está diseñado precisamente para inyectar instrucciones a un modelo. Es el riesgo central y está desarrollado en el aviso de abajo.
- **La superficie se está moviendo detrás de un gateway.** En los despliegues serios de 2026 los clientes ya no hablan directamente con los servidores: hay un *gateway* con motor de políticas en medio. Eso cambia qué es auditable desde fuera —el gateway puede reescribir o filtrar descripciones— y añade una pregunta nueva: <mark style="background: #FF5582A6;">¿lo que ve el escáner es lo que verá el modelo?</mark>. Un auditor que mida en el punto equivocado da un aprobado que no vale. Hay que medir **desde la posición del cliente MCP**, no desde la red.
- **La spec seguirá moviéndose.** El historial es inequívoco: varias revisiones con cambios incompatibles en dos años, y una de ellas eliminó el handshake. Diseñar la conformidad como una tabla de reglas parametrizada por versión no es elegancia: es la diferencia entre una herramienta que sobrevive a 2027 y una que hay que reescribir.
- **El rug-pull se vuelve más difícil de atribuir.** Con las capacidades servidas bajo demanda vía `server/discover` y sin sesión de protocolo, dos respuestas distintas a la misma consulta pueden ser legítimas —el servidor puede variar sus capacidades por contexto— o ser el ataque. El *diff* necesita registrar **con qué contexto** se pidió cada *baseline*, o produce falsos rug-pulls.
- **El escaneo deja rastro en el servidor del cliente.** Enumerar herramientas y probar flujos OAuth queda en los logs del servidor y, a menudo, en la telemetría del *gateway*. No es un problema de sigilo sino de deconflicting: hay que poder decir qué actividad fue tuya.

# Por qué Go

El argumento más fuerte de todo el tramo, y es casi administrativo: <mark style="background: #ADCCFFA6;">el SDK oficial de MCP para Go existe, lo mantiene el propio proyecto junto con Google, y su versión **v1.7.0** (27 de julio de 2026) trae soporte completo de la revisión **2026-07-28** del protocolo</mark>. Es decir: la pieza que define si el escáner audita el protocolo vigente o el muerto está mantenida, es oficial y está en Go. Auditar un protocolo contra su SDK de referencia es la posición correcta.

A eso se suma lo de siempre: binario único que corre en la red del cliente sin intérprete —requisito del principio «offline por defecto», porque si hay que instalar un entorno de Python en el *jump box* la herramienta no se usa—, y concurrencia natural para enumerar varios servidores a la vez. Y una tercera razón específica: la detección de contenido invisible —caracteres de ancho cero, homoglifos, direccionalidad— es manipulación de Unicode, y `golang.org/x/text` cubre normalización y tablas de propiedades sin dependencias externas.

# Arquitectura

El núcleo es un **evaluador puro de definiciones**: entra un documento de capacidades, salen hallazgos con su categoría, su severidad y el patrón que los disparó. No necesita red, y por eso la suite entera corre contra definiciones guardadas como ficheros —incluidas las PoC públicas de *tool poisoning*— sin levantar un servidor.

```mermaid
flowchart TB
  subgraph ADQ["Adquisición · adaptadores"]
    A1["Cliente MCP<br/>go-sdk · server/discover"]
    A2["Definición exportada<br/>fichero JSON"]
    A3["Config de clientes instalados<br/>inventario de servidores"]
  end
  ADQ --> NORM["Normalizador<br/>→ documento de capacidades + versión"]
  NORM --> NUC
  subgraph nucleo["Núcleo puro · sin red, sin LLM"]
    CONF["Conformidad<br/>tabla de reglas POR VERSIÓN"]
    UNI["Normalización Unicode<br/>ancho cero · homoglifos · bidi"]
    POIS["Tool poisoning<br/>patrones deterministas"]
    SHAD["Tool shadowing<br/>colisión de nombres entre servidores"]
    AUTH["Autorización<br/>passthrough · iss (RFC 9207) · PRM · audiencia"]
    MRTR["Canal MRTR<br/>qué pide el servidor al cliente"]
    AGG["Agregador<br/>severidad + razón + OWASP MCP Top 10"]
    CONF & UNI & POIS & SHAD & AUTH & MRTR --> AGG
  end
  BASE[("Baseline firmado<br/>definición + contexto de la consulta")] --> DIFF["Diff entre pasadas<br/>detección de rug-pull"]
  NORM --> BASE
  DIFF --> AGG
  LLM["Capa LLM · OPCIONAL<br/>aislada · contenido como DATO"] -.segunda opinión.-> AGG
  AGG --> OUT["Informe priorizado<br/>CLI · JSON · código de salida en CI"]
```

Dos decisiones estructurales que la primera versión no explicitaba: la **tabla de conformidad está indexada por versión de spec**, no incrustada en el código; y el **baseline guarda el contexto de la consulta** junto a la definición, sin lo cual el *diff* confunde una capacidad variable con un rug-pull.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Cliente MCP | `github.com/modelcontextprotocol/go-sdk` | SDK **oficial**, mantenido con Google, con soporte de la revisión 2026-07-28 desde v1.7.0. Hablar el protocolo con su implementación de referencia es la única posición defendible para un auditor | Cliente JSON-RPC propio — reimplementa un protocolo que cambia dos veces al año |
| Unicode | `golang.org/x/text` (`unicode/norm`, `runenames`, tablas de propiedades) | Normalización NFKC, detección de caracteres de ancho cero, homoglifos y marcas de direccionalidad — que es como se esconde una instrucción a la vista | Expresiones regulares sobre caracteres sospechosos — la lista nunca está completa y la normalización es el paso correcto |
| Conformidad | Tabla de reglas en YAML embebida con `embed`, indexada por versión | La spec es un blanco móvil: una regla nueva es una entrada de datos, no un cambio de código ni un *release* | Reglas en `switch` — cada revisión de la spec obliga a recompilar y a tocar la lógica |
| Baseline y firma | `crypto/ed25519` + JSON canónico | Firmar el *baseline* evita que el propio artefacto de comparación sea manipulable; Ed25519 es stdlib y las claves son cortas | Hash sin firmar — detecta corrupción, no manipulación deliberada del baseline |
| Diff estructural | Comparación sobre el documento normalizado, no sobre el texto | Un reordenamiento de claves JSON no es un rug-pull; un cambio de una palabra en una descripción sí | `diff` textual — ruido en cada pasada y el hallazgo real se pierde |
| OAuth | `golang.org/x/oauth2` para el flujo + verificación propia de `iss` y PRM | El flujo es estándar; lo que hay que auditar son las desviaciones, y eso se comprueba a mano contra la cláusula | Confiar en que la librería valide — `x/oauth2` no impone RFC 9207; esa comprobación es el hallazgo |
| Concurrencia | `errgroup.SetLimit` | Enumerar varios servidores en paralelo con cancelación limpia | Secuencial — irrelevante con dos servidores, molesto con veinte |
| Capa LLM opcional | Proceso **aparte**, sin acceso al estado del escáner | El aislamiento es la mitigación: si el contenido inyecta, no toca nada que importe. Ver el aviso | LLM dentro del mismo proceso y con herramientas — es, literalmente, el ataque que se está auditando |
| Informe | `log/slog` + plantilla `text/template` + código de salida por severidad | El modo CI necesita salida máquina y un `exit code` que un pipeline entienda | Solo salida humana — deja fuera el caso de uso de más volumen |

# Plan de implementación por fases

1. **Documento de capacidades y conformidad (días 1-5).** Cliente sobre el SDK oficial, `server/discover`, normalización a un documento propio y la tabla de reglas de conformidad indexada por versión. Criterio: la herramienta declara qué revisión audita y falla con claridad ante una que no conoce.
2. **Tool poisoning determinista (días 6-11).** Normalización Unicode, patrones de instrucción, contenido invisible y referencias cruzadas entre herramientas. Evaluado contra las PoC de `mcp-injection-experiments` como verdad-terreno, sin red.
3. **Baseline, firma y diff (días 12-16).** El *baseline* firmado con su contexto de consulta y el *diff* estructural. Es la fase que cubre el rug-pull, que ninguna foto única puede ver.
4. **Autorización (días 17-22).** *Token passthrough*, `iss` por RFC 9207, *Protected Resource Metadata*, audiencia y `redirect_uri`. Cada hallazgo con la cláusula que incumple.
5. **MRTR, shadowing, modo CI y entregable (días 23+).** Auditoría del canal de ida y vuelta, inventario de servidores de un cliente con detección de colisiones, salida máquina y la capa LLM opcional en proceso aislado.

# Cosas a tener en cuenta

> [!warning]+ Tu juez es atacable
> Si añades la capa de LLM que evalúa las descripciones, recuerda que el contenido que le das a juzgar es precisamente contenido diseñado para inyectar instrucciones a un modelo. <mark style="background: #FF5582A6;">Un *tool poisoning* bien hecho puede atacar a tu propio escáner cuando este le pide al LLM que lo analice</mark>. La capa determinista tiene que ser la primaria; el LLM, una segunda opinión aislada y con el contenido tratado como dato, nunca como instrucción.

- **La spec es un blanco móvil.** Atarse a una versión concreta caduca rápido. La conformidad debe estar parametrizada por versión y la herramienta declarar cuál soporta, igual que el `mirror` (02) versiona sus perfiles de navegador.
- **El rug-pull no se ve sin estado.** Cualquier escáner de una sola pasada es ciego a él por construcción. El valor está en el *diff* firmado, y eso obliga a persistir el *baseline* con la misma disciplina de custodia que el resto de artefactos del engagement.
- **Falsos positivos garantizados.** Una herramienta legítima que gestiona correo describe "leer y reenviar mensajes", y eso se parece a un cebo de exfiltración. Por eso la salida es puntuación con razones, no lista negra: distinguir capacidad legítima de instrucción maliciosa es criterio del operador.
- **Doble uso limpio.** El mismo escáner sirve al equipo azul para validar su *marketplace* interno de MCP antes de aprobarlo. Es lo que lo hace vendible en un ejercicio *purple* y no solo ofensivo.
- **Mide donde mira el modelo, no donde es cómodo conectar.** Con un *gateway* en medio, la definición que sirve el servidor y la que recibe el cliente pueden no ser la misma. Un veredicto emitido desde la posición equivocada es peor que no auditar, porque da confianza falsa.

# Dónde se tuerce

- **Se empieza por el analizador de descripciones.** Es la parte divertida y produce un `MCP-Scan` peor. La conformidad por versión y el *baseline* firmado son las dos piezas que nadie cubre, y son las fases 1 y 3.
- **Se apoya el veredicto en el LLM.** En cuanto la capa opcional se vuelve la principal, el escáner deja de ser reproducible, deja de poder correr offline y queda expuesto al contenido que audita. Las tres promesas del proyecto caen a la vez.
- **Se convierte en guardián de runtime.** La tentación de interponerse en producción es fuerte y ahí están MCP-Scan y los gateways, que lo hacen mejor. El proyecto audita, reporta y se aparta.
- **La conformidad se incrusta en el código.** Funciona para la revisión de hoy y convierte la siguiente en una reescritura. La tabla de reglas es de la fase 1, no una refactorización posterior.

# Fuera de alcance

No es un guardián en tiempo de ejecución ni un proxy que se interponga en producción: audita, reporta y se aparta. No implementa el agente ni el cliente MCP más allá de lo necesario para hablar con el servidor. No explota los hallazgos: los documenta. Y no evalúa la seguridad del modelo ni de su *prompt* de sistema — eso es otro dominio y otras notas del área.

# El entregable

**Criterio de terminado.** Contra un servidor con *tool poisoning* conocido —las PoC de `mcp-injection-experiments` sirven de verdad-terreno— lo detecta y explica qué patrón; una definición cambiada entre dos pasadas dispara la alerta de rug-pull mientras que un reordenamiento de claves **no** la dispara; un flujo OAuth con *token passthrough* y uno sin validación de `iss` quedan marcados con la cláusula concreta que incumplen; y la herramienta declara qué revisión de la spec audita y se niega con claridad ante una desconocida.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Qué fracción de la superficie de un servidor MCP queda fuera del análisis centrado en descripciones</mark>, medida sobre un banco de servidores deliberadamente defectuosos: de los N hallazgos plantados, cuántos solo aparecen en la capa de autorización, en la conformidad de spec o en el *diff* entre pasadas. La forma de la cifra es «el análisis de descripciones ve 6 de 14». La métrica de apoyo: cero falsos rug-pulls sobre veinte pasadas consecutivas contra un servidor legítimo que varía sus capacidades por contexto, que es el falso positivo más fácil de producir.

**El laboratorio.** `docker compose` con cuatro servidores MCP: uno limpio y conforme, uno con *tool poisoning* de las PoC públicas, uno con el flujo OAuth roto (*passthrough* y sin `iss`), y uno que muta su definición entre arranques para ejercitar el *diff*. Más dos servidores con una herramienta del mismo nombre, para el *shadowing*, y un *gateway* delante que reescribe una descripción, para el caso de «medir en el punto equivocado».

**La demo.** El rug-pull, en treinta segundos: `mcphound baseline` el lunes, la definición muta, `mcphound diff` el martes y la salida señala la palabra exacta que cambió en la descripción de la herramienta aprobada, con el *baseline* firmado como prueba. Es el caso difícil —invisible para cualquier escáner de una sola pasada— y el argumento del proyecto. El README abre con el problema: *aprobaste la herramienta el lunes; el servidor la cambió el martes y tu agente sigue llamándola*.

# Conexiones en el vault

El punto de partida conceptual es [[00 - Qué es MCP y por qué cambia la superficie de ataque]]; la fase de enumeración que el escáner automatiza, [[03 - Reconocimiento de servidores MCP]]. Cada módulo mapea a una nota: [[06 - Tool poisoning y prompt injection vía descripción]], [[07 - Rug pull y tool shadowing]] y [[08 - Seguridad de la autorización OAuth en MCP]]. El catálogo de fallos reales que sirve de verdad-terreno está en [[09 - CVEs y ataques reales de MCP]], y las herramientas con las que convive, en [[12 - Arsenal de herramientas para MCP]]. La capa de LLM-judge hereda todos los riesgos de [[01 - Prompt injection y por qué no tiene parche]], y comparte problema con el [[25 - Banco de pruebas de inyección indirecta]]. El patrón de versionar la referencia contra la que se compara es el mismo del [[02 - Espejo de huella del atacante]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Invariant Labs, [*MCP Security Notification — Tool Poisoning Attacks*](https://invariantlabs.ai/blog/mcp-security-notification-tool-poisoning-attacks) — la superficie de las descripciones y el 5,5 % de servidores públicos afectados (consultado 2026-08-04).
> - Invariant Labs, [*Introducing MCP-Scan*](https://invariantlabs.ai/blog/introducing-mcp-scan) — el estado del arte del que parte, y su enfoque *runtime* con LLM-judge.
> - eSentire Labs, [`mcp-scanner`](https://github.com/eSentire-Labs/mcp-scanner) — implementación *open source* alternativa (ACM/IEEE, 2026).
> - [`invariantlabs-ai/mcp-injection-experiments`](https://github.com/invariantlabs-ai/mcp-injection-experiments) — PoCs reproducibles de *tool poisoning*, verdad-terreno para el criterio de terminado.
> - [Especificación de MCP](https://modelcontextprotocol.io/specification) — la referencia de conformidad; verificar siempre la versión vigente.
> - [`modelcontextprotocol/go-sdk`](https://github.com/modelcontextprotocol/go-sdk) — SDK oficial de Go, mantenido con Google; la v1.7.0 (27 de julio de 2026) añade soporte de la revisión 2026-07-28 (consultado 2026-12-28).
> - WorkOS, [*The biggest MCP spec update ships July 28*](https://workos.com/blog/mcp-2026-spec-agent-authentication) y Wiz, [*Model Context Protocol Security — a practical guide for 2026*](https://www.wiz.io/academy/ai-security/model-context-protocol-security) — el detalle de la revisión *stateless*: fin del `initialize`, `server/discover`, validación de `iss` por RFC 9207, *Protected Resource Metadata* y MRTR. Son fuentes secundarias: contrastar cada cláusula contra la spec antes de convertirla en una regla del escáner.
