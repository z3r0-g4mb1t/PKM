---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "Leer la consulta que llega al motor: logging de PostgreSQL, el equivalente desde la propia aplicación cuando no hay acceso al servidor, y pgaudit"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Live-debugging de aplicaciones Java]]"
Nota siguiente: "[[05 - Bypass de caracteres comunes]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

La tercera vía para saber qué consulta se ejecuta —y la mejor para depurar payloads mientras construyes el exploit— es leerlo del propio motor. <mark style="background: #ADCCFFA6;">Los logs SQL muestran la consulta exacta tal como la recibe la base de datos</mark>, sin la ambigüedad de la decompilación ni la imprecisión de los breakpoints por línea.

# Logging en PostgreSQL

Se edita `postgresql.conf` (normalmente en `/etc/postgresql/<versión>/main/`; si no, `find / -name postgresql.conf 2>/dev/null`):

```ini
logging_collector = on                  # activa el proceso de logging
log_statement = 'all'                   # SELECT, INSERT, UPDATE, DDL: todo
log_min_error_statement = error         # registra la sentencia que causó el error
log_min_duration_statement = 0          # registra la duración de cada sentencia
log_directory = 'pg_log'                # relativo al data directory
log_filename = 'postgresql-%Y-%m-%d.log'
log_line_prefix = '%m [%p] %u@%d %a '   # timestamp, PID, usuario@bd, aplicación
```

```shell-session
$ sudo systemctl restart postgresql
$ sudo tail -f /var/lib/postgresql/<ver>/main/pg_log/postgresql-2026-12-14.log
```

<mark style="background: #FFB8EBA6;">`log_line_prefix` es la que casi nadie configura y la que hace el log usable</mark>: sin el PID y el usuario, en una base con varias conexiones concurrentes no puedes separar tus consultas de las del resto del tráfico.

# Leer el log: parametrizado vs concatenado

```text
LOG:  execute <unnamed>: SELECT * FROM users WHERE username = $1
DETAIL:  parameters: $1 = 'bmdyy'
```

> [!important]+
> <mark style="background: #8000E1A6;">Esta es la prueba definitiva</mark>. Si el log muestra `WHERE username = $1` con el valor en una línea `parameters:` aparte, la consulta está **parametrizada**: la entrada nunca toca la estructura y no hay inyección posible por ahí. Si el valor aparece **incrustado** (`WHERE email = 'maria'`), está concatenada y es vulnerable.
>
> Esto resuelve la duda que dejan tanto el código decompilado como el análisis estático: un `PreparedStatement` cuya cadena ya venía concatenada **parece** parametrizado en el código y aparece incrustado en el log. El log no se puede engañar.

# Cuando no tienes acceso al servidor de base de datos

El supuesto anterior —shell en el host de PostgreSQL— no siempre se cumple, pero sí es frecuente tener la configuración de la aplicación. <mark style="background: #FFB86CA6;">Spring y Hibernate registran las consultas desde el lado del cliente</mark>, sin tocar el motor:

```properties
# application.properties
spring.jpa.show-sql=true
logging.level.org.hibernate.SQL=DEBUG
logging.level.org.hibernate.orm.jdbc.bind=TRACE
```

- `org.hibernate.SQL` a `DEBUG` imprime la sentencia.
- `org.hibernate.orm.jdbc.bind` a `TRACE` imprime los **valores ligados** (`binding parameter [1] as [VARCHAR] - [maria]`). Es la categoría de Hibernate 6; en Hibernate 4 y 5 era `org.hibernate.type.descriptor.sql`.

La razón de que hagan falta las dos: Hibernate usa `PreparedStatement` siempre, así que cuando imprime la sentencia los valores todavía no están ligados. Ver solo una de las dos líneas da media verdad.

Para JDBC directo o JdbcTemplate, donde Hibernate no interviene, la alternativa es un proxy de `DataSource`: **P6Spy** o **datasource-proxy** se intercalan y registran cada sentencia con sus parámetros. Requieren tocar la configuración, pero no el motor.

# Qué buscar en el log

Con `log_statement = 'all'` el fichero se llena rápido; durante una auditoría importan señales concretas:

- **Errores de sintaxis.** `ERROR: syntax error at or near "..."` dice **dónde** rompe tu payload, y la línea `STATEMENT:` que lo acompaña trae la consulta completa con tu inyección ya incrustada. <mark style="background: #FF5582A6;">Eso es el exploit a medio escribir</mark>: ves exactamente qué quedó mal colocado.
- **Rastrear tu parámetro.** Envía un valor único (`zzq3x`) y `grep zzq3x` sobre el log: descubres en cuántas consultas acaba, incluidas las que se disparan **en una petición posterior** y son [[07 - SQL Injection de segundo orden|segundo orden]].
- **Consultas inesperadas.** Un solo parámetro puede generar varias sentencias (joins, validaciones, auditoría); la vulnerable suele ser la secundaria, la que nadie revisó.
- **Duración.** Con `log_min_duration_statement = 0` confirmas desde el servidor que tu `pg_sleep` se ejecutó de verdad, en lugar de inferirlo del tiempo de respuesta HTTP ([[06 - Identificar SQLi basada en tiempo|time-based]]). Distingue un retardo real de una congestión de red.

El equivalente en otros motores: en [[🐬 MySQL|MySQL]], `SET GLOBAL general_log = 'ON'` con `general_log_file`; en [[00 - Introducción a MSSQL|MSSQL]], *Extended Events* (el antiguo *SQL Server Profiler* está obsoleto desde hace años).

# pgaudit: el log que sí sirve para auditar

`log_statement = 'all'` es un volcado, no una auditoría: registra todo con el mismo peso y sin contexto de objeto. La extensión **pgaudit** registra en cambio por clase de sentencia y por objeto accedido:

```ini
shared_preload_libraries = 'pgaudit'
pgaudit.log = 'write, ddl, role'
pgaudit.log_relation = on
```

Importa por los dos lados. Como atacante: <mark style="background: #ADCCFFA6;">un objetivo con pgaudit activo deja constancia nominal de cada tabla que tocaste</mark>, y conviene saberlo antes de volcar diez tablas. Como defensor, es la diferencia entre poder responder "qué datos se llevaron" y no poder.

> [!warning]+
> **Es una técnica de caja blanca.** Leer los logs del motor requiere acceso al servidor de base de datos: se tiene en un white-box, o tras una primera explotación. No sustituye a nada en un black-box.
>
> Y es intrusiva en los dos sentidos: `log_statement = 'all'` captura **datos en claro** —credenciales en sentencias de login, PII en los `INSERT`— y penaliza el rendimiento. <mark style="background: #FF5582A6;">Si lo activas durante un engagement, documenta el cambio, desactívalo al terminar y limpia los ficheros que generaste</mark>; dejar un log con contraseñas de usuarios reales en el disco del cliente es un incidente que has creado tú.

> [!info]+
> Desde el lado defensivo, estos mismos logs son la **fuente de detección** de la SQLi: `ERROR: syntax error` repetidos desde el mismo origen, sentencias con `UNION SELECT NULL,NULL`, o `pg_sleep` en producción. Qué buscar y cómo correlacionarlo está en [[03 - Detección y telemetría de SQL injection]].

Con las tres técnicas white-box cubiertas —estática, dinámica y por logs—, empieza la explotación. La primera, la SQLi de `/find-user` protegida por un filtro de caracteres: [[05 - Bypass de caracteres comunes]].

> [!info]+ Fuentes
> - [PostgreSQL — Error Reporting and Logging](https://www.postgresql.org/docs/current/runtime-config-logging.html) para `logging_collector`, `log_statement`, `log_min_error_statement`, `log_min_duration_statement` y `log_line_prefix`.
> - Categoría `org.hibernate.orm.jdbc.bind` para los valores ligados (y `org.hibernate.type.descriptor.sql` en Hibernate 4/5), y el motivo de necesitar las dos categorías: [Apache Log4j — Integrating with Hibernate](https://logging.apache.org/log4j/2.x/hibernate.html), que además desaconseja activarlas fuera de desarrollo porque los valores pueden incluir contraseñas.
> - [pgaudit](https://github.com/pgaudit/pgaudit) para `pgaudit.log` y `pgaudit.log_relation`.
> - [MySQL — The General Query Log](https://dev.mysql.com/doc/refman/8.4/en/query-log.html) · [MSSQL — Extended Events](https://learn.microsoft.com/en-us/sql/relational-databases/extended-events/extended-events) · [P6Spy](https://github.com/p6spy/p6spy).
> - Consultado 2026-12-14.
