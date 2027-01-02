---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "Markdown, LaTeX y diagramas son DSLs que la app invita a ejecutar: cómo se saltan sus validadores de URL y por qué casi todos validan antes de normalizar"
Fecha de actualización: 2026-12-29
Nota previa: "[[16 - Sanitizadores de HTML y la Sanitizer API]]"
Nota siguiente: "[[18 - Playbook de XSS avanzado]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---

Un campo de comentarios que acepta Markdown, un README que renderiza diagramas, un chat que pinta fórmulas en LaTeX. En los tres casos la aplicación acepta un **lenguaje** del usuario y lo convierte en HTML. <mark style="background: #ADCCFFA6;">Ese convertidor es un segundo parser, con su propio validador, que el equipo de seguridad casi nunca audita</mark> porque "no es la app, es una librería".

La nota anterior cubre los sanitizadores que limpian HTML *ya construido*. Esta cubre la capa de antes: el renderer que **construye** ese HTML, y que suele meter el `javascript:` que el sanitizador ya no va a ver.

# El fallo estructural: validar antes de normalizar

Todos los bypasses de esta nota son la misma clase de bug, y conviene verlo como invariante antes que como lista de payloads:

> El renderer **valida la cadena cruda** que escribió el usuario, y **después** la normaliza para emitirla. La víctima ejecuta el resultado de la normalización, no la cadena validada.

<mark style="background: #8000E1A6;">Dicho de otra forma: el validador y el navegador miran dos cadenas distintas</mark>. Mientras exista cualquier transformación entre el `if` que decide y el byte que se escribe, hay bypass. No es un problema de qué caracteres se filtran, es un problema de **orden de operaciones**, y por eso añadir patrones a la blocklist nunca lo arregla.

```mermaid
flowchart LR
    U["Entrada del usuario<br/>javascript&amp;colon;alert"] --> V{"Validador<br/>¿empieza por javascript:?"}
    V -->|"No — pasa"| N["Normalizador<br/>resuelve entidades"]
    N --> O["HTML emitido<br/>javascript:alert"]
    O --> B["Navegador: ejecuta"]
    V -.->|"lo que debería validarse"| O
```

La corrección correcta es siempre la misma y es de una línea: **normalizar primero, validar después, y permitir por lista blanca de esquemas** (`http`, `https`, `mailto`), no prohibir por lista negra.

# Markdown: Goldmark y Hugo

`goldmark` es el parser Markdown de referencia en Go y el renderer por defecto de **Hugo**. Su función `IsDangerousURL` bloquea `javascript:`, `vbscript:`, `file:` y `data:` con un `hasPrefix` insensible a mayúsculas sobre el destino del enlace.

El problema es lo que pasa después: el renderer emite el `href` pasándolo por `util.URLEscape(...)`, que internamente resuelve **referencias de carácter HTML** (`ResolveEntityNames`). Así que:

```markdown
[Pulsa aquí](javascript&colon;alert(document.domain))
```

<mark style="background: #FFB86CA6;">La cadena cruda no empieza por `javascript:` —empieza por `javascript&colon;`— así que el validador la aprueba; el normalizador posterior convierte `&colon;` en `:` y emite un `href` ejecutable</mark>.

