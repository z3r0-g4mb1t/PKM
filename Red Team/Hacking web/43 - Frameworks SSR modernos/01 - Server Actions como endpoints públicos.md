---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Frameworks-SSR
Descripción: "Toda Server Action de Next.js es alcanzable por un POST directo sin pasar por la UI: cómo encontrarlas, invocarlas y romper su comprobación de Origin"
Fecha de actualización: 2026-12-24
Nota previa: "[[00 - Introducción a los frameworks SSR modernos]]"
Nota siguiente: "[[02 - Fuga de datos en el payload RSC]]"
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

Una *Server Action* es una función de servidor que el framework hace invocable desde el cliente sin que el desarrollador escriba un endpoint. Se marca con `'use server'`, se pasa a un `<form>` o se llama desde un `onClick`, y el framework se encarga del transporte. Para quien la escribe se siente como llamar a una función local; <mark style="background: #FFB86CA6;">para un atacante es un endpoint HTTP sin autenticación por defecto</mark>.

Y no hace falta deducirlo: lo dice la documentación oficial.

> [!quote]+ Lo que Next.js afirma, verbatim
> *"By default, when a Server Action is created and exported, it is reachable via a direct POST request, not just through your application's UI."*
>
> *"The implementation stays on the server, but the route is reachable to anyone who can send the same POST. **Treat every action as an untrusted entry point**."*
>
> *"Render-time gating (only rendering a form on an authenticated page) is **not a security boundary**, because requests can be sent without going through the UI."*
>
> *"A page-level authentication check does not extend to the Server Actions defined within it. **Always re-verify inside the action**."*
>
> — Next.js, [Data Security guide](https://nextjs.org/docs/app/guides/data-security) y [Server Actions guide](https://nextjs.org/docs/app/guides/server-actions), consultadas el 2026-12-21

<mark style="background: #FF5582A6;">Cuatro advertencias explícitas en la documentación del propio framework describen exactamente el bug que se encuentra en producción.</mark> Eso te dice dos cosas: que la clase es real, y que el framework ha decidido no resolverla por ti.

# El modelo de invocación

Lo esencial, y lo que lo hace invisible al recon clásico:

- **Siempre `POST`.** *"Behind the scenes, Server Actions use the `POST` method, and only this HTTP method is allowed to invoke them."*
- **Contra la URL de la página**, no contra un endpoint propio: *"A Server Action runs as a POST request against the page that invokes it."*
- **Identificada por un ID de build.** *"Each Server Action is identified by the action ID that is part of its build artifacts"*, y ese ID es, según la documentación actual, *"encrypted, non-deterministic"*. El blog de 2023 decía que era un hash de la ubicación en el código fuente; <mark style="background: #FFB8EBA6;">la documentación actual lo contradice, así que no cuentes con poder derivarlo</mark> — hay que extraerlo.
- **Los IDs rotan.** La documentación dice que Next.js los rota *"at most every 14 days"* aunque el código no cambie, y que se cachean *"for a maximum of 14 days"*. Un cliente viejo recibe `Failed to find Server Action`. <mark style="background: #8000E1A6;">Operativamente: un ID extraído hace semanas puede estar muerto</mark>; re-extrae el bundle antes de concluir que una acción no existe.

Lo que la documentación **no** especifica es el nombre de la cabecera que transporta el ID. No lo inventes: sácalo del tráfico real. Abre la aplicación con Burp, dispara cualquier acción desde la UI y mira la petición — ahí tienes el nombre exacto de la cabecera, el formato del cuerpo y un ID válido con el que empezar.

> [!example]+ El procedimiento de captura
> 1. Navega la app con el proxy puesto y **ejerce cada función que escriba algo** (guardar perfil, invitar, borrar, cambiar plan).
> 2. En el historial, filtra por `POST` a rutas de página (no `/api/`) con cuerpo que no sea un formulario clásico.
> 3. Manda una a Repeater. Esa petición es tu plantilla: te da la cabecera de acción, el ID y la serialización de los argumentos.
> 4. A partir de ahí, los IDs de **las demás** acciones salen del bundle: `grep` en los *chunks* por la forma del ID que acabas de ver.

# Las cuatro pruebas, en orden

## 1. Sin sesión

Coge la petición capturada, **quita la cookie** y reenvíala. Si la acción ejecuta, tienes un fallo de autenticación directo — y es más frecuente de lo que parece, porque el desarrollador razona "esta acción solo se llama desde el panel, y al panel solo entra quien ha hecho login".

## 2. Con sesión, pero con el rol equivocado

La acción de administrador invocada por un usuario raso. La UI no le dibuja el botón; eso no impide mandar el `POST`. <mark style="background: #FFB86CA6;">Es la prueba de mayor retorno de toda la clase</mark>, porque "el botón no se ve" es precisamente la defensa que la documentación declara insuficiente.

## 3. Con los argumentos manipulados

Los argumentos se deserializan del cuerpo, y **TypeScript no existe en tiempo de ejecución**. La documentación es tajante:

> *"Validate inputs. Treat `FormData`, query parameters, and headers as untrusted."*
>
> *"the argument list to Server Actions (`"use server"`) must always be treated as hostile and the input has to be verified."*

Y el matiz que más vale, porque desmonta la defensa habitual:

> *"Schema validation (zod or similar) only checks the **shape** of the input. A well-formed `Item` object can still refer to a row the caller does not own."*

<mark style="background: #ADCCFFA6;">Validar con `zod` no es autorizar.</mark> Una acción con validación de esquema impecable sigue siendo un [[06 - Introducción a IDOR|IDOR]] si acepta un `id` ajeno, y sigue siendo [[01 - Parameter tampering y mass assignment|mass assignment]] si el objeto que valida incluye `role` o `price`. Prueba: tipo equivocado, array donde va un escalar, campos de más, e identificadores de la otra cuenta de prueba.

## 4. Contra la comprobación de `Origin`

Aquí está el detalle más explotable, y viene documentado. Next.js protege las acciones contra CSRF comparando cabeceras:

> *"As an additional protection, Server Actions in Next.js also compare the Origin header to the Host header (or `X-Forwarded-Host`). If these don't match, the request will be aborted."*

Y la página de configuración precisa el mecanismo — incluida su propia excepción:

> *"Next.js compares the host in the request's `Origin` header with `x-forwarded-host`, or `host` when `x-forwarded-host` is absent. A mismatch is rejected unless the origin host matches an entry in `allowedOrigins`. **Requests without an `Origin` header bypass this comparison**."*

Tres vectores salen de ahí, en orden de probabilidad:

| Vector | Prueba |
| - | - |
| **Sin `Origin`** | Borra la cabecera entera. La documentación dice que la comprobación se salta. Desde un navegador moderno no puedes omitirla en un `fetch` cross-site, pero <mark style="background: #FF5582A6;">sí desde cualquier cliente no-navegador</mark>: un SSRF que llegue a la app, un webhook reflejado, un proxy interno que la reescriba |
| **`X-Forwarded-Host` inyectable** | Si el borde no sanea esa cabecera, el atacante elige con qué se compara el `Origin` — y la comparación pasa siempre. Es la misma primitiva de [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|confusión de cabeceras en el perímetro]] aplicada al nuevo control |
| **`allowedOrigins` demasiado ancho** | Los patrones admiten comodines: `*` casa una etiqueta y `**` una o más. Un `*.ejemplo.com` convierte cualquier [[00 - Fundamentos de Subdomain Takeover\|subdominio tomado]] o cualquier XSS en un subdominio en un origen autorizado para disparar acciones |

