---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-16
Estado: Aceptada
---

## Contexto

Dos deudas abiertas que compartían raíz —dónde vive una cosa y cómo se llama— y que bloqueaban el cierre del área Wi-Fi:

1. **Nomenclatura**: al abrir la ampliación senior se eligió "área inalámbrica completa" (renombrar `Hacking Wi-Fi/` → `Hacking inalámbrico/` y meter dentro BLE, Zigbee/Thread, LoRaWAN, RFID/NFC, DECT y celular). La recomendación registrada en los ADR 046 y 047 era la contraria: dos áreas hermanas. Quedó sin ejecutar.
2. **Imágenes**: en diciembre de 2026 HTB retiró la ruta `academy.hackthebox.com/storage/`, lo que dejó **136 imágenes rotas** repartidas en 12 áreas del vault. La causa no fue el cambio de HTB sino la política: la skill `pkm-note-format` mandaba enlazar las imágenes de HTB "por URL pública".

## Decisión

**Nomenclatura**: se mantiene `Red Team/Hacking Wi-Fi/`. El resto del espectro irá a un área hermana `Red Team/Hacking inalámbrico/` **cuando exista contenido no-Wi-Fi**, no antes.

**Imágenes**: nunca se enlaza a una URL remota. Toda imagen se descarga a `03 - Archivos/Images/<Tema>/`, anidando por sub-tema, y se referencia con ruta relativa a la raíz del vault conservando el texto alternativo. Se descargaron las **131** que seguían existiendo, en 25 carpetas nuevas (38 MB).

**Tags**: las 9 notas de `00 - Fundamentos` que llevaban el tag paraguas plano `Wi-Fi` pasan a la familia jerárquica, repartidas por contenido: `Wi-Fi/802.11` para las de protocolo y `Wi-Fi/Operativa` para las de hardware y herramientas.

## Alternativas descartadas

- **Renombrar el área a `Hacking inalámbrico`** — descartada: el renombrado arrastra 135 notas, 13 `.base`, el campo `Area` de cada nota y 233 enlaces, y a cambio deja un área llamada "inalámbrico" que durante meses sólo contendría Wi-Fi. La CWPE es una certificación **de Wi-Fi**; mezclarla con BLE o RFID diluye el mapeo con el path de HTB que vive en `mapeo-paths.md`. Dos áreas hermanas dan el mismo alcance sin coste de migración y permiten cadenas Zettelkasten independientes, que es lo que de verdad importa: la cadena de Wi-Fi no tiene por qué pasar por Zigbee.
- **Crear ya `Hacking inalámbrico/` vacío con sus `.base`** — descartada: el `CLAUDE.md` prohíbe `.base` vacíos por adelantado, y un área sin notas es ruido en el Level 0.
- **Un Level-1 `Inalámbrico` que agrupe Wi-Fi y el resto del espectro** — descartada por el mismo motivo que en el ADR 047: la jerarquía de `.base` es de tres niveles (ADR 009) y un Level-1 ahí obligaría a reescribir el `Area` de las 135 notas.
- **Dejar las imágenes enlazadas al CDN nuevo** (`cdn.services-k8s.prod.aws.htb.systems`) en vez de descargarlas — descartada: es exactamente la decisión que ya falló una vez. El CDN nuevo es igual de ajeno y puede moverse otra vez; además HTB prohíbe redistribuir su contenido, así que el vault local es también el sitio correcto desde el punto de vista de la licencia, siempre que no se publique.
- **Guardar las imágenes en una sola carpeta `HTB/`** — descartada: no sobreviviría al crecimiento y rompería la convención ya existente de `Images/` (`Nmap/`, `Biblioteca/`, `Web-Pentesting/Brute-Force/`), que agrupa por tema o herramienta.
- **Quitar el tag plano `Wi-Fi` también de las 25 notas de `Tools/07 - Wi-Fi/`** — descartada: una herramienta como `aircrack-ng` o `hcxtools` cruza WEP, WPA, WPA3 y captura; asignarle un hijo sería arbitrario. Ahí el tag plano es deliberado, no un descuido. Sí se corrigieron **3 notas** (`airgeddon/01`, `berate_ap/00`, `Fluxion/00`) que llevaban padre **e** hijo a la vez, lo que sí viola la regla del `CLAUDE.md`.

## Consecuencias

- El área Wi-Fi queda cerrada: 13 Level-2, 135 notas, 0 enlaces rotos, 0 imágenes rotas y 0 tags paraguas.
- `03 - Archivos/Images/` pasa de 8 a 25 carpetas y de ~50 ficheros a ~181 (38 MB). Las notas dejan de depender de la infraestructura de HTB para renderizar.
- Las skills `pkm-note-format` (§ Imágenes, reescrita) y `htb-extraction-workflow` quedan actualizadas con el CDN actual y con la obligación de descargar. El mapeo es `storage/modules/<id>/<file>` → `cdn.services-k8s.prod.aws.htb.systems/content/modules/<id>/<file>`: **mismo nombre de fichero**.
- Queda **una** imagen irrecuperable: `148/handling_process.png` devuelve 403 de S3 (clave inexistente) con cualquier variante de nombre. Se sustituyó por un diagrama Mermaid propio del ciclo NIST en `Blue Team/00 - Manejo de incidentes/🚨⚙️ Proceso de manejo de incidentes.md`, que además deja explícito el retorno de contención a análisis que la imagen original no marcaba bien.
- Los dos `.zip` que las notas descargan por `wget`/`requests` (`144/ReconSpider.v1.2.zip`, `292/KDD_dataset.zip`) siguen en el CDN y se reapuntaron al host nuevo; no se guardan en el vault porque son material de laboratorio, no ilustraciones.
- **Deuda que se cierra**: la nomenclatura deja de estar pendiente en los ADR 046 y 047. No hay contenido para BLE, Zigbee, LoRaWAN, RFID/NFC, DECT ni celular, y crear el área hermana es el disparador para cuando lo haya.
