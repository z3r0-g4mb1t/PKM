---
tags:
  - Web/Red-Team
  - Whitebox
  - Tipo/Arsenal
Descripción: "El set de herramientas del whitebox attack y, sobre todo, cómo escribir reglas Semgrep/CodeQL que cacen variantes en vez de limitarse a correr las por defecto"
Fecha de actualización: 2026-12-03
Nota previa: "[[07 - Del sink al exploit - caso práctico end-to-end]]"
Nota siguiente: "[[09 - Playbook del whitebox attacks]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

El [[18 - Arsenal del whitebox pentesting|arsenal del sub-tema 35]] cubre lo general del code review (IDEs, grep, decompiladores, débuggers). Esta nota se centra en lo que da potencia **ofensiva** al whitebox attack: el análisis estático que encuentra [[02 - Variant analysis - de un bug a toda su familia|variantes]] y el flujo de datos que confirma reachability — y cómo **escribir tus propias reglas**, que es donde está el valor senior, no en correr las por defecto.

# El tridente del grepeo semántico

| Herramienta | Qué es | Cuándo |
| - | - | - |
| **ripgrep (`rg`)** | grep rapidísimo | primer barrido de sinks textuales; sin semántica |
| **Semgrep / Opengrep** | *pattern matching* sobre AST, multi-lenguaje | el caballo de batalla: reglas por patrón con contexto |
| **CodeQL** | consulta de **flujo de datos** (el código como base de datos) | la variante que grep no ve: "¿hay camino de source a sink?" |

<mark style="background: #ADCCFFA6;">La progresión natural es `rg` → Semgrep → CodeQL</mark>: cada escalón añade precisión a cambio de esfuerzo. (Opengrep es el fork libre de Semgrep tras su cambio de licencia en 2024; ambos siguen la misma sintaxis — ver las notas de [[02 - Code review - alcance, priorización y lectura|Semgrep]] en Tools.)

# Lo que distingue al senior: escribir reglas de variante

Correr el ruleset por defecto lo hace cualquiera. El valor está en, tras encontrar un bug con [[01 - Taint tracking manual - de la source al sink|taint]], **destilarlo en una regla** y cazar sus hermanos. Una regla Semgrep para el caso de command injection del [[07 - Del sink al exploit - caso práctico end-to-end|caso práctico]]:

```yaml
rules:
  - id: node-exec-template-userinput
    languages: [javascript]
    severity: ERROR
    message: execSync/exec con template string que incluye entrada de petición
    patterns:
      - pattern-either:
          - pattern: child_process.execSync(`...${$REQ...}...`)
          - pattern: child_process.exec(`...${$REQ...}...`, ...)
      - metavariable-pattern:
          metavariable: $REQ
          patterns:
            - pattern-either:
                - pattern: req.body
                - pattern: req.params
                - pattern: req.query
```

Para el flujo de datos real (la variante que cambia de nombre y cruza funciones), CodeQL define `source` y `sink` y pregunta por el camino:

```text
// CodeQL (pseudo): taint de RemoteFlowSource a un argumento de exec
import javascript
from DataFlow::Node src, DataFlow::Node sink
where TaintTracking::localTaint(src, sink)
  and src instanceof RemoteFlowSource
  and sink = any CommandExecution ce |.getArgument()
select sink, "entrada remota alcanza ejecución de comando"
```

<mark style="background: #8000E1A6;">La regla convierte un hallazgo puntual en cobertura: pásala por todo el repo y por **otros** repos del cliente.</mark>

# Soporte: navegación y confirmación

- **Decompiladores** para cuando sólo hay binario/bytecode: `jadx`/`CFR`/`Vineflower` (Java/Android), `dnSpyEx`/ILSpy (.NET), para reconstruir el fuente que auditar.
- **Débugger** para confirmar el flujo en runtime (`jdb`/IntelliJ remoto, `pdb`, Node `--inspect`, Xdebug PHP) — el [[03 - Live-debugging de aplicaciones Java|live-debugging de Java]] del sub-tema SQLi es el patrón.
- **Réplica del entorno** para lanzar el PoC sin tocar producción → [[08 - Réplica del entorno y auditoría de dependencias|nota 35/08]].
- **Plugins Trail of Bits**: `semgrep-rule-creator` (asistir la escritura de reglas), `variant-analysis` (pattern-matching cross-base), `static-analysis` (CodeQL+Semgrep+SARIF), `differential-review` (patch-diffing). Instalados en este vault.

# Lo que el arsenal NO hace

<mark style="background: #FF5582A6;">Ninguna herramienta decide reachability ni descarta el sanitizer-equivocado</mark>: generan candidatos, tú confirmas con [[01 - Taint tracking manual - de la source al sink|taint]] y con la instancia. Un reporte que vuelca la salida de Semgrep sin triar es ruido; el whitebox attack es herramienta **más** criterio humano.

> [!info]+ Fuentes
> - [Semgrep — Writing rules](https://semgrep.dev/docs/writing-rules/overview/) · [Opengrep](https://www.opengrep.dev/)
> - [CodeQL — Documentation](https://codeql.github.com/docs/) · [Trail of Bits — Testing Handbook: static analysis](https://appsec.guide/docs/static-analysis/)
