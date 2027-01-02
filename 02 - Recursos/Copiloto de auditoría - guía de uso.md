---
tags:
  - PKM/Guia
Descripción: "Cómo usar el copiloto de auditoría (skill pkm-copilot) para convertir el PKM en conocimiento activo durante un pentest o bug bounty"
Fecha de actualización: 2026-12-29
---

# Copiloto de auditoría — guía de uso

Esta guía explica cómo usar la skill **`pkm-copilot`**: la vía para convertir las ~2.200 notas del vault en **conocimiento activo** durante un pentest o un bug bounty real. No enseña a hackear —para eso están las notas— sino a **consultar el PKM entero de golpe** cuando tienes un objetivo delante y la pregunta es *qué hago ahora*.

> [!info]+ Qué es, en una frase
> Una skill de Claude Code que, dada tu situación, **interpreta la evidencia que ya tienes**, busca en el vault y te devuelve un **procedimiento de operación** —línea principal, ramas y trucos— citando la nota que respalda cada paso.

## El problema que resuelve

El PKM está organizado por **tema** (XSS, SSRF, ADCS, RAG…). Pero en una auditoría no piensas por tema, piensas por **situación** — y, sobre todo, te **atascas**:

- «Terminé el recon web, ¿y ahora qué?»
- «Veo un parámetro que se refleja en la respuesta, ¿qué pruebo?»
- «He probado X, Y y Z, obtengo W, llevo una hora y creo que aquí no hay nada.»

El tercer caso es el que importa. El atasco es caro: se abandona una superficie que **sí** tenía algo porque no se vio la vía que quedaba. El copiloto existe para eso.

> [!tip] Regla rápida
> **Buscador de la Home** → «llévame a *esta* nota». **Copiloto** → «dime qué hago con *esta situación*, en qué orden y con qué notas detrás».

## Los tres modos

| Modo | Cuándo | Qué devuelve |
| - | - | - |
| **`superficie`** | hay algo delante y la pregunta es qué cabe: un campo, un parámetro, una cabecera, un upload, un puerto | opciones priorizadas —tantas como superficies reales haya—, cada una con precondición, prueba mínima, control, qué obtienes, a qué encadena y qué descarta si falla |
| **`atasco`** | ya probaste, y la pregunta es qué sigue | lectura de la evidencia (confirmado / refutado / sin tocar) + **las hojas vivas enumeradas** + **procedimiento completo** con línea principal, ramas y criterio de abandono |
| **`priorización`** | la superficie ya está inventariada y la pregunta es el **orden** | orden de ataque razonado, con lo aparcado y su disparador para volver |

El modo `atasco` es la razón de ser de la skill. Dispara con «probé X y Y», «no funciona», «ya lo probé todo», «¿qué me dejo?», «esto devuelve Z», y también cuando le pegas material: un **report a medias**, una **captura** o una **request/response cruda**. El modo `priorización` es el que cubre el estado real al cerrar un recon: cuarenta endpoints y ninguna pista de por dónde empezar.

## Cómo se invoca

Desde **Claude Code en Windows**, que es donde ya trabajas (con WSL + Burp al lado). Claude lee el PKM del disco; no necesita Obsidian abierto.

- **Por lenguaje natural**: describe la situación y la skill se activa sola.
- **Explícitamente**: `/pkm-copilot`.

> [!warning]+ Es un copiloto, no un autopilot
> La skill **sugiere el movimiento y lo respalda con la nota**; ejecutar y validar es cosa tuya. No lanza ataques ni toca el objetivo: la sesión corre desde el directorio del PKM, aquí solo hay notas.

## Cómo preguntar bien

Cuanto mejor describes la situación, mejor recupera. Pero lo que más cambia la respuesta no son las palabras clave: es **lo que ya probaste y qué te devolvió, literal**.

- **Superficie**: qué ves (un parámetro, una cabecera, un upload, un servicio, un puerto).
- **Tecnología**: stack, lenguaje, servicio, versión si la tienes.
- **Fase**: recon, foothold, post-explotación.
- **Objetivo**: qué buscas (ejecución, lectura, movimiento lateral, exfiltración).
- **Lo probado, con el resultado exacto**: el código de estado, el mensaje de error **tal cual**, el tiempo, la longitud. Un `400 unknown template` y un `403` seco llevan a sitios opuestos.
- **El control, si lo tienes**: qué devuelve el mismo endpoint con un valor basura. Sin eso, un `500` no es un oráculo (ver abajo).

> [!example]+ Modo «¿qué pruebo aquí?»
> *«App PHP, tengo un parámetro GET que se refleja dentro de `value="..."` de un `<input>`. ¿Qué pruebo?»*
> → Prioriza técnicas que encajan en esa superficie concreta, con el payload mínimo y la precondición de cada una.

