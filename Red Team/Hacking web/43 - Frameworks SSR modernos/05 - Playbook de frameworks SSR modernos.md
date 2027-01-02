---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Frameworks-SSR
  - Tipo/Playbook
Descripción: "El procedimiento contra Next.js, Nuxt y SvelteKit - del fingerprint al bundle, del bundle al inventario de acciones, y de ahí a la autorización que nadie comprueba"
Fecha de actualización: 2027-01-02
Nota previa: "[[04 - Metodología y arsenal para frameworks SSR]]"
Nota siguiente:
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

Este playbook cubre el modelo de confianza propio de los frameworks SSR de generación actual: Next.js con App Router y con Pages Router, Nuxt, SvelteKit, Remix y Astro. <mark style="background: #ADCCFFA6;">La superficie que se ataca aquí no es la tabla de rutas: es la frontera servidor/cliente</mark>, que en estos frameworks se declara con una cadena de texto dentro de un fichero de componente y que ningún crawler puede recorrer. Los fallos que ocurren *en* estos frameworks pero pertenecen a otra clase —el bypass de `middleware`, el XSS de React— viven en sus sub-temas y aquí solo se citan.

> [!important]+ Las tres reglas de esta superficie
> **1 · El bundle es la especificación.** La metodología se invierte respecto al recon clásico: en lugar de sondear el servidor para descubrir qué acepta, <mark style="background: #FF5582A6;">se lee el cliente para saber qué pedir</mark>. Un `ffuf` sobre directorios puede correr una semana sin tocar una sola Server Action, porque no tienen URL propia y su identificador es un valor opaco que solo existe en los artefactos de compilación.
>
> **2 · La única pregunta es dónde está la autorización.** ¿En el componente que renderiza, o en la función que ejecuta? Si está en el componente —«este botón solo se dibuja para administradores»— no es una autorización, es una decisión de interfaz, y se evade mandando la petición directamente. <mark style="background: #8000E1A6;">La documentación de Next.js lo dice con todas las letras y aun así es el fallo más común de la clase</mark>.
>
> **3 · La versión es medio hallazgo, pero casi todo pide *self-hosted*.** Esta familia acumula CVE de impacto alto y cicla parches rápido: Next.js publicó doce advisories entre noviembre y diciembre de 2026. Antes de invertir horas, compara la versión contra la matriz — y comprueba si el objetivo está en Vercel, porque la plataforma deja fuera buena parte de ellos.

