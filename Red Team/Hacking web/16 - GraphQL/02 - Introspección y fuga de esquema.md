---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - GraphQL
Descripción: "Cómo se interroga el sistema de introspección por fases en vez de con el dump completo, qué filtra cada meta-campo y cómo se convierte el JSON en SDL utilizable"
Fecha de actualización: 2026-12-23
Nota previa: "[[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas]]"
Nota siguiente: "[[03 - Reconstruir el esquema sin introspección]]"
Area: "[[GraphQL.base|GraphQL]]"
---

<mark style="background: #ADCCFFA6;">La introspección es un sub-esquema que todo servidor GraphQL conforme expone para describirse a sí mismo</mark>. No es un fallo de configuración: está en la spec, es lo que hace funcionar a GraphiQL y a los generadores de tipos. El problema es que el mismo mecanismo que alimenta al IDE del desarrollador <mark style="background: #FFB86CA6;">le entrega al atacante el esquema completo</mark>: cada query, cada mutation, cada campo de entrada, cada enum y cada directiva, con sus descripciones.

# Los tres meta-campos

| Meta-campo | Dónde es válido | Qué devuelve |
| - | - | - |
| `__schema` | Solo en el tipo raíz `Query` | El esquema entero: tipos, directivas, tipos raíz |
| `__type(name:)` | Solo en el tipo raíz `Query` | Un tipo concreto por nombre |
| `__typename` | <mark style="background: #FFB8EBA6;">En **cualquier** objeto, interfaz o unión</mark> | El nombre del tipo concreto de ese punto del árbol |

La distinción es operativa, no académica. "Deshabilitar la introspección" en la práctica significa bloquear `__schema` y `__type`; <mark style="background: #FF5582A6;">`__typename` casi siempre sobrevive</mark> porque forma parte del sistema de tipos y porque los clientes lo necesitan para el cacheo normalizado. GraphQL Armor lo deja incluso fuera de su límite de alias (`allowList: ['__typename']` por defecto). Eso lo convierte en la sonda de un solo carácter para saber si hay GraphQL vivo detrás, y en la pieza con la que se descubren tipos cuando el resto está cerrado ([[03 - Reconstruir el esquema sin introspección]]).

# Introspección por fases, no de golpe

El error habitual es lanzar la `IntrospectionQuery` completa de entrada. Es un documento de ~100 líneas con fragmentos recursivos que devuelve megabytes, <mark style="background: #8000E1A6;">y es la petición más reconocible que existe en un log de GraphQL</mark> ([[12 - Detección y telemetría de ataques a GraphQL]]). En un engagement con cualquier expectativa de sigilo, se va por fases: cada fase es una petición pequeña, legible y suficiente para decidir la siguiente.

**Fase 1 — ¿hay introspección y cómo se llaman los tipos raíz?**

```graphql
{ __schema { queryType { name } mutationType { name } subscriptionType { name } } }
```

Un `mutationType` no nulo ya te dice que hay superficie de escritura. Un `subscriptionType` no nulo te dice que hay un transporte WebSocket que probablemente no comparte los controles del HTTP.

**Fase 2 — el inventario de operaciones.** Sin bajar a los campos de cada tipo: solo los nombres y las descripciones de las operaciones, que es donde los desarrolladores dejan comentarios internos.

```graphql
{
  __schema {
    queryType    { fields { name description args { name type { name kind ofType { name } } } } }
    mutationType { fields { name description args { name type { name kind ofType { name } } } } }
  }
}
```

**Fase 3 — los tipos que importan.** Con los nombres en la mano, se piden solo los tipos prometedores:

```graphql
{
  __type(name: "UserObject") {
    name
    fields(includeDeprecated: true) {
      name
      description
      isDeprecated
      deprecationReason
      type { name kind ofType { name kind } }
    }
  }
}
```

