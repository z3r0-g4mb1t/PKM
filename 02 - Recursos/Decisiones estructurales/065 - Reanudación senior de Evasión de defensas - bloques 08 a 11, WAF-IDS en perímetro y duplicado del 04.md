---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

El área `Red Team/Evasión de defensas/` llevaba en pausa desde el ADR 029 con dos cadenas paralelas: el bloque `00 - Evasión de perímetro de red` (notas 00–09, completo) y la cadena de endpoint (notas 00–11 escritas, bloques 04–09 con solo `.base` huérfanos). Había **17 notas fantasma** (`12`–`30`) enlazadas desde el contenido existente pero nunca escritas, con huecos de numeración en `19` y `27`, y **cero enlaces entrantes externos** a esa parte: un bloque que prometía contenido inexistente.

Además, el contenido escrito —muy bueno— estaba anclado a *Evading EDR* (2023) y no recogía el salto defensivo de 2024–2026: ASR en bloqueo por defecto, HVCI de serie, Credential Guard por defecto desde Windows 11 22H2, *tamper protection*, control de aplicaciones y la **Windows Endpoint Security Platform** anunciada en Ignite 2026. Faltaban por completo Linux/eBPF y el tratamiento a fondo de WAF, IDS, IPS y NDR que el usuario pidió explícitamente.

## Decisión

Cerrar la cadena de endpoint completa (notas `12`–`36`) y ampliar la de perímetro, con esta estructura final:

| Bloque | Notas |
| - | - |
| `00 - Evasión de perímetro de red` | 00–08 (existentes) + **09 WAF por dentro** + **10 IDS/IPS/NDR por dentro** + 11 Arsenal (renumerado desde 09) |
| `01 - Fundamentos` | 00–03 + **04 Enumerar las defensas del objetivo** |
| `02 - Hooking` · `03 - Callbacks` | 04–06 · 07–11 (existentes) |
| `04 - Minifilters y filtros de red` | 12, 13 |
| `05 - ETW y Threat Intelligence` | 14, 15, 16 |
| `06 - Scanners, AMSI y ELAM` | 17, 18, **19 HWBP/VEH**, 20 |
| `07 - Tradecraft moderno` | 21–26 + **27 Firma, reputación y MOTW** + **28 Guardrails de ejecución** |
| **`08 - Defensas modernas de Windows`** (nuevo) | 29 App Control, 30 ASR, 31 Credential Guard/VBS/HVCI, 32 Tamper protection |
| **`09 - EDR en Linux`** (nuevo) | 33 Telemetría, 34 Evasión de eBPF |
| `10 - Caso práctico` (era `08`) | 35 Ataque detection-aware |
| `11 - Arsenal` (era `09`) | 36 Arsenal de evasión de endpoint |

Decisiones estructurales concretas:

1. **Dos carpetas nuevas** (`08 - Defensas modernas de Windows`, `09 - EDR en Linux`) con su `.base` Level 2 canónico. El Level 1 `Evasión de defensas.base` filtra por `file.folder.startsWith(...)`, así que no necesitó edición.
2. **Renumerado de dos carpetas vacías** (`08 - Caso práctico`→`10`, `09 - Arsenal`→`11`), coste cero: solo contenían su `.base`.
3. **La nota 24 se partió en dos**: una nota temprana de inventario (`01 - Fundamentos/04 - Enumerar las defensas del objetivo`, lo barato y de primer paso) y la original (`24 - Reconocimiento de defensas y perfilado del EDR`, perfilado por sensor en lab). Decidir el plan exige el inventario *antes* del bloque de hooking, no después del de kernel.
4. **Se acepta un `04` duplicado** en la cadena de endpoint: `01 - Fundamentos/04 - Enumerar las defensas del objetivo` y `02 - Hooking/04 - Function-hooking DLLs`. Ver alternativas.
5. **Renumerado del arsenal de perímetro** `09`→`11` para hacer sitio a las notas de WAF e IDS (3 enlaces entrantes, todos dentro de la propia carpeta).
6. **La nota `28 - Guardrails de ejecución y alcance del payload` se añade al final del bloque 07**, con renumerado **+1** de los bloques 08–11 (`28`→`29` … `35`→`36`). Coste medido antes de ejecutar: 44 wikilinks, de los que solo 5 caían fuera del área. Se renumeró en vez de aceptar un hueco porque un número ausente parece contenido perdido, mientras que el duplicado del `04` (decisión 4) es solo cosmético.

