---
tags:
  - Evasion
  - Windows
  - EDR
  - AMSI
Descripción: "La interfaz que deja a un antivirus ver scripts y ensamblados en claro justo antes de ejecutarse, las seis familias de bypass y lo que sigue registrándose aunque la evadas"
Fecha de actualización: 2026-12-26
Nota previa: "[[17 - Scanners de firmas y YARA]]"
Nota siguiente: "[[19 - Hooking sin parches - hardware breakpoints y VEH]]"
Area: "[[Scanners AMSI y ELAM.base|Scanners, AMSI y ELAM]]"
---

El [[17 - Scanners de firmas y YARA|escáner estático]] tiene un punto ciego estructural: no puede ver lo que solo existe en el momento de ejecutarse. Un script descargado y evaluado en memoria, una macro, un ensamblado .NET cargado desde un `byte[]` — nada de eso es un fichero que escanear. <mark style="background: #ADCCFFA6;">**AMSI** (*Antimalware Scan Interface*) existe para cerrar ese hueco: es una API que permite a una aplicación entregar contenido a un antimalware **en claro, justo antes de interpretarlo**, y recibir un veredicto</mark>.

Es el sensor que más se evade y el peor entendido. Dos ideas lo resumen: AMSI ve el contenido **ya desofuscado**, lo que hace inútil la ofuscación ingenua; y AMSI corre **dentro del proceso que protege**, lo que lo hace evadible por diseño. Ambas cosas son ciertas a la vez.

# La arquitectura, en tres capas

```mermaid
flowchart TD
  subgraph APP["Proceso anfitrión (powershell.exe, wscript.exe, WINWORD.EXE…)"]
    H["Host: motor de script / CLR"] -->|AmsiScanBuffer| A["amsi.dll"]
  end
  A -->|COM: IAntimalwareProvider| P1["Proveedor: MpOav.dll (Defender)"]
  A -->|COM| P2["Proveedor: DLL de un EDR de terceros"]
  P1 --> V["Veredicto: AMSI_RESULT_*"]
  P2 --> V
  V --> H
  A -.->|evento| ETW["ETW: Microsoft-Antimalware-Scan-Interface<br/>contenido + resultado"]
  classDef edr fill:#FF5582A6,stroke:#333;
  class P1,P2 edr
```

1. **El anfitrión** llama a `AmsiInitialize` → `AmsiOpenSession` → `AmsiScanBuffer`/`AmsiScanString` con el contenido que va a ejecutar.
2. **`amsi.dll`** reenvía ese buffer, por COM, a cada **proveedor** registrado que implemente `IAntimalwareProvider`.
3. El proveedor devuelve un `AMSI_RESULT`. <mark style="background: #FFB8EBA6;">El umbral está en **32768** (`AMSI_RESULT_DETECTED`): cualquier valor igual o superior se considera malicioso; por debajo, se ejecuta</mark>.

Los proveedores se enumeran sin privilegios, y es la consulta de reconocimiento de la que hablaba [[04 - Enumerar las defensas del objetivo|la nota 04]]:

```powershell
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\AMSI\Providers' | ForEach-Object {
    $clsid = $_.PSChildName
    [PSCustomObject]@{
        CLSID = $clsid
        DLL   = (Get-ItemProperty "HKLM:\SOFTWARE\Classes\CLSID\$clsid\InprocServer32" -EA 0).'(default)'
    }
}
```

# Quién le entrega contenido

Esta es la tabla que decide si AMSI es tu problema o no:

| Anfitrión | Qué entrega | Lo esquivas si… |
| --- | --- | --- |
| **PowerShell** (v2 no; v3+) | Cada bloque de script antes de ejecutarlo, ya desofuscado | No usas PowerShell |
| **Windows Script Host** | VBScript y JScript | No usas `wscript`/`cscript` |
| **Office VBA** y macros Excel 4.0 | El cuerpo de la macro al ejecutarse | No usas macros |
| **.NET** (`System.Reflection.Assembly.Load`) | El **ensamblado entero** cargado desde un array de bytes | No cargas ensamblados en memoria → [[26 - Ejecución in-process de .NET y CLR\|nota 26]] |
| **WMI** | Consultas y creación de consumidores | No usas WMI para ejecutar |
| **UAC** | El binario que pide elevación | — |

