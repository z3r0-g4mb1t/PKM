---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Frameworks-SSR
  - Tipo/Arsenal
Descripción: "Fingerprinting por framework, extracción del bundle y de los source maps con curl y jq, y los grep que convierten el JavaScript del cliente en un inventario de endpoints"
Fecha de actualización: 2026-12-21
Nota previa: "[[02 - Fuga de datos en el payload RSC]]"
Nota siguiente: 
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

Todo lo anterior depende de un paso previo: **convertir el JavaScript del cliente en un inventario**. Esta nota es ese procedimiento, con los comandos que lo hacen.

# Paso 1 — Identificar el framework

Antes de nada, saber contra qué juegas. Los indicadores fiables están en las rutas de los *assets*, que no se pueden ocultar sin romper la aplicación:

| Framework | Indicador en el HTML / las rutas |
| - | - |
| **Next.js** (App Router) | `/_next/static/chunks/`, `/_next/image?url=`, y el árbol serializado al final del `<body>` |
| **Next.js** (Pages Router) | `<script id="__NEXT_DATA__" type="application/json">` con el estado completo de la página |
| **Nuxt** | `/_nuxt/`, y `window.__NUXT__` con el *payload* |
| **SvelteKit** | `/_app/immutable/`, `/_app/version.json` |
| **Remix / React Router** | `window.__remixContext`, rutas bajo `/build/` |
| **Astro** | `/_astro/`, atributos `astro-island` en el HTML |

<mark style="background: #FF5582A6;">El `__NEXT_DATA__` del Pages Router es el primer sitio donde mirar siempre</mark>: es JSON puro, directamente en el HTML, y a menudo contiene el objeto de usuario completo y las variables de entorno que el build consideró públicas. Un solo comando lo extrae:

```shell-session
$ curl -s https://objetivo.tld/perfil \
    | grep -o '<script id="__NEXT_DATA__"[^>]*>.*</script>' \
    | sed 's/^[^>]*>//; s|</script>$||' \
    | jq .
```

Para el App Router no hay un JSON limpio equivalente, así que ahí se busca por nombre de campo sobre el HTML crudo (ver paso 4).

La **versión** importa tanto como el framework, porque esta familia acumula CVE de impacto alto: compárala contra los advisories antes de seguir, y mira si el objetivo es vulnerable al bypass de `middleware` documentado en [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|autenticación de perímetro]].

# Paso 2 — Bajarse todo el bundle

No sirve leer un *chunk*: hay que tenerlos todos en local para poder hacer `grep` recursivo.

```shell-session
$ mkdir -p bundle && cd bundle
$ curl -s https://objetivo.tld/ \
    | grep -oE '/_next/static/[^"]+\.js' \
    | sort -u > chunks.txt
$ wc -l chunks.txt
127 chunks.txt
$ while read p; do curl -s -o "$(echo "$p" | tr '/' '_')" "https://objetivo.tld$p"; done < chunks.txt
```

> [!warning]+ El listado de la portada no es el listado completo
> Los *chunks* se cargan por ruta: la portada solo referencia los suyos. <mark style="background: #FFB8EBA6;">Las rutas interesantes —`/admin`, `/settings`, `/billing`— cargan *chunks* que la portada no menciona</mark>. Navega la aplicación entera con el proxy puesto y saca la lista del **historial de Burp** filtrando por `.js`, no de una sola respuesta. Y repítelo autenticado: el bundle de un usuario con sesión suele incluir vistas que el anónimo no recibe.

# Paso 3 — Los *source maps*, si están

Es el atajo que convierte horas en minutos. Un *source map* es un JSON del estándar Source Map v3 con dos campos que importan: `sources` (las rutas originales de los ficheros) y `sourcesContent` (**el código fuente original completo**, comentarios incluidos).

```shell-session
$ curl -s -o app.js.map https://objetivo.tld/_next/static/chunks/app-4f2b.js.map
$ jq -r '.sources[]' app.js.map | head
webpack://_N_E/./app/(dashboard)/billing/actions.ts
webpack://_N_E/./lib/db/queries.ts
webpack://_N_E/./lib/auth/session.ts
```

Esa lista ya es un mapa de la aplicación. Y el contenido se reconstruye entero:

```shell-session
$ jq -r '.sourcesContent[0]' app.js.map > actions.ts
```

Para volcarlo todo a disco conservando la estructura de carpetas, la pareja `sources`/`sourcesContent` va por índice:

```shell-session
$ jq -r '.sources as $s | .sourcesContent as $c
         | range(0; ($s|length)) | "\($s[.])\u0000\($c[.])"' app.js.map \
    | while IFS= read -r -d '' path; do
        IFS= read -r -d '' content
        safe="src/$(echo "$path" | sed 's|^webpack://[^/]*/||; s|^\./||')"
        mkdir -p "$(dirname "$safe")" && printf '%s' "$content" > "$safe"
      done
```

<mark style="background: #8000E1A6;">Con el fuente original en la mano, el trabajo deja de ser bug bounty a ciegas y pasa a ser [[02 - Code review - alcance, priorización y lectura|revisión de código]]</mark>: lees directamente dónde está la comprobación de autorización y dónde falta. Hay herramientas que automatizan el volcado (`shuji`, `sourcemapper`, `unwebpack-sourcemap`) — consulta su `--help` antes de usarlas, pero el `jq` de arriba no depende de que estén instaladas y deja claro qué está pasando.

