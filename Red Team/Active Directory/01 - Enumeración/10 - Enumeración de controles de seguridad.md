---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
Descripción: "Antes de lanzar payloads o herramientas ruidosas conviene saber contra qué defensas juegas en el host donde tienes ejecución"
Fecha de actualización: 2026-12-26
Nota previa: "[[09 - Enumeración inicial del dominio]]"
Nota siguiente: "[[11 - Enumeración con credenciales]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---

Antes de lanzar payloads o herramientas ruidosas conviene saber **contra qué defensas** juegas en el host donde tienes ejecución. <mark style="background: #ADCCFFA6;">Enumerar los controles de seguridad no los desactiva; te dice qué técnicas son viables y cuáles te van a quemar</mark>. Es reconocimiento defensivo del propio terreno.

# Antivirus y EDR

`Windows Defender` se consulta con PowerShell:

```powershell
Get-MpComputerStatus | Select RealTimeProtectionEnabled, AntivirusEnabled, IsTamperProtected
```

Pero en 2026 <mark style="background: #FFB8EBA6;">lo relevante rara vez es solo el AV nativo</mark>: la mayoría de organizaciones corre un `EDR` (CrowdStrike Falcon, SentinelOne, Microsoft Defender for Endpoint). No se apagan con un comando; se identifican por sus servicios/drivers para elegir un vector que no los despierte:

```powershell
Get-Service | ? { $_.DisplayName -match "defender|crowdstrike|sentinel|cylance|carbon|cortex" }
```

# AppLocker y WDAC

`AppLocker` restringe qué binarios y scripts pueden ejecutarse (por ruta, editor o hash):

```powershell
Get-AppLockerPolicy -Effective | select -ExpandProperty RuleCollections
```

<mark style="background: #FFB86CA6;">Su punto débil clásico son los `LOLBAS`</mark> —binarios firmados por Microsoft en rutas permitidas (`rundll32`, `msbuild`, `installutil`…)— y las carpetas *writable* dentro de rutas en lista blanca. `WDAC` (Windows Defender Application Control) es el sucesor moderno, bastante más difícil de evadir.

# PowerShell Constrained Language Mode

```powershell
$ExecutionContext.SessionState.LanguageMode
```

Si devuelve `ConstrainedLanguage`, <mark style="background: #FF5582A6;">PowerShell está capado</mark>: `Add-Type` no compila código arbitrario, `New-Object` solo acepta tipos de una lista cerrada y de COM solo quedan tres clases. Suele ir de la mano de AppLocker. <mark style="background: #8000E1A6;">Lo que **no** capa es la enumeración</mark>: la lista de tipos permitidos de Microsoft incluye `[adsi]`, `[adsisearcher]` y la familia `[wmi*]`, así que consultar LDAP y WMI sigue siendo posible bajo CLM — ver [[12 - Living Off the Land]]. Vías de evasión: *downgrade* a PowerShell v2 (`powershell -v 2`) —que además evita el *Script Block Logging* moderno— o *bypasses* de CLM conocidos. Ojo: la v2 requiere `.NET Framework 3.5` (no instalado por defecto) y la *feature* opcional `PowerShell 2.0 Engine`; en un dominio con mínima higiene de parcheo esta vía ya casi no está disponible en 2026.

# ¿Se puede volcar LSASS? PPL, Credential Guard y WDigest

Antes de intentar volcar [[09 - Ataque a LSASS|LSASS]] conviene saber si el host lo protege: decide si la vía es viable o si vas a estrellarte contra el EDR para nada.

- **LSA Protection (`RunAsPPL`)** marca LSASS como *Protected Process Light*, así que un `sekurlsa::` corriente falla. Activo por defecto en instalaciones nuevas de Windows 11 (desde 22H2):

```powershell
reg query HKLM\SYSTEM\CurrentControlSet\Control\Lsa /v RunAsPPL
```

<mark style="background: #FF5582A6;">Si vale `1`, hay que eludir PPL</mark> (driver vulnerable tipo `mimidrv`, `PPLKiller`, `PPLBlade`) — y eso es ruidoso.

- **Credential Guard** aísla los secretos en un proceso virtualizado (`LSAIso`), fuera del alcance de cualquier volcado de LSASS. Activo por defecto en Windows 11 Enterprise 22H2+ con hardware apto:

```powershell
(Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard).SecurityServicesRunning
```

<mark style="background: #FFB86CA6;">Un `1` en la lista = Credential Guard corriendo</mark>: olvídate de sacar hashes NTLM de la memoria de ese host; pivota a tickets Kerberos (que CredGuard no cubre entero) o a DPAPI. Esto es justo lo que hace que, contra un host moderno, el movimiento lateral se apoye en **tickets** y no en PtH.

- **WDigest**: si `UseLogonCredential=1`, LSASS guarda contraseñas en **claro** — regalo, pero desactivado por defecto desde 2014 (KB2871997). Comprobar antes de descartar:

```powershell
reg query HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest /v UseLogonCredential
```

La extracción concreta y sus bypasses están en [[09 - Ataque a LSASS]]; la OPSEC de tocar LSASS con un EDR delante, en [[72 - OPSEC de credential access]].

# LAPS

`LAPS` (Local Administrator Password Solution) aleatoriza la contraseña del administrador local de cada equipo y la guarda en AD. Importa por dos motivos:

- Si está desplegado, <mark style="background: #FFB8EBA6;">reutilizar el hash del admin local (Pass-the-Hash) entre equipos deja de funcionar</mark> — cada máquina tiene una distinta.
- **Quién puede leerla** es en sí una vía de escalada: los *principals* con permiso de lectura sobre `ms-Mcs-AdmPwd` (LAPS legacy) o `msLAPS-EncryptedPassword` (Windows LAPS v2, 2023) extraen credenciales de admin local.

```powershell
Find-LAPSDelegatedGroups   # LAPSToolkit
```

Los filtros LDAP exactos para localizar quién tiene LAPS y leer el atributo (que es **confidencial** — un usuario normal no lo ve sin `CONTROL_ACCESS`) están en [[15 - Filtros de alto valor para el atacante]].

> [!info]+ Enumerar para elegir, no para relajarse
> Conocer las defensas guía la selección de técnica (qué cargar, desde dónde, con qué sigilo); muchas de estas comprobaciones se automatizan en [[12 - Living Off the Land]]. Pero la telemetría moderna va más allá del host: `Microsoft Defender for Identity` observa el tráfico del propio DC. La contrapartida de detección de cada ataque se trata en [[66 - Detección y evasión en AD]].