> [!important]+ Lo que AMSI **no** ve, y es la mitad de la respuesta
> AMSI solo recibe lo que un anfitrión le entrega. <mark style="background: #8000E1A6;">Un binario nativo en C/C++, un BOF, shellcode puro o un `.exe` lanzado directamente **nunca pasan por AMSI**</mark>: a esos los mira el [[17 - Scanners de firmas y YARA|escáner estático]] y el [[22 - Sleep obfuscation y escáneres de memoria|escáner de memoria]], no AMSI. La consecuencia es la más importante de la nota: el camino menos costoso frente a AMSI es **no usar un anfitrión integrado con AMSI**, no evadirlo.

# Las seis familias de bypass

## 1 · Romper la firma del contenido

La más barata y la que se sigue pasando por alto. AMSI es, en la práctica, el escáner de firmas de [[17 - Scanners de firmas y YARA|la nota 17]] aplicado al contenido del script: si el contenido no casa con ninguna firma, pasa. El procedimiento es idéntico — bisección con **`AMSITrigger`**, que te dice **la línea exacta** que dispara:

```powershell
AmsiTrigger_x64.exe -i .\script.ps1 -f 3     # formato con la porción marcada resaltada
```

Y la corrección es quirúrgica: partir la cadena ofensiva, renombrar la variable que la firma usa, cambiar el orden de los parámetros. <mark style="background: #FFB86CA6;">Ofuscar *todo* el script es contraproducente</mark>: la ofuscación masiva es en sí misma una señal (y el contenido llega a AMSI ya desofuscado en los puntos donde se evalúa), mientras que tocar las tres líneas firmadas lo resuelve sin levantar nada.

## 2 · Parchear `AmsiScanBuffer` en memoria

La clásica. En tu propio proceso, sobrescribir el prólogo de `amsi!AmsiScanBuffer` para que devuelva `E_INVALIDARG` (`0x80070057`): cuando la función falla, el anfitrión **ejecuta igualmente** el contenido, porque AMSI está diseñado para no romper la aplicación si el antimalware falla.

```c
unsigned char patch[] = { 0xB8, 0x57, 0x00, 0x07, 0x80, 0xC3 };  // mov eax, 0x80070057 ; ret
void* p = GetProcAddress(LoadLibraryA("amsi.dll"), "AmsiScanBuffer");
VirtualProtect(p, sizeof(patch), PAGE_EXECUTE_READWRITE, &old);
memcpy(p, patch, sizeof(patch));
VirtualProtect(p, sizeof(patch), old, &old);
```

Variante específica de PowerShell y aún más conocida: poner a `$true` el campo privado **`amsiInitFailed`** de `System.Management.Automation.AmsiUtils` por reflexión, con lo que el motor deja de llamar a AMSI.

> [!danger]+ Ambas están quemadas, y por motivos distintos
> - La firma literal de la secuencia `AmsiUtils` + `amsiInitFailed` lleva años en las firmas de Defender: **el bypass se detecta como contenido malicioso antes de ejecutarse**, que es una ironía con la que mucha gente se estrella.
> - El parche de memoria dispara <mark style="background: #FF5582A6;">`PROTECTVM` por [[16 - EtwTi y Protected Processes|ETW-TI]] sobre una región respaldada por imagen</mark>, y `amsi.dll` es uno de los módulos cuya integridad verifican los agentes. CrowdStrike publicó análisis específicos del patrón.

## 3 · Atacar al proveedor

En vez de romper `amsi.dll`, cortar la cadena COM. Con escritura en `HKLM` (administrador) se puede desregistrar el CLSID del proveedor, o apuntar su `InprocServer32` a una DLL propia que devuelva siempre limpio. También existe la vía de **secuestro COM por usuario**, en la que una clave en `HKCU\Software\Classes\CLSID\…` precede a la de `HKLM` para procesos del usuario. Es efectivo y persistente; es también exactamente el patrón *COM hijacking* que el [[11 - Image-load y registro - KAPC injection|callback de registro]] vigila.

