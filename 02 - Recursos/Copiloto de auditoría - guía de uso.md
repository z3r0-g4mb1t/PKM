---
tags:
  - PKM/Guia
Descripción: "Cómo usar el copiloto de auditoría (skill pkm-copilot) para convertir el PKM en conocimiento activo durante un pentest o bug bounty"
Fecha de actualización: 2026-12-24
---

# Copiloto de auditoría — guía de uso

Esta guía explica cómo usar la skill **`pkm-copilot`**: la vía para convertir las ~2.000 notas del vault en **conocimiento activo** durante un pentest o un bug bounty real. No enseña a hackear —para eso están las notas— sino a **consultar el PKM entero de golpe** cuando tienes un objetivo delante y la pregunta es *qué hago ahora*.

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

## Los dos modos

| Modo | Cuándo | Qué devuelve |
| - | - | - |
| **`superficie`** | hay algo delante y la pregunta es qué cabe: un campo, un parámetro, una cabecera, un upload, un puerto | opciones priorizadas —tantas como superficies reales haya—, cada una con precondición, prueba mínima, qué obtienes, a qué encadena y qué descarta si falla |
| **`atasco`** | ya probaste, y la pregunta es qué sigue | lectura de la evidencia (confirmado / refutado / sin tocar) + **procedimiento completo** con línea principal, ramas y criterio de abandono |

El modo `atasco` es la razón de ser de la skill. Dispara con «probé X y Y», «no funciona», «ya lo probé todo», «¿qué me dejo?», «esto devuelve Z», y también cuando le pegas material: un **report a medias**, una **captura** o una **request/response cruda**.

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

── Línea principal · <nombre>
Por qué esta: <la inferencia concreta que la señala>
  Paso 1 — <acción> · `<comando>` · Esperado: … · Si sale otra cosa: …
  Paso n — …
  Techo de impacto: <a dónde llega si entra>
  📄 <rutas completas de las notas>

── Ramas (cada una con su disparador)
  Si <observación> → <rama> 📄 <ruta>

── Trucos y gotchas (del PKM)
  - <el truco, tal y como lo dice la nota> 📄 <ruta>

── Si nada de esto entra
  <criterio de abandono> · <a qué superficie se vuelve>

Demostración y reporte: <qué evidencia capturar> 📄 Pentesting/11/06
```

Lo que **no** verás: una tabla-catálogo de notas, ni opciones metidas «por si acaso» cuya precondición no se pueda nombrar. La respuesta es tan larga como el caso pida —si hacen falta tres pantallas de procedimiento, son tres— pero sin relleno: **la longitud no es un criterio, la precisión sí**, y nunca se recorta quitando un paso o un gotcha que necesitas.

> [!success]+ De dónde salen los trucos
> `Red Team/` tiene ~3.700 callouts `warning` / `important` / `danger` / `success`. Ahí está el matiz que rompe el intento ingenuo —por ejemplo, que **copiar datos binarios de un PDF los corrompe** y hay que codificarlos en base64 con `btoa()`. La skill tiene instrucción explícita de **cosecharlos** de las notas que lee, no de resumirlas.

## Cómo razona (y qué garantías tienes)

El procedimiento de la skill es: **ingesta → lectura de evidencia → recuperación → lectura escalonada → contrato de precisión**. Las dos del medio son las que hacen el trabajo.

1. **Lectura de evidencia, antes de buscar nada.** Convierte lo que probaste en tres cubos: *confirmado*, *refutado* y *sin tocar*. Lo que cae en *refutado* no se vuelve a proponer — proponerte lo que ya descartaste es el peor fallo posible de la herramienta.
2. **Recuperación** por el campo `Descripción` + enumeración del sub-tema + grep de cuerpo, más el mapa de áreas transversales (reporting, pivoting, OPSEC, OSINT, arsenal) que viven **fuera** de la carpeta del bug.
3. **Contrato de precisión** antes de escribir: precondición explícita por opción —si no se puede nombrar, la opción no entra—, confianza declarada (alta / media / baja) y los descartes razonados.

> [!important]+ Cabeza vacía
> La única fuente es el PKM. Cada afirmación técnica sale de una nota **leída en esa sesión** y se cita con **la ruta completa**, para que la pegues en Obsidian. Lo que el modelo sabe y el vault no, va aparte y marcado `Fuera del PKM`, como hipótesis a verificar.
>
> **Fuera solo si la nota no basta**, y solo por enlaces que salgan de la propia nota — que están repartidos por el cuerpo como `[<título>](<enlace>)`, no en una lista final: docs de la librería, página de la herramienta, CVE, advisory, RFC, hilo de foro. Ante conflicto **gana la nota**. Y que una nota no tenga sección `## Fuentes` **no significa nada**: buena parte del vault es síntesis propia de muchas fuentes, y eso es justo lo que la hace valiosa.

## Cuando la evidencia no decide

Si dos ramas con techos de impacto muy distintos encajan igual de bien, la skill **pregunta** en vez de disparar opciones: máximo dos preguntas, y solo si la respuesta cambia el orden. Una pregunta afilada vale más que cinco recomendaciones genéricas.

## Estado del engagement

