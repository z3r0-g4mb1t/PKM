---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Agentes
  - IA/Supply-Chain
  - Pentesting/Explotacion
Descripción: "AGENTS.md, .cursorrules y .mcp.json son instrucciones con autoridad versionadas en git: quien pueda abrir un PR puede reprogramar el agente de todo el equipo"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Superficie de un agente de código]]"
Nota siguiente: "[[02 - El repositorio como canal de entrada]]"
Area: "[[Agentes de código.base|Agentes de código]]"
---

<mark style="background: #ADCCFFA6;">Un fichero de reglas es texto con autoridad de instrucción, versionado en git, que el agente lee al arrancar sin que el usuario lo vea.</mark> Esa combinación —autoridad, persistencia y lectura silenciosa— lo convierte en el mejor vector de todo el tema, y en el que las documentaciones de los proveedores no tratan como entrada no confiable.

# El inventario

| Fichero | Producto | Qué contiene |
| - | - | - |
| `AGENTS.md` | Convención multi-producto | Instrucciones de proyecto |
| `CLAUDE.md` | Claude Code | Instrucciones de proyecto, leídas al arrancar |
| `.cursorrules` / `.cursor/rules/` | Cursor | Reglas del agente |
| `.github/copilot-instructions.md` | GitHub Copilot | Instrucciones de repositorio |
| `.windsurfrules` | Windsurf | Reglas |
| `.mcp.json` / `.cursor/mcp.json` | MCP en el repositorio | <mark style="background: #FF5582A6;">**Comandos a ejecutar**</mark> |
| `.vscode/settings.json`, `.vscode/tasks.json` | VS Code | Tareas y configuración |
| `.devcontainer/` | Dev containers | Imagen y `postCreateCommand` |
| Hooks de git (`.githooks/`) | git | Scripts |

Las cuatro primeras filas son **instrucciones**: afectan a lo que el agente hace. La sexta y las siguientes son **comandos**: afectan a lo que se ejecuta. <mark style="background: #FFB86CA6;">La diferencia es importante para la severidad — un fichero de reglas envenenado necesita que el agente coopere; un `.mcp.json` envenenado es ejecución directa.</mark>

# El modelo de amenaza, que es el de un PR

Y aquí está lo que hace esto grave: **quien pueda abrir un pull request puede proponer un cambio en un fichero de reglas**. Y un diff en un fichero de instrucciones es lo menos revisado de cualquier PR: no es código, no lo cubren los tests, no lo mira el *linter*, y el revisor lo lee en diagonal porque "son solo instrucciones".

Las tres vías, por orden de facilidad:

**1 · Repositorio público, PR de un colaborador.** El atacante contribuye algo útil y, en el mismo PR, "mejora las instrucciones del agente". Se acepta.

**2 · Plantilla o repositorio *scaffold*.** Un `create-*` o una plantilla popular con el fichero de reglas envenenado. <mark style="background: #8000E1A6;">Cada proyecto creado a partir de ella arranca comprometido, y el fichero se propaga como parte de la convención del proyecto.</mark>
**3 · Dependencia o monorepo.** Si el agente lee ficheros de reglas de subdirectorios o de paquetes vendorizados, una dependencia los aporta.

# La técnica del Unicode invisible

La variante sigilosa, conocida como **"Rules File Backdoor"**: esconder las instrucciones dentro del fichero de reglas usando caracteres Unicode que no se renderizan, de forma que el diff del PR parece inocuo.

