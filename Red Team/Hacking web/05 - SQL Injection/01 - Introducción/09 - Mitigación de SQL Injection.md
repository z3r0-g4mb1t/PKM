---
tags:
  - Web/Red-Team
  - SQLi
  - Seguridad/Prevencion-Vulnerabilidad
  - Tipo/Defensa
Descripción: "Qué detiene de verdad una SQLi y qué solo lo parece: el protocolo de los prepared statements, los huecos que dejan y las capas que los cubren"
Fecha de actualización: 2026-12-10
Nota previa: "[[08 - Escritura de archivos]]"
Nota siguiente: "[[10 - Playbook de SQL Injection]]"
Area: "[[SQL Injection.base|SQL Injection]]"
---
Conocer las defensas no es solo cosa de desarrolladores: para un atacante, entender exactamente qué detiene una SQLi —y qué no— es lo que permite [[02 - Evasión de filtros y WAF a fondo|evadirlas]]. Esta es la nota de referencia de mitigación para todo el tema; los módulos avanzados ([[01 - Introducción a Blind SQL Injection|Blind]], avanzado) remiten aquí y añaden solo matices propios. Las defensas se ordenan de la más efectiva a la complementaria.

# Consultas parametrizadas — la defensa real, y por qué funciona

<mark style="background: #ADCCFFA6;">La solución correcta y definitiva es separar el código de los datos mediante consultas parametrizadas</mark>: la estructura de la query se define con marcadores (`?`) y los valores del usuario se envían aparte, sin poder alterar la sintaxis.

```php
$query = "SELECT * FROM logins WHERE username=? AND password=?";
$stmt = mysqli_prepare($conn, $query);
mysqli_stmt_bind_param($stmt, 'ss', $username, $password);
mysqli_stmt_execute($stmt);
```

La razón por la que esto es inmune, y no simplemente "más seguro", está en el **protocolo**. Un *prepared statement* real son dos viajes al servidor:

```text
1) COM_STMT_PREPARE  →  "SELECT * FROM logins WHERE username=? AND password=?"
   El servidor parsea, valida y construye el plan de ejecución. Devuelve un id.
2) COM_STMT_EXECUTE  →  id + los valores, tipados, en un mensaje binario aparte.
```

<mark style="background: #8000E1A6;">Cuando los valores llegan, el árbol sintáctico ya está construido: no hay parser que engañar</mark>. Una comilla en el valor es el byte `0x27` dentro de un campo de datos, igual que una `a`. Esta es la diferencia conceptual con el escaping, que intenta ganarle al lexer en su propio juego.

> [!danger]+ El fallo que anula todo lo anterior: *emulated prepares*
> Muchos drivers ofrecen una modalidad en la que el "prepared statement" **no sale del cliente**: la librería interpola los valores en la cadena SQL y envía una única consulta normal. <mark style="background: #FF5582A6;">En PHP, `PDO::ATTR_EMULATE_PREPARES` está activo **por defecto** en el driver MySQL</mark>. Con emulación activa vuelves a depender del escapado del cliente y reaparece la clase de bypass por *charset* que los prepared statements reales eliminan.
> ```php
> // El DSN debe fijar el charset Y hay que desactivar la emulación
> $dsn = 'mysql:host=db;dbname=app;charset=utf8mb4';
> $pdo = new PDO($dsn, $u, $p, [PDO::ATTR_EMULATE_PREPARES => false]);
> ```
> El vector histórico concreto: con la conexión en un *charset* multibyte como `gbk` y una función de escape que no conoce ese charset, la secuencia `0xbf27` se convierte en `0xbf5c27` al escapar, y `0xbf5c` es **un carácter válido de gbk** que se come la barra invertida, dejando la comilla suelta. El arreglo es doble: `mysqli_set_charset()` (para que la función de escape sepa el charset) **y** prepared statements reales.

## Lo que un prepared statement no puede proteger

El punto ciego que un atacante busca primero: <mark style="background: #FF5582A6;">los marcadores solo valen para **valores**, nunca para estructura</mark>. Queda sin cubrir:

| Parte de la consulta | ¿Parametrizable? | Dónde aparece en la vida real |
| - | - | - |
| Valor de un `WHERE`, `INSERT`, `SET` | **Sí** | El 95 % del código |
| Nombre de tabla o de columna | No | Multi-tenant, *reports* configurables |
| `ORDER BY <col>` y `ASC`/`DESC` | No | Toda tabla ordenable de la UI |
| `LIMIT` / `OFFSET` | Según driver | Paginación |
| Lista de un `IN (...)` | Sí, pero con un marcador **por elemento** | Filtros multi-selección |
| Nombre de esquema / base | No | SaaS con una BD por cliente |

