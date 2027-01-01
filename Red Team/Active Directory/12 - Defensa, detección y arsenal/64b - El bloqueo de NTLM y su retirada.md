---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Explotacion
  - Tipo/Defensa
Descripción: "Las políticas Restrict NTLM, la telemetría 8001-8006/4001-4006 y el plan de retirada de Microsoft: qué ataques te mata, cuáles sobreviven y cómo comprobarlo antes de gastarlos"
Fecha de actualización: 2026-12-31
Nota previa: "[[64 - Hardening de Active Directory]]"
Nota siguiente: "[[65 - Auditoría avanzada en AD]]"
Area: "[[AD Defensa y arsenal.base|Defensa y arsenal]]"
---

El control que más cambia un engagement en 2026 no es un parche: es que el cliente haya empezado a **apagar NTLM**. <mark style="background: #ADCCFFA6;">Bloquear NTLM no arregla ninguna vulnerabilidad — elimina el protocolo entero, y con él toda la familia de ataques que depende de que exista un reto/respuesta reenviable</mark>. Relay, pass-the-hash sobre SMB, envenenamiento LLMNR: todos mueren a la vez. Por eso merece nota propia y no una fila en la tabla de [[64 - Hardening de Active Directory]].

La parte que hay que entender bien es que **el bloqueo es gradual y lleno de bordes**. Casi nunca te encontrarás un dominio con NTLM apagado del todo; te encontrarás uno a medias, y saber *qué mitad* decide si pierdes la tarde.

# Qué está haciendo Microsoft de verdad

