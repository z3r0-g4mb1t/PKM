---
tags:
  - Proyectos
  - Python
  - Evasion
  - Tipo/Proyecto
Descripción: "Traduce el plan de ataque (técnicas ATT&CK) a las reglas y correlaciones Sigma que lo encenderían y estima la telemetría, para elegir la variante más silenciosa"
Fecha de actualización: 2026-12-27
Nota previa: "[[20 - Diferenciador de autorización multi-identidad]]"
Nota siguiente: "[[22 - Envenenador de caché por confusión de clave]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 2-3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `premortem`

La evasión suele decidirse *después* de que salte la alarma: ejecutas, te detectan, cambias de técnica. `premortem` invierte el orden. Antes de tocar el objetivo, tomas tu plan —las técnicas ATT&CK que vas a usar— y la herramienta te dice <mark style="background: #FFB86CA6;">qué reglas de detección públicas se encenderían y qué telemetría dejarías</mark>, para que elijas la variante más silenciosa mientras todavía es barato cambiar. Es la Pyramid of Pain aplicada a ti mismo: subir por la pirámide (comportamiento, no IOCs) requiere saber qué comportamiento están observando.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

El defensor moderno detecta con reglas: SigmaHQ tiene miles, públicas, versionadas, mapeadas a ATT&CK. Son el mejor proxy disponible de "qué mira un SOC medio". El atacante casi nunca las consulta antes de operar, así que descubre la detección por las malas. `premortem` cruza tu **plan** contra ese corpus: para cada técnica que piensas ejecutar, encuentra las reglas que la cubren, señala qué telemetría las alimenta, y estima si tu forma concreta de hacerla las dispara o las esquiva. El resultado es un **presupuesto de detección** del engagement, no una carrera reactiva.

# Dos cambios de 2025 que reescriben este proyecto

La versión anterior de esta nota estaba construida sobre un modelo de datos que ya no existe, y le faltaba la pieza que de verdad te caza.

## ATT&CK v18 deprecó las Data Sources — y eso es una buena noticia

En **octubre de 2025**, ATT&CK v18 sustituyó las *Detections* y las *Data Sources* dentro de cada técnica por dos objetos nuevos:

| Objeto nuevo | Qué es | Cuántos hay (Enterprise) |
| - | - | - |
| **Detection Strategy** | El **comportamiento** que hay que buscar, independiente de plataforma | 691 |
| **Analytic** | La **lógica concreta** de detección, por plataforma | 1.739 |
| **Data Component** | La telemetría que alimenta a las analíticas | 106 |

Las *Data Sources* quedan **deprecadas**. Eso rompe el diseño anterior, que construía el índice `técnica → reglas → logsource` leyendo el modelo viejo con `mitreattack-python`.

<mark style="background: #8000E1A6;">Pero lo rompe hacia arriba: ATT&CK v18 ya hace la mitad del trabajo que el proyecto iba a hacer a mano.</mark> El mapeo «qué telemetría necesita detectar esta técnica» ya no hay que inferirlo del campo `logsource` de cada regla Sigma: viene dado por la cadena *Detection Strategy → Analytic → Data Component*, y con la autoridad de MITRE en vez de con una heurística propia. La separación *estrategia* (comportamiento) vs *analítica* (lógica por plataforma) es, además, exactamente la distinción de la Pyramid of Pain: la estrategia es el nivel «TTP» y la analítica el nivel «herramienta/artefacto».

El valor que queda —y sigue siendo el valor diferenciador— es la **óptica ofensiva**: dado *mi plan concreto*, con *mis variantes concretas*, qué de todo eso se enciende. Eso ATT&CK no lo hace ni lo va a hacer.

## Sigma tiene correlaciones, y un plan es una secuencia

Sigma **v2.0.0** (2024-08-08) incorporó **reglas de correlación**: `event_count`, `value_count`, `temporal` y `temporal_ordered` (proximidad temporal ordenada). pySigma las soporta desde el verano de 2024 y `sigma-cli` las convierte con `--correlation-method`, aunque la cobertura **varía por backend** (hay backends que no convierten una correlación temporal que abarque más de tres reglas).

Esto es lo más importante de toda la nota:

> [!danger]+ Un índice regla-a-regla no puede ver lo que te caza
> Un plan de ataque **es una secuencia de técnicas en el tiempo**. Cada paso, aislado, puede activar una regla de severidad baja que nadie mira. Los cuatro pasos en diez minutos activan una **correlación** de severidad crítica que despierta al analista de guardia. <mark style="background: #FF5582A6;">La arquitectura anterior —índice invertido técnica → reglas— es estructuralmente incapaz de representar eso</mark>, y por tanto le dice al operador «todo verde» justo en el escenario en el que lo van a pillar.
>
> El evaluador tiene que razonar sobre la **secuencia temporal del plan**, no sobre sus pasos por separado. Es la diferencia entre un pre-mortem útil y uno peligroso.

