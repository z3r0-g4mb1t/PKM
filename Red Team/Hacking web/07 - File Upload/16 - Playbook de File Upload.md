---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
  - Tipo/Playbook
Descripción: "El procedimiento completo: huella del validador por el mensaje de error, qué capa valida qué, y por qué subir el fichero es solo media vulnerabilidad"
Fecha de actualización: 2026-12-29
Nota previa: "[[15 - Arsenal de herramientas para File Upload]]"
Nota siguiente:
Area: "[[File Upload.base|File Upload]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres ideas gobiernan todo lo demás:

1. <mark style="background: #ADCCFFA6;">**Subir el fichero es media vulnerabilidad.**</mark> La otra media la decide **cómo se sirve**: `Content-Type`, sniffing, `Content-Disposition`, y si está en el mismo origen. Un `.php` subido a un bucket que lo devuelve como `text/plain` no ejecuta nada.
2. **El mensaje de error es el mapa del validador.** Cada capa de validación tiene un mensaje distinto, y ese mensaje dice exactamente qué bypass toca. Probar payloads antes de leer el error es tirar intentos.
3. **El fichero permitido sigue siendo el arma.** Cuando solo admite imágenes, quedan SVG, polyglots, metadatos y —sobre todo— <mark style="background: #FF5582A6;">el procesamiento server-side</mark>, donde el objetivo deja de ser el webroot y pasa a ser el parser.

# El flujo

```mermaid
flowchart TD
    A["1 · Mapear la superficie<br/>incluida la que no está en el menú"] --> B{"¿Subida directa a<br/>almacenamiento?"}
    B -->|"presigned / POST policy / SAS"| S["La validación vive en la política,<br/>no en la app"]
    B -->|"No, pasa por la app"| C["2 · Huella del validador<br/>leer el mensaje de error"]
    C --> D{"¿Qué capa bloquea?"}
    D -->|"extensión"| E1[".phar · .phtml · doble ext · case"]
    D -->|"Content-Type"| E2["cambiar a image/jpeg"]
    D -->|"magic bytes"| E3["prepend GIF89a / FF D8 FF"]
    D -->|"nada: acepta"| F["3 · ¿Dónde aterriza?"]
    E1 --> F
    E2 --> F
    E3 --> F
    F -->|"ruta conocida"| G["4 · ¿Se ejecuta al servirse?"]
    F -->|"no la ves"| H["Blind: oráculo OOB"]
    G -->|"Sí"| R1["RCE"]
    G -->|"No"| I["5 · El fichero como arma<br/>SVG · polyglot · ZIP · OOXML · parser"]
    H --> I
    I --> R["6 · Reporte"]
    R1 --> R
    style C fill:#ffb86c
    style R1 fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## Huella del validador, por el mensaje

| Señal en la respuesta | Validador activo | Bypass |
| - | - | - |
| *"extension not allowed"* | extensión | `.phar`, `.phtml`, doble extensión, mayúsculas |
| *"invalid file type"* + MIME | `Content-Type` | cambiar a `image/jpeg` |
| *"file signature invalid"* | magic bytes | prepend `GIF89a` / `FF D8 FF` |
| Bloqueo de `../` | path traversal en el nombre | `%2e%2e%2f`, `..%252f` |
| Acepta, pero la respuesta **tarda** o cambia | <mark style="background: #FFB86CA6;">procesamiento asíncrono</mark> | [[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell\|segundo orden]] |

## Lo que dice el fichero servido

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| El fichero se descarga en vez de renderizarse | hay `Content-Disposition: attachment` | <mark style="background: #FFB8EBA6;">mata el XSS, no el RCE</mark> |
| Se sirve con `Content-Type: text/plain` o `application/octet-stream` | no se interpretará | queda el procesamiento server-side |
| Se sirve desde **otro origen** (CDN, bucket) | el XSS no hereda la sesión | sigue valiendo para phishing y para `Service Workers` si el origen coincide |
| Un SVG se sirve inline con `image/svg+xml` en el mismo origen | <mark style="background: #FF5582A6;">es XML con `<script>` legítimo</mark>: ejecuta | XSS almacenado de severidad alta |
| El nombre del fichero vuelve reflejado en alguna vista | el nombre es entrada de usuario | XSS, traversal y, a veces, inyección |
| El fichero cambia de tamaño o de metadatos tras subirlo | el servidor lo **reprocesa** | el objetivo es el parser: [[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell\|ImageMagick, Ghostscript]] |
| Una URL firmada con `X-Amz-Signature`, `sig=` o `se=` | subida **directa** al almacenamiento | la validación está en la política, no en la app → [[11 - Subida directa a almacenamiento - presigned, POST policy, SAS y tus\|11]] |
| Aceptó un ZIP y aparecen ficheros fuera del directorio | **ZIP Slip** o symlink | [[08 - Archivos comprimidos y documentos - ZIP Slip, symlinks y XXE en OOXML\|08]] |

## Oráculos para el upload ciego

| Oráculo | Señal | Cuándo usarlo |
| - | - | - |
| **OOB** — el más potente | callback DNS/HTTP a tu Collaborator o `interactsh` | el fichero se **procesa** server-side |
| Timing | diferencia de tiempo (`sleep`) | RCE potencial con respuesta uniforme |
| Efecto lateral | el fichero resulta accesible por HTTP | conoces o adivinas la ruta |
| Error | mensaje que cambia con el payload | el parser falla de forma distinguible |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Sube primero un fichero perfectamente legítimo</mark> —un JPEG real, pequeño— y observa **todo** lo que pasa: qué responde, qué nombre le pone, dónde aparece, con qué `Content-Type` se sirve y si cambia de tamaño. Ese es tu control. Sin él no distingues «mi payload fue rechazado» de «esta subida no funciona para nadie», y no sabes qué parte del comportamiento es el validador y qué parte es normal.

# 1 · La superficie que no está en el menú

Avatares y adjuntos obvios aparte: importación de CSV o de configuración, firma de documentos, carga masiva, campos de imagen en el perfil de **otra** entidad (empresa, equipo, producto), temas y plantillas, plugins, **y los endpoints de API que aceptan `multipart` aunque la UI no los exponga**. La metodología de descubrimiento está en [[12 - Detección y metodología en entornos reales|12]].

# 2 · Qué valida cada capa, y en qué orden

| Capa | Qué comprueba | Por qué cae |
| - | - | - |
| Cliente (`accept`) | nada, de verdad | <mark style="background: #FFB8EBA6;">la propia especificación de HTML dice que es un *hint*</mark> y avisa de no fiarse → [[02 - Bypass de validación en cliente\|02]] |
| Blacklist de extensiones | lo que alguien recordó prohibir | no puede enumerar todo lo que el servidor ejecuta; y un `.htaccess` cambia las reglas → [[03 - Bypass de blacklist de extensiones\|03]] |
| Whitelist mal escrita | que el nombre **contenga** una extensión válida | en vez de que **termine** en ella → doble extensión → [[04 - Bypass de whitelist y doble extensión\|04]] |
| `Content-Type` | un dato que manda el cliente | se cambia y ya → [[05 - Validación de tipo - Content-Type y magic bytes\|05]] |
| Magic bytes | los primeros bytes | se falsifican con un prefijo → ídem |
| Reprocesado de imagen | que sea una imagen válida | **esta sí funciona** contra el polyglot, y abre la vía del parser |

# 3-5 · Del fichero al impacto

El orden por rendimiento, no por espectacularidad:

1. **Ejecución directa** — si aterriza en el webroot y se interpreta, es RCE y se acabó → [[01 - Explotación básica - web shells y reverse shells\|web shells]].
2. **Parser del servidor** — ImageMagick, Ghostscript, el conversor de ofimática. <mark style="background: #8000E1A6;">Aquí el filtro de extensión es irrelevante porque el fichero sí es lo que dice ser</mark> → [[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell\|07]].
3. **Contenedores** — ZIP Slip, symlinks, XXE en OOXML → [[08 - Archivos comprimidos y documentos - ZIP Slip, symlinks y XXE en OOXML\|08]].
4. **El fichero permitido como arma** — SVG, polyglots, metadatos → [[06 - Uploads limitados - SVG, polyglots y metadatos\|06]].
5. **El nombre** — traversal, inyección y XSS por la vía que más capas atraviesa → [[09 - Nombre de fichero y race conditions\|09]].
6. **LFI de la casa** — si hay inclusión en otra parte de la app, la subida benigna se convierte en RCE → [[08 - LFI + File Upload a RCE\|LFI + upload]].

# 6 · Reporte

El endpoint, **qué capa de validación se sorteó y cómo**, la ruta donde aterriza el fichero y con qué `Content-Type` se sirve, la prueba de ejecución o de lectura mínima, y si hubo web shell: <mark style="background: #FF5582A6;">retirarla y verificar que se fue</mark>. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`; la contramedida de cada técnica, lista como checklist, en [[14 - Prevención de File Upload Attacks|14]].

