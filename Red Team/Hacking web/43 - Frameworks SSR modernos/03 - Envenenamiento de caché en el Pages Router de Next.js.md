---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Frameworks-SSR
  - HTTP/Cache-Poisoning
Descripción: "Dos CVE encadenados sobre la misma superficie - una cabecera interna que reescribe el Cache-Control y, cuando la parchean, una carrera que sirve pageProps como HTML cacheable"
Fecha de actualización: 2026-12-24
Nota previa: "[[02 - Fuga de datos en el payload RSC]]"
Nota siguiente: "[[04 - Metodología y arsenal para frameworks SSR]]"
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

Las dos notas anteriores atacan la frontera servidor/cliente. Esta ataca una distinta: <mark style="background: #ADCCFFA6;">la frontera entre la aplicación y la caché que tiene delante</mark>. Es el único sub-tema del área donde el bug no está en el código de la aplicación sino en **el contrato que el framework negocia con el CDN** — y donde el objetivo real de la explotación no es el servidor, es el CDN.

Es también un caso de estudio de cómo se rompe un parche: dos CVE del mismo investigador, sobre la misma superficie, donde el segundo nace explícitamente de buscarle la vuelta al primero.

# La superficie: por qué solo el Pages Router

Next.js mantiene dos routers. <mark style="background: #FFB8EBA6;">Los dos CVE de esta nota afectan **solo** al Pages Router</mark>, y los advisories lo dicen expresamente — el App Router no está afectado en ninguno de los dos. Lo primero en el recon, por tanto, es decidir en cuál estás: si `/_next/data/<buildId>/…` responde, hay Pages Router.

