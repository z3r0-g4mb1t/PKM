---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-17
Estado: Aceptada
---

## Contexto

El área `24 - CSRF` estaba en mejor estado que NoSQLi (9 notas, 650–1256 palabras, revisadas en jun-dic 2026), pero le faltaban tres bloques completos de contenido vigente: **Fetch Metadata** —la defensa que recomiendan hoy Google y OWASP para aplicaciones nuevas, y que desde Go 1.25 está en la biblioteca estándar—, el **DoubleClickjacking** de 2025, y una familia entera de variantes (login CSRF, *method override*, CSPT2CSRF) que no encajaban en el molde canónico que cubrían las notas. Además arrastraba dos erratas y la nota de arsenal describía como abandonada una herramienta que había resucitado.

## Decisión

Pasar de 9 a **12 notas**, expandiendo las 9 existentes al estándar (1238–1863 palabras) y añadiendo tres:

| Nº | Nota | Origen |
| - | - | - |
| `00`-`06` | Primitivas → tokens débiles y JSON | reescritas/expandidas en su sitio |
| `07` | Variantes de CSRF — login CSRF, method override y CSPT2CSRF | **nueva** |
| `08` | Clickjacking | expandida con DoubleClickjacking, **mismo nombre de fichero** |
| `09` | Fetch Metadata y el diseño anti-CSRF de 2026 | **nueva** |
| `10` | Detección y telemetría de CSRF | **nueva** (eje 2) |
| `11` | Herramientas para CSRF y CORS | era `07`, reescrita |

## Alternativas descartadas

- **Renumerar `08 - Clickjacking` a `11 - Clickjacking y DoubleClickjacking`**, que era el orden pedagógico más limpio — descartada: tenía **3 enlaces entrantes** (dos desde `Desarrollo ofensivo (GO)/17`, uno desde `HTTP/Attacks/03`) y conservar el nombre permitió insertar las tres notas nuevas con **cero enlaces rotos**. El contenido de DoubleClickjacking vive dentro de la nota 08 en vez de en su título.
- **Nota dedicada a DoubleClickjacking** — descartada: es una variante de clickjacking que se entiende por contraste con el clásico (las dos condiciones imprescindibles que invalida), así que separarla habría forzado al lector a saltar entre dos notas para el mismo concepto.
- **Nota dedicada a CSPT2CSRF** — descartada por solape: `XSS/Avanzado/14 - Client-Side Path Traversal (CSPT)` ya era la autoridad de esa clase. La sección de la nota `07` se **recortó** a lo específico de CSRF (por qué no aplica ninguna defensa, el encadenamiento GET→POST, los CVEs verificados) y delega la mecánica en la nota de CSPT, con enlace entrante recíproco desde allí.
- **Fusionar `09` (Fetch Metadata) y `10` (detección)** — descartada: una responde "qué construir" y la otra "qué rastro queda y cómo reducirlo". Comparten la señal (`Sec-Fetch-Site`) pero no el propósito, y la nota 10 cierra con esa observación.

## Consecuencias

- **Erratas corregidas**: (1) la nota `01` afirmaba que la ventana Lax+POST de Chrome aplica a cookies con `SameSite=Lax`; aplica **solo** a las que no declaran el atributo, y Chromium la documenta como temporal sin fecha de retirada. (2) La nota de arsenal fechaba `Corsy` en nov-2021 (real: push sep-2022, release `1.0-rc` de ene-2021) y no recogía que **XSRFProbe publicó v3.0.0 en jul-2026** con una matriz de 28 tests identificados.
- **Contenido net-new dentro de notas existentes**: prefijos de cookie `__Host-`/`__Secure-` y la capa que falta (`01`); las tres reglas de `ACAO` y el origen `null` (`02`); envenenamiento de caché por falta de `Vary: Origin` (`03`); enumeración de las cinco vías de lectura del token (`04`); eTLD+1/Public Suffix List, `Lax-by-default` vs `Lax` explícito, bypass por refresco de cookie y la matriz de pruebas de `Referer`/`Origin` (`05`); *double-submit cookie* y su rotura por cookie tossing (`06`); el formulario autoenviado como la primitiva que sí cruza orígenes, con tabla comparativa, y `sendBeacon` (`00`).
- **Enlaces**: cero rotos en las 12 notas; `11` no tenía entrantes, así que el renumerado no rompió nada. 25 notas del vault referencian el área.
- **Integración entrante nueva**: `XSS/Avanzado/14 - CSPT` (CVEs reales), `Modern Exploitation/16 - CSWH` (Fetch Metadata cubre el handshake), `Authentication/Avanzado/09 - CSRF en OAuth` (el `state` no cubre la pantalla de consentimiento).
- **Fuente primaria citada verbatim**: la documentación de `net/http.CrossOriginProtection` de Go y las notas de la versión 1.25, por ser la especificación operativa del patrón.
- **Limitación documentada en la propia nota**: el artículo original de DoubleClickjacking no es accesible (301 de `paulosyibelo.com` a `evil.blog`, que responde 404); la sección se apoya en cuatro secundarias reputadas y lo dice explícitamente.
- Pendiente: actualizar la fila de `24 - CSRF` en `references/mapeo-paths.md`.
