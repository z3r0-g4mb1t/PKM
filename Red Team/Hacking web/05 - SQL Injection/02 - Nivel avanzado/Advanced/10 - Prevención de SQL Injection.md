---
tags:
  - Web/Red-Team
  - SQLi
  - Seguridad/Prevencion-Vulnerabilidad
  - Tipo/Defensa
Descripción: "Parametrizar y lo que parametrizar no cubre: listas blancas para identificadores, el PreparedStatement que no protege y el endurecimiento del propio PostgreSQL"
Fecha de actualización: 2026-12-17
Nota previa: "[[09 - PostgreSQL ejecución de comandos]]"
Nota siguiente: "[[11 - Inyección en ORMs]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

`BlueBird` acumulaba tres SQLi: una protegida por un [[05 - Bypass de caracteres comunes|filtro burlado]], una [[06 - SQL Injection basada en errores|error-based]] y una de [[07 - SQL Injection de segundo orden|segundo orden]]. Todas tienen la misma raíz —concatenar entrada en la consulta— y la misma cura. Esta nota cierra el path; la referencia maestra de defensa es [[09 - Mitigación de SQL Injection]], y aquí va lo específico de PostgreSQL y de Java.

# La cura: consultas parametrizadas

<mark style="background: #ADCCFFA6;">La defensa definitiva es parametrizar</mark>. El arreglo de `/find-user` con `JdbcTemplate` mantiene el `LIKE` usando `CONCAT` y un placeholder:

```java
// Vulnerable
String sql = "SELECT * FROM users WHERE username LIKE '%" + u + "%'";
jdbcTemplate.query(sql, new BeanPropertyRowMapper(User.class));

// Seguro
String sql = "SELECT * FROM users WHERE username LIKE CONCAT('%', ?, '%')";
jdbcTemplate.query(sql, new Object[]{u}, new BeanPropertyRowMapper(User.class));
```

Tras el cambio, `'/**/and/**/1=1--` deja de funcionar. <mark style="background: #8000E1A6;">El mismo principio aplica a las tres</mark>, incluida la de [[07 - SQL Injection de segundo orden|segundo orden]]: hay que parametrizar **también** al releer datos de la propia base de datos, no solo la entrada directa. Es el error conceptual más común: se trata lo que viene del usuario como sucio y lo que viene de la BD como limpio, cuando el segundo lo puso el primero.

## El `PreparedStatement` que no protege

El antipatrón que pasa todas las revisiones superficiales:

```java
// Parece parametrizado. No lo está.
String sql = "SELECT * FROM users WHERE email = '" + email + "'";
PreparedStatement ps = conn.prepareStatement(sql);
ps.executeQuery();
```

<mark style="background: #FF5582A6;">El objeto es un `PreparedStatement`, pero la consulta ya venía concatenada</mark>: la separación entre código y datos tenía que ocurrir **antes** de construir la cadena, y aquí ya se perdió. En el código decompilado y en un `grep` por `prepareStatement` esto aparece como seguro; solo lo delata leer de dónde sale `sql`, o verlo en los [[04 - Búsqueda de errores SQL en los logs|logs del motor]] con el valor incrustado.

El mismo razonamiento desmonta el mito de los procedimientos almacenados: un `CREATE PROCEDURE` que construye SQL dinámico dentro y lo ejecuta con `EXECUTE` es tan inyectable como el código de la aplicación. No es la ubicación lo que protege, es la parametrización.

# Lo que parametrizar no cubre

| Caso | Por qué el `?` no sirve | Qué hacer |
| - | - | - |
| `ORDER BY`, `GROUP BY` | Un parámetro liga valores, no **identificadores** | <mark style="background: #FFB86CA6;">Lista blanca</mark> |
| Nombre de tabla o columna dinámico | Igual | Lista blanca |
| `LIMIT`/`OFFSET` en motores antiguos | No todos los admiten como parámetro | Castear a entero |
| `IN (?)` con lista variable | Un `?` liga **un** valor, no una lista | Generar N placeholders |
| Comodines `%` y `_` en `LIKE` | Se ligan como dato, pero siguen siendo comodines | Escapar con `ESCAPE` |

El único arreglo correcto para los identificadores es una **lista blanca cerrada**, no un filtro de caracteres:

```java
private static final Map<String, String> COLUMNAS = Map.of(
    "fecha",  "created_at",
    "titulo", "title",
    "autor",  "author_id"
);

String columna = COLUMNAS.get(request.getParameter("sort"));
if (columna == null) columna = "created_at";          // por defecto, no error
String dir = "desc".equalsIgnoreCase(request.getParameter("dir")) ? "DESC" : "ASC";
String sql = "SELECT * FROM posts ORDER BY " + columna + " " + dir;
```

<mark style="background: #ADCCFFA6;">La clave es que el valor que entra en la consulta nunca es el del usuario</mark>: es un valor del mapa, seleccionado por él. Un regex `^[a-z_]+$` sobre el nombre de columna **no** es equivalente: no impide `password` ni un nombre de columna de otra tabla, y en algunos motores no impide subconsultas. La explotación de estos huecos está en [[00 - Inyección en identificadores y cláusulas no parametrizables]].

Para el `LIKE`, el detalle fino: con `LIKE CONCAT('%', ?, '%')` el payload no puede romper la consulta, pero un usuario que busca `%` sigue obteniendo todos los registros. Si eso importa (una búsqueda que filtra datos sensibles), hay que escapar los comodines con `LIKE ? ESCAPE '\'`.

# Privilegio mínimo en PostgreSQL