<mark style="background: #FF5582A6;">`includeDeprecated: true` es el argumento que más gente olvida</mark>: la spec lo declara `Boolean! = false`, así que una introspección normal **oculta** justo los campos que el equipo marcó como obsoletos — que son los que ya no usa ningún cliente, los que nadie revisa y, con frecuencia, los que conservan el resolver sin el control de acceso nuevo. Lo mismo aplica a `enumValues(includeDeprecated: true)`, y es el primer sitio donde mirar cuando el esquema parece pequeño de más.

**Fase 4 — las entradas de las mutations.** Los `inputFields` son el catálogo de *mass assignment* ([[08 - Mutations y escalada de privilegios]]):

```graphql
{ __type(name: "RegisterUserInput") { inputFields { name description defaultValue type { name kind ofType { name } } } } }
```

**Fase 5 — enums y directivas.** Los enums enumeran roles y estados sin tocar un solo dato, y las directivas delatan el modelo de autorización:

```graphql
{
  __schema {
    types { name kind enumValues(includeDeprecated: true) { name isDeprecated } }
    directives { name description locations args { name type { name } } }
  }
}
```

> [!warning]+ `includeDeprecated` no va en cualquier sitio
> Es la fuente de errores de validación más común al escribir introspecciones a mano. En la edición **October 2021** de la spec solo lo aceptan **dos** campos: `__Type.fields` y `__Type.enumValues`. <mark style="background: #FF5582A6;">`__Schema.types` **no acepta argumentos** en ninguna edición</mark>, así que `types(includeDeprecated: true)` es un `422` garantizado.
>
> El borrador actual lo ha extendido a `__Schema.directives` y a `__Type.inputFields`, y ha añadido `__Type.isOneOf` y `specifiedByURL`. Eso convierte el detalle en una **sonda de versión**: si `inputFields(includeDeprecated: true)` falla la validación pero `fields(includeDeprecated: true)` funciona, el motor implementa October 2021 y no el borrador — y en ese caso los *input fields* obsoletos no se pueden filtrar, pero tampoco se ocultan, porque esa edición los devuelve todos.

> [!success]+ Qué buscar en la salida de las directivas
> Una directiva `@auth`, `@hasRole`, `@requiresScopes`, `@authenticated` o `@policy` significa que **la autorización es declarativa**: vive en el esquema, campo por campo. Eso te dice dos cosas a la vez: el modelo de permisos (sus `args` suelen listar los roles) y <mark style="background: #FFB86CA6;">dónde buscar el campo que se quedó sin anotar</mark>. En un esquema con 400 campos y 380 anotados, los 20 sin anotar son el informe.

# Del JSON al SDL

La introspección devuelve JSON anidado ilegible. El paso que casi nadie da —y que cambia el resto del trabajo— es convertirlo a **SDL**, que es texto plano grepeable:

```shell-session
$ npx get-graphql-schema https://target/graphql > schema.graphql
$ grep -nE 'password|secret|token|internal|admin|role|email' schema.graphql
```

Si la introspección hay que lanzarla con cabeceras de autenticación o a través de Burp, el camino es guardar el JSON y transformarlo con `graphql-js`:

```javascript
const { buildClientSchema, printSchema } = require('graphql');
const intro = require('./introspection.json');
console.log(printSchema(buildClientSchema(intro.data)));
```

Con el SDL en disco:

- `grep` de nombres sensibles (arriba) — los campos que no debería devolver ninguna API pública.
- `grep -c 'type '` para dimensionar el esquema y decidir si merece la pena el análisis manual.
- Diff entre el SDL de hoy y el de la semana pasada, o entre el de `/graphql` y el de `staging.target/graphql`: <mark style="background: #FF5582A6;">las diferencias entre entornos son hallazgos</mark> (campos que solo existen en staging, mutations que producción ya no expone pero el resolver sigue atendiendo).

**GraphQL Voyager** sirve para lo que el grep no ve: el **grafo de relaciones**, que es como se localizan los ciclos (`User → Post → User`) que habilitan la amplificación de coste, y los caminos indirectos hacia un tipo sensible — el `Order → paymentMethod → card` al que la query raíz nunca te dejaría llegar de frente.

