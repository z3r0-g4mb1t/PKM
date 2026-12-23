---
tags:
  - Bases-de-Datos
  - SQL
Descripción: "MSSQL de 0: protocolo TDS e instancias, logins vs usuarios y roles (sysadmin/public), impersonation y SPN/Kerberoasting, y la superficie que da RCE y lateral"
Fecha de actualización: 2026-11-28
Nota previa:
Nota siguiente:
Area: "[[Bases de Datos.base|Bases de Datos]]"
---

<mark style="background: #ADCCFFA6;">`Microsoft SQL Server` (`MSSQL`) es el `RDBMS` de Microsoft, profundamente integrado con Windows y **Active Directory**</mark>. Esa integración es lo que lo hace un objetivo clave del pentest interno: comprometer un MSSQL es, muy a menudo, un paso hacia comprometer identidades del dominio.

# Protocolo y puertos

- Habla **`TDS`** (*Tabular Data Stream*), el protocolo de aplicación propio de SQL Server, sobre TCP.
- **`TCP 1433`** — instancia por defecto (`MSSQLSERVER`).
- **`UDP 1434`** — *SQL Server Browser*: las **instancias con nombre** usan puertos TCP **dinámicos**, y el Browser los resuelve. Consultarlo (`mssql_ping`) enumera todas las instancias del host y sus puertos — por eso se escanea el `UDP/1434` además del `1433`.

# Autenticación: logins, usuarios y roles

Esto hay que entenderlo de 0 porque define qué puedes hacer una vez dentro. MSSQL tiene dos niveles de principales:

- **Logins** (nivel servidor) — quién se puede conectar. Dos modos:
  - **Windows Authentication** (integrada): usa identidades de Windows/AD (NTLM/Kerberos). El `sa` puede estar deshabilitado y todo pasar por cuentas de dominio.
  - **SQL Server Authentication**: logins internos del motor (el clásico `sa` + contraseña). El *mixed mode* habilita ambos.
- **Usuarios** (nivel base de datos) — un login se mapea a un usuario dentro de cada base.
- **Roles** — agrupan permisos:
  - **`sysadmin`** (rol de servidor) = <mark style="background: #FF5582A6;">**dios**</mark>. Puede todo, incluido `xp_cmdshell`. El `sa` es miembro.
  - **`public`** — rol por defecto de todo login; lo mínimo.
  - **`db_owner`** (rol de base) — dueño de una base concreta.

## Impersonation: una vía de escalada

<mark style="background: #FFB86CA6;">SQL Server permite a un principal "actuar como" otro</mark> si tiene el permiso `IMPERSONATE` sobre él (`EXECUTE AS LOGIN = 'sa'`). Una mala asignación de este permiso deja a un usuario de bajo privilegio **escalar a `sysadmin`** dentro del propio motor — se enumera con consultas sobre `sys.server_permissions`. Es un privesc puramente SQL, sin tocar el SO.

## SPN y Kerberoasting

Cuando SQL Server corre bajo una **cuenta de dominio**, registra un **SPN** (`MSSQLSvc/host:puerto`) en AD para permitir autenticación Kerberos. <mark style="background: #8000E1A6;">Cualquier usuario del dominio puede pedir un ticket de servicio (TGS) para ese SPN y crackearlo offline</mark> (*Kerberoasting*) → recupera la contraseña de la cuenta de servicio SQL. Es de los caminos más rentables contra MSSQL en AD, y no requiere ni conectarse al motor. El detalle vive en el área de [[Active Directory.base|Active Directory]].

# Bases de datos del sistema

`master` (config del servidor, logins), `model` (plantilla), `msdb` (SQL Agent, jobs programados — vector de ejecución), `tempdb` (temporal). Enumerarlas orienta sobre configuración y trabajos.

# La superficie que lo hace peligroso

Funcionalidad que, mal gobernada, da RCE y movimiento lateral:

| Mecanismo | Qué permite |
| - | - |
| **`xp_cmdshell`** | Ejecuta comandos del **SO** desde SQL (deshabilitado por defecto; `sysadmin` lo reactiva). |
| **Linked servers** | Enlaces a otros SQL → consultas y comandos **en cadena** (pivoting). |
| **`xp_dirtree`/`xp_subdirs`** | Fuerzan al servicio a autenticarse contra una ruta UNC → fuga del hash **NetNTLM**. |
| **OLE Automation** (`sp_OACreate`) | Instanciar objetos COM → escribir ficheros, ejecutar. |
| **CLR assemblies** (`CREATE ASSEMBLY`) | Cargar código .NET en el motor → RCE sin `xp_cmdshell`. |
| **`sp_execute_external_script`** | Ejecuta Python/R (Machine Learning Services) → RCE. |

# Relevancia ofensiva

Un MSSQL accesible es potencialmente RCE (`xp_cmdshell`, CLR, OLE), captura de credenciales de dominio (`xp_dirtree` + relay), Kerberoasting de su cuenta de servicio, e `IMPERSONATE`/linked-server privesc. La enumeración y explotación se tratan en [[12 - MSSQL|Footprinting de MSSQL]] y [[07 - Ataque a MSSQL|bases de datos SQL]]; las técnicas SQL genéricas se comparten con [[00 - Introducción a SQL Injection|SQL Injection]].

> [!info]+ Fuentes
> - Documentación oficial de Microsoft sobre [TDS (MS-TDS)](https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-tds/) y el modelo de seguridad de SQL Server (principales, roles, securables).
