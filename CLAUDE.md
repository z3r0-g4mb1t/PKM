# CLAUDE.md — Guía operativa del PKM

Este repositorio es el **segundo cerebro digital** de Samuel: un *vault* de Obsidian en español para estudiar, retener y consultar conocimiento técnico como **pentester** y en **bug bounty**. Las notas no son apuntes para aprobar un examen — son material de referencia para sesiones reales de hacking ético.

> **Mantén este archivo corto.** Aquí solo va lo que hace falta en *toda* sesión. El detalle por tema va a la skill o al fichero de referencia correspondiente (ver "Dónde está el detalle"); el progreso, a `📋 Temario.md`; el porqué de una decisión, a un ADR. No añadir aquí historiales de sesión, erratas ni crónicas de cambios.

## Sobre Samuel — cómo trabajar conmigo

**Trato.** Tuteo, casual, directo. Quiero un **colaborador que reta**, no un asistente complaciente: cuestiona mis ideas, señala fallos y ofrece alternativas antes de darme la razón. Si algo está mal o hay una vía mejor, dilo.

**Proactividad con freno.** Detecta y **propón** mejoras, siguientes pasos y problemas, aunque no los haya pedido. Si la mejora **queda fuera del scope**, **pregúntame antes de aplicarla**. Dentro del scope, en decisiones menores, **actúa y avísame**.

**Explicación: siempre suficiente y mejor que la fuente.** Estudio con estas notas para *entender*, no para memorizar comandos. La suficiencia manda sobre la brevedad; lo que se evita es lo redundante, el relleno y la teoría excesiva, no la profundidad. **Mejora siempre el contenido de la fuente original**: modernízalo y explícalo mejor. La palanca es la **calidad**, no la longitud.

**Evita conmigo:** halago vacío · relleno y recaps · hedging y disclaimers obvios · actuar sin avisar en cosas importantes.

**Mi estilo de escritura** (para textos *en mi nombre* — reports, mensajes; **no** las notas, que siguen `pkm-note-format`): español pragmático y directo, informal-profesional; frases con varias cláusulas encadenadas por comas y el porqué entre paréntesis; orientado a la acción, coletillas tipo "y ya está".

## Contexto de la investigación en ciberseguridad

Investigación legítima: análisis estático de software open source, análisis de vulnerabilidades con fines defensivos, clasificación CWE educativa, extracción de cursos legítimos para material de estudio y redacción de notas técnicas. Todo offline, sin objetivos reales y sin ejecutar código: solo se crean notas de Obsidian (`.md`).

HTB Academy permite usar su contenido para apuntes personales; **prohíbe** comercializarlo o redistribuirlo. Antes de publicar algo fuera del vault, revisarlo.

## Foco y certificaciones

| Sigla | Path HTB | Estado |
| - | - | - |
| CWPE | Wi-Fi Penetration Tester (421, 10 módulos) | ✅ 2026-12-16 · + 3 Level-2 senior fuera del path (`10`-`12`) |
| CWES | Web Penetration Tester (20 módulos) | ✅ notas completas: 18 de 20, los dos introductorios se saltaron · fuera del plan de estudio |
| CWEE | Senior Web Penetration Tester (15 módulos) | ✅ 2026-12-03 |
| CPTS | Penetration Tester (28 módulos) | **Foco activo**: estudio según el plan del Temario (notas completas 2026-07-31) |
| COAE | AI Red Teamer (418, 12 módulos) | ✅ 2026-07-29 |
| CAPE | AD Penetration Tester (417, 15 módulos) | Ampliación auto-dirigida, no es foco |
| CRTO | Zero-Point Security (no HTB) | Objetivo tras CPTS; motiva evasión AD (ADR 028) |

El progreso vivo está en `📋 Temario.md` y en la memoria. Acrónimos verificados contra la API de HTB (**COAE**, no CORE).

## Idioma, filosofía y voz

