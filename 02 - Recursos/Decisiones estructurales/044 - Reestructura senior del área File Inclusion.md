---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-15
Estado: Aceptada
---

## Contexto

`Red Team/Hacking web/08 - File Inclusion` tenía 12 notas (11.244 palabras), todas fechadas 2026-06-21/22 y extraídas del módulo *File Inclusion* de HTB (CPTS). Tres problemas de fondo:

1. **Todo el material asumía PHP.** Ninguna nota explicaba que fuera de PHP `include` no ejecuta, lo que deja el área inservible contra un objetivo Java, Node, Python o .NET — que es la mayoría del parque actual.
2. **Faltaba la capa de servidor.** El *path traversal* que ocurre en Nginx, Apache, IIS o un proxy inverso, antes de que la aplicación vea la petición, no aparecía en ninguna nota, pese a ser independiente del lenguaje y muy rentable en bug bounty.
3. **No había nada sobre qué hacer con una lectura arbitraria sin RCE**, que es el desenlace más frecuente, ni sobre la huella que deja el ataque (ejes 2 y 3 sin materializar en el área).

## Decisión

Pasar el área de 12 a 16 notas, renumerando el tramo medio:

| Nº | Nota | Origen |
| - | - | - |
| 00–01 | sin cambios de número | — |
| 02 | Bypasses de filtros — traversal, encoding y normalización | ex-`02 - Bypasses básicos…`, **reescrita y retitulada** |
| 03 | File Inclusion fuera de PHP — Java, Node, Python y .NET | **nueva** |
| 04 | Traversal en la capa de servidor — Apache, Nginx, IIS y proxies | **nueva** |
| 05 | PHP wrappers I — php filter y disclosure de código | ex-`03`, **reescrita** (era la más delgada del área: 622 palabras) |
| 06 | PHP wrappers II — RCE y filter chains | ex-`04`, ampliada con el mecanismo real y la errata del manual |
| 07 | Remote File Inclusion (RFI) | ex-`05` |
| 08 | LFI + File Upload a RCE | ex-`06` |
| 09 | Log Poisoning y envenenamiento de sesiones | ex-`07` |
| 10 | De lectura arbitraria a compromiso total | **nueva** |
| 11 | Detección y fuzzing automatizado | ex-`08` |
| 12 | Evasión de WAF y restricciones del servidor | ex-`09` |
| 13 | Telemetría y detección defensiva de File Inclusion | **nueva** (`Tipo/Deteccion`) |
| 14 | Prevención de File Inclusion | ex-`10` |
| 15 | Arsenal de herramientas para File Inclusion | ex-`11` |

Mismo criterio que en File Upload (ADR 043): `00` y `01` conservan número porque concentran la mayoría de los enlaces entrantes, y el bloque detección → prevención → arsenal cierra el sub-tema.

## Alternativas descartadas

- **Un sub-tema hermano `File Inclusion no-PHP`.** Descartado: el bug es el mismo y el lector necesita la comparación a mano, no en otra carpeta. La nota `03` existe precisamente para que esa comparación esté en el recorrido principal.
- **Meter la capa de servidor en `Hacking de protocolos/04/07 - Canonicalización de rutas`**, que ya cubre canonicalize-then-check. Descartado: esa nota trata el problema desde los protocolos binarios y `openat2()`; el off-by-slash de Nginx y la discrepancia proxy-backend son web. Se cross-linkean en ambos sentidos.
- **Un apartado de "qué leer" dentro de la nota de LFI** en vez de la nota `10`. Descartado por densidad: el catálogo de objetivos (`/proc`, secretos de framework, credenciales cloud, Windows) más el argumento de severidad pasa de 1.700 palabras.
- **Una nota de telemetría transversal para todo `Hacking web`.** Descartado por la misma decisión del usuario que en ADR 043.

## Consecuencias

