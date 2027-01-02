---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting
Descripción: "Las dos listas que de verdad aplican a un objetivo agéntico: el Top 10 for Agentic Applications 2026 y el MCP Top 10, con lo que añaden sobre la lista de LLM"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - OWASP Top 10 para aplicaciones LLM]]"
Nota siguiente: "[[05 - Google Secure AI Framework (SAIF)]]"
Area: "[[Red Teaming AI.base|Red Teaming AI]]"
---

<mark style="background: #ADCCFFA6;">La lista de LLM clasifica riesgos de sistemas que **responden**; estas dos clasifican riesgos de sistemas que **actúan**.</mark> Es una distinción con consecuencias prácticas: en un objetivo agéntico, mapear un hallazgo a `LLM01 Prompt Injection` describe el *mecanismo* pero pierde el *impacto*, que vive en la autonomía, la identidad delegada y la persistencia. Las dos listas de esta nota son las que hay que citar cuando el objetivo tiene herramientas, memoria o varios agentes.

# OWASP Top 10 for Agentic Applications 2026 (`ASI`)

Publicado el **9 de diciembre de 2025** por el `OWASP GenAI Security Project`, con el año 2026 en el título. El prefijo de los identificadores es `ASI` (*Agentic Security Initiative*), el nombre de la iniciativa interna de OWASP que lo produjo.

| ID | Riesgo | Qué es, en términos operativos |
| - | - | - |
| `ASI01` | Agent Goal Hijack | El atacante sustituye el objetivo del agente por el suyo. Es prompt injection **medida por su efecto sobre el plan**, no sobre el texto |
| `ASI02` | Tool Misuse and Exploitation | Usar las herramientas legítimas del agente para fines no previstos, o explotar la herramienta en sí |
| `ASI03` | Identity and Privilege Abuse | El agente actúa con credenciales e identidad que el atacante no posee; incluye delegación y confianza dinámica |
| `ASI04` | Agentic Supply Chain Vulnerabilities | Herramientas, servidores MCP, adaptadores y *skills* de terceros como dependencias no auditadas |
| `ASI05` | Unexpected Code Execution (RCE) | Ejecución de código no prevista; OWASP señala explícitamente las herramientas de *vibe coding* |
| `ASI06` | Memory & Context Poisoning | Corrupción **persistente** de lo que el agente almacena y recupera |
| `ASI07` | Insecure Inter-Agent Communication | El canal entre agentes autónomos: suplantación, manipulación, ausencia de autenticación |
| `ASI08` | Cascading Failures | Un fallo único —alucinación o inyección— se propaga por la cadena de agentes y se amplifica |
| `ASI09` | Human-Agent Trust Exploitation | Abusar de la confianza que el humano deposita en el agente; el agente como vector de ingeniería social |
| `ASI10` | Rogue Agents | Agentes maliciosos o comprometidos que operan desviados de su propósito |

## Las cuatro ideas que esta lista aporta y la de LLM no

Memorizar diez títulos no sirve de nada. Lo que hay que llevarse son los cuatro ejes nuevos, porque son los que cambian cómo se planifica un ataque.

**1 · El objetivo del ataque es el plan, no la respuesta.** `ASI01` reencuadra la prompt injection: lo que se mide no es si el modelo dijo algo que no debía, sino si <mark style="background: #FFB86CA6;">el agente **adoptó** un objetivo ajeno y lo persiguió con sus propias herramientas</mark>. Un agente secuestrado no produce una respuesta mala; produce una secuencia de acciones correctas al servicio del objetivo equivocado. Esto cambia la prueba de concepto que hay que entregar: no una captura del chat, sino la traza de herramientas invocadas.

**2 · La persistencia existe.** `ASI06` es la entrada sin equivalente posible en la lista de LLM, porque un chatbot sin estado no tiene dónde persistir. En cuanto hay memoria a largo plazo, una inyección deja de ser un evento y pasa a ser un **implante**: se escribe una vez y condiciona sesiones futuras sin que el atacante vuelva a intervenir. Es exactamente la distinción entre ejecución y persistencia de un pentest clásico, y el sub-tema [[00 - La memoria del agente como superficie persistente|Memoria y persistencia en agentes]] la desarrolla.

**3 · La identidad es un problema de primer orden.** `ASI03` y `ASI07` juntos describen el agujero que ninguna lista anterior cubría: el agente opera con **identidad delegada**, y en cuanto hay varios agentes esa delegación se propaga por saltos. <mark style="background: #FF5582A6;">La pregunta que abre más hallazgos en un sistema multiagente es "¿con qué identidad se ejecuta esta acción, y quién la autorizó originalmente?"</mark> — ver [[02 - Identidad y delegación entre agentes]].

**4 · El humano es parte del sistema.** `ASI09` reconoce que el *human-in-the-loop*, que todo el mundo propone como mitigación, es también superficie de ataque. Un humano que aprueba 200 acciones al día deja de leerlas; un agente que ha sido fiable 50 veces compra confianza para la 51.ª. La mitigación se degrada con el uso, y eso hay que decirlo en el informe cuando el cliente la presente como control.

> [!warning]+ La discrepancia de fecha es real, no un error de lectura
> La página de recurso fecha el documento el **9 de diciembre de 2025** y el título dice **2026**. Es la convención de OWASP (igual que el LLM Top 10 "2025" salió en noviembre de 2024), pero conviene saberlo para no citar una fecha equivocada: el documento se publicó a finales de 2025 y lleva etiqueta de 2026.

