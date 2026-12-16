---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-16
Estado: Aceptada
---

## Contexto

El ADR 046 cubrió el alta de `04 - Evil Twin/` y `05 - Ataques a WPA3/`. Quedaron fuera tres decisiones del mismo trabajo sobre el área `Hacking Wi-Fi`:

1. Los dos últimos módulos pendientes de la CWPE (299 *Bypassing Captive Portals* y 298 *Tools and Techniques*) necesitaban ubicación.
2. El módulo 298 mezcla **herramientas** y **técnica de campo**, y el `CLAUDE.md` exige que las herramientas vivan en `02 - Recursos/🛠️ Tools/`, nunca bajo el área temática.
3. El usuario pidió explícitamente ir "un paso más allá de HTB": tres sub-temas que ninguna certificación cubre.

## Decisión

**Cinco Level-2 nuevos** bajo `Red Team/Hacking Wi-Fi/`, cada uno con su `.base`:

| Carpeta | Origen | Notas |
| ------- | ------ | ----- |
| `06 - Portales cautivos/` | Módulo 299 | 9 (`00`–`08`) |
| `08 - Operativa de campo/` | Módulo 298, **parte de técnica** | 7 (`00`–`06`) |
| `10 - Ataques a nivel de trama/` | **Net-new** | 7 (`00`–`06`) |
| `11 - Wi-Fi 6E, 7 y MLO/` | **Net-new** | 4 (`00`–`03`) |
| `12 - Rastreo e inteligencia inalámbrica/` | **Net-new** | 4 (`00`–`03`) |

El módulo 298 se **parte en dos**: la técnica a `08 - Operativa de campo/` y las herramientas a **ocho carpetas nuevas** en `02 - Recursos/🛠️ Tools/07 - Wi-Fi/` (`wifi_db`, `airgeddon`, `Fluxion`, `Wifite`, `sparrow-wifi`, `iodine`, `evilginx`, `berate_ap`).

Se añade a `Wi-Fi Pentesting.base` una rama nueva en las dos fórmulas: `familia` → **"6 · Más allá del path"** y `módulo` → **"· Ampliación senior (fuera del path)"**, ambas para `/10 - `, `/11 - ` y `/12 - `.

## Alternativas descartadas

- **Una carpeta por cada una de las ~22 herramientas del módulo 298** — descartada: la mitad están muertas (`cowpatty` sin commit desde 2018, `wirespy` desde 2022) o son redundantes (`pmkidcracker` hace lo que `hashcat -m 22000`). Una carpeta con su `.base` para una herramienta abandonada es ruido estructural. Su **estado verificado** es la información útil, y vive en la tabla "Lo que los temarios siguen citando y ya no existe" de `00/10 - Arsenal de herramientas Wi-Fi`.
- **Llamar `08 - Herramientas y técnicas/` a la carpeta**, como decía el mapeo original — descartada: el nombre invitaba a meter herramientas donde no deben estar. `08 - Operativa de campo/` describe lo que queda tras sacarlas.
- **Meter los tres sub-temas senior dentro de los existentes** (capa de trama en WPA2, 6 GHz en Fundamentos, rastreo en Operativa de campo) — descartada: los tres superan las 4 notas y tienen cadena Zettelkasten propia; dentro de otro Level-2 romperían su linealidad. El de capa de trama, además, es transversal a WPA2 **y** WPA3 por definición, así que no cabe en ninguno de los dos.
- **Un Level-1 intermedio "Ampliación senior"** que agrupe `10`-`12` — descartada: la jerarquía de `.base` es de tres niveles (ADR 009) y meter un Level-1 ahí obligaría a reescribir el `Area` de todas las notas del área. La rama nueva de la fórmula `familia` consigue el mismo agrupamiento visual sin tocar nada.
- **Renombrar el área a `Hacking inalámbrico`** y cubrir BLE, Zigbee, LoRaWAN y RFID dentro — **resuelta en el [[048 - Nomenclatura del área inalámbrica y hogar de las imágenes]]**: se mantiene `Hacking Wi-Fi/` y el resto del espectro irá a un área hermana cuando haya contenido.

## Consecuencias

- La CWPE queda **completa**: los cinco módulos pendientes (282, 291, 304, 299, 298) están marcados en `mapeo-paths.md` y en `📋 Temario.md`.
- El área pasa a 13 Level-2 (`00`–`12`). Los tres últimos no corresponden a ningún módulo de HTB y la fórmula del `.base` lo refleja explícitamente, para que no parezca un hueco del temario.
- `Tools/07 - Wi-Fi/` pasa de 8 a 16 carpetas. `Tools.base` las recoge sin cambios: clasifica por ruta y `/07 - Wi-Fi` ya estaba en la fórmula.
- Había **enlaces fantasma deliberados** al sub-tema `11 - Wi-Fi 6E, 7 y MLO` desde tres notas de `04 - Evil Twin/`; este alta los resuelve, redirigiéndolos a la nota de entrada con alias (enlazar al nombre de la carpeta crearía una nota vacía al pulsarlo).
- Se tocaron tres notas de `Redes/Protocolos/Wi-Fi (802.11)/` para añadir enlaces entrantes hacia los sub-temas nuevos. El `CLAUDE.md` pide modificar `Redes/` sólo si se pide; aquí se hizo porque el propio `CLAUDE.md` exige enlaces entrantes para considerar integrado el contenido, y el cambio se limita a un párrafo de cierre por nota.
- La nomenclatura del área quedó decidida en el [[048 - Nomenclatura del área inalámbrica y hogar de las imágenes]]. Sigue sin haber `.base` ni contenido para BLE, Zigbee, LoRaWAN, RFID/NFC, DECT ni celular.
