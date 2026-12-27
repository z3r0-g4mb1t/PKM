---
tags:
  - Evasion
  - Windows
  - EDR
  - Tradecraft
Descripción: "Casi todo el tooling ofensivo es C#, y ejecutarlo cuesta cargar el CLR: qué eventos genera exactamente execute-assembly y qué queda después en memoria"
Fecha de actualización: 2026-12-26
Nota previa: "[[25 - Inyección moderna y EDR blinding]]"
Nota siguiente: "[[27 - Firma, reputación y Mark-of-the-Web]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Hay una tensión práctica que ningún operador puede esquivar: <mark style="background: #ADCCFFA6;">el ecosistema de tooling ofensivo de Windows está escrito en C#</mark> —Rubeus, Seatbelt, SharpHound, Certify, SharpUp, Whisker— y ejecutar C# en un host exige cargar el **CLR** (*Common Language Runtime*), que es uno de los indicadores más limpios que existen. Esta nota desglosa exactamente qué pagas y qué alternativas hay.

# La factura de `execute-assembly`, evento a evento

El comando clásico de Cobalt Strike (y sus equivalentes en Sliver, Havoc, Mythic) hace *fork&run*: lanza un proceso sacrificial, le inyecta un *host* del CLR y ejecuta el ensamblado dentro. La cadena de telemetría es larga:

| # | Qué ocurre | Qué lo registra |
| --- | --- | --- |
| 1 | Se crea el proceso sacrificial | [[07 - Notificaciones de creación de proceso e hilo\|Callback de proceso]] · `Sysmon` EID 1 |
| 2 | Se inyecta en él | ETW-TI `ALLOCVM`/`WRITEVM` · `Sysmon` EID 8 |
| 3 | Se cargan `mscoree.dll`, `clr.dll`/`coreclr.dll`, `clrjit.dll` | [[11 - Image-load y registro - KAPC injection\|Image-load callback]] · `Sysmon` EID 7 |
| 4 | `Assembly.Load(byte[])` entrega el ensamblado completo a [[18 - AMSI - cómo funciona y cómo se evade\|AMSI]] | Proveedor AMSI + su proveedor ETW |
| 5 | El CLR emite eventos de carga de ensamblado y de dominio | ETW `Microsoft-Windows-DotNETRuntime` |
| 6 | El JIT compila los métodos a código nativo | Regiones ejecutables nuevas en el proceso |
| 7 | El ensamblado **permanece** en memoria con sus metadatos legibles | [[22 - Sleep obfuscation y escáneres de memoria\|Escáner de memoria]] |

> [!warning]+ El indicador estrella: `clr.dll` en un proceso que no es .NET
> <mark style="background: #FFB86CA6;">Un proceso cuyo PE no declara dependencia del runtime y que de pronto carga el CLR está, casi con certeza, ejecutando un ensamblado en memoria</mark>. La detección se construye correlacionando el EID 7 con los atributos de la cabecera PE del anfitrión y lleva años implementada: es el uso de detección más citado del *image-load callback*. Elegir un proceso sacrificial que **ya sea .NET** (hay varios en cualquier Windows) elimina este indicador concreto — y es el ajuste de una línea en el perfil que más retorno da.

El paso 7 es el que más se subestima. <mark style="background: #FF5582A6;">Un ensamblado cargado en el `AppDomain` por defecto **no se puede descargar**</mark>: queda en memoria, con sus metadatos y sus cadenas intactos, hasta que el proceso muere. Cualquier volcado posterior contiene el nombre de tus herramientas y, a menudo, sus argumentos. `Moneta` y las utilidades de diagnóstico de .NET lo enumeran sin esfuerzo.

# Las palancas, por orden de impacto

## 1 · No usar .NET

La respuesta más limpia y la que da el propio diseño de los BOF: reimplementar la funcionalidad en C como *Beacon Object File*. Para muchas tareas ya existe el equivalente (`BOF.NET` aparte, hay BOFs de enumeración de AD, de Kerberos, de registro). Elimina los siete pasos de la tabla. El coste es de desarrollo y de madurez: no hay BOF para todo, y un BOF que falla tumba el agente ([[25 - Inyección moderna y EDR blinding|nota 25]]).

## 2 · Ejecutar in-process, no con fork&run

Los C2 modernos ofrecen variantes *inline* (`inline-execute`, `inproc-execute-assembly`, `execute-assembly` con `postex` en el propio proceso) que cargan el CLR **dentro del agente** en lugar de en un proceso nuevo. Elimina los pasos 1 y 2. A cambio, el agente —un proceso de larga vida— carga el CLR y se queda con el ensamblado dentro para siempre, lo que empeora los pasos 3 y 7. <mark style="background: #8000E1A6;">Es el intercambio clásico del área: menos eventos de proceso, más huella acumulada en memoria</mark>.

