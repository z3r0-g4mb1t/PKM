---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-27
Estado: Aceptada · amplía [[075 - Rediseño de la Home - el plan manda y los ejes se miden sobre las áreas de contenido]]
---

## Contexto

Tras el rediseño de la ADR 075, el uso real de la Home sacó cuatro huecos:

- **El planificador solo hablaba del plan entero.** Decía las horas que quedaban y la fecha de fin de todo, que mezcla tres certificaciones (CPTS, COAE, CWEE). No respondía a «¿cuánto me queda para cerrar la CPTS?».
- **Cada tarea enlazaba a un solo módulo.** La semana 3 cubre *Password Attacks* y *Login Brute Forcing*, pero solo se podía pulsar el primero. Lo mismo en el resto: el plan tiene 59 módulos repartidos en 27 semanas.
- **La deuda conocida tenía dos copias**: la constante `DEUDA_CONOCIDA` del bloque 2 y `CLAUDE.md § Deuda abierta`. La propia ADR 075 lo dejaba como consecuencia pendiente.
- **El temario se había desincronizado del disco**: 21 de sus 129 rutas de módulo apuntaban a carpetas renombradas o inexistentes (las de CRTO seguían la numeración vieja de Active Directory). Ningún indicador lo detectaba.

Además, el buscador fallaba con consultas en lenguaje natural que mezclaban tema y eje («kerberoasting sin alertas» ponía en segundo lugar la nota de alertas de Kismet), y las tintas suaves no llegaban a 4,5:1 de contraste en el modo claro.

## Decisión

1. **`## Deuda conocida` del temario es la fuente única** de lo que está a medias a propósito: una línea `` - `ruta/` · motivo `` por entrada. La Home la lee, la agrupa con su motivo en Salud y no la cuenta como aviso. `DEUDA_CONOCIDA` desaparece del código, y `CLAUDE.md` remite a esa sección en lugar de mantener su propia lista.
2. **Las rutas entre backticks de una línea de módulo son enlaces**, con una carpeta por par de backticks. Se corrigieron las 21 rotas. Un indicador nuevo de Salud, **«Rutas del temario»**, avisa cuando una deja de existir.
3. **Un chip por módulo**, sacado de la tabla `### Desglose por módulo`. El nombre oficial de HTB se casa con la línea del temario de su certificación por solape de tokens, y de ahí a su carpeta y a su `.base`. Los chips salen en la tarjeta foco, en las listas cortas y en la lista completa, con las horas, la parte y el tramo del módulo partido en el tooltip.
4. **Una fase por certificación** dentro del plan. Cada fase muestra lo cerrado, la fecha de fin y las horas que quedan, más una **proyección al ritmo del plan que se arrastra** de una fase a la siguiente. Los indicadores de «Ahora» pasan a medir **la fase en curso**: horas por delante en CPTS y horas por semana para cerrarla. Cada tarjeta de certificación dice su fase.
5. **Buscador con grupos y coordinación.** Una nota que cubre toda la consulta gana a otra que solo cubre su término más raro. Los sinónimos van atados a un eje `Tipo/`, y cuando la consulta trae un tema funcionan como modificadores. Admite `#etiqueta` como filtro y la palabra a medio escribir. Con la caja vacía, enseña lo reciente.
6. **Ayuda dentro del panel**:
   - un ⓘ por sección;
   - `aria-label` con la fórmula en casi todo número, barra o chip;
   - la guía «Cómo se lee», con la tecla `?`;
   - roles ARIA: regiones, *combobox*, `aria-pressed`, `aria-controls`.