```mermaid
flowchart TD
    A["Fingerprint:<br/>framework, router y versión"] --> B{"¿Versión en la<br/>matriz de CVE?"}
    B -->|"Sí y self-hosted"| C["Vía corta: el CVE<br/>que aplique"]
    B -->|"No, o en Vercel"| D["Bajar el bundle entero<br/>navegando con proxy, autenticado"]
    C --> D
    D --> E{"¿Hay<br/>.js.map?"}
    E -->|"Sí"| F["Volcar sourcesContent:<br/>esto es code review"]
    E -->|"No"| G["grep sobre los chunks:<br/>rutas, nombres de escritura,<br/>campos sensibles, flags"]
    F --> H["Inventario de acciones<br/>y endpoints"]
    G --> H
    H --> I["Capturar una acción real<br/>desde la UI con Burp"]
    I --> J["Las cuatro pruebas:<br/>sin sesión · rol bajo ·<br/>argumentos · Origin"]
    J --> K["Leer el payload de vuelta:<br/>props y retornos de acción"]
    K --> L{"¿Pages Router<br/>o Cache Components?"}
    L -->|"Sí"| M["Rama de caché:<br/>x-now-route-matches,<br/>precondiciones del CDN"]
    L -->|"No"| N["Triaje: la acción concreta,<br/>la operación concreta,<br/>la autorización que falta"]
    M --> N
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `/_next/static/chunks/` y un árbol serializado al final del `<body>` | Next.js con App Router | Ahí vive el payload RSC: `Ctrl+U` y `grep` por nombres de campo |
| `<script id="__NEXT_DATA__" type="application/json">` | Next.js con Pages Router | <mark style="background: #FF5582A6;">El primer sitio donde mirar siempre</mark>: JSON puro en el HTML, a menudo con el objeto de usuario completo |
| `/_nuxt/` y `window.__NUXT__` · `/_app/immutable/` · `window.__remixContext` · `astro-island` | Nuxt · SvelteKit · Remix · Astro | Mismo modelo, distinto nombre del payload: el contrato sigue estando en el cliente |
| `/_next/data/<buildId>/…` responde | Hay Pages Router | Habilita la rama de envenenamiento de caché de `CVE-2024-46982` y `CVE-2025-32421` |
| `POST` contra una ruta de página, sin `/api/` y sin extensión, con cuerpo que no es un formulario clásico | Candidato a Server Action | Mándala a Repeater: esa petición es la plantilla con la cabecera, el ID y la serialización |
| `Failed to find Server Action` | El ID de build caducó | Next.js los rota *"at most every 14 days"*: re-extrae el bundle antes de concluir que la acción no existe |
| La acción ejecuta **sin cookie** | Fallo de autenticación directo | «Esta acción solo se llama desde el panel» es el razonamiento que lo produce |
| La acción de administrador ejecuta con sesión de usuario raso | <mark style="background: #FFB86CA6;">La prueba de mayor retorno de toda la clase</mark> | El *render-time gating* no es una frontera de seguridad, y lo dice el framework |
| La acción valida con `zod` impecablemente y acepta un `id` ajeno | Validar no es autorizar | *"A well-formed `Item` object can still refer to a row the caller does not own"* |
| La petición pasa al **borrar** la cabecera `Origin` entera | *"Requests without an `Origin` header bypass this comparison"* | Desde un navegador no puedes omitirla; desde un SSRF, un webhook o un proxy interno, sí |
| `X-Forwarded-Host` llega sin sanear desde el borde | Eliges tú con qué se compara el `Origin` | La comparación pasa siempre: bypass completo, y no hay token que robar |
| `allowedOrigins` con `*.ejemplo.com` | Comodín que casa una etiqueta | Cualquier [[00 - Fundamentos de Subdomain Takeover|subdominio tomado]] o cualquier XSS ahí es origen autorizado |
| El payload trae 23 columnas y la UI pinta dos | Fuga de datos por *prop* a componente de cliente | El comentario oficial del ejemplo de Next.js dice literalmente **`EXPOSED`** |
| `{...user}`, `JSON.parse(JSON.stringify(...))`, `structuredClone`, un `.map()` que construye objetos | Produce un valor **sin marcar** a partir de uno marcado | <mark style="background: #8000E1A6;">*"Copying an object creates an untainted version"*</mark>: la app usa *taint* y aun así filtra, sin que salte error |
| `{ ...process.env }` o `process.env.MY_VAR` interpolado | Documentado como **no cubierto** por el taint de `process.env`, que es solo por referencia | Busca el *spread* y la lectura individual, no solo el objeto entero |
| `/build-manifest.json` o `/BUILD_ID` responden `200` bajo la raíz estática | `distDir` apuntando a un directorio servido estáticamente | `CVE-2026-154808`: entre los artefactos va la clave de cifrado de Server Actions. `.next` por defecto **no** está afectado |
| `NEXT_SERVER_ACTIONS_ENCRYPTION_KEY` en un `.env`, una imagen o el historial de un repo | Clave fijada y filtrada | Descifra los cierres de **todos** los builds, que es justo lo que la rotación por build evitaba |
| `x-now-route-matches` aceptada y la ruta es SSR no dinámica | Superficie de los dos CVE de caché del Pages Router | `pages/dashboard.tsx`, no `pages/blog/[slug].tsx` |
| `?__nextDataReq=1` | El parámetro que convierte una petición de página en petición de datos | <mark style="background: #FF5582A6;">El changelog de Vercel lo escribe `__nextDataRequest` y con ese nombre no existe</mark>: si copias su payload, no reproduces nada |
| Un `200` sin `cache-control` propio que el CDN guarda, con `age` o `x-cache` | Primera precondición del envenenamiento | Sin eso el ataque muere ahí; el write-up observó el comportamiento en **Fastly** |
| La página de error trae `pageProps` **enriquecidos** | La fila que decide si hay hallazgo | Lo que se envenena es la caché con lo que haya en ese objeto: de DoS a XSS almacenado |
| `NEXT_PUBLIC_*` en el bundle | Convención deliberada del framework | Lo interesante no es que estén, es **cuáles**: claves de terceros con permisos de más, o algo que no debería llevar ese prefijo |
| `featureFlags`, `canAccess`, `hasPermission`, `entitlements` evaluados en cliente | Listado de todo lo que la aplicación sabe hacer | Activarlas rara vez da acceso, pero **nombran los endpoints** que las implementan |
| Un endpoint que emite `text/event-stream` y no declara `HEAD` en `Allow` | Precondición de `CVE-2026-154801`, DoS no autenticado con una sola petición | <mark style="background: #FF5582A6;">Se identifica y se reporta; no se dispara</mark> |

> [!danger]+ Control de alcance
> Dos cosas de esta área piden permiso explícito antes de tocarlas. La primera: <mark style="background: #FF5582A6;">el envenenamiento de caché afecta al CDN, no al servidor</mark> — si el ataque funciona, la respuesta envenenada se sirve a **todos** los usuarios que pidan esa ruta, y eso es impacto sobre terceros. Se prueba sobre una ruta sin tráfico, con un marcador inocuo, y se avisa de que hay que purgar. La segunda: `CVE-2026-154801` tumba el proceso con una sola petición `HEAD` sin autenticar, lo que queda fuera del alcance de prácticamente todo programa de bug bounty y de la mayoría de pentests. Lo correcto es localizar el endpoint de streaming, confirmar la anomalía con `curl -I` y argumentar el impacto con el advisory — verificarlo de verdad, solo en un entorno propio. Y una advertencia general: las Server Actions son **escritura de datos** por definición; una acción invocada a ciegas borra registros reales.

# Fase 1 · Fingerprint, router y versión

Los indicadores viven en las rutas de los *assets*, que no se pueden ocultar sin romper la aplicación. Lo primero no es solo «qué framework» sino **qué router**, porque de eso depende media metodología: si `/_next/data/<buildId>/…` responde, hay Pages Router, y con él la rama de caché. Si el objetivo es Next.js 16, la pregunta cambia de «¿Pages Router?» a «¿usa `use cache` o Cache Components?», porque ahí es donde se mudó el envenenamiento.

La versión decide si hay vía corta. La matriz completa está en [[04 - Metodología y arsenal para frameworks SSR|el arsenal]]; lo que no conviene olvidar es el filtro de arriba: casi todos los advisories de 2026 piden *self-hosted*, así que comprobar el alojamiento antes que la versión ahorra la tarde. `CVE-2025-29927` —el bypass de `middleware`, en el KEV de CISA— es la excepción que sigue pagando siempre que la versión case.

# Fase 2 · Bajar el bundle

No sirve leer un *chunk*: hay que tenerlos todos en local para poder hacer `grep` recursivo. Y <mark style="background: #FFB8EBA6;">el listado de la portada no es el listado completo</mark>, que es el error que deja fuera lo interesante: los *chunks* se cargan por ruta, así que `/admin`, `/settings` y `/billing` cargan ficheros que la portada no menciona.

El procedimiento correcto: navegar la aplicación entera con el proxy puesto, sacar la lista del **historial** filtrando por `.js`, y **repetirlo autenticado**, porque el bundle de un usuario con sesión suele incluir vistas que el anónimo no recibe.

Si hay *source maps* servidos en producción —y los hay más veces de las que debería—, el trabajo cambia de naturaleza: `sourcesContent` trae el código fuente original completo, comentarios incluidos, y <mark style="background: #8000E1A6;">a partir de ahí esto deja de ser bug bounty a ciegas y pasa a ser [[02 - Code review - alcance, priorización y lectura|revisión de código]]</mark>. Se lee directamente dónde está la comprobación de autorización y dónde falta. El detalle de que el comentario `//# sourceMappingURL=` se elimine **no** implica que el `.map` no esté servido: se pide a pelo para cada *chunk*.

