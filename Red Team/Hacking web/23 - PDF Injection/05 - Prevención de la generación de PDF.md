---
tags:
  - Web/Red-Team
  - PDF-Injection
  - Tipo/Defensa
Descripción: "Aislar el renderizador como si ya estuviera comprometido, los interruptores concretos de cada motor y por qué una allowlist de etiquetas no basta"
Fecha de actualización: 2026-12-27
Nota previa: "[[04 - Arsenal de herramientas para PDF Injection]]"
Nota siguiente: "[[06 - Detección y telemetría de PDF Injection]]"
Area: "[[PDF Injection.base|PDF Injection]]"
---

Las vulnerabilidades del sub-tema nacen de tres causas: **configuración insegura** de la librería, **falta de sanitización** de la entrada y **ausencia de aislamiento** del proceso que renderiza. La tercera es la que de verdad decide el impacto, y es la que casi nunca se aplica.

# El principio que ordena todo lo demás

> [!important]+ Trata al renderizador como si ya estuviera comprometido
> El generador de PDF es un **parser de contenido hostil**: un intérprete de HTML, CSS, SVG, fuentes e imágenes, escrito en C o en PHP, procesando datos que vienen de fuera. <mark style="background: #FF5582A6;">Asumir que no tiene bugs es la apuesta que han perdido Dompdf, ReportLab, WeasyPrint, mPDF, TCPDF y Browsershot, todos en los últimos tres años</mark>.
>
> La consecuencia de diseño: el renderizado no pertenece al servidor de aplicación. Va en un **proceso aislado** —contenedor propio, sin red saliente, sin montajes sensibles, usuario sin privilegios, sistema de ficheros de solo lectura— de modo que un RCE en la librería no sea un RCE en la aplicación. <mark style="background: #8000E1A6;">Esta sola medida reduce cualquier vector del sub-tema a un incidente contenido</mark>, y es la única que sigue valiendo frente al próximo CVE que nadie ha publicado todavía.

```yaml
# El perfil mínimo del contenedor de renderizado
services:
  pdf-renderer:
    image: my/pdf-renderer
    network_mode: none          # sin red → la SSRF muere aquí
    read_only: true             # FS de solo lectura
    user: "10001:10001"         # sin privilegios
    cap_drop: [ALL]
    security_opt: [ "no-new-privileges:true" ]
    tmpfs: [ /tmp ]
    mem_limit: 512m             # mata el billion laughs de mPDF
    pids_limit: 64
```

<mark style="background: #FFB86CA6;">`network_mode: none` elimina la clase SSRF entera</mark>, que es el impacto más común. Si la plantilla necesita recursos externos, la aplicación los descarga **antes**, los guarda en local y reescribe el HTML para apuntar a la copia — así el renderizador sigue sin red.

> [!warning]+ Quitar la red no quita la ejecución
> Es tentador leer `network_mode: none` como "ya está", y no lo es: <mark style="background: #FF5582A6;">un `data:` URI no viaja por la red</mark>. El `CVE-2026-106443` de WeasyPrint llega al intérprete de Ghostscript desde un `data:` incrustado en el propio HTML, así que la mitigación de red no lo toca ([[02 - Explotación de la generación de PDF|nota 02]]). Dos medidas que sí:
>
> 1. **Desinstalar Ghostscript de la imagen del renderizador** si el flujo no lo necesita. El aviso dice literalmente que los hosts sin Ghostscript no alcanzan la ruta EPS. Es una línea en el `Dockerfile` y cierra un RCE de 8,8.
> 2. **Allowlist de formato de imagen antes de pasarla al decodificador**, comprobando la firma de bytes y no la extensión ni el `Content-Type`. PNG, JPEG y WebP cubren el 100 % de los casos de una factura.
>
> Generalizando: `cap_drop`, `read_only` y `network_mode: none` acotan **lo que el código puede hacer**; no impiden que se ejecute. Para eso hace falta no entregarle al parser bytes de un formato que no esperas.

# Los interruptores, motor por motor

| Motor | Opción | Riesgo si está mal | Valor seguro |
| - | - | - | - |
| **Dompdf** | `enable_remote` | SSRF y el RCE de `@font-face` | `false` |
| **Dompdf** | `isPhpEnabled` | <mark style="background: #FF5582A6;">RCE directa</mark> | `false` |
| **Dompdf** | `chroot` | Acceso al FS fuera del directorio | ruta mínima |
| **WeasyPrint** | `url_fetcher` | SSRF y LFI | fetcher propio con allowlist |
| **WeasyPrint** | versión | 4 CVEs de bypass del fetcher | <mark style="background: #FFB86CA6;">≥ 70.0</mark> |
| **ReportLab** | versión | RCE por `pickle` en `<onDraw>` | <mark style="background: #FFB86CA6;">≥ 4.4.8</mark> |
| **Puppeteer/Playwright** | `--disable-web-security` | Salta el origen | nunca activarlo |
| **Puppeteer/Playwright** | `--allow-file-access-from-files` | LFI | nunca activarlo |
| **Puppeteer/Playwright** | `--no-sandbox` | <mark style="background: #FF5582A6;">Escape del sandbox → RCE en el host</mark> | nunca; usa `--cap-add=SYS_ADMIN` o `seccomp` |
| **mPDF** | límite de memoria del proceso | *Billion laughs* SVG | `memory_limit` acotado |
| **Browsershot** | `setOption('args')` | Hereda todo lo de Chromium | sin flags inseguros |
| Todos | ejecución de JavaScript | SSRF/LFI por XHR | desactivada |

