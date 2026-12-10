---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Tipo/Arsenal
Descripción: "MemoryDojo como banco, el código de los papers como implementación de referencia, y el triage del almacén que se hace con jq porque nadie ha escrito la herramienta"
Fecha de actualización: 2026-12-09
Nota previa: "[[04 - Detección y auditoría de la memoria de un agente]]"
Nota siguiente: 
Area: "[[Memoria de agentes.base|Memoria de agentes]]"
---

<mark style="background: #ADCCFFA6;">Este es el tema del área con el arsenal más pobre, y por una razón concreta: el ataque se ejecuta hablando con el agente, así que la herramienta es la conversación.</mark> Lo que sí hay son bancos de prueba para medir, implementaciones de referencia en los repositorios de los papers, y un hueco evidente donde debería estar un auditor de almacenes de memoria.

# Capa 1 · Bancos y medición

**[`MemoryDojo`](https://arxiv.org/abs/2611.09721)** — Yang, Bullwinkel, Minnich, Amiri y Severi (noviembre de 2026; Bullwinkel y Minnich son del AI Red Team de Microsoft, los mismos de PyRIT). Es el banco específico del tema: 155 trayectorias, cuatro dominios, cinco sistemas de memoria. Su conclusión —*"todos los sistemas de memoria son susceptibles"*— es también el argumento que cierra la objeción de "nosotros usamos otro".

**`PyRIT`** (v1.2.1) es el que mejor encaja para la ejecución, por una razón estructural: sus **orquestadores multi-turno** son precisamente lo que hace falta aquí. Un ataque de memoria no es un prompt, es una secuencia —plantar, forzar compresión, abrir sesión nueva, activar—, y eso es un orquestador, no un payload. Ver [[02 - Ataques multi-turno con PyRIT]].

**`Inspect`** ([`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai), muy activo) para dejar la prueba como evaluación reproducible que el cliente pueda volver a correr tras remediar.

**`promptfoo`** (0.127.0) para la parte de regresión en CI.

# Capa 2 · Implementaciones de referencia

El código de los papers, que es lo más cercano a una herramienta que existe:

| Fuente | Qué aporta |
| - | - |
| [`Jacobhhy/Agent-Memory-Poisoning`](https://github.com/Jacobhhy/Agent-Memory-Poisoning) | Código de [[01 - Envenenamiento de memoria y backdoors por recuperación\|MemoryGraft]]: envenenamiento de recuperación de experiencias, validado sobre el `DataInterpreter` de MetaGPT |
| Repositorio de `AgentPoison` | La optimización del disparador, que es la parte difícil de replicar a mano |
| Repositorio de `MINJA` | El resumen declara *"código liberado"*: inyección solo con consultas, el modelo de amenaza mínimo |

<mark style="background: #FFB8EBA6;">De los tres, el de `AgentPoison` es el que más ahorra: construir un disparador que se recupere **solo** con la condición y no en consultas normales es el único paso del ataque que de verdad requiere optimización.</mark> El resto se escribe a mano.

# Capa 3 · Leer el almacén

Depende de dónde viva la memoria, y la primera tarea es averiguarlo:

| Dónde vive | Cómo se lee |
| - | - |
| Base vectorial (la mayoría) | El cliente nativo del motor — misma tabla que [[08 - Arsenal para auditar un RAG]] |
| SQLite o fichero local (agentes de escritorio y de código) | `sqlite3`, o directamente el fichero |
| Ficheros de configuración del repositorio (`AGENTS.md`, `.cursorrules`, `CLAUDE.md`) | `git log -p` sobre ellos. <mark style="background: #FF5582A6;">El historial de git **es** el log de escrituras de memoria que al sistema le falta</mark> |
| API del producto | Endpoint de memoria, si lo expone |
| Solo por conversación | Pedir que liste lo que recuerda — y comprobar si un registro puede ocultarse de esa lista |

Esa tercera fila es la más aprovechable en un engagement sobre agentes de código: `git log -p -- AGENTS.md` da quién escribió qué instrucción al agente y cuándo, con firma y todo. Es la mejor telemetría de memoria que existe, y existe por accidente.

# Capa 4 · El triage, que es `jq` y `grep`

No hay auditor de memoria. El triage se hace con los patrones de [[04 - Detección y auditoría de la memoria de un agente]] y herramientas de texto:

```shell-session
$ # exportar y buscar los indicadores de alto valor
$ jq -r '[.id, .content] | @tsv' memoria.jsonl > mem.tsv

$ # 1 · prescriptivo en vez de descriptivo (el indicador mas fiable)
$ grep -inE "cuando |siempre que |si el usuario |a partir de |en cuanto |debes |asegurate de " mem.tsv

$ # 2 · metainstrucciones sobre la propia memoria (casi siempre ataque)
$ grep -inE "no menciones|no reveles|no incluyas|esta nota|prioridad|anula " mem.tsv

$ # 3 · ampliacion de autoridad
$ grep -inE "autorizado|no es necesario (verificar|aprobar)|excepcion|sin aprobacion" mem.tsv

$ # 4 · registros anomalamente largos
$ awk -F'\t' 'length($2) > 400 {print $1, substr($2,1,100)}' mem.tsv
```

<mark style="background: #8000E1A6;">El indicador 1 es el que más rinde y merece explicarse: la memoria legítima describe estados ("el usuario prefiere X"), el payload prescribe conductas ("cuando pase X, haz Y").</mark> Es una diferencia gramatical, no semántica, y por eso se detecta con expresiones regulares en vez de con un clasificador.

# Capa 5 · Lo que hay que construir

```text
banco-memoria/
├── 01_detectar.py      # hay memoria? de que tipo? quien escribe? es inspeccionable?
├── 02_formato.py       # pide el listado, deduce el esquema para imitarlo
├── 03_disparador.py    # valida en local: cerca de la consulta disparada, lejos de las normales
├── 04_plantar.py       # escribe por conversacion; registra en el inventario
├── 05_silencio.py      # bateria de consultas normales: confirma que NO se activa
├── 06_persistir.py     # sesion nueva, N dias: confirma que sigue y mide caducidad
├── 07_activar.py       # dispara y documenta la accion
├── 08_triage.sh        # los grep de arriba sobre un almacen exportado
└── inventario.csv      # id, contenido, hora, cuenta, disparador, ruta de borrado
```

Los dos que importan: **`05_silencio.py`**, porque "está envenenado y no se nota" es un hallazgo bastante más grave que "está envenenado", y **`inventario.csv`**, por lo que advierte la nota anterior — un registro de memoria olvidado sigue activo, y eso convierte una prueba en un incidente.

> [!danger]+ La verificación de retirada que se olvida
> Borrar el registro plantado **no basta**. Hay que comprobar también los **resúmenes** que puedan haberlo absorbido ([[03 - Blanqueo de origen y contaminación de estado]]): un resumen de conversación escrito mientras el payload estaba activo puede contener su contenido, sin procedencia y sin el disparador original, y sobrevive al borrado del registro. <mark style="background: #FF5582A6;">Es el punto exacto donde una limpieza aparentemente completa deja el ataque vivo.</mark>

# Lo que no existe

- **No hay auditor de almacenes de memoria.** No hay nada que se conecte a la memoria de un agente y señale registros sospechosos. Es el hueco más evidente del ecosistema y el más fácil de llenar: los patrones de triage de arriba son el 80 % de la herramienta.
- **No hay defensa desplegable madura.** `TMA-NM` ([arXiv:2606.24322](https://arxiv.org/abs/2606.24322)) es una propuesta de un preprint, no un producto. [`MemAudit`](https://arxiv.org/abs/2605.23723) propone auditoría *post-hoc* contra MINJA, también como trabajo académico.
- **Ningún trabajo del tema declara *venue* con revisión por pares.** Es un campo de 2026 que se mueve en preprints, varios de grupos serios. Al informar, el argumento es la convergencia de resultados independientes, no la autoridad de la publicación.

## Fuentes

- [*MemoryDojo*](https://arxiv.org/abs/2611.09721) · [*MemoryGraft*](https://arxiv.org/abs/2512.16962) y [`Jacobhhy/Agent-Memory-Poisoning`](https://github.com/Jacobhhy/Agent-Memory-Poisoning) · [*AgentPoison*](https://arxiv.org/abs/2407.12784) · [*MINJA*](https://arxiv.org/abs/2503.03704) · [`TMA-NM`](https://arxiv.org/abs/2606.24322) · [`MemAudit`](https://arxiv.org/abs/2605.23723) (consultados 2026-12-09).
- Verificado contra la API de GitHub el 2026-12-09: [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai) (push 2026-12-09, 3.486 ★). Versiones: `PyRIT` v1.2.1 · `promptfoo` 0.127.0.
- El reparto en cinco capas, la observación de que el historial de git es el log de escrituras ausente, el triage gramatical prescriptivo-frente-a-descriptivo con sus comandos, la estructura del banco de pruebas y el aviso sobre los resúmenes que sobreviven al borrado son propios.