# Fase 3 · Del bundle al inventario

Sobre los ficheros en local, el orden de rentabilidad es el del arsenal: rutas de API embebidas, nombres de función que suenan a escritura privilegiada (`delete`, `update`, `invite`, `transfer`, `approve`, `refund`, `impersonate`, `promote`, `grant`, `revoke`), campos sensibles que no deberían estar en el cliente, banderas de funcionalidad y secretos.

Y un paso que no sale del `grep`: **capturar una acción real desde la UI**. La documentación de Next.js no publica el nombre de la cabecera que transporta el ID de acción, así que no se inventa — se saca del tráfico. Ejerce cada función que escriba algo, filtra el historial por `POST` a rutas de página, manda una a Repeater, y esa petición te da la cabecera exacta, el formato del cuerpo y un ID válido. A partir de ahí, los IDs de **las demás** acciones salen del bundle buscando por la forma del que acabas de ver.

Un apunte para no sacar conclusiones falsas: la eliminación de código muerto en el build no es una garantía de seguridad. La documentación afirma que las acciones sin usar se eliminan y, unas líneas antes, que *"even if a Server Action or utility function is not imported elsewhere in your code, it can still be called externally"*. <mark style="background: #FFB8EBA6;">Se contradice consigo misma en el mismo apartado</mark>: si tienes un ID de un build anterior, pruébalo.

