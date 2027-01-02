---
tags:
  - Evasion
  - Windows
  - EDR
  - Pentesting/Enumeracion
Descripción: "Pasar del inventario al mapa: medir sensor a sensor qué recoge realmente un producto concreto, con qué código y qué se puede preguntar sin disparar nada"
Fecha de actualización: 2026-12-26
Nota previa: "[[23 - BYOVD y kill del EDR]]"
Nota siguiente: "[[25 - Inyección moderna y EDR blinding]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

[[04 - Enumerar las defensas del objetivo|La nota 04]] responde *qué producto hay y qué políticas tiene*. Esta responde la pregunta cara: <mark style="background: #ADCCFFA6;">**qué recoge ese producto, sensor a sensor**</mark> — qué funciones engancha, qué callbacks registra, qué proveedores ETW consume, dónde vive su lógica de detección. Es la diferencia entre saber que hay un EDR y saber de qué es ciego.

Casi todo esto se hace **en tu lab, antes del engagement**, no en el host del cliente. Ese es el punto operativo central de la nota: el perfilado profundo es trabajo de preparación; durante la operación solo se ejecutan las tres o cuatro consultas que son baratas.

# El mapa de visibilidad: qué hay que rellenar

El entregable del perfilado es una matriz. Esta es la plantilla:

| Sensor | ¿Presente? | Cómo se comprueba | Consecuencia para el tradecraft |
| --- | --- | --- | --- |
| Hooking de userland | ¿Qué funciones? | Escaneo de prólogos en `ntdll` | Si no hay, [[05 - Unhooking y remapping de ntdll\|unhooking]] y [[06 - Syscalls directos e indirectos\|syscalls]] sobran |
| Callbacks de proceso/hilo/imagen | ¿Qué drivers? | Arrays `nt!Psp*NotifyRoutine` | Define si el `fork&run` es viable |
| Object callbacks | ¿Registra duplicado? | `CallbackList` de `PsProcessType` | Decide el acceso a LSASS |
| Callbacks de registro | ¿Qué claves/operaciones? | Ingeniería inversa del driver | Hueco de persistencia |
| Minifilter | ¿Qué altitud? ¿Qué `IRP_MJ_*`? | `fltmc filters` / `fltmc instances` | Qué puedes escribir en disco |
| Filtro de red (WFP) | ¿Qué capas? | `netsh wfp show state` | Qué canal de salida usar |
| Consumo de ETW | ¿Qué proveedores? | Claves de `Autologger` | Si .NET/PowerShell están vigilados |
| **ETW-TI** | ¿Sí o no? | GUID `f4e1897c-…` en `Autologger` | La frontera: con él, medio área no sirve |
| AMSI | ¿Qué proveedores? | `HKLM\SOFTWARE\Microsoft\AMSI\Providers` | Si los scripts pasan |
| Escáner de memoria | ¿Periódico? ¿Disparado? | Medición en lab | Si hace falta [[22 - Sleep obfuscation y escáneres de memoria\|cifrado en reposo]] |

<mark style="background: #FF5582A6;">La fila que más decide es la de ETW-TI</mark>: si el producto lo consume, las técnicas de userland de las notas 05, 06, 15 y 18 dejan de ser suficientes y hace falta todo el combo de [[21 - Call-stack spoofing|la nota 21]].

# Enumerar los hooks: el código que lo resuelve

Es la comprobación más rentable que puedes hacer **desde dentro del proceso**, sin privilegios y sin tocar nada. Todas las funciones `Nt*` de `ntdll` sin modificar empiezan por el mismo `syscall stub`; cualquier divergencia es un hook:

```c
// Recorre el EAT de ntdll y marca las Nt* cuyo prólogo no es el stub canónico.
// Se resuelve la dirección a mano: GetProcAddress es, él mismo, enganchable.
BYTE* base = (BYTE*)GetModuleHandleA("ntdll.dll");
PIMAGE_NT_HEADERS nth = (PIMAGE_NT_HEADERS)(base + ((PIMAGE_DOS_HEADER)base)->e_lfanew);
IMAGE_DATA_DIRECTORY dir = nth->OptionalHeader
        .DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
PIMAGE_EXPORT_DIRECTORY ed = (PIMAGE_EXPORT_DIRECTORY)(base + dir.VirtualAddress);

DWORD* names = (DWORD*)(base + ed->AddressOfNames);
DWORD* funcs = (DWORD*)(base + ed->AddressOfFunctions);
WORD*  ords  = (WORD*) (base + ed->AddressOfNameOrdinals);

for (DWORD i = 0; i < ed->NumberOfNames; i++) {
    char* fn = (char*)(base + names[i]);
    if (fn[0] != 'N' || fn[1] != 't') continue;              // solo Nt*

    DWORD rva = funcs[ords[i]];
    // Export reenviado (apunta dentro del propio directorio): no es código, se salta
    if (rva >= dir.VirtualAddress && rva < dir.VirtualAddress + dir.Size) continue;
    BYTE* f = base + rva;

    // Stub canónico: 4C 8B D1  B8 <SSN:4>   (mov r10,rcx ; mov eax,SSN)
    if (f[0] == 0x4C && f[1] == 0x8B && f[2] == 0xD1 && f[3] == 0xB8) continue;

    printf("[?] %-40s  %02X %02X %02X %02X\n", fn, f[0], f[1], f[2], f[3]);
}
```

