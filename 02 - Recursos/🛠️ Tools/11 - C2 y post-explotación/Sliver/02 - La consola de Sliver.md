---
tags:
  - C2/Sliver
  - Red-Team
Descripción: "Cómo manejarse en la consola de Sliver — contexto del prompt, help/tab-complete, jobs, los grupos de comandos y settings — el mapa mental para operar"
Fecha de actualización: 2026-11-23
Nota previa: "[[01 - Instalación y arquitectura]]"
Nota siguiente: "[[03 - Generación de implantes - beacons vs sessions]]"
Area: "[[Sliver.base|Sliver]]"
---
Operar Sliver es vivir en su consola. Arrancas `sliver-server` (operador local, sobre el propio servidor) o `sliver-client` (operador remoto) y caes en un *prompt* interactivo. Esta nota es el mapa mental; cada grupo de comandos se desarrolla en su nota.

# El prompt dice dónde estás

<mark style="background: #ADCCFFA6;">El contexto del prompt es lo primero que hay que leer</mark>:

- `[server] sliver >` — nivel superior, no estás interactuando con ningún implante. Aquí generas, levantas listeners y listas sesiones/beacons.
- `sliver (NOMBRE) >` — estás interactuando con un implante concreto; los comandos van contra él.
- <mark style="background: #FFB8EBA6;">El color importa: **rojo** = sesión interactiva, **azul** = beacon</mark>. Un vistazo te dice si tus comandos responden al instante o se encolan.

Se entra a un implante con `use` (tab-completa UUIDs, acepta prefijos, y sin argumentos abre un menú interactivo), y se sale con `background`.

# help y tab-complete son tu red de seguridad

Casi todo comando tiene `--help` y soporta *tab-completion*. Dado el desfase de versiones (ver [[00 - Qué es Sliver y por qué]]), <mark style="background: #FF5582A6;">la fuente de verdad de la sintaxis es `'comando' --help` en tu binario</mark>, no un blog. La v1.7.9 añadió además búsqueda dentro de la documentación integrada.

# Jobs — lo que corre de fondo

Los *listeners* C2 y servicios se ejecutan como **jobs** en segundo plano:

```shell-session
sliver > jobs

 ID   Name   Protocol   Port
 ==   ====   ========   ====
 1    mTLS   tcp        8888

sliver > jobs -k 1      # matar el job 1
```

Levantar un listener (`mtls`, `http`, `https`, `dns`, `wg`) crea un job; se gestionan todos desde aquí. El detalle en [[08 - Listeners, jobs y staging]].

# Los grupos de comandos

| Grupo | Comandos | Nota |
| - | - | - |
| Generación | `generate`, `generate beacon`, `implants`, `regenerate`, `profiles` | [[03 - Generación de implantes - beacons vs sessions]] |
| Listeners | `mtls`, `http`, `https`, `dns`, `wg`, `jobs`, `stage-listener` | [[08 - Listeners, jobs y staging]] |
| Interacción | `sessions`, `beacons`, `use`, `background`, `interactive`, `close`, `tasks` | [[10 - Interacción - sessions y beacons]] |
| Extensibilidad | `armory`, `aliases`, `extensions` | [[16 - La Armory - aliases, extensiones y BOFs]] |
| Consola | `settings`, `reconfig`, `update`, `version` | esta nota |

# settings — ajustar la experiencia

`settings` controla el comportamiento de tu consola (es por-operador, no afecta al servidor):

```shell-session
sliver > settings
sliver > settings save
```

Lo más útil en operación: el **auto-display de resultados de tareas** de beacons (puedes desactivarlo para no inundar la consola cuando trabajas con muchos beacons; recuperas la salida con `tasks fetch`), el formato de tablas, y los *beacon autoresults*. <mark style="background: #8000E1A6;">En multiplayer, cada operador ve automáticamente solo los resultados de **sus** tareas</mark>, aunque cualquiera puede recuperar la salida de tareas de otros con `tasks fetch`.

# Automatización y arranque con script

- La flag **`--rc`** (desde v1.6.2) alimenta comandos de arranque desde un fichero, útil para montar listeners y perfiles de forma reproducible.
- Para automatización real hay una **API gRPC** y `sliver-script` (TypeScript); es el tema de [[23 - Automatización - gRPC y sliver-script]].

> [!warning]+ `shell` es OPSEC-inseguro
> El comando `shell` abre una shell del sistema interactiva (y la propia consola te avisa). <mark style="background: #FFB86CA6;">Engendra un proceso hijo (`cmd.exe`/`/bin/sh`) colgando del implante</mark> — un árbol de procesos clásico que cualquier EDR correlaciona. Desde la v1.7.2 se pueden manejar varias shells a la vez, pero la regla no cambia: para ejecutar algo puntual, prefiere `execute` (ver [[13 - Ejecución de comandos y OPSEC de shell]]); `shell` solo cuando de verdad necesitas interactividad y asumiendo el ruido.

> [!info]+ Fuentes
> [Sliver Docs — Getting Started](https://sliver.sh/docs?name=Getting+Started) (jobs, `use`, prompts de sesión/beacon, `settings`, resultados en multiplayer); `--rc` ([release v1.6.2](https://github.com/BishopFox/sliver/releases)), multi-shell ([v1.7.2](https://github.com/BishopFox/sliver/releases)), búsqueda en docs ([v1.7.9](https://github.com/BishopFox/sliver/releases)). Consultadas 2026-11-23.
