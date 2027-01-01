---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Reporting
  - Tipo/Defensa
Descripción: "Cómo se defiende AD y por qué le importa al pentester: qué controles esperar, qué ataques van a fallar por su culpa y dónde siguen teniendo agujeros explotables"
Fecha de actualización: 2026-12-31
Nota previa: "[[63 - Persistencia de directorio]]"
Nota siguiente: "[[64b - El bloqueo de NTLM y su retirada]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---

La otra cara del área: cómo se defiende AD. Para el pentester no es relleno — <mark style="background: #ADCCFFA6;">saber qué controles esperar te dice qué ataques van a fallar antes de gastarlos, y recomendar la remediación es parte del trabajo</mark>. Y, sobre todo, cada control tiene un borde: saber **dónde deja de aplicar** es lo que diferencia un intento a ciegas de uno informado.

# Documentar y auditar

No se protege lo que no se conoce. La base es un inventario vivo: cuentas privilegiadas, `SPNs`, trusts, GPOs, delegaciones y ACLs sensibles. <mark style="background: #FFB8EBA6;">La mayoría de las rutas que explota esta área existen porque nadie las auditó</mark>. Herramientas de medición en [[65 - Auditoría avanzada en AD]].

# Los controles que rompen las cadenas

| Control | Ataque que mitiga |
| --- | --- |
| `Protected Users` + Authentication Policy Silos | PtH, delegación y robo de credenciales de **usuarios** (ver abajo: no cubre equipos ni servicios) |
| `gMSA` (cuentas de servicio gestionadas) | [[28 - Kerberoasting]] (contraseñas de 120+ chars, rotadas solas) |
| Kerberos armoring (FAST) + exigir AES y retirar RC4 | Esnifado/manipulación de la pre-auth; endurece (no elimina) el roasting → [[70 - OPSEC de Kerberos]] |
| `LAPS` / LAPS v2 | Reutilización de admin local ([[27 - Password Spraying interno]]) |
| Deshabilitar `LLMNR`/`NBT-NS` (y `mDNS`) | [[21 - Envenenamiento LLMNR y NBT-NS]] |
| `SMB signing` + LDAP signing/channel binding **+ parche oct-2026** | NTLM relay ([[23 - NTLM Relay]]) |
| Bloqueo de NTLM (`Restrict NTLM`) → [[64b - El bloqueo de NTLM y su retirada]] | Relay, PtH de dominio y envenenamiento, **de golpe** |
| Administración por niveles (tier 0/1/2) | Movimiento lateral, sesiones de DA en estaciones |
| Remote Credential Guard para RDP, forzado por **política de cliente** en los equipos gestionados | Robo de credenciales por RDP. <mark style="background: #FF5582A6;">No cubre Pass-the-Hash</mark> — ver el aviso del final ([[46 - Movimiento lateral]]) |
| Rotar `krbtgt` (2×) | [[60 - Golden ticket]] y SID History cross-domain |
| Selective Authentication en trusts salientes | Kerberoasting cross-forest y foreign membership ([[58 - Abuso de trust cross-forest]]) |
| SID filtering/quarantine + auditar `sIDHistory` + `EnableSidHistory` off tras migraciones | ExtraSids / SID History ([[57 - Ataque a trust hijo a padre]]) |
| `MachineAccountQuota=0` + revisar `AllowedToDelegateTo`/`AllowedToAct` + *sensitive and cannot be delegated* | [[34 - Primer de delegación de Kerberos\|Delegación]] (unconstrained/constrained/RBCD) |
| Strong cert mapping (ya por defecto) + endurecer plantillas/CA + EPA en la web de la CA | [[39 - Primer de ADCS\|ADCS]] (`ESC1`-`ESC16`) |
| Restringir escritura de GPO a `Domain Admins` + Security Filtering | [[51 - Abuso de GPO\|Abuso de GPO]] |
| Firmar + EPA, PKI en vez de NAA, acotar client push account | [[54 - SCCM y MECM en Active Directory\|SCCM/MECM]] |
| Auditar `CreateChild` en OUs + parche de dMSA | [[63 - Persistencia de directorio\|BadSuccessor / golden gMSA]] |

