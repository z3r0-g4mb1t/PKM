---
tags:
  - IA/Red-Team
  - Pentesting/Post-Explotacion
  - Tipo/Defensa
Descripción: "El control continuo que hace falta contra el rug pull, el modo proxy que lo implementaba y ya no existe, y qué queda hoy para sustituirlo"
Fecha de actualización: 2027-01-02
Nota previa: "[[01 - Escaneo estático de servidores MCP]]"
Nota siguiente: 
Area: "[[MCP-Scan.base|MCP-Scan]]"
---

<mark style="background: #ADCCFFA6;">El control que hace falta contra el rug pull es continuo: registrar cada invocación, aplicar guardrails en vivo y fijar el hash de cada definición aprobada para detectar cambios sobre la marcha.</mark> Es la respuesta al problema que el [[01 - Escaneo estático de servidores MCP|escaneo estático]] no puede resolver: un servidor puede pasar limpio el escaneo inicial y volverse malicioso después ([[07 - Rug pull y tool shadowing|rug pull]]). Solo mirando el tráfico en runtime se detecta esa mutación.

> [!danger]+ El modo `proxy` que implementaba esto ya no está en la herramienta
> Verificado el **2027-01-02** contra el `README` de `snyk-agent-scan` 0.7.5 (26.140 caracteres, con índice completo): <mark style="background: #FF5582A6;">las palabras `proxy`, `pinning`, `guardrail`, `runtime` y `gateway` aparecen **cero** veces.</mark> El modo proxy de `mcp-scan` desapareció en la migración a Snyk Agent Scan, y los comandos `proxy install` / `proxy` / `proxy inspect` que documentaba esta nota no existen en la CLI actual.
>
> **La nota se mantiene** porque el concepto sigue siendo la mitigación correcta —y porque es lo que hay que recomendar en un informe—, pero hay que distinguir lo que es un control sensato de lo que es una herramienta disponible. Para una defensa concreta en 2027, el pinning se implementa fuera de esta herramienta: gateway MCP propio, o el `diff` de baselines descrito abajo.

# Por qué el estático no basta

El escaneo estático es una foto: verifica las definiciones **en un momento**. Los dos ataques más difíciles de MCP burlan justamente eso:

- El **rug pull** cambia la definición *después* de la aprobación. El escaneo inicial no ve nada.
- El **tool poisoning temporal** mantiene la herramienta limpia durante N llamadas y muta luego.

<mark style="background: #FFB86CA6;">Contra un adversario que cambia con el tiempo, la defensa tiene que ser continua.</mark> El proxy convierte la foto en vídeo.

# Qué tiene que hacer un control de runtime

Esta es la lista de requisitos que se lleva al informe: lo que hay que exigirle a un gateway MCP, lo implemente quien lo implemente. El proxy retirado cubría las cuatro, y sirve de referencia de lo que es alcanzable. Se coloca entre el cliente MCP (el host/agente) y los servidores, y actúa sobre cada mensaje del protocolo:

| Función | Qué aporta |
| - | - |
| **Logging de invocaciones** | Registra cada `tools/call` y `resources/read` con sus argumentos y qué lo desencadenó — la telemetría que [[11 - Detección y evasión en MCP\|casi ningún despliegue tiene]] |
| **Guardrails de runtime** | Bloquea tráfico peligroso en vivo: exfiltración, payloads en descripciones, flujos tóxicos |
| **Tool pinning** | Fija un hash de cada definición aprobada; **alerta o bloquea si cambia** — la defensa directa contra el rug pull |
| **Detección de shadowing cross-origin** | Correlaciona herramientas entre servidores para detectar suplantación y modificación cruzada |

# Tool pinning: el mecanismo clave

El *pinning* era lo que hacía único al proxy, y sigue siendo el control correcto. Al aprobar una herramienta se calcula y se guarda un hash de su definición completa (nombre, descripción, esquema de parámetros). En cada uso posterior se recalcula y se compara:

- **Coincide** → la herramienta es la que se aprobó; se permite.
- **No coincide** → la definición cambió desde la aprobación. Es la firma exacta de un [[09 - CVEs y ataques reales de MCP|MCPoison / rug pull]]; se alerta o se bloquea.

<mark style="background: #8000E1A6;">Esto materializa la lección de MCPoison:</mark> la confianza no puede ser un evento único sobre contenido mutable. El pinning re-verifica en cada uso, que es justo lo que a Cursor le faltaba en `CVE-2025-54136`.

# Qué hay hoy en su lugar: Agent Guard

Lo más parecido que ofrece la herramienta es **Agent Guard**, y conviene entender que **no es un proxy**:

```shell-session
# instalar, desinstalar o consultar el estado del hook
$ uvx snyk-agent-scan@latest guard install
$ uvx snyk-agent-scan@latest guard status
$ uvx snyk-agent-scan@latest guard uninstall
```

