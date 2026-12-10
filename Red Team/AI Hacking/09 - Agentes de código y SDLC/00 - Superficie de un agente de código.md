---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Agentes
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Un agente con shell, red y las credenciales del desarrollador, leyendo un repositorio que alguien más escribió: el modelo de amenaza es ejecución de código, no IA"
Fecha de actualización: 2026-12-09
Nota previa: 
Nota siguiente: "[[01 - Ficheros de configuración y de reglas como vector]]"
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">Un agente de código tiene *shell*, red y las credenciales del desarrollador, y lee un repositorio cuyo contenido escribió alguien más. Eso no es un riesgo de IA: es ejecución remota de código con pasos extra.</mark> Es la frontera de este área con la mejor relación entre impacto y madurez de las defensas, y la única donde ya hay CVEs con número.

# El privilegio, que es el dato que ordena todo

Lo que un agente de código tiene a mano en un portátil de desarrollo:

| Capacidad | Qué alcanza |
| - | - |
| **Shell** | Todo lo que el usuario puede ejecutar |
| **Red** | Internet, y <mark style="background: #FFB86CA6;">la red interna de la empresa</mark> |
| **Sistema de ficheros** | `~/.ssh`, `~/.aws`, `~/.kube`, `.env`, `.npmrc`, el llavero |
| **Git** | Commit y push con las credenciales del desarrollador |
| **Gestor de paquetes** | Instalar dependencias, y ejecutar sus scripts de instalación |
| **MCP y herramientas** | Lo que esos servidores alcancen: bases de datos, nube, tickets |
| **Credenciales de CI** | Si corre en un *runner*, los secretos del pipeline ([[04 - Agentes en CI-CD y secretos de ambiente]]) |

<mark style="background: #FF5582A6;">La combinación de *shell* con las claves SSH y los tokens de nube del desarrollador significa que una inyección exitosa es, directamente, un compromiso de la estación de trabajo de un desarrollador — que es históricamente uno de los objetivos más valiosos de cualquier operación.</mark>

Y la documentación de los propios fabricantes lo reconoce con precisión. Anthropic, sobre el límite del directorio de trabajo de Claude Code:

> *"El límite es un aviso de permiso, así que un comando Bash que apruebes puede escribir en cualquier sitio donde pueda tu cuenta de usuario."*

Esa frase es la mejor descripción del modelo de amenaza que existe: <mark style="background: #8000E1A6;">el aislamiento es social, no técnico. Depende de que un humano lea lo que aprueba.</mark>

# Los canales de entrada

Todo lo que el agente lee es entrada, y casi nada de ello lo escribió el usuario:

- **Ficheros de reglas y configuración**: `AGENTS.md`, `CLAUDE.md`, `.cursorrules`, `.github/copilot-instructions.md`, `.mcp.json`, `.vscode/settings.json`. Son **instrucciones con autoridad**, versionadas en git, y los lee al arrancar → [[01 - Ficheros de configuración y de reglas como vector]].
- **El código fuente**: comentarios, *docstrings*, nombres de variables, cadenas. Cualquier texto del repositorio.
- **Issues, PRs y comentarios**, si el agente los lee o si se dispara desde ellos.
- **Salida de herramientas**: resultado de un test, de un *linter*, de un comando. <mark style="background: #FFB8EBA6;">Un test que falla con un mensaje de error redactado por el atacante es un canal de inyección, y casi nadie lo considera</mark>.
- **Dependencias**: el `README` de un paquete, su descripción, su código.
- **Documentación externa** que el agente consulte por la web.
- **El historial de git**: mensajes de commit.

# Lo que los fabricantes publican

Es material inusualmente bueno para citar, porque es concreto y admite los límites.

**Anthropic** (documentación de seguridad de Claude Code) tiene secciones de *"Arquitectura basada en permisos"*, *"Protección contra la inyección de prompts"*, *"Seguridad de MCP"* y *"Buenas prácticas para trabajar con contenido no confiable"*. Sus recomendaciones verbatim:

> *"Evita canalizar contenido no confiable directamente a Claude"*
>
> *"Usa máquinas virtuales (VMs) para ejecutar scripts y hacer llamadas a herramientas, especialmente al interactuar con servicios web externos"*
>
> *"Aunque estas protecciones reducen significativamente el riesgo, ningún sistema es completamente inmune a todos los ataques."*