# Criterio de abandono

- Sube un fichero legítimo y **tampoco** aparece en ningún sitio ni cambia nada → la subida no es una superficie: puede ser una cola rota o un endpoint muerto. Confírmalo antes de gastar bypasses.
- El validador **reprocesa** la imagen y el fichero sale limpio → polyglots y metadatos están muertos. <mark style="background: #FFB8EBA6;">No es el final</mark>: el reprocesado *es* el parser, y ahí está la vía buena.
- Aterriza fuera del origen, se sirve como `octet-stream` y con `attachment` → ni RCE ni XSS por esa ruta. Queda el parser y el nombre del fichero.
- Es subida directa a almacenamiento con política firmada → deja de atacar la app y mira **la política**: qué prefijo de clave permite, qué `Content-Type` fija, si caduca y si el formulario se puede reutilizar.
- Ciego, sin OOB, sin diferencia de tiempo y sin ruta adivinable → sin oráculo no hay confirmación. Reporta la validación insuficiente si la demostraste, y cierra.
- Agotadas las seis capas de validación con una allowlist por tipo **y** reprocesado **y** servido desde otro origen sin ejecución → la defensa es correcta. Documéntala como control efectivo.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a los File Upload Attacks|00]] · [[01 - Explotación básica - web shells y reverse shells|01 · shells]] · [[02 - Bypass de validación en cliente|02]] · [[03 - Bypass de blacklist de extensiones|03]] · [[04 - Bypass de whitelist y doble extensión|04]] · [[05 - Validación de tipo - Content-Type y magic bytes|05]] · [[06 - Uploads limitados - SVG, polyglots y metadatos|06]] · [[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell|07 · parser]] · [[08 - Archivos comprimidos y documentos - ZIP Slip, symlinks y XXE en OOXML|08 · contenedores]] · [[09 - Nombre de fichero y race conditions|09 · nombre]] · [[10 - El fichero servido - sniffing, Content-Disposition y Service Workers|10 · cómo se sirve]] · [[11 - Subida directa a almacenamiento - presigned, POST policy, SAS y tus|11 · presigned]] · [[12 - Detección y metodología en entornos reales|12 · metodología]] · [[13 - Telemetría y evasión - antivirus, EDR y disable_functions|13 · telemetría]] · [[14 - Prevención de File Upload Attacks|14 · prevención]] · [[15 - Arsenal de herramientas para File Upload|15 · arsenal]].