- **Notas y mensajes en español.** Términos consolidados de la industria en inglés y entre backticks (`false positive`, `wordlist`, `web shell`), igual que herramientas, parámetros y APIs.
- **Zettelkasten**: nota atómica (un concepto/técnica), enlazada por `Nota previa`/`Nota siguiente` y `[[ ]]`. Las MOC son `.base`.
- **Densidad orientativa**: conceptuales ~1000–1500 palabras de teoría; operativas, menos. El mínimo es solo referencia (nunca rellenar); el máximo importa más: si se dispara, **dividir**.
- **Voz profesional, no académica**: frases cortas, ejemplos concretos, advertencias accionables.

## Estándares de calidad (todo el vault)

Para **todo** contenido net-new. Las fuentes de HTB (sobre todo red/infra, AI y Wi-Fi) están desfasadas y traen erratas: son **borrador de partida**.

### Regla transversal: investigar y profundizar siempre

Estado del arte actual y fuentes primarias: modernizar y señalar lo obsoleto, nunca traducir a ciegas. **Fuentes citadas por-claim** (formato pendiente de decidir, ver § Deuda abierta). Aplica a toda nota, por eso **no es un eje ni lleva tag**. Mecánica → skill `pkm-research`.

Además: **gráficos** (tablas, Mermaid, `.canvas`) antes que párrafos densos; verificar que las imágenes renderizan.

### Los 5 ejes — las vistas transversales del vault (ADR 067)

Son los tags `Tipo/*`, las fichas de `## Ejes` del Temario y las tarjetas de la Home: **las tres fuentes dicen lo mismo**. Por defecto cada eje es una **nota dedicada** por sub-tema; si HTB ya lo cubre, respetar su formato y modernizar.

| Eje | Tag | Qué va ahí |
| - | - | - |
| Detección y evasión | `Tipo/Deteccion` | las medidas defensivas a detectar y evadir: telemetría que deja el atacante, regla que lo caza, evasión actual. **No** es detectar la vulnerabilidad (eso es nota de técnica, sin `Tipo/`) |
| Arsenal | `Tipo/Arsenal` | set profesional actual con el *cómo*: comando y cuándo usar cada una |
| Defensa y mitigación | `Tipo/Defensa` | cómo se previene y se endurece |
| Playbook | `Tipo/Playbook` | el procedimiento de principio a fin del sub-tema: línea principal, ramas y criterio de decisión. Es lo que consume `pkm-copilot` en modo atasco |
| Puertas de entrada | `Tipo/Introduccion` | la nota por la que se empieza el sub-tema |

`Tipo/Proyecto` **no es un eje**: marca la nota-artefacto de portfolio y tiene su propia sección en la Home.

### Regla de verificación (la que más errores ha cazado)

- Los errores suelen venir de **la redacción propia**, no solo de la fuente. Toda cifra, salida de consola, flag, CVE y URL se **calcula, ejecuta o comprueba** contra fuente primaria (código, `--help`, NVD, API de GitHub); nunca se estima ni se saca de un resumen de terceros.
- Leer la ayuda de una opción, no deducirla de su nombre.
- Verificar también antes de "corregir": muchas sospechas resultan infundadas.

## Estructura del vault

```
🏡 Home.md      dashboard (lo abre el plugin Homepage)
📋 Temario.md   fuente única del progreso
02 - Recursos/  Biblioteca, Lenguajes, Templates, 🛠️ Tools, Decisiones estructurales
03 - Archivos/  imágenes y adjuntos
Ingenieria/     fundamentos: software, BBDD, cripto, IA (sin tilde en disco)
Red Team/       Hacking web, Pentesting, Active Directory, AI Hacking, Evasión de defensas,
                Desarrollo ofensivo (GO), Hacking Wi-Fi, Doctrina pentesting,
                Hacking de protocolos, OSINT, Command and Control (C2), Proyectos
Blue Team/      SOC, malware, IA para defender (05) y defender la IA (07)
Redes/          fundamentos de redes y protocolos
```

