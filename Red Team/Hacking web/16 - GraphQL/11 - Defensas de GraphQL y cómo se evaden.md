---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
  - Tipo/Defensa
Descripción: "Las siete capas de defensa de un GraphQL moderno con sus valores por defecto reales, qué detiene cada una y el hueco concreto por el que se le pasa por debajo"
Fecha de actualización: 2026-12-23
Nota previa: "[[10 - Hasura y el GraphQL gestionado]]"
Nota siguiente: "[[12 - Detección y telemetría de ataques a GraphQL]]"
Area: "[[GraphQL.base|GraphQL]]"
---

Un GraphQL bien montado en 2026 no es el de los laboratorios. Tiene introspección cerrada, límites de coste y, cada vez más, una lista blanca de operaciones. Esta nota recorre esas defensas **con sus valores por defecto reales** —que es donde está la diferencia entre lo que la gente cree y lo que hay desplegado— y el hueco concreto de cada una.

El orden es el del despliegue típico, de fuera adentro.

# Capa 1 · Introspección desactivada

**Qué detiene**: el volcado del esquema en una petición.

**Default real**: en Apollo Server, `introspection` vale *"`true`, unless the `NODE_ENV` environment variable is set to `production`"*. No es una decisión consciente: es una variable de entorno. <mark style="background: #FFB8EBA6;">Un contenedor sin `NODE_ENV`, un pod de staging promovido a producción o un `NODE_ENV=prod` (sin la `-ucción`) la dejan abierta</mark>.

**Huecos**: filtros por regex vulnerables a tokens ignorados; introspección cerrada solo en `POST`; `_service { sdl }` en subgrafos federados; y el esquema en el bundle del cliente. Todo el detalle en [[03 - Reconstruir el esquema sin introspección]] y [[04 - Apollo Federation y subgrafos]].

# Capa 2 · Field suggestions desactivadas

**Qué detiene**: que el validador te dicte los nombres de campo.

**Default real**: en Apollo Server 5, `hideSchemaDetailsFromClientErrors` vale **`false`**. La propia documentación admite que *"Apollo recommends enabling this option in production"*, lo que confirma que no está activo de fábrica.

**El cambio de la v6, que no es solo un renombrado.** En Apollo Server 6 la opción se **elimina** —*"because GraphQL.js 17 now supports the same functionality natively"*— y se sustituye por `validationOptions: { hideSuggestions: true }`. Dos consecuencias muy concretas:

- **La nueva cubre más superficie.** El changelog es explícito: *"previously `hideSchemaDetailsFromClientErrors` only removed suggestions from validation errors (for example, a query selecting an unknown field), but `hideSuggestions` also removes them from variable coercion errors, for example a misspelled input object field or enum value provided via variables"*. <mark style="background: #FF5582A6;">Traducido a ofensiva: en Apollo Server 5 con la protección activada, el oráculo de **errores de coerción** sigue vivo</mark> — los nombres de campos de `input` y los valores de `enum` se siguen filtrando por esa vía ([[03 - Reconstruir el esquema sin introspección]], técnica 4). En la v6 con `hideSuggestions: true`, no.
- **La ventana de la migración.** La v6.0.0 (2026-12-10) **ignoraba en silencio** la opción vieja; fue la v6.0.1 (2026-12-17) la que añadió que *"`new ApolloServer()` now throws if it is passed the `hideSchemaDetailsFromClientErrors` option"*. Cualquier despliegue que migrara a 6.0.0 arrastrando la opción antigua se quedó con las sugerencias **reactivadas y sin error visible**. Es una comprobación de una línea en una auditoría de configuración: versión de `@apollo/server` más nombre de la opción usada.

**Hueco**: sin sugerencias, el mensaje `Cannot query field "x" on type "Y"` sigue discriminando existencia. Se pierde el multiplicador, no el oráculo. Y con alias se prueban decenas de candidatos por petición.

# Capa 3 · Límites de validación

**Qué detienen**: profundidad, alias, directivas, tokens y coste. El estándar de facto en el ecosistema JS es `graphql-armor`, y todos sus plugins vienen **habilitados** por defecto:

| Límite | Default |
| - | - |
| `maxDepth` | 6 |
| `maxAliases` | 15 (con `allowList: ['__typename']`) |
| `maxDirectives` | 50 |
| `maxTokens` | 1000 |
| `maxCost` | 5000 (`objectCost` 2, `scalarCost` 1, `depthCostFactor` 1.5) |

**Huecos, por orden de utilidad**:

1. <mark style="background: #FF5582A6;">`ignoreIntrospection` está a `true` por defecto en `max-depth` y en `cost-limit`</mark>. Las operaciones de introspección quedan exentas de los dos límites.
2. `flattenFragments` está a `false`: el mismo árbol repartido en fragmentos puede no contar su profundidad real.
3. Los límites son **por operación**, no por sesión. Catorce alias por petición, repetidos mil veces, pasan los catorce.
4. `maxTokens` cuenta tokens léxicos: un documento corto con variables enormes (un `JSON` de 2 MB en `variables`) no lo toca.

# Capa 4 · Persisted queries y *trusted documents*

Es la defensa que de verdad cierra la superficie, y la que más se confunde. <mark style="background: #ADCCFFA6;">Hay dos cosas distintas con nombres parecidos</mark>:

- **APQ (Automatic Persisted Queries)** es una **optimización de red**: el cliente manda un hash; si el servidor no lo conoce, el cliente reenvía hash + documento y queda registrado. Apollo lo dice sin ambigüedad: APQ *"doesn't provide safelisting capabilities"*. **No es un control de seguridad**: cualquiera registra lo que quiera.
- **Trusted documents / persisted query list (PQL)** es la **lista blanca**: solo se ejecutan las operaciones registradas en el build. El router *"rejects any incoming operations not registered in its PQL"*.

El GraphOS Router define cuatro niveles, y saber en cuál está el objetivo cambia el plan de ataque entero:

| Nivel (nombre oficial) | Configuración | Qué pasa con una operación no registrada |
| - | - | - |
| *Allow operation IDs* | `persisted_queries: enabled: true` | <mark style="background: #FFB86CA6;">Se ejecuta igual</mark>: *"continues to accept full operation strings"* |
| *Audit mode* | `+ log_unknown: true` | Se ejecuta y **se registra en el log** (ensayo en seco) |
| *Safelisting* | `safelist: enabled: true` (exige `apq: enabled: false`) | **Se rechaza** |
| *Safelisting with IDs only* | `+ require_id: true` | Se rechaza; ni siquiera se acepta el documento completo |

**Huecos y cómo se identifican**:

- Si estás en el nivel 1 o 2, **no hay defensa**: manda documentos arbitrarios. La sonda es mandar una query trivial no registrada y ver si se ejecuta.
- Si hay safelisting, el ataque pasa a ser **encontrar el manifiesto** (`persisted-query-manifest.json`, hashes en el bundle) y a abusar de las operaciones **legítimas** con variables maliciosas — que es, de lejos, el vector que queda vivo: la lista blanca restringe el documento, no los valores. Un IDOR en una operación registrada sigue siendo un IDOR.
- El router expone `apollo_persisted_queries::safelist::skip_enforcement` como valor de contexto para personalizaciones (Rhai o *coprocessor*). <mark style="background: #FF5582A6;">Una regla mal escrita que lo ponga a `true` para ciertos clientes es una puerta trasera de configuración</mark>: busca cabeceras o parámetros que activen esa ruta.
- Requiere `apq: enabled: false`. Un despliegue con las dos cosas a la vez está mal configurado y conviene probarlo.

# Capa 5 · Rate limiting

**Qué detiene**: fuerza bruta y abuso de flujos.

**Hueco**: si cuenta **peticiones HTTP**, los alias lo neutralizan por completo ([[07 - Abuso de coste - aliasing, batching y DoS]]). El único rate-limit que resiste cuenta **operaciones resueltas**, y eso exige instrumentar el motor, no el proxy. Añade a eso los bypass genéricos (`X-Forwarded-For`, ventanas de reset, rutas alternativas) de [[15 - Detección y evasión en APIs]].

# Capa 6 · WAF y gateway

**Qué detienen**: poco, y conviene entender por qué para no perder el tiempo evadiendo lo que no está.

El WAF clásico decide por **URL, verbo y parámetro**. En GraphQL hay una URL, un verbo y un parámetro (`query`). Eso significa que:

- Las reglas por ruta no distinguen una consulta pública de `deleteOrganization`.
- El payload de inyección va dentro de un argumento **anidado** en un documento de texto, no en `?id=`. Las firmas de SQLi que buscan `' OR 1=1` en un parámetro no lo ven ahí, y menos aún si viaja en `variables` ([[06 - Inyecciones a través de GraphQL]]).
- La confusión de content-type mueve la misma operación a `x-www-form-urlencoded` o `text/plain`, rutas que el WAF suele inspeccionar con otras reglas ([[09 - CSRF y confusión de content-type en GraphQL]]).