7. **Contraste AA medido sobre el DOM real** en los dos temas. Se subieron `--pkm-ink-soft`, `--pkm-ink-faint` y el rojo del modo oscuro.
8. **Salud pasa de 8 a 10 indicadores**, con los nuevos «Enlaces rotos» y «Rutas del temario», y cada uno dice cómo se arregla.
9. **La Home abre en vista de lectura** (`view` del plugin Homepage). Así se cierra el pendiente de la ADR 075: en Live Preview una tecla con el foco fuera del buscador escribía en la nota.
10. **Cada módulo se marca desde su chip, y el avance se calcula solo.** La casilla del chip escribe `✅` delante del módulo en su fila del desglose. El avance de la semana pasa a ser las horas oficiales de los módulos marcados entre las de la semana, y manda sobre `[hecho:: %]`, que queda para las tareas sin desglose. El estado de la tarea y las casillas se mantienen de acuerdo en la misma escritura: marcar uno la pone en progreso, marcar el último la cierra, desmarcar en una cerrada la reabre, y el círculo marca o desmarca todos al cerrar o reabrir. La semana 4, ya cerrada, se migró con sus cuatro módulos marcados.
11. **La deuda conocida admite notas planificadas**: `` `[[Nombre]]` · motivo `` cubre solo los enlaces a esa nota. Así las dos notas pendientes del recon web (`36` y `37`) no esconden el resto de avisos del playbook que las enlaza, cosa que habría pasado al declarar su ruta.

## Alternativas descartadas

- **Dejar la deuda en `CLAUDE.md` y que la Home la lea de ahí.** `CLAUDE.md` es para el agente y tiene que ser corto. El temario ya es el contrato que la Home lee, y la deuda es estado del vault, no una instrucción.
- **Una columna nueva en el Desglose con la ruta de cada módulo.** Habría duplicado lo que ya dicen las líneas del temario. Casar por nombre funciona: de los 59 módulos del plan, casan los 59 sin falsos positivos.
- **Proyectar cada fase con su propio calendario**, sin arrastre. Daría a COAE una fecha que el retraso de CPTS ya hace imposible.
- **Sinónimos simples, sin atarlos a un eje.** Era lo que devolvía notas de detección genéricas para «evasion edr».

## Consecuencias

- **El temario gana tres reglas de contrato**, documentadas en su callout y en la skill `pkm-home`:
  - la sección `## Deuda conocida`;
  - las rutas de módulo en backticks, una carpeta por par, sin `{a, b}` ni rangos;
  - el `### Desglose por módulo` alimenta los chips.
  
  Romper cualquiera de ellas se ve en Salud o deja un módulo sin chip.
- **Para saldar la deuda del proyecto C2 basta con borrar su línea** del temario. Ya no hay que tocar la Home.
- **El umbral de casado (0,6) y el alias `AD` son heurísticos.** Un módulo nuevo con un nombre muy distinto al de su línea del temario se queda sin chip. Se ve a simple vista, pero no salta como aviso.
- **La proyección supone que el ritmo futuro será el que reparte el plan.** Si el ritmo real es otro, la fecha engaña. El indicador «h/semana para cerrar» es el que avisa del desvío.
- **«Enlaces rotos» destapa 16 enlaces fuera de la deuda declarada** (Desarrollo ofensivo, el canvas de recon web, Blue Team, Ingeniería y el README). Los fantasmas del proyecto C2 son **15 destinos y 21 enlaces**, no los 9 que decía `CLAUDE.md`.
- **Las tareas con desglose siempre tienen avance**, aunque sea 0 %. Una semana sin módulos marcados con más de la mitad del plazo gastado sale «en riesgo»: la semana 3, que vence hoy, pasó a «en riesgo» con «Avance 0 % con el 100 % del plazo gastado». Es intencionado, porque marcar ya no cuesta nada, pero obliga a marcar lo que se va terminando.
- **Cerrar una tarea entera con un clic en la casilla del último módulo** es deliberado. Si una semana incluye trabajo fuera de los módulos, hay que dejar ese módulo sin marcar o reabrirla con el círculo.
- Con los arreglos de esta sesión, «Enlaces rotos» baja de 16 a **0** fuera de la deuda declarada. Los dos de `README` → `LICENSE` eran un falso positivo, porque Obsidian no indexa ficheros sin extensión, y el check ya los ignora.