El resultado es la **lista de funciones vigiladas** del producto. Los primeros bytes dicen de qué tipo de hook se trata:

| Bytes | Instrucción | Qué es |
| --- | --- | --- |
| `E9 xx xx xx xx` | `jmp rel32` | *Detour* clásico a la DLL del vendor — el caso típico |
| `FF 25 xx xx xx xx` | `jmp [rip+disp]` | Salto indirecto a través de un puntero |
| `68 … C3` | `push imm32 ; ret` | Variante para no usar `jmp` |
| `CC` | `int3` | Breakpoint software (depuración, o un hook poco sutil) |
| `49 BA … FF E2` | `mov r10, imm64 ; jmp r10` | Salto absoluto de 64 bits |

> [!warning]+ Dos trampas de medición que producen falsos positivos
> 1. **No todo lo que empieza por `Nt` es un syscall stub.** `ntdll` exporta funciones como `NtdllDefWindowProc_A`/`_W` o `NtGetTickCount` que <mark style="background: #FFB8EBA6;">nunca tuvieron el prólogo `4C 8B D1 B8`</mark> porque no entran al kernel. Si las cuentas como enganchadas, concluirás que hay hooking donde no lo hay. Fíltralas por lista conocida, o —mejor— valida que el `SSN` leído del `B8` es coherente con el orden del resto de stubs: en una `ntdll` limpia los SSN son **monótonos crecientes** con la dirección de la función, y esa propiedad es la base de `Halo's Gate`.
> 2. **`GetProcAddress` puede estar enganchado**, igual que todo lo demás. Por eso el snippet resuelve direcciones a mano desde el EAT; si usas la API, el producto puede devolverte la dirección de un *trampolín* limpio y no verás nada.

Comparando esa lista con la tabla función→técnica de [[04 - Function-hooking DLLs|la nota 04]] sabes <mark style="background: #FF5582A6;">**qué estás a punto de disparar antes de disparar nada**</mark>. Es, con diferencia, la comprobación con mejor relación valor/riesgo de toda el área.

> [!info]+ Hazlo desde el proceso correcto
> Muchos productos enganchan de forma distinta según el proceso: más agresivo en `powershell.exe`, `winword.exe` o `rundll32.exe` que en un binario anodino. <mark style="background: #FFB8EBA6;">Enumerar los hooks en `notepad.exe` y concluir que «no hay hooking» es un error de medición</mark>. Repite el escaneo en los anfitriones que vayas a usar.

# Enumerar los sensores de kernel

Esto sí necesita lab (kernel debugger) o una primitiva de lectura de kernel. Las recetas están repartidas por el área y las reúno aquí:

```text
kd> dx ((void**[0x40])&nt!PspCreateProcessNotifyRoutine).Where(a => a != 0)
      .Select(a => @$getsym(@$getCallbackRoutine(a).Function))      ; procesos  (nota 07)

kd> dx ((void**[0x40])&nt!PspLoadImageNotifyRoutine).Where(a => a != 0)
      .Select(a => @$getsym(@$getCallbackRoutine(a).Function))      ; imágenes  (nota 11)

kd> !list -x ".if (poi(@$extret+0x28) != 0) { lmDva (poi(@$extret+0x28)); }"
      (poi(nt!PsProcessType)+0xc8)                                   ; handles   (nota 10)
```

> [!warning]+ Los offsets son por build
> `+0xc8` para `CallbackList` y `+0x28` para `PreOperation` son válidos para builds concretas y **cambian**. Resuélvelos con símbolos (`dt nt!_OBJECT_TYPE`) en la build exacta que vas a perfilar en vez de copiarlos. Es el mismo problema que hace que `EDRSandblast` necesite una base de datos de offsets por versión de `ntoskrnl`.

