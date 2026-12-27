---
tags:
  - Evasion
  - Windows
  - EDR
  - ETW
Descripción: "Las cinco familias de evasión de ETW ordenadas por lo que cuestan y lo que delatan, desde el parche de EtwEventWrite hasta tocar la sesión del vendor"
Fecha de actualización: 2026-12-26
Nota previa: "[[14 - Event Tracing for Windows]]"
Nota siguiente: "[[16 - EtwTi y Protected Processes]]"
Area: "[[ETW y Threat Intelligence.base|ETW y Threat Intelligence]]"
---

La arquitectura de ETW de [[14 - Event Tracing for Windows|la nota anterior]] regala el mapa de ataque: <mark style="background: #ADCCFFA6;">el **proveedor** vive dentro de tu proceso, y la **sesión** y el **consumidor** viven fuera</mark>. Toda la evasión de ETW consiste en elegir en cuál de esos tres puntos intervenir, y cada elección tiene un precio distinto en privilegios y en huella.

Conviene decir el veredicto antes que las técnicas, porque es lo que más se malinterpreta: <mark style="background: #FF5582A6;">parchear ETW ya no es la jugada por defecto</mark>. Funciona contra el ETW de userland —.NET, PowerShell, AMSI—, que es donde se juega el acceso inicial, y **no toca nada** del ETW de kernel ni de [[16 - EtwTi y Protected Processes|ETW-TI]], que es donde se juega el post-exploit contra un producto moderno.

# Familia 1 · Parchear el emisor en tu proceso

La más conocida. Todo proveedor ETW de userland acaba llamando a `ntdll!EtwEventWrite` (o a `EtwEventWriteFull`/`EtwEventWriteTransfer`), que a su vez invoca el syscall `NtTraceEvent`. Si en tu propio proceso esa función **retorna inmediatamente sin hacer nada**, el proveedor cree que emitió y no emitió nada:

```c
// Sobrescribir el prólogo con "xor eax, eax; ret" -> devuelve STATUS_SUCCESS sin emitir
unsigned char patch[] = { 0x33, 0xC0, 0xC3 };
void* pEtwEventWrite = GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "EtwEventWrite");
VirtualProtect(pEtwEventWrite, sizeof(patch), PAGE_EXECUTE_READWRITE, &old);
memcpy(pEtwEventWrite, patch, sizeof(patch));
VirtualProtect(pEtwEventWrite, sizeof(patch), old, &old);
```

Es barato, no necesita privilegios y afecta a **todos** los proveedores de userland del proceso de golpe. Y tiene exactamente el mismo problema estructural que el [[05 - Unhooking y remapping de ntdll|unhooking]]:

> [!warning]+ El indicador es el `RWX` sobre `ntdll`, no el parche
> <mark style="background: #FFB86CA6;">Cambiar los permisos de la `.text` de `ntdll.dll` a escritura es, por sí solo, una señal de altísima fidelidad</mark>: la operación `PROTECTVM` sobre una región respaldada por imagen del sistema se emite desde el **kernel** por [[16 - EtwTi y Protected Processes|ETW-TI]], así que el acto de silenciar ETW de userland se reporta por una vía que el parche no toca. Añade que `PE-sieve` y `Moneta` detectan la divergencia del módulo contra el de disco, y que varios agentes **verifican periódicamente** los primeros bytes de `EtwEventWrite`, y tienes una técnica que cuesta tres líneas y delata una.

Variantes del mismo tema, por si las encuentras en un PoC:
- **`EtwEventRegister` neutralizado** — en vez de la escritura, se hace que el registro del proveedor falle: el handle devuelto queda inservible y el proveedor queda mudo desde el inicio.
- **Sobrescritura del *trace handle*** — cada proveedor registrado tiene una `ETW_REGISTRATION_ENTRY` con una `TRACE_ENABLE_INFO` que indica si está habilitado y con qué nivel. Poner a cero ese `IsEnabled` apaga el proveedor **sin tocar código**, solo datos. Es más sigiloso frente al escaneo de integridad de módulo, porque la `.text` queda intacta; a cambio es específico de estructura no documentada y de build.

