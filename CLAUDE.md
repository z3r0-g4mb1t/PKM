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
| CWES | Web Penetration Tester | Prácticamente completa |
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

## Estándares de calidad — los 3 ejes (todo el vault)

Para **todo** contenido net-new. Las fuentes de HTB (sobre todo red/infra, AI y Wi-Fi) están desfasadas y traen erratas: son **borrador de partida**.

1. **Investigar y profundizar siempre** (estado del arte actual, fuentes primarias): modernizar y señalar lo obsoleto, nunca traducir a ciegas. Mecánica → skill `pkm-research`.
2. **Detección y evasión**, más a fondo que la fuente: telemetría que deja el atacante y cómo se evade hoy. Por defecto **nota dedicada**; si HTB ya lo cubre, respetar su formato y modernizar.
3. **Arsenal de herramientas**: set profesional actual con el *cómo* (comando, cuándo usar cada una). Misma regla de forma que el eje 2.

Además: **fuentes citadas por-claim** y **gráficos** (tablas, Mermaid, `.canvas`) antes que párrafos densos; verificar que las imágenes renderizan.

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
04 - PENDIENTES/ inbox por vaciar
Ingenieria/     fundamentos: software, BBDD, cripto, IA (sin tilde en disco)
Red Team/       Hacking web, Pentesting, Active Directory, AI Hacking, Evasión de defensas, Desarrollo ofensivo, Hacking Wi-Fi, Doctrina pentesting, Hacking de protocolos, OSINT
Blue Team/      SOC, malware, IA para defender (05) y defender la IA (07)
Redes/          fundamentos de redes y protocolos
```

Cada área raíz tiene su `.base` Level 0.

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
  - <Tipo/…>            # solo la excepción: Introduccion, Deteccion, Defensa, Arsenal
Descripción: "Qué resuelve la nota, en una frase de ≤180 caracteres sin punto final"
Fecha de actualización: YYYY-MM-DD
Nota previa: "[[Nombre]]"
Nota siguiente: "[[Nombre]]"
Area: "[[XSS.base|XSS]]"   # .base Level 2, con alias, nunca Level 1
---
```

- Un solo `---` de cierre, sin separador extra (ADR 037).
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
- **No tocar** `TFG/`; `Blue Team/` solo si la tarea lo requiere; `Redes/` se puede leer y enlazar, modificar solo si se pide.
- Antes de enlazar, comprobar el nombre exacto (los wikilinks rotos son silenciosos). **Nunca enlazar a una carpeta**: al pulsarlo se crea una nota vacía; enlazar a un `.base` o nota. Tras escribir en lote, verificar que ningún enlace quede roto.
- Escribir enlaces salientes no es integrar: añadir también **enlaces entrantes** desde notas existentes.
- Antes de crear un tag, buscar variantes.
- Si encuentras inconsistencias, **flaggéalas**, no limpies en silencio.
- Fechas absolutas en ISO, la real del sistema.
- Al extraer un módulo de ≥8 secciones, presentar el plan de fragmentación antes de escribir.
- `Grep` **no es fiable con emoji**: usar `grep -rn` de bash, y contrastar si un `Grep` devuelve cero inesperado.
- El clasificador de auto-mode a veces bloquea `Bash` benigno por el contexto ofensivo: preferir `Grep`/`Glob`/`Read`/`Edit` y, si no, comandos atómicos sin bucles ni pipes.
- Tras **ejecutar una decisión estructural**, registrar un ADR en `02 - Recursos/Decisiones estructurales/NNN - <título>.md` (contexto → decisión → alternativas → consecuencias; sin Zettelkasten ni `Area`).
- **Copiloto de auditoría** (`pkm-copilot`): la vía de uso del PKM *durante* un engagement, no para estudiar. Recupera por el campo `Descripción` + las áreas transversales (reporting en `Pentesting/10`, pivoting, OPSEC, OSINT). Es una herramienta **viva**: al añadir un área o un playbook nuevo al vault, reflejarlo en el mapa de su `SKILL.md`. Guía de uso y ejemplos en `02 - Recursos/Copiloto de auditoría - guía de uso.md`.

## Deuda abierta

- AI Hacking: 57 notas de julio sin ninguna fuente (otras 74 citan inline pero sin sección `## Fuentes`). No bumpear su fecha hasta revisarlas.
- El tag paraguas `IA` está en las ~200 notas del área junto a `IA/*`; unificar es decisión estructural.
- Proyecto EDR (`Evasión de defensas/01-09`) en pausa: `.base` huérfanos y nota fantasma deliberada.
- OSINT: pendiente auditoría formal, entrada en el Temario y valorar mover sus frameworks a `Tools/`.
- AIVSS: el fallo del calculador (no pasa de ~1,06/10) está sin reportar a OWASP (`AI Hacking/16/03`).
