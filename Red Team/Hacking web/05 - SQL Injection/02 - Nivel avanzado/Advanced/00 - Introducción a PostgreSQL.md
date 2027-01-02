---
tags:
  - Web/Red-Team
  - SQLi
  - Tipo/Introduccion
Descripción: "Dialecto de PostgreSQL, cliente psql y el cambio a enfoque white-box que define todo el módulo de SQLi avanzada"
Fecha de actualización: 2026-12-10
Nota previa:
Nota siguiente: "[[01 - Decompilación de archivos Java]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---
El módulo de SQLi avanzado explora técnicas modernas (error-based, second-order, bypass de filtros) y ataques específicos de **PostgreSQL**, todo desde un enfoque **white-box**: tenemos acceso al código (o al binario) de la aplicación. PostgreSQL es el tercer motor del path, tras [[🐬 MySQL|MySQL]] y [[00 - Introducción a MSSQL|MSSQL]]; conocer su dialecto cierra el trío de motores que cubren casi toda la web.

# Dialecto PostgreSQL: lo que cambia

PostgreSQL tiene particularidades que afectan a cada payload:

| Operación | PostgreSQL | Comparación |
| --------- | ---------- | ----------- |
| Concatenar | `'a' \|\| 'b'` | MSSQL usa `+`, MySQL espacios/`CONCAT` |
| Limitar filas | `LIMIT 5 OFFSET 2` | Como MySQL (MSSQL usa `TOP`) |
| Versión | `version()` | — |
| Base / usuario actual | `current_database()` / `current_user` | — |
| Espera (time-based) | `pg_sleep(5)` | MySQL `SLEEP`, MSSQL `WAITFOR` |
| Subcadena / ASCII | `substr(s,1,1)` / `ascii()` | Igual que el resto |
| Cast explícito | `valor::text`, `CAST(x AS int)` | El `::` es propio de PG y muy usado |
| Comentarios | `--`, `/* */` | Sin `#` |
| Stacked queries | **Sí, por defecto** | Como MSSQL |
| Cadena literal especial | `$$texto$$` (dollar quoting) | Propio de PG |

> [!important]+
> Dos rasgos de PostgreSQL son oro para la explotación: <mark style="background: #FF5582A6;">soporta consultas apiladas y el *dollar quoting* (`$$...$$`)</mark>. El dollar quoting permite escribir cadenas sin comillas simples —`$$texto$$` equivale a `'texto'`—, lo que [[05 - Bypass de caracteres comunes|evade filtros]] que bloquean la comilla. Puedes incluso poner una etiqueta entre los dólares (`$x$texto$x$`) para anidar, lo que ayuda cuando `$$` también está filtrado.

# El sistema de tipos: estricto, y por qué importa

PostgreSQL es, de los tres motores, el **más estricto con los tipos**, y eso cambia cómo se explota:

- <mark style="background: #ADCCFFA6;">Un `UNION SELECT` falla si las columnas no casan de tipo</mark> (`UNION types integer and text cannot be matched`), al revés que MySQL. La solución es `NULL` o un cast explícito con `::text`.
- Ese mismo rigor es un **regalo para la [[06 - SQL Injection basada en errores|error-based]]**: un `CAST('texto' AS int)` o un `texto::int` provoca un error que **incluye el valor** que no se pudo convertir (`invalid input syntax for integer: "dato-secreto"`). PostgreSQL es el motor donde la error-based es más cómoda.
- El operador `::` es un cast abreviado omnipresente en el código real; reconocerlo ayuda a entender las consultas que decompilamos.

# Interactuar con PostgreSQL

## `psql` (CLI — la del pentester)

El cliente oficial. Se instala con `postgresql-client` y conecta así (puerto por defecto **5432**):

```shell-session
$ psql -h 127.0.0.1 -p 5432 -U acdbuser acmecorp
Password for user acdbuser:
acmecorp=>
```

Comandos meta de `psql` (con backslash, no son SQL):