> [!warning]+ Errata del write-up original: la versión de corrección
> El artículo de Snyk Labs da **1.17.6** como versión parcheada. El registro de NVD para `CVE-2026-5160` dice `versionEndExcluding: 1.7.17`, es decir, <mark style="background: #FF5582A6;">la versión corregida es **1.7.17**, no 1.17.6</mark> — dígitos transpuestos. Verificado el 2026-12-29 contra [NVD](https://nvd.nist.gov/vuln/detail/CVE-2026-5160) (CWE-79, CVSS 6.1 por el CNA / 5.1 por NVD). La corrección mueve `IsDangerousURL` para que opere sobre la URL ya normalizada.

Hugo arrastra el mismo orden en su propio hook (`renderLinkDefault`), así que **cualquier sitio Hugo que renderice Markdown de terceros** —comentarios, contenido importado, PRs a un repo de documentación— hereda el vector. Esto es relevante para [[01 - Dependency confusion y resolución de paquetes|supply chain]]: el payload entra como contenido, no como código.

# Matemáticas: KaTeX y MathJax

Los renderers de LaTeX exponen `\href{URL}{texto}`, que es un sink de URL de pleno derecho.

**KaTeX** no valida el esquema por su cuenta: delega en una función `trust` que tú escribes, y le pasa un contexto con el comando y el protocolo ya extraído:

```javascript
// context = { command: "\\href", url: "javascript:alert(1)", protocol: "javascript" }
trust: (context) => context.command === '\\href'   // ❌ ignora context.protocol
```

<mark style="background: #FF5582A6;">La configuración vulnerable no es un bug de KaTeX: es el integrador comprobando el comando y olvidando el protocolo</mark>, que es el dato que KaTeX se molestó en calcularle. Discourse lo tuvo exactamente así en `discourse-math` (`["\\htmlId", "\\href"].includes(context.command)`), lo que permitía a cualquier usuario autenticado publicar el payload en un tema o respuesta:

```latex
$$\href{javascript:alert(document.domain)}{Pulsa aquí}$$
```

**MathJax** sí trae un filtro propio, la extensión `ui/safe`, y falla por otra vía: extrae el esquema con la expresión regular `/^\s*([a-z]+):/i`. Un salto de línea **dentro** de la palabra `javascript` hace que la regex no case; el `protocol` queda vacío, la rama `!protocol` da la URL por buena, y el parser de URL del navegador —que descarta tabuladores y saltos de línea dentro del esquema— la lee igual. Es el mismo mecanismo de [[04 - Contextos de inyección y el parser HTML#Las tres capas de decodificación|la capa de URL]].

> [!danger]+ MathJax v3 sigue vulnerable y no va a recibir backport
> La corrección llegó en **v4.0** y no se portó a la rama 3.x: `3.2.2`, la última v3, <mark style="background: #FF5582A6;">sigue siendo explotable con `ui/safe` activado</mark>. Las estadísticas de jsDelivr que cita el artículo muestran que v2 y v3 siguen siendo las ramas más servidas desde CDN. En un engagement, la versión de MathJax es una comprobación de recon barata: mírala en el `<script src>` antes de descartar el vector.

# Diagramas del lado cliente: Mermaid y PlantUML

Mermaid convierte texto en SVG **en el navegador**, y su directiva `click` permite asociar una acción a un nodo. La superficie depende de `securityLevel`.

| Valor | Comportamiento en v13 | ¿Peligroso? |
| - | - | - |
| `strict` | **Por defecto.** Enlaces con `http`, `https`, `mailto` o relativos; imágenes `http`/`https` y `data:image/*` ráster | No |
| `loose` | Activa los *click callbacks* y los widgets interactivos; URLs igual que `strict`. <mark style="background: #FFB8EBA6;">Se aplica **sin warning**</mark> | **Sí** |
| `stricter` | Solo enlaces relativos; las URLs absolutas se descartan **con warning** | No |
| `antiscript` | **Ya no existe**: se resuelve a `strict` emitiendo un warning `SECURITY_LEVEL` | — |
| `sandbox` | **Ya no existe**: se resuelve a `strict` emitiendo un warning `SECURITY_LEVEL` | — |

> [!important]+ La recomendación clásica "usa `sandbox`" está obsoleta
> Prácticamente todo el material sobre endurecer Mermaid —el write-up de Snyk Labs incluido— recomienda `securityLevel: 'sandbox'` para renderizar dentro de un iframe aislado. <mark style="background: #8000E1A6;">En Mermaid 13 ese valor ya no hace nada</mark>: el esquema de configuración lo marca *"No longer supported; treated as `strict`, with a warning"*, igual que `antiscript`. La respuesta correcta hoy es dejar el `strict` por defecto, o subir a `stricter` si el contenido no necesita enlaces externos. Además, `data:image/svg+xml` se rechaza en todos los niveles. Verificado el 2026-12-29 contra [`packages/core/schema/config.schema.yaml`](https://raw.githubusercontent.com/mermaid-js/mermaid/develop/packages/core/schema/config.schema.yaml) en la rama `develop` (mermaid 13.0.0).

El caso real es **Dify** (`CVE-2026-21866`, corregido en 1.11.2): inicializaba Mermaid con `securityLevel: 'loose'` porque `sandbox` le rompía la personalización de temas. Para tapar el agujero añadió un parche de expresión regular:

```javascript
// web/app/components/base/mermaid/utils.ts
code.replace(/(\bclick\s+\w+\s+")javascript:[^"]*(")/g, '$1#$2')
```

Ese filtro tiene **dos** fallos acumulativos, y vale la pena desglosarlos porque son el patrón típico de un parche hecho con prisa:

1. **Cubre una sola sintaxis.** Solo casa `click <id> "javascript:...`. Mermaid también acepta `click <id> call <fn>()` y `click <id> href "<url>"`, así que `click Shape call href "javascript:alert(1)"` pasa limpio.
2. **Se aplica a un solo tipo de diagrama.** El sanitizador vivía en la rama de los `flowchart`. Un `gantt`, un `mindmap`, un `classDiagram` o un `sequenceDiagram` ni siquiera lo atraviesan:

```text
gantt
    section S
    c1 :c1, 2023-01-16, 2023-01-28
    click c1 call href "javascript:alert(document.domain)"
```

<mark style="background: #FFB86CA6;">La escalada interesante es el vehículo de entrega</mark>: en una plataforma de chatbots, basta publicar un bot cuyas instrucciones de orquestación le hagan responder **siempre** con un diagrama que incluya el nodo malicioso. El XSS deja de ser reflejado y pasa a ser almacenado contra todo el que use el bot público — la víctima solo tiene que pulsar un nodo que parece un enlace legítimo.

**PlantUML** cae por la misma puerta que Goldmark. Su filtro para diagramas DOT hace `replaceAll("(?i)\\bjavascript:", "js:")` y elimina etiquetas `<script>`, pero no toca las referencias de carácter, así que una `t` decimal basta:

```text
@startuml
digraph G {
  heading [URL="javascrip&#116;:alert(document.domain)"];
}
@enduml
```

El SVG generado lleva el valor ya decodificado. Corregido en **v1.2026.0** (`CVE-2026-0858`) de la forma más contundente posible: deshabilitando por completo la exportación a SVG de los diagramas DOT.

# Diagramas del lado servidor: el renderer como SSRF

El giro que cambia la severidad: si el diagrama se renderiza **en el servidor**, el sink ya no es el DOM de la víctima sino el sistema de ficheros del renderer.

**Kroki** convierte texto en diagramas server-side y soporta especificaciones **Vega**. Vega tiene un cargador de datos cuyo esquema permitido incluye `file`, así que Kroki ejecuta un `safeMode` que lanza `UnsafeIncludeError` cuando `spec.data` es un **array** con algún elemento que lleve `url`. La comprobación nunca contempló que `data` pudiera ser un **objeto**:

```json
{
  "$schema": "https://vega.github.io/schema/vega/v5.json",
  "data": { "name": "passwd", "url": "file:///etc/passwd",
            "format": { "type": "dsv", "delimiter": ":",
                        "header": ["username","password","uid","gid","comment","home","shell"] } }
}
```

<mark style="background: #FF5582A6;">El `format: dsv` con `delimiter: ":"` es lo que convierte la lectura en exfiltración legible</mark>: cada campo de `/etc/passwd` se convierte en una propiedad de `datum`, y un `mark` de texto con `encode.enter.text.signal` los concatena y los **pinta dentro del SVG**. Con `format: json` el fichero se lee igual (se confirma con `strace -e trace=openat`) pero el parseo falla y no se ve nada: el `dsv` es lo que hace reportable el hallazgo.

El impacto real viene del integrador: **GitLab** renderiza bloques de diagrama contra un servidor Kroki configurado. Un bloque con la etiqueta de lenguaje `vega` en un `README.md` hace que el README renderizado muestre el contenido del fichero. Corregido en Kroki **0.29.1** (`CVE-2025-14896`, CWE-552, CVSS 8.7).

> [!warning]+ Discrepancia entre NVD y el write-up
> La descripción de NVD dice que el fallo ocurre *"when `safeMode` is enabled and the spec variable is an array"*, que es justo lo contrario del mecanismo descrito en la investigación (la comprobación **solo** cubría el array; el bypass es la forma objeto). El texto de NVD además trae una errata ortográfica evidente. <mark style="background: #FFB8EBA6;">Me quedo con el mecanismo del write-up, que es internamente consistente y reproducible</mark>, y dejo anotada la discrepancia por si se audita el parche.

# Recon: encontrar el renderer antes de atacarlo

Lo que hace rentable esta familia es que el fingerprint es barato:

| Señal | Renderer probable |
| - | - |
| Bloque ```` ```mermaid ```` renderizado, o `<svg>` con `id="mermaid-..."` | Mermaid (mira la versión en el bundle y el `securityLevel` del `initialize()`) |
| `<span class="katex">` / `katex.min.js` | KaTeX — busca la función `trust` en el JS del front |
| `MathJax` en `window`, o `mjx-container` | MathJax — la versión decide si `ui/safe` sirve de algo |
| Bloques ```` ```plantuml ````, ```` ```vega ````, ```` ```graphviz ```` | Casi seguro un **Kroki** detrás → sink **server-side** |
| Sitio generado con Hugo (`<meta name="generator">`) que acepta contenido de terceros | goldmark |

<mark style="background: #8000E1A6;">La pregunta que ordena el trabajo es dónde se renderiza</mark>: en cliente, apuntas a `javascript:` y XSS; en servidor, apuntas a `file://` y lectura de ficheros, y el objetivo pasa a ser el host del renderer, no el navegador del usuario. Los sinks server-side se tratan como [[01 - Introducción a SSRF|SSRF]] y se enumeran con la misma metodología.

# Defensa

El orden importa, de más a menos efectivo:

1. **Normalizar y luego validar** con allow-list de esquemas (`http`, `https`, `mailto`). Es el arreglo de raíz; los otros cuatro puntos son contención.
2. **No configurar el renderer en modo permisivo por comodidad estética.** El caso Dify es literalmente eso: `loose` para no perder los temas. Si la interactividad es un requisito, el coste es un pipeline de saneado, no una regex.
3. **DOMPurify sobre el SVG/HTML resultante**, como red de seguridad — ver [[16 - Sanitizadores de HTML y la Sanitizer API]].
4. **CSP sin `unsafe-inline` en `script-src`**: un `javascript:` que se cuele no ejecuta. Ver [[05 - Bypass de CSP]].
5. **Para renderers server-side**, aislamiento de red y de sistema de ficheros del proceso: contenedor sin acceso a `/etc`, sin salida a la red y sin credenciales de instancia. Es la única capa que convierte una lectura arbitraria en un hallazgo sin impacto.

> [!info]+ Fuentes
> - Snyk Labs — [Same href, different syntax: XSS across content parsers](https://labs.snyk.io/resources/xss-content-parsers/) (Catalin Iovita, 9-abr-2026): el modelo de validar-antes-de-normalizar, el bypass de `&colon;` en goldmark y su herencia en Hugo, el `trust` de KaTeX y el caso Discourse, y la regex de esquema de `ui/safe` en MathJax
> - Snyk Labs — [More than flowcharts: exploiting diagram renderers](https://labs.snyk.io/resources/exploiting-diagram-renderers/) (Catalin Iovita, 5-mar-2026): el caso Dify con su regex y la cobertura por tipo de diagrama, el bypass de `spec.data` en Vega/Kroki con la exfiltración vía `dsv`, y el filtro DOT de PlantUML
> - **Verificado contra fuente primaria el 2026-12-29**: [NVD CVE-2026-5160](https://nvd.nist.gov/vuln/detail/CVE-2026-5160) (goldmark, corrige la versión que da el artículo), [CVE-2026-21866](https://nvd.nist.gov/vuln/detail/CVE-2026-21866) (Dify 1.11.2), [CVE-2025-14896](https://nvd.nist.gov/vuln/detail/CVE-2025-14896) (Kroki 0.29.1) y [CVE-2026-0858](https://nvd.nist.gov/vuln/detail/CVE-2026-0858) (PlantUML 1.2026.0)
> - **Tabla de `securityLevel`**: [esquema de configuración de Mermaid](https://raw.githubusercontent.com/mermaid-js/mermaid/develop/packages/core/schema/config.schema.yaml), rama `develop`, mermaid 13.0.0 — es la fuente que acredita que `sandbox` y `antiscript` ya no se honran
