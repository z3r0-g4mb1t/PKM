---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: Qué rastro deja el abuso de GPO (cambios en SYSVOL, 5136/5137, la ejecución en los hosts) y cómo acotar el ruido de una técnica de alcance masivo
Fecha de actualización: 2026-11-22
Nota previa: "[[49 - Abuso de GPO]]"
Nota siguiente: "[[51 - MSSQL en Active Directory]]"
Area: "[[AD Abuso de GPO.base|Abuso de GPO]]"
---
---

El abuso de GPO es ruidoso por naturaleza: modifica objetos de directiva (auditados), escribe en SYSVOL (replicado y vigilado) y dispara ejecución en muchos hosts a la vez. Esta nota es su contraparte de detección y cómo reducir una huella que, por diseño, es grande.

# La telemetría

| Acción | Rastro | Fidelidad |
| --- | --- | --- |
| Modificar la GPO (AD) | `5136`/`5137` sobre el objeto GPO; cambio de `versionNumber` | Alta |
| Escribir el payload en SYSVOL | Cambio de ficheros en `\\dominio\SYSVOL\...\Policies\{GUID}\` (FIM, `4663`) | Alta |
| Tarea inmediata creada | En cada host afectado: `4698` (tarea programada creada) + `ScheduledTasks.xml` en SYSVOL | Muy alta |
| Ejecución del payload | En cada host: `4688` (proceso creado) como `SYSTEM`, proceso hijo anómalo de `svchost`/`taskeng` | Alta |
| Nuevo admin local | `4732` (miembro añadido a grupo local) en cada host | Alta |
| Enlace de GPO a OU | `5136` sobre `gPLink` de la OU | Alta |

<mark style="background: #FF5582A6;">El indicador más delator es el `ScheduledTasks.xml` en el directorio `Policies` de SYSVOL</mark>: una tarea inmediata (`<ImmediateTaskV2>`) recién aparecida es la firma clásica de SharpGPOAbuse/pyGPOAbuse, y los defensores la vigilan explícitamente. `Microsoft Defender for Identity` y las reglas de SYSVOL de muchos SIEM la marcan.

# Reducir el rastro

El alcance es el enemigo. Aplicando las tres preguntas de [[66 - OPSEC en AD - el modelo de detección y el mindset]]:

- <mark style="background: #FFB86CA6;">**Acota el objetivo con Security Filtering**</mark>: en vez de dejar la GPO afectando a toda la OU, filtra por seguridad para que **solo** se aplique al equipo que te interesa. Reduces el blast radius de cientos de hosts a uno —menos `4688`, menos riesgo de romper producción, menos probabilidad de tocar un honeypot.
- **Prefiere un derecho de usuario a un admin local** cuando baste: añadir `SeBackupPrivilege` a tu cuenta sobre el objetivo es más discreto que un `4732` de "nuevo administrador".
- **Limpia rápido**: la ventana entre que el payload corre y lo reviertes es la de exposición. Borra la tarea, el admin y el `ScheduledTasks.xml`, y restaura el `versionNumber` si puedes.
- **El timing importa**: la tarea corre al refrescar la política (90-120 min). Forzar `gpupdate /force` acelera pero genera actividad; esperar al ciclo natural es más silencioso.

> [!important]+ Para el informe
> El abuso de GPO suele indicar un problema de delegación de permisos sobre las políticas. Recomienda: revisar quién tiene escritura sobre cada GPO (debería ser solo `Domain Admins`/`Group Policy Creator Owners`), auditar los `gPLink` de las OUs, y monitorizar la aparición de `ImmediateTaskV2` en SYSVOL. Mapea a MITRE ATT&CK `T1484.001` (Group Policy Modification).

> [!info]+ Fuentes
> [eventos 5136/5137](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-5136), [MITRE T1484.001](https://attack.mitre.org/techniques/T1484/001/), [Microsoft — Group Policy security](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/group-policy/). OPSEC general en [[66 - OPSEC en AD - el modelo de detección y el mindset]].