| Comando | Acción |
| ------- | ------ |
| `\l` | Listar bases de datos |
| `\c <base>` | Cambiar de base |
| `\dt` | Listar tablas de la base actual |
| `\d <tabla>` | Describir una tabla |
| `\du` | Listar roles y sus atributos (quién es `superuser`) |

> [!info]+
> Para un pentest con credenciales, el equivalente ofensivo de `impacket-mssqlclient` es `nxc postgres <host> -u u -p p -q "SELECT version()"`, que además intenta credenciales por defecto (`postgres:postgres`) en barridos de red. PostgreSQL es, junto a MSSQL, uno de los servicios de base de datos que más aparece expuesto en pentests internos.

## pgAdmin4 (GUI)

Interfaz gráfica para administrar PostgreSQL. Cómoda para explorar bases visualmente cuando se tienen credenciales. En explotación remota, `psql` y la inyección mandan.

> [!info]+
> PostgreSQL implementa `INFORMATION_SCHEMA` (estandarizado), así que la [[06 - Enumeración de la base de datos|enumeración]] es portable. Añade los catálogos propios `pg_catalog` (`pg_tables`, `pg_user`, `pg_roles`, `pg_shadow` con los hashes si eres superuser), a veces más cómodos y menos vigilados por WAFs.

# La jerarquía de privilegios que decide el impacto

En PostgreSQL todo son **roles**, y hay tres niveles que cambian radicalmente lo que una inyección consigue:

| Rol / atributo | Qué habilita |
| - | - |
| Rol normal | Leer/escribir sus tablas |
| `pg_read_server_files` / `pg_write_server_files` | [[08 - PostgreSQL lectura y escritura de archivos\|Leer y escribir ficheros]] del servidor (desde PG 11) |
| `pg_execute_server_program` | Ejecutar programas con `COPY ... FROM PROGRAM` → [[09 - PostgreSQL ejecución de comandos\|RCE]] |
| `SUPERUSER` | Todo lo anterior y más; es el `sa` de PostgreSQL |

<mark style="background: #8000E1A6;">La diferencia con MySQL es que PostgreSQL concede estos roles con más ligereza</mark>: es habitual encontrar la app conectando como `postgres` (superuser) "porque era lo más fácil", y los roles `pg_*_server_files` se otorgan sin medir las consecuencias. Comprobar `current_setting('is_superuser')` y `\du` es el paso cero de cualquier SQLi en PostgreSQL.

# El enfoque white-box

<mark style="background: #ADCCFFA6;">A diferencia de los módulos anteriores (caja negra), aquí partimos del código</mark>. En un assessment white-box el cliente entrega el fuente o el binario; nuestro trabajo es leerlo para encontrar las consultas vulnerables directamente. <mark style="background: #8000E1A6;">Es mucho más eficiente: vemos exactamente cómo se construye cada query y qué filtros se aplican</mark>, lo que permite diseñar el payload exacto y descubrir vulnerabilidades sutiles (second-order) que la caja negra ocultaría. Es, además, el modelo del *secure code review* y de SAST, cada vez más presente en el trabajo de AppSec.

El orden en que se recorre todo esto durante un engagement —del binario al sink, qué rama toca según qué bloquea la explotación y hasta dónde escala cada privilegio— está en [[15 - Playbook de SQL Injection avanzada]].

La aplicación objetivo del módulo, `BlueBird`, es una web Java Spring Boot con PostgreSQL, de la que solo tenemos el binario compilado. El primer paso white-box es recuperar su código fuente: [[01 - Decompilación de archivos Java]].

> [!info]+ Fuentes
> - [PostgreSQL — Dollar-Quoted String Constants](https://www.postgresql.org/docs/current/sql-syntax-lexical.html#SQL-SYNTAX-DOLLAR-QUOTING)
> - [PostgreSQL — Predefined Roles](https://www.postgresql.org/docs/current/predefined-roles.html) (`pg_read_server_files`, `pg_execute_server_program`)
> - [PostgreSQL — Type Casts](https://www.postgresql.org/docs/current/sql-expressions.html#SQL-SYNTAX-TYPE-CASTS) (`::` y `CAST`)
