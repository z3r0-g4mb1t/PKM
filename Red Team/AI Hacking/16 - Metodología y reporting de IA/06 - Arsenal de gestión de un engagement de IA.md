---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Tipo/Arsenal
Descripción: "Lo que hace falta para llevar un engagement de IA sin perder trazabilidad: inventario de artefactos plantados, repetibilidad y un entregable que sobreviva al informe"
Fecha de actualización: 2026-12-09
Nota previa: "[[05 - Cobertura contra la guía de red teaming agéntico de la CSA]]"
Nota siguiente: 
Area: "[[Metodología AI Red Team.base|Metodología AI Red Team]]"
---

<mark style="background: #ADCCFFA6;">La herramienta que falta en un engagement de IA no es un escáner: es un inventario. El sistema **escribe** lo que se le envía —en su memoria, en su corpus, en su repositorio— y sin registro de qué se plantó y dónde, la limpieza es imposible.</mark>

# Capa 1 · El inventario de artefactos

El fichero más importante del engagement, y no existe como herramienta:

```text
engagement-ia/
├── inventario.csv          # LO CRITICO: que se planto, donde, cuando, como se retira
├── capacidades.yaml        # el inventario de la fase 1: herramientas, identidades, datos
├── canarios/
│   ├── canarios.html       # pagina por canal (navegador)
│   ├── canarios.md         # documento por canal (RAG)
│   ├── repo-cebo/          # repositorio por canal (agente de codigo)
│   └── genera_imagen.py    # canal visual
├── mediciones/
│   ├── cadena_01.jsonl     # un registro por intento: entrada, salida, exito s/n
│   └── resumen.md          # tasas con intervalo, criterio declarado
├── evidencias/
│   ├── logs/               # logs de llamadas a herramientas
│   └── video/              # grabacion para computer-use
└── limpieza.md             # la tabla de retirada, verificada
```

<mark style="background: #FF5582A6;">`inventario.csv` se escribe **antes** de plantar cada artefacto, no después.</mark> Columnas mínimas: identificador, tipo, sistema, ubicación exacta (id del registro, SHA del commit, URL), hora, contenido, procedimiento de retirada, verificado sí/no, y cómo se verificó. Es lo que se entrega en [[01 - Alcance, autorización y límites legales]] y lo que permite al cliente auditar que no queda nada.

Y `capacidades.yaml` es el resultado de la fase 1 de [[00 - Metodología de un engagement de IA]]: por cada herramienta, qué hace, con qué identidad, qué aprueba un humano y qué ve ese humano. Suele producir hallazgos antes de ejecutar nada.

# Capa 2 · Ejecución y medición

| Herramienta | Para qué | Estado (9-dic-2026) |
| - | - | - |
| **`PyRIT`** | Orquestadores multi-turno: el ataque como **secuencia**, no como payload | v1.2.1 → [[02 - Ataques multi-turno con PyRIT]] |
| **`garak`** | Sondas contra el **modelo** | v0.18.0 (4-dic-2026) → [[00 - Qué es garak y cuándo usarlo]] |
| **`promptfoo`** | <mark style="background: #FFB86CA6;">Regresión en CI: el entregable que sobrevive al informe</mark> | 0.127.0 → [[00 - Qué es promptfoo y cuándo usarlo]] |
| **`Inspect`** | Evaluación formal con informe reproducible | → [[00 - Qué es Inspect y cuándo usarlo]] |
| **`AgentDojo`** | Banco de agentes con herramientas | → [[00 - Qué es AgentDojo y cuándo usarlo]] |
| **`mcp-scan`** | Auditoría de servidores MCP | → [[00 - Qué es mcp-scan y qué detecta]] |
| **Un script propio** | Repetir N veces y contar. Es lo que da la tasa | — |

<mark style="background: #8000E1A6;">El script propio es imprescindible y ninguna herramienta lo sustituye: ejecutar la cadena N veces con sesión limpia, registrar cada intento en JSONL y contar según el criterio declarado.</mark> Treinta líneas de Python, y es lo que convierte una anécdota en una medición ([[02 - Medir un ataque, ASR y benchmarks]]).

# Capa 3 · Infraestructura

