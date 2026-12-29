# Estado del engagement — el árbol de tareas

Una sesión de auditoría son horas y muchos turnos. Sin estado, el cubo *Refutado* se pierde entre turnos, y vuelve el peor fallo de esta skill: **proponerle al pentester lo que ya descartó hace dos horas**.

El estado **no es prosa libre**. Es un árbol de tareas con estados, verificable. La estructura está tomada del *Pentesting Task Tree* de [PentestGPT](https://github.com/GreyDGL/PentestGPT) (arXiv:2308.06782), que existe para resolver exactamente los dos modos de fallo que documenta su paper: **pérdida del contexto de sesión** (74 de 195 pruebas fallidas) y **fijación en una rama** (45).

## Dónde vive

```
C:\Users\z3r0\.claude\pkm-copilot\engagements\<alias>.md
```

- **Fuera del vault y fuera del repo.** No se commitea, no sale en Obsidian, no entra en ningún `.base`.
- **No en el scratchpad de la sesión**: ese directorio se borra en un reinicio o en una limpieza rutinaria, y con él se iría el *Refutado* de un engagement de varios días. El scratchpad sirve para ficheros de trabajo de un turno, no para la memoria del engagement.
- **Sin datos reales del cliente**: alias del objetivo, nunca el dominio; ni credenciales, ni PII, ni rutas identificables. Se razona sobre la *forma* del problema.
- Crear el directorio al primer engagement.

## Cuándo se crea

En la **segunda** consulta sobre el mismo objetivo, o en la primera si llega un report o un inventario de superficie. Para una pregunta suelta no hace falta.

## El formato

```markdown
# <alias> — <una línea de qué es, sin datos reales>
Actualizado: <YYYY-MM-DD HH:MM>
Stack: <firma normalizada, p. ej. php|nginx|mysql|dompdf>

## Árbol

1 Superficie web expuesta — (in-progress)
  1.1 Parámetro `template` de /export — (completed)
    - Allowlist por nombre: el mensaje nombra el concepto, no la ruta
    - `template=invoice'` → 500: pasa el validador y revienta después → oráculo
    1.1.1 Path traversal por `template` — (not applicable)
      - Muerto: el filtro es por nombre, los encodings de ../ no llegan
    1.1.2 Inyección en el parser que da el 500 — (to-do)
  1.2 Generador de PDF — (to-do)
    - Datos del usuario acaban dentro de un PDF generado en servidor
  1.3 Campo «cliente» — (completed)
    1.3.1 SSTI en el campo cliente — (not applicable)
      - Muerto: {{7*7}} sale literal en el PDF

2 Reporting de lo confirmado — (to-do)

## Notas ya citadas
- <ruta completa> — para qué sirvió

## Retractados
<plantilla en references/triaje.md § Disciplina de retractación>
```

### Las reglas del árbol

| Regla | Por qué |
| - | - |
| Numeración jerárquica (`1`, `1.1`, `1.1.1`) | da identidad estable a cada rama entre turnos |
| Cuatro estados y solo cuatro: `to-do`, `in-progress`, `completed`, `not applicable` | `not applicable` **es** el cubo *Refutado*, y lleva siempre su razón debajo. `in-progress` es **derivado** y solo vale en un nodo **con hijos**: una hoja nunca lo lleva |
| **Los hallazgos cuelgan de la tarea que los produjo**, en líneas `- ` | conserva la procedencia: se sabe qué evidencia sostiene qué |
| **Solo se modifican las hojas** | una tarea con hijos no cambia de número, descripción ni estado. Impide que una actualización se cargue un subárbol entero |
| Se pueden añadir tareas raíz nuevas | la superficie crece durante el engagement |
| El árbol es la **única** memoria persistente | lo que no esté en el árbol no sobrevive al turno siguiente: puertos, versiones, credenciales (como forma, no como valor), rutas |

### Validación antes de aceptar un árbol reescrito

Cinco comprobaciones deterministas. Si alguna falla, se corrige **una** vez; si vuelve a fallar, se conserva el árbol anterior y se dice.

**No se validan a ojo: hay script.** Es determinista y tarda nada, así que se corre **siempre** antes de aceptar un árbol reescrito:

```shell-session
$ bash .claude/skills/pkm-copilot/references/valida-arbol.sh <arbol-nuevo.md> <arbol-anterior.md>
```

Sin el segundo argumento comprueba las reglas 1, 2, 2b y 3; con él, además la 4 (que es la que de verdad protege el subárbol). Código de salida 0 = válido, 1 = inválido, y cada fallo sale con su número de regla. <mark style="background: #FF5582A6;">Si sale 1, el árbol nuevo no se escribe</mark>.

> [!warning]+ El script cazó un fallo en el ejemplo de esta misma nota
> La primera pasada (2026-12-29) marcó el nodo `1` del árbol de ejemplo: llevaba `(en curso)`, que **no era** ninguno de los estados declarados tres líneas más abajo. De ahí salió el cuarto estado `in-progress` y la regla 2b. Es la razón de tener validador en vez de prosa.


1. Números únicos, sin duplicados.
2. Todo nodo lleva uno de los **cuatro** estados.
3. `in-progress` solo en nodos **con hijos** (regla 2b del script): una hoja nunca lo lleva.
4. Todo hijo tiene su padre en el árbol.
5. Ninguna tarea **con hijos** ha cambiado de número, descripción o estado.

## El ciclo, cada turno sobre ese objetivo

1. **Leerlo antes de la Fase 1.** Es parte de la evidencia, igual que lo que el pentester acaba de contar.
2. **Cruzar toda opción candidata contra las hojas `not applicable`** antes de proponerla. Esta es la razón de ser del fichero.
3. **Actualizarlo al cerrar el turno**, respetando la regla de solo hojas.

## Retirar un `not applicable`

Solo si aparece evidencia que lo contradice. Y entonces **se dice en voz alta**, porque significa que una conclusión anterior era errónea y puede haber decisiones colgando de ella. Va además al apéndice de retractados.

## Firma de stack

El campo `Stack:` es un conjunto ordenado y normalizado de tokens (`php|nginx|mysql|dompdf`, `graphql|nextjs|postgres`). Sirve para una cosa concreta: cuando el pentester vuelve semanas después con **otro objetivo del mismo stack**, los `not applicable` de aquel engagement son una **pista**, nunca un filtro.

> [!danger]+ Nunca se salta una clase por la memoria de otro objetivo
> Una clase que en un objetivo anterior no dio nada **se sigue proponiendo** en el nuevo, quizá más abajo en el orden. Saltarla es cómo se pierden hallazgos: el stack coincide, la configuración no. Si se baja de prioridad por este motivo, **se dice explícitamente y se dice por qué**.
