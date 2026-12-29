---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
  - Tipo/Introduccion
Descripción: "El modelo de ejecución de GraphQL —parseo, validación y resolución campo a campo— y por qué cada una de sus tres fases produce una clase de bug distinta"
Fecha de actualización: 2026-12-29
Nota previa: ""
Nota siguiente: "[[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]"
Area: "[[GraphQL.base|GraphQL]]"
---

<mark style="background: #ADCCFFA6;">`GraphQL` es un lenguaje de consulta y un motor de ejecución para APIs</mark>, no un formato de datos ni un protocolo de red. El cliente manda un **documento** que describe qué campos quiere; el servidor lo parsea, lo valida contra un **esquema tipado** y resuelve cada campo invocando una función. Esa última frase contiene toda la seguridad de GraphQL: <mark style="background: #8000E1A6;">el control de acceso vive en cada función resolvedora, y el esquema no sabe nada de él</mark>.

Para el atacante la diferencia estructural frente a [[00 - Introducción a las API Attacks|REST]] es que <mark style="background: #FFB86CA6;">toda la API vive en un único endpoint</mark> (`/graphql`, `/api/graphql`, `/v1/graphql`) y en un único método. Las reglas de WAF, de gateway y de rate-limit que se escriben por URL y por verbo —el 90 % de las que existen— dejan de discriminar: todas las operaciones, la pública y la administrativa, entran por la misma puerta con el mismo `POST`.

# El pipeline de ejecución

Entender las tres fases no es teoría: <mark style="background: #FFB8EBA6;">cada fase falla de una forma distinta y produce un mensaje de error distinto</mark>, y eso es lo que convierte a GraphQL en una API extraordinariamente locuaz.

```mermaid
flowchart LR
    A["Documento<br>(texto)"] -->|1. Parse| B["AST"]
    B -->|2. Validate| C["Operación válida<br>contra el esquema"]
    C -->|3. Execute| D["Resolvers<br>campo a campo"]
    D --> E["Respuesta JSON<br>(data + errors)"]
    B -.->|error de sintaxis| X1["400 · 'Syntax Error'"]
    C -.->|campo inexistente| X2["422 · 'Did you mean…?'"]
    D -.->|excepción| X3["200 + errors[]"]
```

1. **Parse** — el texto se convierte en AST. Un fallo aquí es sintáctico y el servidor responde sin haber mirado el esquema. Es la fase que explotan los ataques de **tokens** y de longitud: un documento de 100.000 tokens consume CPU en el lexer *antes* de que ninguna defensa semántica pueda opinar.
2. **Validate** — el AST se comprueba contra el esquema: ¿existe ese campo?, ¿ese argumento es del tipo correcto?, ¿la profundidad es legal? Aquí nacen las **field suggestions** (*"Did you mean 'password'?"*), que son literalmente el validador diciéndote cómo se llama el campo que has fallado por una letra. También aquí actúan los límites de profundidad, coste y alias.
3. **Execute** — se recorre el árbol de selección y por cada campo se llama a su **resolver**. <mark style="background: #FF5582A6;">Los errores de esta fase llegan con HTTP 200 y el payload parcial</mark>: `data` con lo que sí se resolvió y `errors` con lo que explotó. De ahí salen los stack traces, los errores de driver SQL y los mensajes de autorización que delatan qué existe.

> [!important]+ La consecuencia operativa
> Un error de parseo te dice que el servidor **no** llegó a validar; un error de validación te dice que **sí** validó y el campo no existe (o no con ese nombre); un error de ejecución te dice que el campo **existe, pasó la validación y el resolver falló**. Esa escalera es el oráculo que permite reconstruir un esquema entero con la introspección desactivada ([[03 - Reconstruir el esquema sin introspección]]).

# El esquema y el sistema de tipos

El esquema es un contrato en `SDL` (Schema Definition Language). Lo que importa de cada construcción, desde el punto de vista ofensivo:

| Construcción | Qué es | Interés ofensivo |
| - | - | - |
| `type` | Objeto con campos | Cada campo es un resolver → un punto de authz que puede faltar |
| `input` | Tipo de entrada de mutations | Sus `inputFields` son el catálogo de **mass assignment** |
| `interface` / `union` | Polimorfismo | `... on Tipo` permite alcanzar tipos que la query raíz no nombra |
| `enum` | Valores cerrados | Enumera roles y estados sin tocar datos (`ADMIN`, `PENDING_PAYMENT`) |
| `scalar` | Tipo hoja (`Int`, `String`, custom) | Los **escalares custom** (`JSON`, `Upload`) suelen no validar nada |
| `directive` | Anotación (`@skip`, `@include`, `@deprecated`) | Superficie de **directive overloading** y de authz declarativa (`@auth`) |
| `!` y `[]` | No-nulo y lista | `!` propaga el error hacia arriba: un campo no-nulo que falla **anula la rama entera** |

Esa última regla —la propagación de nulos— es un detalle del spec que se usa como oráculo: si pedir un campo prohibido anula toda la rama en vez de devolver `null` en ese campo, el campo está declarado `!` y su resolver lanzó.

## Tipos raíz

```graphql
schema {
  query: Query
  mutation: Mutation
  subscription: Subscription
}
```

Los tres son tipos normales; lo único especial es que son los puntos de entrada. <mark style="background: #FFB8EBA6;">Un esquema puede renombrarlos</mark> (`query: RootQuery`), y por eso el recon pregunta primero `__schema { queryType { name } mutationType { name } }` en vez de asumir los nombres.

# Resolvers — donde vive (o falta) la autorización

Un resolver es una función por campo con la firma `(parent, args, context, info)`. El `context` lleva la identidad del usuario; `args` lleva la entrada del cliente. <mark style="background: #ADCCFFA6;">GraphQL no impone ninguna comprobación: si el resolver de `User.password` devuelve el hash, el hash sale</mark>.

Dos consecuencias que explican casi todos los hallazgos del área:

- **La autorización es por campo, no por operación.** Proteger la query `user` no protege `post { author { email } }`, porque `Post.author` es otro resolver y `User.email` es otro más. El atacante no ataca la query raíz: recorre las **relaciones** hasta encontrar el resolver que nadie revisó ([[05 - BOLA e IDOR en GraphQL]]).
- **El problema N+1 y su parche.** Resolver 100 posts con su autor dispara 1 consulta de posts + 100 de autores. La solución estándar es `DataLoader`, que agrupa las claves de una misma tick del event loop en una sola consulta batch. Importa ofensivamente por dos motivos: <mark style="background: #FFB86CA6;">si no hay DataLoader, la amplificación de una query anidada es brutal</mark> ([[07 - Abuso de coste - aliasing, batching y DoS]]); y si lo hay, el cacheo por petición puede **saltarse comprobaciones de autorización** que el resolver haría por clave.

# Documentos, operaciones y las piezas que se abusan

Un documento puede contener varias operaciones y fragmentos. El cliente elige cuál ejecutar con `operationName`.

```graphql
query VerPerfil($nombre: String!) {
  u1: user(username: $nombre) { ...datosUsuario }
  u2: user(username: "admin")  { ...datosUsuario }
}

fragment datosUsuario on UserObject {
  id
  username
  role
}
```

Tres piezas de esa query son herramientas ofensivas por sí mismas:

- **Alias** (`u1:`, `u2:`) — repetir el mismo campo N veces en una sola operación. Es el multiplicador universal: enumeración masiva, bypass de rate-limit y DoS. No se puede desactivar sin romper clientes legítimos.
- **Fragmentos** — reutilizan selecciones; encadenados o recursivos sirven para inflar el documento y para **esconder la profundidad real** de validadores que no aplanan fragmentos (`flattenFragments: false` es el valor por defecto de GraphQL Armor).
- **Variables** — separan el valor del documento. Ofensivamente son un arma de doble filo: unifican el documento (bueno para evadir filtros que buscan literales), pero algunos motores **coercionan tipos** antes de llegar al resolver y eso puede neutralizar un payload de inyección que sí funciona como literal ([[06 - Inyecciones a través de GraphQL]]).