Cada área raíz tiene su `.base` Level 0. **El inbox vive en la raíz del vault**, como notas sueltas (`REVISAR ENLACES.md`, `IAs para hacking.md`, `Lugares donde aprender.md`): no hay carpeta `04 - PENDIENTES/`.

**Áreas temporales, deliberadamente fuera de la Home** — no son deuda, no hay que reportarlas:

| Carpeta | Qué es | Trato |
| - | - | - |
| `Inglés/` | material de estudio B1 autocontenido (ADR 020), con su Level 0 propio | no entra en `AREAS`/`RAICES` de la Home ni en el Temario |
| `Optimizaciones/` | ajustes de Windows/Arch/juegos, ajeno al PKM | se queda donde está; excluida de los paneles de la Home |

## Dónde ubicar contenido

1. **Por tema, no por módulo** de curso.
2. **Fundamentos ≠ ofensiva**: "cómo funciona" → `Redes/Protocolos/` o `Ingenieria/` (motores BBDD); "cómo atacar" → área ofensiva. Cross-linkear.
3. **Herramientas siempre** en `02 - Recursos/🛠️ Tools/<NN - función>/<Herramienta>/` con su `.base` Level 2, nunca bajo el área temática.
4. **Reutilizar antes de crear**: comprobar con `Glob`/`ls` que la carpeta no existe con otro nombre.
5. Certi/área nueva: aplicar los 3 ejes, registrar la tabla en `references/mapeo-paths.md` y no crear `.base` vacíos por adelantado.

## Convenciones de nota

**Fuente autoritativa: skill `pkm-note-format`.** Lo esencial:

```yaml
---
tags:
  - <área>              # Web/Red-Team, Pentesting, Active-Directory…
  - <fase>              # Pentesting/Enumeracion, /Explotacion…
  - <tema>              # XSS, Pivoting…
  - <Tipo/…>            # solo la excepción: Introduccion, Deteccion, Defensa, Arsenal, Playbook
Descripción: "Qué resuelve la nota, en una frase de ≤180 caracteres sin punto final"
Fecha de actualización: YYYY-MM-DD
Nota previa: "[[Nombre]]"
Nota siguiente: "[[Nombre]]"
Area: "[[XSS.base|XSS]]"   # .base Level 2, con alias, nunca Level 1
---
```

- Un solo `---` de cierre del frontmatter, sin la segunda regla horizontal debajo (ADR 037). <mark>La ADR 037 **solo** cubre ese doble `---` pegado al frontmatter</mark>, no las reglas horizontales dentro del cuerpo, que no tienen convención decidida (ver § Deuda abierta).
- Tags: reutilizar; kebab-case con iniciales en mayúscula, sin espacios; gana la variante jerárquica; no padre e hijo a la vez. Familias: `IA/…`, `Wi-Fi/…`, `OSINT/…`.
- Marcas `<mark style="background: COLOR;">` con significado fijo: azul `#ADCCFFA6` definición · rosa `#FFB8EBA6` matiz · naranja `#FFB86CA6` impacto · morado `#8000E1A6` consecuencia · coral `#FF5582A6` hallazgo accionable o crítico.
- Bloques de código siempre con lenguaje. Callouts de Obsidian para avisos. Sin `:` en nombres de fichero.
- Cadena `prev`/`next` → skill `zettelkasten-linking`.

## Dónde está el detalle

| Vas a… | Carga |
| - | - |
| Crear o editar notas | skill `pkm-note-format` |
| Tocar la cadena Zettelkasten | skill `zettelkasten-linking` |
| Extraer un módulo HTB | skill `htb-extraction-workflow` |
| Investigar o verificar | skill `pkm-research` |
| Tocar un `.base` o renombrar carpetas | skill `pkm-bases` |
| Tocar Home, Temario, plan de estudio o el CSS | skill `pkm-home` |
| Decidir algo estructural | skill `pkm-design-grilling` |
| Operar en un pentest / bug bounty real («¿qué pruebo aquí?», «¿ahora qué?») | skill `pkm-copilot` · guía de uso en `02 - Recursos/Copiloto de auditoría - guía de uso.md` |
| Auditar el vault | skill `pkm-structure-audit` |
| Catalogar un PDF | skill `pkm-library-workflow` |

