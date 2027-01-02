---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Bypass de autenticación sin inyectar sintaxis: truncado silencioso de columnas, coerción de tipos del motor y comparación laxa de contraseñas"
Fecha de actualización: 2026-12-10
Nota previa: "[[13 - Dialectos menos comunes - SQLite y Oracle]]"
Nota siguiente: "[[15 - Playbook de SQL Injection avanzada]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---
No toda vulnerabilidad en la frontera aplicación-base de datos es una SQL injection. Hay una familia de bypass que **no inyecta sintaxis** —no hay comilla que romper— sino que abusa de cómo el motor **trunca cadenas y coacciona tipos**. Son sutiles, sobreviven a la parametrización (porque no son inyección) y aparecen en registros y logins. Cierran el módulo porque comparten el objetivo de la [[02 - Subvertir la lógica de consulta|subversión de lógica]] por otra vía.

# SQL truncation attack

El escenario clásico: una web donde el registro impide crear un segundo usuario `admin` ("username ya existe"), pero quieres secuestrar esa cuenta. El fallo está en el desajuste entre **la validación de la aplicación** y **la longitud de la columna**.

Supón que la columna es `VARCHAR(20)` y la app comprueba la disponibilidad del nombre tal cual lo recibe. Registras:

```text
username = "admin                     x"   (admin + 25 espacios + x, > 20 chars)
```

Lo que ocurre, paso a paso:

1. La app comprueba "¿existe `admin{espacios}x`?" → no existe → lo acepta.
2. El `INSERT` lo escribe en un `VARCHAR(20)`. <mark style="background: #FF5582A6;">MySQL, por defecto, **trunca** el valor a 20 caracteres en lugar de rechazarlo</mark>, y además elimina los espacios finales.
3. Lo almacenado queda en `admin` (o `admin` con algún espacio, según el largo exacto).

<mark style="background: #8000E1A6;">Resultado: existen dos filas que, al compararse con `WHERE username='admin'`, colisionan</mark>. Según la app, acabas de crear una cuenta cuyo login efectivo es `admin`, y le has puesto **tu** contraseña. El login posterior con `admin` + tu contraseña puede devolver tu fila.

> [!warning]+
> El comportamiento depende del modo SQL. <mark style="background: #FFB8EBA6;">Con `STRICT_TRANS_TABLES`/`STRICT_ALL_TABLES` activo (el **default** en MySQL 5.7+ y 8.0), el truncado lanza un **error**, no un warning</mark>, y el ataque falla. Sobrevive en instalaciones con el modo estricto desactivado, en MySQL antiguo, y en algunos MariaDB mal configurados. La comprobación: si registrar un nombre larguísimo da error, hay modo estricto; si lo acepta y lo guarda cortado, eres vulnerable.

El mismo principio con otras variantes: inyectar un byte nulo (`admin\x00`) o caracteres de control que la app no normaliza pero el motor sí recorta.

# Type juggling en la consulta (coerción del motor)

MySQL y SQLite tienen tipado **laxo**: comparar una cadena con un número coacciona la cadena a número, leyendo hasta el primer carácter no numérico.

```sql
SELECT * FROM users WHERE id = '1abc';   -- MySQL: '1abc' -> 1, devuelve el usuario 1 (con warning)
SELECT * FROM users WHERE id = '1 OR 1'; -- '1 OR 1' -> 1 por coerción, no por inyección
```

<mark style="background: #ADCCFFA6;">Esto habilita bypasses que parecen inyección pero no lo son</mark>: un parámetro `id` parametrizado como string que se compara contra una columna numérica puede devolver filas inesperadas por coerción. No es explotable como SQLi (está parametrizado), pero sí para saltarse comprobaciones de pertenencia o de estado.

El caso que de verdad importa es la comparación de **tokens y contraseñas en la propia consulta**:

```sql
-- Token de reset comparado como número por coerción
SELECT * FROM resets WHERE token = 0;    -- en MySQL, casa con tokens que empiezan por letra ('abc' -> 0)
```

Si una app compara un token alfanumérico contra un `0` numérico, **todos** los tokens que no empiezan por dígito coaccionan a `0` y colisionan. Es un fallo real de lógica de reset de contraseña.

# Type juggling en la aplicación (el `0e` y el `==`)

Fuera de la consulta, PHP arrastra el caso más famoso, y conviene conocerlo porque aparece pegado a logins con hashes en base de datos. <mark style="background: #FF5582A6;">La comparación laxa `==` de PHP trata dos cadenas con forma `0e<dígitos>` como `0 == 0`</mark>:

```php
if ($hash_db == $hash_input) { /* login */ }   // == laxo, no ===
// "0e1137126905" == "0e5789abc..."  ->  true   (ambos son "cero elevado a algo")
```

Los llamados *magic hashes*: ciertas entradas cuyo MD5/SHA-1 tiene la forma `0e[0-9]+`. Si dos hashes así se comparan con `==`, el login pasa aunque las contraseñas sean distintas. La defensa es `===` (comparación estricta) o `hash_equals()`. <mark style="background: #8000E1A6;">Técnicamente no es SQL, pero el patrón —la base de datos devuelve un hash y la app lo compara mal— vive en el mismo login que atacas con SQLi</mark>, así que se prueba en el mismo sitio.

# Cómo detectarlos

| Vulnerabilidad | Sonda | Señal |
| - | - | - |
| SQL truncation | Registrar `nombre` + muchos espacios + sufijo | Se acepta y el login con `nombre` corto devuelve tu cuenta |
| Coerción en `id` | `id=1abc`, `id=1 ` | Devuelve el registro `1` sin error |
| Token coaccionado | `token=0`, `token=0e1` | Casa con tokens que no empiezan por dígito |
| Magic hash (`0e`) | Contraseña cuyo hash es `0e...` | Login con hash distinto pasa |

> [!info]+
> Estos ataques comparten una lección con toda la sección: <mark style="background: #FFB86CA6;">la seguridad de la frontera aplicación/BD no termina en parametrizar</mark>. El truncado, la coerción de tipos y la comparación laxa pasan por debajo de los prepared statements porque no son inyección de sintaxis, sino desajustes entre lo que la app cree que guarda/compara y lo que el motor hace realmente. Validar longitud y tipo **antes** de la consulta, usar comparación estricta y almacenar hashes como binario los cierran.

Con esto se cierra el módulo de SQLi avanzada y el recorrido completo de SQL injection, de los [[00 - Introducción a SQL Injection|fundamentos]] a la evasión. La cara transversal —evasión de WAF, oráculos no convencionales, detección y arsenal— vive en el sub-tema [[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]].

> [!info]+ Fuentes
> - [MySQL 8.4 — `sql_mode` y `STRICT_TRANS_TABLES`](https://dev.mysql.com/doc/refman/8.4/en/sql-mode.html#sqlmode_strict_trans_tables) (truncado: error con modo estricto, por defecto desde 5.7)
> - [MySQL — Type Conversion in Expression Evaluation](https://dev.mysql.com/doc/refman/8.4/en/type-conversion.html) (coerción string→número)
> - [PHP — Comparison operators y type juggling](https://www.php.net/manual/en/language.operators.comparison.php) · [PHP magic hashes (research)](https://www.whitehatsec.com/blog/magic-hashes/)
