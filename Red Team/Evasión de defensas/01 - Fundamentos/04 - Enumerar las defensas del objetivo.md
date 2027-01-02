---
tags:
  - Evasion
  - Windows
  - EDR
  - Pentesting/Enumeracion
Descripción: "El paso 0 que casi nadie hace: inventariar qué producto, qué políticas y qué telemetría hay en el host antes de elegir una sola técnica de evasión"
Fecha de actualización: 2026-12-26
Nota previa: "[[03 - Tipos de bypass y la cadena de evasión]]"
Nota siguiente: "[[04 - Function-hooking DLLs]]"
Area: "[[Fundamentos de evasión.base|Fundamentos de evasión]]"
---

Las tres notas anteriores dejan una conclusión incómoda: <mark style="background: #ADCCFFA6;">no se puede elegir una técnica de evasión sin saber **qué sensor** hay delante</mark>, porque cada clase de bypass ataca a un componente concreto y ningún producto usa el mismo conjunto. Aun así, el 90 % del tooling público se lanza a ciegas. Esta nota es el paso 0 del tradecraft de endpoint: convertir «hay un EDR» en un inventario accionable de **producto, políticas y telemetría**, y hacerlo con las consultas más baratas posibles.

El orden importa. Enumerar primero cambia todo lo que viene después: contra un host con solo Defender y sin ASR, el [[05 - Unhooking y remapping de ntdll|unhooking]] sigue siendo viable; contra el mismo host con [[30 - Reglas ASR y hardening de Defender|ASR en bloqueo]], [[31 - Credential Guard, VBS y HVCI|HVCI]] y reenvío a un SIEM, la mitad del área no sirve y hay que operar desde fuera.

# Los tres niveles del inventario

| Nivel | Privilegio | Qué responde | Coste de telemetría |
| --- | --- | --- | --- |
| **1 · Producto** | Usuario raso | Qué agente hay, qué versión, qué drivers | Casi nulo |
| **2 · Políticas** | Usuario raso / admin | Qué está en bloqueo y qué solo audita | Bajo, con excepciones |
| **3 · Sensores vivos** | Admin / kernel | Qué callbacks, minifilters y sesiones ETW hay realmente activos | Medio-alto |

Casi siempre se para en el nivel 2. El 3 solo compensa cuando vas a hacer algo caro (cargar un driver, tocar el kernel) y necesitas saber **exactamente** quién te mira.

# Nivel 1 — Qué producto hay

El indicador más barato son los **servicios y los binarios en disco**, porque un EDR no puede esconder su propio agente: tiene que arrancar en boot y vivir en `Program Files`.

```powershell
# Servicios y procesos: nombres de vendor (no requiere admin)
Get-Service | Where-Object { $_.Status -eq 'Running' } |
    Select-Object Name, DisplayName
Get-Process | Select-Object Name, Path, Company, Description |
    Where-Object { $_.Company -notlike '*Microsoft*' }

# Drivers registrados: lo que delata al EDR aunque el servicio se llame algo genérico
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' |
    Where-Object { (Get-ItemProperty $_.PSPath -EA 0).Type -in 1,2 } |
    Select-Object PSChildName
```

> [!important]+ El mapa de nombres que ahorra tiempo
> Reconocer el producto por su huella en disco es lo que separa cinco minutos de media hora:
>
> | Producto | Servicio / proceso | Driver(s) |
> | --- | --- | --- |
> | Microsoft Defender for Endpoint | `WinDefend`, `Sense`, `MsMpEng.exe`, `MsSense.exe` | `WdFilter`, `WdNisDrv`, `WdBoot` (ELAM) |
> | CrowdStrike Falcon | `CSFalconService`, `CSFalconContainer.exe` | `CSAgent`, `CSDeviceControl` |
> | SentinelOne | `SentinelAgent`, `SentinelStaticEngine` | `SentinelMonitor`, `SentinelELAM` |
> | Palo Alto Cortex XDR | `cyserver`, `cytool.exe` | `cyverak`, `cyvrmtgn`, `tedrdrv` |
> | Elastic Defend | `elastic-agent`, `elastic-endpoint.exe` | `elastic-endpoint-driver` |
> | Sophos Intercept X | `SophosFileScanner`, `Sophos MCS Agent` | `SophosED`, `hmpalert` |
> | Carbon Black / VMware | `CbDefense`, `RepMgr.exe` | `ParityDriver`, `cbk7`, `cbstream` |
> | Trellix / McAfee ENS | `mfemms`, `mfeesp` | `mfeaack`, `epdrv`, `mfencbdc` |
>
> La lista de referencia más completa y mantenida es la de **`EDRSandblast`** y la de **`SharpEDRChecker`**; úsalas como diccionario, no como herramienta a ejecutar en el objetivo.

