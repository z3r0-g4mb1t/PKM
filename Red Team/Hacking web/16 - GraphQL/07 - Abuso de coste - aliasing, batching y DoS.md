---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
Descripción: "Las siete primitivas de amplificación, en qué fase del pipeline cobra cada una y por qué los alias funcionan donde el batching por array no"
Fecha de actualización: 2026-12-23
Nota previa: "[[06 - Inyecciones a través de GraphQL]]"
Nota siguiente: "[[08 - Mutations y escalada de privilegios]]"
Area: "[[GraphQL.base|GraphQL]]"
---

Agrupar esto bajo "DoS" se queda corto y confunde. Lo que hay es <mark style="background: #ADCCFFA6;">una familia de primitivas que multiplican el trabajo del servidor por operación HTTP</mark>, y esa multiplicación tiene dos usos muy distintos: agotar recursos (DoS, normalmente fuera de alcance) y **saltarse cualquier control que cuente peticiones** (rate-limit, anti-brute-force, 2FA, cupones), que es donde está el dinero en bug bounty.

Lo que determina qué primitiva funciona es **en qué fase del pipeline cobra** ([[00 - Introducción a GraphQL]]): las que cobran en el parser o el validador funcionan aunque la operación sea inválida o estés sin autenticar; las que cobran en ejecución necesitan que la operación pase la validación.

| Primitiva | Fase que paga | Default que la limita |
| - | - | - |
| Tokens / tamaño del documento | Parse | `maxTokens` = 1000 (Armor) |
| Duplicación de campos | Validate | — |
| Sobrecarga de directivas | Validate | `maxDirectives` = 50 (Armor) |
| Fragmentos recursivos | Validate | `maxRecursiveSelections` **desactivado** (Apollo) |
| Anidamiento cíclico | Validate + Execute | `maxDepth` = 6 (Armor) |
| Alias | Execute | `maxAliases` = 15 (Armor) |
| Batching por array | Execute | `allowBatchedHttpRequests` = **false** (Apollo) |

# 1. Alias: el multiplicador universal

Repetir el mismo campo con nombres de respuesta distintos. Es la primitiva que **siempre** está disponible, porque no se puede desactivar sin romper clientes legítimos.

```graphql
query ComprobarCodigos($c: String!) {
  a: isValidDiscount(code: $c) { valid }
  b: isValidDiscount(code: "SAVE20") { valid }
  c: isValidDiscount(code: "SAVE30") { valid }
}
```

Cada alias es una invocación completa del resolver. <mark style="background: #FFB86CA6;">Un rate-limit que cuenta peticiones HTTP ve **una**</mark>, y el servidor ejecuta N. PortSwigger documenta exactamente este caso para la validación de códigos de descuento. Los objetivos de alto valor son siempre los mismos: `login`, `verifyOtp`, `redeemCoupon`, `checkUsername`, `requestPasswordReset`.

Dos detalles de ejecución que importan:

- Los alias de una **`query`** se resuelven **en paralelo**; los de una **`mutation`**, en **serie** y en orden de aparición (lo exige el spec para que los efectos sean predecibles). El bypass de rate-limit funciona igual en ambos casos, pero el throughput no.
- Si `login` está definido como mutation —lo habitual— hay que envolverlo: `mutation { a: login(...) { token } b: login(...) { token } }`.

# 2. Batching por array: la errata que arrastra todo el material

