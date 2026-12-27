---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
Descripción: "En un supergrafo la autorización la aplica el router, no los subgrafos: alcanzar un subgrafo directamente entrega el SDL completo y el fetch de entidades por clave"
Fecha de actualización: 2026-12-23
Nota previa: "[[03 - Reconstruir el esquema sin introspección]]"
Nota siguiente: "[[05 - BOLA e IDOR en GraphQL]]"
Area: "[[GraphQL.base|GraphQL]]"
---

<mark style="background: #ADCCFFA6;">Apollo Federation compone un único esquema público (el *supergrafo*) a partir de varios servicios GraphQL independientes (*subgrafos*)</mark>. El cliente habla con un **router**, que parsea la operación, construye un plan de consulta y hace peticiones HTTP a los subgrafos que correspondan, uniendo los resultados. Es la arquitectura por defecto del GraphQL corporativo desde 2022, y <mark style="background: #FFB86CA6;">mueve el perímetro de seguridad a un sitio que casi nadie audita</mark>.

```mermaid
flowchart LR
    C["Cliente"] -->|"POST /graphql"| R["Router<br>(authz, rate-limit,<br>persisted queries)"]
    R -->|"query plan"| S1["Subgrafo Users<br>:4001"]
    R --> S2["Subgrafo Orders<br>:4002"]
    R --> S3["Subgrafo Payments<br>:4003"]
    A(["Atacante"]) -.->|"acceso directo"| S1
    A -.-> S3
```

La línea punteada es el hallazgo. Todo lo que el router aporta —autorización, límites de coste, lista blanca de operaciones— **deja de existir** si puedes hablar con un subgrafo directamente.

# El esquema ampliado que define la spec

La spec de subgrafos obliga a cada subgrafo a exponer dos campos y varios tipos que el supergrafo público **no tiene**:

```graphql
extend type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

type _Service { sdl: String! }
scalar _Any
scalar FieldSet
directive @key(fields: FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE
```

- **`_service.sdl`** — *"This object type must have an `sdl: String!` field, which returns the SDL of the subgraph schema as a string"*. El esquema entero, en texto.
- **`_entities(representations:)`** — el punto de entrada por el que el router *"uses this entry point to directly fetch fields of entity objects"*. Recibe una lista de **representaciones**: objetos con `__typename` y los campos de la `@key` de la entidad.
- **`@key`** — declara qué campos identifican a una entidad entre subgrafos (`@key(fields: "id")`). Es, literalmente, el catálogo de claves primarias de la arquitectura.

> [!danger]+ El dato que invalida la defensa estándar
> La spec de Apollo lo dice sin rodeos: <mark style="background: #FF5582A6;">*"If a subgraph server 'disables introspection', the enhanced introspection query is still available"*</mark>. Es decir, `{ _service { sdl } }` devuelve el esquema completo **aunque la introspección esté desactivada**, porque el router lo necesita para componer. Toda la sección de "mitigaciones" que se apoya en apagar la introspección no aplica a un subgrafo. La propia spec reconoce el riesgo: *"The `_service` field is not included in the composed supergraph schema. For security reasons, it's intended solely for use by the graph router."* — "intended for" no es un control; es una expectativa de despliegue.

# Paso 1: averiguar si hay federación, y dónde

Contra el endpoint público, cuatro señales:

```graphql
{ _service { sdl } }
```

| Respuesta | Lectura |
| - | - |
| SDL completo | <mark style="background: #FF5582A6;">Estás hablando con un subgrafo, no con el router</mark>. Hallazgo directo |
| `Cannot query field "_service" on type "Query"` | Es el router (no expone `_service`) o no hay federación |
| Error de autorización | Hay federación y el campo está protegido en esa capa |

Si el endpoint público es el router, el trabajo pasa a **localizar los subgrafos**:

- **Los errores del router los nombran.** Cuando un subgrafo falla, el router propaga un error cuyas `extensions` incluyen el nombre del servicio (`"serviceName": "users"`). Provoca errores a propósito —tipos mal coercionados, campos no-nulos que fallan— y recoge los nombres.
- **El nombre es la pista del DNS y del cluster.** Un subgrafo `users` suele vivir en `users.<namespace>.svc.cluster.local:4001`, `users-api.internal`, o en un subdominio `users-graph.target.com`. Enumeración de subdominios y de hosts virtuales ([[05 - Enumeración de subdominios|recon]]).
- **Puertos 4000-4010** en cualquier host interno alcanzable: es la convención de Apollo y nadie la cambia.
- **Vía [[07 - Server-Side Request Forgery (API7)|SSRF]]**: si tienes un SSRF en cualquier punto de la infraestructura, los subgrafos son el objetivo ideal — hablan GraphQL plano, sin autenticación, en la red interna.
- **El plan de consulta, si lo expone el router**: `{"extensions": {"queryPlan": …}}` o la cabecera `Apollo-Query-Plan-Experimental` revelan la topología entera, nombres de subgrafo incluidos.

# Paso 2: el SDL, y lo que el supergrafo escondía

Con el SDL del subgrafo tienes más de lo que la introspección del router daría, porque <mark style="background: #8000E1A6;">el supergrafo es un subconjunto filtrado del conjunto de subgrafos</mark>:

