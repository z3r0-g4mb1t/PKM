---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-17
Estado: Aceptada
---

## Contexto

El sub-tema `20 - NoSQL Injection` venía íntegro de CWEE: 10 notas de ~500 palabras, **100 % MongoDB**, sin inyección en el aggregation pipeline (la clase de mayor severidad, publicada por Soroush Dalili en 2024), sin los CVE de Mongoose de 2024/2025, sin ningún otro motor NoSQL y con una nota de arsenal que citaba como "reemplazo moderno" una herramienta (`nosqli`) abandonada desde 2021. Expandir a motor-por-motor y añadir las clases que faltaban llevaba el sub-tema de 10 a 18 notas, y las tres notas finales (evasión, arsenal, prevención) tenían que desplazarse de los números `07`-`09` a `14`-`17`.

## Decisión

**Renumerar** el sub-tema completo a `00`-`17`, reescribiendo las 10 notas existentes y creando 8 nuevas:

| Nuevo | Nota | Origen |
| - | - | - |
| `00`-`05` | MongoDB: fundamentos → extracción ciega | reescritas en su sitio |
| `06` | Inyección en el aggregation pipeline | nueva |
| `07` | Server-Side JavaScript Injection | era `06` |
| `08` | NoSQLi en Mongoose y el stack Node | nueva |
| `09`-`13` | Redis · Elasticsearch · CouchDB · Firebase · DynamoDB/CQL/Cypher | nuevas |
| `14` | Evasión de filtros y WAF | era `07`, muy expandida |
| `15` | Arsenal de herramientas | era `08`, reescrita |
| `16` | Detección y telemetría de NoSQLi | nueva (eje 2) |
| `17` | Prevención de NoSQL injection | era `09`, expandida |

Y alta de `02 - Recursos/🛠️ Tools/03 - Web/NoSQLMap/` con 3 notas y su `.base` Level 2, aplicando la separación de perspectivas acordada: la nota `15` del sub-tema **menciona y usa** las herramientas; el folder de Tools lleva el **tutorial a fondo**.

## Alternativas descartadas

- **Sufijos de letra (`07b`, `07c`)** para no mover las notas existentes — descartada: solo había **15 enlaces entrantes externos** en todo el vault, y las tres notas afectadas se iban a reescribir de arriba abajo igualmente, así que el coste del renumerado era menor que el de arrastrar una numeración confusa para siempre.
- **Una sola nota "Otros motores NoSQL"** en vez de cinco — descartada: Redis, Elasticsearch, CouchDB, Firebase y los tres motores de consulta textual tienen **clases de inyección distintas** (abuso de protocolo, Lucene, diferencias de parser, reglas de autorización, sintaxis). Meterlos juntos habría producido una nota de 4.000 palabras que no sirve ni como referencia ni como estudio.
- **Un Level 2 hermano `NoSQL Injection Avanzado`** siguiendo el patrón de XSS — descartada por ahora: 18 notas con una progresión lineal clara (fundamentos → MongoDB → otros motores → evasión/arsenal/detección/prevención) todavía caben en un solo `.base`. Si el sub-tema crece más, el corte natural sería por `12`.
- **Mantener `nosqli` y la BApp como opciones vivas** en el arsenal — descartada: ambas están abandonadas (2021) y presentarlas como alternativas vigentes era precisamente la errata a corregir.

## Consecuencias

- Las notas del sub-tema pasan de ~500 a 1.000–1.500 palabras de teoría, con fuentes primarias por-claim y los tres ejes cubiertos (investigación, detección/evasión en nota dedicada `16`, arsenal con uso real en `15` + Tools).
- **Enlaces entrantes reparados**: `Endurecimiento de aplicaciones` (`09`→`17`), `Vulnerabilidades de Mass Assignment` (apuntaba a la vieja `06`, ahora a `01`), `Proyectos/30 - Explotador unificado` (`06`→`07`, `07`→`14`, más el pipeline). Auditoría de wikilinks de las 21 notas: 0 rotos.
- **Integración entrante nueva**: `SSRF/03` (sección Redis, con corrección de la técnica de webshell), `Prototype Pollution/02` (gadget nuevo: contaminación → filtro de consulta), `SQL Injection/10 - Prevención` (la parametrización no existe en NoSQL), `API Attacks/08` (backend-as-a-service).
- **Errata corregida fuera del sub-tema**: `SSRF/03` afirmaba que `CONFIG SET dir` escribe una webshell en Redis; desde Redis 7 `dir`/`dbfilename` son inmutables en caliente y `protected-mode` viene activo.
- `Tools.base` recoge `NoSQLMap.base` automáticamente (filtra por `file.folder.startsWith("02 - Recursos/🛠️ Tools")`), sin registro manual.
- **Sin impacto en `CLAUDE.md`**: la decisión no cambia ninguna convención, solo aplica las existentes.
- Pendiente de actualizar: la fila de `20 - NoSQL Injection` en `references/mapeo-paths.md` (pasa de 10 a 18 notas, más la entrada de Tools).
