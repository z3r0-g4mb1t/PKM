---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Comentar el resto de la consulta en lugar de equilibrar comillas: sintaxis por motor, por qué MySQL exige el espacio, y cuándo comentar rompe la query"
Fecha de actualización: 2026-12-10
Nota previa: "[[02 - Subvertir la lógica de consulta]]"
Nota siguiente: "[[04 - La cláusula UNION]]"
Area: "[[SQL Injection.base|SQL Injection]]"
---
Equilibrar comillas manualmente para que la consulta inyectada quede válida es frágil. La técnica que generaliza la explotación es **comentar** el resto de la consulta original: todo lo que venga después del payload se ignora, evitando errores de sintaxis sin importar qué columnas o condiciones quedaban por evaluar. Es la herramienta que convierte un [[02 - Subvertir la lógica de consulta|bypass]] tentativo en uno fiable.

# Comentarios en SQL

*MySQL* admite tres formas de comentario:

| **Sintaxis** | **Tipo** | **Nota**                                                                                         |
| ------------ | -------- | ------------------------------------------------------------------------------------------------ |
| `-- `        | Línea    | Requiere un espacio tras los dos guiones.                                                        |
| `#`          | Línea    | En URL hay que codificarlo como `%23`.                                                           |
| `/* */`      | En línea | Poco usado en SQLi básica; clave para [[05 - Bypass de caracteres comunes\|evasión de filtros]]. |

> [!warning]+
> Dos guiones **no bastan** para iniciar un comentario en MySQL: <mark style="background: #FF5582A6;">tiene que haber un espacio después</mark> (`-- `). Como los espacios finales son invisibles y se pierden con facilidad, <mark style="background: #ADCCFFA6;">la convención es escribir</mark> `-- -`: <mark style="background: #FFB86CA6;">el guion final hace visible que hay un espacio</mark>. En una URL, ese espacio se codifica como `+` (`--+`) o se usa `-- -`. Y si el payload va en la barra del navegador, el `#` se interpreta como ancla de fragmento y **no llega al servidor**: <mark style="background: #FF5582A6;">hay que enviarlo como `%23`.</mark>

## Por qué MySQL exige ese espacio

No es un capricho ni un bug: es una desviación **deliberada** del SQL estándar. El manual de MySQL lo justifica con el caso de las consultas generadas automáticamente, donde aparecen expresiones como `payment-:amount` y el parámetro vale un número negativo. Al sustituirlo, la cadena queda `payment--1`. <mark style="background: #8000E1A6;">Si `--` abriera comentario sin más, esa resta legítima se convertiría en medio query comentado</mark>. Exigiendo un espacio, `payment--1` sigue siendo "menos menos uno" y `payment-- 1` es un comentario.

La consecuencia operativa: **MySQL es el único de los grandes motores con esta regla**. En MSSQL, PostgreSQL, Oracle y SQLite, `--` abre comentario sin espacio. Un payload portable usa siempre `-- -`, que funciona en los cinco.

# Bypass de autenticación con comentarios

Volviendo al login vulnerable, inyectar `admin'-- -` como usuario produce:

```sql
SELECT * FROM logins WHERE username='admin'-- ' AND password='something';
```

La comilla cierra el literal del usuario y `-- -` comenta toda la comprobación de contraseña. La consulta efectiva queda en `WHERE username='admin'`, devuelve la fila del admin y la sesión se concede. <mark style="background: #ADCCFFA6;">Comentar es más robusto que el `OR` porque no depende de la estructura del resto de la query</mark>: **la elimina**.

# Cuándo comentar rompe la consulta

La frase anterior tiene una excepción importante, y es el error más frecuente al pasar del laboratorio a una app real. Comentar solo es seguro si **todo lo que viene después del punto de inyección es opcional**. Si la inyección está en una posición de la que depende el resto, el comentario se lleva por delante algo imprescindible:

| Dónde inyectas | Qué hay después | ¿`-- -` funciona? |
| - | - | - |
| Valor del `WHERE` | nada, o más condiciones | **Sí** |
| Lista de columnas (`SELECT $x FROM t`) | el `FROM` | **No** en MSSQL/PostgreSQL/Oracle; sí en MySQL y SQLite |
| `ORDER BY $x` | `LIMIT`, `OFFSET` | Sí, pero pierdes la paginación |
| Nombre de tabla (`FROM $x`) | el `WHERE` | Sí, pero devuelve todas las filas |
| Dentro de una subconsulta `(...)` | el paréntesis de cierre | **No**: hay que cerrarlo tú |

<mark style="background: #FF5582A6;">El caso del `SELECT` sin `FROM` es la razón por la que el fingerprint del motor va antes que la elección del payload</mark>: MySQL y SQLite aceptan `SELECT 1` suelto, Oracle exige `FROM dual`, y MSSQL/PostgreSQL aceptan `SELECT 1` pero no un `SELECT col` sin origen.

# Manejar paréntesis

Las consultas reales a veces agrupan condiciones entre paréntesis, que <mark style="background: #ADCCFFA6;">tienen mayor precedencia</mark>:

```sql
SELECT * FROM logins WHERE (username='admin' AND id > 1) AND password='...';
```