- Campos marcados **`@inaccessible`**, que se omiten del supergrafo público pero **siguen existiendo y resolviendo** en el subgrafo. Es la definición del campo "oculto".
- Las anotaciones de autorización (`@authenticated`, `@requiresScopes(scopes:)`, `@policy`) **con sus valores**: el SDL te entrega el modelo de permisos y los nombres exactos de los scopes OAuth que la organización usa.
- Las `@key` de cada entidad: qué campo identifica a cada objeto, que es lo que necesitas para el paso 3.

# Paso 3: `_entities`, o cómo saltarse la autorización del router

Aquí está el núcleo. La documentación de Apollo es explícita sobre **dónde** se aplican las directivas de autorización:

> *"Only the GraphOS Router supports authorization directives"* · *"If the request is unauthenticated, the router removes `@authenticated` fields before planning the query"* · *"Depending on the scopes present on the request, the router filters out unauthorized fields and types."*

El router **filtra el plan**. El subgrafo ejecuta lo que le mandan. Y `@apollo/gateway` —el gateway anterior al GraphOS Router, todavía desplegado en mucha arquitectura— *"does **not**"* soportar siquiera esas directivas.

Con eso, un subgrafo alcanzable entrega sus entidades por clave:

```graphql
query {
  _entities(representations: [
    {"__typename": "User", "id": "1"},
    {"__typename": "User", "id": "2"},
    {"__typename": "User", "id": "3"}
  ]) {
    ... on User { id email role passwordHash }
  }
}
```

Las únicas comprobaciones que la spec exige sobre cada representación son **estructurales**: que lleve `__typename` y que contenga todos los campos de la `@key`. <mark style="background: #FF5582A6;">No hay ninguna comprobación de identidad definida en el camino `_entities`</mark> (inferencia respaldada por la spec, que no define ninguna, y por la doc del router, que sitúa la autorización en el router). El resultado es un BOLA a nivel de arquitectura: enumeración masiva de cualquier entidad del dominio, con el agravante de que `representations` es una **lista**, así que un único documento saca miles de objetos sin alias ni batching.

> [!warning]+ La cabecera que el router inyecta
> Muchos despliegues pasan la identidad del usuario del router al subgrafo en **cabeceras** (`x-user-id`, `x-user-roles`, un JWT ya validado). El subgrafo confía en ellas porque "solo el router puede llamarme". Si llegas al subgrafo, <mark style="background: #FFB86CA6;">las pones tú</mark>: `-H 'x-user-roles: admin'`. Antes de asumir el nombre de la cabecera, búscalo en el SDL (algunos subgrafos lo declaran en directivas) o en la configuración del router si la encuentras; si no, prueba el repertorio habitual. Es el mismo patrón de confianza en el upstream que explotan los [[12 - API gateways, BFF y el perímetro de la API|bypass de gateway]].

# Paso 4: confusión de tipos en las representaciones

`_Any` es un escalar: el subgrafo valida la representación *"by matching its `__typename` and `@key` fields against entities defined in the subgraph schema"*. Dos abusos que salen de ahí:

- **Declarar un `__typename` distinto** del tipo al que pertenece la clave, buscando resolvers que confíen en la clave sin revalidar el tipo.
- **Tipos de clave laxos**: si la `@key` es un `String`, se puede probar inyección en ella — el resolver de entidades suele terminar en un `WHERE id = …` ([[06 - Inyecciones a través de GraphQL]]).

# Defensa

| Capa | Control |
| - | - |
| Red | Los subgrafos **no se exponen**: solo el router los alcanza (mTLS, mesh, o network policy). Es el control principal, y el único que cierra `_service` y `_entities` a la vez |
| Subgrafo | Autenticación propia del canal router→subgrafo (secreto compartido o mTLS) y authz **propia**, sin delegar en el router |
| Router | Autorización declarativa con GraphOS Router (no `@apollo/gateway`), `authorization.directives.enabled: true` |
| Esquema | No tratar `@inaccessible` como un control de seguridad: oculta, no protege |

> [!info]+ Un detalle que se escapa
> La documentación señala que las directivas de autorización **no afectan a la introspección**: el esquema sigue mostrando campos que el usuario no puede consultar. Para el atacante es confirmación de que el mapa es completo aunque la ejecución esté restringida; para el defensor, un motivo más para apagar la introspección en el router.

Siguiente: cómo se materializa la autorización rota a nivel de objeto, federación aparte — [[05 - BOLA e IDOR en GraphQL]].

## Fuentes

- [Apollo — Subgraph specification](https://www.apollographql.com/docs/federation/subgraph-spec): definición de `_service`, `_entities`, `_Any`, `FieldSet`, `@key`; *"If a subgraph server 'disables introspection', the enhanced introspection query is still available"*; *"For security reasons, it's intended solely for use by the graph router"* — consultada el 2026-12-23
- [Apollo — Authorization directives (GraphOS Router)](https://www.apollographql.com/docs/graphos/routing/security/authorization): *"Only the GraphOS Router supports authorization directives"*, filtrado de campos antes del plan, y que las directivas no afectan a la introspección — consultada el 2026-12-23
- [Apollo — Subgraphs overview](https://www.apollographql.com/docs/federation/building-supergraphs/subgraphs-overview): el router como *"single entry point"*
