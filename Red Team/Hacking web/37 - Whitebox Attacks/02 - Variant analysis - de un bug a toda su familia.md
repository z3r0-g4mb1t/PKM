---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
Descripción: "Encontrado un bug, caracterizarlo como patrón y buscar todos sus hermanos en el código: el multiplicador que convierte un hallazgo en una familia y un parche en un 0-day"
Fecha de actualización: 2026-12-03
Nota previa: "[[01 - Taint tracking manual - de la source al sink]]"
Nota siguiente: "[[03 - Sinks peligrosos por lenguaje]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

El **variant analysis** es la técnica que explica por qué un buen revisor de código encuentra diez bugs donde un escáner encuentra uno: una vez entiendes **por qué** un sitio es vulnerable, ese "por qué" es un **patrón**, y el patrón casi nunca aparece una sola vez. <mark style="background: #ADCCFFA6;">Caracterizas el fallo como una regla y la buscas en todo el código base; cada coincidencia es un hermano del bug original</mark>. Es el multiplicador de impacto más barato del whitebox.

# La idea: del caso al patrón

Encontraste, vía [[01 - Taint tracking manual - de la source al sink|taint]], una SQLi en un sitio:

```java
String q = "SELECT * FROM users WHERE id = '" + request.getParameter("id") + "'";
stmt.execute(q);
```

El error no es "este endpoint": es el **patrón** "construir SQL concatenando entrada de usuario en vez de parametrizar". Ese patrón vive en decenas de sitios escritos por el mismo equipo con el mismo mal hábito. <mark style="background: #FFB86CA6;">La pregunta deja de ser "¿es vulnerable este sitio?" y pasa a ser "¿dónde más se cometió este error?"</mark>.

# El proceso en tres pasos

1. **Caracterizar** — reduce el bug a sus invariantes: *sink* (ejecución de SQL por string), *source* (entrada de petición), *ausencia* (no hay `PreparedStatement`/parámetros). Cuanto más preciso el patrón, menos ruido.
2. **Buscar** — tres niveles de precisión creciente:
   - **grep/ripgrep** — rápido y tonto; caza el sink textual.
   - **Semgrep** — reglas sintácticas con contexto (tipos, patrones de AST); distingue `execute(constante)` de `execute(concatenación con entrada)`.
   - **CodeQL** — análisis de **flujo de datos** real: pregunta "¿existe un camino de esta source a este sink?" con precisión semántica, ideal para la variante que grep no ve.
3. **Triar** — cada hit pasa por el [[01 - Taint tracking manual - de la source al sink|checklist de taint]]: ¿source real?, ¿alcanzable?, ¿saneado?. Variant analysis genera candidatos; el taint los confirma.

```shell-session
# nivel 1 — grep: todos los execute/query con concatenación
$ grep -rnE '(execute|query)\s*\(.*\+' src/
# nivel 2 — semgrep con una regla del patrón concreto
$ semgrep -e '$STMT.execute("..." + $X)' --lang java src/
```

# Patch-diffing: variant analysis de un CVE ajeno

El mismo músculo sirve hacia fuera. Cuando sale un parche de un CVE, <mark style="background: #8000E1A6;">el *diff* del parche **es** la caracterización del patrón</mark>: te dice exactamente qué sink y qué check faltaba. Aplicas variant analysis de dos formas:

- **Dentro del proyecto parcheado**: ¿arreglaron **todas** las instancias o sólo la reportada? Muy a menudo queda un hermano sin parchear → tu 0-day/n-day.
- **En otros proyectos** que usan el mismo patrón o la misma librería vulnerable.

Esto conecta con el plugin `differential-review` (análisis de *blast radius* del diff) y la metodología de los sub-temas de [[Deserialización.base|deserialización]], donde una *gadget chain* nueva se busca por variantes de la conocida.

# Por qué escala y dónde ponerlo en el reporte

La regla de no cerrar ningún hallazgo sin este paso es una de las tres de [[09 - Playbook del whitebox attacks]].

<mark style="background: #FFB86CA6;">Un reporte que dice "SQLi en `/user?id=`" vale X; uno que dice "SQLi sistémica: 14 endpoints, patrón de concatenación en toda la capa de datos" vale mucho más</mark> y fuerza al cliente a arreglar la causa raíz, no un síntoma. Reporta el patrón + el inventario de instancias + la mitigación transversal (migrar a consultas parametrizadas en toda la capa), no una lista inconexa.

> [!warning]+ El coste del falso positivo a escala
> Variant analysis genera muchos candidatos; si reportas sin triar, inundas al cliente de falsos positivos y pierdes credibilidad. Semgrep/CodeQL reducen el ruido frente a grep, pero **ningún** hit se reporta sin confirmar reachability y saneamiento. Herramientas en [[08 - Arsenal del whitebox attacks|el arsenal]]; el plugin `variant-analysis` de Trail of Bits automatiza el pattern-matching cross-base.

> [!info]+ Fuentes
> - [GitHub Security Lab — Variant analysis with CodeQL](https://codeql.github.com/docs/)
> - [Semgrep — Writing custom rules](https://semgrep.dev/docs/writing-rules/overview/)
