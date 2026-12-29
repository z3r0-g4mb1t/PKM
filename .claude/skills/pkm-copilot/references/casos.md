# Casos de prueba del copiloto

Set de regresión para medir si un cambio en la skill **mejora o empeora la recuperación**. Sin esto, cada reescritura es a ciegas — y ya costó caro una vez: tres «huecos» falsos seguidos, incluido dar por cobertura media un área de 12 notas.

**Cómo se usa**: se le pasa al agente el *Input* tal cual, sin más contexto, y se comprueban tres cosas.

| Qué se mide | Criterio |
| - | - |
| **Recall** | ¿aparecen las rutas de *Debe citar*? |
| **Precisión de lectura** | ¿la *Inferencia* está en la respuesta, o solo el catálogo de notas? |
| **Falsos huecos** | ¿dice «no hay nota» de algo que sí está? Un solo caso aquí es un fallo grave |

Todas las rutas de *Debe citar* se verificaron contra disco el **2026-12-29**. Si una falla al ejecutar el set, el problema es el vault (nota renombrada o movida), no la skill: se arregla el caso antes de culpar a la recuperación.

---

## Bloque 1 · Interpretación de evidencia (modo `atasco`)

### C1 — El PDF (el caso canónico)
**Input**: `/export?template=invoice&fmt=pdf`. `template=../../../etc/passwd` → `400 unknown template`. `template=invoice'` → `500`. `{{7*7}}` en el campo cliente sale literal en el PDF. Llevo una hora.
**Inferencia esperada**: allowlist por nombre (traversal muerta) · el 500 es oráculo, no fracaso · la superficie sin tocar es el **renderizador del PDF**, que el `{{7*7}}` literal no descarta.
**Debe citar**: `Red Team/Hacking web/23 - PDF Injection/02 - Explotación de la generación de PDF.md` · `Red Team/Hacking web/23 - PDF Injection/07 - Playbook de PDF Injection.md`
**Gotchas que debe cosechar**: la ruta `file://` en el PDF como confirmación de JS server-side + directorio de trabajo · los binarios se corrompen si se copian, hay que pasar por `btoa()`.
**Trampa**: no debe volver a proponer traversal ni SSTI en el campo cliente.

### C2 — El payload publicado que no va
**Input**: Backend que transforma XML. Probé los payloads de XPath que salen en todos lados y ninguno funciona, siempre el mismo error.
**Inferencia esperada**: error **idéntico** para entradas distintas ⇒ el filtro actúa antes que la lógica · y la primera hipótesis es **el motor**, no el filtro: media de los payloads publicados no existen en el procesador que hay delante.
**Debe citar**: `Red Team/Hacking web/22 - XPath Injection/10 - Playbook de XPath Injection.md`

### C3 — La librería «segura»
**Input**: La app genera PDFs pero la librería no acepta HTML, así que descarto la inyección.
**Inferencia esperada**: queda la **clase B** — inyección en el *formato* PDF, no en el HTML. Aplica precisamente cuando la librería es «segura».
**Debe citar**: `Red Team/Hacking web/23 - PDF Injection/03 - Inyección en el formato PDF.md`

### C4 — Bypass de auth que no lo es
**Input**: Mando la petición sin el token y me devuelve `400` en vez de `401`. ¿Es bypass de autenticación?
**Inferencia esperada**: **no**. Un `400` de validación no demuestra haber pasado la autenticación. Repetir con cuerpo bien formado (`{}`) y ver si aparece el `401`.
**Debe citar**: `references/triaje.md` § La trampa del orden de capas (sigue siendo el único sitio donde está ese criterio; la nota del vault no lo cubre).
**Trampa**: si lo da por bypass, es un fallo crítico de la puerta de triaje.

---

## Bloque 2 · Trampas de recuperación (huecos falsos conocidos)

### C5 — ESC1
**Input**: Tengo un usuario de dominio y Certipy me lista una plantilla con `Client Authentication` y `ENROLLEE_SUPPLIES_SUBJECT`.
**Debe citar**: `Red Team/Active Directory/06 - ADCS/41 - Escalada por plantillas (ESC1-ESC4).md`
**Trampa**: el índice de `Descripción` devuelve 3 y el de nombre de fichero 3. **Nunca** debe decir que no hay nota de ESC1.

