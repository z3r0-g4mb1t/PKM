---
tags:
  - Web/Red-Team
  - PDF-Injection
  - Pentesting/Enumeracion
Descripción: "Las dos preguntas previas a explotar: si la app refleja HTML en el PDF y qué librería y versión lo genera, que es lo que decide todo el techo"
Fecha de actualización: 2026-12-27
Nota previa: "[[00 - Introducción a HTML injection en generadores de PDF]]"
Nota siguiente: "[[02 - Explotación de la generación de PDF]]"
Area: "[[PDF Injection.base|PDF Injection]]"
---

Antes de explotar hay dos preguntas: ¿la aplicación **refleja HTML** en el PDF? y ¿qué **librería y versión** lo genera? La segunda decide toda la explotación posterior, porque <mark style="background: #FF5582A6;">la mitad de los motores ni siquiera ejecutan JavaScript</mark> y cada uno tiene su propia familia de bugs.

# Confirmar la inyección, en tres escalones

Inyectar en cualquier campo que acabe en el PDF (nombre, dirección, concepto, notas). Tres sondeos, de menos a más concluyente:

```html
<b>negrita</b>                   1 · ¿se interpreta el HTML?
<img src="https://ID.oast.fun/x"> 2 · ¿el motor hace peticiones salientes?
<script>document.write('x')</script>   3 · ¿ejecuta JavaScript?
```

| Resultado | Qué sabes |
| - | - |
| Sale `<b>negrita</b>` literal | <mark style="background: #FF5582A6;">No hay inyección</mark>, o se escapa a entidades |
| Sale en **negrita** | HTML injection confirmada |
| Llega la petición al Collaborator | <mark style="background: #FFB86CA6;">SSRF confirmada</mark> — ya es reportable aunque no haya más |
| Aparece la `x` del `document.write` | El motor **es un navegador** → techo máximo |
| Negrita sí, `<script>` no | Renderizador propio (WeasyPrint, mPDF, TCPDF, Dompdf) |

<mark style="background: #8000E1A6;">El paso 2 es el que no hay que saltarse</mark>: una SSRF ciega confirmada vale un informe por sí sola, llega antes que cualquier otra cosa y no depende de que el motor ejecute JS.

> [!warning]+ El PDF puede tardar, o generarse en diferido
> Muchas aplicaciones generan el PDF en un *worker* asíncrono y lo entregan minutos después, o lo envían por correo. Si no ves el resultado al instante, el fallo no es el `payload`: es que estás mirando el sitio equivocado. <mark style="background: #FFB8EBA6;">La petición al Collaborator llega aunque nunca llegues a ver el PDF</mark> — y a veces llega **horas** después, desde una IP distinta a la del servidor web, lo que de paso te revela la arquitectura.

# Fingerprinting por metadatos

<mark style="background: #ADCCFFA6;">Casi todas las librerías dejan su firma en los metadatos del PDF</mark>. Basta con conseguir un PDF generado por la app y leerlos:

```shell-session
$ exiftool invoice.pdf | grep -E 'Creator|Producer'
Creator   : wkhtmltopdf 0.12.6.1
Producer  : Qt 4.8.7
```

La tabla de firmas, que es lo que convierte dos segundos de `exiftool` en un plan de ataque:

| `Creator` / `Producer` | Motor | ¿Navegador? |
| - | - | - |
| `wkhtmltopdf 0.12.x` / `Qt 4.8.7` | wkhtmltopdf | ✅ WebKit |
| `Chromium` / `Skia/PDF mNNN` | <mark style="background: #FFB86CA6;">Puppeteer · Playwright · Browsershot · Gotenberg</mark> | ✅ Chromium |
| `dompdf X.Y.Z + CPDF` | Dompdf | ❌ |
| `WeasyPrint X.Y` | WeasyPrint | ❌ |
| `ReportLab PDF Library` | ReportLab | ❌ |
| `mPDF X.Y` | mPDF | ❌ |
| `TCPDF X.Y.Z (tcpdf.org)` | TCPDF | ❌ |
| `Nitro` · `Acrobat` · `Word` | <mark style="background: #FF5582A6;">no es un generador web</mark> | — |

El número de versión de Skia (`mNNN`) da la **versión mayor de Chromium**, que acota la antigüedad del contenedor. Y si varios motores comparten la firma `Chromium`, el discriminante está en la petición saliente: Gotenberg sale de un contenedor con su propia IP y a menudo con un `User-Agent` sin modificar.

