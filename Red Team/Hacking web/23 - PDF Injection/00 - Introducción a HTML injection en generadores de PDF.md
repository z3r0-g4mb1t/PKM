---
tags:
  - Web/Red-Team
  - PDF-Injection
  - Tipo/Introduccion
Descripción: "Las dos clases del sub-tema —atacar al servidor que genera el PDF y atacar a quien lo abre— y qué motor usa realmente cada stack en 2026"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Detección y fingerprinting de generadores de PDF]]"
Area: "[[PDF Injection.base|PDF Injection]]"
---

<mark style="background: #ADCCFFA6;">Muchas aplicaciones generan PDFs —facturas, informes, tickets, certificados— a partir de datos del usuario</mark>. Para controlar el diseño, las librerías aceptan **HTML como entrada** y lo renderizan. Si parte de ese HTML viene del usuario sin sanitizar, hay **HTML injection en el generador de PDF**. Y como el renderizado ocurre en el **servidor**, el impacto va mucho más allá de un [[00 - Introducción a XSS|XSS]] de cliente.

# Dos clases, dos víctimas

El sub-tema junta dos ataques que comparten el nombre y poco más. Confundirlos lleva a probar `payloads` que no pueden funcionar.

| | **A · HTML injection en el generador** | **B · Inyección en el formato PDF** |
| - | - | - |
| Dónde se inyecta | En el **HTML** que el motor renderiza | En la **sintaxis del PDF** ya generado |
| Quién lo procesa | El servidor, al generar | <mark style="background: #FFB86CA6;">El lector, al abrir el fichero</mark> |
| Víctima | El servidor y la red interna | Quien abre el PDF |
| Impacto típico | SSRF, LFI, RCE | Robo del contenido, SSRF desde el cliente, phishing |
| Librerías afectadas | wkhtmltopdf, Dompdf, WeasyPrint, Puppeteer… | PDF-Lib, jsPDF (las que construyen PDF sin HTML) |

Las notas `01`-`02` cubren la clase **A**; la clase **B** —descubierta y nombrada por Gareth Heyes en PortSwigger— está en [[03 - Inyección en el formato PDF]], y es la que casi nadie prueba. Las notas `04`-`07` (arsenal, prevención, telemetría y playbook) cubren las dos.

<mark style="background: #FF5582A6;">Una librería que *no* acepta HTML no es segura: solo es inmune a la clase A</mark>. PDF-Lib y jsPDF construyen el PDF por API, sin HTML — y son precisamente las vulnerables a la clase B.

# Por qué la clase A es grave: el motor es un navegador

<mark style="background: #FFB86CA6;">El motor de PDF suele ser un navegador *headless*</mark> que, al procesar el HTML inyectado, descarga recursos externos y ejecuta JavaScript en el servidor. Eso abre [[01 - Introducción a SSRF|SSRF]] (`<img>`/`<iframe>` a URLs internas), LFI (`file:///etc/passwd`) y lectura de ficheros vía JS. La documentación de wkhtmltopdf lo advierte sin rodeos:

> [!warning]+ Aviso oficial de wkhtmltopdf
> *"Do not use wkhtmltopdf with any untrusted HTML – be sure to sanitize any user-supplied HTML/JS, otherwise it can lead to <mark style="background: #FF5582A6;">complete takeover of the server</mark> it is running on!"*

# El panorama real de motores en 2026

El material clásico habla de wkhtmltopdf y DomPDF. Ni uno ni otro es lo que te vas a encontrar con más frecuencia:

| Motor | Stack | Volumen de uso | Nota |
| - | - | - | - |
| **Puppeteer / Playwright** | Node, Chromium headless | <mark style="background: #FFB8EBA6;">el estándar de facto</mark> | Chromium parcheado, sandbox configurable |
| **ReportLab** | Python | ~50 M descargas/mes | <mark style="background: #FF5582A6;">No usa HTML: su propio lenguaje de marcado</mark> |
| **WeasyPrint** | Python, HTML+CSS | ~27 M/mes | Renderizador propio, no navegador |
| **Dompdf** | PHP | ~5,8 M/mes | El del CVE de RCE por `@font-face` |
| **TCPDF** | PHP | ~2,7 M/mes | Sin mantenimiento activo |
| **mPDF** | PHP | ~2 M/mes | Parser XML propio |
| **Browsershot** | PHP → Puppeteer | ~1,5 M/mes | Wrapper: hereda la superficie de Chromium |
| **Gotenberg** | Docker/API, Chromium | creciente | PDF como microservicio |
| `wkhtmltopdf` | binario, WebKit+Qt | <mark style="background: #FF5582A6;">**archivado**</mark> | Toda la organización en GitHub archivada en jul-2024 |