## 4 · Sin parche: breakpoints por hardware

La respuesta moderna al problema de la familia 2: interceptar `AmsiScanBuffer` con un **breakpoint por hardware** y un *vectored exception handler* que fuerce el resultado limpio **sin modificar un solo byte** de `amsi.dll`. Es hoy la vía por defecto, y va completa en [[19 - Hooking sin parches - hardware breakpoints y VEH]].

## 5 · Degradar el anfitrión

PowerShell v2 no integra AMSI. Si el host tiene el motor v2 disponible (`powershell -version 2`), toda esta nota desaparece. Está desinstalado por defecto en Windows 10/11 modernos y su invocación es una regla de detección de libro, pero en flotas con *legacy* sigue apareciendo. El equivalente para .NET es cargar el ensamblado desde **disco o ruta UNC** en lugar de desde `byte[]`: solo la sobrecarga de `Assembly.Load` que recibe bytes pasa por AMSI.

## 6 · No pasar por AMSI

La que mejor envejece, repetida a propósito: BOF, binario nativo, tooling ejecutado desde tu máquina. Bypass perceptual contra uno lógico.

# Lo que sigue registrado aunque evadas AMSI

El error de interpretación más común del área, y conviene que quede en negrita mental: <mark style="background: #FF5582A6;">evadir AMSI **no** silencia el *script block logging* de PowerShell</mark>. Son dos mecanismos independientes:

| Mecanismo | Qué hace | Lo apaga un bypass de AMSI |
| --- | --- | --- |
| AMSI | Entrega el contenido a un antimalware para veredicto | Sí |
| **Script Block Logging** (EID **4104**) | Registra el bloque de script, desofuscado, en el canal `Microsoft-Windows-PowerShell/Operational` | **No** |
| Module / Transcription logging | Registra invocaciones y la sesión completa | **No** |
| Proveedor ETW `Microsoft-Antimalware-Scan-Interface` | Emite el contenido escaneado **y** el resultado | Parcialmente: si no se llama, no hay evento |

Un entorno con *script block logging* activo y reenvío a SIEM tiene tu script completo, en claro, aunque AMSI no haya dicho ni mu. Por eso la pregunta correcta no es «¿he evadido AMSI?» sino «¿se ha registrado lo que ejecuté?».

> [!info]+ Por qué Microsoft no lo arregla
> AMSI corre en el proceso que protege y, por tanto, en memoria que el atacante controla: es la misma asimetría estructural del [[04 - Function-hooking DLLs|hooking de userland]]. Microsoft lo asume y compensa con controles que **no** viven en tu proceso: el logging de PowerShell, los proveedores ETW de kernel, [[16 - EtwTi y Protected Processes|ETW-TI]] y la capa comportamental. <mark style="background: #8000E1A6;">AMSI no es la defensa: es el filtro barato que quita el 95 % del ruido para que la defensa cara se dedique al 5 % restante</mark> — y tú eres el 5 %.

Más contexto del lado de la escalada de privilegios, con el criterio de cuándo compensa cada opción, en [[28 - Evasión - AMSI, ejecución en memoria y huella]].

Fuentes: Matt Hand, *Evading EDR* cap. 9 · [Microsoft — *Antimalware Scan Interface (AMSI) reference*](https://learn.microsoft.com/en-us/windows/win32/amsi/antimalware-scan-interface-portal) · [Microsoft — `AmsiScanBuffer`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/nf-amsi-amsiscanbuffer) y [`AMSI_RESULT`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/ne-amsi-amsi_result) · [Microsoft — *About Logging Windows (PowerShell)*](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_logging_windows) · [CrowdStrike — *Investigating the threat of patchless AMSI bypass attacks*](https://www.crowdstrike.com/en-us/blog/crowdstrike-investigates-threat-of-patchless-amsi-bypass-attacks/) · [RythmStick/AMSITrigger](https://github.com/RythmStick/AMSITrigger) · [S3cur3Th1sSh1t — *AMSI bypass compendium*](https://github.com/S3cur3Th1sSh1t/Amsi-Bypass-Powershell).
