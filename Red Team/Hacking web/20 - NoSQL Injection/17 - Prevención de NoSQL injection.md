---
tags:
  - Web/Red-Team
  - NoSQLi
  - Tipo/Defensa
Descripción: "No hay parametrización universal en NoSQL: la defensa es tipar, usar allow-list de operadores y etapas, y contener el daño con un usuario de base de datos mínimo"
Fecha de actualización: 2026-12-17
Nota previa: "[[16 - Detección y telemetría de NoSQLi]]"
Nota siguiente: "[[18 - Playbook de NoSQL injection]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

A diferencia de SQL, <mark style="background: #FFB8EBA6;">MongoDB no tiene consultas parametrizadas</mark> como defensa universal — y no puede tenerlas, porque la consulta no es una cadena con huecos sino un documento estructurado. La prevención ataca otras dos raíces: la **confusión de tipos** (la entrada se convierte en operador) y la **concatenación de cadenas** (la entrada se convierte en código o en sintaxis).

Cada uno de los [[00 - Introducción a NoSQL y MongoDB#Los tres sinks de MongoDB|tres sinks]] necesita una defensa distinta. Aplicar la del primero al tercero es lo que deja aplicaciones "sanitizadas" perfectamente explotables.

# Defensa por sink

| Sink | Causa raíz | Defensa correcta |
| - | - | - |
| Filtro de `find()`/`update()` | Confusión de tipos | **Casting de tipo** + validación de formato |
| `$where` concatenado | Concatenación de código | **Eliminar `$where`** → reescribir con operadores o `$expr` |
| Array de `aggregate()` | Estructura controlada por el cliente | **Construir el pipeline en el servidor** + allow-list recursiva |
| *(transversal)* | — | **Usuario de BD con privilegios mínimos** |

# 1 · Casting de tipo: la defensa del sink 1

<mark style="background: #ADCCFFA6;">MongoDB es *strongly typed*: si le pasas un string, lo trata como string</mark>. Forzar el tipo esperado neutraliza la inyección de operadores, porque un objeto casteado a cadena deja de ser un objeto.

```php
// Vulnerable: la entrada llega cruda al filtro
$query = new MongoDB\Driver\Query(['email' => $_POST['email'],
                                   'password' => $_POST['password']]);

// Corregido: castear a string
$query = new MongoDB\Driver\Query(['email' => strval($_POST['email']),
                                   'password' => strval($_POST['password'])]);

// Mejor: castear Y validar el formato
if (!filter_var($_POST['email'], FILTER_VALIDATE_EMAIL)) { http_response_code(400); exit; }
```

```javascript
// Node, sin Mongoose
const email = String(req.body.email ?? '');
if (!/^[^@\s]+@[^@\s]+\.[a-z]{2,}$/i.test(email)) return res.sendStatus(400);
await db.collection('users').findOne({ email });
```

```python
# Python / PyMongo — Pydantic o un cast explícito
email = str(request.json.get("email", ""))
if not EMAIL_RE.fullmatch(email):
    abort(400)
db.users.find_one({"email": email})
```

<mark style="background: #FFB86CA6;">El `strval()` de un array de PHP produce la cadena `"Array"`</mark> (con un aviso), así que `email[$ne]=x` acaba comparando contra el literal `"Array"` y no casa nada. Funciona, pero depender de ese comportamiento es frágil: valida el tipo explícitamente antes.

## En Mongoose: esquema tipado + `sanitizeFilter`

```javascript
const UserSchema = new mongoose.Schema({
  email:    { type: String, required: true, match: /^[^@\s]+@[^@\s]+$/ },
  password: { type: String, select: false },          // nunca se devuelve por defecto
  role:     { type: String, enum: ['user','admin'], default: 'user' }
  // ❌ evitar: campos Mixed/Object/Array para datos que vienen del cliente
});

mongoose.set('sanitizeFilter', true);   // envuelve los valores del filtro en $eq
```

Recordando sus límites, que son [[08 - NoSQLi en Mongoose y el stack Node#Las siete grietas del casting|siete]]: `sanitizeFilter` y el casting **no** cubren `aggregate()`, ni `populate({match})`, ni las opciones `sort`/`select`/`limit`. Y si usas `populate` con filtros del cliente, actualiza a **8.9.5 / 7.8.4 / 6.13.6** o posterior.

# 2 · Allow-list de operadores: la defensa que falta en casi todas las guías

Cuando la funcionalidad legítima **necesita** que el cliente filtre (un buscador avanzado, una API de consulta), castear no basta: hay que permitir operadores, pero solo los seguros. La implementación correcta es una allow-list **recursiva** sobre campos y operadores:

```javascript
const CAMPOS_OK    = new Set(['title', 'category', 'price', 'createdAt']);
const OPERADORES_OK = new Set(['$eq', '$in', '$gt', '$gte', '$lt', '$lte', '$and', '$or']);

function filtroSeguro(nodo, profundidad = 0) {
  if (profundidad > 5) throw new Error('filtro demasiado anidado');
  if (nodo === null || typeof nodo !== 'object') return nodo;        // escalar: ok
  if (Array.isArray(nodo)) return nodo.map(n => filtroSeguro(n, profundidad + 1));

  const salida = Object.create(null);                                // sin prototipo heredado
  for (const [clave, valor] of Object.entries(nodo)) {
    const permitida = clave.startsWith('$') ? OPERADORES_OK.has(clave)
                                            : CAMPOS_OK.has(clave);
    if (!permitida) throw new Error(`clave no permitida: ${clave}`);
    salida[clave] = filtroSeguro(valor, profundidad + 1);
  }
  return salida;
}

await Product.find(filtroSeguro(req.body.filter));
```

Tres detalles que la hacen correcta y que suelen faltar:

- <mark style="background: #FF5582A6;">**Recursiva**</mark>, no de un nivel. El fallo de [[08 - NoSQLi en Mongoose y el stack Node|CVE-2024-53900]] y el de las allow-lists de pipeline es exactamente ese.
- **Límite de profundidad**, para cortar el [[14 - Evasión de filtros y WAF en NoSQL|anidamiento]] como vector de DoS y de evasión.
- **`Object.create(null)`**, que produce un objeto sin `Object.prototype` y corta de raíz la variante de [[00 - Introducción a Prototype Pollution|prototype pollution]].

Nótese qué **no** está en la lista: `$where`, `$regex`, `$function`, `$expr`, `$lookup`, `$merge`. `$regex` queda fuera a propósito — habilita extracción ciega y ReDoS; si la búsqueda por texto es necesaria, se usa un índice de texto con `$text`, que no acepta patrones del usuario.

# 3 · `aggregate()`: nunca aceptar un pipeline del cliente

Es la regla más importante y la que menos se aplica.

```javascript
// ❌ Lo que nunca debe existir
const r = await Product.aggregate(req.body);

// ✅ Construir el pipeline en el servidor a partir de parámetros simples
const ORDEN_OK = { price: 'price', date: 'createdAt', name: 'title' };
const campo = ORDEN_OK[req.query.sort] ?? 'createdAt';
const dir   = req.query.dir === 'asc' ? 1 : -1;

const r = await Product.aggregate([
  { $match: filtroSeguro(req.body.filter) },
  { $sort:  { [campo]: dir } },
  { $limit: Math.min(parseInt(req.query.limit, 10) || 25, 100) }
]);
```

Si por requisitos de negocio hay que aceptar un pipeline, la allow-list debe descender a los **sub-pipelines** de `$facet`, `$lookup` y `$unionWith`, y prohibir siempre `$merge`, `$out`, `$function`, `$accumulator` y `$where`.

# 4 · Eliminar el JavaScript server-side

```php
// Vulnerable: $where con JS concatenado
$q = ['$where' => 'this.username === "' . $_POST['username'] . '"'];

// Corregido: operadores normales
$q = ['username' => strval($_POST['username'])];
```

Cuando la lógica comparaba dos campos del mismo documento, el reemplazo oficial es `$expr`:

```javascript
db.products.find({ $expr: { $lt: ["$price", "$cost"] } })
```

Desde **MongoDB 8.0**, `$where`, `$function` y `$accumulator` están **deprecados** y el servidor registra un warning al usarlos. Y además de reescribir, conviene apagar el motor:

```yaml
# mongod.conf
security:
  javascriptEnabled: false
```

> [!info]+ El matiz de rendimiento de `$expr`
> `$expr` **solo** aprovecha índices al comparar un campo contra una **constante**; comparar dos campos del mismo documento hace `COLLSCAN` igual que `$where`. <mark style="background: #FFB8EBA6;">La ventaja real de migrar es eliminar el motor JavaScript, no ganar un índice</mark>.

# 5 · Mínimo privilegio: la capa que contiene el daño

La única defensa que funciona **aunque la inyección exista**. Casi todas las aplicaciones Node se conectan con un usuario `readWrite` sobre la base entera; con un rol de solo lectura, `$merge` y `$out` fallan en el motor sin depender de ninguna validación de la aplicación.

```javascript
// Un usuario por aplicación, con el rol mínimo y acotado a su base
db.createUser({
  user: "app_api",
  pwd: passwordInSecretManager,
  roles: [ { role: "read", db: "app_prod" } ]       // 'read', no 'readWrite'
});

// Y un rol a medida si necesita escribir solo en algunas colecciones
db.createRole({
  role: "app_writer",
  privileges: [
    { resource: { db: "app_prod", collection: "orders" },
      actions: [ "find", "insert", "update" ] }
  ], roles: []
});
```

<mark style="background: #8000E1A6;">Esta es la medida que convierte un *critical* en un *high*</mark>: la lectura cruzada con `$lookup` sigue siendo posible, pero la creación de administradores con `$merge` no. En un informe, la ausencia de separación de privilegios en la conexión a la base merece su propio hallazgo.

El equivalente en los otros motores: *field-level security* y RBAC en [[10 - Elasticsearch y OpenSearch|Elasticsearch]], ACL por usuario en [[09 - Redis - inyección de comandos y abuso del protocolo|Redis]], `_security` por base en [[11 - CouchDB|CouchDB]], condiciones de IAM a nivel de atributo en [[13 - DynamoDB, Cassandra (CQL) y Neo4j (Cypher)|DynamoDB]], y reglas *deny-by-default* en [[12 - Firebase y Firestore|Firestore]].

# Lo que NO funciona

| Medida | Por qué no basta |
| - | - |
| Filtrar el carácter `$` del input | Se evade con [[14 - Evasión de filtros y WAF en NoSQL\|`\u0024`]], anidamiento, cambio de formato y prototype pollution. Y rompe datos legítimos con `$` |
| `express-mongo-sanitize` | **Abandonado** (2.2.0, ene-2022) y **roto en Express 5** — falla en silencio sin sanear nada |
| Escapar comillas | No hay comillas que escapar en una inyección de operadores |
| Solo un WAF | Cubre las firmas conocidas, no el pipeline ni la contaminación de prototipo |
| Validar solo el primer nivel de claves | El anidamiento lo atraviesa — el fallo de los dos CVE de Mongoose |

> [!important]+ Resumen
> <mark style="background: #FF5582A6;">(1) Nunca pasar `req.body` crudo a una consulta</mark>; (2) **tipar** cada valor y validar su formato; (3) si el cliente debe filtrar, **allow-list recursiva** de campos y operadores con límite de profundidad; (4) **nunca** aceptar un pipeline del cliente, y prohibir `$merge`/`$out`/`$function`/`$where`; (5) **mínimo privilegio** en el usuario de la base. La misma filosofía en espejo que la [[10 - Prevención de SQL Injection|prevención de SQLi]] y la [[08 - Prevención de XPath Injection|de XPath]], pero con tipos en lugar de parámetros.

> [!info]+ Fuentes
> - [OWASP — Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Injection_Prevention_Cheat_Sheet.html) · [OWASP WSTG — NoSQL Injection](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/05.6-Testing_for_NoSQL_Injection)
> - [Mongoose — `sanitizeFilter`, `trusted()` y casting](https://mongoosejs.com/docs/guide.html#sanitizeFilter)
> - [MongoDB — Built-in roles](https://www.mongodb.com/docs/manual/reference/built-in-roles/) · [`createRole`](https://www.mongodb.com/docs/manual/reference/method/db.createRole/) · [`$where` deprecado en 8.0](https://www.mongodb.com/docs/v8.0/reference/operator/query/where/) · [`javascriptEnabled`](https://www.mongodb.com/docs/manual/reference/configuration-options/#mongodb-setting-security.javascriptEnabled)
