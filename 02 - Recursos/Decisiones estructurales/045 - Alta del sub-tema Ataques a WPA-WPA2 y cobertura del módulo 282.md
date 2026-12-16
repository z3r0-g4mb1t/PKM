---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-16
Estado: Aceptada
---

## Contexto

El área `Red Team/Hacking Wi-Fi/` cubría WPS, WEP, cracking de PSK y Wi-Fi corporativo, pero **no tenía sub-tema propio para WPA/WPA2**, que es el protocolo mayoritario del parque real y el módulo HTB 282 del path CWPE. El material estaba repartido: la teoría del 4-way handshake en `Redes/Protocolos/Wi-Fi (802.11)/03`, el crackeo en `07 - Cracking de contraseñas Wi-Fi/`, y el evil twin de Enterprise en `09 - Wi-Fi corporativo/`. Faltaba el eslabón intermedio: **cómo se decide qué atacar leyendo el RSN IE, cómo se consigue el material y qué hacer cuando PMF lo impide**.

Además, los cinco módulos pendientes del path (282, 291, 304, 299, 298) son **Tier III y están bloqueados** (500 cubos): no hay acceso al contenido, sólo al índice de secciones por la API v3.

## Decisión

Crear `Red Team/Hacking Wi-Fi/03 - Ataques a WPA-WPA2/` como **Level 2** con `WPA2.base` y 15 notas (`00`–`14`), redactadas **desde fuentes primarias** (código de hashcat, hostap y hcxdumptool; RFCs 3748/9190; registro de IANA; *Display Filter Reference* de Wireshark) en lugar de desde HTB.

La numeración `03` se eligió porque la fórmula `familia` del `.base` Level 1 ya la mapeaba a *"Ataques al cifrado y a la autenticación"* y la fórmula `módulo` a *"282 · Attacking WPA/WPA2"*: **el hueco ya estaba reservado en el índice**, sin tocar filtros.

El reparto respecto a los sub-temas vecinos:

| Dónde | Qué queda ahí |
| - | - |
| `Redes/Protocolos/Wi-Fi (802.11)/03` | Cómo *funciona* RSN y el handshake |
| **`03 - Ataques a WPA-WPA2/`** | Cómo se *elige* y se *consigue* el vector |
| `07 - Cracking de contraseñas Wi-Fi/` | Qué se hace con el hash una vez capturado |
| `09 - Wi-Fi corporativo/` | El playbook del engagement, no la técnica |

Cinco de las quince notas son **net-new respecto a HTB**: `02` (alternativas a la deauth con PMF activo), `04` (802.11r/FT-PSK como material crackeable desde hashcat 8), `05` (TKIP, Beck-Tews y el DoS de Michael), `13` (detección y evasión) y `14` (arsenal).

## Alternativas descartadas

- **Ampliar `07 - Cracking de contraseñas Wi-Fi/`** — ya tiene 12 notas y su eje es el *crackeo*, no la obtención. Mezclar 802.1X, EAP downgrade y PEAP relay ahí habría roto la coherencia del sub-tema y lo habría llevado a 25+ notas, muy por encima del umbral de partición.
- **Meter todo en `09 - Wi-Fi corporativo/`** — ese sub-tema es el *playbook de engagement* (alcance, informe, valor para el cliente). La técnica de EAP downgrade no es un paso de metodología, es una técnica reutilizable fuera del contexto corporativo.
- **Esperar a desbloquear el módulo 282** — supondría dejar el hueco central del área vacío indefinidamente, y el contenido de HTB es borrador de partida, no la fuente. Las verificaciones de esta sesión (hashcat 8.x, `hostapd-mana` 2.12, `air-hammer` muerto desde 2016) muestran que el material propio ya supera lo que el módulo cubriría.
- **Dos sub-temas separados, PSK y Enterprise** — se descartó porque el reconocimiento es común (se lee el mismo RSN IE y el mismo AKM para decidir la rama) y partirlo obligaría a duplicar las notas `00` y `01`.

## Consecuencias

- El Level 1 `Wi-Fi Pentesting.base` recoge el sub-tema **sin cambios de filtro**: las fórmulas ya contemplaban `/03 - `.
- La cadena Zettelkasten es **autocontenida** en la carpeta (`00` con `prev` vacío, `14` con `next` vacío), igual que el resto de sub-temas del área, así que no hubo que recoser vecinos.
- Enlaces entrantes añadidos desde `Redes/Protocolos/Wi-Fi (802.11)/03`, `00 - Fundamentos/03`, `07 - Cracking/00`, `09 - Corporativo/03` y `09 - Corporativo/08`.
- Propagadas las erratas y desactualizaciones halladas a 11 notas existentes (versiones de la cadena `hcx`/`hashcat` 7.1.2 → 8.1.0, retirada del modo 37100, retirada de `whoismac`, `hostapd-mana` ya no congelado en 2019).
- `📋 Temario.md` y `references/mapeo-paths.md` marcan el módulo 282 como completado; `references/notas-cwpe.md` recoge los índices de los cinco módulos bloqueados y el estado verificado del ecosistema.
- Las vistas transversales *Detección y evasión* y *Arsenal* del Level 1 recogen las notas `13` y `14` automáticamente por sus tags `Tipo/Deteccion` y `Tipo/Arsenal`.
- **Pendiente**: los Level-2 `04` (291 Evil Twin), `05` (304 WPA3), `06` (299 Portales cautivos) y `08` (298 Tools, previsto como *Operativa de campo*) siguen sin crear; sus números **ya están reservados** por ambas fórmulas del Level 1, verificado el 2026-12-16.
- **Deuda conocida**: los Level-2 senior previstos fuera del path (`10` Ataques a nivel de trama, `11` Wi-Fi 6E/7 y MLO, `12` Rastreo e inteligencia inalámbrica) **no están en la fórmula `familia`** y caerían en *"· Sin clasificar"*. Al crearlos hay que añadir una rama más a `familia` (p. ej. *"6 · Más allá del path"*) y dejarlos sin módulo asociado en `módulo`.
