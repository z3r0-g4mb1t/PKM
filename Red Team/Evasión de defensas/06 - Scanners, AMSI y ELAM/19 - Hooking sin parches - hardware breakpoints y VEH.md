---
tags:
  - Evasion
  - Windows
  - EDR
  - Hooking
Descripción: "Interceptar AMSI y ETW con los registros de depuración del procesador y un manejador vectorizado, sin escribir un byte en memoria de imagen — y los tres rastros que deja"
Fecha de actualización: 2026-12-26
Nota previa: "[[18 - AMSI - cómo funciona y cómo se evade]]"
Nota siguiente: "[[20 - ELAM drivers]]"
Area: "[[Scanners AMSI y ELAM.base|Scanners, AMSI y ELAM]]"
---

Las notas 15 y 18 terminan en el mismo muro: <mark style="background: #FF5582A6;">cualquier parche sobre `ntdll.dll` o `amsi.dll` exige poner a escritura memoria respaldada por imagen del sistema, y esa operación la reporta el kernel por [[16 - EtwTi y Protected Processes|ETW-TI]] (`PROTECTVM`) y la delata el escaneo de integridad de módulo</mark>. La técnica funciona y a la vez se autodelata.

La familia *patchless* resuelve exactamente eso: interceptar una función **sin modificar un solo byte de su código**, usando dos mecanismos que el propio procesador y el propio Windows ofrecen: los <mark style="background: #ADCCFFA6;">**registros de depuración** del x86-64 (`Dr0`–`Dr3`), que disparan una excepción cuando la ejecución alcanza una dirección concreta, y un **vectored exception handler** (VEH) que recibe esa excepción antes que nadie y puede reescribir el contexto del hilo</mark>. Ni `VirtualProtect`, ni `WriteProcessMemory`, ni divergencia con el módulo de disco.

# El mecanismo, paso a paso

```mermaid
sequenceDiagram
    participant L as Tu loader
    participant T as Hilo
    participant CPU as CPU
    participant V as VEH
    L->>L: AddVectoredExceptionHandler(1, &Handler)
    L->>T: GetThreadContext(CONTEXT_DEBUG_REGISTERS)
    L->>T: Dr0 = &amsi!AmsiScanBuffer ; Dr7 |= bits de habilitación
    L->>T: SetThreadContext(...)
    Note over T: el programa sigue, sin cambios en memoria
    T->>CPU: ejecución llega a AmsiScanBuffer
    CPU->>V: EXCEPTION_SINGLE_STEP (0x80000004)
    V->>V: lee argumentos del CONTEXT, escribe el resultado
    V->>T: Rip = [Rsp] ; Rsp += 8 ; Rax = S_OK
    Note over T: la función "retorna" sin haberse ejecutado
```

Tres piezas:

1. **Armar el breakpoint.** Los registros `Dr0`–`Dr3` guardan hasta **cuatro** direcciones; `Dr7` contiene los bits que habilitan cada una y definen el tipo (ejecución, lectura, escritura) y el tamaño. Se escriben con `SetThreadContext` pasando `CONTEXT_DEBUG_REGISTERS` en `ContextFlags`.
2. **Registrar el manejador.** `AddVectoredExceptionHandler(1, &Handler)` lo coloca **al principio** de la cadena: se ejecuta antes que cualquier SEH del programa. Recibe un `EXCEPTION_SINGLE_STEP` cuando el breakpoint dispara.
3. **Falsificar el retorno.** El manejador no "deja pasar" la función: la hace **retornar**. En la convención de llamada x64, en el instante de entrada `[Rsp]` contiene la dirección de retorno. Así que basta con:

```c
LONG CALLBACK Handler(PEXCEPTION_POINTERS ex)
{
    if (ex->ExceptionRecord->ExceptionCode != EXCEPTION_SINGLE_STEP)
        return EXCEPTION_CONTINUE_SEARCH;

    if (ex->ExceptionRecord->ExceptionAddress == g_pAmsiScanBuffer)
    {
        // AmsiScanBuffer: RCX=ctx, RDX=buffer, R8=length, R9=contentName,
        //                 [RSP+0x28]=amsiSession, [RSP+0x30]=AMSI_RESULT* result
        AMSI_RESULT* pResult = *(AMSI_RESULT**)(ex->ContextRecord->Rsp + 0x30);
        if (pResult) *pResult = AMSI_RESULT_CLEAN;          // 0

        ex->ContextRecord->Rax = 0;                          // S_OK
        ex->ContextRecord->Rip = *(DWORD64*)ex->ContextRecord->Rsp;  // dirección de retorno
        ex->ContextRecord->Rsp += sizeof(void*);             // deshacer el push del CALL
        ex->ContextRecord->Dr6 = 0;                          // limpiar el estado de depuración
        return EXCEPTION_CONTINUE_EXECUTION;
    }
    return EXCEPTION_CONTINUE_SEARCH;
}
```

