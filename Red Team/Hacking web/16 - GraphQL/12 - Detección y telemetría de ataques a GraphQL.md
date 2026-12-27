---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - GraphQL
  - Tipo/Deteccion
Descripción: "Qué ve el defensor cuando todo es un POST /graphql con 200, los códigos de error que delatan cada técnica y cómo se funde el tráfico ofensivo con el del cliente legítimo"
Fecha de actualización: 2026-12-23
Nota previa: "[[11 - Defensas de GraphQL y cómo se evaden]]"
Nota siguiente: "[[13 - Arsenal de herramientas para GraphQL]]"
Area: "[[GraphQL.base|GraphQL]]"
---

El punto de partida de esta nota es una asimetría que conviene tener muy presente en las dos direcciones: <mark style="background: #ADCCFFA6;">para la telemetría clásica, un ataque a GraphQL y el uso normal de la aplicación son el mismo evento</mark>. Un log de acceso de nginx registra `POST /graphql 200 1.2kb` tanto para cargar el perfil como para volcar el esquema entero, reconstruirlo campo a campo o probar diez mil contraseñas con alias.

```text
10.0.0.5 - - [23/Dec/2026:11:04:12] "POST /graphql HTTP/1.1" 200 1273 "-" "Mozilla/5.0"
10.0.0.5 - - [23/Dec/2026:11:04:13] "POST /graphql HTTP/1.1" 200 982  "-" "Mozilla/5.0"
```