# Alcance del proyecto

Cuatro piezas sobre el ecosistema pySigma:

1. **Ingesta y mapeo del corpus.** Carga las reglas de SigmaHQ —**reglas simples y de correlación**— y las cruza con el modelo de ATT&CK v18 (Detection Strategies → Analytics → Data Components) para construir un índice `técnica → {reglas, correlaciones, telemetría requerida}`.
2. **Modelo del plan como secuencia temporal.** El operador declara su plan como una secuencia de técnicas (IDs de ATT&CK) con parámetros *y con un orden y una ventana temporal estimada*: "Kerberoasting con NetExec a T+0, dump LSASS con comsvcs a T+15min". El tiempo es parte del modelo, no un comentario.
3. **Evaluador de reglas y correlaciones.** Para cada técnica recupera las reglas relevantes; para cada correlación, comprueba si la **secuencia del plan satisface su condición** (umbral, proximidad, orden). Evalúa con las condiciones de la propia regla Sigma y con un matcher heurístico declarado.
4. **Comparador de variantes.** Dada una técnica con varias implementaciones (LOLbin vs herramienta conocida, con/sin ofuscación), ordena por número y severidad de reglas que activaría, **y por si rompe o no una correlación**, y por qué telemetría requiere.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Plan → reglas Sigma que lo detectan | Convierte "creo que esto es sigiloso" en "estas 4 reglas públicas lo cazan", con nombre y enlace |
| **Evaluación de correlaciones sobre la secuencia** | La pieza crítica: cuatro pasos individualmente inocuos que juntos disparan una correlación crítica. Es lo que de verdad te caza |
| Mapa de telemetría requerida (vía Data Components) | Cada analítica necesita una telemetría concreta; si el objetivo no la recoge, la detección es inofensiva — saberlo cambia el plan |
| Comparador de variantes por ruido | Ordena las formas de hacer una técnica por detectabilidad, incluyendo si la variante rompe la ventana de una correlación |
| Cobertura ATT&CK del plan | Pinta tu recorrido sobre la matriz y marca los pasos "calientes" frente a los huecos |
| Conversión a la query del SIEM objetivo | pySigma traduce la regla al lenguaje del SIEM (Elastic, Splunk, Sentinel) — útil para el purple team y para el reporte |

# Funcionalidades secundarias

- **Reordenación y espaciado del plan**: si una correlación se dispara por proximidad temporal, sugerir la separación mínima que la rompe. Es la recomendación más accionable que la herramienta puede dar y sale gratis del modelo temporal.
- **Contra un ruleset propio del cliente**: en whitebox/purple, ingerir las reglas reales del cliente en vez de SigmaHQ y evaluar el plan contra su detección concreta.
- **Post-mortem inverso**: tras la operación, cruzar lo que *realmente* saltó (si el cliente comparte alertas) con lo predicho, y recalibrar las heurísticas.
- **Sugerencia de evasión**: para un paso caliente, apuntar a la nota del vault con la variante más sigilosa (living-off-the-land, timing, blending) — no la ejecuta, la recomienda.
- **Export purple team**: informe de cobertura de detección por técnica, el entregable que un ejercicio purple valora tanto como los hallazgos ofensivos.

# Casos de uso y actores

- **Red teamer** planificando un engagement evasivo: decide la ruta y **el calendario** por su presupuesto de detección, no a ciegas.
- **Purple team**: usa el mismo artefacto para medir la cobertura de detección del cliente y priorizar qué reglas —y qué correlaciones— escribir.
- **Blue team / detección**: al revés, ver qué técnicas de su plan de amenaza quedan sin cubrir por su ruleset actual.

# Qué existe ya y dónde se queda corto

- **pySigma / sigma-cli** convierten reglas y correlaciones a queries de SIEM. Es la tubería, no el análisis: no cruzan un *plan de ataque* contra el corpus ni razonan sobre la secuencia.
- **ATT&CK v18** da ahora Detection Strategies, Analytics y Data Components. Es la fuente del mapeo técnica↔telemetría, no un evaluador: no sabe nada de tu plan ni de tus variantes.
- **Proyectos de cobertura ATT&CK** (tipo SIGIL) miden qué técnicas cubre un ruleset, en óptica defensiva. `premortem` usa la misma base desde la **óptica ofensiva**.
- **NoiseHound** hace algo análogo pero acotado a rutas de BloodHound en AD, con su propio corpus de telemetría. `premortem` es general y se apoya en el corpus público de Sigma.

