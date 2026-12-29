---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "Qué telemetría deja cada tipo de delegación, qué controles hacen fallar el ataque antes de empezarlo y cómo operar con el menor rastro posible"
Fecha de actualización: 2026-12-26
Nota previa: "[[37 - Delegación basada en recursos (RBCD)]]"
Nota siguiente: "[[38b - Playbook de abuso de ACLs y delegación]]"
Area: "[[AD Delegación de Kerberos.base|Delegación de Kerberos]]"
---

La delegación es potente pero deja un rastro característico: creación de cuentas de máquina, modificación de atributos que no cambian nunca y un patrón S4U que el tráfico Kerberos normal rara vez produce. Esta nota consolida esa telemetría y, antes, <mark style="background: #ADCCFFA6;">los controles que hacen fallar el ataque de entrada</mark> — que es lo que conviene comprobar primero, porque un intento rechazado cuesta lo mismo en alertas que uno exitoso. El marco general está en [[70 - OPSEC de Kerberos]].

# Primero: ¿va a funcionar siquiera?

Tres controles deciden si el ataque tiene recorrido, y los tres son consultables antes de tocar nada:

| Control | Qué impide | Cómo comprobarlo |
| --- | --- | --- |
| `ms-DS-MachineAccountQuota = 0` | Crear la cuenta de máquina del paso 1 de RBCD | `nxc ldap <dc> -u u -p p -M maq` |
| *Sensitive and cannot be delegated* (`NOT_DELEGATED`, `0x100000`) | Suplantar a **esa** cuenta por delegación | Filtro LDAP sobre `userAccountControl` |
| `Protected Users` (grupo `525`) | Suplantar a sus miembros, **y** el uso de RC4 y NTLM por su parte | Enumerar el grupo |

```shell-session
$ nxc ldap 172.16.5.5 -u forend -p 'Klmcargo2' \
      --query '(&(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=1048576))' 'sAMAccountName'
$ bloodyAD --host dc01 -d inlanefreight.local -u forend -p 'Klmcargo2' get object 'Protected Users' --attr member
```

> [!important]+ El borde que casi siempre existe
> `Protected Users` tiene una limitación estructural que juega a tu favor: <mark style="background: #FF5582A6;">«accounts for services and computers **cannot** be members»</mark>. Es decir, el control que bloquea la delegación de usuarios **no se puede aplicar a las cuentas de equipo**, que son precisamente el objetivo de RBCD y el sujeto de la delegación sin restricciones. Para esas, el único equivalente es marcarlas *sensitive* una por una — y rara vez se hace.
>
> Lo mismo con las **Authentication Policies**: un silo creado y dejado en su modo por defecto solo audita, no bloquea. Merece la pena mirarlo (`Get-ADAuthenticationPolicySilo -Filter 'Enforce -eq $False'`) porque es a la vez una vía abierta y un hallazgo de informe. Detalle de ambos controles en [[64 - Hardening de Active Directory]].

# La telemetría, por variante

| Ataque | Indicador principal | Fidelidad |
| --- | --- | --- |
| **Unconstrained** — coerción | Autenticación de máquina **inesperada** (el DC autenticándose a un servidor normal) | Alta |
| **Unconstrained** — cosecha de TGT | Acceso a LSASS en el host unconstrained (`Sysmon 10`, handle a `lsass`) | Muy alta |
| **Constrained** — S4U | `4769` (TGS) con el patrón S4U2Self+S4U2Proxy a nombre de un usuario privilegiado | Media-alta |
| **RBCD** — paso 1 | `4741` (cuenta de equipo creada) por un usuario no administrativo | Alta |
| **RBCD** — paso 2 | `5136` (objeto modificado) sobre `msDS-AllowedToActOnBehalfOfOtherIdentity` | Muy alta |
| Todas — downgrade | `4769`/`4768` con `Ticket Encryption Type 0x17` (RC4) en dominio AES | Alta |
| Intento contra cuenta protegida | `4769` fallido por delegación denegada | <mark style="background: #FFB86CA6;">Muy alta — y lo generas tú al tantear</mark> |