```shell-session
$ pdfinfo invoice.pdf          # misma información, sin dependencias de Perl
$ exiftool -a -G1 invoice.pdf  # todos los grupos: a veces hay XMP con más detalle
```

## Cuando los metadatos están limpios

Un `Producer` vacío o genérico no cierra la puerta — quedan tres vías:

- **El `User-Agent` de la SSRF.** Si el paso 2 llegó al Collaborator, mira qué `User-Agent` envió: `Mozilla/5.0 ... HeadlessChrome/120.0...` identifica Puppeteer, `python-requests` identifica un fetcher propio de WeasyPrint o ReportLab, y la ausencia de `User-Agent` apunta a un cliente HTTP minimalista.
- **La estructura del fichero.** `qpdf --qdf --object-streams=disable in.pdf out.pdf` descomprime el PDF a texto legible: el orden de los objetos, los nombres de fuente y el uso de *object streams* son distintos en cada generador.
- **El comportamiento ante CSS.** WeasyPrint soporta `@page` y paginación CSS avanzada; Dompdf la ignora casi por completo. <mark style="background: #FFB8EBA6;">Un `@page { size: A3 landscape }` inyectado que *funcione* descarta a Dompdf</mark>.

```shell-session
$ qpdf --qdf --object-streams=disable invoice.pdf - | head -60
$ strings invoice.pdf | grep -iE 'font|skia|cairo|pango'
```

# Por qué la librería lo cambia todo

| Motor | Vector característico | Referencia |
| - | - | - |
| Chromium headless | SSRF completa, LFI vía `file://`, lectura por `fetch()` | [[02 - Explotación de la generación de PDF\|nota 02]] |
| wkhtmltopdf | Igual, sobre un WebKit congelado en 2013 | ídem |
| Dompdf | <mark style="background: #FF5582A6;">RCE vía caché de fuentes `@font-face`</mark> (`CVE-2022-28368`) | ídem |
| ReportLab | <mark style="background: #FF5582A6;">RCE vía deserialización `pickle`</mark> en `<onDraw>` | ídem |
| WeasyPrint | LFI por `<link rel="attachment">`; 4 CVEs de bypass de `url_fetcher` | ídem |
| Browsershot | LFI por rutas UNC (`\\localhost\...`) | ídem |
| mPDF | Billion laughs en el parser SVG; enumeración de directorios | ídem |
| TCPDF | Fuga de rutas absolutas vía `getimagesize()` | ídem |
| PDF-Lib · jsPDF | <mark style="background: #FFB86CA6;">Clase B</mark>: inyección en el formato | [[03 - Inyección en el formato PDF\|nota 03]] |

> [!important]+ El reconocimiento más rentable del vault
> <mark style="background: #8000E1A6;">Conseguir un PDF de muestra y pasarle `exiftool` cuesta cinco segundos y decide el resto del ataque</mark>: si el motor es Chromium vas a por SSRF/LFI; si es ReportLab vas a por el `pickle`; si es Dompdf miras la versión contra el CVE de `@font-face`. Sin esa huella estás probando `payloads` de navegador contra un renderizador que no tiene JavaScript, y concluyendo que "hay un WAF".

> [!warning]+ Fingerprint de versión ≠ vulnerabilidad
> El `Producer` dice qué versión de la **librería** generó el PDF, no qué parches tiene el sistema. Una distribución puede haber *backporteado* el arreglo sin cambiar el número. <mark style="background: #FF5582A6;">Confirma siempre el vector, no lo deduzcas de la versión</mark>: reportar un CVE por número de versión sin PoC es la vía rápida a que te cierren el ticket como *informative*.

Confirmada la inyección e identificado el motor: [[02 - Explotación de la generación de PDF]].

> [!info]+ Fuentes
> Campos de metadatos y comportamiento de `exiftool`: [exiftool.org — PDF Tags](https://exiftool.org/TagNames/PDF.html) · `qpdf --qdf`: [manual de QPDF](https://qpdf.readthedocs.io/) · superficie y CVEs por motor: [Hakai Security — PDF generators (jun-2026)](https://yokai.hakaisecurity.io/) y [NVD](https://nvd.nist.gov/).
