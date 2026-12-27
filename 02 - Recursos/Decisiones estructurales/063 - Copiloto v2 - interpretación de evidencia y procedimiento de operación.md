---
tags:
  - PKM/Decisiones
Fecha de actualización: 2026-12-24
Estado: Aceptada
---

## Contexto
La v1 de `pkm-copilot` (ADR 053) resolvía bien la pregunta fácil —«¿cómo se explota X?», que es recuperar un sub-tema— y mal la que de verdad importa: **«probé X, Y y Z, obtuve W, ¿y ahora?»**. Su procedimiento empezaba por grepear términos literales, así que proponía técnicas **que el pentester ya había descartado**; y su formato de respuesta imponía «3-6 opciones, cada una cabe en un vistazo, el detalle está en la nota», que es literalmente un catálogo de notas. Para quien está atascado eso añade ruido.

Auditoría contra el vault real: el mapa de áreas cubría ~la mitad del árbol (faltaban C2, Desarrollo ofensivo, Wi-Fi, Hacking de protocolos, Proyectos, `Pentesting/03`, `06` y `12`, Blue Team y el arsenal por función); no había política de citas (riesgo de citar rutas inexistentes, y los ejemplos de la guía citaban en formato abreviado no abrible); no había política de fuentes externas ni de «cabeza vacía»; se ignoraban los ~3.700 callouts de `Red Team/` donde viven los trucos; y no existía procedimiento para report a medias, captura o HTTP crudo.

## Decisión
Reescribir la skill alrededor de **interpretar evidencia**, no de recuperar temas:

1. **Fase de lectura de evidencia antes de cualquier grep**, con tres cubos explícitos —*confirmado*, *refutado*, *sin tocar*— y criterio de lectura de respuestas (error distinto = información; origen del error; payload literal descarta ese punto del flujo, no todos; desdoblar «no funciona» en técnica vs payload).
2. **Dos formatos de salida**: `superficie` (menú priorizado) y `atasco` (procedimiento completo: línea principal con pasos, ramas con su disparador, trucos cosechados de los callouts, criterio de abandono, pata de reporting).
3. **Contrato de precisión**: precondición nombrable por opción o la opción no entra, confianza declarada en tres niveles, descartes obligatorios y razonados, y preguntar (máx. 2) en vez de adivinar.
4. **Política de conocimiento no negociable**: cabeza vacía, cita solo de notas leídas y con ruta completa, externo solo si lo referencia una nota, y lo propio del modelo aparte y marcado `Fuera del PKM`.
5. **Mapa del vault a `references/mapa-del-vault.md`**, completo y generado desde disco, para que SKILL.md quede operativo y el mapa mantenible por separado.
6. **Ingesta, presupuesto y estado**: procedimiento para report/captura/HTTP crudo, lectura escalonada en vez de 6 notas enteras, y fichero de estado del engagement fuera del vault.

Como trabajo de soporte se arregló el índice en el que se apoya la recuperación: **111 descripciones** reescritas (65 cortadas a media frase, 50 por encima de 182 caracteres), **40** sin comillas normalizadas y **20 notas** de `Redes/` e `Ingenieria/` que no tenían frontmatter.

## Correcciones durante la implementación

Dos reglas de la primera versión de la reescritura salieron mal y se corrigieron tras probar la skill contra casos reales:

- **La ausencia de sección `## Fuentes` se usaba como señal de calidad, y no lo es.** Buena parte del vault es **síntesis propia** de muchas fuentes (foros de seguridad, cursos, investigación) y eso es precisamente lo que lo hace valioso; contar referencias no mide nada. La skill llegó a avisar al pentester de «confianza media» por ese motivo, que es ruido y además desinforma. Regla corregida: **la confianza mide solo el encaje entre la evidencia y lo que la nota cubre**; la fecha entra únicamente si la técnica es sensible a versión. Y las fuentes externas se buscan **en todo el cuerpo** de la nota (`[<título>](<enlace>)`: librería, herramienta, CVE, advisory, RFC, foro), no en una sección final, y solo cuando la nota no basta para un punto concreto.
- **La recuperación se apoyaba en el campo `Descripción` como índice principal, y es el peor de los cinco que tiene el vault.** Una descripción es **una frase** y una nota tiene veinte ideas: describe *qué resuelve la nota*, no todo lo que trata, así que no encuentra la técnica que vive en una sección. Medido contra el vault: `ESC1` → **cero** resultados por descripción, con seis notas de ADCS que lo tratan; `cache poisoning` → **cero**, con cinco notas que lo llevan en el título; `SameSite` → dos, dejando fuera la nota dedicada `24 - CSRF/05`. Consecuencia real: en la sesión de pruebas el copiloto declaró **tres huecos de contenido inexistentes seguidos**, incluido calificar de «cobertura media» un área de 12 notas, y propuso extraer material que ya estaba escrito —entre otras cosas el `CVE-2024-4367` de PDF.js, documentado con causa raíz, versiones y mitigación en `07 - File Upload/10`. Decisión: **Fase 2 multi-índice**, con el nombre de fichero (1.502) y el encabezado de sección (**9.655**, 6,4 por nota) *antes* que la descripción, más concentración en cuerpo (≥3 hits ⇒ abrir el fichero), marks coral (2.674) y wikilinks (13.997); un script `references/sondeo.sh` que consulta los cinco de una pasada; y una **puerta obligatoria** —tres variantes del término, enumeración del sub-tema y consulta del mapa— antes de poder escribir la palabra «hueco».
- **Había presión implícita hacia respuestas cortas** (tope de «3-6 opciones», «cada opción cabe en un vistazo», un presupuesto de lectura justificado en tokens). Con casos senior reales eso empuja a leer en diagonal y a omitir matices. Regla corregida: **la longitud no es un criterio, la precisión sí** — se escalona la lectura para no gastarla en notas que no entran en la respuesta, nunca para leer menos de lo que la respuesta necesita; y las opciones son tantas como superficies reales haya, cada una con su precondición nombrada.

## Alternativas descartadas
- **Mantener el formato corto y confiar en que el pentester abra las notas** — es lo que hacía la v1. Falla porque quien está atascado necesita la **decisión** y el orden, no el índice; el detalle sí puede quedarse en la nota, pero la secuencia no.
- **Meter el mapa de áreas completo en `SKILL.md`** — con 1.502 notas en `Red Team/` infla la skill y la vuelve inmantenible justo en la parte que más cambia. Va a `references/`, que la skill lee cuando la situación cruza áreas.
- **Resolver el problema con metadatos `Requiere`/`Obtiene`** (el piloto que 053 dejó pendiente) — sigue sin atacar la causa: el fallo de la v1 no era de *recall*, era de **interpretación**. Con el mejor índice posible, una skill que no lee la evidencia seguiría proponiendo lo ya descartado.
- **Búsqueda semántica local (embeddings)** — mismo motivo que en 053, más que ahora hay evidencia de que el cuello de botella no está ahí.
- **Reescribir las ~1.500 descripciones para que todas digan «qué resuelve la nota»** en vez de solo las 111 defectuosas — coste desproporcionado frente a la mejora, y la skill ya tiene instrucción de no concluir ausencia desde un grep pobre.

## Consecuencias
- `SKILL.md` pasa de 127 a ~230 líneas y gana `references/`: la skill queda como procedimiento y el mapa como dato.
- La respuesta por defecto deja de ser un catálogo. El coste es una respuesta más larga; a cambio sirve para operar.
- El índice `Descripción` queda sano: 1.979/2.095 notas lo tienen, ninguna truncada ni por encima del límite, todas entrecomilladas.
- **Flaggeado, no tocado**: cuatro áreas académicas de `Ingenieria/` (Arquitectura Empresarial, Gestión de Datos, Transformación Digital, IoT) no tienen `.base` Level 2, así que sus notas se formatearon **sin `Area`**. Crear esos `.base` es decisión aparte (skill `pkm-bases`). `Redes/Capas de red (1 - 4).md` y `(5 - 7).md` están vacíos (0 bytes).
- La guía de uso se reescribe para reflejar los dos modos y la política de conocimiento; `CLAUDE.md` mantiene su fila sin cambios.
- Queda vivo lo de siempre: al añadir un área o un playbook, reflejarlo en `references/mapa-del-vault.md`.
