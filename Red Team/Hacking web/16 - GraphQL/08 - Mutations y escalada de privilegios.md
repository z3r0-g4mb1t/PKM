---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
Descripción: "La superficie de escritura: cómo el catálogo de inputFields convierte el mass assignment en un ejercicio de lectura, y qué mutations revisar siempre en un esquema nuevo"
Fecha de actualización: 2026-12-23
Nota previa: "[[07 - Abuso de coste - aliasing, batching y DoS]]"
Nota siguiente: "[[09 - CSRF y confusión de content-type en GraphQL]]"
Area: "[[GraphQL.base|GraphQL]]"
---

Las <mark style="background: #ADCCFFA6;">**mutations** son las operaciones que modifican estado</mark>: el equivalente a los `POST`/`PUT`/`PATCH`/`DELETE` de REST. Y es el área donde GraphQL le regala más al atacante, porque <mark style="background: #FFB86CA6;">la introspección no solo dice qué mutations existen: dice exactamente qué campos acepta cada una</mark>. El *mass assignment*, que en REST es adivinar nombres de parámetros, aquí es leer una lista.

# Dos reglas de ejecución que hay que tener claras

Antes de atacar, dos matices del spec que cambian cómo se comportan los ataques:

1. **Solo el nivel raíz es serial.** El spec (§6.3) obliga a ejecutar en serie las selecciones del **primer** nivel de una mutation, para que los efectos sean predecibles. Todo lo que cuelga por debajo se ejecuta como una query normal, en paralelo. Consecuencia: `mutation { a: transfer(...) b: transfer(...) }` se ejecuta `a` y luego `b`; pero los sub-campos de cada una, no.
2. **Un error en la selección de respuesta no revierte el efecto.** Si la mutation commitea y luego falla al resolver un campo del payload de respuesta, <mark style="background: #FFB8EBA6;">el cambio ya está hecho</mark>. Un `errors[]` en la respuesta de una mutation **no** significa que no pasara nada — hay que verificar el estado con una query aparte. Es el error de lectura que más veces hace descartar un hallazgo real.

# El catálogo: `inputFields`

El flujo de enumeración, en dos peticiones. Primero las mutations y sus argumentos:

```graphql
{
  __schema {
    mutationType {
      fields {
        name
        description
        args { name defaultValue type { name kind ofType { name kind } } }
      }
    }
  }
}
```

Y después, por cada tipo de entrada que aparezca, sus campos:

```graphql
{
  __type(name: "RegisterUserInput") {
    inputFields { name description defaultValue type { name kind ofType { name kind } } }
  }
}
```

Lo que se lee en esa salida:

- **`name`** — el campo. Si aparece `role`, `isAdmin`, `verified`, `balance`, `price`, `discount`, `tenantId`, `ownerId` o `permissions`, para y pruébalo: <mark style="background: #FF5582A6;">un campo de privilegio bajo control del cliente es el hallazgo en sí</mark>.
- **`type.kind`** — `NON_NULL` marca los obligatorios; el resto son opcionales y **se pueden mandar aunque el formulario no los tenga**. Ese es el núcleo del mass assignment.
- **`defaultValue`** — qué pone el servidor si no mandas nada. Un `defaultValue: "user"` en `role` confirma que el campo se persiste tal cual viene.
- **`description`** — el comentario del desarrollador. Es donde aparecen los *"only for internal use"* que señalan exactamente qué probar.

> [!example]+ Del catálogo a la escalada, en una petición
> Si `RegisterUserInput` acepta `role` y el enum `Role` (o la tabla de usuarios) contiene `admin`, el registro público se convierte en creación de administradores:
> ```graphql
> mutation {
>   registerUser(input: {
>     username: "pt-adm",
>     password: "5f4dcc3b5aa765d61d8327deb882cf99",
>     role: "admin"
>   }) { user { username role } }
> }
> ```
> El `password` va como hash porque la app lo espera así (`echo -n 'password' | md5sum`); ese detalle se descubre mirando la mutation de login o el valor que devuelve un `GET` del propio usuario. Pedir `role` en el payload de respuesta es lo que confirma la escalada sin tener que volver a consultar.

# Las mutations que hay que revisar siempre

Ante un esquema nuevo, este es el barrido que da resultados. No es una lista de nombres: es una lista de **efectos**, porque los nombres cambian y el efecto no.

| Efecto | Nombres típicos | Qué probar |
| - | - | - |
| Crear identidad | `registerUser`, `signUp`, `createAccount` | Campos de privilegio (`role`, `isStaff`); creación sin autenticar |
| Modificar identidad ajena | `updateUser`, `updateProfile`, `changeEmail` | [[05 - BOLA e IDOR en GraphQL\|IDOR]]: identificador de otro usuario → cambio de email → reset → ATO |
| Credenciales | `setPassword`, `resetPassword`, `confirmReset` | Reset sin token, token reutilizable, cambio sin contraseña actual |
| Pertenencia | `inviteUser`, `addMember`, `transferOwnership` | Cruce de tenant: invitarte a una organización ajena ([[11b - Aislamiento multi-tenant e IDOR en SaaS]]) |
| Persistencia | `createApiKey`, `createToken`, `createWebhook` | <mark style="background: #FFB86CA6;">Una API key sobrevive al cambio de contraseña</mark>: es persistencia |
| Suplantación | `impersonate`, `assumeUser`, `loginAs` | Mutations de soporte interno que viven en el esquema público |
| Dinero | `refund`, `applyCoupon`, `adjustBalance`, `placeOrder` | Valores negativos, decimales, moneda distinta, [[05 - Lógica de pagos y pasarelas\|lógica de pagos]] |
| Destrucción | `deleteX`, `archiveX`, `revokeX` | Authz y, sobre todo, **confirmación de que ocurrió** antes de volver a probar |
| Ficheros | `uploadFile`, `setAvatar` | [[00 - Introducción a los File Upload Attacks\|File upload]] vía `multipart` o URL |

