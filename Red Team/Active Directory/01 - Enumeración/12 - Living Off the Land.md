---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Enumeracion
Descripción: "Enumerar el dominio sin soltar herramientas, con EDR agresivo, AppLocker o Constrained Language Mode: qué sobrevive a cada control y hasta dónde llega"
Fecha de actualización: 2026-12-26
Nota previa: "[[11 - Enumeración con credenciales]]"
Nota siguiente: "[[13 - LDAP en Active Directory]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---
A veces no puedes soltar herramientas: EDR agresivo, AppLocker/WDAC, `Constrained Language Mode` o un host sin salida. <mark style="background: #ADCCFFA6;">*Living off the land* es enumerar el dominio con lo que Windows ya trae</mark>. Pero "lo que trae Windows" no es una lista fija: depende de **qué control concreto** te están aplicando, y cada uno deja pasar cosas distintas. Esa es la parte que casi ningún material explica, y sin ella se prueban comandos a ciegas.

# Qué te limita realmente

| Control | Qué bloquea | Qué sigue funcionando |
| --- | --- | --- |
| **AppLocker / WDAC** | Ejecutar binarios y scripts no permitidos | Binarios firmados de `System32` y, según la regla, LOLBins |
| **Constrained Language Mode** | Usar tipos .NET arbitrarios desde PowerShell | Todos los cmdlets y **una lista cerrada de tipos** (ver abajo) |
| **AMSI** | Contenido de scripts que casa con firmas | Comandos nativos; PowerShell "limpio" sin cadenas marcadas |
| **Script Block Logging** | Nada — **registra**, no bloquea | Todo, pero queda escrito (evento `4104`) |

> [!important]+ El dato que lo cambia todo: CLM **no** bloquea ADSI ni WMI
> Es la suposición equivocada más común. La lista de tipos permitidos en `ConstrainedLanguage` que publica Microsoft incluye explícitamente <mark style="background: #FF5582A6;">`[adsi]`, `[adsisearcher]`, `[wmi]`, `[wmiclass]` y `[wmisearcher]`</mark> (marcados como *Windows-only*). Es decir: **bajo CLM puedes seguir consultando LDAP y WMI desde PowerShell nativo**, sin cargar un solo módulo ni tocar disco. Lo que CLM te quita es `Add-Type` con código arbitrario, `New-Object` sobre tipos no permitidos y el acceso a APIs de Win32 — es decir, te quita la *ejecución*, no la *enumeración*.
> 
> (Verificado sobre la página de PowerShell 7.6; el host típico de un dominio corre 5.1, donde la lista puede no ser idéntica — compruébalo con `$ExecutionContext.SessionState.LanguageMode` antes de apostar.)

# Reconocimiento del host y de su posición

```cmd
whoami /all
nltest /dclist:inlanefreight.local
nltest /domain_trusts /all_trusts
klist
qwinsta
```

`whoami /all` da SID, grupos (ya resueltos, anidados incluidos) y privilegios de token en una sola llamada — es lo primero, siempre. <mark style="background: #FFB8EBA6;">`nltest` es el que más se infravalora</mark>: `/dclist:` enumera los DC del dominio y `/domain_trusts /all_trusts` dibuja las relaciones de confianza ([[56 - Primer de trusts de dominio]]) sin una sola herramienta externa. `klist` lista los tickets Kerberos en caché del usuario actual, que te dice a qué servicios ha accedido ya.

# `net`, y su matiz

```cmd
net user /domain
net group "Domain Admins" /domain
net accounts /domain
```

<mark style="background: #FFB86CA6;">`net accounts /domain` devuelve la política de bloqueo</mark> — imprescindible antes de un [[24 - Password Spraying - visión general|spraying]] para no bloquear cuentas. Truco clásico: si `net.exe` está vigilado, `net1.exe` hace lo mismo con otro nombre de imagen; es viejo pero sigue sorprendiendo cuando la detección está escrita contra el nombre del binario y no contra la línea de comandos.

# `dsquery`, con su trampa de disponibilidad

`dsquery` lanza consultas LDAP nativas con filtros crudos:

```cmd
dsquery user -limit 0
dsquery * -filter "(userAccountControl:1.2.840.113556.1.4.803:=4194304)" -attr samaccountname
```

Ese segundo filtro usa la **regla de coincidencia bit a bit** de LDAP (`1.2.840.113556.1.4.803`) para preguntar por un bit concreto de `userAccountControl`. <mark style="background: #FF5582A6;">`4194304` es `DONT_REQ_PREAUTH` (`0x400000`): esa consulta lista las cuentas vulnerables a AS-REP roasting</mark> ([[29 - AS-REP Roasting]]) sin cargar nada. Cambiando el número cambias la pregunta:

| Valor | Flag | Qué encuentras |
| --- | --- | --- |
| `2` | `ACCOUNTDISABLE` | Cuentas deshabilitadas (para **excluirlas**) |
| `32` | `PASSWD_NOTREQD` | Cuentas que admiten contraseña vacía |
| `65536` | `DONT_EXPIRE_PASSWORD` | Contraseñas que no caducan — las viejas y jugosas |
| `524288` | `TRUSTED_FOR_DELEGATION` | Delegación **no restringida** ([[35 - Delegación sin restricciones (unconstrained)]]) |
| `16777216` | `TRUSTED_TO_AUTH_FOR_DELEGATION` | Constrained con *protocol transition* |
| `67108864` | `PARTIAL_SECRETS_ACCOUNT` | **RODC** |

