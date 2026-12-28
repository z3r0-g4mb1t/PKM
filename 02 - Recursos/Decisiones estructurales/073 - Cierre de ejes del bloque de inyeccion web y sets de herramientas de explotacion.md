---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-27
Estado: Aceptada
---

## Contexto

Las siete clases de inyección no-SQL del área `Hacking web` (`06` Command Injection, `13` SSTI, `14` SSI, `15` XSLT, `21` LDAP, `22` XPath, `23` PDF) estaban en tres estados muy distintos: tres sets senior y recientes (Command Injection 2026-12-11, SSI y XSLT 2026-12-21) y cuatro sets de la extracción original de julio con ~500-790 palabras por nota.

Tres carencias eran transversales a todas ellas:

1. **Ningún set tenía nota de telemetría defensiva**, pese a que SQLi, NoSQLi, XSS, File Inclusion y File Upload sí la tienen. Los sistemas defensivos son justo lo que HTB obvia.
2. **Cero notas `Tipo/Playbook`** en todo el bloque, con 10 en el resto del vault.
3. `commix`, `XCat` y `SSTImap` **no tenían carpeta en `Tools/`**, pese a la regla de `CLAUDE.md` de que las herramientas viven siempre ahí.

Además, la verificación contra fuentes primarias destapó una errata que invalidaba un `payload` publicado en el vault: la nota de XPath ciega recomendaba `substring(...)>'m'` para la búsqueda binaria, y la Recomendación del W3C (XPath 1.0 §3.4) establece que los operadores relacionales convierten **ambos operandos a número**, de modo que esa comparación es `NaN > NaN` — siempre falsa.

## Decisión

Pasada senior sobre las siete clases, con cuatro criterios:

1. **Expandir en sitio**, añadiendo las notas de eje al final de cada set, y **renumerar solo donde el orden temático quedaba roto**. El único caso real fue PDF: `05 - Inyección en el formato PDF` es una clase de ataque entera y estaba detrás del arsenal y de la prevención. Se movió a `03`, desplazando arsenal a `04` y prevención a `05`. XPath no necesitó nada: ya estaba en el mismo orden canónico que LDAP (intro → detección → explotación → evasión → arsenal → prevención → telemetría → playbook).
2. **Dos notas de eje nuevas por set**: `Tipo/Deteccion` (telemetría defensiva) y `Tipo/Playbook` (procedimiento de principio a fin). Excepción: SSI y XSLT solo reciben playbook, porque sus notas `02`/`03` ya son "Prevención **y detección**" y una nota aparte duplicaría.
3. **Tres sets de herramientas** en `02 - Recursos/🛠️ Tools/03 - Web/`: `commix/` (3 notas), `XCat/` (2) y `SSTImap/` (2), cada uno con su `.base` Level 2, verificados contra el código y la API de los proyectos.
4. **Verificación por-claim contra fuente primaria** de toda cifra, flag, CVE y función: W3C, RFC, manual de PHP, docs de lxml y de la JDK, NVD, ruleset de Falco, `man` de auditd, y las API de GitHub y PyPI.

5. **Pasada de veracidad y densidad** sobre el bloque entero: los 20 CVE citados se comprobaron uno a uno contra NVD, y las notas por debajo de la densidad mínima (SSTI `00`-`04`, que seguían siendo la extracción de junio) se reescribieron contra el código fuente de Jinja2, Twig y Symfony.

Resultado: de 50 a 63 notas en el bloque, más 7 notas nuevas en `Tools/`. El bloque suma **86.869 palabras** en 63 notas (los tres sets de julio pasan de 11.721 a 40.820) y **7.467** las 7 notas de herramientas.

## Alternativas descartadas

- **Una nota de telemetría única para todo el bloque de inyección.** Habría evitado siete notas, pero la telemetría es radicalmente distinta por clase: XPath no tiene servidor que la registre, Command Injection cae en la capa de EDR, PDF deja su rastro en el egress del renderizador. Una nota genérica no habría dicho nada accionable en ninguno de los tres casos.
- **Crear una nota dedicada a `php:function` → RCE en XPath.** Es el vector de mayor impacto del sub-tema y justificaba nota propia, pero se plegó dentro de `06 - Evasión de filtros y WAF en XPath` porque también **es** un primitivo de evasión (permite llamar funciones de cadena de PHP que el filtro bloquea): separarlo habría roto esa unidad.
- **Dejar el doble `Tipo/Deteccion` por sub-tema.** LDAP, XPath, PDF y Command Injection tenían dos notas con ese tag: la de encontrar el bug y la de telemetría defensiva. Se planteó dejarlo por ser patrón preexistente, y Samuel zanjó la semántica: <mark style="background: #ADCCFFA6;">`Tipo/Deteccion` son las **medidas defensivas que hay que detectar y evadir**, no la detección de la vulnerabilidad</mark>. El tag se retiró de las cuatro notas `01` de detección del bug y queda solo en las de telemetría.
- **Fusionar las tres herramientas en una sola carpeta "explotadores de inyección".** Rompe la convención de una carpeta y un `.base` por herramienta que siguen las 9 herramientas web ya existentes.

## Consecuencias

**Mejora.** El bloque de inyección pasa a ser el de mejor cobertura de ejes del vault: siete playbooks y seis notas de telemetría nuevas. `pkm-copilot` gana entrada directa por síntoma para las siete clases, que es el modo atasco para el que se diseñó.

**Erratas corregidas** (todas verificadas contra fuente primaria, no sospechas):