> [!danger]+ No pegues el esquema del cliente en una web ajena
> Las instancias públicas de GraphQL Voyager y de los *playgrounds* online **reciben el esquema que pegas**. En un engagement eso es exfiltración de información del cliente a un tercero, y es un incidente con tu nombre encima. <mark style="background: #FF5582A6;">Autohospeda siempre</mark>: `docker run -p 8080:80 apisguru/graphql-voyager`, o la extensión InQL dentro de Burp, que nunca sale de tu máquina.

# Fingerprint del motor

Saber qué motor hay debajo determina qué defensas trae de fábrica, qué errores vas a leer y qué ataques tienen sentido. `graphw00f` lo deduce mandando documentos malformados y comparando las respuestas con una base de firmas:

```shell-session
$ python3 main.py -d -f -t https://target
[*] Checking https://target/graphql
[!] Found GraphQL at https://target/graphql
[*] Attempting to fingerprint...
[*] Discovered GraphQL Engine: (Apollo)
[!] Attack Surface Matrix: https://github.com/nicholasaleks/graphql-threat-matrix/blob/master/implementations/apollo.md
[!] Technologies: JavaScript, Node.js, TypeScript
```

`-d` activa el modo *detect* y `-f` el *fingerprint*. La salida útil no es el nombre del motor: es el enlace a la **GraphQL Threat Matrix**, que lista por motor si soporta batching, si emite field suggestions, si trae límite de profundidad y qué CVE ha tenido.

Las cuatro opciones que convierten la herramienta en algo usable en un engagement real, y que casi ninguna guía menciona:

| Opción | Para qué |
| - | - |
| `-H "Authorization: Bearer ey..."` | **Imprescindible** si el endpoint exige token: sin ella todo responde `401` y el fingerprint falla en silencio |
| `-p http://127.0.0.1:8080` | Ruta todo por Burp, para tener las peticiones en el historial y reutilizarlas |
| `-w rutas.txt` | Sustituye la lista de rutas por la tuya |
| `-o salida.json` y `-T 20` | Salida parseable y timeout, para objetivos lentos |

> [!warning]+ La lista de rutas de `-d` es corta: amplíala siempre
> El modo *detect* prueba exactamente **22** rutas (verificadas en `graphw00f/helpers.py`): la raíz y `/`, `/api`, `/graphql`, `/graphiql`, `/v1`–`/v3` de ambas, `/graphql/v1`–`/v3`, `/api/graphql`, `/api/graphiql`, `/console`, `/playground`, `/gql`, `/query`, `/index.php?graphql` y `/rpc/graphql`.
>
> <mark style="background: #FF5582A6;">Faltan rutas muy habituales en 2026</mark>: `/admin/graphql` (el patrón de Shopify), `/api/v1/graphql`, `/graphql/console`, `/subscriptions`, `/_graphql`, `/data/graphql`, `/altair`, `/graphql-explorer` y los `/graphql` colgando de un prefijo de servicio (`/auth/graphql`, `/orders/graphql`). Pásale tu propia lista con `-w` o fuzzea aparte con `ffuf` y la lista de SecLists; un *"no se ha encontrado GraphQL"* de `graphw00f` **no es** una conclusión.

El fingerprint manual, cuando no puedes correr herramientas, se hace con el **texto exacto de los errores**. El discriminante más limpio es el **estilo de comillas** del mensaje de campo inexistente, porque las dos implementaciones de referencia construyen la misma frase con comillas distintas:

| Stack | Mensaje (verificado en el código fuente) |
| - | - |
| `graphql-js` v16 → Apollo, Yoga, todo lo JS | ``Cannot query field "x" on type "Query".`` + ``" Did you mean \"y\"?"`` → **comillas dobles** |
| `graphql-core` → Graphene, Strawberry, Ariadne | `Cannot query field 'x' on type 'Query'.` + `" Did you mean 'y'?"` → **comillas simples** |

