---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-28
Estado: Aceptada
---

## Contexto

El catálogo de `Red Team/Proyectos/` tenía dos tramos —Go (`00`-`16`) y Python (`17`-`33`), con su estándar de ingeniería en `35` y `34` (ADR 021 y 024)— y los 34 proyectos resolvían problemas **de software**. El hardware aparece constantemente en las áreas del vault (Wi-Fi, protocolos, C2, operativa de campo) y no tenía ni un artefacto de portfolio. Faltaba además cubrir la mitad del trabajo que se hace con acceso físico: borde de red, presencia prolongada, dispositivos embebidos y evaluación física.

## Decisión

Seis proyectos nuevos, `36`-`41`, en la **misma carpeta y la misma `.base`**, encadenados tras el `35`, ordenados por dificultad (1, 2, 3, 4, 4, 5) y marcados con un tag nuevo **`Hardware`** más un campo de frontmatter nuevo **`Coste`** con el presupuesto aproximado:

| # | Proyecto | Dif | Lenguaje | Coste |
| - | - | - | - | - |
| 36 | Perfilador pasivo de puerto de acceso | 1 | Go | 70 $ |
| 37 | Notario de evidencia con raíz de confianza en hardware | 2 | C + Go | 10 $ |
| 38 | Reidentificador de dispositivos bajo MAC aleatorizada | 3 | Python | 130 $ |
| 39 | Banco de correlación hardware y red para dispositivos embebidos | 4 | Python | 110 $ |
| 40 | Drop box con plano de control fuera de banda | 4 | Go | 140 $ |
| 41 | Sensor de exposición física con inferencia en el borde | 5 | Python | 290 $ |

Consecuencias de implementación:

- **`.base`**: propiedad `Coste` y vista nueva «Ruta hardware», filtrada por `file.hasTag("Hardware")` y ordenada por `Dificultad`.
- **Home**: el bloque 3 gana un cuarto botón, «Hardware», junto a Todos / Go / Python. `langOf()` comprueba `#hardware` **primero**, porque estas notas llevan además su lenguaje y el botón tiene que aislarlas; así los cuatro cubos son disjuntos y las cuentas de la cabecera suman. Una regla más en `home-dashboard.css`, que enumeraba los filtros uno a uno.
- **Lista de materiales dentro de cada nota**, no en un estándar común.

## Alternativas descartadas

- **Un «estándar de ingeniería del catálogo hardware» como séptima nota**, al estilo de `34` y `35` — descartada por decisión del usuario: el hardware es específico de cada proyecto (cada uno pide una placa y unos periféricos distintos, y a veces la recomendación se **invierte** respecto a lo que parece, como el Hailo-8 frente al Hailo-10H en el `41`), así que la lista de materiales vive donde se usa. El coste es repetir el aviso de la crisis de DRAM en varias notas; se asume.
- **Subcarpeta `Red Team/Proyectos/Hardware/` con su propia `.base` y su propia cadena** — partía el catálogo en dos, obligaba a tocar el filtro de la Home y creaba un segundo índice que mantener, sin ganancia real.
- **Renumerar para que los estándares queden al final** — habría exigido renombrar `34` y `35` y reescribir sus ~36 enlaces entrantes desde las notas de proyecto. Coste alto, beneficio cosmético. Los estándares se quedan en medio de la cadena.
- **Un cuarto bloque `dataviewjs` en la Home, con sección propia** — la skill `pkm-home` ya documenta como deuda aceptada que `esc()` y las utilidades están copiadas tres veces; una cuarta copia empeora eso. El usuario pidió además explícitamente que se vieran «como los de Python y Go, con su botón propio», que es lo que se ha hecho.
- **Que la placa fuese el tema del proyecto** («proyectos de Raspberry Pi») — descartada por diseño: la Pi es el soporte, no el protagonista. Un catálogo construido alrededor de la placa produce exactamente los proyectos genéricos que ya hay cincuenta en GitHub.

## Consecuencias