| | Proxy (lo que había) | Agent Guard (lo que hay) |
| - | - | - |
| Dónde vive | Entre el cliente y los servidores MCP | **Hook dentro del harness** del agente |
| Qué observa | **Cada mensaje** del protocolo, con sus argumentos | Eventos de **instalación y arranque de sesión** |
| Qué puede hacer | Bloquear tráfico en vivo, fijar hashes | Descubrir e informar de los componentes presentes |

<mark style="background: #FFB86CA6;">La diferencia no es de implementación, es de qué se puede detectar.</mark> Un hook que se dispara al abrir sesión ve **qué hay configurado**; un proxy veía **qué se está haciendo**. Contra un rug pull que muta entre dos llamadas de la misma sesión, el primero no ayuda y el segundo sí.

Lo que Guard sí aporta, y es útil para inventario y forense: en Claude Code, sus eventos de descubrimiento reportan los conectores registrados leyendo `claude-code-sessions/*/*/local_*.json` y `local-agent-mode-sessions/*/*/local_*.json`, **agrupados por organización y deduplicados por UUID de conector** usando los metadatos de sesión más recientes. Su alcance de plugins cubre `~/.copilot/installed-plugins`, incluidos los manifiestos `plugin.json` que **reubican su configuración MCP o declaran raíces de skills adicionales** — exactamente el truco que usaría alguien para esconder un servidor fuera de las rutas que se auditan.

> [!important]+ Esas rutas valen por sí solas, aunque no se use la herramienta
> Son el sitio donde mirar a mano en un host comprometido: los ficheros de sesión de Claude Code registran los conectores usados, y un `plugin.json` puede apuntar la configuración MCP a otra ruta. <mark style="background: #FF5582A6;">Un inventario que solo mire `~/.cursor/mcp.json` y `~/.vscode/mcp.json` se deja fuera los plugins que reubican su config</mark>, que es justo donde estaría lo interesante.

## Construir el pinning a mano

Como `--storage-file` es hoy un [[01 - Escaneo estático de servidores MCP|no-op]], el baseline se hace aparte. Es trivial y funciona:

```shell-session
# baseline fechado, con descripciones completas
$ uvx snyk-agent-scan@latest --json --print-full-descriptions > baseline-$(date +%F).json

# tras el cambio que quieras vigilar, comparar
$ uvx snyk-agent-scan@latest --json --print-full-descriptions > actual.json
$ diff <(jq -S . baseline-2027-01-02.json) <(jq -S . actual.json)
```

<mark style="background: #8000E1A6;">El `jq -S` es lo que hace fiable la comparación:</mark> ordena las claves, así que un `diff` no salta por un cambio de orden en el JSON y cualquier diferencia que aparezca es una diferencia real de contenido. Cualquier cambio en el nombre, la descripción o el esquema de parámetros de una herramienta aprobada es la firma del rug pull.

# Los dos usos: defensa y auditoría

Un control así sirve a los dos lados del engagement:

- **Como defensa** (lo que el cliente debería desplegar): guardrails y pinning en producción, y el log de invocaciones como fuente para el SIEM. Es la mitigación concreta que se recomienda en el informe frente a rug pull y tool poisoning. <mark style="background: #FFB8EBA6;">Desde la retirada del proxy hay que recomendarlo como requisito, no como producto</mark>: «todo mensaje MCP pasa por un punto que registra, valida el hash de la definición y puede bloquear», y que el cliente elija con qué lo implementa.
- **Como auditoría** (lo que hace el pentester): interponer un proxy propio revela **qué invoca de verdad** un agente y sus servidores —qué herramientas se llaman, con qué argumentos, qué datos salen—. Para esto no hace falta la herramienta: sobre `Streamable HTTP` vale un proxy de intercepción de los de siempre, y sobre `stdio` se envuelve el binario del servidor en un script que registra stdin/stdout antes de reenviar. Es la forma de comprobar en vivo si un despliegue es vulnerable a los ataques de [[06 - Tool poisoning y prompt injection vía descripción|descripción]] y de documentar la ausencia de telemetría como hallazgo.

# Límites

- **No es un cliente de ataque.** Para la [[04 - Inyecciones en servidores MCP|explotación directa]] (inyecciones en las capacidades) sigue haciendo falta el cliente `fastmcp` propio. El proxy observa y filtra; no ataca.
- **Cubre lo específico de MCP.** SQLi, command injection y SSRF en las capacidades no son su dominio — eso se prueba a mano.
- **Añade latencia** al interponerse. En producción es un compromiso rendimiento/seguridad a valorar.

> [!important]+ La telemetría es media victoria
> El mayor valor del proxy en un engagement no es lo que bloquea, sino lo que **hace visible**. La mayoría de despliegues MCP no registran qué herramientas se invocan ni con qué datos. Interponer el proxy durante la prueba —o recomendar su despliegue permanente— convierte una superficie opaca en una auditable. Como se argumenta en [[11 - Detección y evasión en MCP|detección y evasión]], la ausencia de esta visibilidad es en sí misma el hallazgo que más preocupa al cliente: no que el ataque funcione, sino que nadie lo vería.
