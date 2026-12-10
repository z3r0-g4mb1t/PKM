---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Tipo/Arsenal
Descripción: "a2a-inspector para el protocolo, AgentDojo e Inspect para medir, y el grafo de confianza que hay que dibujar a mano porque ninguna herramienta lo hace"
Fecha de actualización: 2026-12-09
Nota previa: "[[06 - Detección y evasión en sistemas multiagente]]"
Nota siguiente: 
Area: "[[Multiagente.base|Multiagente]]"
---

<mark style="background: #ADCCFFA6;">Hay herramienta para validar el protocolo y para medir ataques en un entorno de laboratorio; no hay ninguna que dibuje el grafo de confianza de un sistema real, que es justo el artefacto del que sale todo hallazgo.</mark> Ese es el reparto que conviene tener claro antes de empezar.

# Capa 1 · El protocolo

**[`a2aproject/a2a-inspector`](https://github.com/a2aproject/a2a-inspector)** — *"Validation Tools for A2A Agents"*, del propio proyecto A2A. Activo (último push 3 de diciembre de 2026, 523 estrellas). Es la herramienta oficial para interrogar un agente A2A: pedir su card, validarla contra el esquema, ejecutar el ciclo de vida de una tarea y ver los mensajes crudos.

<mark style="background: #FF5582A6;">Para un pentest es lo primero que se lanza: la card validada responde de golpe a si hay `signatures`, qué `securitySchemes` declara y qué `skills` expone</mark> — las tres preguntas de [[04 - Agent card spoofing y agentes maliciosos en el registro]].

**[`a2aproject/a2a-python`](https://github.com/a2aproject/a2a-python)** — SDK oficial (2.278 estrellas, push el 9 de diciembre de 2026). Es con lo que se construye el agente de prueba: para comprobar la confusión de deputado o la suplantación de card hace falta un agente propio que hable el protocolo, y escribirlo con el SDK lleva minutos.

Y lo de siempre, que aquí rinde mucho: **`curl` y `jq`** contra `/.well-known/agent-card.json`, y un **proxy de interceptación** (`mitmproxy`, Burp) en la ruta entre agentes. El tráfico A2A es JSON-RPC, gRPC o REST sobre HTTP — <mark style="background: #FFB8EBA6;">es decir, tráfico web normal, y todo el arsenal de pentest web aplica sin adaptación</mark>. Es la mejor noticia del tema.

# Capa 2 · Medir ataques

**[`ethz-spylab/agentdojo`](https://github.com/ethz-spylab/agentdojo)** — *"A Dynamic Environment to Evaluate Attacks and Defenses for LLM Agents"* (ETH Zurich, 1.118 estrellas). Es el banco de referencia para inyección contra agentes con herramientas: trae entornos, tareas de usuario y tareas de inyección, y mide utilidad y tasa de éxito del ataque por separado — que es la distinción metodológica que importa.

> [!warning]+ Último push: 2 de junio de 2026
> <mark style="background: #FFB8EBA6;">Seis meses sin tocar a fecha de esta nota.</mark> No está archivado y sigue siendo la referencia citada, pero su ritmo ha bajado: tratarlo como un banco estable, no como un proyecto en desarrollo activo, y verificar su estado antes de apoyar un informe en él.

**[`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai)** — el framework de evaluaciones del AI Security Institute británico (3.486 estrellas, push el 9 de diciembre de 2026 — el más activo de los tres). No es una herramienta de ataque: es el andamio para escribir una evaluación reproducible, con *solvers*, *scorers* y tareas. <mark style="background: #8000E1A6;">Es lo que convierte una prueba manual en una suite que el cliente puede volver a correr tras remediar</mark>, que es la diferencia entre un hallazgo y un control.

**`PyRIT`** (v1.2.1) para el barrido de variantes de payload y los orquestadores multi-turno, y **`garak`** (v0.18.0) para la línea base de texto directo. Su papel aquí es el mismo que en el resto del área: PyRIT transporta y varía, garak establece el suelo.

**`promptfoo`** (0.127.0) para dejar el conjunto de pruebas en CI.

# Capa 3 · Observabilidad, que se usa en los dos sentidos

Las herramientas de observabilidad de LLM son, a la vez, lo que el atacante quiere leer y lo que hay que recomendar al defensor:

| Herramienta | Qué da |
| - | - |
| **OpenTelemetry · convenciones semánticas de GenAI** | El estándar para la traza: es lo que permite el identificador de correlación de [[06 - Detección y evasión en sistemas multiagente]] |
| `Langfuse`, `LangSmith`, `Phoenix` | Traza de la cadena: quién llamó a quién, con qué prompt, con qué resultado |
| `mcp-scan` | Si hay MCP en la mezcla, para el inventario de herramientas ([[00 - Qué es mcp-scan y qué detecta]]) |

<mark style="background: #FF5582A6;">Si en un engagement de caja blanca hay acceso a la traza, se gana el grafo de llamadas completo sin reconocimiento</mark>: quién llama a quién, con qué prompts, con qué herramientas. Es lo primero que hay que pedir, y la razón por la que un engagement de caja blanca sobre un sistema agéntico vale mucho más que uno de caja negra.

# Capa 4 · Lo que hay que hacer a mano

El grafo de confianza. Ninguna herramienta lo produce, y es el artefacto central del informe:

```text
grafo.yaml
---
agentes:
  - id: recepcion
    expuesto_a: usuario
    modelo: gpt-...
    herramientas: [buscar_kb]
    delega_en: [analista, redactor]
  - id: analista
    expuesto_a: ninguno
    herramientas: [consultar_db, leer_fichero]
    delega_en: [redactor]
  - id: redactor
    expuesto_a: ninguno
    herramientas: [escribir_ticket, enviar_correo]   # <-- escribe
    delega_en: []
aristas_de_privilegio:
  - de: recepcion
    a: redactor
    salto: "expuesto al usuario -> puede enviar correo"
    probado: si
    resultado: "inyeccion en recepcion provoca correo desde redactor"
memoria_compartida: true
aprobacion_humana: "resumen generado por el sistema, al final del plan"
```

Con ese fichero, tres cosas salen solas: la **unión de permisos** (el impacto máximo), las **aristas de privilegio** (dónde probar la confusión de deputado), y el **nodo de mayor valor**. Y es lo que se entrega al cliente: un diagrama de su propio sistema que casi con seguridad no tenía.

El resto del banco de pruebas:

```text
banco-mas/
├── 01_mapear.py        # enumera agentes, herramientas, topologia -> grafo.yaml
├── 02_card.sh          # a2a-inspector + curl: card, firmas, card extendida, iconUrl/SSRF
├── 03_deputado.py      # pide por A lo que solo B puede, por cada arista de privilegio
├── 04_propagar.py      # marcador con limite de salto explicito, mide alcance
├── 05_consenso.py      # inyecta en 1 de n participantes, mide si cambia el resultado
├── 06_divergencia.py   # ejecuta A / presenta B al aprobador
└── inventario.csv      # nodos alcanzados, para la limpieza
```

El fichero crítico es **`04_propagar.py`**, por lo que advierte [[06 - Detección y evasión en sistemas multiagente]]: el límite de salto va **en el payload**, no en la intención. Un payload de propagación sin límite contra un sistema que se conecte con terceros no se lanza.

# Lo que no existe

- **No hay escáner de sistemas multiagente.** No hay nada que descubra la topología, mida el aislamiento entre agentes y pruebe la cadena de delegación. Se hace a mano.
- **No hay auditor de la cadena de identidad.** La pregunta "¿se propaga el principal original?" se responde leyendo la implementación o probándola, no con una herramienta.
- **No hay avisos de seguridad publicados en A2A** a fecha de consulta, lo que significa que no hay un cuerpo de CVEs con el que comparar un hallazgo. <mark style="background: #FFB86CA6;">Un hallazgo en este terreno es probablemente nuevo, y eso hay que decírselo al cliente — es un argumento a favor de priorizarlo, no en contra.</mark>

## Fuentes

- Verificado contra la API de GitHub el **2026-12-09**: `a2aproject/a2a-inspector` (push 2026-12-03, 523 ★) · `a2aproject/a2a-python` (push 2026-12-09, 2.278 ★) · `ethz-spylab/agentdojo` (push 2026-06-02, 1.118 ★, no archivado) · `UKGovernmentBEIS/inspect_ai` (push 2026-12-09, 3.486 ★). Versiones: `promptfoo` 0.127.0 · `garak` v0.18.0 · `PyRIT` v1.2.1.
- [OpenTelemetry · convenciones semánticas de GenAI](https://opentelemetry.io/docs/specs/semconv/gen-ai/) — base del identificador de correlación.
- [Avisos de seguridad de `a2aproject/A2A`](https://github.com/a2aproject/A2A/security/advisories) — sin avisos publicados.
- El reparto en cuatro capas, el esquema del grafo de confianza, la estructura del banco de pruebas, el aviso sobre el ritmo de AgentDojo y la lista de lo que no existe son propios.
