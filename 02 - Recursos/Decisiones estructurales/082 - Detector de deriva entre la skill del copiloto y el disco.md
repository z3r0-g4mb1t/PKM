---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-29
Estado: Aceptada
---

## Contexto

La pregunta que lo motivó: *«al actualizar un área o una nota, ¿hace falta tocar algo más para que la skill llegue a ella?»*. La respuesta tiene dos mitades y solo una estaba cubierta.

- **La recuperación no caduca.** Los seis índices de `sondeo.sh` se calculan contra disco en cada pasada: una nota nueva es recuperable en cuanto se guarda, sin tocar nada.
- **La capa curada sí caduca, y en silencio.** Las rutas que la skill cita, las cifras con las que justifica su propio diseño, el índice de playbooks del mapa y la § «Frontera de cobertura» no se enteran de nada.

El fallo ya había ocurrido dos veces en la misma semana. El **«18 de 173»** sobrevivió a dos revisiones de la skill porque nadie lo medía: `mapa-del-vault.md` decía 37 y `SKILL.md` y la guía decían 18. Y la § «Puntos ciegos» del mapa listaba como ausentes los 19 playbooks recién creados. <mark style="background: #FFB86CA6;">Una cifra obsoleta no rompe la recuperación, pero la skill la usa como argumento de su diseño, y eso sí cambia las respuestas</mark>: la frontera de cobertura desfasada hace que el copiloto conteste «el PKM no tiene nada de esto» citando el mapa como prueba.

El `harness.sh` existente no lo cubre: mide recall de 13 casos contra disco y da 13/13 exactamente igual mientras la capa curada miente.

## Decisión

**Un detector de deriva, `references/valida-mapa.sh`, encadenado al final del harness.** Cinco bloques:

| Bloque | Qué comprueba | Por qué importa |
| - | - | - |
| **A · Rutas** | que cada ruta `.md` citada en `SKILL.md`, los `references/` y la guía existe en disco | la skill se las ofrece al pentester para abrirlas. Distingue **rota** de **abreviada**: si el fichero existe con otro prefijo, es la propia política de citar con ruta completa la que se está incumpliendo |
| **B · Cifras** | recuenta en vivo notas, encabezados, `Descripción`, marks coral, wikilinks, callouts, `.base` y notas >2.500 palabras, y exige que el número formateado aparezca escrito | es el bug del «18 de 173» |
| **C · Coherencia entre ficheros** | que la misma cifra coincida en `SKILL.md`, el mapa y la guía | es *exactamente* el modo de fallo que ocurrió: un fichero actualizado y los otros no |
| **D · Playbooks** | que todo fichero con `Tipo/Playbook` esté listado en el mapa, y que el total escrito coincida con el de disco | un playbook que el mapa no lista no se consulta: la Fase 2 lo busca ahí |
| **E · Áreas** | que cada carpeta de primer nivel de `Red Team/` esté nombrada en el mapa | una carpeta nueva que el mapa ignora se responde como dominio ausente |
| **F · Sub-temas** | que cada carpeta de **segundo** nivel aparezca en la enumeración de su área, y que el recuento declarado por área cuadre con el disco | <mark style="background: #FFB86CA6;">es el caso más frecuente de todos</mark>: una carpeta nueva dentro de `Hacking web/`. Sin este bloque solo se delataba de rebote, por el conteo global de notas, sin decir qué había cambiado |

**La regla, escrita en el propio script: el script es el oráculo.** Si una cifra discrepa, se corrige el texto de la skill, no el script. Sin esa regla el detector se convierte en lo contrario de lo que pretende — una fuente más de cifras que discuten entre sí.

**`-q` para el encadenado**, que calla todo salvo los fallos, y salida `1` si hay deriva.

## Alternativas descartadas