Esas dos líneas pueden ser una introspección completa y mil intentos de login. <mark style="background: #FFB86CA6;">El código 200 es estructural</mark> (ver [[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]), así que cualquier alerta construida sobre códigos de estado es ciega aquí por diseño. Para ver algo hay que instrumentar el **motor**, no el proxy.

# Qué hay que instrumentar para ver algo

Los puntos de enganche son los del ciclo de vida de la petición:

| Stack | Dónde |
| - | - |
| Apollo Server | Plugins: `requestDidStart`, `didResolveOperation` (ya hay AST), `validationDidStart`, `willSendResponse` |
| Envelop / Yoga | `onParse`, `onValidate`, `onExecute` |
| graphql-ruby | `Tracing` / `Instrumentation` |
| Hasura | Log `query-log` (incluye la operación y, con dev mode, el SQL) |

Los campos que importan, y que casi ninguna instalación captura: `operationName`, **hash del documento**, profundidad, **número de alias**, coste calculado, código de error, y el par `apollographql-client-name` / `apollographql-client-version`.

# Los códigos de error son la mejor señal

Apollo expone una taxonomía cerrada en `extensions.code`, y cada valor mapea a una técnica concreta. Son los literales que hay que buscar en el SIEM:

| Código | Qué lo produce | Técnica que delata |
| - | - | - |
| `GRAPHQL_PARSE_FAILED` | Documento no parseable | Fuzzing de transporte, pruebas de tokens ignorados |
| `GRAPHQL_VALIDATION_FAILED` | Campo o tipo inexistente | <mark style="background: #FF5582A6;">En ráfaga: `clairvoyance` o fuerza bruta de esquema</mark> |
| `INTROSPECTION_DISABLED` | `__schema`/`__type` con introspección off | Intento de volcado de esquema, directo |
| `MAX_RECURSIVE_SELECTIONS_EXCEEDED` | Amplificación por fragmentos | Ataque de coste ([[07 - Abuso de coste - aliasing, batching y DoS]]) |
| `PERSISTED_QUERY_NOT_FOUND` | Hash **válido** pero no registrado | Documento no registrado → operación no legítima |
| `PERSISTED_QUERY_NOT_SUPPORTED` | APQ desactivado en el servidor | Alguien sondea APQ contra un servidor que no lo ofrece |
| `BAD_USER_INPUT` | Variable no coercionable | Sondas de tipo, inyección en argumentos |
| `OPERATION_RESOLUTION_FAILURE` | No se puede determinar la operación | `operationName` ausente o ambiguo |
| `REQUEST_ABORTED` | El `AbortSignal` de la petición se disparó (v6) | Cliente que corta la conexión: típico de queries de coste abandonadas a medias |

<mark style="background: #8000E1A6;">La señal no es un error suelto: es la **tasa**</mark>. Un cliente legítimo produce cero `GRAPHQL_VALIDATION_FAILED` en producción, porque sus queries están compiladas y probadas. Doscientos en treinta segundos desde una IP es, sin ambigüedad posible, reconstrucción de esquema.

# Los siete indicadores de un ataque a GraphQL

1. **`operationName: "IntrospectionQuery"`.** Es el nombre que ponen GraphiQL, Altair, InQL y prácticamente todas las herramientas. Una sola aparición en producción es un hallazgo. Equivalente: la subcadena `__schema` en el cuerpo.
2. **Ráfaga de errores de validación** desde un mismo origen (clairvoyance, diccionarios de campos).
3. **Conteo de alias anómalo.** El cliente legítimo usa alias puntualmente; 15 alias del *mismo* campo con argumentos distintos no es una pantalla de la aplicación.
4. **Hashes desconocidos.** Si hay persisted queries, un pico de `PERSISTED_QUERY_NOT_FOUND` significa que alguien está mandando documentos propios.
5. **Rechazos de profundidad o de coste.** El cliente legítimo nunca los toca: sus queries son las mismas de siempre.
6. **`_service { sdl }` o `_entities` llegando desde fuera del router** ([[04 - Apollo Federation y subgrafos]]). En una arquitectura federada, cualquier petición a esos campos que no venga de la IP del router es acceso directo al subgrafo.
7. **Transporte atípico**: queries por `GET`, `Content-Type: text/plain` o `x-www-form-urlencoded`, cuerpos en array. La aplicación real usa siempre la misma forma; cualquier otra es una herramienta o un ataque ([[09 - CSRF y confusión de content-type en GraphQL]]).

# Evasión: fundirse con el cliente legítimo

El principio es simple de enunciar y laborioso de aplicar: <mark style="background: #FFB8EBA6;">parecerse al cliente de la propia aplicación en todas las dimensiones que el defensor registra</mark>. Cada indicador de arriba tiene su contramedida.

**Nombra las operaciones como lo hace la app.** Nunca `IntrospectionQuery`. Los nombres reales están en el bundle JS ([[03 - Reconstruir el esquema sin introspección]]); recógelos y reutilízalos:

```graphql
query GetCurrentUserProfile { __schema { queryType { name } } }
```

**Falsifica la identidad de cliente.** Apollo lee la identidad del cliente de dos cabeceras verificadas en su código:

```http
apollographql-client-name: web
apollographql-client-version: 4.12.0
```

Si el usage reporting está activo, esos valores son los que aparecen en el panel de GraphOS junto a tu operación. Cópialos del tráfico real: una operación atribuida a `web 4.12.0` se pierde entre millones; una sin atribuir destaca en cualquier agrupación.

**Trocea la introspección.** Las cinco fases de [[02 - Introspección y fuga de esquema]] generan cinco documentos pequeños que, uno a uno, se parecen a queries normales. La `IntrospectionQuery` completa es un documento de cien líneas que no se parece a nada de la aplicación.

**No generes errores de validación en masa.** Esto es lo que más distingue una enumeración ruidosa de una silenciosa: en vez de mandar un diccionario genérico, **extrae la wordlist del propio objetivo** (bundle, app móvil, tráfico) y prueba solo candidatos plausibles. Pasas de miles de errores a decenas.

**Respeta los límites.** Si `graphql-armor` corta en 15 alias, usa 10 en muchas peticiones espaciadas en lugar de 50 en una. Un rechazo por límite es una alerta; una petición aceptada no lo es.

**Usa el mismo transporte.** `POST`, `application/json`, las mismas cabeceras (incluido `X-Apollo-Operation-Name` si la app lo manda), el mismo `User-Agent`, la misma cadencia.

> [!warning]+ Lo que no se puede ocultar
> La **suma de operaciones resueltas** sí queda. Un bypass de rate-limit con alias no deja rastro en el contador de peticiones, pero si el objetivo instrumenta operaciones (lo que recomienda cualquier guía seria) el volumen aparece igual, solo que en otra métrica. <mark style="background: #FF5582A6;">No existe forma sigilosa de probar 100.000 contraseñas</mark>: lo que cambia es cuántas peticiones HTTP hacen falta, no cuánto trabajo hace el servidor. Planifícalo como ruido asumido y avisa al cliente si el alcance lo exige.

# Para el lado defensor

Si el encargo incluye recomendaciones de detección —y debería—, esto es lo concreto:

- **Loguear por operación**, no por petición: `operationName`, hash, profundidad, alias, coste y `extensions.code`.
- **Alertar** sobre: cualquier `INTROSPECTION_DISABLED`, cualquier `operationName` que contenga `Introspection`, tasa de `GRAPHQL_VALIDATION_FAILED` por origen, picos de `PERSISTED_QUERY_NOT_FOUND`, y todo rechazo por límite de coste o profundidad.
- **Identidad de cliente obligatoria**: exigir `apollographql-client-name` conocido y rechazar lo demás convierte las dos cabeceras en un control, no solo en telemetría.
- **Safelist de operaciones**: con trusted documents en modo *enforced*, cualquier documento no registrado es a la vez bloqueo y alerta de alta fidelidad — la detección más barata que existe para GraphQL ([[11 - Defensas de GraphQL y cómo se evaden]]).
- **Segmentar subgrafos** y alertar sobre peticiones a `_service`/`_entities` cuyo origen no sea el router.

Cierra el recorrido el arsenal: [[13 - Arsenal de herramientas para GraphQL]].

## Fuentes

- Códigos de error verificados uno a uno en el código fuente el 2026-12-23: [`ApolloServerErrorCode` y `ApolloServerValidationErrorCode`](https://github.com/apollographql/apollo-server/blob/main/packages/server/src/errors/index.ts). El enum completo son once valores; los cuatro que no están en la tabla son `INTERNAL_SERVER_ERROR`, `BAD_REQUEST`, `PERSISTED_QUERY_NOT_SUPPORTED` y `REQUEST_ABORTED` (estos dos últimos sí incluidos, por su valor como señal). `REQUEST_ABORTED` es nuevo de la v6, donde `startStandaloneServer` dispara el `AbortSignal` si el cliente se desconecta antes de terminar la respuesta
- Cabeceras de *client awareness* verificadas en [`usageReporting/plugin.ts`](https://github.com/apollographql/apollo-server/blob/main/packages/server/src/plugin/usageReporting/plugin.ts) (`apollographql-client-name`, `apollographql-client-version`, con *fallback* a `extensions.clientInfo`)
- [Apollo Server — plugins y ciclo de vida de la petición](https://www.apollographql.com/docs/apollo-server/integrations/plugins-event-reference)
- [Hasura — Logging](https://hasura.io/docs/2.0/deployment/logging/) (`query-log`)
- OWASP — [GraphQL Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/GraphQL_Cheat_Sheet.html)