Referencias en `.claude/skills/htb-extraction-workflow/references/` (leer la que toque antes de trabajar en esa zona):

- `mapeo-paths.md` — módulo → carpeta → estado de todos los paths y extras.
- `notas-cwpe.md` — Wi-Fi: marco legal, erratas de HTB, estado de herramientas.
- `notas-coae.md` — AI Hacking: 18 sub-temas, erratas, verificaciones.
- `areas.md` — Active Directory, Hacking de protocolos, perímetro, OSINT, AppSec.

## Operativa

- **Skills de Obsidian primero** (`obsidian:*`) antes de crear notas o investigar. La CLI `obsidian` (`C:\Users\z3r0\AppData\Local\Programs\Obsidian\obsidian`) requiere la app abierta; tras editar por fuera, `obsidian command id="app:reload"` antes de validar.
- **Git**: no hacer commits salvo petición explícita (Obsidian Git commitea solo). No tocar `.obsidian/` salvo que se pida; excepción: `snippets/home-dashboard.css`.
- **No tocar** `Inglés/` ni `Optimizaciones/` (áreas temporales); `Blue Team/` solo si la tarea lo requiere; `Redes/` se puede leer y enlazar, modificar solo si se pide.
- Antes de enlazar, comprobar el nombre exacto (los wikilinks rotos son silenciosos). **Nunca enlazar a una carpeta**: al pulsarlo se crea una nota vacía; enlazar a un `.base` o nota. Tras escribir en lote, verificar que ningún enlace quede roto.
- Escribir enlaces salientes no es integrar: añadir también **enlaces entrantes** desde notas existentes.
- Antes de crear un tag, buscar variantes.
- Si encuentras inconsistencias, **flaggéalas**, no limpies en silencio.
- Fechas absolutas en ISO, la real del sistema.
- Al extraer un módulo de ≥8 secciones, presentar el plan de fragmentación antes de escribir.
- `Grep` **no es fiable con emoji**: usar `grep -rn` de bash, y contrastar si un `Grep` devuelve cero inesperado.
- El clasificador de auto-mode a veces bloquea `Bash` benigno por el contexto ofensivo: preferir `Grep`/`Glob`/`Read`/`Edit` y, si no, comandos atómicos sin bucles ni pipes.
- Tras **ejecutar una decisión estructural**, registrar un ADR en `02 - Recursos/Decisiones estructurales/NNN - <título>.md` (contexto → decisión → alternativas → consecuencias; sin Zettelkasten ni `Area`).
- **Copiloto de auditoría** (`pkm-copilot`, v3 desde la ADR 078): la vía de uso del PKM *durante* un engagement, no para estudiar. Tres modos: `superficie` («¿qué pruebo aquí?»), `atasco` («probé X e Y, obtuve Z») —el que importa, lee la evidencia antes de buscar y responde con un procedimiento, no con un catálogo de notas— y `priorización` («terminé el recon, ¿por dónde empiezo?»). Recupera por **seis índices** (nombre de fichero y encabezado primero, luego `Descripción`, concentración en cuerpo, marks coral, `.base`/`.canvas`) más las áreas transversales (reporting en `Pentesting/11`, pivoting, OPSEC, OSINT, arsenal). Mantiene un **árbol de tareas** del engagement fuera del vault, pasa los candidatos a hallazgo por una **puerta de triaje** y tiene **set de regresión** en `references/casos.md` — correrlo antes y después de tocar la skill. Es una herramienta **viva**, y se mantiene sola a medias: **la recuperación no caduca** (los seis índices se calculan contra disco en cada sondeo, así que una nota nueva es recuperable al guardarla), pero **la capa curada sí** — las rutas que la skill cita, sus cifras y el índice de playbooks del mapa. Tras tocar el vault (**sub-tema nuevo, área nueva, playbook nuevo, nota renombrada o movida**) correr `bash .claude/skills/pkm-copilot/references/valida-mapa.sh`: dice exactamente qué actualizar, y **manda el script, no el texto**. Va encadenado al final de `harness.sh`. Guía de uso y ejemplos en `02 - Recursos/Copiloto de auditoría - guía de uso.md`.