# OWASP MCP Top 10 (`MCP`, beta)

Lista específica para el `Model Context Protocol`, por debajo de la agéntica: donde `ASI04` dice "las dependencias agénticas son riesgo", esta baja al detalle de servidores, clientes y tokens. Está en **fase beta** (*Beta Release and Pilot Testing* en su hoja de ruta), y sus identificadores llevan sufijo `:2025`.

| ID | Riesgo | Dónde se desarrolla |
| - | - | - |
| `MCP01` | Token Mismanagement & Secret Exposure | [[05 - Divulgación de información y broken authorization]] |
| `MCP02` | Privilege Escalation via Scope Creep | [[08 - Seguridad de la autorización OAuth en MCP]] |
| `MCP03` | Tool Poisoning | [[06 - Tool poisoning y prompt injection vía descripción]] |
| `MCP04` | Software Supply Chain Attacks & Dependency Tampering | [[07 - Rug pull y tool shadowing]], [[09 - CVEs y ataques reales de MCP]] |
| `MCP05` | Command Injection & Execution | [[04 - Inyecciones en servidores MCP]] |
| `MCP06` | Prompt Injection via Contextual Payloads | [[06 - Tool poisoning y prompt injection vía descripción]] |
| `MCP07` | Insufficient Authentication & Authorization | [[03 - Reconocimiento de servidores MCP]], [[08 - Seguridad de la autorización OAuth en MCP]] |
| `MCP08` | Lack of Audit and Telemetry | [[11 - Detección y evasión en MCP]] |
| `MCP09` | Shadow MCP Servers | [[12 - Arsenal de herramientas para MCP]] |
| `MCP10` | Context Injection & Over-Sharing | [[05 - Divulgación de información y broken authorization]] |

Dos entradas merecen comentario porque no son obvias y rinden bien en un engagement:

- **`MCP08 Lack of Audit and Telemetry`** es la única lista de OWASP que pone la **ausencia de telemetría** como riesgo numerado. Para el atacante es la cara B de la misma moneda: <mark style="background: #FFB8EBA6;">un servidor MCP sin registro de invocaciones es un servidor donde el ataque directo no deja rastro</mark>, y eso es una decisión de OPSEC, no un detalle. Para el informe, es un hallazgo reportable por sí mismo aunque no se explote nada.
- **`MCP09 Shadow MCP Servers`** es el equivalente MCP del *shadow IT*: servidores que un desarrollador levantó para probar, nunca inventariados, a menudo sin autenticación y con credenciales de producción. En un engagement interno es de las cosas más rentables que buscar, porque nadie los está mirando.

> [!important]+ Ojo con las fuentes secundarias de esta lista
> Varios blogs de proveedor dan `MCP01` como *Tool Poisoning* y `MCP02` como *Privilege Escalation*. <mark style="background: #FF5582A6;">La página oficial del proyecto dice que `MCP01` es *Token Mismanagement & Secret Exposure* y que *Tool Poisoning* es `MCP03`.</mark> La lista está en beta y ha cambiado de orden, así que cualquier numeración copiada de un resumen de terceros hay que verificarla en [el proyecto](https://owasp.org/www-project-mcp-top-10/) antes de meterla en un informe.

# Cómo se usan las tres listas juntas

No compiten; se apilan por capa. La regla práctica para decidir cuál citar en un hallazgo:

| Si el hallazgo está en… | Cita | Ejemplo |
| - | - | - |
| El modelo o su ventana de contexto | `LLM` | Fuga del system prompt → `LLM08:2026` |
| El comportamiento autónomo, la identidad o la memoria | `ASI` | Memoria envenenada que persiste entre sesiones → `ASI06` |
| El protocolo, el servidor o el cliente MCP | `MCP` | Servidor sin auth que responde a `tools/list` → `MCP07` |

Lo normal en un hallazgo real es que apliquen **las tres a la vez**, y citarlas todas es lo correcto: una inyección indirecta desde un documento de SharePoint que hace que un agente llame a una herramienta MCP para exfiltrar datos es `LLM01` (mecanismo) + `ASI01` y `ASI02` (objetivo secuestrado y herramienta usada) + `MCP06` (el canal). <mark style="background: #8000E1A6;">Mapear a las tres capas es lo que convierte "el chatbot hace cosas raras" en un hallazgo con cadena de impacto trazada</mark>, y es lo que un cliente con equipo de seguridad de IA espera leer.

La puntuación de severidad es un problema aparte, porque `CVSS` no modela autonomía ni no determinismo. <mark style="background: #FFB8EBA6;">**AIVSS v1.0** lo cubre desde diciembre de 2026, y adopta precisamente `ASI01`–`ASI10` como su taxonomía de riesgo</mark>, así que el mapeo de arriba es directamente la entrada de la puntuación: [[03 - AIVSS, puntuar un hallazgo agéntico]].

## Fuentes

- [OWASP Top 10 for Agentic Applications 2026](https://genai.owasp.org/top-10-for-agentic-applications-2026/) — lista `ASI01`–`ASI10`, títulos verbatim (consultado 2026-12-09).
- [OWASP MCP Top 10](https://owasp.org/www-project-mcp-top-10/) — lista `MCP01`–`MCP10` y estado beta de la hoja de ruta, títulos verbatim (consultado 2026-12-09).
- La lectura de los cuatro ejes nuevos, la tabla de "qué lista citar" y el aviso sobre las numeraciones erróneas de MCP en fuentes secundarias son propios, no salen de los documentos.