El hueco: **un pre-mortem dirigido por el plan, que razone sobre la secuencia temporal y las correlaciones**, no solo sobre reglas sueltas.

# Lo que la defensa de 2026 te va a romper

Aquí la defensa no es un obstáculo lateral: es el objeto de estudio. Lo que hay que modelar bien es **cuánto se parece el proxy público a la detección real**.

- **El SOC no corre SigmaHQ tal cual.** Tiene sus reglas, sus exclusiones, su nivel de madurez. `premortem` estima con lo público; el resultado es una hipótesis informada. <mark style="background: #FFB8EBA6;">Presentarlo como certeza es el error que lo convierte en peligroso</mark>, porque induce exactamente la confianza que hace que te pillen.
- **La detección por comportamiento no está en ninguna regla.** El XDR moderno puntúa secuencias con modelos, no con condiciones YAML. Un plan que esquiva las 1.739 analíticas de ATT&CK y todas las correlaciones de Sigma puede seguir levantando un *incident score* por anomalía. Lo que el proyecto reduce es la **sorpresa**, no el riesgo.
- **El `logsource` es la clave infravalorada, y ahora tiene nombre propio.** Una analítica perfecta es inofensiva si el objetivo no recoge su Data Component (muchos entornos no tienen Sysmon ni auditoría de línea de comandos). Modelar qué telemetría existe en *ese* cliente sigue siendo tan importante como qué reglas hay — y con v18 ese modelado es directo, porque los Data Components son una lista cerrada de 106.
- **Las correlaciones son la tendencia.** Que Sigma incorporase correlaciones en la v2.0 no es casualidad: el SOC maduro de 2026 detecta cadenas, no eventos. Un pre-mortem que solo mira reglas simples está midiendo la detección de 2021.

# Por qué Python

pySigma *es* Python: parsear reglas y correlaciones Sigma, extraer tags ATT&CK y convertir a queries de SIEM es literalmente llamar a la librería oficial. `mitreattack-python` lee el STIX de ATT&CK, incluidos los objetos nuevos de v18. Todo el ecosistema de detección-como-código (pySigma, backends, pipelines) vive en Python. Reescribir el parser de Sigma en Go para esto sería absurdo.

# Arquitectura

El proyecto es un **índice invertido** más un **evaluador temporal**. La ingesta del corpus se hace una vez y se cachea; la consulta del plan es rápida. Separar la **ingesta** (lenta, offline) de la **evaluación** (interactiva) es la decisión que mantiene la herramienta usable.

```mermaid
flowchart TB
  SIG["SigmaHQ: reglas<br/>+ correlaciones v2.0"] --> ING["Ingesta (pySigma)"]
  ATT["ATT&CK v18 (STIX):<br/>Strategies → Analytics<br/>→ Data Components"] --> ING
  ING --> IDX["Índice cacheado<br/>técnica → reglas + telemetría"]
  PLAN["Plan del operador<br/>(técnicas + variantes + TIEMPO)"] --> EV["Evaluador"]
  IDX --> EV
  TEL["Modelo de telemetría<br/>del objetivo"] --> EV
  EV --> SEQ["Evaluador de correlaciones<br/>sobre la secuencia"]
  SEQ --> BUD["Presupuesto de detección<br/>+ comparador + reordenación"]
```

- **Ingesta** (`CorpusIndex`): parsea el corpus con `pySigma` (reglas y correlaciones), cruza con los Data Components de v18, construye el índice. Cacheable: el corpus cambia despacio, y conviene **fijar el commit** de SigmaHQ para que el resultado sea reproducible.
- **Modelo del plan** (`AttackPlan`): secuencia ordenada de `(técnica, variante, t_offset)`. Validado con `pydantic`.
- **Evaluador**: cruza plan × índice; el matcher técnica→variante es **heurístico y explícito** (reglas declaradas, no magia), lo que permite auditar por qué algo se marca caliente.
- **Evaluador de correlaciones**: comprueba si la secuencia satisface la condición de cada correlación candidata.

## Cómo se evalúa una correlación contra el plan

Es el núcleo nuevo, y es simple de describir y fácil de hacer mal: una correlación tiene una condición sobre **un conjunto de reglas base**, un **umbral** y una **ventana temporal**. El plan la dispara si sus pasos cubren esas reglas dentro de la ventana — y, en `temporal_ordered`, en ese orden.

