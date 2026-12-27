---
tags:
  - Evasion
  - Windows
  - EDR
  - Tradecraft
Descripción: "Desde 2023 el EDR no pregunta qué API llamaste sino desde dónde: cómo se recorre una pila en x64, qué la delata y cómo se construye una creíble"
Fecha de actualización: 2026-12-26
Nota previa: "[[20 - ELAM drivers]]"
Nota siguiente: "[[22 - Sleep obfuscation y escáneres de memoria]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Todo el bloque anterior gira sobre la misma bisagra: <mark style="background: #ADCCFFA6;">los eventos de [[16 - EtwTi y Protected Processes|ETW-TI]] llegan con la **pila de llamadas** del hilo que hizo la petición</mark>. Eso convirtió la pregunta del defensor de *«¿se asignó memoria ejecutable?»* —que tiene miles de respuestas legítimas al día— en *«¿el camino de código hasta esa asignación tiene sentido?»*, que casi no tiene falsos positivos.

El resultado fue la muerte práctica de los [[06 - Syscalls directos e indirectos|syscalls directos]] y la mitad del valor de los indirectos. Esta nota explica el mecanismo por el que se te ve y cómo se construye una pila que aguante el examen.

# Cómo se recorre una pila en x64 (y por qué eso te delata)

En x86 de 32 bits el recorrido era trivial: `EBP` encadenaba los marcos. <mark style="background: #FFB8EBA6;">En x64 **no hay puntero de marco**</mark> — el compilador usa `RBP` como registro de propósito general — así que recorrer la pila exige metadatos: cada función de un PE tiene una entrada `RUNTIME_FUNCTION` en la sección `.pdata` que apunta a una estructura `UNWIND_INFO` describiendo cómo deshacer su prólogo.

El recorrido es un bucle:

```c
// Esquema de un stack walk x64
CONTEXT ctx;  RtlCaptureContext(&ctx);
while (ctx.Rip) {
    PRUNTIME_FUNCTION rf = RtlLookupFunctionEntry(ctx.Rip, &imageBase, NULL);
    if (!rf) break;                       // <-- sin .pdata: el recorrido TERMINA aquí
    RtlVirtualUnwind(UNW_FLAG_NHANDLER, imageBase, ctx.Rip, rf,
                     &ctx, &handlerData, &establisherFrame, NULL);
}
```

La línea crítica es `if (!rf) break;`. <mark style="background: #FF5582A6;">Una dirección de retorno que apunta a memoria **no respaldada por imagen** no tiene `.pdata`, así que el recorrido se corta y el EDR registra un marco «unbacked»</mark>. Tu shellcode, tu DLL reflectiva y tu BOF viven exactamente ahí.

De ahí salen las tres señales que Elastic nombró al publicar su implementación:

| Señal | Qué significa | Qué la produce |
| --- | --- | --- |
| **Marco no respaldado** | Hay un frame fuera de todo módulo cargado desde disco | Shellcode, DLL reflectiva, BOF |
| **`unbacked_rwx`** | Ese frame está además en memoria escribible | Buffer `RWX` clásico |
| **`proxy_call`** | La pila aparenta una llamada legítima pero los marcos no encajan | Spoofing mal hecho |

```text
Pila legítima      :  kernel32!BaseThreadInitThunk -> app!main -> kernelbase!VirtualAlloc
                      -> ntdll!NtAllocateVirtualMemory -> [syscall]
Syscall directo    :  <unbacked> -> [syscall]                       ← se ve a un kilómetro
Syscall indirecto  :  <unbacked> -> ntdll!NtAllocateVirtualMemory+0x12 -> [syscall]
                      ← el marco superior ya es ntdll… pero falta kernelbase y debajo hay unbacked
```

<mark style="background: #8000E1A6;">El syscall indirecto arregla **el marco de arriba** y deja intacto el problema de abajo</mark>. Esa es, literalmente, la razón de existir de esta nota.

# Las dos familias de spoofing

Conviene separarlas porque resuelven problemas distintos y mucha gente las mezcla:

