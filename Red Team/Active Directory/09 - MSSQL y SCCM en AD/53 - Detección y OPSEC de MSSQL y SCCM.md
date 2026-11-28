---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: Qué rastro dejan los ataques a MSSQL (xp_cmdshell, coerción UNC, enlaces) y a SCCM (registro de dispositivo, relay al site server) y cómo reducirlo
Fecha de actualización: 2026-11-22
Nota previa: "[[52 - SCCM y MECM en Active Directory]]"
Nota siguiente: "[[54 - Primer de trusts de dominio]]"
Area: "[[AD MSSQL y SCCM.base|MSSQL y SCCM]]"
---
---

MSSQL y SCCM dejan telemetría muy específica, y varias de sus técnicas son de las de "no hay evasión limpia, solo elección de momento". Esta nota cierra el sub-tema con lo que ve el defensor y cómo acotar el ruido.

# MSSQL

| Acción | Rastro | Fidelidad |
| --- | --- | --- |
| Activar `xp_cmdshell` | `sp_configure` en el log de SQL; proceso hijo de `sqlservr.exe` | Muy alta |
| `EXECUTE AS` / cambio de contexto | SQL Audit (si está activo) | Media |
| Coerción UNC (`xp_dirtree`) | Autenticación de la cuenta de servicio SQL hacia un host inesperado | Alta |
| Crawling de enlaces | Consultas `OPENQUERY`/`AT [srv]` encadenadas | Baja (salvo SQL Audit) |

- <mark style="background: #FF5582A6;">Un `sqlservr.exe` lanzando `cmd.exe`/`powershell.exe` es la firma que todo EDR vigila</mark>. Si puedes, evita `xp_cmdshell` y usa la cuenta de servicio robada por otra vía (su hash, un ticket). Si solo buscas credenciales, la **coerción UNC** no activa xp_cmdshell y es más discreta —pero genera la autenticación saliente.
- El crawling de enlaces es, de las técnicas MSSQL, la más silenciosa si no hay SQL Audit: son consultas legítimas de SQL a SQL.

# SCCM

| Acción | Rastro | Fidelidad |
| --- | --- | --- |
| Registro de dispositivo falso | Nuevo registro de cliente en el MP / base de datos | Media-alta |
| Solicitud de políticas anómala | Petición de política de un equipo recién aparecido | Media |
| Coerción del site server | Autenticación de máquina del site server a un host inesperado | Alta |
| Relay a la site database | Conexión MSSQL del site server desde un origen raro; cambios en la DB | Alta |
| Despliegue / CMPivot | Acción de despliegue, ejecución masiva en clientes | Muy alta |

<mark style="background: #FFB86CA6;">El registro de un dispositivo que luego pide políticas y desaparece es un patrón detectable</mark>; y la coerción del site server es, como toda coerción, anómala por definición. El despliegue masivo o una consulta CMPivot amplia son muy visibles.

# Reducir el rastro y recomendar la defensa

- **MSSQL**: prefiere robar la credencial de servicio a `xp_cmdshell`; si coaccionas por UNC, hazlo puntual, no en bucle. Para el informe: deshabilitar `xp_cmdshell`, revisar enlaces con privilegios excesivos, cuentas de servicio con mínimo privilegio (no `sysadmin` por defecto), y SQL Audit activo.
- **SCCM**: el registro y la coerción no tienen evasión limpia — es cuestión de momento y de no barrer. Para el informe, las mitigaciones que **matan** los ataques: <mark style="background: #8000E1A6;">firmar y exigir EPA (elimina el relay), migrar de NAA a PKI/Enhanced HTTP, acotar el *client push account* por colecciones y quitar sus privilegios de admin local globales</mark>, y separar la site database del site server.

> [!important]+ Para el informe
> SCCM mal configurado es un hallazgo **crítico**: el site server es, en la práctica, un segundo Domain Admin. Mapea a MITRE ATT&CK (`T1072` software de despliegue para ejecución). El proyecto **Misconfiguration Manager** trae, para cada ataque (CRED/ELEVATE/TAKEOVER), su `DETECT` y `PREVENT` correspondientes — úsalo como fuente de remediación en el informe.

> [!info]+ Fuentes
> [Misconfiguration Manager — DETECT/PREVENT](https://github.com/subat0mik/Misconfiguration-Manager), [Microsoft — SQL Server audit](https://learn.microsoft.com/en-us/sql/relational-databases/security/auditing/), [MITRE T1072](https://attack.mitre.org/techniques/T1072/). OPSEC general en [[66 - OPSEC en AD - el modelo de detección y el mindset]].
