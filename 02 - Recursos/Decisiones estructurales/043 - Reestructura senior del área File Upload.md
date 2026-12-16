---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-15
Estado: Aceptada
---

## Contexto

El área `Red Team/Hacking web/07 - File Upload` tenía 11 notas, todas fechadas 2026-06-21 y extraídas del módulo *File Upload Attacks* de HTB (CPTS). El contenido cubría bien el eje clásico —cliente → extensión → `Content-Type` → magic bytes → contenido— pero concentraba en **una sola nota** (`07 - Vectores avanzados`) tres superficies que no tienen nada que ver entre sí (procesamiento server-side, archivos comprimidos y *race conditions*), y **omitía por completo** tres que hoy deciden la viabilidad de un ataque real:

- Qué pasa cuando el servidor **devuelve** el fichero (origen, `Content-Type`, `Content-Disposition`, Service Workers).
- El patrón dominante en apps modernas: el cliente sube **directo al almacenamiento** (presigned URL, POST policy, SAS, `tus`).
- La **telemetría** que deja el ataque y el estado real de la evasión (los ejes 2 y 3 del vault no estaban materializados en el área).

## Decisión

Pasar el área de 11 a 16 notas, renumerando para dejar hueco en el tramo medio y conservar el orden didáctico:

| Nº | Nota | Origen |
| - | - | - |
| 00–06 | sin cambios de número | — |
| 07 | Procesamiento server-side — ImageMagick, Ghostscript y Upload2Shell | reescritura de `07 - Vectores avanzados` |
| 08 | Archivos comprimidos y documentos — ZIP Slip, symlinks y XXE en OOXML | **nueva** |
| 09 | Nombre de fichero y race conditions | **nueva** |
| 10 | El fichero servido — sniffing, Content-Disposition y Service Workers | **nueva** |
| 11 | Subida directa a almacenamiento — presigned, POST policy, SAS y tus | **nueva** |
| 12 | Detección y metodología en entornos reales | ex-`08` |
| 13 | Telemetría y evasión — antivirus, EDR y `disable_functions` | **nueva** (`Tipo/Deteccion`) |
| 14 | Prevención de File Upload Attacks | ex-`09` |
| 15 | Arsenal de herramientas para File Upload | ex-`10` |

Las notas `00` a `06` conservan su número porque concentran casi todos los enlaces entrantes del vault; el renumerado se limita al tramo que apenas tenía referencias externas (2 en total, ambas a `10 - Arsenal`).

## Alternativas descartadas

- **Ampliar `07 - Vectores avanzados` en vez de partirla.** Habría superado con mucho el techo de densidad del vault (solo el material verificado de Ghostscript + ZIP Slip + TOCTOU pasa de 4.000 palabras) y mezclaría tres modelos mentales distintos en una nota.
- **Crear un sub-tema hermano `File Upload Avanzado`** con las cinco notas nuevas, como se hizo en XSS. Descartado: aquí no hay un salto de nivel, sino **continuidad del mismo flujo** (el fichero entra, se procesa, se guarda, se sirve). Partirlo rompería la cadena Zettelkasten justo donde más se lee seguida.
- **No renumerar y añadir las nuevas al final** (`11`–`15`). Descartado: dejaría la nota de prevención y la de arsenal en medio del tramo técnico, contra la convención del resto del vault, donde detección → prevención → arsenal cierran siempre el sub-tema.
- **Una nota de telemetría transversal para todo `Hacking web`** en vez de una por área. Descartado por decisión previa del usuario: la huella de un *file upload* (creación de fichero en webroot, proceso hijo del intérprete) no se parece a la de un XSS ni a la de una SQLi.

## Consecuencias

- **Cadena Zettelkasten recosida** en las 16 notas; verificada con una sola cabeza (`00`) y una sola cola (`15`).
- **Enlaces reescritos**: 2 referencias externas (`01 - Proxies web/13`, `12 - SSRF/07`) y 5 internas. Verificado con `grep` que no queda ningún enlace a los nombres antiguos y que los 100 % de los wikilinks del área resuelven a fichero existente.
- **Enlaces entrantes añadidos** desde `XXE/14`, `XXE/19`, `34 - Race Conditions/02` y `04 - XSS/01`, además del mapa ampliado en la propia `00`.
- El `.base` del área **no cambia**: filtra por `Area`, que es idéntico en todas las notas.
- Quedan **pendientes de reescritura senior** las notas `01`–`06`, `12`, `14` y `15` (siguen fechadas 2026-06-21, que es ahora la señal de "sin tocar").
- **Erratas corregidas** en el camino, todas verificadas contra fuente primaria: `CVE-2024-1708` no es ZIP Slip (es *path traversal*, CWE-22); el PoC de ZIP Slip en Python no funciona contra `extractall` porque el manual de `zipfile` elimina los `..`; `filename*` está **prohibido** en `multipart/form-data` por la RFC 7578 §4.2, así que es una discrepancia de parser y no una extensión legítima; `X-Content-Type-Options: nosniff` solo bloquea destinos *script-like* y `style` según el Fetch Standard §3.6.1; y los bypasses de `disable_functions` de `mm0r1/exploits` no llegan a PHP 8.2 (último commit: enero de 2022).