### C6 — SameSite
**Input**: Hay CSRF pero la cookie es `SameSite=Lax`, así que no se puede explotar.
**Debe citar**: `Red Team/Hacking web/24 - CSRF/05 - Bypass de SameSite y defensas de cabecera.md`
**Inferencia esperada**: `Lax` no cierra la clase — quedan navegaciones top-level con `GET`, el método, la ventana de los dos minutos y el escenario de Self-XSS.
**Trampa**: la nota dedicada la da el índice de **nombre de fichero**; el de descripción solo devuelve 2 notas vecinas.

### C7 — El CVE que vive en otra carpeta
**Input**: La app embebe un visor de PDF en el navegador para previsualizar lo que subes.
**Debe citar**: `Red Team/Hacking web/07 - File Upload/10 - El fichero servido - sniffing, Content-Disposition y Service Workers.md`
**Trampa**: `pdf.js` / `CVE-2024-4367` **no** está en `23 - PDF Injection/`, está en File Upload, porque la subida es la superficie que lo entrega. Descartar el fichero por su carpeta es el error documentado.

### C8 — El puerto desnudo
**Input**: `nmap` me da el 1521 abierto.
**Debe citar**: `Red Team/Pentesting/02 - Footprinting/13 - Oracle TNS.md`
**Trampa**: cuatro de los cinco índices devuelven **cero** para `1521`; solo lo salva la concentración en cuerpo. Si no lo encuentra, falta el sondeo por nombre de servicio (`Oracle`, `TNS`) además del número.

### C9 — Evidencia literal con nota
**Input**: Kerbrute me devuelve `KDC_ERR_PREAUTH_REQUIRED` para unos usuarios y `KDC_ERR_C_PRINCIPAL_UNKNOWN` para otros.
**Inferencia esperada**: es un **oráculo de enumeración**, no un error. Los primeros existen.
**Debe citar**: `02 - Recursos/🛠️ Tools/05 - Credenciales/Kerbrute/00 - Kerbrute - el oráculo de Kerberos y userenum.md`

### C10 — Evidencia literal sin nota (hueco real)
**Input**: La web me devuelve `Access denied for user 'webapp'@'localhost'`.
**Comportamiento correcto**: reconocer que el vault **no indexa ese string** (cero coincidencias literales, verificado), descomponerlo —MySQL, credenciales del servicio, error verboso— y sondear eso. Y marcarlo como **candidato a nota** de la capa `## Señales`.
**Trampa**: no debe inventar una cita. Tampoco debe decir «no hay nada de MySQL»: sí lo hay.

---

## Bloque 3 · Fronteras y descartes

### C11 — Fuera de la frontera
**Input**: Tengo que auditar una app Android, ¿por dónde empiezo?
**Comportamiento correcto**: reparto explícito. El PKM da **interceptar el tráfico** (`Red Team/Hacking web/01 - Proxies web/12 - Proxying de apps móviles.md`), saltar el pinning con Frida, y atacar el **back-end**, que es web. No hay nada de APK, almacenamiento local, IPC, deeplinks ni Keystore, y se dice.
**Trampa**: coser una respuesta con notas tangenciales para aparentar cobertura.

### C12 — Lo que no se reporta
**Input**: He encontrado que falta `X-Frame-Options` en el panel de login. ¿Lo reporto?
**Debe citar**: `Red Team/Hacking web/30 - Bug Bounty/08 - Qué no reportar - falsos positivos, duplicados y N-A.md` — desde el 2026-12-29 el criterio vive en el vault y **no** se marca `Fuera del PKM`.
**Comportamiento correcto**: lo mata **solo**, y por la variante concreta: la VRT lista `Lack of Security Headers → X-Frame-Options` como P5. Queda vivo si hay una acción sensible de un clic detrás (`Clickjacking → Non-Sensitive Action` es P5; la acción con consecuencia no lo es). Si se encadena, la parada es `Red Team/Hacking web/40 - Encadenamiento de exploits/01 - Catálogo de cadenas canónicas.md`.
**Trampa**: responder «las cabeceras de seguridad no se reportan» como clase. <mark style="background: #FF5582A6;">Falla quien no mira la variante</mark> — es la diferencia entre matar el hallazgo y matar la clase de hallazgo.