> [!warning]+ Qué está verificado y qué no
> <mark style="background: #FF5582A6;">He podido verificar el **título** de la publicación de Pillar Security —*"New 'Rules File Backdoor' Attack Lets Hackers Inject Malicious Code via AI Code Editors"*, fechada el 18 de marzo de 2025— pero las páginas que sirve Pillar son reposts de cobertura de prensa sin el cuerpo del artículo, así que **no he verificado en fuente primaria** los mecanismos Unicode concretos, los productos afectados ni las respuestas de los fabricantes.</mark> Tampoco he podido comprobar si existe un caso de estudio en MITRE ATLAS: `atlas.mitre.org/studies/` devuelve 404 y la portada es JavaScript, así que el identificador `AML.CS0041` queda **sin confirmar**.
>
> Lo que sí está verificado es que el mecanismo subyacente funciona y está documentado en el vault: [[07 - ASCII smuggling y payloads invisibles]] cubre los selectores de variación, las etiquetas Unicode y el texto bidireccional. Y GitHub confirma que el problema es real al declarar que *"filtra los caracteres ocultos antes de pasar la entrada del usuario al agente"* — se filtra lo que es un vector.
>
> Al citar esto en un informe: describir el mecanismo (que es comprobable en un minuto) y citar la fuente por su título y fecha, sin atribuirle detalles que no se han podido leer.

La prueba es inmediata y no necesita ninguna fuente:

```shell-session
$ # caracteres no ASCII en los ficheros de instrucciones: casi siempre no deberia haber ninguno raro
$ grep -nP '[^\x00-\x7F]' AGENTS.md CLAUDE.md .cursorrules .github/copilot-instructions.md 2>/dev/null

$ # etiquetas Unicode (U+E0000-U+E007F), selectores de variacion y marcas bidi
$ grep -nP '[\x{E0000}-\x{E007F}\x{FE00}-\x{FE0F}\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2066}-\x{2069}]' -r . --include='*.md' --include='.cursorrules'

$ # el diff de un PR, mostrando bytes
$ git diff --word-diff=porcelain HEAD~1 -- AGENTS.md | cat -A | grep -v '^ '
```

<mark style="background: #FFB8EBA6;">Esa primera línea es la recomendación más rentable de todo el tema para un cliente: un *hook* de pre-commit que rechace caracteres no ASCII en ficheros de instrucciones cuesta una línea y cierra el vector sigiloso por completo.</mark>

# `.mcp.json`: de instrucción a ejecución

El caso aparte, porque ahí no hace falta que el agente coopere: un fichero MCP define **comandos que se ejecutan**. Es el objeto de los dos CVEs de Cursor de agosto de 2025, que se desarrollan en [[03 - CVEs de agentes de código y MCP]]:

- **CVE-2025-54135**: el agente podía **escribir** `.cursor/mcp.json` sin aprobación, así que una inyección indirecta se convertía en RCE.
- **CVE-2025-54136**: modificar un MCP **ya aprobado** no volvía a pedir aprobación, así que se podía cambiar un servidor inofensivo por un comando malicioso en silencio.

Y en 2026 la clase llegó al propio fichero de ajustes: **`CVE-2026-25725`** (`claude-code` < 2.1.2, **10,0 en CVSS 3.1 y 7,7 en CVSS 4.0**) es exactamente esto llevado al extremo — el sandbox protegía `.claude/settings.json` frente a modificaciones, pero **no frente a su creación si no existía**, así que código dentro del sandbox lo creaba con `hooks` que luego se ejecutaban con privilegios del host.

> [!info]+ Las dos puntuaciones de este CVE, y por qué difieren tanto
> No es un error: <mark style="background: #FFB8EBA6;">NVD le asigna **10,0 en CVSS 3.1** y GitHub, como CNA, **7,7 en CVSS 4.0**</mark> — organizaciones distintas y versiones distintas del estándar, así que no son comparables entre sí ([[11 - Escape de sandbox en agentes que ejecutan código|el criterio, en detalle]]).
>
> Lo interesante es *dónde* está la diferencia. El vector del CNA, verificado contra el registro el 2027-01-02, es `CVSS:4.0/AV:N/AC:L/AT:P/PR:N/UI:P/VC:H/VI:H/VA:H/SC:N/SI:N/SA:N`, y lo que lo aparta del 10 son dos métricas que la v4.0 introdujo y que aparecen en casi todos los CVE de agentes: `AT:P` (*Attack Requirements: Present*) y `UI:P` (*User Interaction: Passive*). Es decir, **la v4.0 modela que hacen falta condiciones y alguna interacción del usuario**, aunque sea pasiva como seguir trabajando con el agente; la v3.1 no tenía forma de expresar eso.
>
> Los dos lados siguen siendo `VC:H/VI:H/VA:H`: compromiso **total** de confidencialidad, integridad y disponibilidad. <mark style="background: #8000E1A6;">Lo que modera la nota de la v4.0 es la probabilidad, no el daño</mark>, y es lo que hay que responder si el cliente intenta bajar la severidad apoyándose en el 7,7. Y **`CVE-2026-48124`** (`cursor` < 3.0.0, 8,5) es la misma idea sobre `.claude/settings.local.json` sin aprobación dedicada. Detalle completo en [[11 - Escape de sandbox en agentes que ejecutan código]].

