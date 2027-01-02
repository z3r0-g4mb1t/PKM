---
tags:
  - Web/Red-Team
  - SQLi
  - Seguridad/Prevencion-Vulnerabilidad
  - Tipo/Defensa
Descripción: "La defensa contra la blind SQLi es la de cualquier SQLi, más las contramedidas específicas de MSSQL que neutralizan xp_cmdshell, el leak NetNTLM y OPENROWSET"
Fecha de actualización: 2026-12-10
Nota previa: "[[13 - Herramientas para Blind SQLi]]"
Nota siguiente: "[[15 - Playbook de Blind SQL Injection]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
La defensa contra la blind SQLi es la misma que contra cualquier SQLi —no hay nada especial en que la inyección sea ciega—. Las medidas base están en la nota canónica de [[09 - Mitigación de SQL Injection|mitigación]]; aquí se resume y se añaden las **contramedidas específicas de MSSQL**, que son las que neutralizan los ataques de este módulo.

# La base: parametrizar (recordatorio)

<mark style="background: #ADCCFFA6;">La defensa real sigue siendo la [[09 - Mitigación de SQL Injection|consulta parametrizada]]</mark>. En el driver `sqlsrv` de PHP para MSSQL:

```php
// Vulnerable — concatena la entrada
$sql = "SELECT email FROM accounts WHERE username = '" . $_POST['username'] . "'";
// Seguro — placeholder + parámetro aparte
$sql = "SELECT email FROM accounts WHERE username = ?";
$stmt = sqlsrv_query($conn, $sql, array($_POST['username']));
```

A esto se suman la validación por allowlist de identificadores y, contra la inyección de [[07 - SQL Injection de segundo orden|segundo orden]], tratar como no confiables también los datos que vienen de la base de datos.

# Lo crítico en MSSQL: privilegio mínimo

Cada ataque de este módulo dependía de un privilegio excesivo de la cuenta de la aplicación. <mark style="background: #FF5582A6;">El privilegio mínimo no previene la inyección, pero desactiva su escalada</mark> —y en MSSQL la escalada es lo grave, porque va del dato al host y al dominio—:

| Ataque MSSQL | Privilegio que lo habilita | Contramedida |
| ------------ | -------------------------- | ------------ |
| [[10 - MSSQL ejecución de comandos con xp_cmdshell\|xp_cmdshell]] (RCE) | rol `sysadmin` | No usar `sa`; cuenta de mínimos privilegios |
| [[11 - MSSQL robo de hashes NetNTLM\|NetNTLM leak]] | `EXECUTE` sobre `xp_dirtree` (a menudo `public`) | Revocar; filtrar SMB saliente |
| [[12 - MSSQL lectura de archivos\|File read]] (`OPENROWSET`) | `ADMINISTER BULK OPERATIONS` + `Ad Hoc Distributed Queries` | No conceder; dejar la opción apagada |
| Servidores vinculados | enlace con cuenta privilegiada en destino | Configurar enlaces con cuentas de mínimos |
| Suplantación | `IMPERSONATE` sobre un login privilegiado | No conceder `IMPERSONATE` a cuentas de app |

> [!important]+
> <mark style="background: #FFB86CA6;">Nunca ejecutes las consultas de la aplicación como `sa`</mark>. MSSQL tiene roles de base de datos integrados (`db_datareader`, `db_datawriter`); la cuenta web debería tener solo el rol `public` más los permisos imprescindibles. Y un paso que casi nadie da: ejecutar el servicio de SQL Server con una **cuenta de dominio sin privilegios** y sin acceso a shares, en lugar de una cuenta reutilizada — eso convierte el [[11 - MSSQL robo de hashes NetNTLM|leak de NetNTLM]] en un hash que no abre ninguna puerta.

![Roles de base de datos integrados en SQL Server y sus permisos: db_owner, db_datareader, db_datawriter, db_ddladmin, db_securityadmin, db_accessadmin, db_backupoperator.](03 - Archivos/Images/Web-Pentesting/SQL-Injection/1.png)

# Deshabilitar funciones peligrosas

Para una cuenta que no las necesita, se revoca la ejecución de las funciones abusables:

```sql
REVOKE EXECUTE ON xp_dirtree FROM public;
EXEC sp_configure 'xp_cmdshell', 0; RECONFIGURE;
EXEC sp_configure 'Ole Automation Procedures', 0; RECONFIGURE;
EXEC sp_configure 'Ad Hoc Distributed Queries', 0; RECONFIGURE;
```

> [!warning]+
> No conviene **eliminar** del todo estas funciones: el propio servidor las usa internamente. Lo correcto es **revocar su ejecución** a la cuenta de la aplicación y mantener las opciones de configuración apagadas (su estado por defecto). `xp_cmdshell` deshabilitado no impide que un `sysadmin` lo reactive —de ahí que lo importante sea no ser `sysadmin`—.

# Lo que la parametrización no cubre: detectar la extracción

Una blind SQLi deja una firma muy característica aunque la inyección en sí sea invisible: <mark style="background: #8000E1A6;">cientos o miles de peticiones casi idénticas al mismo endpoint, con micro-variaciones en un parámetro</mark>. Es, de hecho, más fácil de **detectar** que de prevenir con reglas de aplicación. Las señales que alimentan la detección, desarrolladas en [[03 - Detección y telemetría de SQL injection]]:

- Picos de peticiones al mismo endpoint con el mismo origen y respuestas que alternan entre dos tamaños (boolean) o entre rápido y lento (time).
- Consultas DNS salientes del servidor de BD a dominios de alta entropía (exfiltración [[09 - Exfiltración Out-of-Band por DNS|OOB]]).
- `sqlservr.exe` originando tráfico SMB/445 ([[11 - MSSQL robo de hashes NetNTLM|coerción]]) o procesos hijo `cmd.exe`/`powershell.exe` ([[10 - MSSQL ejecución de comandos con xp_cmdshell|xp_cmdshell]]).
- La auditoría nativa de SQL Server (`SQL Server Audit`, Extended Events) registrando `WAITFOR`, `OPENROWSET` o accesos masivos a `INFORMATION_SCHEMA`.

> [!info]+
> Defensa en profundidad adicional: desactivar mensajes de error en producción (dificulta el fingerprinting), un WAF como capa perimetral con `rate limiting` por endpoint (que ataca directamente la viabilidad de la extracción a ciegas), y RLS para acotar qué ve cada cuenta. El `rate limiting` merece énfasis aquí: <mark style="background: #FFB86CA6;">es la única defensa que ataca el **coste** del ataque, no su posibilidad</mark> — y contra una blind, que necesita miles de peticiones, encarecer cada petición es desproporcionadamente efectivo.

Con esto se cierra la SQLi a ciegas. El último módulo del path lleva la explotación al terreno white-box y a las técnicas más avanzadas: [[00 - Introducción a PostgreSQL|SQLi avanzado]].

> [!info]+ Fuentes
> - [Microsoft Learn — SQL Server surface area configuration](https://learn.microsoft.com/en-us/sql/relational-databases/security/surface-area-configuration) (`xp_cmdshell`, OLE, Ad Hoc Distributed Queries por defecto en off)
> - [Microsoft Learn — Database-level roles](https://learn.microsoft.com/en-us/sql/relational-databases/security/authentication-access/database-level-roles) (roles fijos y `public`)
> - [Microsoft Learn — SQL Server Audit](https://learn.microsoft.com/en-us/sql/relational-databases/security/auditing/sql-server-audit-database-engine)
