---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Supply-Chain
Descripción: "sourcesContent contiene el código original en claro - cómo se localiza un mapa según ECMA-426, qué campos leer y qué otros artefactos de build se publican por error"
Fecha de actualización: 2026-12-22
Nota previa: "[[03 - Abuso de infraestructura - features documentadas como superficie]]"
Nota siguiente: "[[05 - Patrones de ataque en GitHub Actions - pwn request, workflow_run y artefactos]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

Un *source map* no es una pista: <mark style="background: #FF5582A6;">es el código fuente original, en claro, servido desde el dominio del objetivo</mark>. El draft ECMA-426 lo dice sin rodeos al definir el campo que importa.

# Qué contiene un mapa, según la especificación

El estándar está en proceso en TC39 como **ECMA-426** (draft del 14-dic-2026). Sus campos:

| Campo | Definición del draft |
| - | - |
| `sources` | *"Each entry is either a string that is a (potentially relative) URL or null if the source name is not known."* |
| <mark style="background: #FFB86CA6;">`sourcesContent`</mark> | *"an optional list of source content (i.e. the original source) strings, used when the source cannot be hosted"* — *"Entries may be null if some original sources should be retrieved by name"* |
| `mappings` | *"a string with the encoded mapping data"* |
| `sourceRoot` | *"used for relocating source files on a server or removing repeated values in the sources entry"* |
| `version`, `file`, `names`, `ignoreList` | Metadatos |

Y el glosario define "original source" como *"source code which has not been passed through a compiler or transpiler"*. <mark style="background: #8000E1A6;">O sea que `sourcesContent` es literalmente el fichero `.ts`/`.jsx`/`.vue` que escribió el desarrollador</mark>, con sus comentarios, nombres de variable y, con frecuencia, endpoints internos y claves de prueba.

Si `sourcesContent` es `null`, `sources` te da los nombres y rutas — que ya reconstruyen la estructura del repositorio — y el draft señala que los nombres se resuelven *"against the generated code's source origin"*, así que a veces los ficheros están ahí para descargarlos uno a uno.

# Cómo se localiza el mapa

Dos vías, y la segunda es la que casi nadie comprueba:

**1. El comentario.** El código generado *"should include a comment… named `sourceMappingURL`"*. Nota de la spec sobre la forma exacta: los generadores *"shall only emit `//#`, while source map consumers shall accept both `//@` and `//#`"*. <mark style="background: #FFB8EBA6;">Si grepeas solo `//# sourceMappingURL`, pierdes los bundles antiguos que emiten `//@`</mark>.

**2. La cabecera HTTP.** Si el fichero *"is served through HTTP(S) with a `sourcemap` header, the value of the header is the URL of the linked source map"*, y además *"The HTTP `sourcemap` header has precedence over a source annotation."*

> [!warning]+ El nombre de la cabecera, con precisión
> El draft ECMA-426 la llama **`sourcemap`**. MDN dice `SourceMap`. <mark style="background: #ADCCFFA6;">Son la misma cabecera</mark> —los nombres de cabecera HTTP son case-insensitive—, así que cualquiera de las dos grafías vale al buscarla. Lo que **sí** cambia es la obsoleta: la spec dice que el nombre `x-sourcemap` *"is now deprecated"*. Al buscar, hay que pedir las tres variantes.
>
> Y lo importante: **un mapa con cabecera y sin comentario no aparece en ningún grep del bundle**. Si el comentario se eliminó del build "por seguridad" pero la cabecera sigue, el mapa está servido igual y tiene precedencia.

Hay una tercera vía que la spec menciona y conviene conocer: *"Using a data URI along with sourcesContent allows for a completely self-contained source map"* — el mapa puede ir embebido como `data:` en el propio comentario, sin fichero aparte.

# Extraer el código sin herramientas

Teniendo el `.map`, basta `jq`. No hace falta instalar nada ni confiar en una herramienta de terceros:

```shell-session
$ curl -s https://target/static/app.js.map -o app.js.map
$ jq -r '.sources[]' app.js.map                  # el árbol del repositorio
$ jq -r '.sources | length' app.js.map           # cuántos ficheros
$ jq -r '.sourcesContent[12]' app.js.map         # el fichero 12, en claro
```

Y para volcarlos todos conservando el nombre, emparejando los dos arrays por índice:

```shell-session
$ jq -r 'range(0; (.sources|length)) as $i | "\($i)\t\(.sources[$i])"' app.js.map
```

El mismo patrón que se usa en [[04 - Metodología y arsenal para frameworks SSR|los frameworks SSR]], donde el bundle es a menudo la única vía al código.

> [!important]+ La spec no advierte de nada
> Verificado el 2026-12-21: <mark style="background: #FFB8EBA6;">ni el draft ECMA-426 ni la entrada de MDN contienen ninguna advertencia de seguridad</mark> sobre publicar `sourcesContent`. No es un descuido: desde el punto de vista del estándar, servir el fuente original es la función del campo. El hallazgo no es "el formato es inseguro" sino "este despliegue publica su código fuente", y así hay que reportarlo — igual que el resto de este sub-tema.

# Los otros artefactos que se publican por error

El source map es el más jugoso, pero comparte causa con otros: un paso de build que copia más de lo que debería al directorio público.

| Artefacto | Qué contiene | Cómo se busca |
| - | - | - |
| `.js.map`, `.css.map` | El fuente original | Comentario, cabecera `sourcemap`, o `.map` adosado a cada `.js` |
| `.env`, `.env.production` | Credenciales | Fuerza bruta de rutas, [[02 - Fuzzing de directorios y archivos con ffuf\|ffuf]] |
| `/.git/` expuesto | <mark style="background: #FFB86CA6;">El repositorio entero con su historial</mark> | `GET /.git/HEAD` → si responde, `git-dumper` |
| `package.json`, lockfiles | La lista de dependencias → [[01 - Dependency confusion y resolución de paquetes\|dependency confusion]] | Ruta directa o dentro del bundle |
| `.DS_Store` | Nombres de ficheros del directorio | Revela rutas que el fuzzing no encuentra |
| Builds de debug / sourcemaps de staging | Código sin minificar y flags de debug | Subdominios `dev.`, `staging.` → [[00 - Fundamentos de Subdomain Takeover\|enumeración de subdominios]] |

<mark style="background: #FF5582A6;">`/.git/` expuesto es el de mayor impacto del cuadro</mark> y el más rápido de comprobar: una sola petición a `/.git/HEAD`. Si devuelve `ref: refs/heads/main`, tienes el historial completo — incluidos los secretos que alguien borró en un commit posterior creyendo que así desaparecían.

## Fuentes

- [TC39 — ECMA-426, Source Map Format](https://tc39.es/ecma426/) (draft del 14-dic-2026) — **todas las definiciones de campo verbatim**, la regla de `//#` frente a `//@`, el nombre de cabecera `sourcemap` con su precedencia sobre la anotación, la deprecación de `x-sourcemap`, la resolución de URLs relativas y la variante `data:` autocontenida
- [MDN — Source map](https://developer.mozilla.org/en-US/docs/Glossary/Source_map) — la grafía `SourceMap` de la cabecera. Su mapa de ejemplo **no** incluye `sourcesContent`
- Verificado el 2026-12-21: **ninguna de las dos fuentes publica advertencia de seguridad** sobre `sourcesContent`
