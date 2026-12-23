---
name: pkm-copilot
description: Use as an operational copilot DURING a real pentest or bug bounty engagement, when the question is what to do against a target in front of you, not how to study a topic. Triggers on "¿qué pruebo en este campo/parámetro?", "¿qué opciones tengo contra X?", "terminé el recon, ¿ahora qué?", "cómo explotar X en el contexto Y", "esto devuelve Z, ¿qué significa?", "con qué herramienta ataco esto". Turns the 2000+ notes of the vault into active recall - the answer, with commands and the notes that back it.
---

# Copiloto de auditoría — del PKM al engagement

Convierte el vault en **conocimiento activo** durante un pentest o bug bounty real. El PKM está organizado por **tema** (XSS, SQLi, ADCS…), pero en una auditoría se piensa por **situación** («tengo un parámetro reflejado», «acabé el recon»). Esta skill hace de puente: dada la situación, recupera las notas que aplican y responde con **qué probar, el comando, qué obtienes y a qué encadena** — siempre citando la nota, para que Samuel la abra y profundice.

No reemplaza el buscador de la Home (ese es «ir a una nota» por nombre). Esta skill razona sobre el **contenido** de muchas notas a la vez para responder una pregunta operativa.

## Cuándo se activa

- **«¿Qué pruebo aquí?»** — hay una superficie delante (un campo, un parámetro, un endpoint, una cabecera, un upload, un servicio) y la pregunta es qué ataques caben.
- **«¿Ahora qué?»** — se cerró una fase (recon, un foothold, una credencial) y la pregunta es el siguiente paso o la cadena.
- **«¿Cómo se explota X en el contexto Y?»** — técnica concreta, condiciones concretas.
- **«Esto me devuelve Z, ¿qué significa / qué saco?»** — interpretar una salida y convertirla en siguiente movimiento.
- **«¿Con qué herramienta y cómo?»** — el arsenal para una tarea concreta.

**Cuándo NO**: crear o estudiar una nota (→ `pkm-note-format`), investigar un tema a fondo contra fuentes (→ `pkm-research`), navegar por nombre (→ buscador de la Home). Si la pregunta es «enséñame XSS», es estudio, no copiloto.

## Principio

> El PKM es la fuente. El copiloto **recupera y sintetiza lo que ya está escrito y lo cita**; no improvisa técnica que no esté en una nota. Si la nota no existe, lo dice — ese hueco es una tarea de extracción, no algo que rellenar de memoria.

- **Copiloto, no autopilot.** Sugiere el movimiento; lo ejecuta y valida Samuel. Encaja con el `Plan-de-Bug-Bounty`: lo que paga es validar e demostrar impacto, no lanzar ruido.
- **Cita siempre** la nota por su ruta (`Red Team/Hacking web/04 - XSS/…`), para abrirla en Obsidian. Una respuesta sin cita no sirve: no se puede verificar.
- **Prioriza por impacto y encaje**, no por orden del temario. Primero lo que más probablemente funcione en *esa* superficie.
- **Señala el hueco.** Si falta una nota para algo relevante, dilo al final como «candidato a nota», no lo inventes.
- **OPSEC de datos.** No hace falta pegar datos reales del cliente (credenciales, PII, dominios) para razonar sobre la *estructura* de la situación. Trabaja con la forma del problema; pide solo lo imprescindible.

## Procedimiento de recuperación

No dependas de Obsidian abierto: usa `Grep`/`Glob`/`Read`, que Claude Code siempre tiene. La palanca es el campo **`Descripción`** del frontmatter: cada nota tiene una frase de ≤180 caracteres que dice qué resuelve — es un índice semántico ya mantenido.

### Fase 0 · Traducir la situación a señales

De lo que describe Samuel, extrae: **superficie** (qué se ve), **tecnología** (stack, lenguaje, servicio), **fase** (recon / foothold / post-explotación) y **objetivo** (qué se busca). Traduce a **términos de búsqueda en los dos idiomas**: las notas están en español con el término técnico en inglés (`inyección de plantilla` → también `SSTI`; `subida de archivos` → `File Upload`; `deserialización` → `deserialization`, `gadget`).

### Fase 1 · Localizar el tema (grep ancho por descripciones)

```
Grep  pattern="^Descripción:.*(term1|term2|sinónimo|término-inglés)"
      path="Red Team"  glob="*.md"  -i=true  output_mode=content
```

Añade `02 - Recursos/🛠️ Tools` si la pregunta es de herramienta, y `Blue Team` si es de detección/defensa. Varias pasadas con sinónimos antes que una sola pobre. `Grep` falla con emoji en **nombres** de fichero, no en el **contenido** que busca — esto busca contenido, así que es fiable.

> [!warning]+ No te quedes en la carpeta del bug
> Casi toda pregunta operativa tiene una pata **transversal** que vive en **otra área**: reportar el hallazgo, priorizar, pivotar desde un foothold, OPSEC. Si solo grepeas la carpeta del tema, la pierdes — es el hueco que destapó el caso QuarryFlow (el copiloto encontró toda la SSRF pero no el reporting, que está en `Pentesting/`, no en `Hacking web/`). Cuando la situación incluya «demuéstralo / repórtalo / severidad», o un foothold que abra red interna, salta también a las **áreas transversales** de abajo.

### Fase 2 · Enumerar dentro del tema (el menú completo)

Identificado el sub-tema, lee **todas** sus descripciones para no perderte la nota exacta (la Fase 1 solo trae las que casan el término literal):