> [!warning]+ La errata que arrastran casi todos los PoC públicos
> Varios repositorios describen el puntero de resultado como *«el quinto parámetro»* de `AmsiScanBuffer`. <mark style="background: #FF5582A6;">Es el **sexto**</mark>. La firma documentada es `AmsiScanBuffer(amsiContext, buffer, length, contentName, amsiSession, result)`: con cuatro argumentos en registros (`RCX`, `RDX`, `R8`, `R9`), el quinto cae en `[RSP+0x28]` y el **sexto** —el `AMSI_RESULT*`— en `[RSP+0x30]`. La confusión viene de `AmsiScanString`, que sí tiene cinco parámetros y ahí el resultado **sí** está en `[RSP+0x28]`. Copiar el offset equivocado produce una escritura en una dirección arbitraria y un *crash* intermitente que cuesta horas depurar. Comprueba la firma en la documentación, no en el README. ([Microsoft — `AmsiScanBuffer`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/nf-amsi-amsiscanbuffer) · [`AmsiScanString`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/nf-amsi-amsiscanstring))

# Para qué se usa realmente

| Objetivo | Breakpoint en | Qué hace el manejador |
| --- | --- | --- |
| **AMSI** | `amsi!AmsiScanBuffer` / `AmsiScanString` | Escribe `AMSI_RESULT_CLEAN` y retorna `S_OK` |
| **ETW de userland** | `ntdll!EtwEventWrite` | Retorna `STATUS_SUCCESS` sin emitir → [[15 - Evasión de ETW\|nota 15]] |
| **Hooks del EDR** | La `Nt*` enganchada | Reescribe `Rip` para saltar al `syscall stub` real, esquivando el *detour* sin restaurarlo → alternativa al [[05 - Unhooking y remapping de ntdll\|unhooking]] |
| **Inspección** | Cualquier API | Leer argumentos en vivo sin instrumentar (útil para investigación defensiva) |

<mark style="background: #8000E1A6;">La ventaja compartida: la memoria del proceso queda **idéntica** a la del disco</mark>. `PE-sieve`, `Moneta` y la verificación periódica de hooks del agente no encuentran nada, y no hay `PROTECTVM` sobre imagen.

# Los cinco límites reales

No es magia, y estos límites determinan si la técnica encaja en tu operación:

1. **Solo cuatro breakpoints.** `Dr0`–`Dr3`. Si necesitas interceptar cinco funciones, hay que multiplexar (rearmar en el propio manejador) o usar la variante de *guard pages*.
2. **Son por hilo, no por proceso.** Los registros de depuración forman parte del `CONTEXT` de cada hilo. <mark style="background: #FFB86CA6;">Un breakpoint armado en el hilo A no existe en el hilo B</mark>, y PowerShell o el CLR crean hilos continuamente. Hay que armarlos en cada hilo existente y engancharse a la creación de los nuevos — es la causa número uno de «el bypass funciona a veces».
3. **Un depurador real los machaca.** Si alguien adjunta un depurador al proceso, se queda con los registros.
4. **Son legibles.** Cualquiera con `THREAD_GET_CONTEXT` sobre tus hilos puede llamar a `GetThreadContext` y ver que `Dr7` no es cero y que `Dr0` apunta a `amsi.dll`. No hay forma de ocultarlo.
5. **No tocan el modo kernel.** AMSI puede escanear desde contexto de kernel, y los proveedores ETW de kernel siguen emitiendo. Esto solo apaga la instancia de userland de tu proceso.

## La variante sin registros de depuración: *guard pages*

Si los cuatro breakpoints no bastan, se puede usar `PAGE_GUARD`: marcar la página que contiene la función con el flag de guarda hace que el primer acceso genere `STATUS_GUARD_PAGE_VIOLATION`, que el VEH atiende igual. No hay límite de cantidad y no usa `Dr*`. El precio: <mark style="background: #FFB8EBA6;">cambiar la protección de la página es un `NtProtectVirtualMemory` sobre memoria de imagen, exactamente el indicador que la familia patchless venía a evitar</mark>. Resuelve el límite de cuatro a cambio de reintroducir `PROTECTVM`. Elegir según cuál de los dos indicadores pesa más en tu objetivo.