```mermaid
sequenceDiagram
  participant P as Plan (secuencia)
  participant E as Evaluador
  participant I as Índice
  participant C as Correlación

  P->>E: pasos [(T1558.003, t=0), (T1003.001, t=15m), ...]
  loop por cada paso
    E->>I: reglas base que cubre esta variante
    I-->>E: {regla_a, regla_b}
  end
  E->>C: ¿qué correlaciones usan estas reglas base?
  C-->>E: corr_X (temporal_ordered, 3 reglas, ventana 30m)
  E->>E: ¿el plan cubre las 3 en orden<br/>dentro de 30 min?
  alt sí
    E-->>P: CALIENTE — corr_X (crítica)<br/>sugerencia: separar paso 3 a T+35m
  else no
    E-->>P: reglas simples activadas (bajas),<br/>correlación no satisfecha
  end
```

<mark style="background: #FFB86CA6;">La sugerencia de reordenación sale gratis del modelo</mark> y es lo más valioso que la herramienta puede devolver: no «no hagas esto», sino «haz esto 35 minutos más tarde y la correlación no se cierra».

Decisión de ingeniería: el matcher variante↔regla se diseña como **plugins declarativos** (un catálogo de técnicas bien modeladas que crece), y la salida siempre lleva **nivel de confianza**. La honestidad sobre la incertidumbre es parte del contrato, no un adorno.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Parseo de reglas y correlaciones | `pySigma` + backends | Es *la* librería oficial; soporta correlaciones desde 2024 y las convierte con `--correlation-method` | `sigmac` (deprecado) o parseo YAML propio — frágil |
| ATT&CK | `mitreattack-python` (STIX) | Lee Detection Strategies, Analytics y Data Components de v18 desde la fuente canónica | Scrapear la web de ATT&CK — quebradizo, y el modelo acaba de cambiar |
| Corpus | `SigmaHQ/sigma` (commit fijado) | Miles de reglas versionadas; fijar el commit hace el resultado reproducible y comparable entre corridas | Copiar reglas sueltas — sin trazabilidad |
| Índice/datos | `pandas` | Cruces plan×reglas×telemetría y cobertura como tablas | Diccionarios anidados — consultas ilegibles |
| Validación | Atomic Red Team + SIEM en Docker | Ejecutar las técnicas de verdad y comparar lo que saltó con lo predicho. **Es lo que convierte el proyecto en medible** | Validar contra la intuición — sin cifra |
| Informe | `matplotlib` | Cobertura sobre la matriz ATT&CK y presupuesto de detección para el entregable purple | — |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Índice + consulta simple (semana 1)**: ingesta de SigmaHQ con `pySigma`, cruce con el modelo v18, y una consulta "dame las reglas y la telemetría de T1558.003". El esqueleto que prueba el parseo y el mapeo nuevo.
2. **Modelo de plan temporal + telemetría del objetivo**: `AttackPlan` con offsets validados y modelo de qué Data Components recoge el objetivo; una analítica sin su telemetría se marca inofensiva.
3. **Evaluador de correlaciones + sugerencia de reordenación**: el diferenciador. Comprobar la condición de cada correlación contra la secuencia y proponer el espaciado que la rompe.
4. **Comparador de variantes + conversión a SIEM + informe purple**: catálogo de técnicas bien modeladas con matcher heurístico y confianza, `sigma convert` al lenguaje del objetivo, cobertura sobre la matriz, y el modo "ruleset del cliente".

# Cosas a tener en cuenta

> [!warning]+ Sigma es un proxy de la detección, no la detección real
> El SOC del objetivo no corre SigmaHQ tal cual. `premortem` estima con lo público; el resultado es una hipótesis informada, no una garantía de sigilo. Presentarlo como certeza es el error que lo convierte en peligroso.

- **Ausencia de regla ≠ ausencia de detección.** El objetivo puede detectar por ML, por analista, o por una regla que no está en SigmaHQ. La herramienta reduce sorpresas, no las elimina.
- **La cobertura de correlaciones depende del backend.** pySigma las parsea, pero no todos los backends las convierten, y algunos no admiten correlaciones temporales de más de tres reglas. El informe tiene que decir qué se pudo evaluar y qué no.
- **El mapeo técnica→variante es heurístico.** Decidir si "mi Kerberoasting concreto" encaja en una regla exige entender la condición de la regla; automatizarlo del todo es difícil. Empezar con un catálogo de variantes bien modeladas y ser honesto sobre la incertidumbre.
- **No ejecuta nada.** Es análisis y planificación pura; la ejecución la hace el operador. Eso lo mantiene del lado seguro y terminable.

# Dónde se tuerce