<mark style="background: #FF5582A6;">El `5136` sobre `msDS-AllowedToActOnBehalfOfOtherIdentity` es la joya del defensor</mark>: ese atributo casi nunca cambia en operación normal, así que cualquier escritura es sospechosa. `Microsoft Defender for Identity` trae detección dedicada para abuso de delegación y correla la creación de la cuenta de máquina con el S4U posterior — no son dos eventos sueltos para un SOC maduro, es una cadena.

Dos matices que cambian cómo se lee esta tabla:

**El `4741` depende de quién mire.** Una cuenta de equipo creada es un evento rutinario en una organización que despliega portátiles; lo anómalo es **quién** la crea y **desde dónde**. Si tu usuario comprometido es de un departamento que nunca une equipos al dominio, el `4741` es ruidoso; si es de IT, pasa casi desapercibido. Elige la cuenta con la que creas `EVILPC$` pensando en eso.

**El `5136` solo existe si está activada la auditoría de cambios del directorio.** No es el defecto en todas partes: requiere *Audit Directory Service Changes* y la SACL correspondiente. <mark style="background: #8000E1A6;">Donde no está, el paso 2 de RBCD es prácticamente invisible</mark> — lo que no quiere decir que puedas contar con ello, sino que el nivel de madurez del cliente determina tu margen, y merece la pena mirarlo ([[65 - Auditoría avanzada en AD]]).

# Reducir el rastro

Las tres preguntas de [[68 - OPSEC en AD - el modelo de detección y el mindset]] aplicadas a la delegación:

- **Encryption type**: ejecuta S4U en **AES** si el dominio es AES (Rubeus usa la clave que le des; prefiere `/aes256` al `/rc4`). Forzar RC4 para "ir más rápido" en el crackeo no aplica aquí —no crackeas nada, suplantas— así que no hay excusa para el downgrade.
- **Reutiliza en vez de crear**: si logras usar una cuenta de máquina que ya controlas en lugar de crear una, evitas el `4741`. También vale cualquier cuenta con un **SPN**: la delegadora no tiene que ser un equipo, y un kerberoasting previo puede darte una ([[28 - Kerberoasting]]).
- **Limpia el atributo** inmediatamente tras usarlo ([[37 - Delegación basada en recursos (RBCD)]]): no por evasión —el `5136` ya saltó— sino por higiene y para no dejar una puerta trasera de delegación que la siguiente auditoría encuentre (PingCastle marca el atributo).
- **No tantees objetivos protegidos**: el rechazo del KDC es una alerta de alta fidelidad y no te cuesta nada evitarlo si has hecho las consultas del primer apartado.
- **Unconstrained**: la coerción del DC es ruidosa por definición. Si el objetivo es sigilo, un servidor unconstrained donde ya haya sesiones de alto valor (esperar en vez de coaccionar) es más silencioso, a costa de tiempo.

> [!important]+ La configuración de delegación es un hallazgo por sí misma
> Para el informe, una cuenta con unconstrained delegation que no sea un DC, o una delegación constrained hacia un SPN de DC, es un hallazgo **crítico** independientemente de que lo explotes: es una ruta directa a DA esperando a cualquier atacante. Mapea cada una a MITRE ATT&CK (`T1558.003` roasting, `T1550` uso de material alternativo) y recomienda `MachineAccountQuota=0`, *sensitive and cannot be delegated* para los admins, `Protected Users` donde aplique, y revisar `msDS-AllowedToDelegateTo`/`AllowedToAct` en todo el dominio ([[64 - Hardening de Active Directory]]).

> [!info]+ Fuentes
> [MDI — alerts overview](https://learn.microsoft.com/en-us/defender-for-identity/alerts-overview), eventos [`5136`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-5136) y [`4741`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4741), [PingCastle](https://www.pingcastle.com/). Las citas sobre `Protected Users` y los silos, de [How to configure protected accounts](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/how-to-configure-protected-accounts) (consultado 2026-12-26). Forjado de tickets en [[71 - Forjado de tickets y su detección]].