> [!warning]+ La tercera operación no viaja por HTTP
> `subscription` recibe un flujo de eventos y **no** se sirve por `POST /graphql`: va sobre **WebSocket**, normalmente con el subprotocolo `graphql-transport-ws`. <mark style="background: #FF5582A6;">Los controles del endpoint HTTP no se aplican a ese transporte</mark>: límite de profundidad, *cost analysis*, rate limiting, persisted queries y hasta la desactivación de la introspección suelen vivir en el middleware del `POST`, y la ruta WebSocket entra por otro lado. Una consulta que `POST /graphql` rechaza puede pasar limpia por `subscribe`. Protocolo, códigos de cierre y método de prueba en [[06 - Frameworks sobre WebSocket - socket.io, SignalR y graphql-ws|frameworks sobre WebSocket]]. Busca siempre un `ws://…/graphql` o `/subscriptions` junto al HTTP y **repite contra él todo lo que el HTTP te bloqueó**.

# El ecosistema que te vas a encontrar

El motor determina qué defensas trae de fábrica y qué errores emite, así que el fingerprint es el primer paso real del recon ([[02 - Introspección y fuga de esquema]]).

| Motor | Lenguaje | Nota |
| - | - | - |
| `graphql-js` | JS | La implementación de referencia (**v17.1.0**, 2026-11-04), primer major en cinco años. Casi todo lo JS la lleva debajo |
| Apollo Server | JS | El dominante. Major actual **v6.0.1** (2026-12-17), con **v5.5.5** aún mantenida. Trae `csrfPrevention` y batching **desactivado** por defecto |
| GraphQL Yoga / Envelop | JS | Stack de The Guild; es donde se enchufa `graphql-armor` |
| Hasura | Haskell | Genera la API desde Postgres. Se audita por **configuración**, no por código ([[10 - Hasura y el GraphQL gestionado]]) |
| Graphene / Strawberry | Python | Errores muy verbosos por defecto |
| graphql-ruby | Ruby | Shopify, GitHub. Trae `max_depth`/`max_complexity` idiomáticos |
| Apollo Federation | — | Supergrafo de subgrafos; añade `_service` y `_entities` ([[04 - Apollo Federation y subgrafos]]) |

# Por qué sigue siendo un objetivo rentable

- **Introspección**: la API describe su propio esquema → el mapa de ataque completo, gratis.
- **Authz por campo**: cada campo necesita su control; basta uno olvidado.
- **Endpoint y verbo únicos**: el WAF perimetral y el gateway no discriminan operaciones.
- **Alias y batching**: multiplican cualquier operación sensible dentro de una sola petición HTTP.
- **Las inyecciones clásicas siguen vivas**: GraphQL solo cambia el envoltorio del argumento que llega al `SELECT`.

El recorrido empieza por el transporte, porque es lo que determina qué puedes mandar y qué te van a contestar: [[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]].

## Fuentes

- [GraphQL Specification (October 2021)](https://spec.graphql.org/October2021/) — sistema de tipos, propagación de nulos, operaciones raíz
- [graphql.org — Learn](https://graphql.org/learn/) y [DataLoader](https://github.com/graphql/dataloader) — resolvers y N+1
- Versiones verificadas contra la API de GitHub el 2026-12-23: [`graphql-js` v17.1.0](https://github.com/graphql/graphql-js/releases) · `@apollo/server` **v6.0.0 el 2026-12-10 y v6.0.1 el 2026-12-17**, ambas GA, con v5.5.5 publicada el 2026-12-18 como mantenimiento de la rama 5 ([releases](https://github.com/apollographql/apollo-server/releases) y [CHANGELOG](https://github.com/apollographql/apollo-server/blob/main/packages/server/CHANGELOG.md)). Apollo Server 6 **exige** `graphql-js` v17 y Node ≥ 22.18, y solo se publica como ESM
- Defaults de validación: [GraphQL Armor](https://escape.tech/graphql-armor/docs/getting-started) (`flattenFragments: false`)
- PortSwigger — [GraphQL API vulnerabilities](https://portswigger.net/web-security/graphql)
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)

> [!info]+ El procedimiento completo
> El procedimiento de ataque, desde la introspección hasta el abuso de resolvers, está en [[14 - Playbook de GraphQL]].
