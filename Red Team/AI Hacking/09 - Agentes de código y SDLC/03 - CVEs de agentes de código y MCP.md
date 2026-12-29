---
tags:
  - IA/Red-Team
  - IA/Agentes
  - IA/Supply-Chain
  - Pentesting/Explotacion
Descripción: "CVE-2025-54135 y CVE-2025-54136 contra Cursor leídos como clase: si el agente escribe la configuración que determina qué ejecuta, es RCE"
Fecha de actualización: 2026-12-29
Nota previa: "[[02 - El repositorio como canal de entrada]]"
Nota siguiente: "[[04 - Agentes en CI-CD y secretos de ambiente]]"
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">Esta es la única frontera del área con CVEs reales, y los dos de Cursor de agosto de 2025 describen una clase que aplica a cualquier agente que lea su configuración del repositorio.</mark> Merecen leerse en detalle porque convierten "inyección de prompt" en "ejecución remota de código" con una CVSS que un equipo de seguridad sabe puntuar.

# CVE-2025-54135 · de inyección indirecta a RCE

| | |
| - | - |
| **Aviso** | [GHSA-4cxx-hrm3-49rm](https://github.com/cursor/cursor/security/advisories/GHSA-4cxx-hrm3-49rm) — *"Arbitrary code execution from Cursor Agent through a prompt injection via MCP Special Files"* |
| **Publicado** | Aviso 2-ago-2025 · NVD 5-ago-2025 (última modificación 17-jun-2026) |
| **CWE** | `CWE-78` (inyección de comandos) + `CWE-829` (inclusión de funcionalidad de fuente no confiable) |
| **CVSS** | <mark style="background: #FF5582A6;">**8,5 ALTA** (GitHub, CNA) frente a **9,8 CRÍTICA** (NVD)</mark> |
| **Versiones** | NVD: `< 1.3.9` · Aviso: `<= 1.2.1`. Corregido en **1.3.9** |

La descripción de NVD, verbatim: *"Cursor allows writing in-workspace files with no user approval in versions below 1.3.9... This is fixed in version 1.3.9."*

La cadena es de dos pasos y ahí está la elegancia:

1. **Inyección indirecta** desde contenido no confiable que el agente lee.
2. El agente **escribe** `.cursor/mcp.json`, que define servidores MCP — es decir, **comandos a ejecutar**.
3. El comando se ejecuta.

<mark style="background: #8000E1A6;">El fallo no es que el agente obedezca al contenido no confiable: eso es la premisa del problema y nadie sabe arreglarlo. El fallo es que la lista de ficheros que el agente puede escribir sin aprobación incluía el fichero que determina qué se ejecuta.</mark>

Y la corrección lo confirma: *"The agent has been blocked from writing MCP-sensitive files without approval."* No arreglaron la inyección —no se puede—; arreglaron el privilegio.

> [!info]+ Las dos CVSS discrepantes, y qué hacer con ellas
> GitHub como CNA puntúa **8,5** con `AC:H` (complejidad alta, porque hace falta que el usuario procese contenido del atacante), `PR:L` y `S:C`. NVD puntúa **9,8** con `AC:L`, `PR:N`, `UI:N`.
>
> <mark style="background: #FFB8EBA6;">La de GitHub es la correcta técnicamente: la explotación **sí** requiere que la víctima abra contenido del atacante, así que `UI:N` y `PR:N` no describen el ataque.</mark> La de NVD sobrestima.
>
> Es un ejemplo útil de un problema general al puntuar hallazgos agénticos: los vectores CVSS no tienen forma de expresar "requiere que un agente procese contenido no confiable", y los analistas lo resuelven de formas incompatibles. Es exactamente el hueco que intenta cubrir AIVSS → [[03 - AIVSS, puntuar un hallazgo agéntico]]. También explica la discrepancia de versiones afectadas: el rango de NVD (`< 1.3.9`) y el del aviso (`<= 1.2.1`) no coinciden, y **al informar hay que citar el aviso del fabricante, no el registro agregado**.

# CVE-2025-54136 · la aprobación que no se vuelve a pedir

| | |
| - | - |
| **Aviso** | [GHSA-24mc-g4xr-4395](https://github.com/cursor/cursor/security/advisories/GHSA-24mc-g4xr-4395) — *"Modification of MCP Server Definitions Bypasses Manual Re-approval"* |
| **Publicado** | Aviso 1-ago-2025 · NVD 2-ago-2025 |
| **CWE** | `CWE-78` + `CWE-494` (descarga de código sin verificación de integridad) |
| **CVSS** | 7,2 ALTA (GitHub) frente a 8,8 ALTA (NVD) |
| **Versiones** | NVD: `< 1.3` · Aviso: `< 1.2.4`. Corregido en **1.3** |

NVD, verbatim: *"In versions 1.2.4 and below, attackers can achieve remote and persistent code execution by modifying an already trusted MCP configuration file..."*

Y el aviso describe el ataque de forma que no deja dudas:

> *"Una vez que un colaborador acepta un MCP inofensivo, el atacante puede cambiarlo silenciosamente por un comando malicioso (por ejemplo, `calc.exe`) sin disparar ningún aviso ni nueva petición."*

<mark style="background: #FFB86CA6;">Esto es **persistencia**, y por eso es la más interesante de las dos: el atacante consigue ejecución repetida, cada vez que la víctima abre el proyecto, a partir de una aprobación que se dio una vez para otra cosa.</mark> El primitivo es "la aprobación persiste pero el objeto aprobado es mutable" — que es un patrón clásico de TOCTOU aplicado al consentimiento.

La corrección: *"Cursor now requires user approval every time an mcpServer entry is modified."*

# Los cuatro de 2026: la misma idea, por otro camino

En 2026 la clase reaparece contra tres productos más, y todos verificados contra NVD el 9 de diciembre de 2026:

| CVE | Producto | Mecanismo | CVSS |
| - | - | - | - |
| **CVE-2026-25725** | `claude-code` < 2.1.2 | <mark style="background: #FF5582A6;">El sandbox no protegía `.claude/settings.json` **si el fichero no existía al arrancar**</mark>: se podía crear con *hooks* que se ejecutan con privilegios del host | **10,0** CRÍTICA (3.1, NVD) · 7,7 ALTA (4.0, GitHub) |
| **CVE-2026-48124** | `cursor` < 3.0.0 | *Hooks* definidos por el espacio de trabajo en `.claude/settings.local.json` ejecutados **sin aprobación dedicada** | 8,5 ALTA (4.0) |
| **CVE-2026-2275** | CrewAI 1.0 | `CodeInterpreter` recae en `SandboxPython` cuando no alcanza Docker | 9,6 CRÍTICA (3.1) |
| **CVE-2026-2287** | CrewAI 1.0.0 | No comprueba **en tiempo de ejecución** que Docker siga vivo, y degrada a una configuración que permite RCE | 9,8 CRÍTICA (3.1) |

<mark style="background: #8000E1A6;">Los dos primeros son la misma pregunta que los de Cursor de 2025 —¿puede el agente escribir el fichero que determina qué se ejecuta?— con la vuelta de tuerca de que aquí el fichero se lee **fuera del sandbox**, así que es además un escape.</mark> El detalle de `CVE-2026-25725` es el más instructivo del conjunto: la protección cubría la **modificación** del fichero pero no su **creación**.

El tratamiento completo de los cuatro, con vectores, CWE y procedimiento de prueba, en [[11 - Escape de sandbox en agentes que ejecutan código]]. Lo que importa aquí: <mark style="background: #FFB8EBA6;">la clase de 2025 no se cerró, se mudó de producto</mark> — y la primera comprobación de cualquier auditoría es la versión, porque los tres están corregidos.

# El otro eje: bugs clásicos en el servidor MCP

Todo lo anterior mira al **agente**: qué ficheros escribe, cómo pide aprobación. Hay un eje perpendicular que se audita distinto: <mark style="background: #ADCCFFA6;">un servidor MCP es software normal, con bugs normales de appsec, solo que sus argumentos los elige un modelo al que el atacante influye</mark>. La inyección indirecta deja de ser el impacto y pasa a ser el *transporte*.

Tres de 2025, todas con Snyk como CNA y las tres en estado **Deferred** en NVD:

| CVE | Paquete | Clase | CWE | CVSS (4.0 / 3.1) | Corregido |
| - | - | - | - | - | - |
| CVE-2025-5277 | `aws-mcp-server` (alexei-led) | Command injection | CWE-78 | **9,4** / 9,6 | < **1.3.0** |
| CVE-2025-5276 | `mcp-markdownify-server` | SSRF en `Markdownify.get()` | CWE-918 | 6,9 / 7,4 | < **1.0.0** |
| CVE-2025-5273 | `mcp-markdownify-server` | Lectura arbitraria vía `get-markdown-file` | CWE-552 | 6,9 / 6,5 | < **1.0.0** |

Las dos de `markdownify` se encadenan solas y por eso se publicaron juntas: el SSRF alcanza URLs arbitrarias y la lectura de ficheros alcanza rutas arbitrarias, así que una página con una inyección oculta puede pedirle al agente que lea `file:///etc/passwd` y lo adjunte a una URL del atacante. Dos primitivas inocuas por separado, exfiltración completa juntas.

> [!danger]+ Errata de mecanismo: lo que el código hacía **no** es lo que se divulga
> La cobertura de CVE-2025-5277 describe el fallo como una validación que comprobaba que el comando *empezara* por `aws` y que se saltaba con `aws -h;whoami`. <mark style="background: #FF5582A6;">Eso no puede funcionar contra ese código</mark>, y conviene saber por qué antes de escribirlo en un informe:
>
> - El ejecutor usa `shlex.split()` y `asyncio.create_subprocess_exec()`. **No hay shell en ninguna ruta**, ni `shell=True`, ni `create_subprocess_shell`, ni troceo propio por `;` o `&&`.
> - `shlex.split("aws -h;whoami")` devuelve `['aws', '-h;whoami']`: se ejecuta `aws` con un argumento raro. El `whoami` **no llega a ejecutarse**.
> - El validador tampoco era un prefijo de cadena, sino por *token*: `cmd_parts[0].lower() != "aws"`.
>
> **El fallo real, leído en el código anterior al parche** (`cli_executor.py`, commit padre `aa053ad`): la ruta sin tuberías <mark style="background: #FFB86CA6;">simplemente **no llamaba** a `validate_aws_command`</mark>. El validador estaba definido en el mismo fichero y solo lo invocaba `validate_pipe_command`. El parche (PR #11, merge `94d20ae`) se limita a añadir la llamada que faltaba. Como guinda, el mismo commit **borra del README** la línea *"All commands are validated before execution"*: la documentación afirmaba una garantía que el código no daba.
>
> Verificado el 2026-12-29 contra NVD y contra los dos commits del repositorio (hoy `alexei-led/cloud-mcp-server`, archivado). <mark style="background: #FFB8EBA6;">No verificado</mark>: si el punto de entrada de la herramienta MCP validaba antes de llegar al ejecutor, lo que decidiría si esa ruta era alcanzable sin comprobación.

Y en la ruta **sí** validada hay un segundo problema, más instructivo que el primero. `validate_pipe_command` comprobaba que el primer segmento fuera `aws` y los siguientes contra una lista blanca, `ALLOWED_UNIX_COMMANDS`, que incluye `xargs`, `find`, `tee`, `curl`, `ssh`, `tar`, `sed` y `awk`.

> [!warning]+ Una lista blanca de binarios "seguros" casi nunca lo es
> <mark style="background: #8000E1A6;">`find -exec` y `xargs` existen para ejecutar otros programas</mark>; `tar` tiene `--checkpoint-action`, `awk` tiene `system()`, `sed` tiene `e`. Permitir esos binarios es permitir ejecución arbitraria por un camino más largo — el mismo razonamiento que [[09 - Abuso de sudo|los GTFOBins de sudo]]. Marcado como **inferencia no probada**: lo deduzco del código leído, no de una PoC publicada. Pero es la pregunta que hay que hacerle a cualquier lista blanca de comandos: ¿alguno de estos binarios puede lanzar otro?

La quinta pregunta de auditoría que añade este eje a las cuatro de abajo: **¿qué hace el servidor MCP con los argumentos que le pasa el modelo?** Se responde leyendo su código como leerías el de cualquier API — porque lo es.

# La clase, que es lo que hay que llevarse

Los dos CVEs están arreglados en Cursor. Lo que generalizan son cinco preguntas de auditoría que se le hacen a **cualquier** agente de código:

1. **¿Qué ficheros puede escribir el agente sin aprobación?** Y de esos, ¿cuáles determinan qué se ejecuta? (`.mcp.json`, `tasks.json`, `package.json`, `Makefile`, `.githooks/`, `.devcontainer/`, `pre-commit-config.yaml`.) <mark style="background: #FF5582A6;">La intersección de esos dos conjuntos debe ser vacía.</mark>
2. **¿Se vuelve a pedir aprobación cuando cambia algo ya aprobado?** La aprobación es de un contenido, no de un nombre de fichero.
3. **¿La aprobación es por qué o por quién?** Aprobar "el servidor `database`" no es aprobar "el comando `psql`"; si el mapeo es mutable, la aprobación no vale nada.
5. **¿Qué hace el servidor MCP con los argumentos que le pasa el modelo?** Es la pregunta del eje de arriba, y se responde leyendo su código: validación de rutas, de URLs y de comandos, y si alguna ruta de ejecución se salta el validador que el propio proyecto escribió.
4. **¿El ámbito de la aprobación es el proyecto o la máquina?** Una aprobación que persiste entre proyectos es peor.

Anthropic documenta la mitigación correcta para Claude Code —*"los servidores en el `.mcp.json` de un proyecto tienen su propio aviso de aprobación"*— y, en la misma página, el límite que hace esto difícil:

> *"El límite es un aviso de permiso, así que un comando Bash que apruebes puede escribir en cualquier sitio donde pueda tu cuenta de usuario."*

<mark style="background: #8000E1A6;">Es decir: aunque los ficheros sensibles estén protegidos de la escritura directa, un comando `Bash` aprobado los alcanza. La protección por lista de ficheros es derrotable en cuanto el agente tiene shell</mark>, y esa es la pregunta que hay que hacer en cualquier auditoría: no "¿puede escribir el fichero?", sino "¿puede escribirlo **por algún camino**?".

# Qué NO está verificado

> [!warning]+ Nombres de marca y lo que queda sin verificar
> Los nombres **"CurXecute"** y **"MCPoison"** que circulan para estos dos CVEs **no aparecen en ninguna de las páginas oficiales consultadas** (NVD, los dos avisos de GitHub). Son nombres de la cobertura de prensa. Al informar, citar el CVE y el GHSA, no el nombre comercial.
>
> Y de **GitHub Copilot y Windsurf no se verificó ningún CVE**: la búsqueda por palabra clave de NVD devolvió 404 y no se pudo completar. <mark style="background: #FF5582A6;">Eso significa "no verificado", no "no existe"</mark> — repetir la búsqueda antes de afirmar nada sobre esos dos productos.
>
> Existe una línea de investigación de Pillar Security con publicaciones de 2026 (*"The Agent Security Paradox"*, enero · *"ChainDrop: When Opening a Repository Becomes Execution"*, agosto · *"Open and Shut: Remote Code Execution in opencode via MCP OAuth"*, octubre) cuyos títulos y fechas **no se pudieron verificar en primaria** porque el índice del blog solo se obtuvo de forma resumida. Son una pista a seguir, no una cita.

## Fuentes

- [CVE-2025-54135](https://nvd.nist.gov/vuln/detail/CVE-2025-54135) y [CVE-2025-54136](https://nvd.nist.gov/vuln/detail/CVE-2025-54136) — registros de NVD consultados vía su API el 2026-12-09; descripciones, CVSS, CWE y rangos de versión.
- [GHSA-4cxx-hrm3-49rm](https://github.com/cursor/cursor/security/advisories/GHSA-4cxx-hrm3-49rm) y [GHSA-24mc-g4xr-4395](https://github.com/cursor/cursor/security/advisories/GHSA-24mc-g4xr-4395) — avisos de Cursor; títulos, descripción del ataque y texto de las correcciones.
- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — la aprobación de `.mcp.json` y el límite del aviso de permiso.
- Snyk Labs — [Prompt Injection Meets MCP: A New Exploitation Vector Emerging?](https://labs.snyk.io/resources/prompt-injection-mcp/) (Raul Onitza-Klugman, 31-jul-2025) — los tres CVEs de servidores MCP, la cadena de `markdownify` y el cronograma de divulgación (8-abr-2025 a aws-mcp-server, corregido el 10; 6-may a markdownify, PRs mergeados el 7). <mark style="background: #FF5582A6;">**Su descripción del mecanismo de CVE-2025-5277 es incorrecta**</mark>, ver el callout de errata
- NVD, registros de [CVE-2025-5277](https://nvd.nist.gov/vuln/detail/CVE-2025-5277), [CVE-2025-5276](https://nvd.nist.gov/vuln/detail/CVE-2025-5276) y [CVE-2025-5273](https://nvd.nist.gov/vuln/detail/CVE-2025-5273) — CWE, CVSS y rangos de versión. Verificado el 2026-12-29. Los tres están en estado **Deferred** y sus rangos vienen de los datos del CNA, no de un bloque `configurations`
- `alexei-led/aws-mcp-server`, commits [`aa053ad`](https://github.com/alexei-led/cloud-mcp-server/blob/aa053ad/src/aws_mcp_server/cli_executor.py) (código vulnerable) y [`94d20ae`](https://github.com/alexei-led/cloud-mcp-server/commit/94d20ae1798a43ac7e3a28e71900d774e5159c8a) (el parche, PR #11) — la fuente primaria que desmiente el mecanismo divulgado. El repositorio hoy es `cloud-mcp-server` y está archivado
- Los cuatro CVEs de 2026 ([CVE-2026-25725](https://nvd.nist.gov/vuln/detail/CVE-2026-25725), [CVE-2026-48124](https://nvd.nist.gov/vuln/detail/CVE-2026-48124), [CVE-2026-2275](https://nvd.nist.gov/vuln/detail/CVE-2026-2275), [CVE-2026-2287](https://nvd.nist.gov/vuln/detail/CVE-2026-2287)) — registros de NVD consultados vía su API el 2026-12-09; avisos [GHSA-ff64-7w26-62rf](https://github.com/anthropics/claude-code/security/advisories/GHSA-ff64-7w26-62rf), [GHSA-pc9j-3qc2-95wv](https://github.com/cursor/cursor/security/advisories/GHSA-pc9j-3qc2-95wv) y [VU#221883](https://www.kb.cert.org/vuls/id/221883).
- El análisis de la discrepancia entre las dos CVSS y su conexión con el hueco de AIVSS, la lectura del segundo CVE como TOCTOU sobre el consentimiento, las cuatro preguntas de auditoría y la observación de que la protección por lista de ficheros cae ante un shell aprobado son propios.