- **Documentar el checklist y confiar en recordarlo.** Es lo que ya había (`CLAUDE.md` pedía reflejar áreas y playbooks nuevos en el mapa) y es justo lo que falló: la nota de la deuda estaba escrita y la cifra se quedó vieja igual. Un recordatorio no detecta nada.
- **Generar el mapa entero desde disco.** Mataría lo que lo hace útil: el mapa no es un listado, es **criterio** — qué nota responde a qué pregunta operativa, qué está cubierto *desde* otra área, qué es esquirla. Eso no se deriva de un `find`. Se valida, no se genera.
- **Meter las cifras en un bloque machine-readable** (YAML o JSON) y que la prosa lo referencie. Más robusto frente a reescrituras, pero rompe la lectura: la tabla de los seis índices se lee mejor con la cifra dentro. Compromiso adoptado: coincidencia por substring para cifras de cuatro dígitos o más, y **patrón contextual obligatorio por debajo de 1.000** — si no, un «47» suelto en cualquier frase da por buena una cifra obsoleta.
- **Validar también `Blue Team/` carpeta a carpeta.** Produce ruido, no señal: el mapa cubre esas raíces como bloque a propósito, porque la frontera de cobertura es sobre `Red Team/`. Se comprueba que la raíz aparece y nada más.
- **Fallar el harness entero si hay deriva.** No: son dos preguntas distintas («¿encuentra los ficheros?» y «¿sigue diciendo la verdad sobre sí misma?») y mezclar los contadores haría ilegible el resultado. El harness informa de la deriva y remite al detalle.

## Consecuencias

- **Probado en las dos direcciones.** En limpio da **26 ✅ / 0 ❌** y salida `0`. Con cinco derivas inyectadas a mano (cifra vieja, cifra pequeña desfasada, `18` frente a `37` entre ficheros, ruta inventada y playbook renombrado en el mapa) las detecta **las cinco** y sale `1`. Un validador que solo sabe pasar no vale nada.
- **El bloque F se añadió respondiendo a la pregunta obvia**: ¿y si creo una carpeta nueva dentro de un área? Sin él, el script fallaba —pero por el conteo global de notas, que no dice nada útil. Ahora nombra la carpeta y el recuento del área. Se comprobó creando `Red Team/Hacking web/45 - PRUEBA deriva` con una nota dentro: lo detecta por las dos vías y, borrada la carpeta, vuelve a `0`.
- **La enumeración se comprueba por NÚMERO, no por nombre.** El mapa abrevia a propósito (`` `07` Memoria y persistencia `` para la carpeta «07 - Memoria y persistencia en agentes»), así que exigir el nombre completo producía 107 falsos positivos. Y solo se exige a las áreas cuya cabecera declara un recuento: las que el mapa cubre en prosa (OSINT, C2) nunca prometieron enumerar.
- **Encontró tres defectos reales en su primera pasada**: `SKILL.md` citaba `07 - Playbook de PDF Injection.md` abreviado —en la puerta escrita ese mismo día, y contra la política de la propia skill— y el mapa citaba `(5 - 7).md`, que no es un nombre de fichero. El tercero lo sacó el bloque F: la enumeración de `Desarrollo ofensivo (GO)` declaraba 18 sub-temas y listaba 13 — faltaban `00` fundamentos, `06` bases de datos y filesystem, `09` plugins, `10` criptografía y `12` esteganografía, así que el copiloto no tenía por dónde enrutar a cinco sub-temas reales. Los tres corregidos.
- **Nueve cifras actualizadas en `SKILL.md`** porque el script mide distinto y mejor: los encabezados ahora **excluyen los bloques de código** (un `# HELP` dentro de un `shell-session` no es una entrada de índice; contándolos salían 10.836 en vez de 9.670), y los wikilinks del vault **excluyen `.claude/`**, para que la skill no se cuente a sí misma.
- **Queda una frontera clara de lo que esto NO mide**: si la skill responde bien. Eso sigue siendo `casos.md` con agente en frío. El harness ya lo dice en su salida y ahora el detector también.
- **La cifra `173`** (sub-temas de la matriz de ejes de la Home) no se recalcula: se comprueba solo que coincide entre los tres ficheros que la citan. Recalcularla exigiría replicar el filtro de la Home, y eso duplicaría una fuente de verdad en vez de validarla.
