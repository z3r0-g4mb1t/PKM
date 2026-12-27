---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Defensa
Descripción: "El control que decide qué código puede ejecutarse: diferencias reales entre AppLocker, App Control for Business y Smart App Control, y por dónde se cuela cada uno"
Fecha de actualización: 2026-12-26
Nota previa: "[[28 - Guardrails de ejecución y alcance del payload]]"
Nota siguiente: "[[30 - Reglas ASR y hardening de Defender]]"
Area: "[[Defensas modernas.base|Defensas modernas]]"
---

Los sensores del área detectan; <mark style="background: #ADCCFFA6;">el control de aplicaciones **impide**</mark>. Es una diferencia de naturaleza: contra un EDR, lo peor que te pasa es que te vean; contra una política de control de aplicaciones bien hecha, tu binario simplemente no arranca, y ninguna de las técnicas de las notas 04 a 28 sirve de nada porque nunca llegas a ejecutar la primera instrucción.

Windows tiene tres tecnologías para esto y se confunden constantemente. La distinción importa porque **se evaden de formas completamente distintas**.

# Las tres tecnologías

| | **AppLocker** | **App Control for Business** (antes WDAC) | **Smart App Control** |
| --- | --- | --- | --- |
| Dónde se aplica | Modo usuario, servicio `AppIDSvc` | **Code Integrity, en el kernel** | Motor de App Control + reputación en la nube |
| Alcance | Por usuario/grupo | Todo el sistema, usuario **y kernel** | Todo el sistema |
| Tipos de regla | Publicador, ruta, hash | Publicador, hash, atributos del fichero, reputación | Reputación + firma |
| ¿Lo quita un admin local? | Sí (es un servicio y unas reglas) | **No**, si la política está firmada y bloqueada por UEFI | No se puede volver a activar una vez desactivado |
| Público | Empresa, legado | Empresa, el camino recomendado hoy | Consumo; solo en instalaciones limpias de Windows 11 |

<mark style="background: #FFB86CA6;">La diferencia operativa que resume todo: AppLocker es una política de software, App Control es una política de **integridad de código** aplicada por el kernel</mark>. Y Smart App Control, pese a su nombre de consumo, usa el mismo motor: desactivar su estado **no descarga** las políticas personalizadas de App Control que haya en el equipo.

# Cómo funciona App Control, en concreto

La política se compila a un fichero binario `.cip` y se deposita donde el *Code Integrity* del kernel la lee en el arranque:

```powershell
# 1 · El inventario completo, con CiTool (incluido en Windows desde 11 22H2)
CiTool.exe --list-policies            # alias: -lp ; lista TODAS, activas o no

# 2 · La pregunta que de verdad importa: ¿cuáles APLICAN y cuáles solo auditan?
(CiTool -lp -json | ConvertFrom-Json).Policies |
    Where-Object { $_.IsEnforced -eq 'True' } |
    Select-Object PolicyID, FriendlyName, IsSignedPolicy

# 3 · Los ficheros en disco y el estado de Device Guard
Get-ChildItem 'C:\Windows\System32\CodeIntegrity\CiPolicies\Active\*.cip'
Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard |
    Select-Object CodeIntegrityPolicyEnforcementStatus, UsermodeCodeIntegrityPolicyEnforcementStatus
```

<mark style="background: #FF5582A6;">El campo `IsEnforced` resuelve en una línea la pregunta de la que depende todo lo demás</mark>, y es la razón de usar `CiTool` en vez de leer `.cip` a ojo: los ficheros están ahí tanto si la política aplica como si solo audita. `IsSignedPolicy` completa el cuadro — y según un hilo de la comunidad ese dato solo aparece en algunas builds, así que si vuelve vacío no concluyas que la política está sin firmar.

Si `CiTool` no está disponible (Windows 10, o build anterior), la vía alternativa es el log: **EID 3099** registra la activación de una política e indica sus opciones.

Dos distinciones que hay que leer bien antes de concluir nada:

- **Auditoría vs aplicación.** Una política en modo auditoría **registra** lo que habría bloqueado y no bloquea nada. Es como se despliegan todas al principio, y muchas se quedan ahí años. <mark style="background: #FF5582A6;">Encontrar una política en auditoría es a la vez vía libre para ti y un hallazgo de informe para el cliente</mark>.
- **Firmada y bloqueada por UEFI vs sin firmar.** Una política sin firmar la puede reemplazar un administrador local sustituyendo el `.cip` y reiniciando. Una política **firmada** con la opción de bloqueo UEFI se almacena en una variable protegida del firmware: ni siquiera `SYSTEM` puede quitarla sin acceso físico y la clave. Es la diferencia entre un control real y un control decorativo.

Todo queda en el log **`Microsoft-Windows-CodeIntegrity/Operational`**: **3076** cuando una política en auditoría habría bloqueado, **3077** cuando bloquea de verdad. Es tanto tu herramienta de diagnóstico como la fuente que te delata.

# Por dónde se cuela: las cinco vías

## 1 · Ejecución por proxy de binarios firmados (la estructural)

Es el agujero de diseño de cualquier política basada en confianza en el publicador: <mark style="background: #8000E1A6;">Microsoft firma binarios que **ejecutan código arbitrario como función legítima**</mark>. Si confías en «todo lo firmado por Microsoft», confías en que `msbuild.exe` compile y ejecute lo que le des.