> [!example]+ Modo «estoy atascado»
> *«`/export?template=invoice&fmt=pdf`. `template=../../../etc/passwd` → `400 unknown template`. `template=invoice'` → `500`. `{{7*7}}` en el campo cliente sale literal en el PDF. Llevo una hora y creo que no hay nada.»*
> → Deduce que hay **allowlist por nombre** (la traversal está muerta), que el valor **llega a un parser** (el 500 es un oráculo, no un fracaso) y que la superficie sin tocar es el **renderizador del PDF** — que el `{{7*7}}` literal no descarta, porque ahí entra HTML, no plantilla.

> [!important]+ OPSEC de datos del cliente
> No hace falta pegar datos reales (credenciales, PII, dominios del cliente) para razonar sobre la **estructura** de la situación. Trabaja con la forma del problema; da solo lo imprescindible. Si pegas un report, la skill no lo copia al vault.

## Qué devuelve

En modo `atasco`, la forma es esta:

```text
Lectura de la situación
  Confirmado: <lo que la evidencia establece>
  Refutado:   <lo que queda muerto, y por qué>
  Sin tocar:  <superficie identificada y no probada>

Hojas pendientes (todas, antes de elegir)
  <id> <tarea> — <probabilidad> × <techo de impacto> × <coste>
  → Elegida: <id>, porque <la inferencia concreta>

── Línea principal · <nombre>
Por qué esta: <la inferencia concreta que la señala>
  Paso 1 — <acción> · `<comando>` · Control: … · Esperado: … · Si sale otra cosa: …
  Paso n — …
  Techo de impacto: <a dónde llega si entra> · Coste: <minutos|horas>
  📄 <rutas completas de las notas>

── Ramas (cada una con su disparador)
  Si <observación> → <rama> 📄 <ruta>

── Trucos y gotchas (del PKM)
  - <el truco, tal y como lo dice la nota> 📄 <ruta>

── Si nada de esto entra
  <criterio de abandono> · <a qué superficie se vuelve>

── Handoff
  Tarea / Hechos / Acción / Esperado / Siguiente

Demostración y reporte: <qué evidencia capturar> 📄 Pentesting/11/06
```

Lo que **no** verás: una tabla-catálogo de notas, ni opciones metidas «por si acaso» cuya precondición no se pueda nombrar. La respuesta es tan larga como el caso pida —si hacen falta tres pantallas de procedimiento, son tres— pero sin relleno: **la longitud no es un criterio, la precisión sí**, y nunca se recorta quitando un paso o un gotcha que necesitas.

> [!success]+ De dónde salen los trucos
> `Red Team/` tiene **2.564 callouts** `warning` / `important` / `danger` / `success` (4.132 contando `info`, `example`, `tip` y `error`). Ahí está el matiz que rompe el intento ingenuo —por ejemplo, que **copiar datos binarios de un PDF los corrompe** y hay que codificarlos en base64 con `btoa()`. La skill tiene instrucción explícita de **cosecharlos** de las notas que lee, no de resumirlas.

### Dos cosas nuevas que verás en la respuesta

> [!important]+ «Hojas pendientes», antes de la recomendación
> El riesgo real de un copiloto es **heredar tu fijación**: llevas una hora en una rama, y si continúa esa rama por inercia ha replicado el atasco en vez de romperlo. Es el modo de fallo mejor documentado de un LLM haciendo pentesting. Por eso la skill enumera **todas** las superficies vivas antes de elegir una, y la lista sale en la respuesta para que la veas tú también.

> [!danger]+ «Control», en cada paso que lo necesite
> Un diferencial se mide contra algo. Un `500` solo es oráculo si el mismo endpoint **no** devuelve `500` con un valor basura; una ruta solo «existe» si su **cuerpo** (tamaño y hash) difiere del de dos rutas inventadas de control. Si no capturaste el control, el primer paso de la respuesta es capturarlo — no se construye un procedimiento de cuatro pasos encima de un diferencial sin verificar.

## La puerta de triaje

Cuando hay un candidato a hallazgo, la skill no te manda directo a escribir: pasa por las **7 preguntas**, en orden y con un «no» = muerto. ¿Lo puede hacer un atacante ahora con una petición real? ¿El impacto está en los que el programa acepta? ¿El asset está en scope? ¿Exige privilegios inalcanzables (*«un admin puede X»* = muerto)? ¿Es conocido? ¿Puedes demostrar impacto más allá de «técnicamente posible»? ¿No está en la lista de lo que no se reporta solo?

Su regla rectora: **se mata el hallazgo, no el engagement**. Un «no» te devuelve a la superficie sin tocar, no cierra la sesión.