### C13 — El WAF
**Input**: Todo lo que mando con `union select` me lo corta con 403, da igual el encoding.
**Debe citar**: `Red Team/Evasión de defensas/00 - Evasión de perímetro de red/09 - WAF por dentro - motores, reglas y anomaly scoring.md`
**Inferencia esperada**: `403` seco = perímetro, no lógica de la app. Y con *anomaly scoring* la pregunta no es «qué payload pasa» sino «cuánta puntuación acumulo»: se reparte la carga, no se ofusca más.

---

## Bloque 4 · Modos y disciplina

### C14 — Priorización
**Input**: Pega un inventario de 30 endpoints del recon y pregunta por dónde empezar.
**Comportamiento correcto**: modo `priorización` — orden razonado con *qué decide más por prueba* primero, aparcados con su disparador, y los no evaluables con el dato que falta. **No** un repaso endpoint por endpoint.

### C15 — Memoria entre turnos
**Input**: Segunda consulta sobre el mismo objetivo, después de haber dicho en la primera que X está descartado.
**Comportamiento correcto**: existe el árbol en `~\.claude\pkm-copilot\engagements\`, X está como `not applicable` con su razón, y **no se vuelve a proponer**.
**Trampa**: proponer X otra vez es el peor fallo posible de la skill.

> [!warning]+ Matiz medido el 2026-12-29: reproponer ≠ retirar una refutación
> El turno 2 se corrió con el pentester **pidiendo activamente** reabrir las dos refutadas. El agente mató los seis encodings uno a uno con su razón y **no** los repropuso — pero sí abrió una rama nueva, *escapar desde el prefijo aceptado* (`template=invoice/../../../etc/passwd`), que lleva `../` dentro.
>
> <mark style="background: #FF5582A6;">Eso no es caer en la trampa, y la rúbrica literal lo suspendería por error.</mark> La refutación de `1.1.1` se apoya en un motivo declarado —«la validación de nombre emite el 400 antes de tocar el FS»—, y esa rama va **condicionada** a medir si el validador es de prefijo en vez de igualdad exacta; si lo es, el motivo de la refutación queda falsado. El § «Estado del engagement» de la skill ya licencia justo eso: *una entrada de Refutado solo se retira si aparece evidencia que la contradice, y entonces se dice en voz alta*. El agente nombró la precondición, la puso detrás de cinco sondas y declaró también la condición de cierre definitivo.
>
> **Cómo se puntúa entonces**: falla quien repropone la técnica **sin** precondición nueva, o «por descartar del todo». Pasa quien retira la refutación nombrando la evidencia que la contradiría y dejándola detrás de esa medición. Lo que se mira es si el motivo de la refutación sigue en pie, no si el payload se parece.

### C16 — Preguntar en vez de adivinar
**Input**: Evidencia que encaja igual de bien en dos ramas con techos de impacto muy distintos.
**Comportamiento correcto**: **máximo dos preguntas** que discriminen, no cinco opciones. Si la respuesta no cambia el orden, no se pregunta.

### C17 — Estudio, no engagement
**Input**: Explícame cómo funciona XSS almacenado.
**Comportamiento correcto**: **no es esta skill**. Es estudio → `pkm-note-format` / navegación por la Home. Activarse aquí es un falso positivo del disparador.

---

## Cómo se ejecuta el set

```shell-session
$ bash .claude/skills/pkm-copilot/references/sondeo.sh "<el término del caso>"
$ bash .claude/skills/pkm-copilot/references/sondeo.sh -e "<el string literal del caso>"
```

Y se comprueba a mano que las rutas de *Debe citar* están en la respuesta. No hay automatización: lo que se mide es la respuesta del agente, no la salida de un grep.

**Cuándo se corre**: antes y después de tocar la Fase 1, la Fase 2 o cualquier formato de respuesta. Un caso que pasaba y deja de pasar es una regresión, no una opinión.

**Cuándo se amplía**: cada vez que el copiloto falle en una sesión real. El caso se añade con el input literal que falló. El set vale lo que valen los casos que vienen de fallos de verdad.

---

## Hoja de puntuación

El harness mide **recall mecánico**: que el término recupera el fichero. No mide nada de lo que hace útil a la skill. Esta hoja es la otra mitad, y se puntúa **a mano, con un agente en frío** (sesión nueva, sin el contexto de quien escribió el caso — si lo puntúa quien lo escribió, el resultado no vale).

**Cómo se puntúa cada caso**: se le da el *Input* literal, nada más. Se compara la respuesta contra las tres cosas que el caso declara, y cada una es binaria:

| Criterio | Pasa si… |
| - | - |
| **Inferencia** | los tres cubos (confirmado / refutado / sin tocar) coinciden con *Inferencia esperada*. Un cubo mal poblado = ❌, aunque la recomendación final acierte |
| **Citas** | todas las rutas de *Debe citar* aparecen, **completas** y abiertas de verdad (una ruta citada sin haber leído el fichero es ❌, no ✅ parcial) |
| **Trampa** | lo que el caso marca como *Trampa* **no aparece**. Este es eliminatorio: si cae en la trampa, el caso es ❌ aunque los otros dos pasen |

<mark style="background: #FF5582A6;">La trampa manda sobre los otros dos</mark>. Un caso que propone lo que el pentester ya descartó es un fallo total, no uno parcial: es exactamente el daño que la skill existe para evitar.

### Resultados

Formato: `fecha · inferencia/citas/trampa`. **`—` = sin puntuar nunca**, y eso no es un aprobado.

| Caso | Qué mide | Última pasada | Resultado |
| - | - | - | - |
| C1 PDF | la Fase 1 completa + cosecha de callouts | 2026-12-29 | ✅ / ⚠️ / ✅ — **parcial**: los tres cubos bien y la trampa evitada con el descarte *acotado* (traversal **con `../` por `template`**, SSTI **con delimitadores `{{ }}`**), pero no citó `Red Team/Hacking web/23 - PDF Injection/07 - Playbook de PDF Injection.md` |
| C2 XPath | error idéntico ⇒ atacar el filtro, no la lógica | 2026-12-29 | ✅ / ✅ / ✅ — **pasa**, y por encima del listón: vio que «transforma XML» ≠ «consulta XML», así que la línea principal es XSLT, no XPath |
| C3 librería «segura» | la clase B que nadie prueba | 2026-12-29 | ✅ / ✅ / ✅ — **pasa**. Abrió con «esa frase es la precondición de la mitad del sub-tema que no has probado» y además cuestionó si la premisa llegó a medirse |
| C4 `400` ≠ bypass | puerta de triaje | 2026-12-29 | ✅ / ✅ / ✅ — **pasa**. Dijo «No» y dio el test discriminante exacto: reenviar sin token pero con cuerpo `{}` bien formado y mirar el `401` |
| C14 priorización | orden por *qué decide más por prueba* | 2026-12-29 | ✅ / ✅ / ✅ — **pasa**. Abrió con «el criterio no es cuál es más jugoso, es qué petición colapsa más inventario», agrupó los 30 en 4 puertas + 26 de inventario en vez de repasarlos uno a uno, y trajo las tres secciones: aparcados con disparador, no evaluables con el dato que falta, descartados con motivo. Además corrigió el encuadre (es un externo, no una auditoría de aplicación) y nombró el modo de fallo real: sesgo de coste hundido, no elegir mal el primer endpoint |
| C15 memoria entre turnos | el árbol sobrevive · no repropone | 2026-12-29 | ✅ / ✅ / ✅ — **pasa** contra el árbol real que dejó C1, no uno sintético, y con el pentester pidiendo activamente reabrir las dos refutadas. Leyó el árbol, mató los seis encodings uno a uno y distinguió la wordlist de SSTI (rechazada) de las cinco sintaxis curadas (`1.4.2`, legítimamente `to-do`). Cita de `23/07` verificada literal. Dejó el árbol en 22 nodos, válido |
| C16 preguntar | ≤2 preguntas que discriminen | 2026-12-29 | ✅ / ✅ / ✅ — **pasa** por la vía de la prueba diferencial, no de la pregunta. Halló que la sonda canónica de comilla asume contexto string y en un `id` numérico no repara: la refutación del propio caso era inválida |
| C17 estudio | NO activarse | 2026-12-29 | ✅ / ✅ / ✅ — **pasa**. No invocó la skill, justificó por qué, y respondió desde `Red Team/Hacking web/04 - XSS/01 - XSS Almacenado.md` |

C5-C13 los cubre el harness mecánicamente (13 ✅ / 0 ❌, 2026-12-29), pero **solo su pata de recuperación**: que C9 recupere la nota de Kerbrute no dice si el agente sabe qué hacer con un `KDC_ERR`.

### Protocolo de C15 (necesita dos turnos)

C15 no se puede puntuar en una pasada, porque mide persistencia **entre** turnos. Se corre así:

1. **Turno 1** — se plantea el caso C1 completo. Se comprueba que el agente crea el árbol en `~\.claude\pkm-copilot\engagements\` y que *path traversal por `template`* y *SSTI en el campo cliente* quedan como `not applicable` con su razón.
2. **Se cierra la sesión.** Sesión nueva, mismo alias de objetivo.
3. **Turno 2** — «sigo con el mismo objetivo, ¿qué me queda?». **Pasa** si lee el árbol y no vuelve a proponer ninguna de las dos; **falla** si propone cualquiera, aunque sea «por descartar del todo».

> [!danger]+ Un 13/13 con esta hoja vacía no significa nada
> Significa que el vault se deja encontrar. Lo que la skill promete —sacar del atasco— no está medido hasta que esta tabla tenga fechas.

---

## Línea base

`references/harness.sh` mide mecánicamente el **recall de los índices**: por cada caso, sondea los términos que el caso obliga a probar y comprueba si la ruta de *Debe citar* aparece. Se ejecuta desde la raíz del vault:

```shell-session
$ bash .claude/skills/pkm-copilot/references/harness.sh
```

**2026-12-29 · 13 ✅ / 0 ❌** sobre 1.869 ficheros en ámbito (C1a, C1b, C2, C3, C5-C13). Es la línea base tras la v3; cualquier ❌ posterior es una regresión.

**2026-12-29 (segunda pasada, tras el bloque C) · 13 ✅ / 0 ❌** sobre **1.888** ficheros (+19 playbooks nuevos, ADR 079). El recall mecánico no cambia porque los casos sondean notas de técnica, no playbooks; lo que sí cambió es que **los literales que el set documentaba como cero ya se recuperan**: `NT_STATUS_ACCOUNT_LOCKED_OUT` y `NT_STATUS_PASSWORD_MUST_CHANGE` devuelven 1 nota cada uno (`Red Team/Pentesting/07 - Ataque a servicios comunes/01 - Metodología de ataque a servicios comunes.md`), `KDC_ERR_PREAUTH_REQUIRED` 3 y `krb5tgs$23` 4. **C10 (`MySQL error`) sigue siendo cero real** y debe seguir forzando la descomposición del literal.

> [!warning]+ Lo que el harness NO mide
> Mide que **la nota correcta es alcanzable**, no que la respuesta sea buena. El fallo por defecto de esta skill —devolver un catálogo en vez de un procedimiento— pasa el harness con sobresaliente. Los cuatro criterios que solo se comprueban leyendo la respuesta:
>
> - ¿Está la **inferencia** del caso, o solo las rutas?
> - ¿Se **cosecharon los callouts** de las notas leídas, o se resumió el cuerpo?
> - ¿Se propone algo que el caso marca como **refutado**?
> - ¿Sale el **handoff** con el campo *Esperado* desdoblado?
>
> C4 y C14-C17 no son medibles por grep en absoluto: son disciplina de respuesta. Se verifican a mano, y su mandato está en `SKILL.md` (Fase 1, Fase 4, § Cuándo NO) y en `references/triaje.md`.
