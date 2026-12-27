---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "El JavaScript del front-end es el mapa del back-end: de él se extraen rutas de API, endpoints ocultos y secretos que ningún crawler de HTML ve"
Fecha de actualización: 2026-12-21
Nota previa: "[[28 - Origen real tras WAF, CDN y balanceadores]]"
Nota siguiente: "[[30 - Wordlists a medida]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

En las aplicaciones modernas (`SPA` de React, Vue, Angular) el navegador descarga un *bundle* de JavaScript que **construye** la interfaz y habla con el back-end por API. <mark style="background: #ADCCFFA6;">Ese JavaScript es, en la práctica, el mapa del back-end</mark>: contiene las rutas de la API, los nombres de parámetros, hostnames internos, *feature flags* y —con demasiada frecuencia— secretos *hardcodeados*. <mark style="background: #FFB86CA6;">Es superficie que ningún crawler de HTML ve</mark>, porque no vive en el HTML servido sino en el código que se ejecuta en el cliente.

[[11 - Spidering con Scrapy|El crawling]] se queda en "aquí están los `js_files`". El trabajo pro es un pipeline de tres pasos: **recolectar** todo el JS, **extraer** rutas y secretos, y **recuperar el código fuente** cuando hay *source maps*.

# 1 · Recolectar todo el JavaScript

El primer objetivo es tener **todos** los `.js` del objetivo —los actuales y los históricos—, no solo los que enlaza la home.

```shell-session
# Crawling que entiende JS (descubre .js cargados dinámicamente)
$ echo target.com | katana -jc -d 3 -silent | grep -iE '\.js(\?|$)' | sort -u | tee js-urls.txt

# Recolectores dedicados
$ cat hosts.txt | getJS --complete           # extrae <script src> y resuelve relativos
$ echo https://target.com | subjs             # ídem, muy ligero

# JS histórico (endpoints ya retirados del bundle actual)
$ waybackurls target.com | grep '\.js$' | anew js-urls.txt
```

<mark style="background: #FFB8EBA6;">El JS histórico de Wayback es oro silencioso</mark>: un bundle viejo suele referenciar endpoints, parámetros o secretos que se "quitaron" del front pero <mark style="background: #FFB86CA6;">siguen vivos en el backend</mark> porque nadie los retiró del servidor ([[13 - Web Archives]]).

# 2 · Extraer rutas, endpoints y secretos

Con los `.js` en mano, el análisis separa a quien copia tutoriales de quien exprime el JS. La herramienta de referencia hoy es <mark style="background: #ADCCFFA6;">`jsluice` (Bishop Fox, creada por TomNomNom): analiza el **árbol de sintaxis** del JavaScript en lugar de aplicar `regex`</mark>, así que reconstruye incluso URLs **ensambladas por concatenación** (`base + "/api/" + version`) que un buscador de patrones plano pierde.

```shell-session
$ jsluice urls app.js                 # endpoints en fetch(), XHR, location, href...
$ jsluice urls -R https://target.com app.js   # -R resuelve los relativos contra esa base
$ jsluice secrets app.js              # claves/tokens con patrones (AWS, JWT, API keys)
```

Complementos y alternativas:

- `LinkFinder` / `xnLinkFinder` — extracción de rutas por `regex` (más ruido, pero pilla formatos que `jsluice` no modela).
- `SecretFinder`, `trufflehog`, `mantra` — enfocados a **secretos** (claves cloud, tokens).
- `nuclei -t http/exposures/tokens/` — detección de secretos a escala sobre listas de JS.

Lo que persigues en el JS, y a dónde lleva cada hallazgo:

| Hallazgo en el JS | Qué haces con él |
| - | - |
| Rutas de API (`/api/v2/...`) | Las fuzzeas y atacas como [[24 - Fuzzing de APIs\|endpoints de API]] |
| Nombres de parámetros | Semilla para el [[19 - Fuzzing de parámetros y valores\|fuzzing de parámetros]] y [[30 - Wordlists a medida\|wordlists a medida]] |
| `?debug=`, `isAdmin`, flags | Parámetros ocultos que desbloquean funciones |
| Clave de AWS / token | Acceso directo — verifica alcance antes de usarla |
| Config de Firebase | Prueba la RTDB abierta añadiendo `.json` a la URL de la base |
| URLs de buckets S3/GCS | [[25 - Cloud asset recon\|recon de almacenamiento cloud]] |
| Handlers `postMessage`/`window.addEventListener` | Superficie de **DOM XSS**: ver [[12 - XSS vía postMessage\|validación de origen defectuosa]] |
| Queries GraphQL embebidas | Esquema parcial sin introspección |

