---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: Qué telemetría deja cada tipo de delegación (unconstrained, constrained, RBCD) y cómo operar con el menor rastro posible
Fecha de actualización: 2026-11-22
Nota previa: "[[35 - Delegación basada en recursos (RBCD)]]"
Nota siguiente: "[[37 - Primer de ADCS]]"
Area: "[[AD Delegación de Kerberos.base|Delegación de Kerberos]]"
---
---

La delegación es potente pero deja rastro característico: creación de cuentas de máquina, modificación de atributos sensibles y un patrón S4U que el tráfico Kerberos normal rara vez produce. Esta nota consolida la telemetría de las tres variantes y cómo reducirla, como contraparte del sub-tema. El marco general de OPSEC de Kerberos está en [[68 - OPSEC de Kerberos]]; aquí se concreta a la delegación.

# La telemetría, por variante

| Ataque | Indicador principal | Fidelidad |
| --- | --- | --- |
| **Unconstrained** — coerción | Autenticación de máquina **inesperada** (el DC autenticándose a un servidor normal) | Alta |
| **Unconstrained** — cosecha de TGT | Acceso a LSASS en el host unconstrained (`Sysmon 10`, handle a `lsass`) | Muy alta |
| **Constrained** — S4U | `4769` (TGS) con el patrón S4U2Self+S4U2Proxy a nombre de un usuario privilegiado | Media-alta |
| **RBCD** — paso 1 | `4741` (cuenta de equipo creada) por un usuario no administrativo | Alta |
| **RBCD** — paso 2 | `5136` (objeto modificado) sobre `msDS-AllowedToActOnBehalfOfOtherIdentity` | Muy alta |
| Todas — downgrade | `4769`/`4768` con `Ticket Encryption Type 0x17` (RC4) en dominio AES | Alta |

<mark style="background: #FF5582A6;">El `5136` sobre `msDS-AllowedToActOnBehalfOfOtherIdentity` es la joya del defensor</mark>: ese atributo casi nunca cambia en operación normal, así que cualquier escritura es sospechosa de RBCD. `Microsoft Defender for Identity` trae detección dedicada para abuso de delegación y correla la creación de la cuenta de máquina con el S4U posterior.

# Reducir el rastro

Las tres preguntas de [[66 - OPSEC en AD - el modelo de detección y el mindset]] aplicadas a la delegación:

- **Encryption type**: ejecuta S4U en **AES** si el dominio es AES (Rubeus usa la clave que le des; prefiere `/aes256` al `/rc4`). Forzar RC4 para "ir más rápido" en el crackeo no aplica aquí —no crackeas nada, suplantas— así que no hay excusa para el downgrade.
- **RBCD con cuota 0 si puedes**: si logras usar una cuenta de máquina que ya controlas en vez de crear una, evitas el `4741`. Queda el `5136`, inevitable.
- **Limpia el atributo** inmediatamente tras usarlo ([[35 - Delegación basada en recursos (RBCD)]]): no por evasión —el `5136` ya saltó— sino por higiene y para no dejar persistencia detectable en la siguiente auditoría (PingCastle marca el atributo).
- **Unconstrained**: la coerción del DC es ruidosa por definición. Si el objetivo es sigilo, un servidor unconstrained donde ya haya sesiones de alto valor (esperar en vez de coaccionar) es más silencioso, a costa de tiempo.
- **Objetivo suplantable**: no intentes suplantar a un miembro de `Protected Users` o marcado *sensitive* — además de fallar, el intento rechazado es en sí una alerta.

> [!important]+ La configuración de delegación es un hallazgo por sí misma
> Para el informe de un pentest, una cuenta con unconstrained delegation que no sea un DC, o una delegación constrained hacia un SPN de DC, es un hallazgo **crítico** independientemente de que lo explotes: es una ruta directa a DA esperando a cualquier atacante. Mapea cada una a MITRE ATT&CK (`T1558.003` roasting, `T1550` uso de material alternativo) y recomienda `MachineAccountQuota=0`, `Protected Users` para los admins y revisar `msDS-AllowedToDelegateTo`/`AllowedToAct`.

> [!info]+ Fuentes
> [MDI — delegation alerts](https://learn.microsoft.com/en-us/defender-for-identity/alerts-overview), eventos [`5136`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-5136) y [`4741`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4741), [PingCastle](https://www.pingcastle.com/). OPSEC de Kerberos en [[68 - OPSEC de Kerberos]]; forjado de tickets en [[69 - Forjado de tickets y su detección]].