- El catálogo pasa de 34 a **40 diseños** con `Dificultad`, en tres tramos.
- Tag nuevo `Hardware` (no existía ninguna variante; `IoT` sí existía y se reutiliza en el `39`) y campo nuevo `Coste`, que de momento solo usan estas seis notas.
- Seis notas de teoría ganan un callout «Proyecto del catálogo» con el enlace entrante, y por tanto fecha bumpeada: `02 - Descubrimiento sin escanear`, `03 - Coordinación de operadores y deconflicting`, `01 - Derrotar la aleatorización de MAC`, `01 - Captura pasiva y sus límites`, `03 - Egress filtering`, `06 - Cómo redactar un hallazgo`. Es el primer tramo del catálogo con enlaces entrantes desde el conocimiento.
- `mapa-del-vault.md` del copiloto actualizado: la cifra estaba en 19 (anterior a la ampliación de Python) y se añade la fila de presencia física.
- **Precios con fecha de caducidad corta.** Las seis listas de materiales se escribieron el 2026-12-28, en plena crisis de DRAM (cuarta subida el 2 de noviembre de 2026; Pi 5 de 16 GB a 385 $ frente a 120 $ en enero de 2025). Raspberry Pi ha dicho que revertirá las subidas sin dar fecha. Cuando eso pase, los avisos de «compra la variante de menos RAM» dejan de ser necesarios y habrá que revisarlos.

## Integración posterior: el catálogo entero gana enlaces entrantes

Con permiso explícito del usuario, en la misma sesión se cerró la deuda que esta ADR dejaba señalada. Las 34 notas de proyecto `00`-`33` y el estándar `34` recibieron un enlace entrante desde la nota de teoría que más cerca queda de su problema, en forma de callout `> [!example]+ Proyecto del catálogo` con una o dos frases que dicen **qué añade el proyecto sobre lo que esa nota enseña** — no un «ver también».

| Criterio | Qué se hizo |
| - | - |
| Un destino por proyecto | 35 notas de teoría distintas; ninguna acumula dos callouts, para que el enlace entrante siga siendo una señal y no ruido |
| Dónde se inserta | justo antes del callout `> [!info]+ Fuentes` cuando existe (12 de 35), al final del cuerpo cuando no (23) |
| Fecha | `Fecha de actualización` bumpeada a `2026-12-28` en las 35 |
| `Blue Team/` | descartado como destino: `01 - Sensores defensivos` encajaba para el proyecto `33`, pero `CLAUDE.md` restringe tocar esa área. Se reasignó a `02 - Cómo se construye una detección` y el `22` se movió a `01 - Frameworks de threat intelligence` |

**Resultado medido** contra `app.metadataCache` tras recargar Obsidian: **42 de 42** notas del catálogo con al menos un enlace entrante desde fuera de `Red Team/Proyectos/` (48 enlaces en total), y **cero enlaces rotos** en las notas tocadas. Los 16 enlaces sin resolver que quedan en el vault son previos y ajenos: plantillas con marcadores de posición, el proyecto C2 a medio escribir (declarado en `📋 Temario.md § Deuda conocida`) y el `LICENSE` del README.

## Ajustes posteriores en `Proyectos ofensivos.base` y en la plantilla

El tramo nuevo destapó dos desajustes en piezas que ya existían, y se arreglaron:

1. **La plantilla era fila del `.base`.** `02 - Recursos/Templates/Template para proyectos.md` lleva `Area` apuntando a este `.base`, así que salía como resultado nº 43 en las vistas sin filtro de tag. Se añadió un **filtro global** al `.base` —`file.inFolder("Red Team/Proyectos")`, que Bases aplica además del filtro de cada vista— en lugar de excluirla por nombre: así tampoco entra ninguna nota futura que herede el `Area` sin vivir en la carpeta. «Ruta» pasa de 43 a 42.
2. **`Ruta Go` y `Ruta Python` contaban las notas de hardware.** Esas notas llevan también el tag del lenguaje del host, así que ambas vistas daban 21. Se les añadió `'!file.hasTag("Hardware")'` para que coincidan con la semántica del panel de la Home, donde el cubo `hardware` se evalúa primero. Quedan en **18** cada una: sus 17 proyectos más su estándar de ingeniería.

> [!warning]+ `!` al principio de un valor YAML hay que entrecomillarlo
> `- !file.hasTag("Hardware")` rompe el `.base` entero: YAML lee `!` como indicador de tipo y Obsidian responde «Imposible cargar su archivo base: Tags and anchors must be separated from the next token by white space». Con comillas simples —`- '!file.hasTag("Hardware")'`— funciona, porque el entrecomillado es cosa de YAML y la negación la resuelve el motor de expresiones de Bases después.

La plantilla, además, documentaba mal el panel: decía que el lenguaje sale de los tags «`Go` o `Python`» y no conocía `Hardware` ni el campo `Coste`. Se reescribió su callout de campos (los tres valores de lenguaje, la precedencia de `Hardware`, `Coste` como columna de «Ruta hardware», y los tres tramos con su contrato) y se le añadió una sección `## Lista de materiales` opcional. La pista del lenguaje va como **comentario YAML en la propia línea del tag** (`-                     # Go | Python | Hardware`): escribirla como valor la habría registrado como etiqueta real en el índice de Obsidian, porque la plantilla también se indexa.