# Fase 4 · Las cuatro pruebas sobre cada acción

Con el inventario hecho, cada acción pasa por el mismo orden, que va de mayor a menor probabilidad:

1. **Sin sesión.** Quita la cookie y reenvía.
2. **Con sesión, rol equivocado.** La acción de administrador invocada por un usuario raso. La UI no le dibuja el botón; eso no impide mandar el `POST`.
3. **Argumentos manipulados.** Los argumentos se deserializan del cuerpo y **TypeScript no existe en tiempo de ejecución**: tipo equivocado, array donde va un escalar, campos de más, identificadores de la otra cuenta de prueba. Es [[06 - Introducción a IDOR|IDOR]] y [[01 - Parameter tampering y mass assignment|mass assignment]] sobre una superficie que nadie fuzzea.
4. **Contra la comprobación de `Origin`.** No es un token, es una comparación de cabeceras: *"Server Actions doesn't use CSRF tokens"*. Cualquier cosa que controle `Origin` o `X-Forwarded-Host`, o que elimine el primero, es bypass completo — tres vectores distintos, detallados en [[01 - Server Actions como endpoints públicos|su nota]], y el impacto es el de la acción, que aquí suele ser escritura.

# Fase 5 · Leer el payload de vuelta

La dirección contraria del mismo fallo de frontera, y la que se paga sin necesidad de bypassear nada: <mark style="background: #FFB86CA6;">el registro entero viaja al navegador porque se pasó como *prop* a un componente de cliente</mark>. Son **dos** superficies con la misma causa, y hay que mirar las dos: lo que se pasa al renderizar, y lo que una acción **devuelve**.

El método es comparar lo renderizado con lo transmitido: *¿hay en el payload algún campo que la UI no usa?* Se busca por **nombre de campo**, no por valor, y se repite autenticado y con rol bajo, porque el payload de una página de equipo visto por un miembro raso suele traer el objeto completo de los demás. Como cambia por página y por rol, un objetivo grande suele tener varias instancias del mismo bug.

Lo que determina si en un objetivo que usa defensas todavía hay bug es saber **dónde dejan de funcionar**: `server-only` impide que el módulo cruce, no que los datos crucen; las *taint* APIs solo siguen objetos por referencia, así que cualquier copia, derivación o interpolación produce un valor sin marcar y sin error; y la única que ataca la causa es el DAL que devuelve DTO en lugar de registros de la ORM.

# Fase 6 · La rama de caché

Solo si el fingerprint la habilitó. Aquí el bug no está en el código de la aplicación sino en **el contrato que el framework negocia con el CDN**, y el objetivo real de la explotación es el CDN.

La pieza es `x-now-route-matches`, una cabecera interna que el framework usa para hablar con su capa de routing y que durante años se aceptó desde la petición del usuario sin filtrar. De ahí salen los dos CVE: el primero reescribía el `Cache-Control` de una ruta que nunca debió cachearse; el segundo nace explícitamente de buscarle la vuelta al parche del primero, y explota que <mark style="background: #ADCCFFA6;">el *batcher* agrupa promesas por una clave que no incluye los parámetros de URL</mark>, de modo que dos peticiones concurrentes que caigan en `/_error-0` comparten una única respuesta. El sincronizador es el [[02 - El single-packet attack (modernización 2023)|single-packet attack]].

Antes de invertir tiempo se comprueban las tres precondiciones de [[03 - Envenenamiento de caché en el Pages Router de Next.js|la nota]], y la que decide es la segunda: lo que se envenena es la caché con lo que haya en `pageProps`, así que el impacto es exactamente el contenido de ese objeto. Sin `pageProps` enriquecidos hay bug y no hay nada que reportar.

Dos cautelas que evitan falsos negativos y falsas conclusiones: el changelog afirma que el parche elimina la cabecera de las peticiones entrantes, y contrastando contra el repositorio **eso no se localiza** en los tags que declara —lo que no prueba que el bug siga abierto, pero sí que «estoy en 14.2.24» no es inmunidad verificada—; y los rangos de versión se contradicen entre el advisory y el changelog, donde **gana el advisory** por ser la fuente estructurada.

# Fase 7 · Triaje

El hallazgo **no** es «las Server Actions son endpoints públicos»: eso es el diseño, está documentado, y te lo cerrarán como *informative*. <mark style="background: #FF5582A6;">El hallazgo es que **esta** acción concreta ejecuta **esta** operación concreta sin comprobar **esta** autorización concreta</mark>. El PoC es la petición cruda —sin cookie, o con la del rol bajo— y la evidencia es el cambio de estado: el registro borrado, la invitación creada, el plan cambiado. Con eso es un control de acceso roto de severidad normal.