Y un dato que no es cosmético: <mark style="background: #FF5582A6;">ambas implementaciones limitan las sugerencias a **5**</mark> (`MAX_SUGGESTIONS` en JS, `MAX_LENGTH` en Python). Ese techo es el que fija el rendimiento de `clairvoyance`: cada error mal escrito te devuelve como máximo cinco nombres reales, así que reconstruir un tipo de 40 campos requiere varias rondas de sondas, no una.

Los prefijos de error de parseo también separan familias — `graphql-js` compone siempre `Syntax Error: <descripción>`, mientras que los motores .NET (HotChocolate) y Java (graphql-java) usan su propia redacción. Verifica el literal contra el servidor que tengas delante antes de afirmarlo en un informe: cambia entre versiones mayores.

# Cuando la introspección sí está cerrada

Desactivarla es la recomendación estándar y hay que entender exactamente qué protege y qué no. En Apollo Server la opción es `introspection` y su valor por defecto es *"`true`, **unless** the `NODE_ENV` environment variable is set to `production`"* — es decir, <mark style="background: #FFB8EBA6;">basta un despliegue sin `NODE_ENV=production` para que esté abierta</mark>, que es exactamente lo que pasa en contenedores mal parametrizados y en entornos de preproducción.

Y aunque esté cerrada, quedan tres caminos: las *field suggestions*, la fuerza bruta de campos y —en arquitecturas federadas— el `_service { sdl }`, que **sigue respondiendo con el esquema completo** aunque la introspección esté desactivada. Eso es [[03 - Reconstruir el esquema sin introspección]] y [[04 - Apollo Federation y subgrafos]].

## Fuentes

- [GraphQL Specification — §4 Introspection](https://spec.graphql.org/October2021/#sec-Introspection) — `__schema`, `__type`, `__typename`. Verificado el 2026-12-23 contra el esquema normativo: en October 2021 solo `__Type.fields` y `__Type.enumValues` declaran `includeDeprecated: Boolean! = false`, `__Schema.types` no acepta argumentos en ninguna edición, y el [borrador actual](https://github.com/graphql/graphql-spec/blob/main/spec/Section%204%20--%20Introspection.md) lo extiende a `__Schema.directives` y `__Type.inputFields`
- [Apollo Server — options](https://www.apollographql.com/docs/apollo-server/api/apollo-server) (`introspection`: *"The default value is `true`, unless the `NODE_ENV` environment variable is set to `production`"*) — consultada el 2026-12-23
- [graphw00f](https://github.com/dolevf/graphw00f) (v1.2.1, 2025-04-15) — flags y las 22 rutas de `-d` verificadas en `main.py` y `graphw00f/helpers.py` el 2026-12-23 · [GraphQL Threat Matrix](https://github.com/nicholasaleks/graphql-threat-matrix) · [GraphQL Voyager](https://github.com/graphql-kit/graphql-voyager) — estado verificado contra la API de GitHub el 2026-12-23
- Literales de error verificados contra el código fuente el 2026-12-23: [`FieldsOnCorrectTypeRule.ts`](https://github.com/graphql/graphql-js/blob/v16.9.0/src/validation/rules/FieldsOnCorrectTypeRule.ts) y [`didYouMean.ts`](https://github.com/graphql/graphql-js/blob/v16.9.0/src/jsutils/didYouMean.ts) (`MAX_SUGGESTIONS = 5`) · [`fields_on_correct_type.py`](https://github.com/graphql-python/graphql-core/blob/main/src/graphql/validation/rules/fields_on_correct_type.py) y [`did_you_mean.py`](https://github.com/graphql-python/graphql-core/blob/main/src/graphql/pyutils/did_you_mean.py) (`MAX_LENGTH = 5`)
- PortSwigger — [Discovering GraphQL endpoints & introspection](https://portswigger.net/web-security/graphql)
- HTB Academy — *Attacking GraphQL* (borrador de partida, 2024)
