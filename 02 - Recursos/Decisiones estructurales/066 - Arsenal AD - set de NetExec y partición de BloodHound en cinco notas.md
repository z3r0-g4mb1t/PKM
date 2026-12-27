---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

La pasada senior del área de Active Directory (ADR 064) destapó que el problema no estaba solo en las notas del área, sino en el arsenal al que delegan. Dos casos concretos:

- **`NetExec` no tenía ninguna nota de herramienta**, pese a que `67 - Arsenal de herramientas AD` lo declara el nº 1 de la «regla del 90%» y pese a que las notas `09` y `11` abren con él. Toda la delegación iba a un sitio vacío.
- **`BloodHound` tenía 3 notas y 1839 palabras** para la herramienta central de cualquier operación en AD, con una nota titulada *«Análisis, aristas y Cypher»* que contenía **dos** consultas Cypher — y las dos escritas contra el esquema legacy (`highvalue`), que la documentación de CE ya no reconoce. La nota `31 - Enumeración de ACLs` delegaba ahí todo el análisis de grafo.

La verificación contra la documentación oficial confirmó además que CE migró el grafo de Neo4j a PostgreSQL (CySQL) en la v9.10, lo que invalida un conjunto amplio de construcciones de Cypher, y que la nota `00` seguía diciendo «v8.x» cuando otra nota del propio vault ya decía v9.10.

## Decisión

1. **Crear el set de `NetExec`** en `02 - Recursos/🛠️ Tools/01 - Recon y escaneo/NetExec/` con 5 notas y su `.base` Level 2: gramática de invocación, enumeración, spraying y volcado, ejecución y movimiento lateral, módulos y `nxcdb`.
2. **Partir `BloodHound` de 3 a 5 notas**, renombrando `02 - Análisis, aristas y Cypher` → `02 - Las aristas de BloodHound y qué técnica es cada una` y creando `03 - Cypher en BloodHound CE - el lenguaje y sus límites` y `04 - Recetario de Cypher ofensivo`.
3. **No escribir ningún flag ni propiedad que la documentación oficial no confirme**, y marcar explícitamente en la nota los que quedan sin confirmar (`owned`, `admincount`, `--Stealth` y su alcance real).

## Alternativas descartadas

- **NetExec en `06 - Explotación`, junto a `impacket`** — es donde encaja por ser un framework multiprotocolo de ataque. Descartada porque su uso dominante en este vault es la enumeración (notas `09` y `11` lo usan como punto de entrada) y porque en `01` queda junto a los otros dos sets de enumeración de AD, `PowerView` y `BloodHound`. La mitad de ejecución/explotación ya la cubre `impacket` en `06`.
- **Una sola nota de Cypher** — habría quedado en ~2500 palabras mezclando referencia del lenguaje con recetario operativo. Se parten porque se consultan en momentos distintos: los límites del lenguaje se leen una vez, el recetario se abre durante el engagement.
- **Dejar el Cypher en las notas del área de AD** (`31 - Enumeración de ACLs`) — rompe la regla 3 de `CLAUDE.md` (las herramientas van siempre en `Tools/`) y duplicaría el contenido en cuanto otra nota del área lo necesitase.
- **Corregir solo `highvalue` → `Tag_Tier_Zero`** sin tocar el resto — insuficiente: el cambio de motor invalida también `CASE`, `UNION`, `CALL`, las *list comprehensions* y los `apoc.*`, y sin documentarlo se seguirían pegando consultas rotas desde blogs.

## Consecuencias

- `Tools.base` recoge `NetExec.base` automáticamente (filtra por `.base` bajo la carpeta `Tools`), así que no hubo que tocarlo. **Pendiente, flaggeado y no corregido**: su fórmula de categoría encadena `if` hasta `10 - Seguridad de IA`, de modo que `11 - C2 y post-explotación` cae en «Sin clasificar».
- El renombrado de la nota `02` obligó a recoser 5 enlaces entrantes (las notas `00` y `01` del propio set, y las notas AD `11`, `31` y `80`). Verificado a 0 rotos.
- Se añadieron enlaces entrantes a NetExec desde `67 - Arsenal de herramientas AD`, `09 - Enumeración inicial del dominio` y `11 - Enumeración con credenciales`.
- `pkm-copilot/references/mapa-del-vault.md` actualizado con ambos sets.
- Queda el precedente para los sets pendientes (`Responder`, `Kerbrute`, `Snaffler`, `bloodyAD`): 4-6 notas, flags citados de documentación oficial, y lo no confirmado marcado como tal en la propia nota en vez de omitido en silencio.