- **Spoofing en el momento de la llamada** (*call-time*) — construir una pila creíble justo cuando se invoca la API sensible. Es lo que necesitas para que `ALLOCVM`/`PROTECTVM` lleguen al EDR con una pila que no cante.
- **Enmascaramiento en reposo** (*sleep-time masking*) — limpiar o disfrazar la pila **mientras el implante duerme**, que es cuando un escáner de memoria lo inspecciona. Pertenece a [[22 - Sleep obfuscation y escáneres de memoria|la nota 22]] y es un problema diferente.

## Marcos sintéticos: la versión ingenua

La primera idea es la obvia: antes de llamar, empujar a la pila direcciones de retorno falsas que apunten a código legítimo, para que el recorrido encuentre marcos plausibles.

Funciona contra un recorrido superficial y **falla contra uno real**, porque los marcos sintéticos no son coherentes: el `UNWIND_INFO` de la función a la que apunta la dirección falsa describe un prólogo que no se corresponde con lo que hay en la pila, así que el *unwinder* o se descuadra o produce una cadena imposible. Elastic lo expone como una regla con nombre propio —*Call Stack Spoofing via Synthetic Frames*, de su versión 8.12— y `ThreadStackSpoofer` (que simplemente **pone a cero** la dirección de retorno durante el *sleep*) cae en la misma categoría: rompe el recorrido en vez de hacerlo creíble, y «pila que termina en cero» es tan anómalo como «pila que termina en shellcode».

## Desincronización con *gadget*: la versión que aguanta

La solución correcta la popularizó **`SilentMoonwalk`** (klezVirus, basado en el trabajo de Waldo-IRC y Arash Parsa): en lugar de inventar marcos, se **desincroniza** la pila de forma que el recorrido arranque en un marco legítimo real y pueda deshacerse hasta el final sin encontrar nada no respaldado.

La pieza clave es un *gadget* dentro de un módulo firmado —típicamente un `jmp qword ptr [rbx]` o equivalente en `ntdll`/`kernel32`— que permite transferir el control a la API objetivo **sin dejar en la pila una dirección de retorno que apunte a tu código**. El retorno se restaura después, desde un registro que tú controlas. El resultado es una pila que el *unwinder* recorre entera, con `.pdata` válido en cada marco, y en la que tu módulo no aparece.

Variantes y herramientas que conviene conocer, con qué aporta cada una:

| Herramienta | Enfoque | Aporta |
| --- | --- | --- |
| **`ThreadStackSpoofer`** (mgeeky) | Pone a cero la dirección de retorno en el *sleep* | Didáctico; hoy detectable |
| **`SilentMoonwalk`** (klezVirus) | Desincronización con *gadget* + marco sintético coherente | La referencia conceptual de *call-time spoofing* |
| **`Draugr`** (NtDallas) | Marcos sintéticos construidos a partir de *unwind info* real | Pilas más plausibles, más control |
| **`LoudSunRun`** | Variante con *gadgets* y syscalls indirectos integrados | Combina las dos mitades del problema |
| **`CallStackMasker`** (Will Burgess) | Enmascaramiento **dinámico**: clona la pila de un hilo real del sistema como plantilla | *Sleep-time*, y el más creíble de todos |
| **`Unwinder`** (Kudaes) | Recorrido y reconstrucción de *unwind info* como librería reutilizable | Base para escribir la tuya |

> [!important]+ Dejó de ser investigación: ahora viene de fábrica
> El dato que cambia el cálculo en 2026: <mark style="background: #FFB86CA6;">**Cobalt Strike incorporó el spoofing de pila al producto**</mark>. En junio de 2025 portó el enfoque de `Draugr` como ejemplo de **BeaconGate** y lo dejó disponible en **Sleepmask-VS**; su *Eden Loader* combina *page streaming* con el mismo spoofing.
>
> Tiene dos caras y conviene ver las dos. A favor: ya no hay que implementarlo a mano, con todos los fallos silenciosos del aviso de abajo. En contra: <mark style="background: #FF5582A6;">lo que viene de fábrica en el C2 más usado del mercado es, por definición, lo que más incentivo tienen los vendors en detectar</mark>. La configuración por defecto de BeaconGate envejecerá como envejeció el perfil *malleable* de ejemplo — ver el aviso de [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek|la nota 10]] sobre perfiles por defecto.