Para la fuga de payload, el impacto se mide por el campo concreto: un `passwordHash` es severidad alta, un `email` donde el email es privado es PII reportable, un `featureFlags` completo es reconocimiento que abre el resto del objetivo. Y al redactar, conviene separar lo que la documentación afirma —el modelo de confianza, con sus citas— de lo que es observación propia reproducible: que el payload del árbol de componentes es inspeccionable no lo dice ninguna página oficial, se comprueba en treinta segundos.

Para el envenenamiento, el componente vulnerable es el framework pero **el activo afectado es la capa de cacheo del cliente**, y la mitigación inmediata vive ahí. Es el mismo patrón de [[01 - Introducción a Web Cache Poisoning|web cache poisoning]]: el bug de caché como multiplicador de otro bug, no como el bug final.

## Límites de alcance

Fuera de aquí, con nota propia: el bypass de `middleware` y de `proxy` en [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta|autenticación de perímetro]], el XSS sin clic por `href` y prefetch en [[10 - XSS en frameworks modernos|XSS en frameworks modernos]], la desincronización de respuestas en [[19 - Response queue poisoning y pause-based desync|response queue poisoning]], y el recon de JavaScript genérico en [[29 - Recon de JavaScript|su nota]]. Los comandos concretos —el `jq` del volcado de *source maps*, los cinco `grep` y la Bambda— están en [[04 - Metodología y arsenal para frameworks SSR|el arsenal]] y no se repiten aquí.

# Criterio de abandono

1. **El framework está en Vercel y la versión está parcheada.** La plataforma deja fuera buena parte de los advisories de 2026 y no cachea respuestas `200` sin `cache-control` explícito, lo que cierra la rama de caché entera.
2. **El bundle está inventariado, autenticado incluido, y no aparece ninguna acción ni endpoint que no conozcas por la UI.** Si el cliente no nombra superficie oculta, no la hay: este es el único paso que de verdad agota la enumeración en esta clase.
3. **Cada acción del inventario pasó las cuatro pruebas y ninguna ejecutó.** Sin sesión, con rol bajo, con argumentos hostiles y con `Origin` manipulado. Cuatro negativos por acción es suficiente.
4. **La autorización está dentro de la acción, no en el componente.** Con *source maps* se lee; sin ellos, se infiere de que el rol bajo recibe un rechazo y no un éxito silencioso.
5. **El payload no contiene ningún campo que la UI no use**, en ninguna página ni con ningún rol. Si hay DAL devolviendo DTO, la clase está cerrada por diseño y no por parche.
6. **No hay Pages Router ni Cache Components.** La rama de caché no existe; no insistas con `x-now-route-matches` contra un App Router de 15.x.
7. **El CDN no cachea respuestas sin `cache-control` explícito.** Es la primera precondición y mata el ataque ahí: cachear por ausencia de cabeceras es la misconfiguración raíz, y sin ella no hay envenenamiento.
8. **No se sirven `.js.map` y el bundle minificado no suelta nada en los cinco `grep`.** <mark style="background: #FFB8EBA6;">Leer `webpack` minificado a mano es el peor uso posible del tiempo de un engagement</mark>: si los patrones no dan, el retorno está en otra parte del objetivo.

> [!info]+ Las notas que sostienen cada fase
> **Modelo de confianza y por qué el recon clásico no lo ve**: [[00 - Introducción a los frameworks SSR modernos]] · **Las cuatro pruebas y la comprobación de `Origin`**: [[01 - Server Actions como endpoints públicos]] · **Payload, props y las defensas con agujeros**: [[02 - Fuga de datos en el payload RSC]] · **La rama de caché y sus precondiciones**: [[03 - Envenenamiento de caché en el Pages Router de Next.js]] · **Fingerprint, bundle, *source maps*, `grep` y la matriz de CVE**: [[04 - Metodología y arsenal para frameworks SSR]]
>
> **Transversales**: [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta]] · [[10 - XSS en frameworks modernos]] · [[19 - Response queue poisoning y pause-based desync]] · [[29 - Recon de JavaScript]] · [[02 - Code review - alcance, priorización y lectura]] · [[06 - Introducción a IDOR]] · [[01 - Parameter tampering y mass assignment]] · [[08 - Detección y metodología de la lógica de negocio]] · [[01 - Introducción a Web Cache Poisoning]] · [[02 - El single-packet attack (modernización 2023)]] · [[00 - Fundamentos de Subdomain Takeover]]