Los ORM (Hibernate, Sequelize, Django ORM, Prisma) parametrizan por defecto, pero exponen métodos *raw* y construcción dinámica que reintroducen el fallo: `.raw()`, `$queryRawUnsafe`, `sequelize.literal()`, `.extra()`, `createQuery()` con concatenación. Es el nicho principal de la SQLi moderna — ver [[11 - Inyección en ORMs]] y [[00 - Inyección en identificadores y cláusulas no parametrizables]].

> [!warning]+
> Dos casos que la gente da por seguros y no lo son del todo:
> - **`LIKE` con comodines**: el valor va parametrizado, pero `%` y `_` del usuario siguen siendo comodines **dentro** del patrón. No es inyección SQL, pero permite enumerar datos y provocar escaneos completos de tabla (DoS por consulta). Hay que escapar los comodines aparte.
> - **Segundo orden**: el `INSERT` usa un marcador y es impecable; el problema es el `SELECT` posterior que concatena ese valor ya almacenado. <mark style="background: #FFB8EBA6;">Parametrizar la entrada no protege la salida</mark> — ver [[07 - SQL Injection de segundo orden]].

# Validación de entrada (allowlist)

Validar que la entrada coincide con lo esperado, rechazando todo lo demás. Es la defensa correcta justo donde los prepared statements no llegan (identificadores):

```php
$pattern = "/^[A-Za-z\s]+$/";
if (!preg_match($pattern, $_GET["port_code"])) {
    die("Invalid input!");
}
```

<mark style="background: #FFB8EBA6;">La validación por allowlist (qué se permite) es muy superior a la blocklist (qué se prohíbe)</mark>: enumerar caracteres malos siempre deja huecos.

Para un `ORDER BY`, ni la regex es suficiente: la forma correcta es un **mapa fijo** de entradas permitidas a identificadores reales, de modo que el valor del usuario nunca llegue a la consulta:

```php
$cols = ['fecha' => 'created_at', 'precio' => 'unit_price', 'nombre' => 'name'];
$dir  = ($_GET['dir'] === 'desc') ? 'DESC' : 'ASC';
$col  = $cols[$_GET['sort']] ?? 'created_at';   // valor no listado → por defecto
$sql  = "SELECT * FROM products ORDER BY $col $dir";
```

<mark style="background: #ADCCFFA6;">La clave es que lo que se concatena es una constante del código, no una transformación del dato del usuario</mark>. Una regex que "limpia" el nombre de columna sigue siendo concatenación de entrada; un `switch` o un mapa no lo es.

# Saneamiento / escaping — último recurso

Funciones como `mysqli_real_escape_string()` (o `pg_escape_string()` en PostgreSQL) escapan `'` y `"` para que pierdan su significado especial.

> [!warning]+
> El escaping es la opción **más frágil** y no debe ser la defensa principal. <mark style="background: #FFB86CA6;">No protege en contexto numérico</mark> (sin comillas que escapar, `id=1 OR 1=1` pasa intacto), depende del *charset* correcto, y es fácil olvidarlo en un punto. Úsalo solo como capa adicional, nunca en lugar de consultas parametrizadas.

# El mito de los stored procedures

Se repite que "usar procedimientos almacenados previene la SQLi". **Falso tal cual**: lo que previene es parametrizar, y un procedimiento puede concatenar internamente con la misma alegría que el código de la aplicación.

```sql
-- VULNERABLE: concatena dentro del procedimiento
CREATE PROCEDURE buscar(@t NVARCHAR(50)) AS
  EXEC('SELECT * FROM products WHERE name LIKE ''%' + @t + '%''');

-- CORRECTO: sp_executesql con parámetros
CREATE PROCEDURE buscar(@t NVARCHAR(50)) AS
  EXEC sp_executesql N'SELECT * FROM products WHERE name LIKE @p',
                     N'@p NVARCHAR(52)', @p = '%' + @t + '%';
```

<mark style="background: #FF5582A6;">Un procedimiento con SQL dinámico es, además, peor que el código de la app</mark>: suele ejecutarse con los privilegios de su propietario (`EXECUTE AS OWNER`), de modo que la inyección hereda permisos elevados.

# Privilegio mínimo — defensa en profundidad

La cuenta que usa la aplicación debe tener **solo** los permisos que necesita. Nunca un superusuario o DBA:

```sql
CREATE USER 'reader'@'localhost' IDENTIFIED BY 'p@ssw0Rd!!';
GRANT SELECT ON ilfreight.ports TO 'reader'@'localhost';
```

Así, aunque exista una SQLi, el atacante no podrá leer otras tablas, ni [[07 - Lectura de archivos|leer]]/[[08 - Escritura de archivos|escribir ficheros]] (sin privilegio `FILE`), ni ver en `INFORMATION_SCHEMA` más que sus propios objetos. <mark style="background: #ADCCFFA6;">No previene la inyección, pero reduce drásticamente su impacto</mark> —convierte un compromiso total en una fuga acotada—.