> [!tip]+ Dónde buscar los `.map` cuando no se anuncian
> El comentario `//# sourceMappingURL=` al final del `.js` los declara, pero a veces se elimina del fichero y **el `.map` se queda servido igual**. Prueba a pedir `<chunk>.js.map` a pelo para cada *chunk*: es una petición por fichero y el resultado se nota. Más detalle en [[29 - Recon de JavaScript|recon de JavaScript]].

# Paso 4 — Los `grep` que producen hallazgos

Sobre el bundle (o sobre el fuente reconstruido), por orden de rentabilidad:

```shell-session
# 1. Rutas de API y endpoints embebidos
$ grep -rhoE '"/api/[a-zA-Z0-9/_.-]+"' . | sort -u

# 2. Nombres de función que suenan a escritura privilegiada
$ grep -rhoiE '\b(delete|remove|update|create|invite|transfer|approve|refund|impersonate|promote|grant|revoke)[A-Z][a-zA-Z]*' . | sort -u | head -50

# 3. Campos sensibles que no deberían estar en el cliente
$ grep -rhoiE '"(password|passwordHash|salt|secret|token|apiKey|privateKey|ssn|internal[A-Z][a-zA-Z]*|isAdmin|role)"' . | sort -u

# 4. Banderas de funcionalidad y gating de cliente
$ grep -rhoE '(featureFlags|isEnabled|canAccess|hasPermission|entitlements)[^,;]{0,60}' . | sort -u | head -40

# 5. Secretos que acabaron en el bundle
$ grep -rhoE '(NEXT_PUBLIC_[A-Z_]+|sk_live_[A-Za-z0-9]+|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{36})' . | sort -u
```

El punto 4 merece atención propia porque es el que más gente pasa por alto: <mark style="background: #FFB86CA6;">una bandera de funcionalidad evaluada en el cliente es un listado de todo lo que la aplicación sabe hacer</mark>, incluidas las funciones de pago que tu cuenta no tiene y las que aún no se han lanzado. Activarlas en el cliente rara vez da acceso real —el servidor suele volver a comprobar—, pero **nombra los endpoints** que las implementan, y esos sí se prueban directamente.

Y sobre el punto 5: `NEXT_PUBLIC_*` es la convención de Next.js para variables que *deliberadamente* van al cliente. Lo interesante no es que estén —es su diseño— sino **cuáles** están: una `NEXT_PUBLIC_SUPABASE_*`, una clave de un servicio de terceros con permisos de más, o algo que claramente no debería llevar ese prefijo porque quien lo puso solo quería que compilara.

# Paso 5 — Reconstruir e invocar

Con el inventario hecho, se vuelve a la metodología normal: cada endpoint y cada acción se prueba sin sesión, con el rol bajo, con argumentos manipulados y con la identidad de la otra cuenta. El procedimiento está en [[01 - Server Actions como endpoints públicos|Server Actions]] y en [[08 - Detección y metodología de la lógica de negocio|metodología de lógica de negocio]].

> [!example]+ Una Bambda para quedarse solo con lo que importa
> Pegar en el filtro del *HTTP history* de Burp para aislar el tráfico de esta clase y dejar de pelearse con cientos de peticiones de *assets*:
>
> ```java
> if (requestResponse.request().method().equals("POST")) {
>     var path = requestResponse.request().pathWithoutQuery();
>     // POST contra una ruta de página (sin extensión y sin /api/) = candidato a Server Action
>     boolean looksLikeAction = !path.contains("/api/") && !path.matches(".*\\.[a-zA-Z0-9]{2,5}$");
>     boolean hasActionHeader = requestResponse.request().headers().stream()
>         .anyMatch(h -> h.name().toLowerCase().contains("action"));
>     return looksLikeAction || hasActionHeader;
> }
> return false;
> ```
>
> Ajusta el nombre de la cabecera cuando hayas confirmado el real en el tráfico del objetivo — la documentación de Next.js no lo publica, así que se toma de la captura.

# Detección y defensa

Desde el lado azul, lo que delata a alguien haciendo este trabajo:

| Señal | Por qué es significativa |
| - | - |
| **Peticiones a `<chunk>.js.map`** en serie | Nadie legítimo pide *source maps* uno a uno; el navegador solo los pide con DevTools abierto y solo el del *chunk* que está depurando |
| **`POST` a rutas de página sin `Referer`** ni navegación previa | La UI siempre deja rastro antes de disparar una acción |
| **IDs de acción de builds antiguos** | Indica un ID extraído y reutilizado, no un cliente que acaba de cargar la página |
| **`Origin` ausente** en un `POST` de acción | <mark style="background: #FF5582A6;">Un navegador no omite `Origin` en un `POST` cross-site</mark>; su ausencia señala un cliente no-navegador |
| Descarga masiva y secuencial de `/_next/static/chunks/` | Enumeración del bundle, no uso |

Y las tres medidas que de verdad cierran la clase, en orden de impacto: **no servir `.map` en producción**; **autorizar dentro de cada acción**, nunca en el componente que la dibuja; y un **DAL que devuelva DTO** en lugar de registros de la ORM ([[02 - Fuga de datos en el payload RSC|detalle y citas]]). Las *taint* APIs son una red de seguridad con agujeros documentados, no un control.

## Fuentes

- [Source Map Revision 3](https://sourcemaps.info/spec.html) — estructura `sources` / `sourcesContent` sobre la que se apoya el volcado con `jq`
- Next.js — [Data Security guide](https://nextjs.org/docs/app/guides/data-security) y [`serverActions` config](https://nextjs.org/docs/app/api-reference/config/next-config-js/serverActions), consultadas el 2026-12-21
- Los `grep` y la Bambda son propios; verifica el `--help` de `shuji` / `sourcemapper` antes de usarlos, no están comprobados aquí