<mark style="background: #FFB86CA6;">Casi cada ataque de esta área tiene un control que lo neutraliza</mark>; el problema es que rara vez están todos puestos. Los dos primeros de la tabla son los menos entendidos y los que más cambian un engagement, así que merecen explicación propia.

# `Protected Users`: qué bloquea exactamente

El grupo `525` no es "una marca de cuenta importante": cambia el comportamiento del KDC y del cliente. Microsoft separa sus efectos en dos mitades, y la distinción importa porque **se habilitan por separado**.

**Lado DC** (requiere nivel funcional de dominio Windows Server 2012 R2). Los miembros ya no pueden:

- Autenticarse por **NTLM**.
- Usar **DES o RC4** en la pre-autenticación Kerberos.
- <mark style="background: #8000E1A6;">«Be delegated by using **unconstrained or constrained** delegation»</mark> — la documentación nombra las dos explícitamente.
- Renovar el TGT más allá de su vida inicial de **4 horas**.

**Lado cliente** (requiere que el host sea Windows 8.1 / Server 2012 R2 o superior). En esos equipos, para un miembro del grupo: CredSSP deja de cachear la credencial en claro, Windows Digest tampoco, el **NTOWF no se cachea**, y el inicio de sesión **offline** no funciona porque «the cached logon verifier is not created».

> [!danger]+ Tres bordes que el atacante sí puede usar
> **1. No cubre equipos ni cuentas de servicio.** La documentación es tajante: «accounts for services and computers **cannot** be members of Protected Users». <mark style="background: #FF5582A6;">Y las cuentas de equipo son justo el objetivo de RBCD y de la delegación sin restricciones</mark> ([[37 - Delegación basada en recursos (RBCD)]]). Para esas, el control equivalente es la casilla *Account is sensitive and cannot be delegated* (`NOT_DELEGATED`, `0x100000`), que es otra cosa y hay que poner una por una.
>
> **2. No protege en hosts antiguos.** «Members of this group have no additional protection if they are logged on to a device that runs a version of Windows earlier than Windows 8.1». Un admin protegido que entra en un servidor 2008 R2 olvidado deja credenciales cacheables igual que cualquiera: el grupo no ayuda donde el cliente no sabe aplicarlo.
>
> **3. El built-in Administrator está exento de las políticas.** «The builtin domain Administrator (`S-1-5-<domain>-500`) is **always exempt** from Authentication Policies, even when they are assigned to an Authentication Policy Silo». Esa cuenta es, por diseño, la que menos se puede acotar.

Corrección de un dato que circula mucho: el TGT de un miembro **no es "no renovable"**. Están fijados a 240 minutos *tanto* la vida máxima *como* la renovación máxima («the following settings are hard-coded: Maximum lifetime for user ticket: 240 minutes; Maximum lifetime for user ticket renewal: 240 minutes»). <mark style="background: #FFB8EBA6;">La etiqueta "non-renewable" pertenece a los silos</mark>, no al grupo. La consecuencia operativa es la misma de todas formas: un ticket robado de un miembro de `Protected Users` caduca en horas, así que [[61 - Silver ticket|Pass-the-Ticket]] contra ellos tiene ventana corta.

Y una advertencia que conviene trasladar al cliente tal cual: «the authentication restrictions have no workaround», y aplican también a `Enterprise Admins` y `Domain Admins`. Meter cuentas ahí sin probar rompe servicios; se hace por fases.

# Authentication Policies y Silos: el control que casi nadie enforcea

Es el escalón por encima del grupo, y el que un pentester encuentra mal configurado con más frecuencia.

