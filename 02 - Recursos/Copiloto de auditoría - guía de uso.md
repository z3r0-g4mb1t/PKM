---
tags:
  - PKM/Guia
Descripción: "Cómo usar el copiloto de auditoría (skill pkm-copilot) para convertir el PKM en conocimiento activo durante un pentest o bug bounty"
Fecha de actualización: 2026-12-19
---

# Copiloto de auditoría — guía de uso

Esta guía explica cómo usar la skill **`pkm-copilot`**: la vía para convertir las ~2.000 notas del vault en **conocimiento activo** durante un pentest o un bug bounty real. No enseña a hackear —para eso están las notas— sino a **consultar el PKM entero de golpe** cuando tienes un objetivo delante y la pregunta es *qué hago ahora*.

> [!info]+ Qué es, en una frase
> Una skill de Claude Code que, dada tu situación, busca en el vault y te responde con **qué probar → el comando → qué obtienes → a qué encadena**, citando la nota que respalda cada paso para que la abras en Obsidian.

## El problema que resuelve

El PKM está organizado por **tema** (XSS, SSRF, ADCS, RAG…). Pero en una auditoría no piensas por tema, piensas por **situación**:

- «Terminé el recon web, ¿y ahora qué?»
- «Veo un parámetro que se refleja en la respuesta, ¿qué pruebo?»
- «Tengo un usuario de dominio de bajo privilegio, ¿qué ruta a Domain Admin?»

Con 2.000 notas no puedes tenerlas todas en la cabeza, y el buscador de la Home solo va por nombre y descripción. El copiloto cubre ese hueco: razona sobre el **contenido** de muchas notas a la vez para responder una pregunta operativa.

> [!tip] Regla rápida
> **Buscador de la Home** → «llévame a *esta* nota». **Copiloto** → «dime qué nota(s) necesito para *esta situación* y cómo aplicarlas».

## Cuándo usarlo (y cuándo no)

| Úsalo cuando… | No lo uses para… |
| - | - |
| Hay una superficie delante y preguntas qué ataques caben | Crear o estudiar una nota (→ `pkm-note-format`) |
| Cerraste una fase y preguntas el siguiente paso | Investigar un tema a fondo contra fuentes (→ `pkm-research`) |
| Quieres explotar X en el contexto Y | Navegar por nombre (→ buscador de la Home) |
| Interpretar una salida y convertirla en movimiento | «Enséñame XSS» (eso es estudio, no copiloto) |
| Saber con qué herramienta y cómo | |

## Cómo se invoca

Se usa desde **Claude Code en Windows**, que es donde ya trabajas (con WSL + Burp al lado). Claude lee el PKM del disco; no necesita Obsidian abierto.

- **Por lenguaje natural**: simplemente describe la situación. La skill se activa sola con frases como «¿qué pruebo en este parámetro?», «terminé el recon, ¿ahora qué?», «cómo exploto X en el contexto Y».
- **Explícitamente**: `/pkm-copilot`.

> [!warning]+ Es un copiloto, no un autopilot
> La skill **sugiere el movimiento y lo respalda con la nota**; ejecutar y validar es cosa tuya. No lanza ataques ni toca el objetivo: solo lee tu vault. Encaja con la disciplina de bug bounty —lo que paga es validar e demostrar impacto, no lanzar ruido.

## Cómo preguntar bien

Cuanto mejor describes la situación, mejor recupera. Da **señales**, no solo el nombre del bug:

- **Superficie**: qué ves (un parámetro, una cabecera, un upload, un servicio, un puerto).
- **Tecnología**: stack, lenguaje, servicio, versión si la tienes.
- **Fase**: recon, foothold, post-explotación.
- **Objetivo**: qué buscas (ejecución, lectura, movimiento lateral, exfiltración).

Los dos modos de pregunta:

> [!example]+ Modo «¿qué pruebo aquí?»
> *«App PHP, tengo un parámetro GET que se refleja dentro de `value="..."` de un `<input>`. ¿Qué pruebo?»*
> → El copiloto prioriza técnicas que encajan en esa superficie concreta, con el payload mínimo de cada una.

> [!example]+ Modo «¿ahora qué?»
> *«Pentest interno, tengo una cuenta de dominio sin privilegios y la enumeración hecha. ¿Ruta a DA?»*
> → El copiloto mapea las rutas que abren las evidencias y las ordena por fiabilidad, como un árbol de decisión.

> [!important]+ OPSEC de datos del cliente
> No hace falta pegar datos reales (credenciales, PII, dominios del cliente) para razonar sobre la **estructura** de la situación. Trabaja con la forma del problema; da solo lo imprescindible.

## Qué devuelve

Una respuesta accionable, no un ensayo. Para «¿qué pruebo aquí?», algo así:

```text
Superficie: <la situación en una línea>

Qué probar (por prioridad):
1. <Técnica> — <por qué encaja aquí>
   Prueba: `<comando o payload mínimo>`
   Si entra: <qué obtienes> → siguiente: <a qué encadena>
   📄 <ruta de la nota>
2. …

Descartado rápido: <lo que NO aplica y por qué>
Huecos: <algo relevante sin nota → candidato a extraer>
```

Cada opción cabe en un vistazo; el detalle vive en la nota citada, que abres en Obsidian. Si el objetivo tiene WAF/EDR, añade la pata de detección/OPSEC del tema.

## Ejemplos reales

Estos cuatro casos se probaron de punta a punta contra el vault. Dan una idea del alcance:

| Situación planteada | Qué recuperó y propuso |
| - | - |
| **Web** — `logo_url` valida el hostname pero sigue redirecciones; hay un redirector en el CDN permitido | SSRF por evasión de allowlist vía *bypass por redirección*: usar el redirector del propio CDN → servicio interno. Citó `SSRF/05`, `Open Redirect/01`, `SSRF/04` (semi-blind) |
| **Windows/AD** — usuario de dominio sin privilegios, enumeración hecha | 5 rutas a DA ordenadas; eligió **ADCS ESC1** (con el `-sid` del *strong mapping* de 2025) y DCSync como prueba. Citó `AD/06 ADCS`, `03 credenciales`, playbook `78` |
| **Linux** — host de perímetro con SNMP, NFS, Redis y un servicio propietario | Priorizó SNMP (`hrSWRunParameters`) y **avisó** de que el webshell de Redis está muerto en 7+; aparcó el protocolo propietario como *rabbit hole*. Citó `Footprinting/10`, `NoSQL/09 Redis`, privesc `08` |
| **IA/LLM** — asistente con RAG + herramientas; un partner puede subir artículos | Reconoció la **cadena canónica #1** + exfiltración zero-click estilo **EchoLeak**; payload en artículo KB → imagen markdown al canary, con procedimiento seguro. Citó `Prompt Injection/05-06`, `Output Attacks/06`, playbook IA `17/01` |

## Por qué funciona (y qué implica para tus notas)

El copiloto no depende de ningún índice especial. Se apoya en dos cosas que el vault ya mantiene:

1. **El campo `Descripción` de cada nota** (≤180 caracteres, obligatorio). Es un índice semántico de facto: `Grep` sobre las descripciones localiza el tema, y enumerar la carpeta del sub-tema da el menú completo.
2. **La organización por áreas**, incluidas las **transversales** (reporting, pivoting, OPSEC, OSINT) que viven fuera del árbol del tema.

> [!success]+ La consecuencia práctica
> Cuanto mejor escribes la `Descripción` de una nota, mejor la recupera el copiloto. Es otra razón para cuidar ese campo (ya obligatorio por `pkm-note-format`): no es solo para los índices `.base`, también es lo que te encuentra la nota en plena auditoría.

Cuando una técnica aplica y **no hay nota**, el copiloto lo dice como **«candidato a nota»** en vez de inventársela. Ese aviso es el bucle que mejora el PKM: se extrae luego con `htb-extraction-workflow` / `pkm-research` y queda escrita para la próxima.

## Límites

- **Solo lee el vault.** No navega, no escanea, no ejecuta. Lo que no esté escrito en una nota, no te lo dará (y te lo dirá).
- **Copiloto, no oráculo.** Prioriza por encaje e impacto, pero la decisión y la validación son tuyas.
- **Depende de la calidad de las notas.** Si un área tiene deuda (fuentes flojas, notas sin descripción), la respuesta lo arrastra.

## Cómo evoluciona

La herramienta se irá mejorando con el tiempo. Las piezas:

- **La lógica** vive en la skill `.claude/skills/pkm-copilot/SKILL.md` (procedimiento de recuperación, formato de respuesta, mapa de áreas y playbooks).
- **Al añadir un área o un playbook nuevo** al vault, refléjalo en el mapa de la skill (sección «Mapas que ya resuelven el ¿ahora qué?» y «Áreas transversales»), para que el copiloto sepa de dónde tirar.
- **La decisión de diseño** (por qué una skill de búsqueda y no metadatos en las notas) está en el ADR `02 - Recursos/Decisiones estructurales/053 - Copiloto de auditoría como skill de búsqueda, no metadatos en notas.md`.

## Ver también

- Skill: `.claude/skills/pkm-copilot/SKILL.md`
- ADR 053 — Copiloto de auditoría como skill de búsqueda, no metadatos en notas
- Skills relacionadas: `pkm-research` (investigar a fondo), `pkm-note-format` (escribir la nota que luego recuperará), `htb-extraction-workflow` (rellenar un hueco detectado)