```
Grep  pattern="^Descripción:"  path="Red Team/Hacking web/04 - XSS"  output_mode=content
```

El `.base` del sub-tema (`04 - XSS/XSS.base`) lista lo mismo con más estructura si hace falta.

### Fase 3 · Términos técnicos exactos (cuerpo)

Para un flag, un CVE, un nombre de gadget o una salida concreta, grep el cuerpo:

```
Grep  pattern="xp_cmdshell|OPENQUERY|sp_configure"  path="Red Team"  output_mode=files_with_matches
```

### Fase 4 · Leer y sintetizar

`Read` las 3-6 notas más prometedoras **enteras** antes de responder — el comando y el matiz están en el cuerpo, no en la descripción. Prefiere lo que dice la nota a lo que recuerdes.

### Mapas que ya resuelven el «¿ahora qué?»

Antes de improvisar una secuencia, mira si ya está trazada:

- Recon web → `Red Team/Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md` (+ el `.canvas` del mismo nombre).
- Encadenar bugs → `Red Team/Hacking web/40 - Encadenamiento de exploits/` (01 es el catálogo de cadenas canónicas).
- Active Directory → `Red Team/Active Directory/15 - Playbook/`.
- IA → `Red Team/AI Hacking/17 - Playbook de red teaming de IA/`.
- El eje `Tipo/Deteccion` de cada tema responde «¿qué rastro dejo y cómo lo evito?»; `Tipo/Arsenal`, «¿con qué herramienta?».

### Áreas transversales (no viven bajo el tema del bug)

Lo que no es «la técnica» sino «cómo se conduce el engagement» está en áreas propias, fuera del árbol temático. Grepéalas cuando la situación lo pida:

- **Reportar · redactar un hallazgo · severidad/CVSS · remediación** → `Red Team/Pentesting/11 - Documentación y reporting/` (`06 - Cómo redactar un hallazgo` es la unidad de trabajo; `04`/`05`, los componentes del informe; `03`, los tipos). **Toda explotación confirmada acaba aquí**: si la situación dice «demuéstralo», «repórtalo» o pide severidad, cita esta área.
- **Metodología · fases · priorización · mindset del cazador** → `Red Team/Doctrina pentesting/` y `Red Team/Pentesting/00 - Fases del Pentesting/`.
- **Foothold que abre red interna** (lo que sigue a una SSRF, un RCE, una credencial) → `Red Team/Pentesting/`: `08 - Pivoting y túneles`, `09`/`10 - Escalada de privilegios`, `04 - Transferencia de archivos`, `05 - Shells y Payloads`.
- **«Tengo una red delante, ¿qué hay?»** → `Red Team/Pentesting/01 - Descubrimiento y escaneo de red/` (tool-agnostic: estados de puerto, descubrimiento sin escanear desde inventario interno, UDP, IPv6, escala, detección) y `02 - Footprinting/` (servicio por servicio, con el ataque inline en NFS, SNMP, IPMI, NoSQL y contenedores).
- **«Tengo credenciales, ¿qué abren?»** → `Red Team/Pentesting/07 - Ataque a servicios comunes/`: `01` trae el orden de prioridad y la matriz credencial × servicio; `06 - Ataque a LDAP` es el camino al directorio; `12` dice qué telemetría deja cada método `*exec`.
- **«El túnel no va» / varios saltos** → `Red Team/Pentesting/08 - Pivoting y túneles/`: `18` para colisiones de rangos y el runbook, `19` para MTU/MSS y rendimiento, `22` para el árbol de decisión de herramienta.
- **OPSEC · evasión más allá de un tema concreto** → `Red Team/Evasión de defensas/`.
- **OSINT · recon de superficie y de personas** → `Red Team/OSINT/`.

## Formato de respuesta

Accionable, no un ensayo. Para **«¿qué pruebo aquí?»**:

```
Superficie: <la situación, reformulada en una línea>

Qué probar (por prioridad):

1. <Técnica> — <por qué encaja en esta superficie>
   Prueba: `<comando o payload mínimo>`
   Si entra: <qué obtienes> → siguiente: <técnica/fase a la que encadena>
   📄 <ruta de la nota>

2. …

Descartado rápido: <técnicas que NO aplican aquí y por qué> (opcional, 1 línea)
Huecos: <algo relevante sin nota → candidato a extraer> (si lo hay)
```

Para **«¿ahora qué?»**: misma forma, pero el eje es la **fase**: qué toca cerrar ahora, qué información te falta para decidir, y las 2-3 bifurcaciones según lo que encuentres (como el árbol del recon).

Reglas del formato:
- **3-6 opciones**, ordenadas. Más que eso abruma en plena auditoría; menos, se queda corto.
- Cada opción **cabe en un vistazo**: técnica, prueba, resultado, nota. El detalle está en la nota citada.
- El **comando/payload** es el mínimo para probar, con los valores de la situación si Samuel los dio; si no, con placeholders claros (`<param>`, `<host>`).
- Si hay **detección/OPSEC** relevante (objetivo con WAF/EDR), añádela: cita la nota `Tipo/Deteccion` del tema.

## Cuando falta una nota

Si una técnica aplica y no hay nota, no la inventes: dila como **candidato a nota** al final, con el sub-tema donde iría. Es el bucle que mejora el PKM — se extrae luego con `htb-extraction-workflow` / `pkm-research` y queda escrita para la próxima.
