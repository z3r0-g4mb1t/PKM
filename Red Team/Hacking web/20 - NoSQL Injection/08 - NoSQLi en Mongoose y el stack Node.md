---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
Descripción: "Dónde protege y dónde no el schema casting de Mongoose, y por qué CVE-2024-53900 y CVE-2025-23061 son RCE en el proceso Node y no una fuga de datos"
Fecha de actualización: 2026-12-17
Nota previa: "[[07 - Server-Side JavaScript Injection]]"
Nota siguiente: "[[09 - Redis - inyección de comandos y abuso del protocolo]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

<mark style="background: #ADCCFFA6;">[Mongoose](https://mongoosejs.com/) es el ODM que usa la práctica totalidad de las aplicaciones Node con MongoDB</mark>, y entenderlo cambia por completo el resultado de un test de NoSQLi: añade una capa de tipado que neutraliza la inyección de operadores en la mayoría de los campos, pero introduce superficie propia que no existe en el driver nativo.

Saber **dónde** protege y **dónde no** es la diferencia entre descartar un objetivo en dos minutos y encontrar un RCE.

# El schema casting: la defensa que sí funciona

Mongoose declara un esquema con tipos, y castea cada valor antes de construir la consulta:

```javascript
const UserSchema = new mongoose.Schema({
  email:    { type: String, required: true },
  password: { type: String },
  role:     { type: String, enum: ['user', 'admin'], default: 'user' },
  meta:     { type: mongoose.Schema.Types.Mixed }     // ← la grieta
});
```

Con `email` declarado `String`, mandar `{"email": {"$ne": null}}` no inyecta nada: Mongoose intenta castear el objeto a cadena, falla y lanza `CastError: Cast to string failed for value "{ '$ne': null }"`. <mark style="background: #8000E1A6;">El operador muere antes de llegar al driver</mark>.

Ese `CastError` en la respuesta es, además, el mejor fingerprint posible: confirma Mongoose **y** confirma que ese campo concreto está casteado.

# Las siete grietas del casting

| Grieta | Por qué el casting no aplica |
| - | - |
| Campos `Mixed` / `Object` / `Array` / `Map` | Aceptan cualquier estructura por definición — un operador cabe sin problema |
| Campos **no declarados** en el esquema | Mongoose los ignora en el casting; si el código los pasa al filtro, pasan crudos |
| `find()` con un objeto de filtro armado a mano | El casting se aplica por ruta del esquema; claves de nivel superior tipo `$or`/`$and` con contenido del cliente no se validan |
| `aggregate()` | <mark style="background: #FF5582A6;">No hay casting en absoluto</mark> — el pipeline va tal cual al servidor ([[06 - Inyección en el aggregation pipeline\|sink 3]]) |
| Opciones de consulta: `sort`, `select`, `limit`, `skip` | No son datos, son opciones: no pasan por el esquema |
| `$where` | Es una cadena, y una cadena casteada a cadena sigue siendo la misma cadena |
| `populate({ match })` | La grieta de los dos CVE de abajo |

<mark style="background: #FFB86CA6;">Las dos primeras filas son las que más se dan en código real</mark>: casi todo esquema tiene un campo `meta`, `settings`, `preferences` o `data` declarado como `Mixed` para "lo que haga falta", y ahí la inyección de operadores funciona igual que sin Mongoose.

La quinta merece una prueba sistemática. Es muy común exponer la ordenación al front-end:

```javascript
// Patrón habitual y peligroso
const users = await User.find(filtro).sort(req.query.sort).select(req.query.fields);
```

```text
?fields=password            → devuelve el hash, que el esquema normalmente oculta
?fields=+password           → fuerza la inclusión aunque el campo tenga select:false
?sort[password]=1           → ordena por el hash → oráculo de orden sobre un campo invisible
```

El `select: false` del esquema es la forma correcta de ocultar un campo, pero <mark style="background: #FF5582A6;">un `.select()` con entrada del usuario lo revierte con un simple `+password`</mark>. Es un hallazgo de fuga de credenciales, no "solo" una NoSQLi.

# CVE-2024-53900 y CVE-2025-23061: RCE, no fuga de datos

Esta es la parte que los avisos describen mal. Ambos CVE se resumen como "improper use of the `$where` operator … potentially leading to code injection and unauthorized access to database data". Leído así, parece una SSJI de las de [[07 - Server-Side JavaScript Injection|la nota anterior]]: sandbox, sin acceso al sistema. **No lo es.**

## El mecanismo real

`populate()` resuelve referencias entre documentos y admite una opción `match` para filtrar los documentos poblados. Ese filtro **no lo evalúa MongoDB**: Mongoose lo aplica en el propio proceso Node con la librería [`sift`](https://github.com/crcn/sift.js) (dependencia directa de Mongoose). Y así implementa `sift` el operador `$where`:

```javascript
// sift/src/operations.ts
export const $where = (params, ownerQuery, options) => {
  let test;
  if (isFunction(params)) {
    test = params;
  } else if (!isCSPEnabled()) {
    test = new Function("obj", "return " + params);   // ← evaluación en el proceso Node
  } else {
    throw new Error('In CSP mode, sift does not support strings in "$where" condition');
  }
  return new EqualsOperation((b) => test.bind(b)(b), ownerQuery, options);
};
```

<mark style="background: #FF5582A6;">`new Function("obj", "return " + params)` compila la cadena del atacante como código del servidor Node.js</mark>. No hay sandbox de SpiderMonkey, no hay restricción a los campos del documento: es el runtime completo de Node. Por eso la PoC pública del segundo CVE usa `process.exit(1)` y funciona — algo imposible en un `$where` evaluado por MongoDB.

Como `require` no está en el ámbito léxico de un `new Function`, la vía a ejecución de comandos es la escapada clásica del sandbox de Node a través del global `process`:

```javascript
// Payload conceptual en la opción match
{ "$where": "process.mainModule.require('child_process').execSync('id').toString()" }
```

<mark style="background: #8000E1A6;">Esto es ejecución remota de comandos en el servidor de aplicación, no lectura de la base de datos</mark>. `process.mainModule` está deprecado y es `undefined` en módulos ESM, así que en objetivos modernos hay que recurrir a las variantes habituales (`process.binding`, cadenas de `constructor.constructor`) — pero el techo del ataque es RCE, y así hay que reportarlo.

## Los dos CVE, con versiones verificadas

| | CVE-2024-53900 | CVE-2025-23061 |
| - | - | - |
| Severidad (GHSA) | **High** | <mark style="background: #FF5582A6;">**Critical**</mark> |
| Publicado | 2024-12-02 | 2025-01-15 |
| Causa | `populate({ match: { $where: … } })` sin validar | **Fix incompleto** del anterior: el `$where` anidado bajo otro operador seguía pasando |
| Payload | `{ "$where": "…" }` | `{ "$or": [ { "$where": "…" } ] }` |
| Fix | 8.8.3 · 7.8.3 · 6.13.5 · 5.13.23 | 8.9.5 · 7.8.4 · 6.13.6 |
| GHSA | [GHSA-m7xq-9374-9rvx](https://github.com/advisories/GHSA-m7xq-9374-9rvx) | [GHSA-vg7j-7cwx-8wgw](https://github.com/advisories/GHSA-vg7j-7cwx-8wgw) |

El primer parche comprobaba `match.$where` solo en el nivel superior del objeto (y en cada elemento si `match` era un array). El segundo hizo la comprobación **recursiva**. Es exactamente el mismo patrón de fallo que la [[06 - Inyección en el aggregation pipeline#C · Saltarse una allow-list de etapas|allow-list no recursiva de etapas de pipeline]]: validar un nivel y olvidar los anidados.

> [!important]+ Cómo probarlo en un objetivo real
> El atacante necesita que `match` acabe conteniendo datos suyos. El patrón vulnerable es un endpoint que deja al cliente filtrar lo poblado:
> ```javascript
> await Post.find().populate({ path: 'author', match: req.query.filter });
> ```
> Señales a buscar: parámetros llamados `filter`, `where`, `populate`, `include` o `expand` que aceptan JSON; respuestas que contienen objetos anidados completos (señal de `populate()`); y un `package.json` o un `/_next/static` que delate la versión de Mongoose. <mark style="background: #FFB86CA6;">Prueba siempre las dos formas, plana y anidada bajo `$or`</mark>: si el objetivo está entre 8.8.3 y 8.9.4 solo funciona la segunda.

# `sanitizeFilter`: la mitigación propia de Mongoose

Desde Mongoose 6, el framework trae una opción que envuelve los valores del filtro en `$eq`, neutralizando la inyección de operadores aunque el campo no esté casteado:

```javascript
mongoose.set('sanitizeFilter', true);        // global
await User.find({ email: userInput }, null, { sanitizeFilter: true });  // por consulta

// Con sanitizeFilter, esto:
//   { email: { $ne: null } }
// se convierte en:
//   { email: { $eq: { $ne: null } } }   → compara contra el objeto literal, no interpreta
```

También existe `mongoose.trusted()` para marcar explícitamente los operadores que **sí** vienen del desarrollador y deben interpretarse.

> [!warning]+ `sanitizeFilter` no cubre los sinks que importan
> Es una buena capa, pero <mark style="background: #FF5582A6;">no se aplica a `aggregate()`, ni a `populate({match})`, ni a las opciones `sort`/`select`</mark>. Cubre exactamente el vector que el schema casting ya cubría en los campos tipados. Trátalo como red de seguridad para los campos `Mixed`, no como la defensa principal. Fuente: [Mongoose — Query Casting y `sanitizeFilter`](https://mongoosejs.com/docs/guide.html#sanitizeFilter).

# El middleware que ya no sirve: `express-mongo-sanitize`

Durante años la recomendación por defecto fue [`express-mongo-sanitize`](https://github.com/fiznool/express-mongo-sanitize), que elimina de `req.body`/`req.query`/`req.params` las claves que empiezan por `$` o contienen `.`.

<mark style="background: #FF5582A6;">Está abandonado y roto en Express 5</mark>:

- Última release **2.2.0 (enero de 2022)**; último commit en el repositorio, **mayo de 2023**.
- Muta `req.query`, que en Express 5 pasó a ser un *getter* de solo lectura. El resultado es un `TypeError` en modo estricto o, peor, un fallo silencioso en el que el middleware **no sanea nada** y la aplicación parece protegida.

El fork mantenido es `@exortek/express-mongo-sanitize`. Pero el enfoque de fondo —filtrar el carácter `$`— ataca el síntoma: deja pasar la contaminación de prototipo, no cubre el pipeline y rompe aplicaciones legítimas que usan `$` en claves (precios, identificadores). <mark style="background: #8000E1A6;">La defensa correcta sigue siendo tipar</mark>: esquema con tipos explícitos, allow-list de campos y nunca pasar `req.body` crudo a una consulta.

# Prototype pollution → NoSQLi

En Node hay una vía indirecta que esquiva cualquier sanitizador de entrada. Si la aplicación tiene [[00 - Introducción a Prototype Pollution|prototype pollution]] en algún punto, contaminar `Object.prototype` con una clave de operador hace que **todos** los objetos de filtro la hereden:

```javascript
// En algún punto de la app: merge recursivo inseguro con entrada del usuario
{ "__proto__": { "$ne": null } }

// A partir de ahí, cualquier filtro hereda el operador:
db.users.findOne({ email: "victima@target.com" })   // el objeto ya lleva $ne heredado
```

<mark style="background: #FFB86CA6;">El payload NoSQLi nunca aparece en el parámetro vulnerable</mark>, así que ni el WAF ni `express-mongo-sanitize` lo ven: el operador se inyecta en el prototipo desde otro endpoint. Es la cadena que convierte una contaminación de prototipo "de impacto bajo" en bypass de autenticación.

Con el ecosistema MongoDB cubierto, el resto del sub-tema sale del modelo documental. El primero, un motor clave-valor que ni siquiera tiene lenguaje de consulta: [[09 - Redis - inyección de comandos y abuso del protocolo]].

> [!info]+ Fuentes
> - [GHSA-m7xq-9374-9rvx (CVE-2024-53900)](https://github.com/advisories/GHSA-m7xq-9374-9rvx) · [GHSA-vg7j-7cwx-8wgw (CVE-2025-23061)](https://github.com/advisories/GHSA-vg7j-7cwx-8wgw)
> - Commits del fix: [`c9e86bf` — *disallow using $where in match*](https://github.com/Automattic/mongoose/commit/c9e86bff7eef477da75a29af62a06d41a835a156) · [`64a9f97` — *disallow nested $where in populate match*](https://github.com/Automattic/mongoose/commit/64a9f9706f2428c49e0cfb8e223065acc645f7bc)
> - [`sift` — implementación de `$where` con `new Function`](https://github.com/crcn/sift.js/blob/master/src/operations.ts)
> - [Mongoose — Query casting, `sanitizeFilter` y `trusted()`](https://mongoosejs.com/docs/guide.html#sanitizeFilter) · [`select`](https://mongoosejs.com/docs/api/query.html#Query.prototype.select())
