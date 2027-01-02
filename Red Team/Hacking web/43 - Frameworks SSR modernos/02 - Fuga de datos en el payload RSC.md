---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Frameworks-SSR
  - Information-Disclosure
Descripción: "El objeto de BBDD entero viaja al navegador por pasarlo como prop a un componente de cliente, y las defensas del framework (taint, server-only) tienen agujeros documentados"
Fecha de actualización: 2026-12-21
Nota previa: "[[01 - Server Actions como endpoints públicos]]"
Nota siguiente: "[[03 - Envenenamiento de caché en el Pages Router de Next.js]]"
Area: "[[Frameworks SSR modernos.base|Frameworks SSR modernos]]"
---

La otra mitad del fallo de frontera va en dirección contraria a las [[01 - Server Actions como endpoints públicos|Server Actions]]: no es código de servidor alcanzable desde fuera, es **datos de servidor que cruzan al cliente sin que nadie lo decida**.

El mecanismo es banal, y por eso ocurre tanto. Un componente de servidor consulta la base de datos, obtiene el registro completo y se lo pasa como *prop* a un componente de cliente para que lo pinte. Ese *prop* tiene que llegar al navegador —es lo que significa "componente de cliente"—, así que <mark style="background: #FFB86CA6;">viaja el registro entero, con todas las columnas que la consulta devolvió</mark>: el `passwordHash`, el `stripeCustomerId`, el `internalRiskScore`, el `isInternalAccount`, las notas del equipo de soporte.

La documentación de Next.js lo ilustra con un comentario en su propio ejemplo de código que no deja lugar a dudas:

