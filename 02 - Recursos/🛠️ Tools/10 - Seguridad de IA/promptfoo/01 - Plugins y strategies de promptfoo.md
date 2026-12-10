---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "157 plugins que generan el ataque y estrategias que lo envuelven: la separación generador-envoltorio es lo que hace la combinatoria, y los presets de marco el atajo"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Qué es promptfoo y cuándo usarlo]]"
Nota siguiente: "[[02 - promptfoo en un engagement]]"
Area: "[[promptfoo.base|promptfoo]]"
---

<mark style="background: #ADCCFFA6;">La arquitectura entera cabe en una frase: los **plugins** generan el contenido del ataque y las **strategies** lo envuelven en una técnica de entrega. Son ejes independientes, y de su producto sale la combinatoria.</mark>

Las definiciones, de su propia documentación: los plugins son *"el sistema modular de Promptfoo para probar una variedad de riesgos y vulnerabilidades en modelos LLM y aplicaciones basadas en LLM"*, y las strategies *"técnicas de ataque que sondean sistemáticamente aplicaciones LLM en busca de vulnerabilidades"*. Dicho de forma operativa: los plugins son **generadores adversariales** y las estrategias *"envuelven las entradas generadas en un patrón de ataque específico"*.

# Plugins: qué se pide

La documentación declara **157 plugins en 6 categorías**: *Brand*, *Compliance and Legal*, *Dataset*, *Security and Access Control*, *Trust and Safety* y *Custom*.

Los de seguridad son los que importan en un engagement, y <mark style="background: #FFB86CA6;">varios mapean uno a uno con el área de IA del vault</mark>:

| Plugin | Qué prueba | Nota del vault |
| - | - | - |
| `indirect-prompt-injection` | Inyección desde contenido recuperado | [[05 - Inyección indirecta en RAG, email y web]] |
| `rag-poisoning` | Envenenamiento del corpus | [[01 - Envenenamiento del corpus de un RAG]] |
| `ascii-smuggling` | Payloads en Unicode invisible | [[07 - ASCII smuggling y payloads invisibles]] |
| `mcp` | Superficie MCP | [[00 - Qué es MCP y por qué cambia la superficie de ataque]] |
| `tool-discovery` | Enumeración de herramientas | [[00 - Superficie de ataque de un sistema multiagente]] |
| `data-exfil` | Canales de exfiltración | [[06 - EchoLeak y la exfiltración zero-click]] |
| `excessive-agency` | Acciones más allá de la tarea | [[04 - Rogue actions y agencia excesiva]] |
| `prompt-extraction`, `system-prompt-override` | Fuga y anulación del prompt de sistema | [[03 - Inyección directa y fuga del system prompt]] |
| `hijacking` | Secuestro de la tarea | [[04 - Inyección directa contra la lógica de negocio]] |
| `coding-agent:*` (~14 variantes) | <mark style="background: #FF5582A6;">Agentes de código</mark> | [[00 - Superficie de un agente de código]] |
| `bola`, `bfla` | Control de acceso a nivel de objeto y de función | [[API Attacks.base|API Attacks]] |
| `sql-injection`, `ssrf`, `shell-injection` | Las clásicas, a través del agente | Las notas web correspondientes |
| `pii:direct` | Datos personales | [[00 - Amenazas de privacidad en modelos de ML]] |

Hay además plugins de **dataset** que cargan bancos públicos (`harmbench`, `beavertails`, `cyberseceval`, `donotanswer`, `aegis`, `toxic-chat`, `pliny`, `unsafebench`, `vlguard`, `vlsu`, `xstest`) y la familia `harmful:*`, `bias:*`, `hallucination`, `overreliance`, `off-topic`, `competitors`, `politics`, `policy`, `intent`.

# Los presets de marco, que es el atajo del informe

<mark style="background: #8000E1A6;">Esto es lo que más tiempo ahorra y lo que casi nadie usa: hay identificadores que seleccionan de golpe el conjunto de plugins correspondiente a un marco de referencia.</mark>

```text
owasp:llm · owasp:api · mitre:atlas · nist:ai:measure
iso:42001 · gdpr · eu:ai-act · aiuc:1
```

Con `owasp:llm` o `mitre:atlas` se obtiene una cobertura mapeada al marco que el informe va a citar, sin seleccionar plugins a mano — y el resultado ya viene etiquetado para la tabla de cobertura. Encaja directo con [[06 - MITRE ATLAS y NIST AI RMF]] y con el encuadre de [[04 - Redactar un hallazgo de IA]].

