---
tags:
  - Web/Red-Team
  - SQLi
  - Introduccion
  - Tipo/Introduccion
Descripción: "MSSQL como motor de referencia del módulo: dialecto T-SQL, stacked queries, servidores vinculados y por qué una SQLi aquí toca el dominio"
Fecha de actualización: 2026-12-10
Nota previa:
Nota siguiente: "[[01 - Introducción a Blind SQL Injection]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
El módulo de SQLi a ciegas usa **Microsoft SQL Server (MSSQL)** como motor de referencia, así que conviene conocer sus particularidades antes de atacarlo. MSSQL es uno de los cinco RDBMS más desplegados y, como SQL está estandarizado, <mark style="background: #ADCCFFA6;">las técnicas de [[01 - Introducción a Blind SQL Injection|blind SQLi]] aprendidas aquí se adaptan con cambios mínimos a otros motores</mark>. Esta nota cubre cómo interactuar con MSSQL y sus diferencias de dialecto frente a [[🐬 MySQL|MySQL]].

# Por qué MSSQL es el motor más rentable de atacar

No es casualidad que los módulos ofensivos usen MSSQL. Tres propiedades estructurales lo convierten en el objetivo con mejor relación esfuerzo/impacto:

1. **Corre como servicio de Windows, con una cuenta de dominio.** `nt service\mssqlserver`, o peor, una cuenta de servicio con `SeImpersonatePrivilege`. <mark style="background: #FFB86CA6;">Una SQLi en una app interna se convierte en un pie dentro del Active Directory</mark>, no solo en una fuga de datos.
2. **Soporta *stacked queries* por defecto.** Puedes apilar `;` y ejecutar sentencias completamente nuevas —`EXEC`, `INSERT`, `ALTER`— desde un punto de inyección que en MySQL solo te daría un `SELECT`.
3. **Tiene primitivas de sistema integradas**: `xp_cmdshell` (ejecución de comandos), `xp_dirtree` (conexiones SMB salientes), `OPENROWSET` (lectura de ficheros), OLE Automation. No hace falta escribir ningún fichero para llegar a RCE.

<mark style="background: #8000E1A6;">Esto cambia el objetivo del pentest</mark>: en MySQL vas a por los datos; en MSSQL vas a por el host y, desde ahí, a por el dominio.

# T-SQL: diferencias clave con MySQL

MSSQL usa `Transact-SQL` (T-SQL). Las divergencias que más afectan a un payload:

| Operación | MySQL | MSSQL (T-SQL) |
| --------- | ----- | ------------- |
| Versión | `@@version` / `VERSION()` | `@@version`, `SERVERPROPERTY('ProductVersion')` |
| Limitar filas | `LIMIT 5` / `LIMIT 1,1` | `TOP 5`; paginar con `OFFSET n ROWS FETCH NEXT 1 ROWS ONLY` |
| Concatenar | `CONCAT(a,b)` / `a` `b` | `a + b` / `CONCAT(a,b)` |
| Comentario | `-- `, `#`, `/**/` | `--` (sin espacio), `/**/` **anidable**; **no hay `#`** |
| Base actual | `DATABASE()` | `DB_NAME()` |
| Usuario actual | `USER()` | `SYSTEM_USER` (login), `USER_NAME()` (usuario de la BD) |
| ¿Soy admin? | `super_priv` de `mysql.user` | `IS_SRVROLEMEMBER('sysadmin')` |
| Espera (time-based) | `SLEEP(5)` | `WAITFOR DELAY '0:0:5'` |
| Subcadena | `SUBSTRING(s,1,1)` | `SUBSTRING(s,1,1)` (igual, 1-indexado) |
| Longitud | `LENGTH()` | `LEN()` (**ignora espacios finales**) y `DATALENGTH()` (bytes) |
| Código de carácter | `ASCII()`, `ORD()` | `ASCII()`, `UNICODE()` |
| Agregar filas en una | `GROUP_CONCAT()` | `STRING_AGG()` (2017+) o `FOR XML PATH('')` |
| Condicional | `IF(c,a,b)` | `IIF(c,a,b)` o `CASE WHEN` |
| Catálogo | `information_schema` | `information_schema` **y** las vistas `sys.*` |
| Stacked queries | No (API estándar) | **Sí, por defecto** |

<mark style="background: #FF5582A6;">Tres de estas filas provocan la mayoría de los payloads que "no funcionan" al portarlos</mark>:

- **No hay `LIMIT`.** Para recorrer filas una a una en una extracción a ciegas, `TOP 1` no basta: necesitas la combinación `ORDER BY ... OFFSET n ROWS FETCH NEXT 1 ROWS ONLY` (SQL Server 2012+), o el truco clásico `SELECT TOP 1 x FROM (SELECT TOP n x FROM t ORDER BY x ASC) sub ORDER BY x DESC`.
- **`LEN()` no es `LENGTH()`.** `LEN('abc   ')` devuelve 3, no 6. Si usas `LEN()` para saber cuántos caracteres extraer de un campo con relleno, te quedas corto. Usa `DATALENGTH()` cuando el valor pueda llevar espacios.
- **No hay `#`.** Un payload con `#` copiado de un write-up de MySQL falla en MSSQL con error de sintaxis que parece de otra cosa.

# El catálogo `sys.*`

MSSQL mantiene `INFORMATION_SCHEMA` por compatibilidad con el estándar, pero sus vistas propias dan más información y <mark style="background: #FFB8EBA6;">están menos presentes en las firmas de WAF</mark>:

```sql
SELECT name FROM sys.databases;                      -- bases del servidor
SELECT name FROM <db>.sys.tables;                    -- tablas de una base
SELECT name FROM sys.columns WHERE object_id=OBJECT_ID('users');
SELECT name, type_desc FROM sys.server_principals;   -- logins del servidor
SELECT name FROM sys.servers;                        -- servidores vinculados
```

Una diferencia con MySQL que importa: `INFORMATION_SCHEMA` en MSSQL **es por base de datos**, no global. Para listar tablas de otra base hay que cualificar: `otra_db.INFORMATION_SCHEMA.TABLES`. Olvidarlo es la razón por la que una enumeración "no devuelve nada" cuando sí hay tablas.

# Servidores vinculados: el camino lateral que casi nadie prueba

Un *linked server* es una conexión preconfigurada de este MSSQL a **otro** servidor de base de datos, con credenciales guardadas. Es una característica de negocio corriente (consolidar informes entre sistemas) y, desde el punto de vista ofensivo, <mark style="background: #FFB86CA6;">un pivote con credenciales incluidas</mark>:

```sql
SELECT name, is_linked FROM sys.servers;
SELECT * FROM OPENQUERY([SQL02], 'SELECT SYSTEM_USER, IS_SRVROLEMEMBER(''sysadmin'')');
EXEC ('SELECT @@version') AT [SQL02];
```

<mark style="background: #FF5582A6;">El salto suele ser una escalada de privilegios</mark>: es habitual que el enlace esté configurado con una cuenta más privilegiada en el destino que la que tienes en el origen, y que los enlaces formen cadenas (`SQL01 → SQL02 → SQL03`). Si en el destino eres `sysadmin`, tienes `xp_cmdshell` allí. Herramientas: `mssqlclient.py` lo soporta nativamente, y `PowerUpSQL` (`Get-SQLServerLinkCrawl`) recorre la cadena entera. Se cruza con el área de [[Active Directory.base|Active Directory]], donde este vector es un clásico del movimiento lateral.

> [!info]+
> La otra escalada local típica de MSSQL es la **suplantación**: si tu login tiene el permiso `IMPERSONATE` sobre otro (lo que se consulta en `sys.database_permissions` / `sys.server_permissions`), un `EXECUTE AS LOGIN = 'sa'` te convierte en `sa` sin contraseña. Comprobarlo cuesta una consulta y resuelve muchos engagements.

# Conectarse a MSSQL

MSSQL escucha por defecto en **TCP 1433**; las instancias nombradas usan puertos dinámicos que se descubren consultando el **SQL Server Browser** en **UDP 1434**. Si un `nmap` solo ve el 1434 abierto, el servicio está ahí: hay que preguntarle el puerto.

## `impacket-mssqlclient` (Linux — la del pentester)

```shell-session
$ impacket-mssqlclient thomas:'TopSecretPassword23!'@SQL01 -db bsqlintro
SQL> SELECT * FROM INFORMATION_SCHEMA.TABLES;
```

<mark style="background: #FF5582A6;">Al ser una herramienta ofensiva, trae atajos como `enable_xp_cmdshell`</mark>:

```shell-session
SQL> enable_xp_cmdshell
SQL> xp_cmdshell whoami
nt service\mssqlserver
```

Con autenticación de Windows en un dominio se añade `-windows-auth`, y acepta hash NT en lugar de contraseña (`-hashes :<NT>`), lo que la conecta con [[15 - Pass the Hash (PtH)|Pass the Hash]]. Alternativa para barridos: `nxc mssql <rango> -u u -p p -q "SELECT @@version"`.

## `sqlcmd` (Windows, línea de comandos)

La utilidad nativa de Microsoft. El separador de lotes es `GO` (no `;`):

```powershell-session
PS> sqlcmd -S 'SQL01' -U 'thomas' -P 'TopSecretPassword23!' -d bsqlintro -W
1> SELECT TOP 5 firstName, lastName FROM users;
2> GO
```

El flag `-W` recorta espacios sobrantes y hace la salida más legible.

## SQL Server Management Studio (SSMS, GUI)

La interfaz gráfica de Microsoft. Útil para explorar bases visualmente cuando se dispone de credenciales y acceso, pero en explotación remota la línea de comandos manda.

> [!important]+
> Este módulo es **avanzado**: asume soltura construyendo consultas SQL. <mark style="background: #8000E1A6;">La diferencia frente a la SQLi clásica no es la sintaxis, sino que aquí **no veremos el resultado** de nuestras consultas</mark> y tendremos que inferirlo. Ese cambio de paradigma es lo que se introduce a continuación: [[01 - Introducción a Blind SQL Injection]].

> [!info]+ Fuentes
> - [Microsoft Learn — `SELECT ... OFFSET FETCH`](https://learn.microsoft.com/en-us/sql/t-sql/queries/select-order-by-clause-transact-sql) · [`LEN`](https://learn.microsoft.com/en-us/sql/t-sql/functions/len-transact-sql) (ignora espacios finales) · [`STRING_AGG`](https://learn.microsoft.com/en-us/sql/t-sql/functions/string-agg-transact-sql) (desde SQL Server 2017)
> - [Microsoft Learn — `sys.servers`](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-servers-transact-sql) y [`OPENQUERY`](https://learn.microsoft.com/en-us/sql/t-sql/functions/openquery-transact-sql)
> - [Microsoft Learn — Network protocols and ports](https://learn.microsoft.com/en-us/sql/sql-server/install/configure-the-windows-firewall-to-allow-sql-server-access) (TCP 1433, SQL Browser UDP 1434)
> - [PowerUpSQL](https://github.com/NetSPI/PowerUpSQL) (recorrido de cadenas de servidores vinculados)