- **Quedarse en el índice.** El índice `técnica → reglas` se construye en tres días, funciona, y da la falsa sensación de proyecto terminado. Pero es la parte que ATT&CK v18 ya casi regala. Sin el evaluador de correlaciones, `premortem` es un buscador de reglas con pasos extra.
- **Convertirse en un conversor de Sigma.** `sigma convert` ya existe y es oficial. La tentación de pulir la salida al SIEM es la rama fácil; la secuencia temporal es la difícil.
- **Dar certeza.** El modo de fallo más grave de este proyecto no es técnico: es que alguien se fíe del «todo verde» y lo pillen. Cada salida lleva confianza y la ausencia de regla se declara explícitamente como ausencia de *prueba*, no de riesgo.
- **No montar el laboratorio de validación.** Sin Atomic Red Team contra un SIEM real, el proyecto no tiene cifra y sus predicciones no son falsables. Es el trabajo aburrido del que depende todo lo demás.

# Fuera de alcance

No ejecuta técnicas ni las evade activamente — planifica. No es un C2 ni un launcher. No sustituye al juicio del operador: informa la decisión, no la toma. El *cómo* evadir cada técnica vive en las notas del vault, no en esta herramienta.

# El entregable

**Criterio de terminado.** Dado un plan de 5-6 técnicas con sus tiempos, emite las reglas simples activadas, **al menos una correlación satisfecha**, la telemetría requerida por cada una vía Data Components, y una sugerencia de reordenación que rompa esa correlación; el comparador ordena dos variantes de la misma técnica por ruido.

**La métrica de impacto.** La única que vale aquí es la **falsabilidad**: precisión y cobertura del pre-mortem contra las alertas que de verdad saltaron. Se ejecuta el plan con **Atomic Red Team** contra el laboratorio, se recogen las alertas reales del SIEM, y se comparan con lo predicho. <mark style="background: #FF5582A6;">La cifra que se enseña: «predice el N % de las alertas que realmente saltaron, con un M % de falsas alarmas»</mark> — y, el dato con más peso de todos, **cuántas de las correlaciones que saltaron habrían sido invisibles para un índice regla-a-regla**. Esa segunda cifra es el argumento del proyecto convertido en número.

**El laboratorio.** Un SIEM en Docker (Elastic o Splunk Free) con el corpus de SigmaHQ cargado —reglas **y** correlaciones— delante de un Windows con Sysmon, y **Atomic Red Team** como ejecutor de las técnicas. Con eso el pre-mortem deja de ser una opinión: se predice, se ejecuta, se compara. Segundo perfil obligatorio: el mismo lab **sin Sysmon**, para demostrar que el modelo de telemetría cambia el veredicto.

**La demo.** El antes y el después de reordenar. Treinta segundos: el plan original marcado en rojo con la correlación crítica satisfecha; el plan con un paso movido 35 minutos, en verde, con la misma capacidad ofensiva. El README abre con el problema: *tus cuatro pasos son individualmente invisibles y colectivamente críticos, y ninguna herramienta te lo dice antes de ejecutarlos*.

# Conexiones en el vault

Es la materialización operativa de [[01 - Frameworks de threat intelligence y la Pyramid of Pain]] y del [[00 - El mindset del atacante persistente]]: subir por la pirámide exige saber qué comportamiento se observa, y la separación v18 entre *Detection Strategy* y *Analytic* es esa pirámide con nombres de MITRE. Enlaza fuerte con [[08 - Cómo te ve el defensor]], [[02 - Cómo se construye una detección]] y [[01 - Mapa de telemetría de Windows]]. En AD, complementa a [[66 - Detección y evasión en AD]]. Desde la óptica azul, dialoga con [[01 - Sensores defensivos - tipos y colocación]].

> [!info]+ Fuentes
> - MITRE, [ATT&CK Updates — October 2025 (v18)](https://attack.mitre.org/resources/updates/updates-october-2025/) — sustitución de Detections y Data Sources por Detection Strategies y Analytics, y conteos de Enterprise (consultado 2026-12-27).
> - SigmaHQ, [Sigma Specification v2.0.0](https://github.com/SigmaHQ/sigma-specification) — las reglas de correlación (`event_count`, `value_count`, `temporal`, `temporal_ordered`), añadidas el 2024-08-08.
> - SigmaHQ, [pySigma](https://github.com/SigmaHQ/pySigma) y [sigma-cli](https://github.com/SigmaHQ/sigma-cli) — parseo y conversión, incluida `--correlation-method`; la cobertura de correlaciones varía por backend.
> - Babinski, [Dive into Sigma Correlation Rules](https://micahbabinski.medium.com/dive-into-sigma-correlation-rules-d5df3f0a12f5) — recorrido práctico de los tipos de correlación y su conversión.