> [!warning]+ Dos consecuencias que cambian cómo se ataca
> **1 · `wkhtmltopdf` está muerto.** El repositorio y toda la organización fueron archivados en julio de 2024: ni siquiera recibe parches de seguridad. Sigue desplegado en muchísimos sitios —y por eso sigue mereciendo la pena probarlo—, pero un stack nuevo no lo usa. En el fingerprinting, un PDF de Puppeteer/Playwright **no** lleva `Creator: wkhtmltopdf` / `Producer: Qt`, sino <mark style="background: #FFB86CA6;">`Creator: Chromium` / `Producer: Skia/PDF mNNN`</mark>.
>
> **2 · No todos los motores son navegadores.** ReportLab, WeasyPrint, mPDF y TCPDF tienen **renderizadores propios**. <mark style="background: #8000E1A6;">Ahí `<script>` no ejecuta nada y `document.write` no existe</mark>: el `payload` que funciona contra Chromium falla, y no por un filtro. Cada uno tiene su propia superficie —un lenguaje de marcado propietario, un parser XML casero, un cargador de recursos a medida— y es ahí donde están sus bugs. El catálogo por motor está en [[02 - Explotación de la generación de PDF|la nota 02]].

# El escenario típico: la factura

El caso de libro es una tienda que entrega una factura en PDF tras cada pedido, generada desde una plantilla HTML + datos del cliente (nombre, dirección, concepto). <mark style="background: #8000E1A6;">Esos campos acaban dentro del HTML que renderiza el generador</mark>.

Dónde buscar la superficie, por rendimiento:

1. **Facturas y recibos** — nombre, dirección de envío, concepto de línea, notas del pedido.
2. **Informes y exportaciones** — el título o el filtro que el usuario eligió suele ir embebido en la cabecera.
3. **Certificados y diplomas** — el nombre del titular, a veces sin ninguna validación.
4. **Firmas y perfiles** — una biografía que aparece en un PDF de perfil.
5. <mark style="background: #FFB86CA6;">**Campos que no ves**</mark> — `User-Agent` o cabeceras registradas en un informe de auditoría exportable.

> [!important]+ No es un XSS de cliente
> La diferencia clave: aquí el HTML/JS lo ejecuta el **servidor** al generar el PDF, no el navegador de una víctima. El resultado no es robo de sesión sino <mark style="background: #FFB86CA6;">SSRF, lectura de ficheros del servidor y, según la librería, RCE</mark>. Es un ataque server-side, primo de la [[00 - Introducción a los ataques server-side|familia SSRF/SSTI]] — y por eso su severidad en un informe se argumenta como la de una SSRF, no como la de un XSS.

> [!success]+ Por qué este bug sobrevive tanto
> El generador de PDF casi nunca está en el modelo de amenazas. Es "la parte de maquetación", mantenida por quien hizo la plantilla, con una dependencia que no se actualiza desde el despliegue inicial porque *"solo genera facturas"*. <mark style="background: #FF5582A6;">En auditorías reales es de los componentes más desactualizados de todo el stack</mark>, y a la vez uno de los que corre con más privilegios de red.

Antes de explotar hay que confirmar la inyección e identificar qué librería y versión genera el PDF: [[01 - Detección y fingerprinting de generadores de PDF]].

> [!info]+ Fuentes
> Aviso de seguridad y estado del proyecto: [wkhtmltopdf.org](https://wkhtmltopdf.org/) y [organización archivada en GitHub](https://github.com/wkhtmltopdf) · clase B: [*"Portable Data exFiltration: XSS for PDFs"* — Gareth Heyes, PortSwigger Research](https://portswigger.net/research/portable-data-exfiltration) · volúmenes de descarga y superficie por motor: [*"PDF generators: 0-days on your invoices"* — Hakai Security, jun-2026](https://yokai.hakaisecurity.io/).