# Familia 2 · Variables de entorno (el bypass gratis del CLR)

El runtime de .NET consulta su configuración en variables de entorno al arrancar. Deshabilitar su proveedor ETW es literalmente una variable:

```powershell
# Prefijo moderno (.NET 6+), que es el que debes usar hoy
$env:DOTNET_ETWEnabled = 0
# Prefijo clásico, aún soportado por compatibilidad
$env:COMPlus_ETWEnabled = 0
```

> [!important]+ La errata que arrastran casi todos los write-ups
> La literatura ofensiva sigue citando solo `COMPlus_ETWEnabled`. <mark style="background: #8000E1A6;">Desde .NET 6, el prefijo canónico de las variables de configuración del runtime es **`DOTNET_`**; `COMPlus_` se mantiene únicamente por compatibilidad</mark>. Ambas funcionan, pero la detección también ha seguido el cambio: hay reglas que buscan *solo* `COMPlus_` (y se evaden usando `DOTNET_`) y otras que buscan las dos. Comprueba cuál aplica antes de asumir que una de las dos es «la silenciosa». Documentación: [Microsoft — *.NET environment variables*](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-environment-variables).

Es un **configuration bypass** puro: la telemetría existe, pero el proveedor no la emite porque se lo has dicho. No requiere privilegios ni tocar memoria. El coste es que la variable queda en el entorno del proceso, y el entorno de un proceso es legible: `Get-Process | Select-Object -ExpandProperty StartInfo`, el volcado de memoria, o directamente el PEB. Elastic y Defender tienen reglas sobre el patrón *proceso arrancado con `*_ETWEnabled=0`*.

# Familia 3 · Atacar la sesión (requiere administrador)

Si el proveedor no se puede silenciar, se apaga el oído. Con privilegios de administrador se puede manipular la sesión del vendor:

```powershell
logman query -ets                                  # localizar la sesión
logman update trace <SesionEDR> -p <GUID> 0 0 -ets # deshabilitar un proveedor concreto
logman stop <SesionEDR> -ets                       # detener la sesión entera
```

Y, de forma persistente, borrar o alterar las claves de `Autologger` para que la sesión no se levante en el próximo arranque. Hay una variante más sutil que merece la pena conocer: **ahogar los búferes**. Reduciendo `MaximumBuffers` / `BufferSize` de una sesión, o generando un volumen enorme de eventos legítimos, se fuerza la pérdida de eventos (`EventsLost`) sin apagar nada — el sistema "funciona" y los eventos se caen por el desagüe.

> [!danger]+ Esto es *tampering*, con todo lo que implica
> Parar la sesión de un producto de seguridad es de las acciones que **todo** EDR considera crítica y casi siempre está protegida por [[32 - Tamper protection y el fin del kill del agente|protección antimanipulación]]. Además, el propio ETW se chiva: el proveedor **`Microsoft-Windows-Kernel-EventTracing`** emite eventos de inicio y parada de sesión, y Elastic y Sigma tienen reglas para la modificación de la clave `Autologger`. <mark style="background: #FF5582A6;">Cegar la sesión produce el mismo problema que el [[13 - Filtros de red y WFP|silenciado por WFP]]: el silencio es la alerta</mark>.

# Familia 4 · Parchado-sin-parche (la vía de 2026)

La objeción de fondo a la familia 1 es la escritura en memoria de imagen. Se puede eliminar por completo poniendo un **breakpoint por hardware** en `EtwEventWrite` y manejándolo con un *vectored exception handler* que fuerce el retorno: no se modifica un solo byte de `ntdll`, así que ni el escaneo de integridad ni `PROTECTVM` tienen nada que ver. Es la familia que hoy usan los *loaders* maduros, y va completa en [[19 - Hooking sin parches - hardware breakpoints y VEH]].

# Familia 5 · Coexistencia (no emitir el evento)

La que mejor envejece, y la menos glamurosa: <mark style="background: #ADCCFFA6;">si no haces la acción que alimenta al proveedor, no hay evento que suprimir</mark>.