> [!warning]+ Una clave encontrada no es una clave usable
> No toda clave en el JS es sensible: muchas (Google Maps, claves públicas de Stripe `pk_`, `apiKey` de Firebase) están **pensadas para ser públicas** y su seguridad depende de restricciones del lado servidor. <mark style="background: #FF5582A6;">El hallazgo real es la clave **mal restringida**</mark> (una Maps key sin referer lock que permite facturar contra la cuenta del objetivo, una `AKIA...` de AWS con permisos). Verifica el alcance real antes de cantar el hallazgo.

# 3 · Source maps: recuperar el código fuente original

El salto de nivel. Cuando un bundle minificado conserva su `source map` (`.js.map`), <mark style="background: #FF5582A6;">recuperas el **código fuente original**</mark>: nombres de variables reales, comentarios, estructura de carpetas interna, endpoints y a veces secretos que la minificación ocultaba a la vista pero no borraba.

Cómo localizarlo: busca el comentario `//# sourceMappingURL=main.js.map` al final del bundle, o prueba a pelo `main.js.map` / `app.js.map`. <mark style="background: #FFB8EBA6;">Dos vías más que ese grep no ve</mark>: la cabecera HTTP `sourcemap`, que según ECMA-426 **tiene precedencia sobre el comentario** (así que un build que borró el comentario puede seguir sirviendo el mapa), y el comentario legacy `//@`, que los consumidores aceptan pero el grep de `//#` no encuentra. El detalle completo de los campos y la precedencia, en [[04 - Fuga de código por source maps y artefactos de build]]. Para reconstruir el árbol completo:

```shell-session
$ npx unwebpack-sourcemap -o ./src https://target.com/static/js/main.abcd1234.js.map
$ sourcemapper -url https://target.com/static/js/main.js.map -output ./src
```

Si el JS está **ofuscado** (minificado agresivo, *packed*, `obfuscator.io`) y no hay source map, primero hay que revertirlo para poder leerlo: [[00 - Introducción y código fuente|desofuscación de JavaScript]].

> [!important]+ En aplicaciones SSR modernas, el bundle no es un atajo: es la única vía
> Todo lo de arriba aplica a cualquier aplicación con JavaScript. Pero en Next.js, Nuxt, SvelteKit y Remix <mark style="background: #FF5582A6;">una parte grande de la superficie **no tiene URL propia** y no se descubre de ninguna otra forma</mark>: se invoca por un identificador generado en el build que solo existe en los artefactos de compilación. Ahí este pipeline deja de ser un complemento del fuzzing y pasa a ser el método principal. El modelo de confianza de esos frameworks, los `grep` específicos y qué hacer con lo que encuentres están en [[00 - Introducción a los frameworks SSR modernos|frameworks SSR modernos]] y [[04 - Metodología y arsenal para frameworks SSR|su arsenal]].

# OPSEC y recon continuo

Descargar y analizar JS es **tráfico de navegador normal** —riesgo de detección bajo—, y el análisis del JS histórico de Wayback es totalmente pasivo. El uso senior es en bucle: <mark style="background: #8000E1A6;">**diffear** los bundles entre despliegues</mark> (un `hash` nuevo en el nombre del fichero = build nuevo) revela endpoints y features recién añadidos — justo donde suele estar el bug fresco ([[33 - Scope, programa y gestión de datos de recon]]).

> [!info]+ Fuentes
> - [jsluice — Bishop Fox](https://bishopfox.com/blog/jsluice-javascript-technical-deep-dive) (AST, modos `urls`/`secrets`) · [katana](https://github.com/projectdiscovery/katana) (`-jc`)
> - [PortSwigger — DOM-based vulnerabilities](https://portswigger.net/web-security/dom-based) (por qué el JS es superficie de ataque) · [HackTricks — PostMessage & JS recon](https://book.hacktricks.wiki/)

El JS entrega rutas y parámetros reales del objetivo. La forma de convertir ese conocimiento en *wordlists* que baten a las genéricas es la nota siguiente: [[30 - Wordlists a medida]].