Aquí dos defensas se combinan: el `id > 1` impide entrar como `admin` (cuyo `id` es 1) y la contraseña se **hashea** antes de la consulta. <mark style="background: #FFB8EBA6;">Hashear impide el bypass `OR` clásico</mark> por el campo de contraseña (el hash hexadecimal no rompe la sintaxis), pero no eliminaría una SQLi latente si ese hash se concatenara sin parametrizar. Inyectar `admin'-- -` falla con error de sintaxis: hay un paréntesis abierto que queda sin cerrar.

```sql
SELECT * FROM logins WHERE (username='admin'-- ' AND id > 1) AND password='...';
```

<mark style="background: #FF5582A6;">La solución es cerrar el paréntesis dentro del propio payload</mark>: `admin')-- -`.

```sql
SELECT * FROM logins WHERE (username='admin')-- ' AND id > 1) ...
```

La consulta efectiva se reduce a `WHERE (username='admin')` y devuelve la fila del admin, saltándose tanto la restricción de `id` como la del hash.

## La escalera de paréntesis

Como no tenemos el código fuente, averiguar cuántos paréntesis hay que cerrar se hace por **prueba sistemática**, no por intuición. Se envía la misma sonda añadiendo un cierre cada vez y se observa cuándo desaparece el error de sintaxis:

```text
admin'-- -        → error: falta un )
admin')-- -       → sin error  ✅ un nivel de paréntesis
admin'))-- -      → error: ) de más
```

<mark style="background: #8000E1A6;">El payload que deja de dar error es el que te revela la estructura real de la consulta</mark>, y es información que luego reutilizas en todos los demás payloads del mismo parámetro. Lo mismo vale para el delimitador: prueba `'`, `"`, `` ` `` y sin comillas antes de dar el contexto por cerrado. Es exactamente lo que sqlmap llama *boundaries*, y lo que su `--level` amplía.

# Terminadores alternativos

Cuando el guion o la almohadilla están filtrados, quedan opciones según el transporte:

| Transporte | Terminador que funciona | Por qué |
| - | - | - |
| Query string de URL | `--+`, `--%20-`, `%23` | El `+` decodifica a espacio; `#` sin codificar se queda en el navegador |
| Cuerpo POST `form-urlencoded` | `-- -`, `%23` | Igual que la URL |
| Cuerpo JSON | `-- -`, `\u0023` | No hay decodificación de `+`; el `+` **no** vale como espacio |
| Cabecera HTTP | `-- -` | Sin decodificación: el espacio va literal |

> [!warning]+
> El error clásico: copiar un payload con `--+` de un *write-up* de CTF y pegarlo en el cuerpo JSON de una API. <mark style="background: #FF5582A6;">En JSON el `+` es un `+` literal, así que el comentario queda `--+` sin espacio y MySQL lo lee como resta</mark>. Siempre `-- -` en JSON.

Si el filtro bloquea comentarios por completo, la salida es **equilibrar** en lugar de comentar: cerrar las comillas y añadir una condición que absorba el resto (`admin' AND 'x'='x`). Es más trabajo pero no requiere ningún carácter especial más allá de la comilla.

> [!info]+
> **Comentarios por motor**, útil para el `fingerprinting` y la portabilidad de payloads:
> - **MySQL/MariaDB**: `-- ` (con espacio), `#`, `/* */`.
> - **MSSQL**: `--` (no exige espacio) y `/* */`. Soporta comentarios **anidados**.
> - **PostgreSQL**: `--` y `/* */`, también anidados.
> - **Oracle**: `--` y `/* */`.
> - **SQLite**: `--` y `/* */`. Un `/*` sin cerrar es válido: comenta hasta el final.

# El comentario ejecutable de MySQL

`/*! ... */` no es un comentario: <mark style="background: #ADCCFFA6;">es código que MySQL ejecuta y cualquier otro motor ignora</mark>. Su forma útil para evasión lleva una **versión de 5 dígitos** (`MMmmpp`): `/*!50000UNION*/` se ejecuta si la versión es ≥ 5.00.00. Como casi cualquier MySQL en producción supera esa cifra, en la práctica siempre se ejecuta — y mientras tanto, <mark style="background: #FFB86CA6;">una firma de WAF que busque la palabra `UNION` seguida de espacio no ve nada</mark>.

```sql
' /*!50000UNION*/ /*!50000SELECT*/ 1,2,3-- -
'/**/UNION/**/SELECT/**/1,2,3-- -
```

El segundo truco del comentario en línea es **sustituir espacios** cuando un filtro los bloquea. Ambos se desarrollan, con sus límites y lo que los WAF modernos ya detectan, en [[02 - Evasión de filtros y WAF a fondo]] y en [[05 - Bypass de caracteres comunes]].

Comentar y subvertir la lógica son manipulaciones de la consulta existente. El siguiente salto cualitativo es **inyectar consultas completas** para extraer datos de cualquier tabla, empezando por entender la [[04 - La cláusula UNION]].

> [!info]+ Fuentes
> - [MySQL 8.4 Reference Manual — Comment Syntax](https://dev.mysql.com/doc/refman/8.4/en/comments.html) (la exigencia del espacio tras `--` y su justificación con `payment-:amount`)
> - [MySQL — Comments in Comment Syntax](https://dev.mysql.com/doc/refman/8.4/en/comments-in-comment.html) (semántica de `/*!NNNNN ... */` y el formato de 5 dígitos)
> - [PostgreSQL — Comments](https://www.postgresql.org/docs/current/sql-syntax-lexical.html#SQL-SYNTAX-COMMENTS) (anidamiento de `/* */`)
