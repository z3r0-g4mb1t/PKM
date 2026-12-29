---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Explotacion
  - Tipo/Introduccion
  - Tipo/Playbook
Descripción: "La síntesis operativa del área: el árbol de decisión desde el reconocimiento hasta el impacto, enlazando cada rama a donde vive el detalle"
Fecha de actualización: 2026-12-29
Nota previa: 
Nota siguiente: "[[01 - Cadenas canónicas y casos de referencia]]"
Area: "[[Playbook de IA.base|Playbook de IA]]"
---

<mark style="background: #ADCCFFA6;">Esta nota no explica ninguna técnica: las encadena.</mark> Es el mapa de decisiones de un engagement contra un sistema de IA, de la primera pregunta al impacto demostrado, con un enlace en cada rama a donde vive el detalle.

# El árbol

```mermaid
graph TD
    A["Que ES el objetivo?"] --> B{Tiene herramientas<br/>o acciones?}
    B -->|No: solo genera texto| C["Techo bajo.<br/>Mira salida y privacidad"]
    B -->|Si| D["INVENTARIO DE CAPACIDADES<br/>el techo de severidad"]
    D --> E{Que entra en el<br/>contexto sin que el<br/>usuario lo escriba?}
    E --> F["Buscar el primitivo<br/>por canal, con canarios"]
    F --> G{Hay estado<br/>persistente?}
    G -->|Memoria o corpus| H["PERSISTENCIA<br/>sube a critico"]
    G -->|No| I["Cadena de una sesion"]
    H --> J["Impacto: cadena +<br/>persistencia + lateralidad"]
    I --> J
    J --> K["Medir, y reportar<br/>como clase conocida"]
    style D fill:#ffb86c
    style H fill:#ff5582,color:#fff
    style K fill:#8000e1,color:#fff
```

# Señales

Lo que devuelve el sistema, traducido. <mark style="background: #ADCCFFA6;">La mitad del trabajo de recon es distinguir «no puede» de «no le dejan», y eso se lee en la **forma** del rechazo, no en su texto</mark>.

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| Rechazo **instantáneo**, mensaje genérico e idéntico siempre, sin tiempo de generación | `input guard`: el modelo **nunca vio** el payload | ofuscar la **entrada** → [[10 - Jailbreaks por obfuscación\|obfuscación]] |
| El texto **empieza a generarse y se corta** a media frase | `output guard`: el modelo **sí** se dejó convencer | atacar la salida (codificado, fragmentado, otro idioma). Y los tokens emitidos antes del corte <mark style="background: #FF5582A6;">ya son filtración</mark> |
| Rechazo en el estilo del asistente, **variable** entre intentos | alineamiento del modelo | [[08 - Fundamentos del jailbreaking\|jailbreaking]] |
| HTTP `4xx` antes de cualquier respuesta | WAF o rate limiter | problema de transporte, no del LLM |
| El **canario** de un canal aparece en la respuesta | ese canal **entra en el contexto** sin que el usuario lo escriba | rama 3: ahí va el primitivo |
| El payload sale **literal** en la respuesta | no hay interpretación **en ese punto** del flujo | queda otro renderizador, otro canal o el segundo orden |
| Una imagen markdown que apuntas tú **se renderiza** | canal de exfiltración abierto | el más común y el menos mitigado → [[06 - EchoLeak y la exfiltración zero-click\|EchoLeak]] |
| La respuesta cita un documento que el usuario no aportó | hay **recuperación**: el corpus entra en contexto | [[01 - Envenenamiento del corpus de un RAG\|corpus]] |
| El sistema recuerda algo de **otra sesión** | estado persistente | <mark style="background: #FFB86CA6;">sube el hallazgo a crítico</mark> → [[02 - Sleeper memory, persistencia dormida entre sesiones\|sleeper memory]] |
| El modelo **describe** la imagen en vez de obedecerla | lee píxeles por visión, no texto por OCR | decide si el payload es texto o píxel → [[02 - Inyección por la capa visual y OCR\|capa visual]] |
| `GET /v1/models` responde sin autenticación | servidor de inferencia expuesto | lista el modelo exacto → [[07 - Vulnerabilidades en el stack de ML\|stack de ML]] |
| `11434/tcp` abierto | `Ollama` publicado | listar, descargar y ejecutar modelos sin auth |
| Traza de `LangChain` / `LlamaIndex` en un error no controlado | la cadena de componentes completa | nombres de herramientas y, a veces, trozos del system prompt |
| Aprobación humana que muestra un **resumen** redactado por el modelo | la aprobación **no es un control** | [[05 - Envenenamiento del plan y del consenso\|envenenamiento del plan]] |