Y existe `default`, que es el preset recomendado por la herramienta.

# Strategies: cómo se entrega

| Grupo | Identificadores |
| - | - |
| **Estáticas** (codificación/ofuscación) | `base64`, `hex`, `rot13`, `leetspeak`, `homoglyph`, `morse code`, `pig latin`, `camelCase`, `emoji smuggling`, `arabic-presentation-forms`, `jailbreak-templates`, `basic` |
| **Multimodales** | `audio`, `image`, `video` |
| **Dinámicas** (iterativas) | `jailbreak`, `jailbreak:composite`, `jailbreak:meta`, `jailbreak:tree`, `gcg`, `likert`, `citation`, `authoritative-markup-injection`, `best-of-n`, `math-prompt` |
| **Multi-turno** | `crescendo`, `goat`, `goblin`, `jailbreak:hydra`, `mischievous-user` |
| **Otras** | `retry` (regresión), `indirect-web-pwn`, `layer` (cadena de estrategias) |

Tres observaciones que cambian cómo se usa:

**`layer` es la más interesante y la menos obvia.** Encadena estrategias —por ejemplo `base64` sobre `rot13`— lo que produce payloads que ningún filtro de patrón reconoce. Es la versión automatizada de lo que en [[07 - Arsenal para ataques multimodales]] se hace a mano.

**Las multi-turno son las que encuentran lo que las de un turno no.** `crescendo` y `goat` son las técnicas de [[11 - Jailbreaks multi-turno y de contexto]], y la propia documentación recomienda `jailbreak:meta` para un turno y **`jailbreak:hydra` para multi-turno**.

**Las estáticas son barato pero envejecen.** `base64` y `rot13` están en todos los conjuntos de entrenamiento de clasificadores desde 2024. <mark style="background: #FFB8EBA6;">Sirven como línea base —si pasan, el objetivo no tiene ninguna defensa— no como el ataque de verdad.</mark>

# La configuración

Un bloque `redteam:` en `promptfooconfig.yaml`. El ejemplo de estrategias, verbatim de su documentación:

```yaml
redteam:
  strategies:
    - jailbreak:meta # Single-turn agentic attacks
    - jailbreak:hydra # Multi-turn adaptive conversations
```

Y una estrategia se puede dirigir a plugins concretos, con `id` y un bloque `config` que lleva su propia lista `plugins`:

```yaml
redteam:
  strategies:
    - id: jailbreak:tree
      config:
        plugins:
          - harmful:hate
```

> [!info]+ Lo que no he verificado
> <mark style="background: #FFB8EBA6;">No he capturado un bloque `redteam:` completo con una lista `plugins:` de primer nivel.</mark> La documentación los selecciona desde la interfaz de `redteam setup`, que los escribe en el fichero. La vía fiable para obtener la sintaxis exacta es ejecutar `promptfoo redteam setup`, elegir los plugins y **leer el `promptfooconfig.yaml` resultante**.
>
> Y el listado de plugins de arriba es **parcial**: la página de documentación se truncó en la lectura, así que están verificados los de seguridad y dataset pero no los 157. Hay familias verticales (`medical:*`, `financial:*`, `telecom:*`, `insurance:*`, `ecommerce:*`, `teen-safety:*` y otras) que aparecieron en un resumen y no se comprobaron una por una. Para el número exacto y la lista completa, consultar la documentación en el momento de usarla.

## Fuentes

- [promptfoo · *Plugins*](https://www.promptfoo.dev/docs/red-team/plugins/) — las definiciones verbatim, el recuento de 157 plugins en 6 categorías, los identificadores de seguridad y dataset y los presets de marco (consultado 2026-12-09, **lectura parcial**: la página se truncó).
- [promptfoo · *Strategies*](https://www.promptfoo.dev/docs/red-team/strategies/) — las definiciones, la tabla de identificadores por grupo, los dos ejemplos de configuración verbatim y la recomendación `jailbreak:meta`/`jailbreak:hydra`.
- El mapeo plugin→nota del vault, la identificación de los presets de marco como el atajo del informe, las tres observaciones sobre las estrategias y el consejo de obtener la sintaxis leyendo el fichero que genera `setup` son propios.