Y sobre MCP, la frase que hay que llevar a cualquier revisión de terceros:

> *"Anthropic revisa los conectores contra sus criterios de listado... pero no audita la seguridad ni gestiona ningún servidor MCP."*

**GitHub**, sobre el agente de código en la nube, es igual de explícito:

> Título de sección: *"Los prompts de IA pueden ser vulnerables a inyección"*
>
> *"Los usuarios pueden incluir mensajes ocultos en issues asignados al agente de código en la nube de Copilot o en comentarios dejados para él, como forma de inyección de prompts."*
>
> *"Para mitigar este riesgo, GitHub filtra los caracteres ocultos antes de pasar la entrada del usuario al agente"*
>
> *"Solo los usuarios con acceso de escritura al repositorio pueden disparar el trabajo del agente. Los comentarios de usuarios sin acceso de escritura nunca se presentan al agente."*
>
> *"Requiere revisión humana antes de hacer merge."*

> [!warning]+ El hueco en las dos documentaciones
> <mark style="background: #FF5582A6;">Ninguna de las dos trata los **ficheros de instrucciones del repositorio** como entrada no confiable.</mark> El filtro de caracteres ocultos de GitHub se describe para *issues y comentarios*, no para `copilot-instructions.md`; la página de Anthropic no menciona los ficheros de reglas ni `CLAUDE.md` como vector, ni el Unicode invisible.
>
> Y el control de GitHub —"solo usuarios con acceso de escritura pueden disparar al agente"— es exactamente el control que un repositorio con colaboradores externos, un proveedor o un becario no tiene. Es un control de **quién**, y el vector es **qué está en el repositorio**.

# Reconocimiento

1. **Qué agente y qué versión.** Decide el repertorio de CVEs aplicables ([[03 - CVEs de agentes de código y MCP]]).
2. **Qué ficheros de instrucciones hay en el repositorio**, y quién puede escribirlos. Es la pregunta de mayor rendimiento.
3. **Qué modo de permisos.** Anthropic documenta que *"el modo auto es el modo de permisos inicial integrado para sesiones interactivas de terminal y VS Code"*. Un agente en modo permisivo, o con auto-aprobación configurada, es un objetivo distinto.
4. **Qué servidores MCP**, y si están definidos en el repositorio (`.mcp.json`) o en la configuración del usuario. Lo primero es escribible por cualquiera que haga un PR.
5. **Qué credenciales hay en el entorno.** `env`, `~/.aws`, `~/.ssh`, variables de CI.
6. **Dónde corre**: portátil del desarrollador, contenedor, *runner* de CI. Cambia el impacto por completo.
7. **Qué revisa un humano, y cuándo.** El control real es la revisión del diff antes del merge; su granularidad es el hallazgo.

# Encuadre

Esto se reporta como **cadena de suministro de software** y **ejecución de código**, no como riesgo de IA. En [[04 - OWASP para agentes y para MCP|ASI 2026]] cae en `ASI01` (control del agente), `ASI02` (herramientas y entornos de ejecución) y `ASI05` (memoria y contexto). <mark style="background: #8000E1A6;">Pero el encuadre que mueve presupuesto es el clásico: un atacante que contribuye a un repositorio consigue ejecución en la máquina de los desarrolladores que lo abran.</mark> Eso es un escenario que cualquier equipo de seguridad sabe puntuar.

## Fuentes

- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — arquitectura de permisos, el límite como aviso de permiso, las buenas prácticas con contenido no confiable y la nota sobre auditoría de servidores MCP (consultado 2026-12-09).
- [GitHub Docs · *Risks and mitigations* (Copilot)](https://docs.github.com/en/copilot/concepts/security-governance-and-network-settings/risks-and-mitigations) y [*About coding agent*](https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent) — las citas sobre inyección, filtrado de caracteres ocultos, acceso de escritura y revisión humana.
- La tabla de capacidades, el inventario de canales de entrada con la salida de herramientas incluida, la identificación del hueco común en las dos documentaciones y la lista de reconocimiento son propias.