> [!warning]+ `dsquery` casi nunca está donde lo necesitas
> Es parte de las herramientas de AD DS: está en los **DC** y en hosts con RSAT instalado, **no** en una estación de trabajo normal. Comprobarlo antes de incluirlo en un plan de LotL evita el clásico "el comando del write-up no existe". Donde no esté, el sustituto nativo es `[adsisearcher]`.

# `[adsisearcher]`: LDAP nativo, sin módulos ni disco

Este es el que todos los apuntes nombran y ninguno enseña. Es un acelerador de tipo de PowerShell que envuelve `DirectorySearcher`: habla LDAP directamente contra el DC, <mark style="background: #8000E1A6;">no requiere RSAT, no toca disco, sobrevive a CLM y no carga ningún módulo que AMSI pueda inspeccionar</mark>.

```powershell
# Todos los usuarios, con los atributos que te interesan
$s = [adsisearcher]"(&(objectCategory=person)(objectClass=user))"
$s.PageSize = 1000
$s.PropertiesToLoad.AddRange(@("samaccountname","description","useraccountcontrol"))
$s.FindAll() | ForEach-Object { $_.Properties.samaccountname + " :: " + $_.Properties.description }

# Cuentas kerberoasteables (tienen SPN y no son cuentas de maquina)
([adsisearcher]"(&(objectCategory=user)(servicePrincipalName=*))").FindAll().Properties.samaccountname

# Cuentas AS-REP roasteables, el mismo filtro de bits que dsquery
([adsisearcher]"(userAccountControl:1.2.840.113556.1.4.803:=4194304)").FindAll().Properties.samaccountname

# Miembros de Domain Admins, resolviendo el grupo por su RID
([adsisearcher]"(&(objectClass=group)(name=Domain Admins))").FindOne().Properties.member
```

Dos detalles que marcan la diferencia entre que funcione y que no: **`PageSize`**, porque sin él LDAP corta la respuesta en el límite del servidor (1000 objetos por defecto) y te crees que el dominio es pequeño; y **`PropertiesToLoad`**, porque pedir todos los atributos de todos los objetos es lento y es exactamente el patrón de volumen que detecta Defender for Identity. Pide pocos atributos y los que necesites.

Para consultar **otro** dominio del bosque o un DC concreto, el acelerador acepta una ruta LDAP completa:

```powershell
$d = [adsi]"LDAP://dc02.inlanefreight.local/DC=inlanefreight,DC=local"
$s = New-Object System.DirectoryServices.DirectorySearcher($d, "(objectClass=trustedDomain)")
```

(Ese `New-Object` sobre `DirectorySearcher` **sí** cae bajo CLM; con CLM activo, quédate en el acelerador `[adsisearcher]`.)

# Lo que ha dejado de existir

> [!error]+ `wmic` no está "en desuso": está **eliminado**
> <mark style="background: #FF5582A6;">`wmic` fue retirado en Windows 11 24H2 y posteriores, y ya no se reinstala ni como *Feature on Demand*</mark>. El peligro no es que falle, es que **falla en silencio**: devuelve un error de comando no reconocido y un script que no comprueba el código de salida lee la salida vacía como "no hay nada". En Windows 10 y Server 2016/2019 sigue vivo y sigue siendo más silencioso que levantar PowerShell. Ten los dos idiomas y comprueba cuál aplica — el detalle está en [[03 - Enumeración inicial del sistema]]. El relevo nativo es `Get-CimInstance`, o `[wmisearcher]` si estás bajo CLM.

# Telemetría: LotL no es invisible

> [!warning]+ Reduce la superficie, no la elimina
> No dejar binarios ≠ no dejar rastro. <mark style="background: #FFB8EBA6;">Un usuario de RRHH ejecutando `net group "Domain Admins" /domain` es una anomalía de comportamiento</mark>, y es justo lo que los modelos de detección modernos buscan: no la herramienta, sino quién la usa. Lo que queda escrito: `4688` (creación de proceso, con línea de comandos si está habilitada) y Sysmon 1 para los comandos nativos; **`4104`** (Script Block Logging) para cada bloque de PowerShell, incluido el que escribas en consola; y `1644` en el DC para las consultas LDAP caras si está activado. El *downgrade* a PowerShell v2 para saltarse `4104` requiere `.NET 3.5` y la *feature* PSv2 Engine, ninguno presente por defecto: en 2026 solo aplica a hosts legacy. Las defensas del host, en [[10 - Enumeración de controles de seguridad]]; la telemetría a fondo, en [[66 - Detección y evasión en AD]].

> [!info]+ Fuentes
> Lista de tipos permitidos en `ConstrainedLanguage` verificada en [about_Language_Modes](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_language_modes) (consultado 2026-12-26) — de donde sale que `[adsi]`, `[adsisearcher]` y la familia `[wmi*]` están permitidos. Valores de `userAccountControl` verificados en [Use the UserAccountControl flags to manipulate user account properties](https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/useraccountcontrol-manipulate-account-properties). Retirada de `wmic`: [Removed features](https://learn.microsoft.com/en-us/windows/whats-new/removed-features).