> [!warning]+ «Solo Pages Router» caducó en 2026 — el App Router tiene lo suyo
> Vale para estos dos CVE, pero no como regla general: <mark style="background: #FF5582A6;">en Next.js 16 el envenenamiento de caché se mudó al App Router</mark>, a la capa de *Cache Components*. Dos advisories del 2026-11-03, ambos parcheados en **16.4.5**:
>
> | CVE | Qué rompe | Rango |
> | - | - | - |
> | [`CVE-2026-119349`](https://github.com/advisories/GHSA-rhh4-g77r-r9qj) | Divulgación y envenenamiento de caché **entre usuarios** en `use cache` con argumentos binarios | `>= 16.0.0, <= 16.4.4` |
> | [`CVE-2026-119350`](https://github.com/advisories/GHSA-vvgp-ww4w-46vf) | Envenenamiento de *fallback shells* compartidas en Cache Components, vía parámetros de ruta de relleno suministrados en la petición | `>= 16.4.0, <= 16.4.4` |
>
> Cambia el objetivo del recon: en Pages Router se ataca el contrato con el CDN; en App Router, **la clave de la caché interna del framework** y lo que comparte entre peticiones. Si el objetivo es 16.x, la pregunta no es «¿Pages Router?» sino «¿usa `use cache` o Cache Components?».

La pieza que importa es la cabecera interna **`x-now-route-matches`**. La usa el propio framework para comunicarse con su capa de routing cuando sirve una ruta SSG, y durante años **se aceptó desde la petición del usuario** sin filtrar. Esa es la raíz común de los dos bugs.

La segunda pieza es el parámetro **`__nextDataReq`**: es el que convierte una petición de página en una petición de datos, y hace que la respuesta sea el objeto `pageProps` en vez de HTML.

> [!warning]+ Errata del changelog oficial — el parámetro no se llama como dice Vercel
> El [changelog de Vercel para CVE-2025-32421](https://vercel.com/changelog/cve-2025-32421) escribe el parámetro como `?__nextDataRequest=1`. **No existe con ese nombre.** En el código fuente es `__nextDataReq`, y se puede comprobar en `packages/next/src/server/base-server.ts` del tag `v15.1.6`, donde aparece en las líneas 775, 1073, 1824, 2008 y 2043 (`parsedUrl.query.__nextDataReq = '1'`, `delete query.__nextDataReq`). El write-up del investigador usa la forma correcta. <mark style="background: #FF5582A6;">Si copias el payload del changelog, no reproduces nada</mark>.

# `CVE-2024-46982` — la cabecera que reescribía el `Cache-Control`

El primero, [`GHSA-gp8f-8m3g-qvj9`](https://github.com/advisories/GHSA-gp8f-8m3g-qvj9), publicado el 2024-09-17 por Allam Rachid (*zhero_*) y Henry Chen. **CVSS 4.0 de 8.7 (High)** (`CVSS:4.0/AV:N/AC:L/AT:N/PR:N/UI:N/VC:N/VI:N/VA:H/SC:N/SI:N/SA:N`), CWE-349 y CWE-639.

El advisory lo resume así:

> *"By sending a crafted HTTP request, it is possible to poison the cache of a non-dynamic server-side rendered route in the pages router (this does not affect the app router)."*

El mecanismo: combinando `x-now-route-matches` con `__nextDataReq`, la petición se trataba como si fuera de tipo SSG, y <mark style="background: #FFB86CA6;">Next.js respondía con `Cache-Control: s-maxage=1, stale-while-revalidate` en una ruta que nunca debió cachearse</mark>. Un CDN que respeta esa cabecera guarda la respuesta y la reparte.

Las tres precondiciones del advisory, literales: versión entre 13.5.1 y 14.2.9, Pages Router, y **rutas SSR no dinámicas** — `pages/dashboard.tsx`, no `pages/blog/[slug].tsx`. Parcheado en **13.5.7** y **14.2.10**, sin workaround oficial: *"There are no official or recommended workarounds for this issue"*.

# El parche, y por qué no bastó

El arreglo de 14.2.10 hizo que la cabecera dejara de alterar el `Cache-Control`. <mark style="background: #8000E1A6;">Pero no la eliminó de la petición</mark>: el framework seguía leyéndola, y en un endpoint SSR su presencia provoca un **error 500**.

Ese residuo es el material del segundo bug. El investigador lo plantea como objetivo explícito: la investigación *"born out of a need to bypass the patch implemented following"* CVE-2024-46982.

# `CVE-2025-32421` — la carrera sobre la clave `/_error-0`

[`GHSA-qpjv-v59x-3qc4`](https://github.com/advisories/GHSA-qpjv-v59x-3qc4), publicado el 2025-05-14, **CVSS 3.1 de 3.7 (Low)** (`CVSS:3.1/AV:N/AC:H/PR:N/UI:N/S:U/C:L/I:N/A:N`), CWE-362. El advisory solo dice que, bajo ciertas misconfiguraciones, *"normal endpoints serve `pageProps` data instead of standard HTML"*. El cómo está en el [write-up del investigador](https://zhero-web-sec.github.io/research-and-things/eclipse-on-nextjs-conditioned-exploitation-of-an-intended-race-condition), y la pieza clave es una decisión de diseño del *batcher* de peticiones:

<mark style="background: #ADCCFFA6;">El batcher agrupa promesas por una `cacheKey` que es la ruta más un sufijo `-0` o `-1`</mark> (según sea revalidación on-demand). Los **parámetros de URL no forman parte de la clave**. Dos peticiones concurrentes con la misma clave comparten una única promesa — y por tanto, una única respuesta.

La explotación encadena tres hechos:

1. Con `x-now-route-matches`, una página SSR dispara el callback **dos veces**: bajo su propia clave y bajo `/_error-0`.
2. Añadir `__nextDataReq` provoca un **segundo** error que sobrescribe el cuerpo en un `catch` de `base-server.ts`. Pero el HTML con los `pageProps` **ya se ha preparado** antes de esa sobrescritura.
3. Ambas peticiones acaban en la clave `/_error-0` y comparten promesa.

El ataque son dos peticiones simultáneas:

```http
GET /poc?__nextDataReq=1 HTTP/1.1
Host: target.htb
x-now-route-matches: 1
```

```http
GET /poc HTTP/1.1
Host: target.htb
x-now-route-matches: 1
```

<mark style="background: #FFB86CA6;">Si la primera llega al batcher antes, la segunda recibe los `pageProps` servidos como `text/html`</mark> — una respuesta `200` sin `cache-control` propio. Si llega antes la segunda, se lleva una página de error 500 y no pasa nada. De ahí el `AC:H`, que el propio investigador califica de *"fully appropriate"*.

Las rutas de las dos peticiones **no tienen por qué coincidir**: basta con que cada una provoque un error y caiga en la clave `/_error-0`.

> [!important]+ El sincronizador es el single-packet attack
> El write-up acredita el *single-packet attack* de James Kettle y la función de peticiones en paralelo de Burp para ganar la carrera. La mecánica, con el porqué de HTTP/2, está en [[02 - El single-packet attack (modernización 2023)]]; el marco general, en [[00 - Fundamentos de Race Conditions (TOCTOU)]].

# Las precondiciones, que son casi todo

El propio investigador lo enmarca como *"conditioned on misconfigurations"*, y por eso la severidad oficial es baja. Antes de perder tiempo, se comprueban las tres:

| Precondición | Cómo se verifica | Si falla |
| - | - | - |
| El CDN cachea un `200` sin `cache-control` explícito, o sobrescribe el `cache-control` para respuestas no-JSON | Cabeceras de la respuesta, `age`, `x-cache`. El write-up observó el segundo comportamiento en **Fastly** | No hay envenenamiento: el ataque muere aquí |
| La página de error lleva `pageProps` **enriquecidos** | Mirar qué hay en el JSON. El ejemplo del write-up usa `getInitialProps` en `_app` pasando una cookie, y lo describe como *"based on a true story"* | Hay bug, pero sin impacto que reportar |
| El origen manda `Cache-Control` estricto (`private, no-cache, no-store, max-age=0, must-revalidate`) | Petición normal a la ruta | Si el origen ya permite cachear, el problema es otro |

<mark style="background: #FF5582A6;">La segunda fila es la que decide si esto es un hallazgo o una curiosidad</mark>: lo que se envenena es la caché con lo que haya en `pageProps`, así que el impacto es exactamente el contenido de ese objeto.

# De DoS a XSS almacenado

El techo depende de lo anterior. El write-up describe el rango completo: desde **DoS** —la página se sustituye por un objeto `pageProps` para todo el que la pida— hasta **XSS almacenado**, cuando elementos de la petición pasan por `getServerSideProps` o `getInitialProps`, se renderizan en una respuesta `text/html` y el CDN la guarda.

<mark style="background: #8000E1A6;">Lo que se envenena es el CDN externo, no la caché del framework</mark>. Es un matiz que cambia el reporte: el componente vulnerable es Next.js, pero el activo afectado es la capa de cacheo del cliente, y la mitigación inmediata vive ahí. El changelog de Vercel acota el resto: *"No backend access or privileged escalation is possible."*

El patrón —el bug de caché como multiplicador de otro bug, no como el bug final— es el mismo de [[01 - Introducción a Web Cache Poisoning]], y la cadena concreta está catalogada en [[01 - Catálogo de cadenas canónicas]].

# Lo que no cuadra del parche

El changelog afirma: *"This issue was patched in `15.1.6` and `14.2.24` by stripping the `x-now-route-matches` header from incoming requests."* Contrastando contra el repositorio, eso no se localiza:

- `x-now-route-matches` **se sigue leyendo** en `packages/next/src/server/base-server.ts` en los tags `v14.2.24` y `v15.1.6` (líneas 657, 1241 y 1998 en el segundo).
- El diff `v15.1.5...v15.1.6` no toca la cabecera: los cambios son una fuga de memoria en `waitUntil`, un conflicto de configuración de E2E y un backport de prerender.
- El diff `v14.2.23...v14.2.24` tampoco: filtrado adicional de `x-middleware-set-cookie`, un fix del worker de lint y claves de corepack.

> [!warning]+ Qué se puede concluir y qué no
> **No** que el bug siga abierto: solo se han revisado los ficheros del pipeline de request que leen la cabecera, no el árbol completo, y el strip podría vivir en otro punto. Lo que sí se concluye es operativo: <mark style="background: #FF5582A6;">«estoy en 14.2.24» no es prueba de inmunidad verificada</mark>. Si el objetivo está en el límite de versión, se prueba.

Y el límite de versión tampoco es coherente entre fuentes: el advisory de GitHub declara `>= 0.9.9, < 14.2.24` y `>= 15.0.0, < 15.1.6`; el changelog escribe *"`>14.2.24` through `<15.1.6`"*, que se contradice a sí mismo al declarar 14.2.24 como versión parcheada. **Gana el advisory**, que es la fuente estructurada.

# El segundo método, sin carrera

El write-up documenta una variante parcial que no necesita sincronización: una petición SSR con la cabecera queda escrita en `.next/server/pages`, y tras un **reinicio del servidor** una petición solo-cabecera devuelve un `200` sin `cache-control` que algunos CDN cachean. El propio autor la califica de *"near-impossible"* por depender del reinicio, pero conviene conocerla: en un objetivo con despliegues frecuentes, el reinicio no es un evento raro.

Cuándo se entra en esta rama y cuándo se descarta: [[05 - Playbook de frameworks SSR modernos|playbook]], fase 6.

# Detección y defensa

Del lado del atacante, el ruido es alto y característico: ráfagas de peticiones paralelas a la misma ruta con una cabecera interna que **ningún cliente legítimo envía**. `x-now-route-matches` en una petición entrante es, igual que `x-middleware-subrequest`, una firma de alta confianza — ver [[12 - Detección y telemetría en autenticación]] para el mismo patrón aplicado al bypass de middleware.

Las mitigaciones que da el changelog, en orden de eficacia:

```text
1. Eliminar x-now-route-matches de toda petición entrante, en el CDN
2. cache-control: no-store en las respuestas en riesgo
3. Cachear únicamente respuestas con cache-control explícito  ← la regla de fondo
```

La tercera es la que cierra la clase entera de bugs, no solo estos dos: <mark style="background: #FFB8EBA6;">cachear por ausencia de cabeceras es la misconfiguración raíz</mark>. Es exactamente la razón por la que, según el changelog, las aplicaciones alojadas en Vercel no están afectadas — *"the platform does not cache responses based solely on `200 OK` status without explicit `cache-control` headers"*. En CVE-2024-46982 el advisory dice lo mismo de forma más seca: *"Deployments on Vercel are not affected."*

> [!info]+ Fuentes
> - [GHSA-gp8f-8m3g-qvj9](https://github.com/advisories/GHSA-gp8f-8m3g-qvj9) — CVE-2024-46982, versiones, CVSS, CWE y precondiciones.
> - [GHSA-qpjv-v59x-3qc4](https://github.com/advisories/GHSA-qpjv-v59x-3qc4) — CVE-2025-32421, rangos de versión y CVSS.
> - [Vercel changelog CVE-2025-32421](https://vercel.com/changelog/cve-2025-32421) — parche declarado, mitigación de plataforma y workarounds (con la errata del parámetro).
> - [Allam Rachid (zhero;) — *Eclipse on Next.js*](https://zhero-web-sec.github.io/research-and-things/eclipse-on-nextjs-conditioned-exploitation-of-an-intended-race-condition) — el mecanismo del batcher, la carrera y las precondiciones. Pruebas sobre Next.js 15.0.4 con Pages Router.
> - [GHSA-rhh4-g77r-r9qj](https://github.com/advisories/GHSA-rhh4-g77r-r9qj) y [GHSA-vvgp-ww4w-46vf](https://github.com/advisories/GHSA-vvgp-ww4w-46vf) — los dos CVE de caché del App Router (nov 2026), rangos y parche.
> - Código fuente de `vercel/next.js`, tags `v14.2.23`, `v14.2.24`, `v15.1.5` y `v15.1.6` — verificación del nombre del parámetro y del estado de la cabecera. Consultado el 2026-12-24.
