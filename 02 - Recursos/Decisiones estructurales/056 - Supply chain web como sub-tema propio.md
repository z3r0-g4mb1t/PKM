---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-22
Estado: Aceptada
---

## Contexto

Auditando el área `Hacking web` contra el bug bounty moderno quedaba un hueco verificado por grep: `dependency confusion` aparecía **una sola vez** en todo el vault, `pull_request_target` cero veces fuera de `AI Hacking`, y los *source maps* solo como paso de recon (`02 - Reconocimiento Web/29`) sin la especificación detrás. Las tres son clases que hoy se cazan y se pagan, y comparten una propiedad que ninguna otra área del vault recoge: **el componente vulnerable funciona como está documentado**, así que el triaje y la redacción del reporte son distintos.

A la vez, la investigación de PortSwigger de diciembre de 2026 (*Pwned as intended*, Zakhar Fedotkin) formalizó la cuarta cara del mismo patrón —features de CDN/proxy/storage expuestas al cliente— que tampoco tenía sitio.

## Decisión

Crear `Hacking web/44 - Supply chain web/` con su `.base` Level 2 y cinco notas:

- `00` introducción — las tres capas (dependencias / pipeline / infraestructura), por qué el triaje cambia y el límite de alcance, que aquí es estrecho de verdad.
- `01` dependency confusion — la resolución de nombres según las docs de npm.
- `02` inyección en workflows de CI/CD — `${{ }}` dentro de un `run:` y `pull_request` vs `pull_request_target`.
- `03` abuso de infraestructura — S3/Wasabi, Envoy, Akamai.
- `04` source maps y artefactos de build — ECMA-426 y el resto de ficheros que se publican por error.

Registrada en `Web Pentesting.base` en la familia `8 · Lógica y avanzado` y en `Net-new (libro / módulos extra)`.

## Alternativas descartadas

- **Meterlo en `19 - Common Applications/Catálogo/04 - Cadena de suministro`** — esa nota ataca **las herramientas** (Argo CD, Harbor) como objetivos con interfaz y API. El sub-tema nuevo ataca **lo que la organización consume**, sin tocar ninguna herramienta suya. Son métodos distintos; se cross-linkean en lugar de fusionarse.
- **Colgarlo de `35 - Whitebox Pentesting`** — la auditoría de `.npmrc` y de workflows es caja blanca, pero el grueso (nombres sin registrar, features del edge) se hace desde fuera y sin código.
- **Notas sueltas repartidas** (dependency confusion en recon, CI/CD en whitebox, infraestructura en HTTP) — era la opción barata, y pierde justo lo que une a las cuatro: el patrón "funciona como está documentado" y su consecuencia en el reporte. Esa tesis necesita una introducción propia.
- **Incluir también Argo CD/Harbor moviéndolos aquí** — mover 1 nota consolidada de `Common Applications` rompería su cadena y su `.base` a cambio de poco.

## Consecuencias

- `Web Pentesting.base` crece a su familia 8 con un sub-tema más; no hace falta tocar el Level 0 (lo recoge el regex de profundidad).
- `02 - Reconocimiento Web/29` y `19/Catálogo/04` ganan enlaces entrantes; `30 - Bug Bounty/07` gana la fila 9 de la ruta priorizada.
- La sección de equivalencias por ecosistema de `01` se verificó contra la documentación primaria de pip, Maven, NuGet y Go (2026-12-22). El resultado invirtió la suposición de partida: <mark style="background: #FF5582A6;">**pip sí nombra dependency confusion**</mark> (en el ejemplo 10 de `pip install`, no en la descripción de la opción) y documenta el mecanismo exacto —*"There is no priority in the locations that are searched"* y selección por versión más alta—, mientras que npm, Maven y Go no lo nombran, y NuGet lo encuadra como *"supply chain security"* sin nombrar el ataque. No queda deuda de verificación en el sub-tema.
- **Verificación fallida registrada**: el escrito original de Alex Birsan (2021) no se pudo recuperar (Medium devuelve `403` a la recuperación automática), así que las cifras de bounty y la lista de empresas que circulan **no se reproducen** en la nota.
