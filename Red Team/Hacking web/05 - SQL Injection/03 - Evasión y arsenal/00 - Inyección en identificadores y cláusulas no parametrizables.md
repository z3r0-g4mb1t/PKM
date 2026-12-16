---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El sink nº1 que sobrevive a prepared statements y ORMs: ORDER BY, LIMIT y nombres de tabla o columna, con el CASE WHEN que extrae a ciegas por el orden"
Fecha de actualización: 2026-12-10
Nota previa:
Nota siguiente: "[[01 - Oráculos no convencionales]]"
Area: "[[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]]"
---
Si una aplicación moderna sigue teniendo SQLi, lo más probable es que esté **aquí**. <mark style="background: #ADCCFFA6;">Los prepared statements y los ORM parametrizan **valores**, pero no pueden parametrizar la **estructura** de la consulta</mark>: el nombre de una tabla o columna, la columna por la que se ordena, la dirección `ASC`/`DESC`, el `LIMIT`. Esas partes se siguen construyendo concatenando, y es el sink que sobrevive a todo lo demás. Esta nota abre el sub-tema transversal de evasión y arsenal.

# Por qué no se puede parametrizar

Un marcador (`?`, `$1`) ocupa el lugar de un **literal**, y el motor lo trata como dato ya con el plan de ejecución construido. Un identificador —`users`, `created_at`, `ASC`— forma parte de ese plan: el optimizador necesita conocerlo **antes** de planificar. <mark style="background: #8000E1A6;">Pedirle al driver que parametrice un nombre de columna es pedirle que planifique una consulta cuya estructura aún no conoce; por eso ningún motor lo permite</mark>. La consecuencia operativa: donde haya un identificador dinámico, o hay una allowlist en el código, o hay inyección. No hay término medio.

# Dónde aparece (ordenado por frecuencia real)

| Sink | Forma típica | De dónde sale el dato |
| - | - | - |
| `ORDER BY <col>` | tablas ordenables de la UI | `?sort=name` |
| `ASC`/`DESC` | el toggle de orden | `?dir=desc` |
| `LIMIT`/`OFFSET` | paginación | `?page=3&size=20` |
| Nombre de columna | filtros/proyección dinámica | `?filter=email` |
| Nombre de tabla/esquema | multi-tenant, informes | `?report=sales_2026` |

`ORDER BY` es, con diferencia, el más común: casi toda tabla con cabeceras clicables lo construye concatenando, y los frameworks no ofrecen una forma parametrizada de hacerlo.

# Detección: no hay comilla que romper

Aquí cambia el método de [[01 - Detección de SQL Injection|detección]] habitual. En un `ORDER BY <col>` o `LIMIT` el dato **no va entre comillas**, así que una `'` no rompe nada o da un error distinto. Las sondas:

```sql
-- ORDER BY: el motor NO acepta operadores lógicos aquí
?sort=1          -> ordena por la primera columna (número de columna, válido)
?sort=(SELECT 1) -> en MySQL/PG ordena por una constante: sin cambio visible pero sin error
?sort=1,(SELECT 1 FROM nonexistent) -> error si el motor evalúa la subconsulta
```

<mark style="background: #FF5582A6;">La señal de oro es el diferencial de orden</mark>: `?sort=name` y `?sort=email` deben devolver las filas en orden distinto; si puedes meter una expresión que ordene condicionalmente, tienes oráculo. Un test inequívoco que no destruye nada:

```sql
?sort=(CASE WHEN (1=1) THEN name ELSE email END)   -- ordena por name
?sort=(CASE WHEN (1=2) THEN name ELSE email END)   -- ordena por email
```

Si el orden de la respuesta cambia entre los dos, el `ORDER BY` es inyectable.

# Explotación: el `CASE WHEN` en subconsulta

PortSwigger lo documenta con claridad: <mark style="background: #ADCCFFA6;">en la posición de `ORDER BY` el motor **no** acepta `UNION`, `WHERE`, `AND` ni `OR`</mark> —no es una expresión booleana, es una especificación de orden—. La técnica es envolver un `CASE WHEN` en una subconsulta cuyo **resultado de ordenación** dependa de la condición:

```sql
-- Oráculo booleano por ORDER BY (MySQL / PostgreSQL)
ORDER BY (SELECT CASE WHEN (<cond>) THEN name ELSE id END FROM dual)
-- Variante que provoca error si la condición es verdadera (error como oráculo)
ORDER BY (SELECT CASE WHEN (<cond>) THEN 1 ELSE 1/0 END)
-- Time-based si no hay diferencia de orden observable (PostgreSQL)
ORDER BY (SELECT 1 FROM (SELECT CASE WHEN (<cond>) THEN pg_sleep(3) ELSE pg_sleep(0) END) x)
```

Cada petición extrae un bit, exactamente como un [[03 - Diseño del oráculo booleano|oráculo]] cualquiera; solo cambia el canal (el orden de las filas) y la forma del payload. Synack publicó un writeup clásico de esto en PostgreSQL. <mark style="background: #FFB86CA6;">El `ORDER BY` puede además transmitir más de un bit por petición</mark>: con varias columnas en el `CASE`, el orden codifica varios estados — ver [[05 - Optimización de la extracción|canales de más de dos estados]].

> [!warning]+
> **MSSQL** es más restrictivo en `ORDER BY`: no admite subconsultas correlacionadas arbitrarias en todas las posiciones y a veces exige `TOP` o una CTE. El patrón portable que funciona es el `CASE WHEN` que devuelve una de dos columnas existentes; si el motor rechaza la subconsulta, cae al oráculo por error (`1/0`) o por tiempo, que no dependen del resultado de orden.

# Nombres de tabla y columna

Cuando el identificador inyectable es un nombre, no una expresión, el payload es más directo pero más frágil (no puedes usar comillas ni comentarios con la misma libertad):

```sql
-- ?table=users -> SELECT * FROM users
?table=users WHERE 1=1 UNION SELECT ...   -- si el nombre va al final de la query
?col=id FROM users-- -                     -- si va en la lista de SELECT
```

A menudo el truco es **cerrar la consulta y abrir la tuya**, porque el identificador suele estar al final. La viabilidad depende de qué venga después en la query original — exactamente el análisis de [[03 - Uso de comentarios|dónde comentar rompe la consulta]].

# `LIMIT` y `OFFSET`

Inyectables pero limitados: tras `LIMIT` el motor solo espera números y, en MySQL, poco más. MySQL permite `LIMIT 1 PROCEDURE ANALYSE(...)` (histórico, vector de error-based en versiones viejas) y, en algunos casos, una subconsulta. Lo más productivo suele ser que el `OFFSET` controlable te deje **paginar datos que no deberías ver** (un IDOR de paginación), más que una inyección de sintaxis completa.

> [!info]+
> La defensa, que conviene conocer para reconocer cuándo **no** es explotable: una *allowlist* que mapea la entrada a un identificador fijo del código (`{'fecha':'created_at', ...}[input]`). Si ves que solo un conjunto cerrado de valores produce efecto y el resto cae a un `ORDER BY` por defecto, hay allowlist y el sink está cerrado — ver [[09 - Mitigación de SQL Injection|mitigación]].

El `ORDER BY` como oráculo es un ejemplo de canal no estándar. La nota siguiente cataloga **todos** los canales con los que se construye un oráculo cuando el contenido directo no sirve: [[01 - Oráculos no convencionales]].

> [!info]+ Fuentes
> - [PortSwigger — SQL injection in ORDER BY](https://portswigger.net/support/sql-injection-in-oracle-order-by-clause) y [cheat sheet, sección ORDER BY](https://portswigger.net/web-security/sql-injection/cheat-sheet) (`CASE WHEN` en subconsulta; no se aceptan `UNION`/`AND`/`OR`)
> - [OWASP — Prepared statements no cubren identificadores](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html#defense-option-4-allow-list-input-validation) (allowlist para `ORDER BY`)
