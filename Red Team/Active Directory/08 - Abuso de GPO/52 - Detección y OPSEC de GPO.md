---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Qué rastro deja el abuso de GPO (cambios en SYSVOL, 5136/5137, la ejecución en los hosts) y cómo acotar el ruido de una técnica de alcance masivo"
Fecha de actualización: 2026-12-26
Nota previa: "[[51 - Abuso de GPO]]"
Nota siguiente: "[[53 - MSSQL en Active Directory]]"
Area: "[[AD Abuso de GPO.base|Abuso de GPO]]"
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

El alcance es el enemigo. Aplicando las tres preguntas de [[68 - OPSEC en AD - el modelo de detección y el mindset]]:

- <mark style="background: #FFB86CA6;">**Acota el objetivo con Security Filtering**</mark>: en vez de dejar la GPO afectando a toda la OU, filtra por seguridad para que **solo** se aplique al equipo que te interesa. Reduces el blast radius de cientos de hosts a uno —menos `4688`, menos riesgo de romper producción, menos probabilidad de tocar un honeypot.
- **Prefiere un derecho de usuario a un admin local** cuando baste: añadir `SeBackupPrivilege` a tu cuenta sobre el objetivo es más discreto que un `4732` de "nuevo administrador".
- **Limpia rápido**: la ventana entre que el payload corre y lo reviertes es la de exposición. Borra la tarea, el admin y el `ScheduledTasks.xml`, y restaura el `versionNumber` si puedes.
- **El timing importa**: la tarea corre al refrescar la política (90-120 min). Forzar `gpupdate /force` acelera pero genera actividad; esperar al ciclo natural es más silencioso.

> [!important]+ Para el informe
> El abuso de GPO suele indicar un problema de delegación de permisos sobre las políticas. Recomienda: revisar quién tiene escritura sobre cada GPO (debería ser solo `Domain Admins`/`Group Policy Creator Owners`), auditar los `gPLink` de las OUs, y monitorizar la aparición de `ImmediateTaskV2` en SYSVOL. Mapea a MITRE ATT&CK `T1484.001` (Group Policy Modification).


# Lo que de verdad delata un abuso de GPO

La telemetría de GPO tiene una peculiaridad que conviene entender antes de confiar en ella: <mark style="background: #ADCCFFA6;">una GPO son dos objetos, y cada mitad deja un rastro distinto</mark> ([[51 - Abuso de GPO]]).

| Dónde | Señal | El matiz |
| --- | --- | --- |
| LDAP | `5136` (atributo de directorio modificado) | Solo existe si está activada la auditoría de cambios en el directorio. **No** es el valor por defecto |
| LDAP | `5137`/`5141` (objeto creado / borrado) | Delata la GPO nueva, no la modificada |
| SYSVOL | Auditoría de acceso a ficheros (`4663`) | Se audita como cualquier recurso SMB — y casi nunca está configurada |
| Cliente | `4698` (tarea programada creada) | <mark style="background: #FF5582A6;">La señal más fiable</mark>: aparece en **cada** equipo afectado, a la vez |
| Cliente | `1030`/`1058` (fallo al procesar política) | Un pico aquí suele significar que alguien rompió el ACL |

<mark style="background: #8000E1A6;">El `4698` masivo es la firma inconfundible</mark>, y es la que no puedes evitar: el poder del ataque *es* su alcance, así que docenas de hosts creando la misma tarea en la misma ventana de 90 minutos es exactamente lo que un SOC correlaciona primero. No hay forma de hacer eso silencioso; solo de hacerlo **pequeño**, acotando el alcance a un único host con el filtrado de seguridad bien hecho.

> [!important]+ El `versionNumber` es tu rastro más difícil de borrar
> Al modificar una GPO hay que incrementar su número de versión para que los clientes la relean. <mark style="background: #FFB8EBA6;">Ese incremento queda en el objeto y es trivialmente comparable con el histórico</mark>: una GPO cuya versión sube sin un cambio registrado en la gestión de cambios es un hallazgo por sí solo, aunque hayas borrado la tarea y el XML.
>
> Consecuencia para la limpieza: revertir el contenido **no** revierte la versión. Puedes dejar la GPO funcionalmente como estaba y seguir dejando la huella de que alguien la tocó. Dilo en el informe en vez de confiar en que no se note — y si la operación exige sigilo real, valora si el abuso de GPO es la vía correcta en absoluto.

> [!info]+ Fuentes
> [eventos 5136/5137](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-5136), [MITRE T1484.001](https://attack.mitre.org/techniques/T1484/001/), [Microsoft — Group Policy security](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/group-policy/). OPSEC general en [[68 - OPSEC en AD - el modelo de detección y el mindset]].