> [!danger]+ Las mutations destructivas no se prueban a ciegas
> `deleteOrganization` en un entorno de producción borra datos de un cliente real. Antes de invocar cualquier mutation con efecto destructivo: confirma que el alcance lo permite por escrito, usa **tus propios objetos** (una organización que hayas creado tú), y si lo que quieres demostrar es la falta de autorización, prueba primero con un identificador **inexistente** — <mark style="background: #FF5582A6;">un `404` frente a un `403` ya demuestra el fallo de authz sin destruir nada</mark>.

# Mutations sin autenticar

El subconjunto más rentable. `registerUser`, `requestPasswordReset`, `submitFeedback`, `subscribeNewsletter`, `contactSupport` tienen que ser accesibles sin sesión, y por eso acumulan menos controles: sin rate-limit, sin validación de entrada, y con frecuencia con los mismos `inputFields` que la versión autenticada.

Cómo enumerarlas: lanza cada mutation **sin** la cabecera `Authorization` y clasifica la respuesta. Un error de validación de argumentos (`422`) significa que el resolver te atendió — es decir, que no hay control de autenticación delante; un error de autorización significa que sí lo hay. <mark style="background: #8000E1A6;">La diferencia entre "no autenticado" y "argumento inválido" es el mapa de la superficie anónima</mark>.

Combinado con alias ([[07 - Abuso de coste - aliasing, batching y DoS]]), una mutation sin autenticar y sin rate-limit se convierte en registro masivo, abuso de cupones de bienvenida o inundación de SMS/emails con coste real para el negocio.

# Encadenamientos que suben la severidad

Un mass assignment aislado suele triagearse como "medio". Las cadenas lo cambian:

```mermaid
flowchart LR
    A["inputFields revela<br>campo de privilegio"] --> B["Mass assignment:<br>role = admin"]
    B --> C["Acceso a mutations<br>administrativas"]
    C --> D["createApiKey<br>(persistencia)"]
    A2["updateUser sin authz<br>(IDOR de escritura)"] --> E["Cambiar email<br>de la víctima"]
    E --> F["requestPasswordReset"]
    F --> G[("Account takeover")]
```

- **Mass assignment → acceso administrativo → persistencia.** Crear una API key o un webhook como admin sobrevive a la rotación de credenciales y es lo que convierte el hallazgo en crítico.
- **IDOR de escritura → cambio de email → reset → ATO.** El camino más corto a un *account takeover* completo ([[11 - Encadenamiento de IDOR]]).
- **Mutation + [[00 - Fundamentos de Race Conditions (TOCTOU)|race condition]].** Las mutations del mismo documento son seriales, pero **varias peticiones HTTP simultáneas no lo son**: ahí es donde se duplican reembolsos y se gastan dos veces el mismo cupón. Turbo Intruder o `h2` con *single-packet attack*.
- **`uploadFile` + `fileURI` reescribible.** Si existe una mutation que fija una ruta y otra que la lee, tienes lectura arbitraria de ficheros — es literalmente la cadena del [[07 - Server-Side Request Forgery (API7)|SSRF por mass assignment]].

# Prevención

- **DTO de entrada explícito**: un tipo `input` que contenga **solo** los campos que ese rol puede modificar. Nunca hacer binding del input al modelo de dominio.
- **Autorización por mutation y por campo de entrada**: no basta con "¿puede llamar a `updateUser`?"; hay que validar "¿puede modificar **este** usuario?" y "¿puede tocar **este** campo?".
- Los campos de privilegio (`role`, `balance`, `verified`) se fijan **en el servidor**, nunca se leen del input, ni aunque el resolver "ya compruebe el rol".
- Verificación de estado tras el commit y **auditoría** de toda mutation con efecto sobre identidad o dinero.

Siguiente: cuándo una mutation se puede disparar desde el navegador de la víctima — [[09 - CSRF y confusión de content-type en GraphQL]].

## Fuentes

- [GraphQL Specification — §6.3 Executing Operations](https://spec.graphql.org/October2021/#sec-Normal-and-Serial-Execution) (ejecución serial del nivel raíz de las mutations) y [§3.10 Input Objects](https://spec.graphql.org/October2021/#sec-Input-Objects)
- OWASP — [API3:2023 BOPLA / Mass Assignment](https://owasp.org/API-Security/editions/2023/en/0xa3-broken-object-property-level-authorization/) · [GraphQL Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html)
- PortSwigger — [Working with GraphQL mutations](https://portswigger.net/web-security/graphql)
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)
