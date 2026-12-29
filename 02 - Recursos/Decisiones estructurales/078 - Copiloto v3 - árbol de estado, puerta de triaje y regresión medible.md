---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

Auditoría crítica de `pkm-copilot` el 2026-12-29, con los bundles públicos [Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter) y [PentestGPT](https://github.com/GreyDGL/PentestGPT) (arXiv:2308.06782) como contraste. Salieron tres cosas:

1. **Un bug que invalidaba un pilar de diseño.** `references/sondeo.sh` buscaba `^Descripci.n:`, y `ó` ocupa dos bytes en UTF-8: el índice `Descripción` **nunca casó con ninguna de las 1.557 líneas** del vault. De ese cero salió la regla «la `Descripción` no es el índice principal» y la afirmación, repetida cinco veces entre skill y guía, de que para `ESC1` devolvía cero resultados. Medido con `grep` correcto: devuelve 3, y la cobertura en `Red Team/` es del 100 %.
2. **`references/mapa-del-vault.md` estaba corrupto** (dos filas de la tabla de Tools pegadas delante del H1, duplicadas) y citaba dos rutas que no se pueden abrir: `15 - Playbook/78` cuando en disco es `80`, y una ruta elidida con `...`. La skill prohíbe exactamente eso en su política de conocimiento.
3. **Ocho cifras desfasadas** en skill, mapa y guía, con desvíos de hasta el 44 %.

Y dos carencias de diseño que los bundles de referencia resuelven y esta skill no: el estado del engagement era prosa libre no verificable, y no había forma de medir si un cambio en la skill mejoraba o empeoraba la recuperación — con el precedente de tres «huecos» falsos en una sesión de pruebas.

## Decisión

**v3 de la skill**, en tres ejes.

**Correcciones.** Arreglado el bug de `sondeo.sh`; todas las búsquedas de término pasan a ser literales (substring), no regex, para que `pdf.js`, `ESC1-ESC4` o `C++` no generen ruido. El índice de encabezados hace *toggle* de bloques de código, que aportaban **1.162 falsos positivos** (11 % de los 10.540 hits brutos). Reparado el mapa, sus dos rutas y las ocho cifras. Reescrito el razonamiento sobre el índice `Descripción` con las cifras reales: la regla operativa (nombre de fichero y encabezado primero para un término técnico) se mantiene, la evidencia que la sostenía se corrige.

**Estructura nueva.**

- **Árbol de tareas** en vez de prosa, tomado del *Pentesting Task Tree*: numeración jerárquica, tres estados (`to-do` / `completed` / `not applicable`), hallazgos colgando de la tarea que los produjo, **regla de solo hojas** y cuatro validaciones deterministas. `not applicable` **es** el cubo *Refutado*. Vive en `~\.claude\pkm-copilot\engagements\`, fuera del vault y **fuera del scratchpad**, que se borra en un reinicio.
- **Selección en dos tiempos** (Fase 4): enumerar todas las hojas vivas con probabilidad × impacto × coste **antes** de elegir, y la lista sale en la respuesta. Ataca el modo de fallo nº1 del paper de PentestGPT —pérdida de contexto, 74 de 195 pruebas fallidas— y el nº3 —fijación en una rama, 45—, que en un copiloto se traduce en heredar la fijación del pentester.
- **Puerta de triaje** (Fase 6, `references/triaje.md`): 7 preguntas con «un no = muerto», gate de dos cuentas para IDOR, trampa del orden de capas (`400` de validación ≠ bypass de auth), lista de lo que no se reporta solo con su tabla de cadenas que sí valen, y disciplina de retractación. Adaptada de `triage-validation` de Claude-BugHunter (CC BY 4.0).
- **Exigencia de control** (Fase 1): un `500` solo es oráculo contra el mismo endpoint con valor basura; una ruta solo existe si su cuerpo difiere del de dos rutas de control. Si falta el control, es el primer paso de la respuesta.
- **Tercer modo `priorización`** para el inventario de recon, que era el estado real al cerrar un recon y no tenía formato.
- **Presupuesto de lectura**: hasta tres notas enteras por turno; a partir de ahí, condensación delegada con la regla «conservar nombre de campo y valor».
- **Set de regresión** (`references/casos.md`): 17 casos con input literal, inferencia esperada y rutas verificadas contra disco. Se corre antes y después de tocar Fase 1, Fase 2 o un formato.
- **Divulgación progresiva**: `SKILL.md` baja de 320 a 281 líneas con los formatos, el estado, el triaje y los casos en `references/`, que se leen solo cuando tocan.
- **Preflight de alcance**: una línea antes de la primera recomendación. No se ejecuta nada, pero recomendar un movimiento contra un asset fuera de alcance es un riesgo real.

**Puntos ciegos declarados, no resueltos** (pasan a deuda, ver Consecuencias): el vault no indexa evidencia, un puerto suelto es casi invisible, y `Tipo/Playbook` cubre 18 de 173 sub-temas.

## Alternativas descartadas

- **Añadir metadatos de situación a las notas** (campos tipo `Síntomas:`, `Precondición:` en el frontmatter) para que la recuperación fuese directa. Ya se descartó en la ADR 053 y sigue descartada: son ~2.200 notas, el coste de mantenimiento es permanente y la skill demuestra que los índices existentes bastan cuando el tooling funciona. La capa `## Señales` que se propone como deuda es contenido en el cuerpo, no metadatos nuevos.
- **Construir un índice invertido materializado** (un fichero generado con término → notas). Se descartó: se desincroniza en silencio, que es exactamente el fallo que acaba de costar esta auditoría con las cifras del mapa. El sondeo lee el disco cada vez.
- **Dejar el estado en prosa libre y solo añadir disciplina.** Se descartó: la prosa no se puede validar, y el fallo que el estado existe para evitar —proponer lo refutado— es silencioso. Las cuatro validaciones del árbol lo hacen detectable.
- **Escribir ya la nota de «qué no reportar»** en vez de importar la metodología a `references/triaje.md`. Se descartó para esta sesión por alcance: la nota es trabajo de contenido con su cadena Zettelkasten. Mientras tanto el triaje se marca `Fuera del PKM`, que es la respuesta honesta.
- **Automatizar el set de regresión.** Se descartó: lo que se mide es la respuesta del agente, no la salida de un grep. Automatizarlo mediría lo fácil.

## Consecuencias

- La skill pasa de 3 a 6 ficheros. `SKILL.md` es más corto pero el bundle es mayor: el coste se paga solo cuando una fase lo necesita.
- **El índice `Descripción` se rehabilita.** Cualquier conclusión anterior sobre cobertura del vault tomada con `sondeo.sh` está contaminada por el bug y hay que rehacerla si se usó para encargar extracciones.
- `references/casos.md` es ahora una pieza viva: si una nota se renombra o se mueve, un caso falla. Es deliberado — el set también vigila el vault.
- **Deuda de contenido abierta** (bloque C de la auditoría, pendiente de abordar):
  - **Playbooks**: 18 de 173 sub-temas, faltando los de más tráfico (XSS, SQLi, File Upload, File Inclusion, Authentication, IDOR, SSRF, GraphQL, API, Deserialización, Race Conditions, lógica de negocio, los 15 sub-temas de AD salvo el global, escalada Linux y Windows, pivoting, Evasión de defensas).
  - **Capa `## Señales`**: el string literal del error, el banner y el código, en las notas de detección y en los playbooks. Hoy `Access denied for user` y `NT_STATUS_LOGON_FAILURE` dan cero notas.
  - **Matriz puerto → servicio → nota** en `Pentesting/01 - Descubrimiento y escaneo de red/`.
  - **Nota de «qué no reportar»** en `Hacking web/30 - Bug Bounty/`, que retiraría la marca `Fuera del PKM` del triaje.
  - **50 notas por encima de 2.500 palabras**, candidatas a división por la propia regla de densidad del vault.
- **No toca** la tensión de `## Fuentes` declarada en `CLAUDE.md § Deuda abierta`: la skill sigue ejecutando la ADR 063 (la ausencia de `## Fuentes` no baja la confianza) y la contradicción con la regla transversal de fuentes por-claim sigue viva. Decidirla es una ADR propia.
- Actualizados `02 - Recursos/Copiloto de auditoría - guía de uso.md` y la entrada de `pkm-copilot` en `CLAUDE.md`.