Microsoft publicó el plan en tres fases ([Windows IT Pro Blog, «Advancing Windows security: Disabling NTLM by default»](https://techcommunity.microsoft.com/blog/windows-itpro-blog/advancing-windows-security-disabling-ntlm-by-default/4489526), 29-ene-2026, act. 22-oct-2026):

| Fase | Qué trae | Estado hoy |
| --- | --- | --- |
| 1 · «Building visibility and control» | Auditoría NTLM enriquecida | «Available now» en Server 2025 y Win11 24H2+ |
| 2 · «Addressing the top NTLM pain points» | `IAKerb` + `LocalKDC` (**pre-release**), y componentes de Windows que negocian Kerberos primero | «available in the **second half of 2026**» para Server 2025 y Win11 24H2+ |
| 3 · «NTLM disabled by default» | «Network NTLM will be disabled by default» + «explicit re-enablement through new policy controls» | «the next major Windows Server release» — **sin versión ni fecha anunciada** |

Las dos piezas de la fase 2 atacan los dos casos donde Kerberos nunca fue opción, y Microsoft los nombra como tales: <mark style="background: #ADCCFFA6;">«No line of sight to the domain controller»</mark> —el host no alcanza un DC— y <mark style="background: #ADCCFFA6;">«Local accounts authentication»</mark>. `IAKerb` resuelve el primero haciendo que el servidor destino actúe de proxy hacia el DC; `LocalKDC` resuelve el segundo con un KDC embebido que emite tickets para cuentas locales. Microsoft lo resume en que «allow Kerberos authentication to succeed in scenarios where domain controller (DC) connectivity previously forced NTLM fallback», y añade una tercera pieza menos comentada: «Core Windows components will be upgraded to negotiate Kerberos first».

> [!warning]+ La fecha es la parte blanda
> Microsoft lo advierte en la propia entrada: «Timelines and feature availability outlined in this post are subject to change as engineering schedules evolve». <mark style="background: #FFB8EBA6;">La fase 3 no tiene versión ni fecha</mark>, solo «the next major Windows Server release». Para planificar un engagement, lo único firme hoy es la fase 1: la auditoría enriquecida ya está disponible y ya te puede ver.

> [!important]+ Deprecado no es retirado, y «apagado» no es «borrado»
> NTLM sigue en el sistema operativo: «NTLM will remain present in the OS and can be explicitly re-enabled via policy if you still need it». La fase 3 solo cambia el **default**, y solo de **network NTLM**. Para un operador esto significa que durante años habrá dominios donde NTLM esté encendido a mano por una aplicación heredada: <mark style="background: #FF5582A6;">la pregunta en un engagement nunca es «¿soporta NTLM?» sino «¿dónde sigue permitido?»</mark>.

## NTLMv1: el matiz que casi todo el mundo cuenta mal

Se repite que NTLMv1 «se eliminó» en Server 2025. La realidad, de la propia serie de hardening de Microsoft: <mark style="background: #FFB8EBA6;">«While Server 2025 no longer supports **requesting** NTLMv1, 2025 domain controllers will still **accept** NTLMv1 when performing credential validation»</mark> — equivalente a `LmCompatibilityLevel = 4` ([AD Hardening Series Part 8](https://techcommunity.microsoft.com/blog/coreinfrastructureandsecurityblog/active-directory-hardening-series---part-8-%E2%80%93-disabling-ntlm/4485782), JerryDevore, 14-ene-2026). Un Server 2025 no pedirá NTLMv1, pero **validará** el que le llegue. Y el material derivado de NTLMv1 sigue vivo en `MS-CHAPv2`, que es lo que sostiene 802.1X, RADIUS y buena parte de las VPN: por eso el downgrade a NTLMv1 ([[21 - Envenenamiento LLMNR y NBT-NS]], con `--lm` en Responder) no está muerto donde el DC no lo rechace explícitamente.

# Las políticas que te vas a encontrar

Son cuatro, en `Computer Configuration\Windows Settings\Security Settings\Local Policies\Security Options`, y **todas vienen sin definir** (equivale a «Allow all»). No requieren reinicio.

| Política | Dónde actúa | Opciones |
| --- | --- | --- |
| Restrict NTLM: **Outgoing** NTLM traffic to remote servers | Cliente | Allow all · Audit all · Deny all |
| Restrict NTLM: **Incoming** NTLM traffic | Servidor | Allow all · Deny all domain accounts · Deny all accounts |
| Restrict NTLM: NTLM authentication **in this domain** | **Solo DCs** | Disable · Deny for domain accounts to domain servers · Deny for domain accounts · Deny for domain servers · Deny all |
| Restrict NTLM: **Audit** incoming NTLM traffic | Servidor | Disable · domain accounts · all accounts |

Dos detalles que cambian el ataque. Primero, <mark style="background: #FFB8EBA6;">«Deny all domain accounts» en la política de entrada **deja pasar las cuentas locales**</mark> («the server will allow local account sign in»): si has sacado el hash del admin local vía [[15 - Pass the Hash (PtH)|PtH]] o LAPS mal puesto, ese camino sigue abierto aunque las cuentas de dominio estén bloqueadas. Segundo, existen **listas de excepciones** (`Add remote server exceptions for NTLM authentication` en el cliente, `Add server exceptions in this domain` en el DC) que admiten FQDN, NetBIOS y **un comodín `*`**. Un dominio con NTLM «bloqueado» y una excepción `*.legacy.corp` no está bloqueado.

> [!danger]+ El bloqueo también rompe cosas, y los síntomas se parecen a un fallo tuyo
> Antes de concluir que tu ataque falló por otra razón, aprende la firma del bloqueo. El código es **`0xC0000418`** = `STATUS_INVALID_DOMAIN_STATE`: aparece en `netlogon.log`, en el `SubStatus` de un `4625` y, sobre RADIUS/802.1X, como *response error*. Por SMB verás «Network path not found»; por RPC, `RPC_S_SERVER_UNAVAILABLE` («The RPC server is unavailable»). <mark style="background: #FF5582A6;">Si ves `0xC0000418`, deja de depurar tu herramienta: NTLM está denegado</mark>.

> [!info]+ Y el parque viejo se queda ciego
> Microsoft es explícita sobre la auditoría enriquecida: «There currently are no plans to backport this auditing to early operating systems». <mark style="background: #8000E1A6;">Traducido: en un dominio con DCs de 2016 o 2019 el defensor sigue viendo solo los `800x`</mark>, sin versión de NTLM, sin SPN y sin la razón del *fallback*. La diferencia entre un entorno que te caza el acceso por IP y uno que no es, muchas veces, solo la versión del DC.

# Qué te mata y qué sobrevive

Esta es la tabla que de verdad usas delante de un dominio:

| Técnica | ¿Sobrevive a NTLM bloqueado? |
| --- | --- |
| [[23 - NTLM Relay]] (SMB, LDAP, ADCS/ESC8) | ❌ muere entero |
| [[21 - Envenenamiento LLMNR y NBT-NS]] para capturar hashes | ❌ sin valor: ni crackeable útil ni reenviable |
| [[15 - Pass the Hash (PtH)|Pass the Hash]] con cuenta de **dominio** | ❌ por las rutas bloqueadas |
| Pass the Hash con cuenta **local** | ✅ si la política es «Deny all domain accounts» |
| [[28 - Kerberoasting]], [[29 - AS-REP Roasting]] | ✅ son Kerberos puro |
| [[16 - Pass the Ticket (PtT)|Pass the Ticket]], [[60 - Golden ticket]], [[61 - Silver ticket]] | ✅ |
| [[37 - Delegación basada en recursos (RBCD)]] y S4U | ✅ (el *escribir* el atributo es lo que te costará) |
| [[17 - Pass the Certificate]] / PKINIT | ✅ y **gana peso**: es la vía a un TGT sin tocar NTLM |
| [[16 - Pass the Ticket (PtT)|Overpass the Hash]] | ✅ usa el hash contra el KDC, no contra NTLM de red |

<mark style="background: #8000E1A6;">La consecuencia operativa: en un dominio con NTLM apagado, todo el peso se traslada a Kerberos y a ADCS</mark>. El `NT hash` no pierde valor — lo pierde como credencial *de red NTLM*; sigue sirviendo para pedir un TGT ([[16 - Pass the Ticket (PtT)|Overpass the Hash]]).

## Los bordes que dejan NTLM vivo

De la propia documentación de Microsoft, y son los que buscas primero:

- <mark style="background: #FFB86CA6;">**Los trusts externos usan NTLM por defecto**</mark>. Un bosque endurecido con un trust externo a un dominio heredado te ofrece una vía de vuelta ([[58 - Abuso de trust cross-forest]]).
- <mark style="background: #FFB86CA6;">**El acceso por dirección IP no intenta Kerberos**</mark> (no hay SPN que resolver, salvo que esté puesto `TryIPSPN`). Si NTLM está permitido, conectar por IP en vez de por FQDN **fuerza** NTLM; si está denegado, conectar por IP es lo que te deja fuera. Es el fallo más común al depurar un acceso que «debería funcionar».
- **Cuentas locales y loopback** siguen autenticando por NTLM salvo que se use «Deny all accounts».
- **Llamadores en modo kernel** (SMB, `HTTP.sys`) aparecen como `System` (PID 4) en la telemetría; `HTTP.sys` cubre WinRM, **ADWS**, SSRS y RD Gateway — todos superficie tuya.

# La telemetría: qué enciendes exactamente

Todo va a `Applications and Services Logs\Microsoft\Windows\NTLM\Operational`. El par es sistemático: <mark style="background: #ADCCFFA6;">los `800x` son auditoría (*esto se bloquearía*) y los `400x` son bloqueo real (*esto se ha bloqueado*)</mark>, y cada `800x` se convierte en su `400x` al pasar de audit a deny.

| ID | Dónde se registra | Qué es |
| --- | --- | --- |
| 8001 / 4001 | **Cliente** | NTLM saliente |
| 8002 / 4002 | Cualquier host | NTLM entrante que **no** necesita DC (cuenta local, loopback) |
| 8003 / 4003 | Servidor miembro | NTLM entrante con cuenta de dominio (necesita DC) |
| 8004 / 4004 | **DC** | Validación pedida por un miembro vía canal seguro |
| 8005 / 4005 | **DC** | Validación de un logon NTLM directo contra el DC (tipo 3) |
| 8006 / 4006 | **DC** | Validación procedente de un **dominio de confianza** |

El `8001` del cliente lleva el servidor destino, el **proceso llamante** y la identidad; el `8004` del DC lleva la cuenta, el equipo cliente y el servidor destino como *Secure channel name*.

> [!warning]+ La auditoría enriquecida cambia tu OPSEC, no solo la del defensor
> Solo en **Win11 24H2 y Server 2025** existen los eventos `4020`/`4022`/`4030`/`4032` (auditoría enriquecida) y `4021`/`4023`/`4031`/`4033` (bloqueo enriquecido). Lo que añaden sobre los `800x` no es más identidad, es más **forense del protocolo**: «process name, negotiated flags and the reason NTLM fallback occurred», más la **versión de NTLM** negociada y el **SPN** al que se accedía. <mark style="background: #FF5582A6;">El `4020` es, en palabras de Microsoft, «the best solution to audit NTLM fallback due to IP address use»</mark> — es decir, el evento que delata exactamente el truco de conectar por IP para forzar NTLM que tienes arriba. Y el `4032` del DC lo describen como «a game changer».

Registro útil para comprobar el estado desde un host comprometido ([fuente](https://techcommunity.microsoft.com/blog/coreinfrastructureandsecurityblog/active-directory-hardening-series---part-8-%E2%80%93-disabling-ntlm/4485782)):

```powershell
# cliente/servidor: auditoría y restricción de NTLM
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0' |
    Select-Object RestrictSendingNTLMTraffic, RestrictReceivingNTLMTraffic, AuditReceivingNTLMTraffic, ClientAllowedNTLMServers
# en un DC: la política de dominio
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters' |
    Select-Object RestrictNTLMInDomain, AuditNTLMInDomain, DCAllowedNTLMServers
```

Microsoft documenta explícitamente los tres de auditoría (`MSV1_0\auditreceivingntlmtraffic`, `MSV1_0\restrictsendingntlmtraffic`, `Netlogon\Parameters\auditntlmindomain`); los de bloqueo los expone por GPO y no por nombre de valor, así que si uno vuelve vacío trátalo como «no definido», no como «confirmado desactivado». El contador de perfmon `Security System-Wide Statistics \ NTLM Authentications` da el volumen de un vistazo.

> [!info]+ Cómo usar esto en el informe
> Un cliente que tiene las políticas en **audit** y nunca pasó a **deny** está en el mismo sitio que el silo sin `Enforce` de [[64 - Hardening de Active Directory]]: cree tener el control. Mídelo con el volumen de `8001`/`8004` y propón el orden que recomienda Microsoft — *baseline* con `4776`/`4624` y el contador de perfmon, luego auditoría, luego remediar dependencias, luego bloquear por anillos (empezando por `Protected Users` y Tier 0) y **el bloqueo de dominio el último**. La telemetría ofensiva asociada, en [[66 - Detección y evasión en AD]] y [[72 - OPSEC de credential access]].

> [!info]+ Fuentes, y qué viene de cada una
> Dos entradas distintas de Microsoft, con alcances distintos — conviene no mezclarlas:
>
> - **El plan de tres fases**, los nombres de las fases, «Network NTLM will be disabled by default», «the next major Windows Server release», la permanencia de NTLM en el SO y el plazo de «second half of 2026» para `IAKerb`/`LocalKDC` (en *pre-release*) salen de [Windows IT Pro Blog — «Advancing Windows security: Disabling NTLM by default»](https://techcommunity.microsoft.com/blog/windows-itpro-blog/advancing-windows-security-disabling-ntlm-by-default/4489526) (Mariam Gewida, 29-ene-2026, actualizada 22-oct-2026).
> - **La tabla de eventos `800x`/`400x`, el detalle de los enriquecidos `40xx`, el matiz de NTLMv1 en Server 2025, `0xC0000418` y las claves de registro** salen de [Active Directory Hardening Series · Part 8 — Disabling NTLM](https://techcommunity.microsoft.com/blog/coreinfrastructureandsecurityblog/active-directory-hardening-series---part-8-%E2%80%93-disabling-ntlm/4485782) (Jerry Devore, 14-ene-2026, actualizada 30-ene-2026).
>
> <mark style="background: #FFB8EBA6;">La página de política de Microsoft Learn sobre `Audit incoming NTLM traffic` **no documenta ningún ID de evento**</mark>: solo la ruta del log. Los números solo están en la serie de hardening, así que si alguien te los discute, esa es la fuente.
