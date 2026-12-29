# Formatos de respuesta

Nunca una tabla-catálogo de notas. Tres formas, según el modo. Las piezas comunes —**handoff**, **coste** y **marcadores de parada**— están al final y aplican a las tres.

---

## Modo `superficie` — «tengo esto delante, ¿qué cabe?»

```
Superficie: <la situación en una línea>

Qué probar (por prioridad):

1. <Técnica> — confianza <alta|media|baja> · coste <minutos|horas>
   Precondición: <qué debe ser cierto> (y si se cumple o falta confirmarlo)
   Prueba: `<comando o payload mínimo, con los valores reales si los dio>`
   Control: <contra qué se compara para saber que el resultado significa algo>
   Si entra: <qué obtienes> → encadena a: <siguiente>
   Si falla: <qué descarta, y qué variante queda antes de abandonar>
   📄 <ruta completa de la nota> · <fecha de actualización si es sensible a versión>

2. …

Descartado: <técnica> — <por qué no aplica aquí>
Fuera del PKM: <hipótesis sin nota, marcada como tal>  (si aplica)
Huecos: <candidato a nota>  (si lo hay)
```

**Tantas opciones como superficies distintas haya de verdad**, ni una de relleno. Si solo encajan dos, son dos; si la superficie es rica, pueden ser siete. Cada opción tiene que tener su precondición nombrada; la que no la tenga se queda fuera. Si una opción necesita cuatro líneas de matiz para ser accionable, se le dan las cuatro.

---

## Modo `atasco` — el importante

Aquí no se lista: se **opera**. La respuesta es un procedimiento con ramas.

```
Lectura de la situación
  Confirmado: <lo que la evidencia establece>
  Refutado:   <lo que queda muerto, y por qué>
  Sin tocar:  <superficie identificada y no probada>

Hojas pendientes (todas, antes de elegir)
  <id> <tarea> — <probabilidad> × <techo de impacto> × <coste>
  <id> <tarea> — …
  → Elegida: <id>, porque <la inferencia concreta>

── Línea principal · <nombre>
Por qué esta: <la inferencia concreta que la señala, no una generalidad>

  Paso 1 — <acción>
     `<comando/payload>`
     Control: <la petición de contraste, si hace falta una>
     Esperado: <qué se ve si va> · Si sale <otra cosa>: <qué significa>
  Paso 2 — …
  Paso n — …

  Techo de impacto: <a dónde llega esto si entra>
  Coste: <minutos|horas>
  📄 <rutas completas>

── Ramas (cada una con su disparador)
  Si <observación concreta> → <rama>: <qué se hace> · coste <…> 📄 <ruta>
  Si <observación concreta> → <rama>: … 📄 <ruta>

── Trucos y gotchas (del PKM)
  - <el truco, tal y como lo dice la nota> 📄 <ruta>
  - <el gotcha que rompe el intento ingenuo> 📄 <ruta>

── Si nada de esto entra
  <criterio de abandono explícito> · <a qué superficie del 'sin tocar' se vuelve>

── Handoff
  <bloque compacto: ver § Handoff>

Demostración y reporte: <qué evidencia capturar> 📄 Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md
Fuera del PKM: …   Huecos: …
```

El bloque **Hojas pendientes** no es decorativo: es lo que impide heredar la fijación del pentester. Se enumeran **todas** las ramas vivas antes de elegir una, y se elige a la vista de la lista. Sin ese paso, la respuesta tiende a continuar la última cosa de la que se habló.

**Toda explotación confirmada termina en la pata de reporting**, y pasa antes por `references/triaje.md`. Lo que paga es validar y demostrar impacto, no lanzar ruido.

---

## Modo `priorización` — «tengo la superficie inventariada, ¿por dónde empiezo?»

El estado real al terminar un recon: cuarenta endpoints, doce puertos, seis subdominios. La pregunta no es qué probar en uno, es **en qué orden atacar el conjunto**.

```
Inventario leído: <N items> · <de dónde salió>

Orden de ataque:

1. <item> — <clase de bug que lo señala> · <por qué primero>
   Primera prueba: `<la mínima que decide si sigue o se cae>`
   Decide: <qué se aprende, pase lo que pase>
   📄 <ruta>

2. …

Aparcado (con su disparador para volver):
  <item> — volver si <condición concreta>

No evaluable todavía: <item> — falta <qué dato>
```

Criterio de orden, en este orden:

1. **Lo que decide más por prueba** — una petición que descarta seis endpoints vale más que una que confirma uno.
2. **Techo de impacto** de la clase que la superficie sugiere.
3. **Coste**: lo barato primero, a igualdad de lo anterior.
4. **Lo raro antes que lo común** — el endpoint que no encaja en el patrón del resto suele ser el que nadie ha mirado.

