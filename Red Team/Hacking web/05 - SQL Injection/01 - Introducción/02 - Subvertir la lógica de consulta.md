---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Alterar la lógica de la consulta existente en lugar de inyectar una nueva: precedencia de operadores, lógica ternaria y qué hace la app cuando devuelves N filas"
Fecha de actualización: 2026-12-10
Nota previa: "[[01 - Detección de SQL Injection]]"
Nota siguiente: "[[03 - Uso de comentarios]]"
Area: "[[SQL Injection.base|SQL Injection]]"
---
El primer uso práctico de una SQL injection no es ejecutar consultas completas, sino **alterar la lógica** de la consulta existente para que devuelva lo que nos interesa. El caso canónico es el [[09 - Bypass de autenticación - modificación de parámetros|bypass de autenticación]]: lograr iniciar sesión sin conocer la contraseña, abusando del operador `OR`. Asume que ya hemos confirmado el punto de inyección y su contexto siguiendo la [[01 - Detección de SQL Injection|metodología de detección]].

# El escenario: un login vulnerable

Un panel de administración valida credenciales con una consulta que combina usuario y contraseña mediante `AND`:

```sql
SELECT * FROM logins WHERE username='admin' AND password='p@ssw0rd';
```

Si el DBMS devuelve una fila, las credenciales son válidas y el código PHP da por buena la sesión. Con la contraseña incorrecta, el `AND` evalúa a `false` y no se devuelve ninguna fila: login fallido. <mark style="background: #ADCCFFA6;">El objetivo del atacante es forzar que la condición del `WHERE` sea siempre verdadera</mark>, independientemente de usuario y contraseña.

# La herramienta: precedencia de operadores

Todo el bypass se apoya en **el orden en que el motor evalúa los operadores**. En MySQL, de mayor a menor precedencia, la parte que nos interesa es:

| Prioridad | Operadores |
| - | - |
| 1 (más alta) | Comparación: `=`, `<>`, `<`, `>`, `LIKE`, `IN`, `IS` |
| 2 | `BETWEEN`, `CASE WHEN` |
| 3 | `NOT` |
| 4 | `AND`, `&&` |
| 5 | `XOR` |
| 6 (más baja) | `OR`, `||` |

<mark style="background: #8000E1A6;">Que `AND` ligue más fuerte que `OR` es exactamente lo que hace explotable el login</mark>: el `AND password=...` queda atrapado en su propio sub-término, y el `OR` que inyectamos se evalúa **al final**, sobre el resultado ya cocinado. Si la precedencia fuera la inversa, el payload clásico no funcionaría.

# Inyección con `OR`

Explotamos esa precedencia: basta con que exista **una** condición verdadera unida por `OR` para que toda la cláusula sea verdadera. La condición universalmente verdadera es `'1'='1'`.

Para mantener un número **par de comillas** y no romper la sintaxis, se omite la última comilla del payload, dejando que la comilla original de la consulta la cierre. Inyectando `admin' or '1'='1` en el usuario:

```sql
SELECT * FROM logins WHERE username='admin' or '1'='1' AND password='something';
```

La evaluación, respetando la precedencia:

![Diagrama de la lógica de la inyección OR: la condición '1'='1' unida por OR hace verdadera toda la cláusula WHERE pese a que la contraseña es falsa.](03 - Archivos/Images/Web-Pentesting/SQL-Injection/or_inject_diagram.png)

1. **`AND` primero**: `'1'='1' AND password='something'` → `True AND False` → `False`.
2. **`OR` después**: `username='admin' OR False` → `True`, porque el usuario `admin` existe.

El resultado es una fila válida y la sesión se concede como `admin`.

# Bypass sin un usuario válido

¿Y si no conocemos ningún nombre de usuario? Con `notAdmin' or '1'='1` la query falla: `notAdmin` no existe, así que el `OR` queda `False OR False = False`. <mark style="background: #FFB8EBA6;">La solución es inyectar también un `OR` en el campo de contraseña</mark>, de modo que el último operando sea verdadero por sí solo:

```sql
SELECT * FROM logins WHERE username='' OR '1'='1' AND password='' OR '1'='1';
```

Aquí el `OR '1'='1'` final es verdadero independientemente de todo lo anterior, así que el `WHERE` devuelve **todas** las filas de la tabla.

# Qué hace la aplicación con N filas (el paso que decide el payload)

Aquí está la diferencia entre un bypass que funciona y uno que falla silenciosamente. Lo que devuelve el motor es un *result set*; lo que decide el acceso es **el código de la aplicación** que lo consume. Tres patrones habituales, con tres consecuencias distintas:

| Código de la app | Con 0 filas | Con 1 fila | Con N filas |
| - | - | - | - |
| `if ($r->num_rows > 0)` | Falla | Entra | **Entra** (como la primera fila) |
| `if ($r->num_rows == 1)` | Falla | Entra | **Falla** |
| `$row = $r->fetch_assoc(); if ($row)` | Falla | Entra | **Entra** (primera fila) |

<mark style="background: #FF5582A6;">El patrón `== 1` es el que arruina el payload clásico</mark>, y es más común de lo que parece porque los desarrolladores lo escriben precisamente para "protegerse". La respuesta es forzar exactamente una fila:

```sql
' OR 1=1 LIMIT 1-- -
' OR 1=1 ORDER BY id LIMIT 1 OFFSET 0-- -
```

Y si quieres elegir **a quién** suplantar en lugar de aceptar la primera fila, el `OFFSET` es el mando: `LIMIT 1 OFFSET 3` entra como el cuarto usuario. Esto convierte el bypass en una enumeración de cuentas.