- ¿El problema es `Microsoft-Windows-DotNETRuntime`? No ejecutes .NET en el host: usa BOF, o C/C++, o tooling que corra en tu máquina ([[26 - Ejecución in-process de .NET y CLR|nota 26]] explica el intercambio).
- ¿El problema es el *script block logging* de PowerShell? No uses PowerShell: `Unmanaged PowerShell` tiene su propio coste (carga el CLR), pero una implementación nativa no.
- ¿El problema es `Microsoft-Windows-DNS-Client`? Resuelve por otra vía o no resuelvas.

Es un **bypass perceptual**: no hay sensor que ciegue porque no hay dato que generar.

# Tabla de decisión

| Familia | Privilegio | Qué silencia | Qué delata | Veredicto 2026 |
| --- | --- | --- | --- | --- |
| Parche de `EtwEventWrite` | Usuario | ETW de **userland** del propio proceso | `PROTECTVM` sobre imagen + integridad de módulo | Solo gama baja |
| Trace handle overwrite | Usuario | Un proveedor concreto | Estructura no documentada; menos huella de memoria | Nicho, útil |
| `DOTNET_ETWEnabled=0` | Usuario | Solo el CLR | El entorno del proceso | Barato y efectivo contra .NET |
| Parar la sesión / autologger | Admin | Todo lo que consumía esa sesión | `Kernel-EventTracing` + antimanipulación + silencio | Ruidoso |
| Hardware breakpoint + VEH | Usuario | ETW de userland, **sin tocar bytes** | Registros de depuración, `NtSetContextThread` | Estándar actual |
| Coexistencia | — | Nada: no genera el evento | Nada por esta vía | El que mejor aguanta |

# Lo que ninguna de estas familias toca

Hay que ser explícito, porque es el error más caro del área. Ninguna técnica de esta nota afecta a:

- **ETW-TI** (`Microsoft-Windows-Threat-Intelligence`), porque los eventos se generan **en el kernel**, en el camino del syscall, y se entregan a un consumidor PPL que no está en tu proceso → [[16 - EtwTi y Protected Processes|nota 16]].
- **Los proveedores de kernel** (`Kernel-Process`, `Kernel-File`, `Kernel-Registry`, `TCPIP`): tu parche en `ntdll` no existe para ellos.
- **Los eventos ya emitidos.** Si silencias ETW en el minuto 3, lo de los minutos 1 y 2 está en el backend del vendor, fuera de tu alcance para siempre.
- **El resto de sensores**: callbacks de kernel, minifilter, WFP, AMSI en modo kernel. Silenciar ETW es apagar **una** fuente.

> [!important]+ Regla operativa
> Usa el parcheo de ETW cuando el objetivo sea concreto y de userland —ejecutar un ensamblado .NET sin que el CLR lo cante, o un script sin *script block logging*— y hazlo **sin escribir en `ntdll`** si puedes. Para todo lo demás, la respuesta es coexistencia. Y en cualquier caso, mide: monta una sesión con [[14 - Event Tracing for Windows|Sealighter/SilkETW]], ejecuta tu técnica, y comprueba **qué eventos quedaron** en vez de creerte el README del PoC.

Fuentes: Matt Hand, *Evading EDR* cap. 8 · [Microsoft — `EtwEventWrite` / *Event Tracing functions*](https://learn.microsoft.com/en-us/windows/win32/api/_etw/) · [Microsoft — *.NET environment variables*](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-environment-variables) · [Adam Chester (XPN) — *Hiding your .NET ETW*](https://blog.xpnsec.com/hiding-your-dotnet-etw/) · [Elastic Security Labs — *Kernel ETW is the best ETW*](https://www.elastic.co/security-labs/kernel-etw-best-etw) · [Trail of Bits — *ETW internals for security research and forensics*](https://blog.trailofbits.com/2023/11/22/etw-internals-for-security-research-and-forensics/) · [SigmaHQ — reglas de `Autologger` y `EventTracing`](https://github.com/SigmaHQ/sigma).