# Medir, que es lo que de verdad vale

Enumerar sensores dice *quién mira*. Medir dice *qué ve*. El procedimiento:

1. **Monta el lab lo más parecido posible al cliente**: misma versión de Windows, mismo producto y —si puedes obtenerla— misma política. Un *trial* del producto suele bastar para el 80 % del trabajo.
2. **Instrumenta el host**: Sysmon con una configuración completa, una sesión ETW con los proveedores de [[14 - Event Tracing for Windows|la nota 14]], y `Sealighter-TI` si vas a medir ETW-TI.
3. **Ejecuta la técnica aislada**, una por una, no el ataque completo. Si lanzas la cadena entera no sabrás qué paso disparó.
4. **Clasifica el resultado en tres cubos**, y esta es la distinción que [[03 - Tipos de bypass y la cadena de evasión|la nota 03]] exige: *(a)* no se ejecutó (bloqueo), *(b)* se ejecutó y alertó, *(c)* se ejecutó y no alertó. Solo (c) es evasión.
5. **Repite con variantes** hasta encontrar qué parámetro concreto cruza el umbral.

> [!important]+ El atajo público: ATT&CK Evaluations
> Si no puedes montar el lab, **MITRE Engenuity ATT&CK Evaluations** es la mejor referencia pública de qué detecta cada producto comercial, técnica por técnica, con el detalle de si fue detección, alerta o bloqueo. No sustituye a medir, pero orienta: te dice si el producto que tienes delante es históricamente fuerte en credenciales y flojo en movimiento lateral, o al revés. Y **Atomic Red Team** te da los *atomics* ya escritos para el paso 3.

# Qué se puede preguntar durante la operación

Dónde cae este perfilado dentro del procedimiento: [[37 - Playbook de la evasión de endpoint]].

El perfilado completo es de lab. En el host del cliente, el criterio es el coste de la consulta:

| Consulta | Coste | Veredicto |
| --- | --- | --- |
| Servicios, procesos, drivers registrados | Ruido de fondo | **Hazla** |
| Proveedores AMSI, claves de `Autologger`, reglas ASR por política | Lectura de registro ordinaria | **Hazla** |
| Escaneo de prólogos en tu propia `ntdll` | Lectura de tu propia memoria | **Hazla** |
| `fltmc filters`, `netsh wfp show state` | Binario LOLBin + elevación | Con cuidado, justificada |
| `Get-MpPreference`, `Get-MpComputerStatus` | Módulo de Defender, vigilado | Solo si lo necesitas |
| Intentar cargar un driver para leer kernel | [[23 - BYOVD y kill del EDR\|BYOVD]] | **No**, salvo objetivo declarado |

<mark style="background: #8000E1A6;">La regla: durante la operación se confirma lo que ya sabías del lab, no se investiga desde cero</mark>. Investigar en el objetivo es como hacer la bisección de firmas con la nube encendida — funciona y te quema.

# El perfilado es entregable

Cierro con lo mismo que [[04 - Enumerar las defensas del objetivo|la nota 04]], porque es lo que más valor tiene para el cliente y lo que más se olvida: la matriz de visibilidad de arriba, rellenada para su entorno, **es un hallazgo**. «Vuestro producto no registra duplicado de handles», «ETW-TI no está en el autologger», «el minifilter no tiene instancia en el volumen D:», «la regla ASR de LSASS está en auditoría» — cada fila es una recomendación concreta y verificable, y es la clase de resultado que justifica un red team frente a un pentest de checklist. Redacción en [[06 - Cómo redactar un hallazgo]].

Fuentes: Matt Hand, *Evading EDR* caps. 1–11 · [MITRE Engenuity — *ATT&CK Evaluations*](https://attackevals.mitre-engenuity.org/) · [redcanaryco/atomic-red-team](https://github.com/redcanaryco/atomic-red-team) · [Microsoft — *Filter Manager concepts*](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/filter-manager-concepts) · [Microsoft — `netsh wfp`](https://learn.microsoft.com/en-us/windows/win32/fwp/wfp-diagnostics) · [wavestone-cdt/EDRSandblast](https://github.com/wavestone-cdt/EDRSandblast) (base de datos de offsets por build) · [PwnDexter/SharpEDRChecker](https://github.com/PwnDexter/SharpEDRChecker) · [pathtofile/Sealighter](https://github.com/pathtofile/Sealighter) · [forrest-orr/moneta](https://github.com/forrest-orr/moneta).