> [!danger]+ `--no-sandbox` es el error más extendido del ecosistema
> Es la primera "solución" que aparece al buscar por qué Puppeteer no arranca en Docker, y está en miles de `Dockerfile` de producción. <mark style="background: #FF5582A6;">Desactiva la última barrera entre un bug del renderizador de Chromium y la ejecución de código en el host</mark>. La solución correcta no es quitar el sandbox: es darle al contenedor lo que necesita para usarlo (`--cap-add=SYS_ADMIN` o un perfil `seccomp` adecuado). Buscar `--no-sandbox` en el repositorio del cliente es, por eso, uno de los *greps* más rentables de una auditoría de código.

# Sanitizar la entrada

La raíz del bug es que HTML del usuario llega al motor. Dos enfoques, y una advertencia sobre el segundo:

- **HTML-entity encoding** — lo correcto cuando el usuario no necesita formato. `htmlspecialchars($v, ENT_QUOTES, 'UTF-8')` en PHP, `|e` en Jinja2, `escape-html` en Node: `<` pasa a `&lt;`, <mark style="background: #8000E1A6;">y ninguna etiqueta se puede inyectar</mark>. Es la defensa que cierra la clase A de raíz.
- **Allowlist de etiquetas** — si de verdad hace falta negrita o imágenes, un sanitizador robusto server-side (DOMPurify en Node, `HTMLPurifier` en PHP, `nh3`/`bleach` en Python), nunca un `str_replace` ni una regex.

> [!warning]+ La allowlist de etiquetas tiene un agujero: CSS y atributos
> Permitir `<b>`, `<i>` y `<img>` parece inocuo. Pero <mark style="background: #FF5582A6;">`<img src>` **es** el vector de SSRF</mark>, y un atributo `style` permitido reintroduce la superficie entera: `background-image:url()` en CSS hace una petición saliente igual que un `<img>`, y en Dompdf un `@font-face` es el camino al RCE. Si se usa allowlist, tiene que ser **de etiquetas y de atributos**, con `style` fuera y `src` restringido a rutas locales. El `CVE-2026-49452` de WeasyPrint es exactamente este fallo: un atributo `background` sin escapar que terminaba dentro de un `url()`.

# El resto de la defensa en profundidad

| Medida | Qué cierra |
| - | - |
| Límite de memoria y de tiempo del proceso | *Billion laughs*, el oráculo de 5.250 `@font-face`, DoS en general |
| **Suprimir warnings y errores** en la salida del PDF | La fuga de rutas de TCPDF y la enumeración de directorios de mPDF |
| Normalizar la IP **tras** resolver DNS, y revalidar en cada redirección | SSRF por `[2002:a9fe:a9fe::]`, NAT64 y redirectores |
| <mark style="background: #FFB86CA6;">Limpiar los metadatos del PDF antes de entregarlo</mark> | El fingerprint del motor — `exiftool -all:all= out.pdf` |
| Mantener la dependencia al día | Es el componente más desactualizado del stack típico |
| Rechazar adjuntos y anotaciones en la salida | Los vectores `attachment` y los de la [[03 - Inyección en el formato PDF\|clase B]] |

> [!success]+ Limpiar los metadatos es barato y estorba de verdad
> No arregla ningún bug, pero quita al atacante el paso más rentable del reconocimiento ([[01 - Detección y fingerprinting de generadores de PDF|nota 01]]): sin `Creator`/`Producer`, tiene que deducir el motor por su comportamiento, y eso son horas en vez de segundos. <mark style="background: #8000E1A6;">Misma lógica que apagar los mensajes de error del parser en [[08 - Prevención de XPath Injection|XPath]]</mark>: no cierra la puerta, pero apaga la luz.

Todo lo anterior protege al **servidor** que genera el PDF. La prevención de la **clase B** —la que afecta a quien lo abre— es un problema distinto y se resuelve con el filtro de salida de [[03 - Inyección en el formato PDF|la nota 03]]: rechazar el documento si contiene `/JS`, `/AA`, `/SubmitForm` o `/Launch` antes de entregarlo.

> [!info]+ Fuentes
> [Dompdf — Settings](https://github.com/dompdf/dompdf/wiki) · [WeasyPrint — `url_fetcher`](https://doc.courtbouillon.org/weasyprint/stable/api_reference.html) · [Puppeteer — Troubleshooting (sandbox en Docker)](https://pptr.dev/troubleshooting) · [OWASP — Server Side Request Forgery Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) · versiones corregidas verificadas contra [NVD](https://nvd.nist.gov/) el 2026-12-27.