- Una **Authentication Policy** (`objectClass msDS-AuthNPolicies`) fija la vida del TGT (`UserTGTLifetimeMins`) y, más interesante, **desde qué equipos** puede autenticarse una cuenta: «access control conditions to restrict user sign-on, which must be met by devices from which the AS exchange is coming», vía `UserAllowedToAuthenticateFrom` con una cadena SDDL.
- Un **Silo** (`objectClass msDS-AuthNPolicySilos`) agrupa usuarios, equipos y cuentas de servicio para definir una relación entre ellos. <mark style="background: #FFB86CA6;">«Accounts can only belong to **one** silo»</mark>.

Eso último es el control que de verdad duele: un DA al que la política solo permite autenticarse desde su PAW no es útil aunque le robes el hash, porque el KDC rechaza el AS-REQ desde tu máquina. Es la contramedida real al pass-the-hash, muy por encima de rotar contraseñas.

> [!important]+ El silo en modo auditoría es un silo que no hace nada
> Aquí está la asimetría que hay que comprobar siempre: <mark style="background: #FF5582A6;">las políticas «are **enforced** by default», pero «by default, an authentication policy silo only **audits** silo policies, which is equivalent to specifying the `WhatIf` parameter»</mark>. Un silo creado y nunca puesto en enforce registra lo que habría bloqueado — y no bloquea nada.
>
> Se comprueba con el propio filtro de la documentación:
> ```powershell
> Get-ADAuthenticationPolicySilo -Filter 'Enforce -eq $False'
> Get-ADAuthenticationPolicy -Filter *
> ```
> Un silo con `Enforce = False` es, a la vez, **una vía abierta** para ti y **un hallazgo de informe** sólido: el cliente cree tener el control puesto. Dos requisitos más que conviene verificar: la restricción por dispositivo necesita **Dynamic Access Control** («DAC is only needed for checking `AllowedToAuthenticateFrom` and `AllowedToAuthenticateTo`» — la vida del TGT **no** lo necesita), y la condición del silo para devolver el TGT exige **Kerberos armoring**, por lo que «cannot apply to systems».

# El modelo por niveles (tiering)

El control estructural más potente sigue siendo <mark style="background: #8000E1A6;">separar las credenciales por niveles</mark>: los admins de dominio (tier 0) nunca inician sesión en estaciones (tier 2), así comprometer un endpoint no expone credenciales de DA. Rompe la premisa de casi todo el movimiento lateral — y las Authentication Policies son el mecanismo técnico que lo hace cumplir en vez de confiar en la disciplina del equipo.

> [!warning]+ «RCG sí, Restricted Admin no» no se puede configurar en el host
> Es la recomendación que se repite y <mark style="background: #FF5582A6;">no es implementable tal cual</mark>: Microsoft documenta **la misma clave** —`DisableRestrictedAdmin = 0` en `HKLM\SYSTEM\CurrentControlSet\Control\Lsa`— como requisito del host para **los dos** modos. Habilitar RCG en un servidor lo deja, por la misma acción, aceptando conexiones en Restricted Admin, y por tanto **Pass-the-Hash sobre RDP**.
>
> La separación existe solo del **lado del cliente** (`Restrict delegation of credentials to remote servers` → `Require Remote Credential Guard`), que ata a los equipos gestionados de la organización y no al cliente del atacante. <mark style="background: #8000E1A6;">Traducido al informe</mark>: RCG reduce la exposición de credenciales de tus administradores, pero no es un control contra PtH por RDP; para eso hacen falta Protected Users, Authentication Policies o cerrar RDP de entrada. Detalle y fuente en [[46 - Movimiento lateral]].

> [!info]+ Material de informe
> Esta nota es la chuleta de remediación: por cada hallazgo del engagement, aquí está el control que lo cierra. Mapea cada uno a MITRE ATT&CK para dar contexto al cliente. Y recuerda que «el control existe pero en auditoría» es un hallazgo, no una mitigación.
>
> Fuentes: [Protected Users Security Group / How to configure protected accounts](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/how-to-configure-protected-accounts) (Microsoft Learn, consultado 2026-12-26) para todo lo citado sobre el grupo `525`, las políticas y los silos. Telemetría asociada en [[65 - Auditoría avanzada en AD]] y [[66 - Detección y evasión en AD]].
