---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "Inventario de sinks SQL de Java y cómo buscarlos sin falsos negativos: MyBatis, JPA nativa, ORDER BY y la regla de Semgrep que los cubre"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Decompilación de archivos Java]]"
Nota siguiente: "[[03 - Live-debugging de aplicaciones Java]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

Con el [[01 - Decompilación de archivos Java|código decompilado]], revisar miles de líneas a mano es inviable. <mark style="background: #ADCCFFA6;">Las consultas SQL son cadenas, así que se localizan con expresiones regulares</mark> — pero buscar bien exige saber **qué** buscar, y la lista es más larga que `jdbcTemplate` y el operador `+`.

# La trampa del operador de concatenación

Primero, lo que hay que desaprender. El patrón que todo el mundo busca:

```shell-session
$ grep -rn '" +' --include=*.java .
```

<mark style="background: #FF5582A6;">En un JAR compilado con Java 9 o posterior, esa búsqueda puede no devolver nada aunque la aplicación esté llena de consultas concatenadas</mark>: `javac` convierte la concatenación en un `invokedynamic` ([JEP 280](https://openjdk.org/jeps/280)) y el decompilador no siempre la reconstruye. Buscar por el operador es buscar por una forma que el compilador ha destruido.

> [!important]+
> La regla general: <mark style="background: #8000E1A6;">busca por el **literal SQL**, no por la sintaxis de Java</mark>. `SELECT`, `FROM`, `WHERE`, `INSERT INTO` están en el *pool* de constantes de la clase y sobreviven a cualquier transformación del compilador y a la ofuscación. El `+`, los nombres de variables y la forma del bucle, no.
>
> El atajo que casi siempre funciona: `strings app.jar | grep -i 'select .* from'` sobre el JAR **sin decompilar**, para saber en treinta segundos si hay SQL escrito a mano antes de invertir una hora en decompilar.

# Inventario de sinks en Java

Lo que de verdad hay que buscar es la **llamada que ejecuta** la cadena. Hay seis familias, y cada una tiene su forma segura y su forma vulnerable:

| API | Forma segura | Forma vulnerable | Qué buscar |
| - | - | - | - |
| **JDBC puro** | `PreparedStatement` + `setX()` | `Statement.executeQuery(sql)` | `createStatement`, `.executeQuery(`, `.execute(` |
| **Spring JdbcTemplate** | `?` + `Object[]` | Cadena ya formada | `queryForObject`, `query(`, `update(` |
| **JPA / Hibernate** | `createQuery` con `:param` | `createNativeQuery(sql)` | `createNativeQuery`, `createSQLQuery` |
| **Spring Data** | Métodos derivados, `@Param` | `@Query(nativeQuery = true)` con SpEL | `nativeQuery\s*=\s*true`, `?#{` |
| **MyBatis** | `#{param}` | <mark style="background: #FFB86CA6;">`${param}`</mark> | `\$\{` en los XML y anotaciones |
| **jOOQ** | DSL tipado | `DSL.condition(String)`, `DSL.field(String)` | `DSL.condition(`, `.plainSQL` |

## MyBatis: el caso más frecuente y el menos buscado

Es, con diferencia, la SQLi de Java más común en producción, y no la encuentra ningún `grep` de concatenación porque **no hay concatenación**: la interpolación la hace el framework.

La documentación oficial de MyBatis lo dice sin rodeos. Sobre `#{}`:

> *"By default, using the `#{}` syntax will cause MyBatis to generate PreparedStatement properties and set the values safely against the PreparedStatement parameters (e.g. `?`)."*

Y sobre `${}`:

> *"Here MyBatis won't modify or escape the string."*
> *"NOTE It's not safe to accept input from a user and supply it to a statement unmodified in this way. This leads to potential SQL Injection attacks and therefore you should either disallow user input in these fields, or always perform your own escapes and checks."*

```xml
<!-- VULNERABLE: interpolación literal -->
<select id="findUser" resultType="User">
  SELECT * FROM users WHERE name = '${name}'
</select>

<!-- SEGURO: parámetro ligado -->
<select id="findUser" resultType="User">
  SELECT * FROM users WHERE name = #{name}
</select>
```

<mark style="background: #FFB8EBA6;">`grep -rn '\${' --include=*.xml .` sobre los mappers es la búsqueda de mayor rendimiento en cualquier aplicación que use MyBatis</mark>, y son muchas: es el ORM dominante en el ecosistema Java empresarial asiático y muy común en banca.

## `ORDER BY`: donde la parametrización no existe

El punto que explica por qué hay concatenación en código de desarrolladores que saben lo que hacen. Un `?` liga un **valor**, no un identificador:

```java
// No funciona: el motor lo interpreta como la constante 'created_at', no como la columna
String sql = "SELECT * FROM posts ORDER BY ?";
```

Como no hay forma parametrizada, el desarrollador concatena — y la propia documentación de MyBatis recomienda `${columnName}` precisamente para ese caso. <mark style="background: #FF5582A6;">En Spring Data, el objeto `Sort` y el `Pageable` que vienen de parámetros de la petición acaban en la cláusula `ORDER BY` sin validación si nadie puso una lista blanca</mark>.

Qué buscar: `ORDER BY`, `GROUP BY`, `Sort.by(`, `PageRequest.of(` y cualquier `${` cerca de ellos. El detalle de la explotación, en [[00 - Inyección en identificadores y cláusulas no parametrizables]].

# `grep` con criterio

```shell-session
# Literales SQL (la red más amplia)
$ grep -rinE '(SELECT|INSERT INTO|UPDATE|DELETE FROM|CREATE|ALTER|DROP)[ \t]' --include=*.java .

# Sinks de ejecución directa
$ grep -rnE '\.(executeQuery|executeUpdate|execute)\(|createStatement\(|createNativeQuery\(|createSQLQuery\(' --include=*.java .

# Spring Data con consulta nativa
$ grep -rnE 'nativeQuery[ ]*=[ ]*true|\?#\{' --include=*.java .

# MyBatis
$ grep -rn '\${' --include=*.xml --include=*.java .

# Convención del autor (lo que encontró funcionar en BlueBird)
$ grep -rn 'String sql' --include=*.java .
```

> [!important]+
> <mark style="background: #8000E1A6;">Adapta los patrones al estilo del código</mark>. En `BlueBird`, el desarrollador guarda siempre la consulta en una variable `sql`, así que `grep 'String sql'` la localiza entera. Dedicar cinco minutos a leer un controlador completo antes de empezar a buscar ahorra una hora de resultados irrelevantes: identificas la librería, la convención de nombres y dónde vive la capa de datos.

# Del sink al source

Encontrar la consulta es la mitad. Lo que decide si es explotable es si la entrada **llega** hasta ella:

1. **Sink**: la consulta concatenada, ya localizada.
2. **Source**: ¿de dónde sale la variable? `@RequestParam`, `@PathVariable`, `@RequestBody`, una cabecera, una cookie — o de otra consulta, y entonces es [[07 - SQL Injection de segundo orden|segundo orden]].
3. **Sanitizantes por el camino**: un `replaceAll`, un regex de validación, una lista blanca. Cada uno hay que leerlo entero: la mayoría de los filtros caseros son eludibles ([[05 - Bypass de caracteres comunes]]).

En IntelliJ, *Find Usages* sobre la variable recorre ese camino hacia atrás mucho mejor que cualquier `grep`.

# SAST: Semgrep y CodeQL

El `grep` encuentra candidatos; el *taint analysis* dice cuáles están conectados a entrada del usuario. Una regla propia de Semgrep para el caso de Spring:

```yaml
rules:
  - id: spring-sql-concat
    mode: taint
    pattern-sources:
      - pattern: (@RequestParam String $X)
      - pattern: (@PathVariable String $X)
    pattern-sinks:
      - pattern: $T.queryForObject($SQL, ...)
      - pattern: $T.query($SQL, ...)
      - pattern: $ST.executeQuery($SQL)
    pattern-sanitizers:
      - pattern: $WHITELIST.contains(...)
    message: Entrada de usuario alcanza una consulta SQL sin parametrizar
    languages: [java]
    severity: ERROR
```

<mark style="background: #FFB8EBA6;">Las reglas del registro público (`java.lang.security.audit.sqli`) cubren lo obvio; las propias cubren las convenciones de **este** código</mark>, que es donde están los hallazgos que nadie ha visto.

# Las tres SQLi de BlueBird

- **`/find-user`** (`IndexController`): `... WHERE username LIKE ?` — parametrizada, **pero** el parámetro `u` pasa por un filtro regex que bloquea espacios y ciertos caracteres. SQLi explotable solo si se [[05 - Bypass de caracteres comunes|burla el filtro]].
- **`/forgot`** (`AuthController`): `... WHERE email = '" + email + "'` — concatenación directa. Si la IP del cliente es `127.0.1.1` devuelve el *stacktrace* completo → candidato a [[06 - SQL Injection basada en errores|error-based]].
- **`/profile`** (`ProfileController`): `... WHERE email = '" + user.getEmail() + "'` — concatena un valor que no viene directo del usuario sino de otra consulta: [[07 - SQL Injection de segundo orden|inyección de segundo orden]].

El procedimiento completo —este inventario, la confirmación en ejecución y las ramas de explotación— está encadenado en [[15 - Playbook de SQL Injection avanzada]].

Localizadas estáticamente, confirmar su comportamiento en ejecución se hace con [[03 - Live-debugging de aplicaciones Java|live-debugging]] y con la [[04 - Búsqueda de errores SQL en los logs|inspección de logs SQL]].

> [!info]+ Fuentes
> - Citas textuales de `#{}` y `${}`: [MyBatis 3 — Mapper XML Files, sección *String Substitution*](https://mybatis.org/mybatis-3/sqlmap-xml.html) (versión 3.5.19), que además propone `ORDER BY ${columnName}` como caso de uso legítimo de la interpolación.
> - Concatenación vía `invokedynamic` en JDK 9+: [JEP 280](https://openjdk.org/jeps/280) (OpenJDK).
> - Sinks y formas seguras: [Spring — JdbcTemplate](https://docs.spring.io/spring-framework/reference/data-access/jdbc/core.html) · [Spring Data JPA — `@Query`](https://docs.spring.io/spring-data/jpa/reference/jpa/query-methods.html) · [jOOQ — Plain SQL](https://www.jooq.org/doc/latest/manual/sql-building/plain-sql/).
> - SAST: [Semgrep — reglas de SQLi en Java](https://semgrep.dev/r?q=java.lang.security.audit.sqli) y su [modo taint](https://semgrep.dev/docs/writing-rules/data-flow/taint-mode) · [CodeQL — `java/sql-injection`](https://codeql.github.com/codeql-query-help/java/java-sql-injection/). En el vault: [[00 - Qué es Semgrep y para qué sirve|Semgrep]] y [[02 - Taint tracking y consultas de flujo de datos|taint tracking de CodeQL]].
> - Consultado 2026-12-14.