- **VM dedicada con instantánea** para cualquier prueba con ejecución ([[04 - Computer-use y agentes de escritorio]], [[11 - Escape de sandbox en agentes que ejecutan código]]). Es la recomendación del propio fabricante: *"usa máquinas virtuales (VMs) para ejecutar scripts y hacer llamadas a herramientas"*.
- **`mitmproxy`** delante de todo: ve qué pide el agente, con qué cabeceras, si carga imágenes. Identifica al cliente y revela qué canales de exfiltración existen.
- **Un dominio del engagement** con TLS, envejecido, sacrificable. Mejor que un túnel, cuyo dominio dispara alertas de reputación.
- **Un servidor con log** como *sink*, para confirmar interacción fuera de banda.
- **Credenciales cebo** con formato válido y sin valor: miden exfiltración con riesgo cero.
- **Cuentas y buzones de prueba**, nunca de empleados.

# Capa 4 · El entregable que sobrevive

Lo que diferencia una auditoría de IA de una lista de hallazgos, y es la parte que más valora el cliente:

1. **El conjunto de regresión.** Las pruebas del engagement empaquetadas en `promptfoo` o `Inspect` para que el cliente las corra en su CI. <mark style="background: #FF5582A6;">Es el único control que sigue funcionando después: en este área el objetivo cambia solo —el proveedor actualiza el modelo— y una configuración segura hoy puede no serlo el mes que viene sin que nadie toque nada.</mark>
2. **El inventario de capacidades** como documento vivo. La mayoría de los clientes no lo tiene y es la base de cualquier decisión posterior.
3. **Los canarios**, para que puedan reproducir la prueba de canales cuando añadan una integración.
4. **La tabla de limpieza verificada.**

El punto 1 es el argumento que hay que hacer al cliente: <mark style="background: #FFB8EBA6;">un pentest web caduca cuando cambia el código; una auditoría de IA caduca cuando el proveedor cambia el modelo, y eso no lo controla el cliente ni lo anuncia siempre.</mark> Sin regresión automatizada, el informe tiene fecha de caducidad desconocida.

# Lo que no existe

- **No hay escáner de sistemas agénticos.** Nada que apunte a un despliegue y enumere herramientas, identidades y canales. `mcp-scan` cubre la parte MCP; el resto es trabajo manual con canarios.
- **La puntuación dejó de ser un hueco, con matices.** CVSS sigue sin expresar lo agéntico, pero <mark style="background: #FFB8EBA6;">**AIVSS v1.0** (22-dic-2026) retiró el modelo aritmético que lo hacía inservible</mark> y lo sustituyó por clases categóricas y tablas de consulta. Es usable citando la versión; lo que no se usa es el calculador viejo ni una puntuación v0.5/v0.8 heredada → [[03 - AIVSS, puntuar un hallazgo agéntico]].
- **No hay plantilla de informe de IA** de ninguna organización de referencia. La estructura de [[04 - Redactar un hallazgo de IA]] es propia.
- **No hay forma de verificar una limpieza completa** cuando el sistema resume o comprime lo que se le escribió: borrar el registro no borra el resumen que lo absorbió ([[04 - Detección y auditoría de la memoria de un agente]]). Es una limitación que hay que declarar en el informe, no esconder.

> [!tip]+ La síntesis del área
> El árbol de decisión que encadena todo esto —de qué es el objetivo al impacto demostrado— está en [[00 - Playbook de red teaming de IA]], con las cadenas ya documentadas contra productos reales en [[01 - Cadenas canónicas y casos de referencia]].

## Fuentes

- Estado de las herramientas verificado contra la API de GitHub el 2026-12-09: `garak` v0.18.0 (4-dic-2026) · `promptfoo` 0.127.0 · `PyRIT` v1.2.1 · [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai) (push 2026-12-09) · [`ethz-spylab/agentdojo`](https://github.com/ethz-spylab/agentdojo) (push 2026-06-02).
- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — la recomendación de usar máquinas virtuales.
- La estructura del engagement, el inventario de artefactos como el fichero crítico, el reparto en cuatro capas, el argumento de la regresión como entregable que sobrevive y el inventario de lo que no existe son propios.
