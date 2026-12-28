---
tags:
  - Web/Red-Team
  - PDF-Injection
  - Pentesting/Enumeracion
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Las cuatro herramientas que importan —exiftool, qpdf, pdfdetach y un laboratorio local— y por qué aquí no hay ni habrá un sqlmap"
Fecha de actualización: 2026-12-27
Nota previa: "[[03 - Inyección en el formato PDF]]"
Nota siguiente: "[[05 - Prevención de la generación de PDF]]"
Area: "[[PDF Injection.base|PDF Injection]]"
---

<mark style="background: #FF5582A6;">No existe un escáner de PDF injection, y no es un hueco del mercado: es que el bug no es automatizable</mark>. El `payload` depende del motor, del campo y del formato de la plantilla, y la confirmación suele estar en una petición OOB o en un adjunto, no en la respuesta HTTP. El arsenal es, por eso, de inspección y de laboratorio.

# 1 · exiftool y pdfinfo — el fingerprint

<mark style="background: #ADCCFFA6;">La herramienta más rentable del sub-tema</mark>: cinco segundos, y sabes contra qué estás.

```shell-session
$ exiftool -Creator -Producer -CreateDate -ModifyDate invoice.pdf
Creator     : Chromium
Producer    : Skia/PDF m120
Create Date : 2026:12:27 10:14:03+00:00
```

```shell-session
$ exiftool -a -G1 invoice.pdf     # todos los grupos, incluido XMP
$ pdfinfo invoice.pdf             # equivalente, sin dependencias de Perl
```

| Dato | Para qué sirve |
| - | - |
| `Creator` / `Producer` | El motor y su versión → la tabla de firmas de la [[01 - Detección y fingerprinting de generadores de PDF\|nota 01]] |
| `Skia/PDF mNNN` | La versión mayor de Chromium → antigüedad del contenedor |
| `CreateDate` vs tu petición | <mark style="background: #FFB86CA6;">La latencia real del *worker*</mark>: te dice si el PDF se genera en diferido |
| Zona horaria del `CreateDate` | A veces delata la región del servidor, útil para el recon |

# 2 · qpdf — leer el PDF por dentro

Imprescindible para la [[03 - Inyección en el formato PDF|clase B]], y útil en la A para confirmar qué objetos acabaron en el fichero. Descomprime el PDF a texto legible:

```shell-session
$ qpdf --qdf --object-streams=disable invoice.pdf out.pdf
$ grep -n -E '/JS|/JavaScript|/URI|/AA|/SubmitForm|/Launch' out.pdf
```

<mark style="background: #8000E1A6;">Ese `grep` es la comprobación de clase B en una línea</mark>: si tu entrada produjo un objeto `/JS` o un `/URI` que tú no pusiste, has roto la sintaxis del PDF. También revela si el generador deja tu texto en un *stream* comprimido (donde no se puede inyectar) o en uno plano.

```shell-session
$ qpdf --show-object=12 out.pdf       # inspeccionar un objeto concreto
$ qpdf --check invoice.pdf            # ¿el fichero está bien formado?
```

# 3 · pdfdetach — el paso que casi nadie da

Los adjuntos no se ven en la página renderizada. El vector `<link rel="attachment">` de WeasyPrint **solo** se confirma aquí:

```shell-session
$ pdfdetach -list invoice.pdf
1 embedded file
1: passwd
$ pdfdetach -saveall invoice.pdf
$ cat passwd
```

<mark style="background: #FF5582A6;">Si no corres esto, das por fallido un LFI que funcionó</mark>. Va en el checklist fijo, no solo cuando sospechas de WeasyPrint.

# 4 · Laboratorio local — donde se desarrollan los payloads

Reproducir el motor objetivo en local permite iterar sin tocar producción y sin gastar peticiones. Docker lo resuelve en una línea por motor:

```shell-session
$ docker run --rm -v "$PWD:/w" -w /w python:3.11-slim \
    bash -c "pip install -q weasyprint && weasyprint payload.html out.pdf"

$ docker run --rm -v "$PWD:/w" -w /w php:8.3-cli \
    bash -c "composer -q require dompdf/dompdf && php gen.php"

$ docker run --rm -v "$PWD:/w" -w /w node:22-slim \
    bash -c "npm i -s puppeteer && node gen.js"
```

> [!important]+ Lo que te da el laboratorio y no te da el objetivo
> El mensaje de error completo, el PDF intermedio, y <mark style="background: #FFB86CA6;">la respuesta a "¿este `payload` es siquiera válido?"</mark> sin gastar una petición ni dejar una línea en el log del cliente. Además te deja medir el oráculo temporal de Dompdf o el *billion laughs* de mPDF en un entorno donde tirar el proceso no tiene consecuencias. Es la misma regla de siempre: desarrolla el exploit contra una réplica, lánzalo ya hecho.

# 5 · Interactsh / Burp Collaborator — la confirmación OOB

La SSRF ciega de `<img>`/`<link>` solo se confirma fuera de banda:

```shell-session
$ interactsh-client -v
[INF] Listing 1 payload for OOB Testing
[INF] c8rj...oast.fun
```

Lo que hay que mirar en el registro, más allá del "llegó / no llegó":

- **El `User-Agent`** → identifica el motor cuando los metadatos están limpios ([[01 - Detección y fingerprinting de generadores de PDF|nota 01]]).
- **La IP de origen** → si difiere de la del servidor web, hay un *worker* o un microservicio de PDF aparte. <mark style="background: #FFB8EBA6;">Eso es información de arquitectura que vale para todo el engagement</mark>.
- **El retardo** → cuánto tarda el *worker* en procesar la cola.
- **La consulta DNS sin la petición HTTP** → hay egress filtering: DNS sale, HTTP no.

# 6 · Burp / Caido y CyberChef

**Repeater** para iterar el `payload` en el campo que alimenta el PDF; **Intruder** para barrer la lista de etiquetas alternativas de la [[02 - Explotación de la generación de PDF|nota 02]] de una vez. **[CyberChef](https://gchq.github.io/CyberChef/)** para decodificar el base64 que produce el LFI vía `btoa()`.

# Lo que no existe

| Lo que buscarías | Realidad |
| - | - |
| Un "sqlmap de PDF injection" | No existe |
| Plantilla de nuclei para PDF injection | <mark style="background: #FF5582A6;">No hay ninguna</mark>: el *check* requiere generar y descargar un PDF |
| Escáner de generadores vulnerables | No existe; el *check* de Burp Pro se limita a inyección HTML genérica |
| Fuzzer de sintaxis PDF | No, se hace a mano con `qpdf` |

> [!important]+ El orden que rinde
> <mark style="background: #8000E1A6;">`exiftool` → Collaborator → `pdfdetach` → réplica local → `payload` específico del motor</mark>. Los tres primeros pasos cuestan menos de un minuto entre todos y responden a las tres preguntas que importan: qué motor es, si hay salida de red, y si el fichero trae algo que no se ve. El trabajo real lo hace el conocimiento de la [[02 - Explotación de la generación de PDF|nota de explotación]], no la herramienta.

> [!info]+ Fuentes
> [exiftool.org — PDF Tags](https://exiftool.org/TagNames/PDF.html) · [manual de QPDF](https://qpdf.readthedocs.io/) · `pdfdetach` forma parte de [Poppler utils](https://poppler.freedesktop.org/) · [Interactsh](https://github.com/projectdiscovery/interactsh) · [HackTricks — Server Side XSS (Dynamic PDF)](https://book.hacktricks.wiki/en/pentesting-web/xss-cross-site-scripting/server-side-xss-dynamic-pdf.html).