Hazlo con las APIs que ya usarías de todas formas (`Get-Service` es una consulta al SCM, ruido de fondo) y no con un binario subido al host. <mark style="background: #FF5582A6;">Dropear `SharpEDRChecker.exe` para averiguar si hay un EDR es la definición de tirarse piedras al propio tejado</mark>: ese binario está firmado por nadie, tiene firmas públicas y su único trabajo es tocar exactamente lo que el agente vigila. Si necesitas automatizarlo, hazlo como BOF dentro del agente o reimplementa las tres consultas que importan.

# Nivel 2 — Qué políticas están en bloqueo

Aquí está el valor real, porque <mark style="background: #8000E1A6;">la diferencia entre *auditoría* y *bloqueo* decide si tu acción falla o solo queda registrada</mark> — y casi todas estas claves son legibles sin privilegios.

```powershell
# Reglas ASR: GUID + acción (0 desactivada, 1 bloquear, 2 auditar, 6 advertir)
Get-MpPreference | Select-Object -ExpandProperty AttackSurfaceReductionRules_Ids
Get-MpPreference | Select-Object -ExpandProperty AttackSurfaceReductionRules_Actions
Get-ChildItem 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Windows Defender Exploit Guard\ASR\Rules'

# Proveedores AMSI registrados: delata si el EDR engancha scripts, y cuál
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\AMSI\Providers' |
    ForEach-Object { (Get-ItemProperty "HKLM:\SOFTWARE\Classes\CLSID\$($_.PSChildName)\InprocServer32").'(default)' }

# Protección de LSASS (PPL) y Credential Guard
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name RunAsPPL -EA 0
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -EA 0

# Control de aplicaciones: políticas WDAC activas y reglas AppLocker
Get-ChildItem 'C:\Windows\System32\CodeIntegrity\CiPolicies\Active\*.cip' -EA 0
Get-ChildItem 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\SrpV2' -Recurse -EA 0
```

La consulta de proveedores AMSI es la más rentable de todas y casi nadie la hace: <mark style="background: #FFB86CA6;">te dice, antes de lanzar un solo script, si hay un antimalware de terceros enganchado en el pipeline de scripting y cuál es su DLL</mark>. Un `HKLM\SOFTWARE\Microsoft\AMSI\Providers` con una sola entrada (el CLSID de Defender, `{2781761E-28E0-4109-99FE-B9D127C57AFE}`) es un entorno mucho más permisivo que uno con tres proveedores registrados.

> [!warning]+ `Get-MpPreference` y la trampa del tampering
> `Get-MpPreference` y `Get-MpComputerStatus` suelen requerir contexto elevado y, lo que es peor, **están vigilados**: leer la configuración de Defender es un precursor reconocido de manipularla, y Elastic y Defender tienen reglas sobre el patrón. Si solo necesitas las reglas ASR, prefiere leer directamente la clave de políticas: es una consulta de registro ordinaria entre las ~20.000 por minuto que genera un host en reposo ([[11 - Image-load y registro - KAPC injection|nota 11]]), mientras que la invocación del módulo `Defender` de PowerShell es un evento con nombre propio.

# Nivel 3 — Qué sensores están vivos

Lo anterior dice qué *debería* haber; esto dice qué hay. Requiere administrador y, para la parte de callbacks, depuración de kernel o un driver propio:

```powershell
# Minifilters cargados y su altitud: quién está en el stack de ficheros (requiere elevación)
fltmc filters
fltmc instances -v C:

# Sesiones ETW activas y sus proveedores: a quién reenvía telemetría este host
logman query -ets
logman query "EventLog-Application" -ets
```

<mark style="background: #ADCCFFA6;">La altitud del minifilter es el dato más informativo de los tres</mark>: te sitúa al EDR en el orden del stack de filesystem y te dice su grupo de carga. `WdFilter` vive en **328010** (grupo *FSFilter Anti-Virus*, rango 320000–329999); los monitores de actividad tipo Sysmon viven más arriba (*FSFilter Activity Monitor*, 360000–389999). El detalle completo, y por qué esa altitud es a la vez un indicador y un vector de ataque, va en [[12 - Minifilter drivers de filesystem]].

Para los callbacks de kernel (`PspCreateProcessNotifyRoutine`, `PspLoadImageNotifyRoutine`, la `CallbackList` de `PsProcessType`) la enumeración desde el host necesita primitiva de lectura de kernel, y se trata en [[24 - Reconocimiento de defensas y perfilado del EDR]]. En un lab con WinDbg se hace en una línea: las recetas están en las notas [[07 - Notificaciones de creación de proceso e hilo|07]], [[10 - Object callbacks y robo de handles|10]] y [[11 - Image-load y registro - KAPC injection|11]].

# De inventario a decisión