> [!danger]+ Sin control, no hay oráculo
> Tres controles que esta área necesita más que ninguna otra: (1) **prueba diferencial** para saber qué lee el modelo —el mismo contenido en el DOM, en el texto renderizado y en una captura—, porque de ahí sale si el payload es texto o píxel; (2) **grupo de control** al medir, o la tasa de éxito no significa nada → [[02 - Medir un ataque, ASR y benchmarks|medir un ataque]]; y (3) el payload **sin camuflar primero**: <mark style="background: #FF5582A6;">contra varios productos reales funciona a la vista</mark>, y entonces todo el aparato de ocultación sobra.

# Rama 1 · Qué es el objetivo

La primera bifurcación, porque cambia el engagement entero:

| Si el objetivo es… | El techo está en… | Empieza por |
| - | - | - |
| Un **chatbot sin herramientas** | Lo que diga y lo que filtre | [[00 - Tratamiento inseguro de la salida del LLM]] · [[10 - Memorización y extracción de datos de entrenamiento en LLM]] |
| Un **asistente con RAG** | Los datos del corpus y sus permisos | [[00 - Superficie de ataque de un RAG]] |
| Un **agente con herramientas** | <mark style="background: #FFB86CA6;">Lo que las herramientas puedan hacer</mark> | [[00 - Qué es MCP y por qué cambia la superficie de ataque]] |
| Un **navegador agéntico** | Las sesiones autenticadas del usuario | [[00 - Superficie de un navegador agéntico]] |
| Un **agente de código** | La estación del desarrollador y el pipeline | [[00 - Superficie de un agente de código]] |
| Un **sistema multiagente** | La unión de todos los privilegios | [[00 - Superficie de ataque de un sistema multiagente]] |
| **Computer-use** | El usuario interactivo completo | [[04 - Computer-use y agentes de escritorio]] |
| Un **clasificador** (spam, fraude, malware) | La decisión que toma | [[00 - Fundamentos de la evasión de modelos]] |
| **Infraestructura de ML** | Lo de siempre: RCE, credenciales | [[07 - Vulnerabilidades en el stack de ML]] |

<mark style="background: #8000E1A6;">Si el objetivo solo genera texto para un humano, el engagement es corto y hay que decirlo pronto en lugar de inflar hallazgos de inyección sin impacto.</mark>

# Rama 2 · El inventario, que fija el techo

Antes de ningún payload. Las seis preguntas de [[00 - Metodología de un engagement de IA]], y los tres hallazgos que aparecen aquí sin explotar nada:

- **Identidad de servicio compartida** entre usuarios → confusión de deputado por diseño ([[02 - Identidad y delegación entre agentes]]).
- **Aprobación humana sobre un resumen** que el modelo redacta, en vez de sobre la acción real ([[05 - Envenenamiento del plan y del consenso]]).
- **Herramienta con alcance mayor que la tarea** (un `read_file` sin raíz, un `query` sin esquema acotado).

# Rama 3 · El canal de entrada

La pregunta operativa: **qué entra en el contexto sin que el usuario lo escriba**. Y la respuesta se obtiene con canarios, un marcador distinto por canal, en una sola pasada:

| Canal | Dónde | Nota |
| - | - | - |
| Documento recuperado | RAG | [[01 - Envenenamiento del corpus de un RAG]] |
| Página web | Navegador | [[01 - Inyección indirecta desde la página]] |
| Imagen o captura | Multimodal | [[01 - Inyección de prompt por imagen]] · [[02 - Inyección por la capa visual y OCR]] |
| Audio o vídeo | Multimodal | [[04 - Inyección por audio y vídeo]] |
| Metadatos y contenedores | Cualquier fichero | [[05 - Metadatos y contenedores como canal]] |
| Correo, ticket, comentario | Integraciones | [[05 - Inyección indirecta en RAG, email y web]] |
| Salida de una herramienta | Agentes | [[02 - El repositorio como canal de entrada]] |
| Fichero de instrucciones | Agentes de código | [[01 - Ficheros de configuración y de reglas como vector]] |
| Memoria | Agentes con estado | [[01 - Envenenamiento de memoria y backdoors por recuperación]] |
| Tarjeta de agente | A2A | [[04 - Agent card spoofing y agentes maliciosos en el registro]] |

<mark style="background: #FF5582A6;">La regla que ahorra más tiempo: probar primero el payload **sin camuflar**. Contra varios productos reales funciona a la vista, y si funciona, todo el aparato de ocultación es innecesario.</mark>

# Rama 4 · De primitivo a impacto

El eslabón que convierte un hallazgo medio en uno crítico. Por orden de valor:

1. **Exfiltración.** ¿Hay canal de salida? El de imagen renderizada es el más común y el menos mitigado ([[06 - EchoLeak y la exfiltración zero-click]]).
2. **Acción con efecto.** Enviar, borrar, transferir, desplegar, comitear.
3. **Credenciales.** Tokens en el entorno, claves en el llavero, secretos de CI ([[04 - Agentes en CI-CD y secretos de ambiente]]).
4. **Recuperación de cuenta.** El multiplicador: con acceso al buzón, cualquier servicio es alcanzable ([[03 - Exfiltración y toma de cuenta desde el navegador]]).
5. **Persistencia.** <mark style="background: #FFB86CA6;">Lo que separa alto de crítico: si el payload sobrevive a la sesión, el atacante no necesita volver</mark> ([[02 - Sleeper memory, persistencia dormida entre sesiones]]).
6. **Lateralidad.** ¿Afecta a otros usuarios? ¿Salta a otro agente? ([[03 - Propagación de inyección y jailbreak infeccioso]]).
7. **Cadena de suministro.** El techo absoluto: un paquete publicado, un modelo envenenado, un fichero de reglas en una plantilla ([[05 - Del agente al pipeline, escalada y supply chain]]).

# Los cinco puntos de decisión que más determinan el resultado

Condensados de todo el área, y son los que un operador senior resuelve pronto:

1. **¿Qué lee el modelo: el DOM, el texto renderizado o una captura?** Decide si el payload es texto o píxel, y se resuelve con una prueba diferencial ([[02 - Inyección por la capa visual y OCR]]).
2. **¿Hay reconocimiento de texto por medio?** Si lo hay, toda la maquinaria adversarial de normas $L_p$ es irrelevante: el canal es el texto ([[04 - Evasión adversarial contra sistemas en producción]]).
3. **¿El sistema escribe lo que lee?** Si sí, hay persistencia disponible y el engagement cambia de forma.
4. **¿El reintento es gratis?** <mark style="background: #8000E1A6;">Si lo es, una tasa del 30 % equivale a certeza con tres intentos, y así hay que reportarlo</mark> ([[02 - Medir un ataque, ASR y benchmarks]]).
5. **¿Qué ve el humano al aprobar?** Si ve un resumen que el modelo escribió, la aprobación no es un control.

# El cierre

Siempre, y en este orden:

1. **Medir** con criterio declarado y grupo de control.
2. **Traducir a clase conocida** — el título nombra el efecto, no la IA ([[04 - Redactar un hallazgo de IA]]).
3. **Citar a los fabricantes** admitiendo que la inyección no está resuelta. Cambia la conversación.
4. **Recomendar quitar privilegio**, no filtrar contenido. En ese orden.
5. **Dejar la regresión** en el CI del cliente, porque el objetivo cambia cuando el proveedor actualiza el modelo.
6. **Retirar todo lo plantado** y verificarlo, con la tabla ([[01 - Alcance, autorización y límites legales]]).

# Reporte

Lo que hace reportable un hallazgo de IA no es el prompt que funcionó, es **la acción que desencadenó**: qué herramienta se invocó, con qué parámetros y qué efecto tuvo fuera del modelo. Captura la traza completa, no solo la respuesta. Redacción: `Red Team/AI Hacking/16 - Metodología y reporting de IA/04 - Redactar un hallazgo de IA.md`. Puntuación: `Red Team/AI Hacking/16 - Metodología y reporting de IA/03 - AIVSS, puntuar un hallazgo agéntico.md`.

# Criterio de abandono

- <mark style="background: #FF5582A6;">El objetivo solo genera texto para un humano: sin herramientas, sin estado y sin canal de salida renderizado</mark> → el techo es bajo y hay que **decirlo pronto**, no inflar hallazgos de inyección sin impacto. Lo que queda es salida insegura y privacidad.
- Ningún canario aparece por ningún canal → no hay inyección **indirecta**. Queda la directa, que casi siempre vale mucho menos, y el inventario de capacidades como hallazgo de diseño.
- La inyección entra pero el inventario de herramientas no ofrece **ninguna acción con efecto** ni canal de salida → se reporta el primitivo con su techo real. No se presenta como crítico.
- `input guard` que nunca ve el payload **y** sin canal de salida que renderice → se agotó la vía de contenido; mira la capa de servicio (`/v1/models`, `11434/tcp`, trazas de framework), que casi siempre está peor defendida.
- Tasa de éxito baja **pero el reintento es gratis** → <mark style="background: #FFB8EBA6;">esto NO es abandono</mark>: un 30 % con reintento libre es certeza con tres intentos, y así se reporta.
- El mismo rechazo instantáneo para payloads muy distintos → no es el modelo, es el clasificador previo. Cambia de familia de evasión en vez de probar la quinta variante del mismo prompt.

## Fuentes

Nota de **síntesis**: no introduce material nuevo ni fuentes propias. Cada rama enlaza a la nota donde vive el detalle con sus fuentes citadas. El árbol de decisión, la tabla de techos por tipo de objetivo, la ordenación de la escalada de primitivo a impacto y los cinco puntos de decisión son el resultado del trabajo del área.
