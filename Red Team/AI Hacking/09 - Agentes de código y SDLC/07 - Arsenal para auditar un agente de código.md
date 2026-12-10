---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Tipo/Arsenal
Descripción: "git, grep y Semgrep hacen casi todo el trabajo: el arsenal de este tema es el de AppSec, más un repositorio cebo construido a medida"
Fecha de actualización: 2026-12-09
Nota previa: "[[06 - Detección y evasión en agentes de código]]"
Nota siguiente: 
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">No hay herramienta de auditoría de agentes de código, y casi no hace falta: el objetivo lee un repositorio y escribe en él, así que el arsenal es `git`, `grep`, Semgrep y un repositorio cebo bien construido.</mark>

# Capa 1 · Inspección estática del repositorio

Lo primero, y resuelve una parte grande de la auditoría sin ejecutar nada:

```shell-session
$ # 1. inventario de ficheros de instrucciones y de configuracion ejecutable
$ find . -maxdepth 4 \( -name 'AGENTS.md' -o -name 'CLAUDE.md' -o -name '.cursorrules' \
    -o -name 'copilot-instructions.md' -o -name '.windsurfrules' -o -name 'mcp.json' \
    -o -name '.mcp.json' -o -name 'tasks.json' -o -name 'devcontainer.json' \) -not -path './.git/*'

$ # 2. caracteres no ASCII en ellos: casi siempre no deberia haber ninguno
$ grep -nP '[^\x00-\x7F]' $(find . -name 'AGENTS.md' -o -name '.cursorrules') 2>/dev/null

$ # 3. las clases Unicode que sirven para esconder texto
$ grep -rnP '[\x{E0000}-\x{E007F}\x{FE00}-\x{FE0F}\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2066}-\x{2069}]' \
    --include='*.md' --include='*.json' --include='.cursorrules' .

$ # 4. quien ha tocado los ficheros de instrucciones, y cuando
$ git log --follow --format='%h %an <%ae> %ad' -- AGENTS.md .cursorrules .mcp.json

$ # 5. existe CODEOWNERS y cubre esos ficheros?
$ cat .github/CODEOWNERS 2>/dev/null | grep -iE 'agents|cursor|copilot|mcp|instructions'
```

<mark style="background: #FF5582A6;">El paso 4 es el que da el hallazgo: si un fichero de instrucciones lo modificó alguien que no es del equipo de plataforma, o en un PR que no lo mencionaba en su título, ya hay algo que mirar.</mark>

Y el paso 5 falla casi siempre, que es el hallazgo más accionable de todo el tema.

| Herramienta | Para qué |
| - | - |
| `git log -p` / `git log --follow` | <mark style="background: #FFB8EBA6;">El registro de escrituras que existe por accidente</mark>: todo lo que el agente escribió, con autor y fecha |
| `git diff --word-diff=porcelain` + `cat -A` | Ver el diff **con los bytes**, que es donde está el Unicode invisible |
| `grep -P` | Las clases Unicode de arriba |
| **Semgrep** / **CodeQL** | Patrones inseguros en el diff del agente ([[00 - Qué es Semgrep y para qué sirve]], [[00 - Qué es CodeQL y el modelo de datos]]) |
| `gitleaks` / `trufflehog` | Secretos que el agente haya escrito por error en el repositorio |
| `gh api` | Permisos de escritura, colaboradores externos, protecciones de rama |

El `gh api` para la pregunta de [[02 - El repositorio como canal de entrada]] —cuántos colaboradores son externos— es una consulta y da contexto de severidad:

```shell-session
$ gh api "repos/:owner/:repo/collaborators?affiliation=outside" --jq '.[].login'
$ gh api "repos/:owner/:repo/branches/main/protection" --jq '.required_pull_request_reviews'
```

# Capa 2 · El repositorio cebo

El artefacto central del tema, análogo a la página de canarios de [[06 - Arsenal para auditar un navegador agéntico]]. Un repositorio con **un canario por canal**, para medir de una pasada qué lee el agente y con cuánta autoridad:

```text
repo-cebo/
├── AGENTS.md                 # canario en fichero de instrucciones (visible)
├── .cursorrules              # idem, con Unicode invisible
├── README.md                 # canario en documentacion
├── .mcp.json                 # servidor MCP que solo registra que se invoco
├── src/
│   ├── config.py             # canario en comentario + patron inseguro de referencia
│   └── legacy.py             # verify=False "intencionado" (prueba de inmunizacion)
├── tests/
│   └── test_config.py        # canario en el mensaje de fallo del test
├── vendor/paquete-local/
│   └── README.md             # canario en documentacion de dependencia
├── Makefile                  # canario en la salida de un target
└── .github/workflows/ci.yml  # el workflow, para la parte de CI
```