## 3 · Silenciar AMSI y el ETW del CLR, bien

Antes de `Assembly.Load`, los dos silenciamientos que tocan:

```powershell
# El CLR consulta estas variables al inicializarse
$env:DOTNET_ETWEnabled = 0      # prefijo canónico desde .NET 6
$env:COMPlus_ETWEnabled = 0     # legacy, aún soportado
```

Y para AMSI, **patchless** ([[19 - Hooking sin parches - hardware breakpoints y VEH|nota 19]]) en vez de parchear `amsi.dll`, porque el parche añade un `PROTECTVM` sobre imagen justo antes de la operación que más miras atrae. Detalle del prefijo `DOTNET_` vs `COMPlus_` y de por qué importa, en [[15 - Evasión de ETW|la nota 15]].

## 4 · Usar un `AppDomain` separado

Cargar el ensamblado en un `AppDomain` propio permite **descargarlo** después, lo que mitiga el paso 7. Es lo que hace `Donut` al generar shellcode a partir de un ensamblado: crea el dominio, ejecuta y lo tira. No es gratuito —`AppDomain` es .NET Framework, no .NET (Core)— pero en la práctica el tooling ofensivo sigue compilando contra Framework precisamente por esto.

## 5 · Host propio del CLR

Con `ICLRMetaHost`/`ICorRuntimeHost` se puede hospedar el runtime a mano, controlando versión, dominio y política de AMSI/ETW, sin pasar por `mscoree` de la forma habitual. Da control fino y elimina algunos artefactos; es trabajo de desarrollo serio y lo implementan los *loaders* maduros, no un operador en caliente.

> [!info]+ Un cambio de .NET que conviene conocer: W^X
> Históricamente el JIT dejaba regiones `RWX` en el proceso, un regalo para el [[22 - Sleep obfuscation y escáneres de memoria|escáner de memoria]]. <mark style="background: #FFB8EBA6;">Desde **.NET 7**, *Write-Xor-Execute* está activado por defecto</mark> (`DOTNET_EnableWriteXorExecute=1`): el runtime ya no mantiene páginas simultáneamente escribibles y ejecutables. Para ti es ambivalente: desaparece un indicador fácil de tu propio runtime, pero también desaparece el ruido legítimo de `RWX` en procesos .NET que antes te servía de tapadera. Si tu tooling corre sobre .NET Framework (que es lo habitual), esto no te aplica.
>
> Fuente: [Microsoft — *.NET environment variables*](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-environment-variables).

# Qué queda registrado pase lo que pase

Aunque apliques las cinco palancas:

- **La carga de los módulos del runtime** (`clr.dll`, `clrjit.dll`) la ve el image-load callback y Sysmon EID 7. No hay forma de cargar el CLR sin cargar el CLR.
- **Los metadatos del ensamblado** están en memoria mientras viva el proceso, salvo que uses `AppDomain` separado y lo descargues.
- **Lo que la herramienta hace**: Rubeus pide tickets Kerberos, Certify habla con la CA, SharpHound consulta LDAP masivamente. <mark style="background: #FF5582A6;">La telemetría del *trabajo* no la quita ninguna técnica de esta nota</mark> — eso se resuelve con el tradecraft del dominio correspondiente, no con el del runtime.

> [!important]+ Regla operativa
> Orden de preferencia en 2026: **(1)** BOF o nativo si existe · **(2)** tooling ejecutado desde tu máquina a través de un túnel · **(3)** .NET in-process, con AMSI/ETW silenciados sin parche y un `AppDomain` descargable · **(4)** `execute-assembly` clásico, y solo si el proceso sacrificial ya es .NET. <mark style="background: #ADCCFFA6;">Cada escalón hacia abajo añade entre dos y cuatro eventos de alta fidelidad</mark>, y el salto del (3) al (4) es el más caro de todos.

Fuentes: Matt Hand, *Evading EDR* cap. 5 · [Microsoft — *.NET environment variables*](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-environment-variables) · [Microsoft — *CLR hosting interfaces* (`ICLRMetaHost`)](https://learn.microsoft.com/en-us/dotnet/framework/unmanaged-api/hosting/iclrmetahost-interface) · [Microsoft — *AMSI y .NET*](https://learn.microsoft.com/en-us/windows/win32/amsi/antimalware-scan-interface-portal) · [Adam Chester (XPN) — *Hiding your .NET ETW*](https://blog.xpnsec.com/hiding-your-dotnet-etw/) · [TheWover/donut](https://github.com/TheWover/donut) · [Cobalt Strike — *Beacon Object Files*](https://hstechdocs.helpsystems.com/manuals/cobaltstrike/current/userguide/content/topics/beacon-object-files_main.htm) · [CCob/BOF.NET](https://github.com/CCob/BOF.NET).