El ejemplo clásico —mil operaciones en un array JSON— <mark style="background: #FF5582A6;">rara vez funciona en 2026</mark>, y conviene saberlo antes de montar el ataque. El array ni siquiera está en la spec de GraphQL-over-HTTP (ver [[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]): es una extensión de implementación. Y en Apollo Server, que es el motor dominante, la opción que lo habilita es `allowBatchedHttpRequests`, cuya documentación dice *"Defaults to `false`"*; con el valor por defecto la respuesta es `Operation batching disabled`.

La sonda son dos peticiones:

```shell-session
$ curl -s -X POST -H 'Content-Type: application/json' \
    -d '[{"query":"{__typename}"},{"query":"{__typename}"}]' https://target/graphql
```

- Dos objetos en un array JSON → batching activo. Úsalo: es más eficiente que los alias porque cada operación es independiente y puede llevar variables distintas.
- `Operation batching disabled` o un error de parseo → **no pierdas tiempo**: pasa a los alias.

> [!warning]+ Lo que esto cambia en un informe
> Reportar "la API permite batching" sin haberlo comprobado es un falso positivo con nombre. Y al revés: si `graphql-cop` marca *Array-based Query Batching* en `[HIGH]`, verifica a mano qué devuelve el servidor — la herramienta comprueba que la petición no falla, no que las N operaciones se ejecutaran.

# 3. Anidamiento cíclico

El esquema casi siempre tiene ciclos: `User.posts → Post.author → User.posts`. Cada vuelta multiplica el número de resolvers a ejecutar, y sin `DataLoader` también el de consultas a la base de datos.

```graphql
{
  posts {
    author { posts { edges { node { author { posts { edges { node { title } } } } } } } }
  }
}
```

Los ciclos se localizan en el grafo de [[02 - Introspección y fuga de esquema|GraphQL Voyager]] de un vistazo, que es para lo que sirve esa herramienta. <mark style="background: #8000E1A6;">El crecimiento es multiplicativo sobre el *fan-out* real de los datos</mark>: con 20 posts por autor, cinco niveles son 20⁵ = 3,2 millones de resoluciones.

El límite estándar es la **profundidad**, y el valor por defecto de GraphQL Armor es `maxDepth: 6`. Dos huecos conocidos de ese control:

- `flattenFragments` está **a `false`** por defecto: la profundidad escondida dentro de fragmentos no siempre cuenta, así que el mismo árbol repartido en fragmentos puede colarse.
- `ignoreIntrospection` está **a `true`** por defecto en `max-depth` y en `cost-limit`: <mark style="background: #FF5582A6;">las consultas de introspección quedan exentas del límite de profundidad y de coste</mark>. La `IntrospectionQuery` completa es, por sí misma, una query profunda y recursiva.

# 4. Duplicación de campos

Pedir el mismo campo cientos de veces **sin** alias:

```graphql
{ user(username:"a") { id id id id id id id id id id … } }
```

Por el spec (§5.3.2, *Field Selection Merging*) los campos con el mismo nombre de respuesta se **fusionan** en la salida, así que la respuesta trae un solo `id`. La trampa está en que, antes de fusionar, el validador tiene que **comprobar que todas esas selecciones son fusionables entre sí**, y ese trabajo crece con el número de repeticiones. Es coste de validación puro: se paga aunque la operación no se ejecute nunca y aunque no estés autenticado. Es lo que `graphql-cop` prueba con 500 repeticiones.

# 5. Sobrecarga de directivas

```graphql
{ __typename @aa @aa @aa @aa @aa @aa @aa @aa @aa @aa … }
```

Las directivas desconocidas producen un error de validación, y las no repetibles otro (§5.7.3, *Directives Are Unique Per Location*) — pero el validador **tiene que recorrerlas todas** para emitir esos errores. Mismo patrón: coste antes de cualquier control de autorización. Armor lo limita con `maxDirectives: 50`.

# 6. Fragmentos recursivos, y la mitigación que viene apagada

El spec prohíbe los ciclos de fragmentos (§5.5.2.2), pero el daño ya se ha hecho si el motor expande antes de detectar el ciclo. La variante que de verdad duele no es cíclica sino **exponencial**: fragmentos que se expanden unos en otros en abanico.

```graphql
query { ...f1 }
fragment f1 on Query { a: __typename ...f2 ...f2 }
fragment f2 on Query { b: __typename ...f3 ...f3 }
fragment f3 on Query { c: __typename ...f4 ...f4 }
```

Diez niveles con dos expansiones cada uno son 2¹⁰ selecciones a partir de un documento de veinte líneas. Apollo Server implementa el contador que lo ataja —la regla `RecursiveSelectionsLimit`, con `DEFAULT_MAX_RECURSIVE_SELECTIONS = 10_000_000`— pero <mark style="background: #FF5582A6;">viene **desactivada**</mark>: solo se aplica si pones `maxRecursiveSelections: true` (o un número). En una auditoría de configuración, esa opción ausente es un hallazgo concreto y citable.

# 7. Coste de ejecución puro: paginación y listas

Lo más aburrido y lo más efectivo: `first: 1000000`, listas sin límite, filtros que fuerzan un `LIKE '%a%'` sobre millones de filas, o campos calculados caros (agregados, exportaciones, generación de PDF). No hace falta ninguna primitiva de GraphQL: basta pedir mucho de una vez. Pruébalo siempre antes que las técnicas exóticas.

# El DoS que no necesita GraphQL: el servidor HTTP de debajo

Las siete primitivas de arriba atacan al motor. Conviene mirar también **la capa de debajo**, porque ahí aparecen fallos que tumban el proceso con una sola petición malformada, sin necesidad de amplificar nada. El caso vigente de diciembre de 2026 es `GHSA-xf7q-mfv9-cvhx` (**severidad alta**, `CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:N/I:N/A:H`, publicado el 2026-12-02, sin CVE):

| Dato | Valor |
| - | - |
| Afectado | `startStandaloneServer` de `@apollo/server/standalone` |
| Versiones | `>= 5.0.0, < 5.5.4` (no afecta a v4, v3 ni v2, todas EOL) |
| Parche | v5.5.4 |
| No afectado | Integraciones como `@as-integrations/express5`, *"generally protected against it"* |

El disparador, según el changelog del parche: *"`startStandaloneServer` could crash the Node process on a request whose target cannot be parsed as a URL; such requests now receive a 400 response"*. <mark style="background: #FF5582A6;">Es un crash del proceso entero, sin autenticación y con una petición malformada</mark> — no un agotamiento de recursos.

Dos lecturas operativas:

- **Como atacante**, `startStandaloneServer` es la señal de que el despliegue no está detrás de un framework ni de un reverse proxy serio. La propia documentación de Apollo dice que *"this function is recommended for prototyping. For production services, we recommend integrating Apollo Server with a more fully-featured web framework such as Express, Koa, or Fastify"*, así que encontrarlo en producción ya vale como hallazgo de configuración, al margen del parche.
- **En un informe**, es el argumento de peso: no hace falta demostrar el crash (y no se debe) para recomendar la migración a una integración real. Basta la versión.

# Cómo se mide el coste (y cómo se defiende)

El control serio no es la profundidad sino el **análisis de coste estático**: asignar un peso a cada campo y rechazar el documento si la suma supera un presupuesto. Los valores por defecto de `graphql-armor` dan la escala real:

| Parámetro | Default | Significado |
| - | - | - |
| `maxCost` | 5000 | Presupuesto por operación |
| `objectCost` | 2 | Coste estático de un objeto |
| `scalarCost` | 1 | Coste estático de un campo escalar |
| `depthCostFactor` | 1.5 | Factor que se aplica por nivel de anidamiento |
| `fragmentRecursionCost` | 1000 | Lo que suma cada expansión recursiva de fragmento |
| `ignoreIntrospection` | `true` | <mark style="background: #FFB8EBA6;">La introspección no computa</mark> |

Con `depthCostFactor: 1.5`, el coste de una rama crece geométricamente con la profundidad, que es justo lo que se quiere penalizar. La tabla también dice **cómo evadirlo**: repartir el ataque en muchas operaciones de coste 4.900 en vez de una de 50.000, y meter lo que se pueda dentro de una operación de introspección.

> [!success]+ `exposeLimits: true` — el defensor te dice su configuración exacta
> Los **cinco** plugins de Armor traen `exposeLimits: true` por defecto, y la propia documentación del código explica qué hace: *"If this is set to `true`, details about the configured limit are included in the GraphQLError message when errors occur"*. Con `false`, en cambio, el mensaje es el genérico `Query validation error.`
>
> <mark style="background: #FF5582A6;">Traducido: cruzar el límite a propósito te devuelve el límite</mark>. Una sola petición con 200 alias o profundidad 30 responde con el umbral configurado, y te ahorras la búsqueda binaria entera. Es la forma más rápida que existe de pasar de "hay algún control" a "el control es `maxAliases: 15`, `maxDepth: 6`, `maxCost: 5000`" — datos concretos y citables para el informe, obtenidos con tres peticiones.
>
> Y al revés, como fingerprint: si el mensaje de rechazo es exactamente `Query validation error.` y nada más, estás ante Armor con `exposeLimits: false` — ya sabes qué tienes delante aunque no te diga los números. El `allowList: ['__typename']` del contador de alias es el otro tell: `__typename` repetido 500 veces no cuenta para `maxAliases`, pero sí para `maxTokens`.

El resto de la defensa, por capa:

- **Profundidad y coste** en validación (`graphql-armor`, `graphql-query-complexity`, `max_depth`/`max_complexity` en graphql-ruby).
- **Paginación obligatoria** con tope duro en cada *connection*, y `maxTokens`/límite de tamaño del cuerpo.
- **Rate-limit por operación resuelta**, no por petición HTTP. Es el único que resiste a los alias.
- **Timeouts** de ejecución y de consulta a base de datos.
- **Persisted queries en modo safelist** — el control definitivo, porque convierte el conjunto de operaciones posibles en un catálogo finito ([[11 - Defensas de GraphQL y cómo se evaden]]).

> [!danger]+ Cómo se demuestra sin tumbar producción
> Un DoS real es destructivo y casi siempre está **fuera de alcance**. La prueba correcta es la **curva**: mide el tiempo de respuesta con profundidad 2, 3, 4 y 5, o con 1, 5, 10 y 20 alias, y enseña el crecimiento. Tres peticiones y una tabla demuestran "no hay límite de profundidad ni análisis de coste" sin provocar una incidencia. <mark style="background: #FF5582A6;">El hallazgo es la ausencia del control, no el servicio caído</mark> — y además se puede reportar el domingo por la mañana sin despertar a nadie.

Siguiente: la superficie de escritura — [[08 - Mutations y escalada de privilegios]].

## Fuentes

- [GraphQL Specification](https://spec.graphql.org/October2021/): §5.3.2 *Field Selection Merging* · §5.5.2.2 *Fragment spreads must not form cycles* · §5.7.3 *Directives Are Unique Per Location* · §6.3 ejecución serial de mutations
- [Apollo Server — options](https://www.apollographql.com/docs/apollo-server/api/apollo-server): `allowBatchedHttpRequests` → *"Defaults to `false`"*; `maxRecursiveSelections` desactivado por defecto — verificado también en el código: [`ApolloServer.ts`](https://github.com/apollographql/apollo-server/blob/main/packages/server/src/ApolloServer.ts) y [`RecursiveSelectionsLimit.ts`](https://github.com/apollographql/apollo-server/blob/main/packages/server/src/validationRules/RecursiveSelectionsLimit.ts) (`DEFAULT_MAX_RECURSIVE_SELECTIONS = 10_000_000`), el 2026-12-23
- [GraphQL Armor](https://escape.tech/graphql-armor/docs/getting-started) — defaults verificados en el **código fuente** de los cinco plugins (`packages/plugins/<plugin>/src/index.ts`) el 2026-12-23: `maxAliases n: 15` con `allowList: ["__typename"]` · `maxDepth n: 6` · `maxDirectives n: 50` · `maxTokens n: 1000` · `cost-limit` con `maxCost: 5000`, `objectCost: 2`, `scalarCost: 1`, `depthCostFactor: 1.5`, `fragmentRecursionCost: 1000` · `ignoreIntrospection: true` y `flattenFragments: false` en depth y cost · `exposeLimits: true` en los cinco
- PortSwigger — [Bypassing rate limiting using aliases](https://portswigger.net/web-security/graphql)
- [GHSA-xf7q-mfv9-cvhx](https://github.com/apollographql/apollo-server/security/advisories/GHSA-xf7q-mfv9-cvhx) — *"Denial of service with `startStandaloneServer`"*, severidad alta, `>= 5.0.0, < 5.5.4`, parcheado en v5.5.4; disparador y texto del parche en el [CHANGELOG de `@apollo/server`](https://github.com/apollographql/apollo-server/blob/main/packages/server/CHANGELOG.md) y recomendación de framework en [API Reference: startStandaloneServer](https://www.apollographql.com/docs/apollo-server/api/standalone) — consultados el 2026-12-23
- [graphql-cop](https://github.com/dolevf/graphql-cop) v1.15 (2025-11-07) — tests de duplicación de campos y sobrecarga de alias/directivas
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)