El material del vault para esto: `Red Team/Hacking web/02 - Reconocimiento Web/34 - Playbook y árbol de decisión del recon web.md`, su `Red Team/Hacking web/02 - Reconocimiento Web/Mapa de decisión del recon web.canvas`, `Red Team/Hacking web/30 - Bug Bounty/03 - Metodología de caza - mapear y atacar la aplicación.md` y `Red Team/Pentesting/07 - Ataque a servicios comunes/01 - Metodología de ataque a servicios comunes.md`.

---

## Handoff — el bloque que se copia al terminal

Cierra las tres formas. Está escrito **para alguien que no ha leído el resto de la respuesta**: el pentester dentro de dos horas, o la nota del engagement.

```
HANDOFF
  Tarea:     <id del árbol> <nombre>
  Hechos:    <lo imprescindible para ejecutarla: host o alias, puerto, ruta,
              parámetro, content-type, rol — los valores reales si los dio>
  Acción:    <qué se hace, en dos frases>
  Esperado:  <qué respuesta confirma> / <qué respuesta lo mata>
  Siguiente: <a dónde se va con cada uno de los dos resultados>
```

Sin el campo **Esperado** desdoblado el handoff no sirve: el valor no está en saber qué lanzar, está en saber **qué mirar** cuando vuelva la respuesta.

## Coste

Cada opción y cada rama lleva su coste relativo (`minutos` / `horas`). El pentester que dice «llevo una hora» está dando un dato operativo, y una rama de dos horas con techo medio puede ir **detrás** de una de cinco minutos con techo bajo. El coste no sustituye al impacto en el orden: lo desempata.

## Marcadores de parada

Para cerrar una línea de forma inequívoca, en vez de dejarla difuminada:

- `OBJETIVO ALCANZADO` — el techo de impacto de esta línea está demostrado; lo que queda es reporting.
- `SIN HOJAS` — no queda superficie `to-do` en el árbol. Es cuando se vuelve a inventariar, no cuando se improvisa.
- `BLOQUEADO: <qué falta>` — hay una rama viva pero necesita un dato o un acceso que ahora no hay.

---

## Ejemplo resuelto (modo `atasco`)

> **Pentester**: *App web con `/export?template=invoice&fmt=pdf`. Probé `template=../../../etc/passwd` → `400 unknown template`. Probé `template=invoice'` → `500`. Metí `{{7*7}}` en el campo «cliente» y sale literal en el PDF. El PDF lleva mi nombre dentro. Llevo una hora y creo que no hay nada.*

**Fase 1 (lo que la skill deduce antes de grepear):**

- *Confirmado*: hay **allowlist por nombre** de plantilla (el mensaje nombra el concepto «template», no la ruta); el valor llega a algo que lo **parsea** (la comilla da 500, no 400 → pasa el validador y revienta después); **datos del usuario acaban dentro de un PDF generado en el servidor**.
- *Refutado*: path traversal por el parámetro `template` — el filtro es por nombre, así que los encodings de `../` no van a ninguna parte. SSTI **en el campo «cliente»**.
- *Sin tocar*: el **renderizador del PDF** como superficie propia. `{{7*7}}` literal descarta la plantilla del servidor, no el **HTML** que el motor de PDF sí interpreta.
- *Control que falta*: el `500` solo es oráculo si `template=invoice"` o un valor basura **no** dan 500. Se pide antes de construir nada encima.

La línea principal no es ninguna de las tres cosas que probó: es **HTML injection en el generador de PDF**, y la señala el 500 diferencial + el hecho de que su nombre viaja al PDF. A partir de ahí: fingerprint del motor primero (decide todo el techo), luego JS server-side → SSRF → LFI en ese orden, con RCE como techo si el motor es DomPDF vulnerable. El `500` con comilla queda como **oráculo de segundo plano** para el parámetro `template`.

Notas que sostienen cada paso, con ruta completa, y los gotchas cosechados de sus callouts — por ejemplo que **ver una ruta `file://` en el PDF confirma a la vez que el JS corre en el servidor y cuál es el directorio de trabajo**, que es el punto de partida del LFI, y que **copiar datos binarios del PDF los corrompe** (hay que codificar en base64 con `btoa()` y trocear). Ninguna de las dos cosas se deduce; están escritas en `Red Team/Hacking web/23 - PDF Injection/02 - Explotación de la generación de PDF.md`.

Eso es la respuesta. No «aquí tienes las notas de PDF Injection».
