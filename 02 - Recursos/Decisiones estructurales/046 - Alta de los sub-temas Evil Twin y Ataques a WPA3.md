---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-16
Estado: Aceptada · deuda de los Level-2 `10`-`12` resuelta por [[047 - Alta de Portales cautivos, Operativa de campo y los tres Level-2 senior]] · nomenclatura resuelta por [[048 - Nomenclatura del área inalámbrica y hogar de las imágenes]]
---

## Contexto

El área `Red Team/Hacking Wi-Fi/` cubría los módulos 291 (Evil Twin) y 304 (WPA3) de la CWPE de forma dispersa: tres notas sueltas dentro de `09 - Wi-Fi corporativo/` (`04 - Evil twin y portales hostiles`, `05 - WPA3 en modo transición y downgrade`, `06 - WPA3-SAE - fuerza bruta online y sus límites`, `07 - Karma y MANA`, `08 - WPA2-Enterprise, evil twin y robo de credenciales`). Eran playbooks de engagement correctos, pero no cubrían la mecánica: ni el intercambio SAE trama a trama, ni OWE, ni la pila real de un AP hostil, ni el portal hostil sin interacción.

Los cinco módulos pendientes del path son **Tier III** y la API devuelve HTTP 403 para su contenido, así que ambos sub-temas se escribieron desde fuentes primarias (código de hostap 2.12, `core/cli.py` de EAPHammer, READMEs y la API de GitHub), no desde el material de HTB.

## Decisión

Crear dos Level-2 nuevos bajo `Red Team/Hacking Wi-Fi/`, con la numeración que la fórmula `familia` de `Wi-Fi Pentesting.base` ya reservaba:

- `04 - Evil Twin/` → 12 notas (`00`–`11`) + `Evil Twin.base`.
- `05 - Ataques a WPA3/` → 14 notas (`00`–`13`) + `WPA3.base`.

Las notas preexistentes de `09 - Wi-Fi corporativo/` **se quedan donde están** y pasan a ser explícitamente los playbooks de engagement, con un párrafo de entrada que remite al sub-tema correspondiente.

## Alternativas descartadas

- **Mover `09/04`, `09/05` y `09/06` a los sub-temas nuevos** — hay 11 enlaces entrantes sólo a `09/05` desde todo el vault; mover obliga a renumerar `09` (dejando hueco en 04-06 o renombrando siete notas más) y a recoser la cadena Zettelkasten. El coste de rotura supera la ganancia de pureza temática.
- **Un único Level-2 `04 - Evil Twin y WPA3/`** — son superficies de ataque distintas con arsenales distintos; juntarlas daría 26 notas en un solo `.base`, muy por encima de lo que el resto del vault maneja.
- **Duplicar DNS spoofing y SSL stripping dentro de `04 - Evil Twin/`** — ya están cubiertos en `Red Team/Hacking de protocolos/02 - MITM a nivel de red/` y en `Hacking web/26 - HTTPs-TLS/08 - SSL Stripping`. Se cross-linkea; la nota `06 - Del AP hostil al MITM` cubre sólo lo específico del Wi-Fi (qué se obtiene, NTLM, IPv6, DoH).
- **Esperar a tener acceso a los módulos de HTB** — los cinco pendientes son Tier III y no hay fecha. Escribir desde fuentes primarias produce además mejor material, que es el eje 1 del vault.

## Consecuencias

- `Wi-Fi Pentesting.base` clasifica ambos sin tocar la fórmula: `/04 - ` → 291, `/05 - ` → 304.
- Las vistas transversales *Detección y evasión* y *Arsenal* del Level 0 recogen las cuatro notas nuevas con `Tipo/Deteccion` y `Tipo/Arsenal`.
- Dos erratas propias corregidas de paso: la fila de `--transition-*` de EAPHammer (es de **OWE**, no del downgrade de WPA3-SAE) en las dos notas de la herramienta, y la afirmación de que no existía herramienta para el canal lateral de *Dragonblood* (existe: `dragontime`, con el requisito de Atheros + `ath_masker`).
- **Deuda abierta (resuelta por el ADR 047)**: los Level-2 `10 - Ataques a nivel de trama`, `11 - Wi-Fi 6E, 7 y MLO` y `12 - Rastreo e inteligencia inalámbrica`, acordados para el bloque siguiente, **no** están contemplados en la fórmula `familia` y caerían en "· Sin clasificar". Hay que añadirles una rama (p. ej. *"6 · Más allá del path"*) antes o al crearlos. Ya hay wikilinks fantasma al sub-tema de 6 GHz desde tres notas, deliberados.
- La decisión de nomenclatura del área quedó **resuelta** en el [[048 - Nomenclatura del área inalámbrica y hogar de las imágenes]]: se mantiene `Hacking Wi-Fi/` y el resto del espectro irá a un área hermana `Hacking inalámbrico/` cuando exista contenido no-Wi-Fi.
