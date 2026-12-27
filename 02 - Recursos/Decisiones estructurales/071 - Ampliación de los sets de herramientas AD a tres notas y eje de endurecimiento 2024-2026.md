---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-26
Estado: Aceptada
---

## Contexto

Dos problemas salieron a la vez al revisar el área de Active Directory con criterio senior de 2026.

El primero: cinco sets de herramientas (PowerView, Mimikatz, Rubeus, Certipy, impacket) estaban en **dos notas** de ~450 palabras cada una, con el patrón «para hacer X usa la herramienta Y» que el encargo pedía erradicar. Dos notas no dan para explicar una herramienta con la que se trabaja a diario.

El segundo, más grave: el vault documentaba el endurecimiento del PAC de **2021-2023** y nada posterior. Faltaban por completo dos oleadas de Microsoft —`CVE-2024-26248`/`CVE-2024-29056` (Network Ticket Logon) y `CVE-2025-26647` (NTAuth store)— y, con ellas, el dato que invalida la premisa clásica del silver ticket: Rubeus documenta que el *FullPacChecksum* «is included by default in any tickets not secured with the krbtgt key», de modo que <mark>un silver ticket moderno también necesita la clave de `krbtgt`</mark>.

## Decisión

**Sets de herramientas**: pasar de dos a **tres notas** los cinco sets, con la tercera dedicada a lo que la herramienta hace y nadie explica — `02 - El flag _opsec de Rubeus…`, `02 - Shadow credentials y cuentas de máquina con Certipy`, `02 - ntlmrelayx - la navaja del relay NTLM`. Para PowerView y Mimikatz no se añade tercera nota: su problema no era extensión sino precisión (estado de mantenimiento, comandos no documentados), y se resolvió dentro de las existentes.

**Endurecimiento**: concentrar el calendario en `00 - Fundamentos de AD/05 - El PAC por dentro` como fuente única, y que las notas de técnica (`60`, `61`, `62`) lo citen en vez de repetirlo. Añadir al playbook (`80`) una tabla consolidada «lo que ya no funciona», con fecha de enforcement por técnica.

## Alternativas descartadas

- **Una nota por comando de cada herramienta** — daría 15-20 notas por set, con el índice `.base` inservible y la cadena Zettelkasten imposible de recorrer. La partición por *tema operativo* (OPSEC, un ataque concreto, un script estrella) agrupa mejor.
- **Un área nueva «Endurecimiento de Windows»** que centralizase todas las KB — se descartó porque el calendario solo tiene sentido pegado a la técnica que mata. Una tabla de fechas sin el ataque al lado no se consulta nunca.
- **Tercera nota también para PowerView y Mimikatz, por simetría** — habría obligado a rellenar. El criterio es la necesidad, no la uniformidad.
- **Corregir el silver ticket en silencio** — era la opción cómoda, pero la premisa errónea («basta la clave del servicio») está en todo el material de la industria y merece el contraste explícito, con la cita que lo desmiente.
- **Dar por muertas las técnicas con fecha de enforcement pasada** — se rechazó: ninguna fuente de Microsoft describe el parque real, y descartar algo vivo cuesta más caro que intentar algo muerto. La tabla del playbook lleva esa advertencia incorporada.

## Consecuencias

- Tres notas nuevas de herramienta (~950, ~865, ~986 palabras) y una de Rubeus; cadenas `prev`/`next` recosidas en los tres sets.
- `61 - Silver ticket` cambia de premisa, no solo de detalle: su `Descripción` y su sección «El límite» se reescribieron.
- Se añadió el eje de endurecimiento a `05 - El PAC por dentro` (1850 palabras, cerca del techo: **candidata a partir** si crece más).
- Queda **tensión conocida**: la tabla del playbook duplica fechas que viven en las notas de técnica. Se aceptó la duplicación porque el playbook se consulta en modo atasco y mandarlo a siete notas distintas lo haría inútil. Si las fechas cambian, hay que tocar los dos sitios.
- Corregido un fallo propio de sintaxis: `[[MS-PAC] §…](url)` arranca como wikilink en Obsidian. Las citas de especificaciones no pueden abrir con doble corchete.