## Alternativas descartadas

- **Renumerar toda la cadena de endpoint para eliminar el `04` duplicado.** Habría exigido tocar 24 notas y ~60 wikilinks por un problema puramente cosmético: Obsidian resuelve por nombre completo, no por prefijo, así que los dos `04` no colisionan técnicamente. El coste/beneficio no sale.
- **Meter la nota de inventario como `03b` o `04 - Enumerar…` dentro del bloque de Hooking.** Rompe la lógica: el inventario es un fundamento, no una técnica de hooking, y la cadena `prev`/`next` lo coloca antes de `04 - Function-hooking DLLs` sin ambigüedad.
- **No partir la nota 24.** Dejaba el inventario de defensas después de todo el bloque de kernel, cuando es lo primero que se hace en una operación real. El orden de la cadena *es* la pedagogía del área.
- **Un bloque único «Defensas modernas» con Windows y Linux juntos.** Son modelos de sensor distintos (callbacks/ETW vs eBPF/LSM) y audiencias distintas; mezclarlos habría producido una carpeta de seis notas sin hilo conductor.
- **Crear un área nueva para WAF/IDS/IPS.** El bloque `00 - Evasión de perímetro de red` ya trataba el tema por encima; profundizar ahí mantiene la cadena y evita duplicar el marco legal y de OPSEC.
- **Añadir también una nota de detección de entorno de análisis** (anti-VM, anti-debug, artefactos de hipervisor). Se escribió y se retiró: en la ejecución derivó a un catálogo de implementación de anti-análisis —offsets del PEB, clases de `NtQueryInformationProcess`, tablas de artefactos por hipervisor— más propio de desarrollo de malware que de los apuntes de un operador. Lo que sí tenía valor de esa propuesta (por qué el anti-VM es contraproducente en un red team y qué se hace en su lugar) está recogido dentro de la nota 28.
- **Notas separadas de «Arsenal» por bloque.** Un único `36 - Arsenal de evasión de endpoint` organizado **por sensor atacado** (no por popularidad) evita 8 notas de listas y refleja la decisión real que se toma en una operación.

## Consecuencias

- **25 notas nuevas**, la cadena de endpoint cerrada de `00` a `36` con una sola cabeza y una sola cola, verificada. Cero wikilinks rotos en el área.
- **Erratas corregidas en notas existentes**: 4 desajustes de alias en las notas 10 y 11 de `03 - Callbacks de kernel`, el enlace fantasma a la nota 28 inexistente, redirigido a la 35, en la nota 03, y dos enlaces rotos a Active Directory (`26 - Kerberoasting`→`28`, `31 - DCSync`→`33`) que también afectaban a notas preexistentes.
- **Afirmación sin verificar retirada**: la nota 10 afirmaba que la regla ASR de LSASS «pasó a Block por defecto en 2022». No se pudo confirmar contra Microsoft; se sustituyó por lo que sí está documentado (bloquea el *acceso a memoria*, no la ejecución, y es redundante con `RunAsPPL`).
- **Pasada de verificación posterior (mismo día)**, con estos arreglos adicionales:
  - **Error factual en la nota 31**: se documentaban los valores `3` y `4` como estados de `SecurityServicesRunning`, cuando pertenecen a `AvailableSecurityProperties`, que usa otra escala. Corregido y añadida la distinción `Configured` vs `Running`, que es la que de verdad decide.
  - **Referencia fabricada en las notas 19 y 36**: el repositorio `Ebyte-amsi-patchless-vehhwbp` no existe. Sustituido por las fuentes reales (`CCob/SharpBlock` y su gist, `vxCrypt0r/AMSI_VEH`, `racoten/BetterNetLoader`) y añadido el dato de detección concreto de CrowdStrike (proveedor `Microsoft-Windows-Kernel-Audit-API-Calls` sobre `NtSetThreadContext`, y el nombre **VEH²**).
  - **Referencias de notas obsoletas por el renumerado**: «las siete notas de este bloque» en `00/08` (el bloque tiene 12) y «las treinta y cuatro notas anteriores» en la nota del caso práctico (son 36).
  - **Callout huérfano** en la nota 27 y un bloque de código sin lenguaje en `00/01`.
  - **CVE-2026-58052 reescrito**: el rango de versiones está **en disputa entre NVD, el CVE Record y Debian**; se documenta el desacuerdo y se desarrolla el mecanismo real (colisión de nombre de ADS vía `:Zone.Identifier:$DATA` en RAR5), que es el mejor ejemplo de diferencial de *parser* del área.
