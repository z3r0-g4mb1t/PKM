---
tags:
  - Proyectos
  -                     # Go | Python | Hardware
  - Tipo/Proyecto
Descripción: ""
Fecha de actualización: {{date:YYYY-MM-DD}}
Nota previa: ""
Nota siguiente: ""
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 
Esfuerzo: 
Coste: 
---

> [!warning]- Campos que lee el panel «Proyectos ofensivos» de la Home
> - **`Dificultad`**: entero **1-5**. Sin este campo la nota **no aparece** en el panel (es el filtro).
> - **`Estado`**: `Idea` · `En curso` · `Terminado` · `Descartado` / `En pausa`. La Home normaliza por subcadena.
> - **`Esfuerzo`**: texto libre (`3 días`, `5-6 semanas`).
> - El **lenguaje sale de los tags**: `Go`, `Python` o `Hardware`, y es lo que alimenta los cuatro botones del panel (Todos · Go · Python · Hardware). <mark style="background: #FFB8EBA6;">`Hardware` se comprueba **primero**</mark>: las notas de ese tramo llevan además `Go` o `Python` (el lenguaje del host), y el botón «Hardware» tiene que enseñarlas solo a ellas. Así los cuatro cubos son disjuntos y las cuentas de la cabecera suman.
> - **`Coste`**: solo el tramo hardware. El total aproximado de la lista de materiales, con moneda (`70 $`). Es columna de la vista **«Ruta hardware»** del `.base`; en un proyecto de software se deja vacío o se borra la línea.
> - El fichero se numera `NN - <título>` y el panel ordena **por ese número, de menor a mayor dificultad**. Insertar en el hueco correcto, no al final.
> - Los tres tramos van seguidos y cada uno tiene su contrato: Go `00`-`16` ([[35 - Estándar de ingeniería del catálogo Go]]), Python `17`-`33` ([[34 - Estándar de ingeniería del catálogo Python]]) y hardware `36`-`41`, que **no** comparte estándar — cada nota lleva su propia `# Lista de materiales` porque cada proyecto pide una placa distinta (ADR 077).
# <!-- Título del proyecto -->

<!-- Qué construye y qué problema real resuelve en un engagement. -->

## Qué tiene que hacer

- 

## Por qué merece la pena

<!-- Qué se aprende construyéndolo que no se aprende usando la herramienta equivalente. -->

## Diseño

<!-- Arquitectura en bloques: entrada → proceso → salida. Tabla o Mermaid. -->

## Lista de materiales

<!-- Solo tramo hardware. Una fila por pieza: qué es, por qué esa y no otra, y precio con fecha.
     Los precios de placa caducan rápido (crisis de DRAM, ADR 077): fechar la consulta. -->

| Pieza | Por qué esta | Precio |
| - | - | - |
|  |  |  |

**Total aproximado**: — (consultado YYYY-MM-DD)

## Hitos

| # | Hito | Hecho |
| - | - | - |
| 1 |  | [ ] |

## Notas del vault que lo sostienen

- [[…]]