`BlueBird` se conectaba como **superusuario**, lo que habilitaba la [[08 - PostgreSQL lectura y escritura de archivos|lectura/escritura de ficheros]] y la [[09 - PostgreSQL ejecución de comandos|ejecución de comandos]]. <mark style="background: #FF5582A6;">El privilegio mínimo no previene la inyección, pero anula su escalada a RCE</mark>:

| Capacidad peligrosa | Privilegio que la habilita |
| - | - |
| Leer/escribir ficheros (`COPY`, `pg_read_file`) | superuser, `pg_read_server_files`, `pg_write_server_files`, o EXECUTE sobre la función |
| Ejecutar programas (`COPY ... PROGRAM`) | superuser, `pg_execute_server_program` |
| Extensiones y funciones `LANGUAGE C` / `plpython3u` | solo superuser |
| Large objects (`lo_import`/`lo_export`) | solo superuser |
| Conexiones salientes (`dblink`, `postgres_fdw`) | EXECUTE sobre la función de la extensión |

> [!important]+
> La cuenta de la aplicación casi nunca necesita nada de eso. <mark style="background: #FFB86CA6;">Dale `SELECT`/`INSERT`/`UPDATE`/`DELETE` sobre las tablas concretas que usa y revoca el resto</mark>, empezando por `REVOKE ALL ON SCHEMA public FROM PUBLIC`. Cada privilegio "por si acaso" es un vector de RCE esperando una inyección.

## Endurecimiento del propio motor

Tres controles que casi nadie aplica y que limitan el daño de una inyección que ya ocurrió:

```sql
-- 1. Mata cualquier consulta que tarde más de 5 s: anula el time-based
ALTER ROLE app_user SET statement_timeout = '5s';

-- 2. search_path fijo: cierra el secuestro de funciones (CVE-2018-1058)
ALTER ROLE app_user SET search_path = 'app_schema';

-- 3. Revocar lo que viene activado de serie
REVOKE ALL ON SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION pg_read_file(text) FROM PUBLIC;
```

<mark style="background: #8000E1A6;">`statement_timeout` es el control de mayor rendimiento por línea escrita</mark>: la extracción [[08 - Extracción de datos time-based|time-based]] depende de poder hacer dormir al servidor, y un límite de 5 segundos la vuelve inviable sin afectar a ninguna consulta legítima de una aplicación web. No previene la SQLi; elimina uno de sus cuatro canales por completo.

El `search_path` fijo cierra una clase de ataque distinta: sin él, un usuario con permiso de creación en un esquema del `search_path` puede definir una función que *sombree* a una del sistema y conseguir que se ejecute con los privilegios de quien la invoca.

> [!info]+
> **Defensa en profundidad**, en el mismo orden de prioridad que en la [[14 - Defensa contra Blind SQL Injection|defensa de Blind]] y la [[09 - Mitigación de SQL Injection|mitigación general]]: parametrizar (elimina) → privilegio mínimo y `statement_timeout` (limitan el impacto) → desactivar mensajes de error en producción, lo que cierra el [[06 - SQL Injection basada en errores|error-based]] y el filtrado de stacktraces por `X-Forwarded-For` → SAST en el pipeline ([[02 - Búsqueda de strings en el código|Semgrep/CodeQL]]) → [[06 - Bypass de protecciones web con SQLMap|WAF]] como última capa, nunca como primera. Y detección, que es lo que avisa de que las anteriores fallaron: [[03 - Detección y telemetría de SQL injection]].

> [!important]+
> El cierre conceptual: <mark style="background: #8000E1A6;">la SQLi nace de mezclar código y datos; parametrizar los separa y la elimina</mark>. Todo lo demás reduce el impacto cuando algo se escapa, pero no sustituye a la parametrización. En 2026, la SQLi que el pentester encuentra vive justo en los huecos donde no se pudo parametrizar: identificadores como `ORDER BY`, [[07 - SQL Injection de segundo orden|datos releídos de la BD]], `${}` de MyBatis, y APIs con entrada por rutas inesperadas.

Con esto se completa el recorrido clásico, de los [[00 - Introducción a SQL Injection|fundamentos]] a la explotación avanzada en tres motores. Y la defensa más extendida hoy —el ORM, que parametriza por defecto— tiene sus propios huecos: [[11 - Inyección en ORMs]].

> [!important]+ Nada de esto se traslada tal cual a NoSQL
> <mark style="background: #FFB8EBA6;">La parametrización, que es la defensa central de esta nota, **no existe en MongoDB**</mark> — y no puede existir, porque la consulta no es una cadena con huecos sino un documento estructurado. Allí la raíz es la confusión de tipos, y la defensa equivalente es tipar la entrada más una allow-list recursiva de operadores: [[17 - Prevención de NoSQL injection]].

> [!info]+ Fuentes
> - [OWASP — SQL Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html) (parametrización, listas blancas para identificadores, por qué los procedimientos almacenados no son automáticamente seguros) y [OWASP ASVS v5 — V5 Validation, Sanitization and Encoding](https://owasp.org/www-project-application-security-verification-standard/).
> - [PostgreSQL — `statement_timeout`](https://www.postgresql.org/docs/current/runtime-config-client.html) · [Predefined Roles](https://www.postgresql.org/docs/current/predefined-roles.html) · [`GRANT`/`REVOKE`](https://www.postgresql.org/docs/current/sql-grant.html).
> - Secuestro de funciones vía `search_path`: [CVE-2018-1058 y la guía oficial *A Guide to CVE-2018-1058*](https://wiki.postgresql.org/wiki/A_Guide_to_CVE-2018-1058%3A_Protect_Your_Search_Path) (PostgreSQL Wiki).
> - [Spring — `JdbcTemplate` y placeholders](https://docs.spring.io/spring-framework/reference/data-access/jdbc/core.html).
> - Consultado 2026-12-14.