> [!warning]+ Esto se rompe con facilidad y el fallo es silencioso
> Manipular la pila a mano significa que cualquier error de cálculo produce o un *crash* inmediato (fácil de diagnosticar) o —mucho peor— una **excepción atrapada por un manejador equivocado** o un desalineamiento de 16 bytes que revienta la siguiente llamada que use SSE. <mark style="background: #FF5582A6;">La convención x64 exige `RSP` alineado a 16 bytes en la entrada de cada función</mark>, y olvidarlo es el bug número uno de las implementaciones caseras. Si vas a usar esta familia, usa una implementación probada y mídela en un lab antes de llevarla a un cliente.

# Lo que el spoofing **no** arregla

Es un bypass de **clasificación**, no perceptual, y conviene no sobrevender lo que hace:

- **El evento se emite igual.** `ALLOCVM` llega al EDR con pila creíble, pero llega. Si la combinación de operaciones es rara, el *scoring* sigue subiendo.
- **La memoria sigue siendo no respaldada.** Un escáner de memoria que mire las regiones del proceso encuentra tu shellcode aunque la pila esté impecable → [[22 - Sleep obfuscation y escáneres de memoria|nota 22]] y [[09 - Manipulación de la imagen de proceso|module stomping]].
- **El hilo sigue teniendo un `StartAddress` anómalo.** `NtQueryInformationThread` con `ThreadQuerySetWin32StartAddress` devuelve la dirección de inicio del hilo; si apunta a memoria privada, el *threat hunter* lo ve sin tocar la pila. Es lo que explota `Hunt-Sleeping-Beacons`.
- **No aplica a los sensores que no capturan pila**: el [[12 - Minifilter drivers de filesystem|minifilter]], el [[13 - Filtros de red y WFP|filtro de red]] y los callbacks de proceso no se enteran de nada.

> [!important]+ Dónde encaja en la cadena
> El combo que define el tradecraft de endpoint en 2026 es: <mark style="background: #ADCCFFA6;">**syscalls indirectos + spoofing de pila + memoria respaldada por imagen + enmascaramiento en reposo**</mark>. Las cuatro piezas atacan señales distintas y ninguna basta sola: los indirectos arreglan el `RIP` del syscall, el spoofing arregla el recorrido, el *module stomping* arregla la clasificación de la región, y el *sleep masking* arregla la ventana de escaneo. Quitar cualquiera deja una señal de alta fidelidad en pie.

Fuentes: [Elastic Security Labs — *Upping the Ante: Detecting In-Memory Threats with Kernel Call Stacks*](https://www.elastic.co/security-labs/upping-the-ante-detecting-in-memory-threats-with-kernel-call-stacks) y [*Doubling Down: Detecting In-Memory Threats with Kernel ETW Call Stacks*](https://www.elastic.co/security-labs/threat-command/doubling-down-etw-callstacks) · [Microsoft — *x64 exception handling* y `RtlVirtualUnwind`](https://learn.microsoft.com/en-us/cpp/build/exception-handling-x64) · [Microsoft — *x64 stack usage y alineamiento*](https://learn.microsoft.com/en-us/cpp/build/stack-usage) · [klezVirus/SilentMoonwalk](https://github.com/klezVirus/SilentMoonwalk) · [mgeeky/ThreadStackSpoofer](https://github.com/mgeeky/ThreadStackSpoofer) · [Will Burgess — *Spoofing Call Stacks To Confuse EDRs* / CallStackMasker](https://github.com/Cobalt-Strike/CallStackMasker) y su proyecto previo [countercept/CallStackSpoofer](https://github.com/countercept/CallStackSpoofer) · [NtDallas/Draugr](https://github.com/NtDallas/Draugr) · [Kudaes/Unwinder](https://github.com/Kudaes/Unwinder) · [Cobalt Strike — *BeaconGate y Sleepmask-VS*](https://www.cobaltstrike.com/blog) · [IBM X-Force — *Reflective call stack detections and evasions*](https://www.ibm.com/think/x-force/reflective-call-stack-detections-evasions) · [thefLink/Hunt-Sleeping-Beacons](https://github.com/thefLink/Hunt-Sleeping-Beacons).