> [!warning]+ Por qué esto no es un CSRF cualquiera
> La protección es **una comparación de cabeceras, no un token**. El blog de Next.js lo decía sin rodeos en 2023: *"Server Actions doesn't use CSRF tokens"*. Eso significa que no hay secreto por sesión que el atacante tenga que robar: basta con que la comparación pase. Cualquier cosa que controle `Origin` o `X-Forwarded-Host` —o que elimine el primero— vale como bypass completo, y el impacto es el de la acción, que aquí suele ser escritura de datos. Compáralo con el modelo de [[01 - Fundamentos y defensas de CSRF|tokens CSRF clásicos]], donde el atacante necesita el valor.

# Las acciones "muertas" y el cierre cifrado

Dos mecanismos que conviene entender para no sacar conclusiones falsas.

**Eliminación de código muerto.** La documentación afirma que las acciones sin usar no llegan a producción: *"Unused Server Actions (referenced by their IDs) are removed from client bundle to avoid public access"*, y *"If this action is not used in our application, Next.js will automatically remove this code during `next build` and will not create a public endpoint"*. Pero la **misma sección** dice unas líneas antes: *"even if a Server Action or utility function is not imported elsewhere in your code, it can still be called externally"*, y cierra con *"you should still treat Server Actions as reachable via direct POST requests"*. <mark style="background: #FFB8EBA6;">La documentación se contradice consigo misma en el mismo apartado</mark>; trátalo como lo que es, una optimización de build y no una garantía de seguridad. Si tienes un ID de un build anterior, pruébalo.