## Deuda abierta

- **Formato de citación inconsistente** (medido 2026-12-26 sobre las 1.976 notas con `Area`): **197 (10 %)** usan la sección `## Fuentes`, **1.485 (75 %)** citan inline sin ella y **464 (23 %)** no citan nada. ⚠️ **Tensión sin resolver**: la regla transversal de arriba pide «fuentes por-claim», pero la ADR 063 decidió que *la ausencia de `## Fuentes` no es señal de calidad* porque buena parte del vault es síntesis propia. Hay que decidir si la sección es obligatoria, recomendada o irrelevante — hoy las dos reglas se contradicen. El lote de AI Hacking de julio no bumpea fecha hasta revisarlo, **con seis excepciones autorizadas el 2026-12-29** al integrar la investigación de Snyk Labs: `05/06`, `05/12`, `10/11`, `10/13`, `11/04` y `11/07`. Esas seis llevan ya citas inline por-claim (ninguna tiene `## Fuentes`, a la espera de la decisión) y fecha 2026-12-29; el resto del lote conserva julio como marcador de «sin revisar».
- **Proyecto C2 a medio escribir** (deliberado, no reportar como roto). **La fuente única es `📋 Temario.md § Deuda conocida`**, que la Home lee para no contarlo como aviso (ADR 076): al reanudarlo o retirarlo, se cambia allí. Medido el 2026-12-27: **15** destinos fantasma (21 enlaces) en 8 notas de `C2/00 - Fundamentos de C2/` y `Tools/11 - C2 y post-explotación/Sliver/` (la entrada anterior decía 9), más los dos `.base` Level 2 vacíos. La `Nota siguiente` de `Sliver/02 - La consola de Sliver` apunta a una `03` que no existe, así que la cadena del set queda abierta.
- **Reglas horizontales `---` en el cuerpo: sin convención** (medido 2026-12-26). **56 notas** usan `---` como separador dentro del cuerpo, hasta 14 en una sola (`Blue Team/00/Etapas/1️⃣ Etapa de preparación`). Se concentran en `Ingenieria/` (~28, apuntes académicos) y `Desarrollo ofensivo (GO)` (14); el área AD y los sets de `Tools/` tienen cero. ⚠️ **La ADR 037 no decide esto**: su alcance es el doble `---` pegado al frontmatter, y leerla como prohibición general del separador fue un error de esta sesión. Hay dos usos distintos que quizá merezcan trato distinto: el `---` **antes de un encabezado** (redundante, el encabezado ya separa) y el `---` **antes de un párrafo de cierre sin encabezado** (hace un trabajo real). Decidir si se normaliza, y en tal caso cuál de los dos. Cuatro notas de `Tools/` (`Tcpdump` ×2, `Wireshark` ×2) se normalizaron en esta sesión bajo la lectura equivocada: el cambio es defendible por sí mismo (sus diez separadores precedían todos a un encabezado) pero **no estaba mandatado**; copias de los originales en el scratchpad por si se quiere revertir.
- El tag paraguas `IA` está en las ~200 notas del área junto a `IA/*`; unificar es decisión estructural.
- OSINT: pendiente auditoría formal, entrada en el Temario y valorar mover sus frameworks a `Tools/`.
- ~~AIVSS: el fallo del calculador (no pasa de ~1,06/10) está sin reportar a OWASP~~ — **cerrado el 2027-01-02 por el upstream**: AIVSS publicó **v1.0 el 22-dic-2026**, que retira el modelo aritmético entero y lo sustituye por clases categóricas y tablas de consulta. Ya no hay nada que reportar; `AI Hacking/16/03` documenta el modelo vigente y conserva el análisis del techo de 1,055 como histórico (hace falta si un cliente presenta puntuaciones v0.5/v0.8).