Los WAF que sí hacen algo son los que **parsean GraphQL**: inspeccionan el AST, cuentan profundidad y alias y aplican políticas por operación. Si el objetivo tiene uno, se nota porque los errores de bloqueo no tienen el formato de `errors[]` del motor.

# Capa 7 · Autorización declarativa

**Qué detiene**: el acceso a campos y tipos por rol o scope.

**Default real**: solo el GraphOS Router soporta `@authenticated`/`@requiresScopes`/`@policy`; `@apollo/gateway` *"does **not**"*. Y el filtrado ocurre **en el router**, antes de planificar la consulta.

**Hueco**: si alcanzas el subgrafo, no hay filtro ([[04 - Apollo Federation y subgrafos]]). Además, las directivas **no afectan a la introspección**: el esquema sigue mostrando lo que no puedes ejecutar.

# Árbol de decisión

```mermaid
flowchart TD
    A["Endpoint GraphQL"] --> B{"¿Introspección?"}
    B -->|Sí| C["Esquema completo"]
    B -->|No| D{"¿Tokens ignorados<br>o GET/urlencoded?"}
    D -->|Pasa| C
    D -->|No| E{"¿Field suggestions?"}
    E -->|Sí| F["clairvoyance"]
    E -->|No| G["Alias + diccionario"]
    C --> H{"¿Safelist de<br>persisted queries?"}
    F --> H
    G --> H
    H -->|"Sí (niveles 3-4)"| I["Abusar de operaciones<br>legítimas: variables,<br>IDOR, lógica"]
    H -->|"No (niveles 1-2)"| J["Documentos arbitrarios:<br>alias, coste, inyección"]
```

# Lo que se recomienda en el informe

Ordenado por reducción de superficie real, no por facilidad:

1. **Trusted documents en modo safelist** (`safelist.enabled: true`, `apq.enabled: false`). Es la única medida que acota el conjunto de operaciones posibles; todo lo demás son topes.
2. **Autorización en la capa de datos** (RLS) o por directiva, no en cada resolver a mano.
3. **Límites de coste** con `ignoreIntrospection: false` y `flattenFragments: true` — los valores por defecto hay que cambiarlos.
4. **Introspección y sugerencias off** por configuración explícita, no por `NODE_ENV`.
5. **Rate-limit por operación resuelta**, no por petición.
6. **Subgrafos inalcanzables** desde fuera del router.

> [!important]+ El argumento que convence al equipo de desarrollo
> Las cuatro primeras son cambios de configuración de una línea cada una. <mark style="background: #8000E1A6;">Pon los valores por defecto en el informe</mark> —`hideSchemaDetailsFromClientErrors: false`, `ignoreIntrospection: true`, `maxRecursiveSelections` desactivado, `allowlist: false` en Hasura— porque es lo que convierte "revisad la configuración" en un ticket concreto que alguien puede cerrar esta semana.

Siguiente: lo que el defensor ve mientras haces todo esto — [[12 - Detección y telemetría de ataques a GraphQL]].

## Fuentes

- [Apollo Server — options](https://www.apollographql.com/docs/apollo-server/api/apollo-server): defaults de `introspection`, `hideSchemaDetailsFromClientErrors`, `allowBatchedHttpRequests` y `maxRecursiveSelections` — consultada el 2026-12-23. La eliminación de `hideSchemaDetailsFromClientErrors` en v6, su sustitución por `validationOptions: { hideSuggestions: true }`, la cobertura añadida de los errores de coerción y el `throw` introducido en v6.0.1 están verificados en el [CHANGELOG de `@apollo/server`](https://github.com/apollographql/apollo-server/blob/main/packages/server/CHANGELOG.md) (entradas 6.0.0 y 6.0.1) el 2026-12-23
- [Apollo — Safelisting with persisted queries](https://www.apollographql.com/docs/graphos/platform/security/persisted-queries): los cuatro niveles, `log_unknown`, `safelist.require_id`, `apq.enabled: false`, `apollo_persisted_queries::safelist::skip_enforcement` · [APQ](https://www.apollographql.com/docs/graphos/routing/security/persisted-queries) (*"doesn't provide safelisting capabilities"*)
- [Apollo — Authorization directives](https://www.apollographql.com/docs/graphos/routing/security/authorization) (*"Only the GraphOS Router supports authorization directives"*)
- [GraphQL Armor](https://escape.tech/graphql-armor/docs/getting-started) — defaults de todos los plugins, consultados el 2026-12-23
- OWASP — [GraphQL Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html)