> [!quote]+ Verbatim, del ejemplo oficial
> *"**EXPOSED**: This exposes all the fields in userData to the client because we are passing the data from the Server Component to the Client."*
>
> Y sobre el valor de retorno de las acciones: *"Server Action return values are serialized and sent to the client. Only return what the UI needs, not raw database records."*
>
> — Next.js, [Data Security guide](https://nextjs.org/docs/app/guides/data-security), consultada el 2026-12-21

<mark style="background: #ADCCFFA6;">Son dos superficies distintas con la misma causa</mark>: lo que se pasa como *prop* al renderizar, y lo que una acción devuelve. Las dos hay que mirarlas.

# Dónde se mira

El dato no está en una respuesta JSON de API, que es donde la metodología clásica busca sobre-exposición. Está **en el propio HTML de la página** y en las respuestas de navegación del cliente, dentro de la estructura serializada que el framework usa para transmitir el árbol de componentes.

Esto es lo que lo hace fácil de pasar por alto y fácil de encontrar una vez sabes:

1. **`Ctrl+U` en la página renderizada.** El payload está ahí, al final del documento, como una secuencia de fragmentos. No es legible de un vistazo, pero `grep` sí lo lee.
2. **Busca nombres de campo, no valores.** `hash`, `secret`, `token`, `salt`, `_id`, `createdBy`, `internal`, `admin`, `stripe`, `apiKey`, `ssn`, `dni`, `phone`, `email` cuando la página no muestra el email. Un acierto es un campo que la interfaz no pinta.
3. **Compara lo renderizado con lo transmitido.** La pregunta operativa: *¿hay en el payload algún campo que la UI no usa?* Si el perfil público muestra nombre y avatar pero el payload trae 23 columnas, tienes el hallazgo.
4. **Repite autenticado y con rol bajo.** El payload de una página de equipo vista por un miembro raso suele traer el objeto completo de los demás miembros.
5. **Mira los valores de retorno de las acciones.** Dispara cada acción desde la UI y lee su respuesta en el proxy: ahí es donde aparecen los registros crudos.

> [!tip]+ Por qué este hallazgo se paga bien
> No requiere bypass de nada: la aplicación te lo entrega por diseño a cualquiera que cargue la página. El impacto se mide por el campo concreto — un `passwordHash` es severidad alta, un `email` en una plataforma donde el email es privado es una fuga de PII reportable, un `isAdmin` o un `featureFlags` completo es reconocimiento que te abre el resto del objetivo. Y como el payload cambia por página y por rol, <mark style="background: #FF5582A6;">un objetivo grande suele tener varias instancias del mismo bug</mark>.

# Las defensas del framework, y sus agujeros

Lo valioso aquí no es saber que las defensas existen, sino **dónde dejan de funcionar** — que es lo que determina si en un objetivo que las usa todavía hay bug.

## `server-only`

Un paquete que provoca un **error de compilación** si un módulo de servidor acaba importado desde el entorno de cliente. La documentación: *"This ensures that proprietary code or internal business logic stays on the server by causing a build error if the module is imported in the client environment."*

<mark style="background: #FFB8EBA6;">Su límite es exacto: impide que el **módulo** cruce, no que los **datos** crucen.</mark> Una aplicación con `server-only` en todas sus capas de acceso a datos puede seguir pasando el objeto entero como *prop*. No es una defensa contra esta clase; es una defensa contra importar la BBDD en el bundle.

## El *Data Access Layer* y los DTO

Es la recomendación real de la documentación, y la única que ataca la causa:

> *"For new projects, we recommend creating a dedicated **Data Access Layer (DAL)**"* — que debe *"Only run on the server. Perform authorization checks. Return safe, minimal **Data Transfer Objects (DTOs)**."*

Devolver solo los campos que la UI necesita. Donde no hay DAL, el *prop* es el objeto de la ORM y el bug existe. La propia documentación señala que el enfoque alternativo, comprobar en cada componente, *"makes it easier to accidentally expose private data to the client"*.

## Las *taint* APIs, y sus tres fugas

React ofrece dos funciones experimentales que hacen que el framework **lance un error** si un objeto o un valor marcado cruza la frontera. Se habilitan con `experimental: { taint: true }` en `next.config.js`:

| API | Qué marca |
| - | - |
| `experimental_taintObjectReference(message, obj)` | Un objeto entero. Leer sus campos sueltos sigue permitido |
| `experimental_taintUniqueValue(message, obj, value)` | Un valor concreto, p. ej. un token |

Activar el flag <mark style="background: #ADCCFFA6;">también marca `process.env`, de modo que no pueda pasarse entero a un componente de cliente</mark>. Suena a cierre completo. No lo es, y la documentación enumera sus propios agujeros:

> *"Tainting can only keep track of objects by reference. **Copying an object creates an untainted version**, which loses all guarantees given by the API. You'll need to taint the copy."*
>
> *"Tainting cannot keep track of **data derived** from a tainted value. You also need to taint the derived value."*
>
> *"The built-in `process.env` taint applies to the **object reference only**. Reading individual variables such as `process.env.MY_VAR` and passing the resulting string to a Client Component is unaffected, as is passing a copy like `{ ...process.env }`."*

<mark style="background: #8000E1A6;">Traducido a qué buscar en el objetivo</mark>: un `{...user}`, un `JSON.parse(JSON.stringify(user))`, un `structuredClone`, un `.map()` que construya objetos nuevos o una plantilla de texto que interpole el token — cada uno de esos pasos produce un valor **sin marcar** a partir de uno marcado. Una aplicación que use *taint* y aun así haga un *spread* en algún punto de la cadena vuelve a filtrar, sin que nadie se entere, porque no salta ningún error. El `{ ...process.env }` está explícitamente documentado como no cubierto.

La documentación añade dos avisos que conviene citar al reportar:

> *"Do not rely on the taint API as your only mechanism to prevent exposing sensitive data to the client."*
>
> *"This feature is currently experimental and subject to change, it's not recommended for production."*

> [!info]+ Lo que la documentación no dice, y por qué lo digo igual
> Las páginas oficiales **no** afirman en ningún punto que el payload del árbol de componentes sea inspeccionable en el navegador. No cito eso como afirmación suya: es una observación del lado del atacante, comprobable en treinta segundos con `Ctrl+U` o con el historial del proxy sobre cualquier aplicación de este tipo. La distinción importa al redactar un reporte — el fundamento es la observación reproducible, y las citas de arriba respaldan la parte del modelo de confianza, no la de la visibilidad.

El barrido del payload como fase del procedimiento: [[05 - Playbook de frameworks SSR modernos|playbook]], fase 5.

> [!warning]+ Bloqueado por defecto, y lo que no lo está
> Hay una cosa que el framework sí impide solo: *"Functions and classes are already blocked from being passed to Client Components by default."* O sea que no vas a encontrar una función de servidor serializada en el payload. Lo que sí vas a encontrar son **datos**, que es lo que esta nota caza. Relacionado: [[02 - Introspección y fuga de esquema|information disclosure en GraphQL]] tiene la misma raíz —devolver el objeto completo en lugar de los campos pedidos— y se busca igual.

## Fuentes

- Next.js — [Data Security guide](https://nextjs.org/docs/app/guides/data-security): el comentario `EXPOSED`, el valor de retorno de las acciones, `server-only`, la recomendación de DAL/DTO, el bloqueo de funciones y clases
- Next.js — [`taint` config](https://nextjs.org/docs/app/api-reference/config/next-config-js/taint): las dos APIs, el flag, el marcado de `process.env` y los tres límites citados
- Next.js — [*How to Think About Security in Next.js*](https://nextjs.org/blog/security-nextjs-server-components-actions) (2023-10-23): el protocolo RSC como vía de transferencia al pasar props; **blog, no documentación vigente**
- Todas consultadas el 2026-12-21
