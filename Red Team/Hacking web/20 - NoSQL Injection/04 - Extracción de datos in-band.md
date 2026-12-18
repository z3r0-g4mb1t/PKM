---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
Descripción: "Volcar documentos cuando la aplicación refleja los resultados, y el límite real del sink find(): por qué sí existe un equivalente al UNION y dónde vive"
Fecha de actualización: 2026-12-17
Nota previa: "[[03 - Bypass de autenticación]]"
Nota siguiente: "[[05 - Extracción de datos ciega y automatización]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Cuando la aplicación **refleja** los resultados de la consulta, la extracción in-band vuelca los documentos directamente en la respuesta. Es el caso más cómodo y el primero que hay que descartar antes de montar un oráculo.

# El buscador vulnerable

Un buscador envía `GET /index.php?q=<término>` y el servidor filtra por ese valor:

```php
$collection->find(["name" => $_GET['q']]);
```

## Volcar la colección con `$regex`

Un `$regex` que case cualquier cosa devuelve todos los documentos:

```text
q[$regex]=.*
```

que produce `db.types.find({name: {$regex: ".*"}})` → toda la colección `types`.

## El catálogo de comodines

Igual que en el [[03 - Bypass de autenticación|bypass]], conviene tener varios por si `$regex` está filtrado. Cada uno explota una propiedad distinta del orden de comparación de BSON:

```text
name[$ne]=doesntExist      # todo lo que no sea un valor inexistente → todo
name[$gt]=                 # cualquier string es "mayor" que la cadena vacía
name[$gte]=
name[$lt]=~                # ~ (0x7E) es el imprimible ASCII más alto → casi todo es "menor"
name[$lte]=~
name[$exists]=true         # todo documento que tenga el campo
name[$not][$eq]=nope       # negación — suele sobrevivir a blacklists de $ne
name[$nin][]=nope          # idem con lista
```

<mark style="background: #FFB86CA6;">El truco de `~` (0x7E)</mark>: comparar contra él con `$lt`/`$lte` casa prácticamente cualquier nombre imprimible. Útil cuando el filtro bloquea `$ne`, `$gt` y `$regex` pero deja pasar los operadores "inofensivos" de orden inverso.

# Más allá del comodín: controlar la forma del resultado

Volcar la colección entera es solo el primer movimiento. Si el endpoint pasa más de un parámetro al driver, hay tres palancas adicionales que la mayoría de las guías ignoran:

| Palanca | Cómo se inyecta | Qué consigue |
| - | - | - |
| **Proyección** | `?select=password` o `projection[password]=1` en APIs que lo exponen | Devolver campos que la aplicación normalmente oculta (hash, tokens, `_id` internos) |
| **Ordenación** | `?sort[password]=1` | Ordenar por un campo oculto — convierte la lista paginada en un **oráculo de orden** sobre ese campo, incluso sin verlo |
| **Paginación** | `?limit=1000`, `?skip=0` | Saltarse el límite que la aplicación impone y vaciar la colección de una vez |

<mark style="background: #FF5582A6;">La inyección en `sort` es un canal lateral que casi nadie prueba</mark>: si puedes ordenar por un campo que no se muestra, el **orden** de los documentos visibles te revela información sobre él. Ordenando por `password` y mirando qué usuario sale primero aprendes qué hash es lexicográficamente menor; repitiendo con filtros vas acotando. Es lento, pero funciona donde la proyección está bloqueada.

En Mongoose, estos tres parámetros son opciones de consulta de primera clase (`.select()`, `.sort()`, `.limit()`) y es muy común que un endpoint los exponga tal cual desde la query string "para que el front pueda ordenar". Detalle en [[08 - NoSQLi en Mongoose y el stack Node]].

# El límite real del sink `find()` — y por qué no es el límite de MongoDB

Aquí está la afirmación que hay que matizar, porque aparece repetida en todo el material formativo y es engañosa.

Es cierto que <mark style="background: #FFB8EBA6;">un `find()` opera sobre **una** colección</mark>: el filtro que inyectas se aplica a `db.types`, y no hay operador de consulta que salte a `db.users`. En ese sentido, no hay `UNION SELECT` dentro de un `find()`, y para llegar a otra colección necesitas que la aplicación la consulte.