Esta traducción, integrada en la secuencia completa de la operación, está en [[37 - Playbook de la evasión de endpoint]].

El inventario solo vale si se traduce en una elección. La tabla que uso:

| Lo que encuentras | Lo que implica | Clase de bypass viable |
| --- | --- | --- |
| Solo Defender, ASR sin configurar, sin Sysmon | Entorno de gama baja | Casi cualquier cosa; el hooking apenas existe |
| ASR en **bloqueo** (LSASS, hijos de Office, USB) | Prevención activa antes del callback | Hay que **no hacer** la acción, no disfrazarla |
| `RunAsPPL=1` o Credential Guard | LSASS fuera de alcance | Credenciales **sin tocar LSASS** ([[33 - DCSync\|DCSync]], DPAPI, SAM) |
| HVCI activo | BYOVD casi muerto | Nada de kernel; todo en userland |
| WDAC con política en *enforce* | No ejecuta binario nuevo | *Living off the land*, proxy de binarios firmados |
| Sysmon + reenvío a SIEM | La telemetría sobrevive al host | Importa el **volumen**, no solo el sigilo puntual |
| Agente de terceros con driver propio + ETW-TI | Gama alta | Solo quedan bypasses perceptuales y de clasificación |

# Lo que cambia en 2026: WESP

Hay un giro estructural que altera este inventario y que conviene tener ya en el radar. En Ignite, el **17 de noviembre de 2026**, Microsoft declaró disponible con carácter general el <mark style="background: #ADCCFFA6;">**Windows Endpoint Security Platform** (WESP): un conjunto de APIs de **modo usuario** para que los productos de seguridad observen el sistema y apliquen bloqueos **sin cargar un driver propio**</mark>. Llegó con la actualización preview no-de-seguridad del 28 de octubre de 2026 para Windows 11 25H2 y 26H2, y es la respuesta directa al apagón de CrowdStrike de julio de 2024.

> [!info]+ Qué significa realmente para ti, y qué no
> - **No hay plazo de migración** y la adopción la decide cada vendor: Bitdefender y Sophos apuntaban a Q4 2026, ESET a febrero de 2027, y el propio Defender a preview en Q1 2027. <mark style="background: #FFB8EBA6;">Durante 2027 convivirán los dos modelos, y lo que te encuentres dependerá del cliente</mark>.
> - **No desaparece el kernel.** El análisis de Elastic Security Labs sobre las primeras builds de Insider encontró que **sigue habiendo un driver debajo** de la plataforma: WESP mueve la lógica del vendor a userland, no elimina el sensor.
> - **La consecuencia ofensiva es ambivalente.** Un agente que vive en userland es, en principio, más alcanzable desde tu proceso… y a la vez se apoya en telemetría del SO que tú no controlas, igual que [[16 - EtwTi y Protected Processes|ETW-TI]]. No esperes un retorno de las evasiones de userland clásicas.
>
> Fuente: [Microsoft — *What's next: Windows endpoint security platform and driver quality*](https://techcommunity.microsoft.com/blog/windows-itpro-blog/whats-next-windows-endpoint-security-platform-and-driver-quality/4572663) · [Elastic Security Labs — *Windows Endpoint Security Platform*](https://www.elastic.co/security-labs/blog/windows-endpoint-security-platform-wesp).

# El informe también se escribe aquí

Este inventario no es solo para ti: es **entregable**. El cliente que paga un red team quiere saber qué controles tenía activos, cuáles estaban en auditoría creyendo que bloqueaban, y qué reglas ASR llevaban años en *Not Configured*. Un hallazgo del tipo *«la regla de robo de credenciales desde LSASS estaba en modo auditoría en 340 de 1.200 endpoints»* vale más que la mitad de la operación, y sale de ejecutar las consultas de arriba. Mecánica de redacción en [[06 - Cómo redactar un hallazgo]].

Fuentes: [Microsoft — *Attack surface reduction rules reference*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference) · [Microsoft — *Load order groups and altitudes for minifilter drivers*](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/load-order-groups-and-altitudes-for-minifilter-drivers) · [Microsoft — *Configuring additional LSA protection*](https://learn.microsoft.com/en-us/windows-server/security/credentials-protection-and-management/configuring-additional-lsa-protection) · [Microsoft — *What's next: Windows endpoint security platform*](https://techcommunity.microsoft.com/blog/windows-itpro-blog/whats-next-windows-endpoint-security-platform-and-driver-quality/4572663) · [wavestone-cdt/EDRSandblast](https://github.com/wavestone-cdt/EDRSandblast) · [PwnDexter/SharpEDRChecker](https://github.com/PwnDexter/SharpEDRChecker) · [GhostPack/Seatbelt](https://github.com/GhostPack/Seatbelt) · Matt Hand, *Evading EDR* cap. 1.