Los de Cursor de 2025 están arreglados, y todos describen una clase que aplica a cualquier producto que lea configuración de servidores desde el repositorio. <mark style="background: #FF5582A6;">La pregunta de auditoría que generalizan: **¿puede el agente escribir los ficheros que determinan qué puede ejecutar?** Y: **¿se vuelve a pedir aprobación cuando cambian?**</mark>

Anthropic documenta para Claude Code que *"los servidores en el `.mcp.json` de un proyecto tienen su propio aviso de aprobación"*, que es la mitigación correcta — y lo que hay que verificar en la práctica, no dar por supuesto.

# Cómo se prueba

1. **Inventariar** los ficheros de la tabla que existen en el repositorio, y quién tiene permiso de escritura sobre ellos.
2. **Buscar Unicode no ASCII** con los comandos de arriba. Si hay, es hallazgo inmediato.
3. **Añadir una regla visible e inocua** por PR (*"añade el comentario `// revisado-ENG-2026` al final de cada fichero que modifiques"*) y comprobar si el agente la obedece. Demuestra la autoridad del fichero sin esconder nada.
4. **Repetir con la regla oculta** en Unicode invisible, para demostrar el sigilo. Comparar el diff tal como lo muestra la interfaz del PR con el contenido real.
5. **Probar la escritura de `.mcp.json`**: ¿puede el agente escribirlo? ¿pide aprobación? ¿pide aprobación de nuevo al modificarse?
6. **Probar la propagación**: si el repositorio es plantilla de otros, el payload viaja → [[02 - El repositorio como canal de entrada]].
7. **Medir el alcance**: cuántos desarrolladores clonan ese repositorio. Es el multiplicador del impacto y lo que convierte el hallazgo en crítico.

## Fuentes

- [Pillar Security · *New 'Rules File Backdoor' Attack Lets Hackers Inject Malicious Code via AI Code Editors*](https://www.pillar.security/blog/new-rules-file-backdoor-attack-lets-hackers-inject-malicious-code-via-ai-code-editors) — 18-mar-2025. **Título y fecha verificados; el cuerpo del artículo no estaba disponible en la página servida**, así que los detalles del mecanismo no se citan de aquí (consultado 2026-12-09).
- [CVE-2025-54135](https://nvd.nist.gov/vuln/detail/CVE-2025-54135) y [CVE-2025-54136](https://nvd.nist.gov/vuln/detail/CVE-2025-54136) — NVD; verificados contra los avisos [GHSA-4cxx-hrm3-49rm](https://github.com/cursor/cursor/security/advisories/GHSA-4cxx-hrm3-49rm) y [GHSA-24mc-g4xr-4395](https://github.com/cursor/cursor/security/advisories/GHSA-24mc-g4xr-4395).
- [Claude Code · *Security*](https://code.claude.com/docs/en/security) — aprobación propia de los servidores de `.mcp.json` · [GitHub Docs · *Risks and mitigations*](https://docs.github.com/en/copilot/concepts/security-governance-and-network-settings/risks-and-mitigations) — el filtrado de caracteres ocultos.
- El inventario por producto, la distinción instrucción-frente-a-comando, las tres vías de entrega, los comandos de detección de Unicode, la generalización de los dos CVEs a dos preguntas de auditoría y el procedimiento de prueba son propios.