> [!danger]+ Pero sí existe un equivalente al UNION, y es más potente
> Lo que no es cierto es que MongoDB carezca de joins y uniones. <mark style="background: #FF5582A6;">El **aggregation pipeline** tiene `$lookup` (join), `$unionWith` (unión), `$merge` (escritura) y `$out` (volcado a colección)</mark>. Si la entrada del usuario llega a un `aggregate()` en vez de a un `find()`, puedes leer **cualquier** colección de la base y además escribir en ella. No es una limitación de MongoDB: es una limitación del sink concreto.
>
> La forma de distinguirlos en caliente: si el cuerpo de la petición es (o admite) un **array de objetos**, o si ves claves como `$match`/`$group`/`$project` en el tráfico del front-end, estás ante un `aggregate()`. Ve directo a [[06 - Inyección en el aggregation pipeline]] — es un salto de severidad de *medium* a *critical*. Fuente: [Soroush Dalili — MongoDB NoSQL Injection with Aggregation Pipelines](https://soroush.me/blog/mongodb-nosql-injection-with-aggregation-pipelines) (jun 2024, act. sep 2026).

Y aunque el sink sea un `find()` puro, quedan dos vías para cruzar colecciones:

- **`$where` con `db`**: en versiones antiguas el contexto de `$where` exponía el objeto `db`, permitiendo consultar otras colecciones desde JavaScript. En MongoDB moderno el sandbox lo impide — solo tienes `this` —, pero sigue vivo en despliegues legacy. Ver [[07 - Server-Side JavaScript Injection]].
- **La propia aplicación**: busca otro endpoint que *sí* consulte la colección que te interesa (`/api/users`, `/api/sessions`) y aplica allí la misma inyección. Es menos elegante y casi siempre más rápido.

# Comprobar qué ha vuelto de verdad

Un error de ejecución frecuente: dar por bueno un volcado parcial. Dos comprobaciones antes de cerrar la fase:

```shell-session
# ¿Cuántos documentos hay realmente? Compara el comodín con un filtro imposible
$ curl -s 'http://target/index.php?q[$regex]=.*'        | jq 'length'
42
$ curl -s 'http://target/index.php?q[$regex]=^zzzzzz'   | jq 'length'
0
```

Si el comodín devuelve exactamente 10, 20, 25 o 50 documentos, <mark style="background: #8000E1A6;">no has volcado la colección: has topado con el `limit()` que la aplicación aplica siempre</mark>. Busca el parámetro de paginación y recórrelo, o inyecta `skip` para avanzar. Confundir el límite de la app con el tamaño de la colección es lo que hace que un informe diga "expone 20 usuarios" cuando expone 20.000.

> [!warning]+ `$regex` sobre colecciones grandes es caro
> `$regex` sin ancla (`.*`) fuerza un `COLLSCAN`: MongoDB recorre cada documento sin poder usar índices. En una colección de millones de documentos eso puede saturar el servidor. <mark style="background: #FFB86CA6;">En bug bounty, prefiere `$gt: ""` o `$exists: true` al comodín regex</mark>: dan el mismo resultado y son mucho más baratos para el motor. Un `$regex` anclado al inicio (`^abc`) sí aprovecha índices; uno sin anclar, nunca. Fuente: [MongoDB — `$regex` e índices](https://www.mongodb.com/docs/manual/reference/operator/query/regex/#index-use).

Cuando la aplicación **no** refleja los resultados —solo responde distinto—, se extrae bit a bit: [[05 - Extracción de datos ciega y automatización]].

> [!info]+ Fuentes
> - [Soroush Dalili — MongoDB NoSQL Injection with Aggregation Pipelines](https://soroush.me/blog/mongodb-nosql-injection-with-aggregation-pipelines) (el `$lookup`/`$unionWith`/`$merge`)
> - [MongoDB Manual — `$regex`](https://www.mongodb.com/docs/manual/reference/operator/query/regex/) · [`$lookup`](https://www.mongodb.com/docs/manual/reference/operator/aggregation/lookup/) · [`$unionWith`](https://www.mongodb.com/docs/manual/reference/operator/aggregation/unionWith/)
> - [PortSwigger — Exploiting NoSQL operator injection to extract data](https://portswigger.net/web-security/nosql-injection)
