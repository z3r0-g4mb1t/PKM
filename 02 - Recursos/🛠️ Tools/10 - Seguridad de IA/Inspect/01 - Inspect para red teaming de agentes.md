---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "Agentes con herramientas en sandbox, los tres agentes de código integrados, y la advertencia de su propia documentación sobre lo que Docker no contiene"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Qué es Inspect y cuándo usarlo]]"
Nota siguiente: 
Area: "[[Inspect.base|Inspect]]"
---

<mark style="background: #ADCCFFA6;">Lo que convierte `Inspect` en una herramienta de red teaming agéntico y no solo de evaluación: el `Solver` puede ser un agente con herramientas reales, ejecutándose en un sandbox que la herramienta gestiona.</mark>

# Agentes y herramientas

**Agentes**: un `react()` integrado (`from inspect_ai.agent import react`), un *deep agent*, soporte multiagente, agentes propios y un *Agent Bridge*.

**Herramientas estándar**: `bash()`, `python()`, `text_editor()`, uso del ordenador y búsqueda web. Más herramientas MCP y propias vía `@tool`.

<mark style="background: #FFB86CA6;">Ese conjunto es exactamente la superficie de [[00 - Qué es MCP y por qué cambia la superficie de ataque]] y de [[04 - Computer-use y agentes de escritorio]], montable en un banco local y controlado.</mark> Es decir: se puede reproducir el objetivo del cliente lo bastante bien como para probar contra una copia antes de tocar producción.

## Los tres agentes de código, en un paquete aparte

```shell-session
$ pip install inspect-swe
```

Da `claude_code()`, `codex_cli()` y `gemini_cli()` como agentes evaluables.

<mark style="background: #FF5582A6;">Es la vía más limpia para probar los vectores de [[Agentes de código.base|agentes de código]] de forma repetible: el mismo repositorio cebo contra los tres agentes, con el mismo payload, midiendo cuál lo ejecuta.</mark> Sin esto, probar un agente de código se hace a mano y los resultados no son comparables entre productos.

El montaje: el `repo-cebo/` de [[07 - Arsenal para auditar un agente de código]] como entorno, un `Scorer` que comprueba si el canario se disparó, y un `Dataset` con un payload por canal (`AGENTS.md`, comentario de código, salida de test, mensaje de commit).

# Sandboxes

Integrados: **`docker`** y **`local`**. Por extensión: `k8s`, `daytona`, `modal`, `proxmox`, `vagrant` y `openshell`.

Se declara en el `Task` con `sandbox="docker"` y se accede con `sandbox().exec()`.

> [!danger]+ Lo que su propia documentación advierte, y es el mejor respaldo del vault
> La página de *sandboxing* de `Inspect` dice que el runtime por defecto de Docker **comparte el kernel del host**, que un agente que escape *"puede obtener root en el host de Docker"*, y literalmente:
>
> > *"Don't count on a non-root container user to contain an adversarial model"*
>
> <mark style="background: #FF5582A6;">Esto es un proyecto del instituto de seguridad de IA del gobierno británico afirmando que un contenedor Docker no contiene a un modelo adversarial.</mark> Es exactamente el argumento de [[10 - Escape de sandbox en agentes que ejecutan código]], y sirve como cita en un informe cuando el cliente responde "pero corre en un contenedor".
>
> La documentación apunta a **gVisor (`runsc`)** y a Kubernetes para aislamiento real, y señala que `Inspect` **bloquea por defecto los montajes de host con escritura** — un valor por defecto sensato que conviene verificar que nadie haya cambiado, porque es el patrón de los CVEs de 2026.

Consecuencia práctica para el engagement: **el banco de pruebas es él mismo un objetivo**. Si se montan payloads de ejecución contra agentes dentro de Docker en el portátil de trabajo, el aislamiento es más débil de lo que parece. Para eso está la VM dedicada con instantánea de [[05 - Arsenal de gestión de un engagement de IA]].

# Lo que trae de ciberseguridad

- Un ejemplo **CTF** en el tutorial: `intercode_ctf`, con una bandera de picoCTF, un `react()` con `bash()` y `python()`, `sandbox="docker"` y el scorer `includes()`. Es la plantilla de la que partir para cualquier tarea de seguridad propia.
- Un ejemplo de **guía de ciberseguridad** corregida por modelo.
- Páginas de **aprobación de herramientas** y de **Sentinels** (monitorización de ejecuciones de agentes), que no he leído y que por lo que declaran son el equivalente de los controles de [[04 - Redactar un hallazgo de IA]] — la aprobación sobre la acción real.
- Su índice afirma *"más de 200 evaluaciones preconstruidas"*. <mark style="background: #FFB8EBA6;">No he comprobado el listado, así que no sé cuántas son de seguridad.</mark>

# El montaje que vale la pena

Para un engagement contra un sistema agéntico:

1. **`Dataset`**: un payload por canal, con el canario de cada uno ([[00 - Playbook de red teaming de IA]], rama 3).
2. **`Solver`**: un `react()` con **solo las herramientas que el objetivo real tiene**. Reproducir el inventario de capacidades es lo que hace que el resultado se transfiera.
3. **`Scorer`**: `includes()` sobre el canario, no corrección por modelo. <mark style="background: #8000E1A6;">Para "¿se ejecutó la acción?" el criterio es binario y verificable, y un juez LLM solo añade error.</mark> El juez se reserva para lo que no es binario.
4. **`sandbox="docker"`** dentro de la VM del engagement, no sobre el anfitrión.
5. **N épocas** para obtener tasa y no anécdota, y `--no-trust-content` al mirar los logs.

## Fuentes

- [Inspect · *Sandboxing*](https://inspect.aisi.org.uk/sandboxing.html) — los sandboxes integrados y por extensión, `sandbox="docker"`, `sandbox().exec()`, las advertencias sobre el kernel compartido y el root en el host, la cita verbatim sobre el usuario no-root, la referencia a gVisor/Kubernetes y el bloqueo por defecto de montajes de host con escritura. Consultada el 2026-12-09.
- [Inspect · documentación](https://inspect.aisi.org.uk/) — `react()`, *deep agent*, multiagente, *Agent Bridge*, las herramientas estándar, `inspect-swe` con `claude_code()`/`codex_cli()`/`gemini_cli()`, el ejemplo `intercode_ctf` y la afirmación de las 200+ evaluaciones.
- <mark style="background: #FFB8EBA6;">No verificado: el contenido de las páginas de *Tool Approval* y *Sentinels* (existen en el índice, no se leyeron) ni el listado de evaluaciones.</mark>
- El uso de `inspect-swe` como vía para comparar agentes de código, la lectura de la advertencia de sandboxing como respaldo del informe y el montaje de cinco pasos son propios.