# Cómo se detecta

CrowdStrike publicó el análisis de referencia sobre esta familia —a la que bautizó **VEH²**, presentada en Black Hat MEA 2023 y AVAR 2023— y las vías son tres:

- **Inspección de los registros de depuración.** Un agente que recorra los hilos de un proceso y compruebe `Dr7`/`Dr0`–`Dr3` encuentra el breakpoint en una llamada. Es barato y no tiene falsos positivos cuando apunta a `amsi.dll` o `ntdll.dll`: <mark style="background: #FF5582A6;">ningún software legítimo pone un breakpoint por hardware en `AmsiScanBuffer`</mark>.
- **El cambio de contexto de hilo, por ETW.** Armar el breakpoint exige `NtSetContextThread`. Aparece en `SETTHREADCONTEXT` de [[16 - EtwTi y Protected Processes|ETW-TI]] y —este es el dato concreto que da CrowdStrike, y el más accionable— en el proveedor **`Microsoft-Windows-Kernel-Audit-API-Calls`**, vigilando precisamente `NtSetThreadContext`. <mark style="background: #FFB8EBA6;">Ese proveedor es consumible sin ser PPL</mark>, así que la detección está al alcance de cualquier agente, no solo de los antimalware protegidos. El evento no dice *qué* se cambió, pero sí que se cambió el contexto de un hilo, y combinado con quién lo hace ya es señal suficiente.
- **Validación de pila desde el proveedor.** Un proveedor AMSI puede, en su callback de fin de escaneo, llamar a `RtlCaptureStackBackTrace` y comprobar que `amsi!AmsiScanBuffer` está realmente en la pila. Si no está, el escaneo fue secuestrado. Es una contramedida elegante porque no busca la técnica, busca su efecto.

Una cuarta, menos usada: **enumerar la cadena de VEH**. La lista de manejadores vectorizados vive en una estructura del *loader* (`ntdll!LdrpVectorHandlerList`) y es recorrible; un manejador registrado desde memoria no respaldada por imagen es sospechoso por sí mismo.

> [!important]+ Regla operativa
> Patchless es hoy **la opción por defecto** para AMSI y ETW de userland, y la diferencia frente al parche clásico es real: eliminas el indicador de integridad de módulo y el `PROTECTVM`. Lo que no elimina es el hecho de haber tocado el contexto de un hilo ni la posibilidad de que te miren los `Dr*`. <mark style="background: #ADCCFFA6;">Trátalo como lo que es: el bypass más limpio de una categoría que sigue siendo detectable, no un bypass indetectable</mark>. Y acuérdate del límite por hilo: si tu implante crea hilos, arma el breakpoint en cada uno o tendrás fallos intermitentes que parecerán bugs.

Fuentes: [Microsoft — `AmsiScanBuffer`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/nf-amsi-amsiscanbuffer) y [`AmsiScanString`](https://learn.microsoft.com/en-us/windows/win32/api/amsi/nf-amsi-amsiscanstring) · [Microsoft — `AddVectoredExceptionHandler`](https://learn.microsoft.com/en-us/windows/win32/api/errhandlingapi/nf-errhandlingapi-addvectoredexceptionhandler) · [Microsoft — `CONTEXT` y `SetThreadContext`](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-setthreadcontext) · [Intel SDM, vol. 3B cap. 17 — *Debug registers*](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html) · [CrowdStrike — *Investigating the threat of patchless AMSI bypass attacks*](https://www.crowdstrike.com/en-us/blog/crowdstrike-investigates-threat-of-patchless-amsi-bypass-attacks/) · [CCob/SharpBlock](https://github.com/CCob/SharpBlock) y su [gist *In-Process Patchless AMSI Bypass*](https://gist.github.com/CCob/fe3b63d80890fafeca982f76c8a3efdf) (implementación C++ de referencia) · [vxCrypt0r/AMSI_VEH](https://github.com/vxCrypt0r/AMSI_VEH) (PowerShell) · [racoten/BetterNetLoader](https://github.com/racoten/BetterNetLoader) · [Pen Test Partners — *Patchless AMSI bypass using SharpBlock*](https://www.pentestpartners.com/security-blog/patchless-amsi-bypass-using-sharpblock/).