| Dónde | Qué decía | Qué es |
| - | - | - |
| `22/05` XPath ciega | `substring(...)>'m'` para búsqueda binaria | Imposible en XPath 1.0 (§3.4 convierte a número → NaN). El primitivo correcto es `string-length(substring-before(charset, …))` |
| `22/06` XPath evasión | `codepoints-to-string(104)` como bypass sin comillas | No existe en XPath 1.0; solo en 2.0+, es decir casi solo Saxon |
| `22/07` XPath arsenal | XCat "el estándar de facto", sin matiz | Último commit 2023-01-11; PyPI publica 1.1.0 y el repo taggea v1.2.0 |
| `22/07` XPath arsenal | `xxxpwn` "la alternativa avanzada" | **Archivado** (solo lectura) |
| `06/10` CMDi arsenal | Lista de nombres de tamper de commix | v4.2 "Talos" renombró, cambió y eliminó opciones; la lista válida es `--list-tampers` |
| `13/08` SSTI arsenal | SSTImap "v1.3, 2025" | v1.4, 2026-08-25 |
| `06/03`, `06/09`, `06/10` | `Tipo/Defensa` en una nota de recon ofensivo; prevención y arsenal sin taguear | Tags de eje reasignados |
| 5 campos `Descripción` | Primera frase de la nota o comentario sobre HTB | Reescritos (XPath `01`, SSTI `00`/`03`/`04`, SSI `00`, XSLT `00`, PDF `00`) |
| `15/00` XSLT | Wikilink a `01 - Ataques XXE básicos` | No existe; es `14 - Introducción a XXE` |
| `13/01` SSTI | `${7*7}`→`49` agrupa Freemarker, Velocity y Mako | <mark style="background: #FF5582A6;">En Velocity `${ }` es **notación formal de referencia**, no de expresión</mark> (user guide 2.3): `${7*7}` se renderiza literal. La aritmética VTL vive solo en `#set`. La sonda correcta es `#set($x=7*7)$x` |
| `13/01` SSTI | Tabla "Firmas por motor" con una columna vacía en las 7 filas | Tabla reconstruida con la columna "por qué" |
| `13/03` SSTI | `reduce('system')` listado como fiable junto a `map` | `reduce` pasa **el acumulador primero** (`$arrow($accumulator, $value, $key)`), que arranca a `null`: el comando cae en la posición equivocada y no ejecuta. Funciona metiéndolo en el `initial` |
| `13/03` SSTI | `file_excerpt(1,-1)` sin explicar, y presentado como disponible | `0 > $srcContext` → `count($lines)`, de ahí el `-1`. Y `CodeExtension.php` **no existe en Symfony 7.0-7.3** |
| `13/04` SSTI | `CVE-2026-46635` "GitHub la valora Low" | CNA 4,3 y NVD 5,3: las dos *Medium*, ninguna *Low* |
| `13/04` SSTI | Ejemplo de bypass con `()|attr(...)` que no encadena | Una clase de Python no tiene `__globals__`; sustituido por una cadena real sobre `lipsum` con `__getitem__` |
| `23/02` PDF | Dompdf "≤ 3.15" | No existe esa versión: los releases van de `v3.1.0` a `v3.1.6`. Es ≤ **3.1.5**, corregido en **3.1.6** |
| `23/02` PDF | Cuatro CVE de WeasyPrint | <mark style="background: #FF5582A6;">Faltaba el quinto y el más grave</mark>: `CVE-2026-106443` (CVSS 8,8, v70.0), RCE vía Ghostscript porque los bytes de imagen van a `Image.open` de Pillow sin allowlist. Uno de sus vectores es un `data:` URI, así que **atraviesa el `network_mode: none`** que recomienda la nota de prevención |
| `14/03` SSI | El Mermaid manda `#printenv` antes de preguntar el servidor | `printenv` es solo de Apache: nginx no lo implementa (su documentación lista `block`, `config`, `echo`, `if`, `include`, `set` y nada más) |

**Se complica.** El renumerado de PDF obligó a recoser la cadena entera y 12 referencias internas; ninguna era externa, así que no salpicó al resto del vault. Queda **deuda fuera de este bloque**: con la semántica ya fijada, hay ~6 notas de otras áreas que llevan `Tipo/Deteccion` siendo metodología ofensiva de descubrimiento (SQLi `01`, NoSQLi `02`, File Upload `12`, File Inclusion `11`, Lógica de negocio `08`, Desarrollo ofensivo GO `08/05`). No se tocaron por estar fuera del alcance.

**Enlaces entrantes.** Los siete playbooks nacieron solo enlazados desde dentro de su propio set, que no es integración. Se añadieron desde cuatro puntos de entrada reales: la tabla *"De aquí a la explotación"* del playbook de recon web (`02/34`, siete filas nuevas por síntoma), la tabla *"de marker a técnica"* del playbook de bug bounty (`30/03`), la introducción a SQLi (`05/01/00`, con la tabla de clases hermanas que faltaba) y la nota-puente `19 - Common Applications/Misc/Attacking LDAP`.

**Impacto en ficheros de control.** `📋 Temario.md` (4 filas), `references/mapeo-paths.md` (fila del módulo *Injection Attacks*) y `pkm-copilot/references/mapa-del-vault.md` (cobertura de 10→17 playbooks, más una tabla de las siete clases y la entrada por síntoma). `Tools.base` no necesita cambio: autodescubre cualquier `.base` bajo `🛠️ Tools`.