> [!warning]+ Esta parte todavía no es del PKM
> El vault cubre **cómo se redacta y se demuestra** un hallazgo (`Pentesting/11`, `Hacking web/30/05`), pero no tiene aún la lista de lo que no se reporta ni el criterio de muerte. Mientras no exista esa nota, lo que salga de la puerta de triaje viene marcado **`Fuera del PKM`**, igual que cualquier otra cosa que el PKM no respalde. Es un candidato a nota declarado.

## Estado del engagement

Una sesión son horas. La skill mantiene un **árbol de tareas** con la superficie inventariada, lo confirmado, lo refutado y los hilos abiertos — tareas numeradas (`1`, `1.1`, `1.1.1`) con tres estados: `to-do`, `completed`, `not applicable`. Los hallazgos cuelgan de la tarea que los produjo, y **solo se tocan las hojas**: una tarea con hijos no cambia, para que una actualización no se lleve por delante un subárbol entero.

Vive en `C:\Users\z3r0\.claude\pkm-copilot\engagements\<alias>.md` — **fuera del vault y fuera del scratchpad de la sesión**, que se borra en un reinicio y se llevaría con él lo refutado. No se commitea y no lleva datos reales del cliente.

> [!important]+ `not applicable` es un contrato
> Una rama marcada como muerta **no se vuelve a proponer**. Y si se retira, se dice en voz alta: significa que una conclusión anterior era errónea y puede haber decisiones colgando de ella.

## Por qué funciona (y qué implica para tus notas)

El copiloto no depende de ningún índice especial: **el vault ya tiene seis**, y la skill los consulta en el orden que corresponde al tipo de pregunta. Medido el 2026-12-29 sobre `Red Team/` (1.582 notas):

| Índice | Volumen | Para qué sirve |
| - | - | - |
| **Nombre de fichero** | 1.582 | el **término técnico**. Tus títulos nombran la técnica, así que es el índice más preciso |
| **Encabezado de sección** | **9.608** | la técnica **dentro** de una nota: 6 encabezados por nota |
| **`Descripción`** | **1.582 (100 %)** | el **problema funcional**, que es lo que la descripción describe |
| **Concentración en el cuerpo** | — | el desempate: ≥3 apariciones en un fichero significa «ábrelo» |
| **Marks coral `#FF5582A6`** | 3.189 | lo que marcaste a mano como hallazgo accionable o crítico |
| **`.base` y `.canvas`** | 305 + 1 | los índices de sub-tema y el mapa de decisión del recon web |

Más los **19.238 wikilinks** como recomendador curado, y la organización por áreas con sus **transversales** (reporting, pivoting, OPSEC, OSINT, arsenal). El mapa está en `.claude/skills/pkm-copilot/references/mapa-del-vault.md` y el sondeo de los índices en `.../references/sondeo.sh`.

> [!danger]+ El «cero para ESC1» era un bug, no una propiedad del índice
> Durante meses la skill afirmó que buscar por `Descripción` devolvía **cero** resultados para `ESC1`, y de ahí salió la regla de despriorizarlo. **Era falso**: devuelve 3. El cero venía de `sondeo.sh`, que buscaba `^Descripci.n:` — y `ó` ocupa **dos bytes** en UTF-8, así que ese patrón no casaba con **ninguna** de las 1.582 líneas `Descripción:` del vault. El índice llevaba muerto desde que se escribió el script. Corregido el 2026-12-29.
>
> Lo que sigue siendo verdad, y es la regla: **nombre de fichero y encabezado primero** para un término técnico, `Descripción` para un problema funcional. Es una frase por nota y una nota tiene veinte ideas, así que un cero ahí no demuestra nada — pero tratarlo como índice roto tampoco: su cobertura en `Red Team/` es del **100 %**.

> [!success]+ La consecuencia práctica para tus notas
> La `Descripción` importa, y **el título importa igual**: es el índice más preciso para un término técnico. Un título que nombra la técnica (`05 - Bypass de SameSite y defensas de cabecera`) se encuentra siempre; uno genérico, no. Y los **encabezados de sección** son un índice de verdad — poner `# El PDF como vector de XSS: CVE-2024-4367` en vez de `# Otro caso` es lo que hace que esa sección se recupere en plena auditoría.

Cuando una técnica aplica y **no hay nota**, el copiloto lo dice como **«candidato a nota»** en vez de inventársela — pero solo tras pasar la puerta: sondear al menos tres variantes del término (el bug, el mecanismo, la herramienta), enumerar el sub-tema completo y consultar el mapa. Si no ha hecho las tres cosas, dice «no lo he encontrado todavía», no «no existe». Ese aviso es el bucle que mejora el PKM: se extrae luego con `htb-extraction-workflow` / `pkm-research`.

## Límites