> [!important]+
> Cuando la consulta devuelve múltiples filas y el código toma la primera, se suele autenticar como el `id` más bajo —habitualmente `admin`—. <mark style="background: #FFB86CA6;">Por eso `' OR '1'='1` no solo salta el login, sino que tiende a loguear como administrador</mark>. Es un efecto colateral del `ORDER BY` implícito del *storage engine*, no una garantía.

> [!info]+
> No todo bypass de login es inyección de sintaxis: el **truncado de columnas** y el **type juggling** del propio motor logran el mismo efecto —autenticarse como otro usuario— sin una sola comilla. Ese vector, que sobrevive incluso a los prepared statements, vive en [[14 - Truncation y type juggling en autenticación]].

# Cuando el hash se compara en la aplicación, no en SQL

El patrón moderno correcto no mete la contraseña en la consulta en absoluto:

```php
$q = "SELECT id, username, password_hash FROM users WHERE username = ?";
// ... y después, en PHP:
if (password_verify($_POST['pass'], $row['password_hash'])) { /* entra */ }
```

Si aquí hubiera una SQLi (porque el `username` sí se concatena), <mark style="background: #FFB8EBA6;">el bypass con `OR` no sirve de nada</mark>: la comparación del hash ocurre fuera del alcance de la inyección. La técnica correcta es **fabricar la fila** con un `UNION`, poniendo un hash cuya contraseña conocemos:

```sql
' UNION SELECT 1,'admin','$2y$10$<hash bcrypt de "hola">'-- -
```

El motor devuelve nuestra fila sintética, `password_verify('hola', ...)` da `true`, y la aplicación nos autentica. <mark style="background: #8000E1A6;">Es el puente entre este capítulo y el siguiente: la subversión de la lógica y el `UNION` no son técnicas alternativas, se combinan</mark>. Requiere conocer el número y orden de columnas que la app lee — ver [[05 - Inyección UNION]].

# El `NULL` que rompe payloads

SQL no usa lógica binaria sino **ternaria**: `TRUE`, `FALSE` y `NULL` (desconocido). Las reglas que importan:

- `NULL = NULL` evalúa a `NULL`, **no** a `TRUE`. Para comparar nulos hay que usar `IS NULL`.
- `TRUE OR NULL` → `TRUE`; pero `FALSE OR NULL` → `NULL`, que el `WHERE` trata como falso.
- `NOT NULL` → `NULL`.

<mark style="background: #FF5582A6;">Esto explica un fallo desconcertante</mark>: un oráculo booleano construido sobre una columna que puede ser nula devuelve "falso" tanto cuando la condición es falsa como cuando es desconocida, y la extracción se corrompe en silencio. La defensa es anclar la condición a un literal (`AND 1=1`) o envolverla (`AND COALESCE(col,'') = 'x'`).

# Más allá del login: subvertir una comprobación de autorización

El `WHERE` que más se inyecta en bug bounty no es el del login, es el de la **autorización por propietario**:

```sql
SELECT * FROM invoices WHERE id = $id AND owner_id = 42;
```

Con `id = 7 OR 1=1`, la restricción de propietario desaparece y la consulta devuelve las facturas de todos. <mark style="background: #FFB86CA6;">El resultado es un IDOR masivo obtenido a través de la SQLi</mark>, y suele puntuar más alto que el volcado de la tabla de usuarios porque afecta a datos de negocio reales.

> [!danger]+
> El mismo razonamiento aplicado a un `UPDATE` o un `DELETE` es **destructivo**: `DELETE FROM sessions WHERE id=$x` con `1 OR 1=1` borra todas las sesiones de la plataforma. <mark style="background: #FF5582A6;">Antes de inyectar `OR` en un parámetro, averigua qué verbo SQL lo consume</mark>: si la petición es un `POST`/`DELETE` que modifica estado, usa `AND` para el diagnóstico y nunca `OR`. Es la misma razón por la que `--risk=3` de sqlmap es peligroso.

# La realidad en 2026

> [!warning]+
> Este bypass es **didáctico**, pero raro en producción moderna: un login bien escrito usa consultas parametrizadas (la entrada nunca altera la estructura) y contraseñas con hash —comparar `password='...'` en texto plano ya es un *smell*—. <mark style="background: #8000E1A6;">Donde sigue funcionando es en aplicaciones legacy, paneles internos, dispositivos embebidos (routers, NAS, cámaras) y back-offices a medida</mark>, precisamente los objetivos donde un pentester encuentra más fruta madura. Cuando aparece, el impacto es total: acceso administrativo sin credenciales.

> [!info]+
> Existe un catálogo amplio de payloads de bypass, cada uno adaptado a una estructura de query distinta (comillas dobles, paréntesis, comentarios de distinto motor). La referencia de facto es la sección *Authentication Bypass* de [PayloadsAllTheThings](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/SQL%20Injection). Probarlos en orden, observando el cambio de comportamiento, es más rápido que razonar la query a ciegas.

La técnica que generaliza el bypass —y que evita tener que equilibrar comillas manualmente— es comentar el resto de la consulta original: [[03 - Uso de comentarios]].

> [!info]+ Fuentes
> - [MySQL 8.4 Reference Manual — Operator Precedence](https://dev.mysql.com/doc/refman/8.4/en/operator-precedence.html) (tabla de precedencia)
> - [MySQL — Working with NULL Values](https://dev.mysql.com/doc/refman/8.4/en/working-with-null.html) (lógica ternaria y `IS NULL`)
> - [PortSwigger — Subverting application logic](https://portswigger.net/web-security/sql-injection#subverting-application-logic)