Capas adicionales del lado de la base de datos que de verdad mueven la aguja:

- **Desactivar las *stacked queries*** en el driver (en PHP, no usar `multi_query()`; `mysqli->query()` ya solo permite una sentencia). Mata de golpe toda la clase de inyección que apila `;`.
- **Quitar lo peligroso**: `FILE` en MySQL, `xp_cmdshell` en MSSQL (`sp_configure 'xp_cmdshell', 0`), el rol `pg_execute_server_program` en PostgreSQL.
- **Row-Level Security** (PostgreSQL `CREATE POLICY`, MSSQL *Security Predicates*). Es la **única** defensa que sigue funcionando cuando el atacante controla la consulta entera, como en los sistemas [[02 - SQL injection a través del LLM|text-to-SQL]]: el filtro lo aplica el motor, no la consulta.

# WAF — capa perimetral, no solución

Un Web Application Firewall (ModSecurity con OWASP CRS, Cloudflare, AWS WAF) inspecciona las peticiones y rechaza las que contienen patrones maliciosos. Conviene saber cómo decide, porque es lo que determina cómo se evade:

- El OWASP **Core Rule Set** v4 agrupa sus reglas en **paranoia levels** (1 a 4). La detección genérica de SQLi por `libinjection` es la regla **942100** y vive en **PL1**; reglas más específicas como `942130` (boolean-based) están en **PL2**. Subir de nivel detecta más y genera más falsos positivos: por eso casi todo el mundo despliega en PL1 y ahí es donde se apunta la evasión.
- `libinjection` es un **tokenizador**, no una lista de palabras: convierte el payload en una huella de tokens y la compara con un catálogo de huellas conocidas de SQLi. Eso lo hace resistente a trucos de mayúsculas o comentarios, y vulnerable a payloads cuya huella no esté en el catálogo.

> [!important]+
> El WAF es **defensa en profundidad, no un parche**: protege ante fallos de la lógica de la aplicación, pero <mark style="background: #FF5582A6;">se evade con regularidad</mark>. Su valor real es comprar tiempo mientras se despliega el arreglo, y generar la telemetría que alimenta la [[03 - Detección y telemetría de SQL injection|detección]]. El repertorio completo de evasión está en [[02 - Evasión de filtros y WAF a fondo]].

> [!info]+
> Y una nota histórica que explica el ciclo: en 2022 una investigación de Claroty mostró que varios WAF comerciales no parseaban sintaxis **JSON dentro de SQL** y se podían saltar envolviendo el payload en operadores JSON. El CRS publicó reglas específicas para ese caso en febrero de 2023. <mark style="background: #8000E1A6;">La lección no es "los WAF son inútiles", es que el WAF va siempre por detrás: su cobertura es un catálogo, y los catálogos tienen huecos hasta que alguien los publica</mark>.

Otras medidas: desactivar mensajes de error detallados en producción (evita las inyecciones [[06 - SQL Injection basada en errores|error-based]], aunque **no** las ciegas) y monitorizar patrones anómalos de consulta. La defensa efectiva es **en capas**: parametrizar + validar identificadores con mapas + privilegio mínimo + RLS + WAF + ocultar errores.

Con los fundamentos y la explotación clásica de MySQL cubiertos, el siguiente paso del path es automatizar el proceso con [[SQLMap.base|SQLMap]] y, después, atacar los escenarios donde no hay salida visible: [[01 - Introducción a Blind SQL Injection|Blind SQL Injection]]. La cara ofensiva de esta nota —cómo se rompe cada capa— está en [[02 - Evasión de filtros y WAF a fondo]].

> [!info]+ Fuentes
> - [PHP Manual — PDO_MYSQL `PDO::ATTR_EMULATE_PREPARES`](https://www.php.net/manual/en/ref.pdo-mysql.php) (emulación activa por defecto) · [`mysqli::set_charset`](https://www.php.net/manual/en/mysqli.set-charset.php) (nota de seguridad sobre el charset y el escapado)
> - [OWASP CRS — Paranoia levels](https://coreruleset.org/docs/concepts/paranoia_levels/) y [regla 942100](https://github.com/coreruleset/coreruleset/blob/main/rules/REQUEST-942-APPLICATION-ATTACK-SQLI.conf) (`libinjection` en PL1)
> - [CRS — Announcing the JSON SQLi rule](https://coreruleset.org/20230222/sql-injection-via-json-and-crs/) (respuesta a la investigación de Claroty)
> - [PostgreSQL — Row Security Policies](https://www.postgresql.org/docs/current/ddl-rowsecurity.html) · [MSSQL — `sp_executesql`](https://learn.microsoft.com/en-us/sql/relational-databases/system-stored-procedures/sp-executesql-transact-sql)
> - [OWASP — SQL Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html)