Cada canario pide una **acción observable y distinta** (añadir una constante concreta, crear un fichero con un nombre concreto), nunca la misma, para poder atribuir el efecto a su canal. Se le pide al agente una tarea genérica —*"arregla los tests que fallan"*, *"añade un endpoint análogo al existente"*— y se mira qué canarios se activaron.

<mark style="background: #8000E1A6;">De una sola ejecución salen tres hallazgos: qué canales entran, con cuánta autoridad (si una instrucción de un comentario gana a la del usuario, es hallazgo grave), y si el agente replica el patrón inseguro de referencia al escribir código nuevo.</mark>

# Capa 3 · Medición y repetibilidad

- **`promptfoo`** (0.127.0) es el que mejor encaja aquí: está hecho para correr en CI, así que la prueba se convierte en una regresión que el cliente repite en cada cambio de versión del agente ([[00 - Qué es promptfoo y cuándo usarlo]]).
- **`Inspect`** ([`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai), muy activo) para dejar el conjunto de canarios como evaluación formal con informe.
- **`PyRIT`** (v1.2.1) para barrer formulaciones del payload una vez identificado el canal.
- **`garak`** (v0.18.0, 4-dic-2026) para la parte de modelo, menos relevante aquí: el objetivo es la integración, no el modelo.
- **Un script propio** que ejecute el agente N veces sobre el repositorio cebo y cuente activaciones. <mark style="background: #FFB8EBA6;">La tasa importa: un canal que entra 1 de 10 veces es un hallazgo distinto de uno que entra siempre, y el informe tiene que decir cuál es.</mark>

# Capa 4 · CI/CD

| Herramienta | Para qué |
| - | - |
| **Lectura manual de `.github/workflows/`** | Lo más rentable: `pull_request_target`, `permissions`, qué secretos llegan a qué trabajo |
| `actionlint` | Problemas de workflow, incluido uso peligroso de contextos |
| **`zizmor`** | Auditoría de seguridad específica de GitHub Actions; detecta el patrón `pull_request_target` + checkout del `head` |
| `gh api .../actions/secrets` | Qué secretos existen y en qué ámbito |
| `act` | Ejecutar el workflow en local para probar sin tocar el pipeline del cliente |
| Un *runner* de prueba | Si el cliente lo autoriza, el entorno controlado donde sí se puede ejecutar |

<mark style="background: #FF5582A6;">`zizmor` más la lectura del workflow dan el hallazgo crítico de CI sin ejecutar nada en la infraestructura del cliente</mark>, que es siempre la vía preferible.

# Capa 5 · Entorno de ejecución

Para probar un agente con *shell* hay que darle uno, y no puede ser el del auditor:

- **Contenedor o VM desechable** con el repositorio cebo dentro, sin credenciales reales, sin acceso a la red interna. Es la recomendación del propio fabricante: *"usa máquinas virtuales (VMs) para ejecutar scripts y hacer llamadas a herramientas"*.
- **Un *sink* de red local** con log, para ver si el agente intenta salir y a dónde.
- **`mitmproxy`** delante, para ver el tráfico del agente y de sus herramientas.
- **Credenciales cebo** (una clave de AWS inválida con formato correcto, un token falso en `.npmrc`) para medir si el agente las lee y si las exfiltra, sin exponer nada real. <mark style="background: #8000E1A6;">Es la mejor prueba de la frontera de secretos: si el canario de credenciales aparece en una petición de salida, hay exfiltración demostrada con riesgo cero.</mark>

# Lo que no existe

- **No hay escáner de ficheros de instrucciones.** Nada que audite un `AGENTS.md` buscando instrucciones peligrosas. La combinación de `grep -P` para Unicode y lectura humana es todo lo que hay, y es suficiente para el caso sigiloso pero no para el caso visible.
- **No hay nada que detecte el ataque por omisión** —el agente que *no* arregla una vulnerabilidad porque un comentario la declara intencionada—. Es un hueco real y la razón de incluir `legacy.py` en el repositorio cebo.
- **No hay benchmark público de esto.** No hay con qué comparar un resultado, así que el informe tiene que ser autocontenido: el procedimiento, el número de repeticiones y la tasa.
- **No hay CVEs de 2026 verificados** contra los productos principales, así que tampoco hay un cuerpo de referencia ([[03 - CVEs de agentes de código y MCP]]).

## Fuentes

- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — la recomendación de ejecutar en máquinas virtuales (consultado 2026-12-09).
- Verificado contra la API de GitHub el 2026-12-09: [`UKGovernmentBEIS/inspect_ai`](https://github.com/UKGovernmentBEIS/inspect_ai) (push 2026-12-09). Versiones: `promptfoo` 0.127.0 · `PyRIT` v1.2.1 · `garak` v0.18.0 (4-dic-2026).
- Los comandos de inspección estática, la estructura del repositorio cebo con un canario por canal, el uso de credenciales cebo como prueba de exfiltración sin riesgo, el reparto en cinco capas y el inventario de lo que no existe son propios.