Microsoft lo reconoce y mantiene la lista de **«Microsoft recommended block rules»**, que una política bien hecha debe incluir. Los sospechosos habituales: `msbuild.exe`, `mshta.exe`, `cdb.exe`/`windbg.exe`, `dnx.exe`, `rcsi.exe`, `csi.exe`, `InstallUtil.exe`, `presentationhost.exe`, `wfc.exe`, `dotnet.exe`, `fsi.exe`. El catálogo vivo y con ejemplos de invocación es el proyecto **[LOLBAS](https://lolbas-project.github.io/)**.

> [!important]+ La comprobación de un minuto
> Antes de intentar nada sofisticado, comprueba si la política incluye las *recommended block rules*. <mark style="background: #FFB8EBA6;">Muchas políticas desplegadas con prisa no las llevan</mark>, y entonces el bypass es literalmente ejecutar tu C# a través de `msbuild` con un `.csproj` — una técnica de 2017 que sigue funcionando por omisión del defensor, no por ingenio del atacante. Es también la recomendación más valiosa que puedes escribir en el informe.

## 2 · Reglas de DLL ausentes

La mayoría de políticas controlan ejecutables y **no** DLLs, porque auditarlas rompe aplicaciones y multiplica el trabajo. Consecuencia directa: el **[[25 - Inyección moderna y EDR blinding|sideloading de DLL]]** sigue siendo la vía más fiable contra el control de aplicaciones. Un binario permitido y firmado carga tu DLL porque el *loader* se lo dice, y la política ni se entera.

## 3 · Rutas escribibles en reglas basadas en ruta

El fallo clásico de AppLocker y de las políticas de App Control que usan `FilePath`: hay directorios **dentro de rutas confiadas** en los que un usuario sin privilegios puede escribir.

```text
C:\Windows\Tasks
C:\Windows\Temp
C:\Windows\tracing
C:\Windows\Registration\CRMLog
C:\Windows\System32\FxsTmp
C:\Windows\System32\Tasks
C:\Windows\System32\spool\drivers\color
C:\Windows\System32\spool\PRINTERS
C:\Windows\System32\com\dmp
C:\Windows\SysWOW64\FxsTmp
```

Regla general: si la política permite `C:\Windows\*`, la política no sirve. Y si confías en una carpeta, hay que **auditar las ACL de sus subdirectorios**, no asumirlas.

## 4 · Constrained Language Mode y cómo se rompe

Cuando App Control está en aplicación, PowerShell entra automáticamente en **Constrained Language Mode** (CLM): se bloquea la instanciación de tipos arbitrarios de .NET, `Add-Type`, las llamadas a Win32 por `P/Invoke` y la reflexión — es decir, casi todo lo que hace útil a PowerShell ofensivo.

```powershell
$ExecutionContext.SessionState.LanguageMode   # ConstrainedLanguage si App Control aplica
```

> [!warning]+ CLM no es un ajuste, es una consecuencia
> Mucha gente se encuentra con CLM y busca «cómo desactivar Constrained Language Mode» cuando <mark style="background: #FF5582A6;">el modo es el **síntoma** de que hay una política de integridad de código aplicándose</mark>. Forzar el modo a `FullLanguage` por variable de entorno no funciona bajo App Control (sí bajo configuraciones antiguas basadas solo en AppLocker). La salida real es ejecutar fuera de PowerShell: *runspace* propio en un binario permitido, código en un lenguaje compilado, o un proxy de los de la vía 1.

## 5 · Fallos en la propia verificación

Ocurren. **CVE-2025-33069** fue un bypass de verificación de firma en App Control for Business que afectaba a Windows 11 24H2 y Windows Server 2025, corregido en la acumulativa de junio de 2025 (KB5060842). No es una vía que planifiques, pero sí una razón para comprobar el nivel de parcheo del objetivo.

# Qué significa para tu operación

1. **Compruébalo pronto.** Está en el [[04 - Enumerar las defensas del objetivo|nivel 2 del inventario]] y cambia el plan entero: con App Control en aplicación, la estrategia pasa a ser *living off the land* + sideloading, no «subir mi loader».
2. **Distingue auditoría de aplicación** antes de concluir que «no hay control». El log 3076 es la pista.
3. **Mide qué hay permitido**, no qué hay bloqueado. La pregunta útil es «¿qué binario firmado y permitido puedo convertir en un intérprete?».
4. **En el informe, sé específico.** «Tenéis App Control» no vale. «La política base está en auditoría en 400 equipos, no incluye las *recommended block rules*, no tiene reglas de DLL, y confía en `C:\Windows\*` cuyos subdirectorios escribibles permiten ejecución» es un hallazgo con cuatro recomendaciones accionables.

<mark style="background: #ADCCFFA6;">Bien implementado —política firmada, bloqueo UEFI, block rules incluidas, reglas de DLL, sin rutas escribibles— el control de aplicaciones es la defensa de endpoint más dura que existe</mark>, porque no intenta reconocerte: intenta que no puedas ejecutar nada que no esté explícitamente permitido. Y casi nunca está bien implementado.

Fuentes: [Microsoft — *Application Control for Windows*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/appcontrol) · [Microsoft — *Microsoft recommended block rules*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/design/applications-that-can-bypass-appcontrol) · [Microsoft — *App Control and AppLocker feature availability*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/feature-availability) · [Microsoft — *Smart App Control*](https://support.microsoft.com/en-us/topic/what-is-smart-app-control-285ea03d-fa88-4495-bf75-c251c8d293ed) · [Microsoft — *PowerShell Constrained Language Mode*](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_language_modes) · [MSRC — CVE-2025-33069](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2025-33069) · [Microsoft — *CiTool technical reference*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/operations/citool-commands) · [Microsoft — *App Control debugging and troubleshooting*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/operations/appcontrol-debugging-and-troubleshooting) · [LOLBAS Project](https://lolbas-project.github.io/) · [Oddvar Moe — *AppLocker bypass paths*](https://github.com/api0cradle/UltimateAppLockerByPassList).