Una sesión son horas. La skill mantiene un fichero de estado **fuera del vault**, en el directorio de scratchpad de la sesión, con la superficie inventariada, lo confirmado, lo refutado y los hilos abiertos. No se commitea y no lleva datos reales del cliente.

## Por qué funciona (y qué implica para tus notas)

El copiloto no depende de ningún índice especial: **el vault ya tiene cinco**, y la skill los consulta en el orden que corresponde al tipo de pregunta.

| Índice | Volumen | Para qué sirve |
| - | - | - |
| **Nombre de fichero** | 1.502 en `Red Team/` | el **término técnico**. Tus títulos nombran la técnica, así que es el índice más preciso |
| **Encabezado de sección** | **9.655** en `Red Team/` | la técnica **dentro** de una nota: 6,4 encabezados por nota |
| **`Descripción`** | 1.979 de 2.096 notas | el **problema funcional**, que es lo que la descripción describe |
| **Concentración en el cuerpo** | — | el desempate: ≥3 apariciones en un fichero significa «ábrelo» |
| **Marks coral `#FF5582A6`** | 2.674 líneas | lo que marcaste a mano como hallazgo accionable o crítico |

Más los **13.997 wikilinks** como recomendador curado, y la organización por áreas con sus **transversales** (reporting, pivoting, OPSEC, OSINT, arsenal). El mapa está en `.claude/skills/pkm-copilot/references/mapa-del-vault.md` y el sondeo de los cinco índices en `.../references/sondeo.sh`.

> [!danger]+ Por qué buscar solo por `Descripción` no vale
> Es **una frase** por nota, y una nota tiene veinte ideas. Medido contra tu vault: para `ESC1` el índice de descripciones devuelve **cero** resultados, teniendo seis notas sobre ADCS que lo tratan; para `cache poisoning`, **cero**, teniendo cinco notas con el término en el título. Esto no es teórico — es lo que hizo que el copiloto declarase tres «huecos» inexistentes en una sesión de pruebas, incluido dar por «cobertura media» un área de 12 notas (`24 - CSRF`). Ahora el nombre de fichero y el encabezado van primero, y declarar un hueco exige pasar una puerta obligatoria.

> [!success]+ La consecuencia práctica para tus notas
> La `Descripción` sigue importando, pero **el título importa más de lo que parecía**: es el índice más preciso para un término técnico. Un título que nombra la técnica (`05 - Bypass de SameSite y defensas de cabecera`) se encuentra siempre; uno genérico, no. Y los **encabezados de sección** son un índice de verdad — poner `# El PDF como vector de XSS: CVE-2024-4367` en vez de `# Otro caso` es lo que hace que esa sección se recupere en plena auditoría.

Cuando una técnica aplica y **no hay nota**, el copiloto lo dice como **«candidato a nota»** en vez de inventársela — pero solo tras pasar la puerta: sondear al menos tres variantes del término (el bug, el mecanismo, la herramienta), enumerar el sub-tema completo y consultar el mapa. Si no ha hecho las tres cosas, dice «no lo he encontrado todavía», no «no existe». Ese aviso es el bucle que mejora el PKM: se extrae luego con `htb-extraction-workflow` / `pkm-research`.

## Límites

- **Solo lee el vault.** No navega, no escanea, no ejecuta. Lo que no esté escrito en una nota, no te lo dará (y te lo dirá).
- **Copiloto, no oráculo.** Prioriza por encaje e impacto, pero la decisión y la validación son tuyas.
- **Depende de lo que esté escrito.** Si un área no cubre tu caso, la respuesta lo dice en vez de estirarla — por eso declara la confianza, que mide el **encaje entre tu evidencia y lo que la nota cubre**, no cómo esté redactada la nota ni cuántas referencias lleve.
- **El índice `Descripción` es imperfecto.** La skill tiene instrucción de no concluir «no hay nota» desde un grep pobre, sino de bajar al cuerpo. Aun así, una descripción mal escrita esconde su nota.

## Cómo evoluciona

La herramienta se irá mejorando con el tiempo. Las piezas:

- **La lógica** vive en `.claude/skills/pkm-copilot/SKILL.md` (política de conocimiento, las cinco fases, contrato de precisión, los dos formatos, ejemplo resuelto y anti-patrones).
- **El mapa** vive en `.claude/skills/pkm-copilot/references/mapa-del-vault.md` (áreas, playbooks, transversales, arsenal por función, frontera de cobertura y zonas donde mirar dos veces).
- **Al añadir un área o un playbook nuevo** al vault, refléjalo en el mapa — es la pieza que hay que mantener viva.
- **Las decisiones de diseño**: ADR `053` (por qué una skill de búsqueda y no metadatos en las notas) y ADR `063` (la reescritura v2: interpretación de evidencia, procedimiento en vez de catálogo y política de conocimiento).

## Ver también

- Skill: `.claude/skills/pkm-copilot/SKILL.md` · mapa: `.claude/skills/pkm-copilot/references/mapa-del-vault.md`
- ADR 053 — Copiloto de auditoría como skill de búsqueda, no metadatos en notas
- ADR 063 — Copiloto v2: interpretación de evidencia y procedimiento de operación
- Skills relacionadas: `pkm-research` (investigar a fondo), `pkm-note-format` (escribir la nota que luego recuperará), `htb-extraction-workflow` (rellenar un hueco detectado)
