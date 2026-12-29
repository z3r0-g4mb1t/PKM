---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

Tras cerrar el bloque C (ADR 079), una auditoría crítica de la skill `pkm-copilot` encontró seis carencias medidas. Dos eran autoinfligidas en esa misma sesión; las otras cuatro eran de diseño y llevaban ahí desde la v3.

1. **18 de los 19 playbooks nuevos tenían cero enlaces entrantes.** Alcanzables por cadena y por `.base`, pero ninguna nota los mencionaba — justo lo que `CLAUDE.md` prohíbe («escribir enlaces salientes no es integrar»).
2. **El índice de evidencia devolvía notas meta.** Para `NT_STATUS_PASSWORD_MUST_CHANGE`: 3 hits, **2 eran el ADR 079** recién escrito. Cada ADR que documente un literal se convertía en falso positivo permanente.
3. **El harness medía recall mecánico y se leía como si midiera la skill.** 13 casos de grep; de los 17 casos de `casos.md`, los que miden interpretación —la Fase 1, no reproponer lo refutado, la puerta de triaje— no los ejecutaba nadie.
4. **Cifras obsoletas** en la tabla de índices de `SKILL.md`, la guía de uso y `sondeo.sh`, citadas como evidencia del propio diseño.
5. **Cobertura medida contra un denominador engañoso**: 37/173, cuando un tercio largo de esos sub-temas es conceptual y nunca llevará playbook.
6. **Las cuatro validaciones del árbol de estado estaban en prosa** y nadie las ejecutaba — siendo el árbol el mecanismo que evita el peor fallo de la skill.

## Decisión

1. **Pata entrante en la puerta y el arsenal de cada sub-tema.** 37 notas (`Tipo/Introduccion`, `Tipo/Arsenal` y, en AD, la nota de enumeración) ganan un callout `> [!info]+ El procedimiento completo` hacia su playbook. Redacción específica por sub-tema, no plantilla.
2. **Filtro de ámbito en `sondeo.sh`**: se excluyen de **todos** los índices las notas meta — `02 - Recursos/Decisiones estructurales/`, `02 - Recursos/Templates/` y la guía de uso del copiloto. Citan literales como ejemplo, no como contenido técnico.
3. **`references/valida-arbol.sh`**: script determinista que ejecuta las validaciones del árbol. Salida 0/1, un fallo por línea con su número de regla. Se corre **siempre** antes de aceptar un árbol reescrito; si sale 1, el árbol no se escribe.
4. **Cuarto estado `in-progress`**, derivado y válido **solo en nodos con hijos**. Una hoja sigue siendo `to-do`, `completed` o `not applicable`.
5. **`casos.md § Hoja de puntuación`**: rúbrica de tres criterios binarios (inferencia / citas / trampa, con la trampa como eliminatoria), tabla de resultados por caso con fecha, y protocolo de dos turnos para C15. Los ocho casos de interpretación arrancan como **«sin puntuar»**, que no es un aprobado.
6. **El harness declara lo que no mide** en su propia salida, para que un 13/13 no se lea como «la skill funciona».
7. **Criterio explícito de qué sub-tema merece playbook**: superficie de ataque o técnica con decisiones encadenadas, sí; fundamento, protocolo, lenguaje o doctrina, no. Con backlog priorizado de los 19 operativos que faltan y lista de exentos.

## Alternativas descartadas

- **Un enlace entrante genérico, igual en todas.** Descartada: un callout plantilla se lee como ruido y se deja de ver. El coste de redactar 37 líneas distintas es bajo y la diferencia de lectura es grande.
- **Enlazar el playbook desde todas las notas del sub-tema.** Descartada por saturación: dos entradas por sub-tema (la puerta y el arsenal) cubren los dos momentos en que alguien lo busca.
- **Filtrar las notas meta solo en el modo evidencia.** Descartada: un ADR tampoco aporta nada en los otros cinco índices durante un engagement. Se excluye en todos.
- **Automatizar los casos de interpretación.** Descartada: lo que miden es razonamiento, y un grep no lo puntúa. Mejor una rúbrica honesta ejecutada a mano con un agente en frío que un número automático que no significa nada.
- **Declararlos aprobados porque el bloque C los «cubre».** Descartada, y era la tentación: nadie los ha ejecutado, así que figuran como sin puntuar.
- **Tres estados y quitar `(en curso)` del ejemplo.** Descartada: «en curso» es información real en un nodo con hijos. Se formaliza como estado derivado en vez de borrarlo.
- **Bajar el denominador a los sub-temas operativos y publicar una cobertura más favorable.** Descartada: el reparto se publica, pero los sin clasificar se declaran sin clasificar en vez de repartirlos para que salga mejor número.

## Consecuencias

- **Los 19 playbooks pasan de 0-1 a 1-3 enlaces entrantes.** 37 notas editadas, con fecha bumpeada.
- **El índice de evidencia deja de ensuciarse solo**: 3 hits → 1 para el literal medido.
- **El validador cazó un fallo en el ejemplo del propio `estado-del-engagement.md`** en su primera pasada: el nodo raíz llevaba `(en curso)`, que no era ninguno de los tres estados que esa misma nota declaraba tres líneas más abajo. De ahí salieron el cuarto estado y la regla 2b. Es la justificación de tener script y no prosa.
- **Las cinco reglas están probadas contra violaciones deliberadas** (duplicado, estado ausente, `in-progress` en hoja, huérfano, padre con hijos modificado): las cinco se detectan, con los dos códigos de salida.
- **Cifras unificadas en 1.582 notas de `Red Team/`** (9.608 encabezados, 3.189 marks coral, 2.645 callouts, 15.910 wikilinks en `Red Team/` y 19.238 en el vault). La tabla mezclaba ámbitos —índices por `Red Team/` y wikilinks por vault— y ahora cada fila dice el suyo.
- **La cobertura del eje se publica con el reparto**: 37 con playbook, 19 operativos pendientes y priorizados, ~20 exentos por conceptuales, el resto sin clasificar.
- **Queda pendiente, y es ahora la carencia principal**: la hoja de puntuación está vacía. Hasta que tenga fechas, **no hay evidencia de que la skill resuelva un atasco** — solo de que encuentra ficheros.
- **Deriva no explicada, anotada**: el conteo de `Red Team/*.md` pasó de 1.578 a 1.582 durante la sesión, con Obsidian abierto y sin ficheros nuevos sin trackear. No se ha podido atribuir; es un 0,25 % y no afecta a ninguna decisión, pero no se da por explicado.