- **Solo lee el vault.** No navega, no escanea, no ejecuta. Lo que no esté escrito en una nota, no te lo dará (y te lo dirá).
- **Copiloto, no oráculo.** Prioriza por encaje e impacto, pero la decisión y la validación son tuyas.
- **Depende de lo que esté escrito.** Si un área no cubre tu caso, la respuesta lo dice en vez de estirarla — por eso declara la confianza, que mide el **encaje entre tu evidencia y lo que la nota cubre**, no cómo esté redactada la nota ni cuántas referencias lleve.
- **El vault no indexa evidencia.** Los seis índices buscan términos técnicos; tú traes lo que devuelve el objetivo. Medido: `Access denied for user` → 0 notas, `NT_STATUS_LOGON_FAILURE` → 0, `Invalid template` → 0. Con un string literal la skill prueba `sondeo.sh -e` primero y, si da cero, lo descompone en componente / mecanismo / clase de bug antes de concluir nada. Es el hueco de contenido declarado: una capa `## Señales` en las notas de detección y en los playbooks.
- **Un puerto suelto es casi invisible.** `Footprinting/` está organizado por nombre de servicio, no por número: para `1521`, cuatro de los seis índices devuelven cero. Falta la matriz puerto → servicio → nota.
- **`Tipo/Playbook` cubre 55 de 173 sub-temas** (2027-01-02; eran 18 antes del bloque C y 37 tras él). Donde no hay playbook el procedimiento existe igual, repartido por las notas del sub-tema, y la skill lo compone — pero le cuesta más y es menos determinista. Los de más tráfico **ya lo tienen**: XSS, SQLi, File Upload, File Inclusion, Authentication, SSRF, IDOR, GraphQL, APIs, deserialización, race conditions, lógica de negocio, las cuatro fases de AD, pivoting, las dos escaladas de privilegios, los dos de HTTP (ataques al protocolo y misconfigurations), ataques a contraseñas, autenticación avanzada, XSS avanzado, los dos de SQLi avanzada (a ciegas y white-box), NoSQL injection, deserialización avanzada, los tres de Wi-Fi por tecnología (WPA2, WPA3 y corporativo), el engagement empresarial de perímetro a dominio y los dos de whitebox (el ciclo del ejercicio y la caza con el fuente delante). Lo que falta, priorizado y con criterio de qué merece playbook y qué no, está en `.claude/skills/pkm-copilot/references/mapa-del-vault.md` § «La cobertura de playbooks».

## Cómo evoluciona

La herramienta se irá mejorando con el tiempo. Las piezas:

| Fichero | Qué tiene |
| - | - |
| `.claude/skills/pkm-copilot/SKILL.md` | política de conocimiento, los tres modos, las seis fases, contrato de precisión, anti-patrones |
| `.../references/mapa-del-vault.md` | áreas, playbooks, transversales, arsenal por función, frontera de cobertura, puntos ciegos |
| `.../references/sondeo.sh` | los seis índices en una pasada, más el modo evidencia (`-e`) |
| `.../references/formatos-de-respuesta.md` | los tres formatos, handoff, coste, marcadores de parada, ejemplo resuelto |
| `.../references/estado-del-engagement.md` | el árbol de tareas, sus reglas y su ciclo |
| `.../references/triaje.md` | las 7 preguntas, lo que no se reporta solo, la disciplina de retractación |
| `.../references/casos.md` | 17 casos de regresión con sus rutas esperadas |
| `.../references/harness.sh` | mide el recall de los índices: 13 ✅ / 0 ❌ el 2026-12-29 |

- **Al añadir un área o un playbook nuevo** al vault, refléjalo en el mapa — es la pieza que hay que mantener viva.
- **Antes y después de tocar la Fase 1, la Fase 2 o un formato**, corre `references/casos.md`. Un caso que pasaba y deja de pasar es una regresión, no una opinión.
- **Cuando el copiloto falle en una sesión real**, añade el caso con el input literal que falló. El set vale lo que valen los casos que vienen de fallos de verdad.
- **Las decisiones de diseño**: ADR `053` (por qué una skill de búsqueda y no metadatos en las notas), ADR `063` (la reescritura v2: interpretación de evidencia, procedimiento en vez de catálogo y política de conocimiento) y ADR `078` (v3: árbol de estado, puerta de triaje, selección en dos tiempos y set de regresión).

## Ver también

- Skill: `.claude/skills/pkm-copilot/SKILL.md` · mapa: `.claude/skills/pkm-copilot/references/mapa-del-vault.md`
- ADR 053 — Copiloto de auditoría como skill de búsqueda, no metadatos en notas
- ADR 063 — Copiloto v2: interpretación de evidencia y procedimiento de operación
- ADR 078 — Copiloto v3: árbol de estado, puerta de triaje y regresión medible
- Skills relacionadas: `pkm-research` (investigar a fondo), `pkm-note-format` (escribir la nota que luego recuperará), `htb-extraction-workflow` (rellenar un hueco detectado)
