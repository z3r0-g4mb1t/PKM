---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-03
Estado: Aceptada
---
---

## Contexto

Arranca un push auto-dirigido para llevar el área AppSec ofensiva (hoy repartida sobre todo en `Hacking web/`) a **nivel RTO senior especializado en AppSec**: revisar, expandir, modernizar y rellenar huecos. La auditoría previa (2026-12-03) concluyó que la calidad de exposición ya es senior, pero la **cobertura se corta** donde empieza el trabajo real de un AppSec senior: revisión de código por stack, cadenas de gadgets en lenguajes compilados, cadena de suministro, CI/CD, secretos y criptografía.

El inventario de los módulos CWEE pendientes contra la API de HTB (2026-12-03) reveló que **HTB no enseña deserialización en Java en ningún módulo**: el módulo 169 (*Introduction to Deserialization*, ya extraído → `36`) cubre PHP y Python, y el módulo 240 (*Advanced Deserialization*, id HTB 240) es **100 % .NET** (decompilación .NET, `ObjectDataProvider`, `TypeConfuseDelegate`, `ysoserial.net`). Java —el caso canónico del tema, el del *Java Deserialization Apocalypse* de 2015— es **net-new puro**. Esta ADR fija dónde vive ese contenido.

## Decisión

El contenido de deserialización en **Java y .NET** va a un Level-2 hermano nuevo, **`Hacking web/38 - Deserialización avanzada/`** (ya previsto en el map de `CLAUDE.md`), con su propia cadena Zettelkasten y su `.base` (vistas: Java `< "09"`, .NET `>= "09" & < "16"`, Defensa y operativa `>= "16"`). `36 - Deserialización` queda **intacto** como PHP + Python. El criterio del folder es *cadenas de gadgets en lenguajes compilados* (JVM/CLR): ambos exigen decompilación/bytecode, ambos tienen un ecosistema `ysoserial`/`ysoserial.net` maduro.

La nota de arsenal de `36/14` **ya cataloga** las herramientas de Java y .NET y está modernizada; `38` **cross-linkea** ahí en vez de duplicar, y añade solo lo compilado-específico (dnSpy/ILSpy, `Java-Deserialization-Scanner`, tooling de `ObjectInputFilter`).

## Alternativas descartadas

- **Insertar las notas de Java en `36` renumerando 12/13/14** (detección/defensa/arsenal) hacia arriba — rechazado: las vistas del `.base` de `36` filtran por **rangos de `file.name`** (`< "03"`, `>= "08"`, `>= "12"`), así que renumerar las rompe, y además obliga a recoser la cadena y reescribir backlinks de 15+ notas. Alto coste, cero ganancia frente al split.
- **Un único folder gigante de deserialización** (PHP + Python + Java + .NET, ~33 notas) — rechazado: inmanejable y contrario al patrón idiomático del vault de partir un tema que crece en **Level-2 hermanos** (`XSS` + `XSS Avanzado`, `SQL Injection` + `Blind` + `Advanced`).
- **Java y .NET en folders separados** (`38` y uno nuevo) — rechazado: comparten mecánica (decompilación, bytecode, gadget chains con herramienta dedicada) y defensa; separarlos duplicaría las notas transversales de detección y defensa.

## Consecuencias

- `36` no se toca; sus vistas y su cadena siguen válidas. `38` nace con cadena propia (00→17), cross-linkeada a `36` en el cuerpo de su nota 00.
- `CLAUDE.md`: la fila CWEE #14 pasa a `38 - Deserialización avanzada/` **Java + .NET** (antes solo preveía .NET avanzado); se anota que HTB no cubre Java. La tabla CWEE se actualizará al cerrar el workstream.
- Primera de una serie de ADR del push AppSec senior. Las decisiones estructurales mayores que vienen —**área nueva** para el cluster supply-chain/CI-CD/secretos, y **`Ingenieria/Criptografía/`** para los fundamentos— se registrarán en sus propias ADR cuando se ejecuten (con su grilling).