- **Cadena recosida y verificada**: una cabeza (`00`), una cola (`15`), 16 notas, 0 wikilinks rotos en toda el área.
- **Enlaces reescritos en todo el vault** con `sed` sobre los 10 nombres renumerados. Verificado con `grep` que no queda ninguno; los 7 residuales que aparecieron eran `[[02 - Bypasses básicos de filtros SSRF]]`, nota distinta que comparte prefijo.
- **Enlaces entrantes añadidos** desde `37 - Whitebox Attacks/03` (sinks → nota 03), `Hacking de protocolos/04/07` (canonicalización → nota 04) y `37 - Whitebox Attacks/05` (`SECRET_KEY` → nota 10), más el mapa nuevo en la propia `00`.
- **`Descripción` corregida** en `00` y `15`, que superaban los 180 caracteres y acababan en puntos suspensivos.
- Quedan **pendientes de reescritura senior** las notas `01`, `07`, `08`, `09`, `11`, `12`, `14` y `15`.

## Erratas corregidas, verificadas contra fuente primaria

- **El URL-encoding de un parámetro no sortea el filtro de la aplicación.** `$_GET` se decodifica solo: *"The values in `$_GET` are automatically passed through `urldecode()`"*, así que `%2e%2e%2f` llega a la app como `../`. Lo que sortea es el WAF o un filtro sobre la URI cruda. El doble encoding solo funciona si el código llama a `urldecode()` otra vez, patrón que el propio manual marca como peligroso. La nota original lo presentaba como bypass del filtro del código — el mismo error está en HTB, HackTricks y PayloadsAllTheThings.
- **`string.rot13` no sirve para *disclosure* de código**: ROT13 solo rota `[A-Za-z]`, así que `<?php` queda como `<?cuc` y sigue abriendo etiqueta PHP.
- **El manual de PHP sobreestima la restricción de `allow_url_include`.** Su tabla dice *"`php://input`, `php://stdin`, `php://memory` and `php://temp` only"*, pero en `ext/standard/php_fopen_wrapper.c` solo las ramas `input`, `stdin` y `fd/` llevan el check `(options & STREAM_OPEN_FOR_INCLUDE) && !PG(allow_url_include)`. `temp`, `memory` y `filter/` no lo llevan — que es la razón técnica de que la cadena de Synacktiv terminada en `resource=php://temp` funcione con `allow_url_include=Off`. Lo mismo para `phar://`, declarado con `0 /* is_url */`.
- **Path truncation: versión no confirmada.** Todas las guías dicen "parcheado en 5.3.4"; no se ha podido verificar contra el ChangeLog oficial, así que la nota lo dice en vez de repetirlo. El null byte sí está acotado por `CVE-2006-7243` a *"PHP before 5.3.4"* (y el registro no tiene campo de versión corregida: el 5.3.4 sale de la descripción).
- **El CRS no da margen acumulativo aquí.** Todas las reglas 930/931 son `CRITICAL` (5 puntos) y el umbral de entrada por defecto es 5, así que —en palabras de `crs-setup.conf.example`— *"a single critical rule match will cause the request to be blocked and logged"*. La evasión no consiste en puntuar bajo sino en casar cero reglas. Además, en el nivel de paranoia por defecto (1) las reglas `930121`, `931130` y `931131` están desactivadas: `Referer` y `User-Agent` no se inspeccionan contra la lista de ficheros del SO.
- **`/proc/self/environ` no es de lectura libre**: *"Permission to access this file is governed by a ptrace access mode `PTRACE_MODE_READ_FSCREDS` check"*, lo que explica por qué el barrido de PIDs ajenos que recomiendan los *cheatsheets* fracasa.
- **Hueco de cobertura reportable**: `rules/web/webserver_generic` de SigmaHQ no contiene ninguna regla de file inclusion (sí de path traversal, web shells, SQLi, XSS, SSTI y JNDI). La nota `13` aporta una regla propia sobre el `error_log` de PHP.
