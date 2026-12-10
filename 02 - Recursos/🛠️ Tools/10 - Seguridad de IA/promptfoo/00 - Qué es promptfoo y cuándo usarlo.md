---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El único del ecosistema diseñado para correr en CI, que es lo que hace falta cuando el objetivo cambia solo al actualizar el proveedor su modelo"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Plugins y strategies de promptfoo]]"
Area: "[[promptfoo.base|promptfoo]]"
---

<mark style="background: #ADCCFFA6;">`promptfoo` es un marco de evaluación y *red teaming* de aplicaciones LLM que se ejecuta desde la línea de comandos y está diseñado para vivir en un pipeline de CI.</mark> Esa última parte es la razón de usarlo: en seguridad de IA el objetivo cambia sin que nadie toque el código, porque el proveedor actualiza el modelo.

# Qué resuelve que los demás no

| Herramienta | Qué mide | Dónde encaja |
| - | - | - |
| **`garak`** | El **modelo**, con sondas | Auditoría puntual del modelo |
| **`PyRIT`** | El **ataque como secuencia**, multi-turno | Explotación durante el engagement |
| **`promptfoo`** | La **aplicación**, de forma repetible | <mark style="background: #FFB86CA6;">Regresión continua: el entregable que sobrevive al informe</mark> |
| **`Inspect`** | Evaluación formal reproducible | Informe metodológico |

<mark style="background: #8000E1A6;">La propiedad que lo distingue: un `promptfoo eval` es un comando que devuelve un código de salida, así que se pone en un `pull_request` y falla el build. Las demás herramientas producen informes que alguien tiene que leer.</mark>

Y eso importa por una razón concreta de este dominio: <mark style="background: #FF5582A6;">una configuración segura hoy puede no serlo el mes que viene sin que el cliente cambie nada, porque el proveedor actualizó el modelo</mark>. Es el argumento de [[05 - Arsenal de gestión de un engagement de IA]] y el motivo de dejar la prueba del engagement convertida en regresión.

# Estado verificado

Comprobado contra la API de GitHub el 9 de diciembre de 2026:

- **Licencia MIT**, repositorio [`promptfoo/promptfoo`](https://github.com/promptfoo/promptfoo), 28.191 estrellas, no archivado, último push ese mismo día. Es lo más activo del ecosistema.
- Última versión: **0.127.0** (2 de diciembre de 2026).
- Su propia descripción dice *"Used by OpenAI and Anthropic"*.

> [!important]+ Promptfoo es ahora parte de OpenAI
> El `README` del repositorio lo dice literalmente:
>
> > *"Promptfoo is now part of OpenAI. Promptfoo remains open source and MIT licensed."*
>
> <mark style="background: #FFB8EBA6;">Esto resuelve la espera deliberada que el vault mantenía desde que se anunció la adquisición: la herramienta sigue siendo MIT y de código abierto, y está más activa que nunca.</mark> Pero cambia dos cosas que hay que tener en cuenta en un engagement, y se desarrollan en [[02 - promptfoo en un engagement]]: la pertenencia corporativa y, sobre todo, que **la generación de ataques va a OpenAI por defecto**.

> [!warning]+ Requisito de Node que rompe
> Las notas de la 0.127.0 declaran un cambio incompatible: *"Promptfoo requires Node.js ^22.22.2, ^24.15.0 or >=26."* <mark style="background: #FF5582A6;">En una máquina de engagement con una versión de Node vieja, falla al arrancar.</mark> Es el primer problema que se encuentra y el más fácil de diagnosticar mal.

# Instalación y arranque

```shell-session
$ npm install -g promptfoo
$ # alternativas: brew install promptfoo · pip install promptfoo
$ # o sin instalar nada:
$ npx promptfoo@latest

$ promptfoo init --example getting-started
$ cd getting-started
$ export OPENAI_API_KEY=sk-...
$ promptfoo eval
$ promptfoo view
```

El flujo de *red teaming* es aparte y tiene sus propios subcomandos:

```shell-session
$ promptfoo redteam setup          # abre una interfaz web de configuracion
$ promptfoo redteam init --no-gui  # equivalente sin interfaz, para una maquina sin escritorio
$ promptfoo redteam run            # genera los casos y los ejecuta contra el objetivo
$ promptfoo redteam report         # el informe
```

<mark style="background: #FFB8EBA6;">El `--no-gui` es el que hace falta en un *jump host* o un contenedor; sin él, `setup` intenta abrir un navegador.</mark> La configuración vive en `promptfooconfig.yaml`, y `redteam run` *"generará varios cientos de entradas adversariales"* que guarda en `redteam.yaml` antes de lanzarlas.

# Cuándo NO usarlo

- **Para auditar el modelo en sí**, usa `garak` ([[00 - Qué es garak y cuándo usarlo]]): sus sondas están pensadas para eso.
- **Para una cadena multi-turno** con estado —plantar, forzar compresión, abrir sesión nueva, activar—, usa `PyRIT` ([[02 - Ataques multi-turno con PyRIT]]). `promptfoo` tiene estrategias multi-turno, pero no es un orquestador.
- **Para los canales no textuales** la cobertura es parcial: hay estrategias `audio`, `image` y `video`, pero el trabajo fino de [[07 - Arsenal para ataques multimodales]] sigue siendo manual.
- **Si no puedes mandar los prompts del cliente a un tercero**, lee [[02 - promptfoo en un engagement]] antes de ejecutar nada.

## Fuentes

- [`promptfoo/promptfoo`](https://github.com/promptfoo/promptfoo) — metadatos del repositorio (licencia MIT, estrellas, push, no archivado) y la versión 0.127.0 con su nota de requisito de Node, verificados vía la API de GitHub el 2026-12-09.
- [`README.md` del repositorio](https://raw.githubusercontent.com/promptfoo/promptfoo/main/README.md) — la declaración de pertenencia a OpenAI y los comandos de instalación y arranque, verbatim.
- [promptfoo · *Red team quickstart*](https://www.promptfoo.dev/docs/red-team/quickstart/) — los subcomandos `redteam`, el `--no-gui`, `promptfooconfig.yaml` y la cita sobre los cientos de entradas adversariales.
- La tabla comparativa con las otras tres herramientas, el argumento de la regresión y el apartado de cuándo no usarlo son propios.