- **Notas existentes ampliadas**: `00 - Anatomía de un EDR` (sección WESP), `01 - Mapa de telemetría de Windows` (capa de controles preventivos y puntos ciegos), `02 - Cómo se construye una detección` (agregación y puntuación de riesgo), `07 - Low-and-slow` (sintaxis de `threshold`/`detection_filter` y por qué las dos palancas se multiplican).
- **Ejemplos añadidos donde faltaba el «cómo»**, que era la queja explícita del encargo: `CiTool -lp -json` con `IsEnforced` en la 29 (resuelve auditoría-vs-aplicación en una línea), una regla de Falco completa y diseccionada en la 34 (el bypass está escrito en la propia regla), `memfd_create` + `execveat` con su comprobación de caza en la 34, el snippet de enumeración de hooks reescrito en la 24 (resolución manual del EAT, exports reenviados, y las dos trampas que producen falsos positivos), y la tabla de bytes por tipo de *detour*.
- **Hechos de 2025-2026 incorporados tras la verificación**: Cobalt Strike integró el spoofing de pila de `Draugr` en **BeaconGate / Sleepmask-VS** (junio de 2025) — la técnica pasó de investigación a función de producto, con lo que eso implica para su detección.
- **Enlaces entrantes añadidos** desde Pentesting (`28 - Evasión - AMSI…`), Active Directory (`72 - OPSEC de credential access`) y Hacking web (`02/28 - Origen real tras WAF…` y `05/03/02 - Evasión de filtros y WAF a fondo`). El bloque deja de ser una isla.
- **Ampliación posterior (mismo día)**: la nota `28 - Guardrails de ejecución y alcance del payload` cierra el último hueco temático — el alcance del payload como **disciplina de encargo** (*kill date*, atadura al alcance, filtrado en el redirector, inventario de lo desplegado), con la distinción que ATT&CK hace entre **comprobar** el entorno (una rama condicional, parcheable por quien tenga el binario) y **atarse criptográficamente** a él (T1480.001: sin rama que parchear, porque fuera del objetivo la clave no existe). Incluye el límite profesional, que es lo que la separa del tradecraft de un actor real: la irreversibilidad total es un pasivo, porque el cliente tiene derecho a analizar lo que se ejecutó en su red y el *deconfliction* exige poder demostrar qué se ejecutó.
- **Pendiente**: el stub vacío `Blue Team/03 - IDS e IPS/IDS-IPS.md` (0 palabras) queda señalado, no tocado — decidir si se escribe desde la perspectiva defensiva o se enlaza a las notas 09/10 del área ofensiva.
- **`📋 Temario.md`** y las referencias `mapeo-paths.md` y `mapa-del-vault.md` se actualizan para reflejar que el área sale de pausa.