**Variables de cierre cifradas.** Si una acción inline captura una variable del ámbito, su valor viaja al cliente, y Next.js lo cifra: *"Next.js automatically encrypts the closed-over variables. A new private key is generated for each action every time a Next.js application is built."* La propia documentación relativiza la garantía — *"We don't recommend relying on encryption alone to prevent sensitive values from being exposed on the client"*— y hay dos puntos de interés:

- El blog de 2023 afirma que los valores pasados con **`.bind()` NO se cifran**. Esa frase **no aparece** en la documentación actual, así que trátala como pista a verificar en el objetivo, no como hecho vigente.
> [!danger]+ `CVE-2026-154808` — la clave de cifrado servida como fichero estático
> [`GHSA-rq6j-fh97-5944`](https://github.com/advisories/GHSA-rq6j-fh97-5944), **high**, CVSS 4.0 de **6.3** (`AV:N/AC:H/AT:N/PR:N/UI:N/VC:H/VI:N/VA:N`), CWE-552, publicado el 2026-12-15. Afecta a `>= 16.0.0, <= 16.5.1` (parche **16.5.2**) y a `>= 15.0.0, <= 15.5.29` (parche **15.5.31**).
>
> La vía es una misconfiguración de despliegue, no un fallo del cifrado: una app **self-hosted** que apunta su `distDir` a un directorio que además se sirve estáticamente —`public/`, típicamente— <mark style="background: #FFB86CA6;">publica sus artefactos de build sin autenticación, y entre ellos la clave de cifrado de Server Actions del App Router</mark>. Con la clave, un atacante no autenticado descifra los valores *bound* que haya capturado y recupera los secretos cerrados sobre acciones inline.
>
> Dos acotaciones del advisory que evitan un falso positivo: el directorio por defecto **`.next` no está afectado**, y recuperar un valor cerrado *"additionally requires the corresponding encrypted bound-action value"* — hace falta haber capturado también el payload cifrado, no basta la clave. El workaround es el que se espera: no poner `distDir` dentro de `public/` ni de ningún directorio servido estáticamente.
>
> En recon se traduce a una comprobación barata: pedir rutas de artefacto de build bajo la raíz estática (`/build-manifest.json`, `/server/app/…`, `/BUILD_ID`) y ver si responden con `200`.

- La clave puede fijarse con `NEXT_SERVER_ACTIONS_ENCRYPTION_KEY` (base64, de 16, 24 o 32 bytes). <mark style="background: #FF5582A6;">Una clave fijada y filtrada —en un `.env` expuesto, en una imagen de contenedor, en el historial de un repositorio— descifra los cierres de todos los builds</mark>, que es justamente lo que la rotación por build estaba evitando. Es un objetivo de búsqueda concreto en [[29 - Recon de JavaScript|recon de JavaScript]] y en secretos de CI.

Dónde encajan estas cuatro pruebas dentro del engagement completo: [[05 - Playbook de frameworks SSR modernos|playbook]], fase 4.

> [!tip]+ Cómo se reporta
> El hallazgo no es "las Server Actions son endpoints públicos" — eso es el diseño, documentado, y te lo cerrarán como *informative*. El hallazgo es **esta acción concreta ejecuta esta operación concreta sin comprobar esta autorización concreta**. El PoC es la petición cruda, sin cookie o con la del rol bajo, y la evidencia es el cambio de estado que provoca: el registro borrado, la invitación creada, el plan cambiado. Con eso es un control de acceso roto de severidad normal, no una curiosidad de framework.

## Fuentes

- [GHSA-rq6j-fh97-5944](https://github.com/advisories/GHSA-rq6j-fh97-5944) — `CVE-2026-154808`, la clave de cifrado de Server Actions expuesta por `distDir`. Consultado el 2026-12-24

- Next.js — [Data Security guide](https://nextjs.org/docs/app/guides/data-security): método `POST`, alcanzabilidad directa, comparación `Origin`/`Host`, cifrado de cierres, eliminación de código muerto, rotación de IDs
- Next.js — [Server Actions guide](https://nextjs.org/docs/app/guides/server-actions): *"untrusted entry point"*, render-time gating, validación de entrada, límite de la validación de esquema
- Next.js — [`serverActions` config](https://nextjs.org/docs/app/api-reference/config/next-config-js/serverActions): `allowedOrigins`, comodines, y el bypass sin cabecera `Origin`
- Next.js — [*How to Think About Security in Next.js*](https://nextjs.org/blog/security-nextjs-server-components-actions) (2023-10-23): ausencia de tokens CSRF y `.bind()` sin cifrar; **escrito para Next.js 14, verificar antes de usar**
- Todas consultadas el 2026-12-21
