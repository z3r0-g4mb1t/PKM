---
tags:
  - Evasion
  - Windows
  - EDR
  - ETW
Descripción: "El sensor que no puedes tocar: eventos de memoria emitidos desde el kernel con la pila de llamadas incluida, y la barrera PPL que te impide siquiera leerlos"
Fecha de actualización: 2026-12-26
Nota previa: "[[15 - Evasión de ETW]]"
Nota siguiente: "[[17 - Scanners de firmas y YARA]]"
Area: "[[ETW y Threat Intelligence.base|ETW y Threat Intelligence]]"
---

Si hay una nota de esta área que explica por qué la evasión de endpoint se volvió difícil, es esta. <mark style="background: #ADCCFFA6;">El proveedor **`Microsoft-Windows-Threat-Intelligence`** —*ETW-TI* para los amigos— emite eventos de operaciones sensibles de memoria **desde dentro del kernel**, en el camino de ejecución del propio syscall, y los entrega a un consumidor que corre como proceso protegido</mark>. Ni el emisor ni el consumidor están en tu proceso: no hay nada que parchear.

Su GUID es `f4e1897c-bb5d-5668-f1d8-040f4d8dd344`, y el kernel lo guarda en el símbolo `nt!ThreatIntProviderGuid` — enumerarlo en la clave `Autologger` ([[14 - Event Tracing for Windows|nota 14]]) es la forma de saber si el host lo consume.

# Qué eventos emite y por qué duelen

Los eventos de ETW-TI están deliberadamente alineados con las primitivas de la inyección de código. No son «actividad general»: son **exactamente** lo que necesitas hacer para ejecutar código ajeno en un proceso.

| Evento | Operación nativa que lo dispara | Técnica que delata |
| --- | --- | --- |
| `ALLOCVM` | `NtAllocateVirtualMemory` | Reservar buffer para shellcode |
| `PROTECTVM` | `NtProtectVirtualMemory` | `RW→RX`, `RX→RWX` sobre imagen ([[05 - Unhooking y remapping de ntdll\|unhooking]], [[15 - Evasión de ETW\|parche de ETW]]) |
| `WRITEVM` | `NtWriteVirtualMemory` | Escritura en otro proceso |
| `READVM` | `NtReadVirtualMemory` | Lectura de memoria de `lsass.exe` |
| `MAPVIEW` / `UNMAPVIEW` | `NtMapViewOfSection` | Inyección por secciones, *module stomping* |
| `QUEUEUSERAPC` | `NtQueueApcThread` | Inyección por APC |
| `SETTHREADCONTEXT` | `NtSetContextThread` | *Thread hijacking*, y los **breakpoints por hardware** de [[19 - Hooking sin parches - hardware breakpoints y VEH\|la nota 19]] |
| `DRIVEROBJECT` / carga de driver | Carga de imagen en kernel | [[23 - BYOVD y kill del EDR\|BYOVD]] |

La correspondencia es casi uno a uno con la tabla de funciones enganchadas de [[04 - Function-hooking DLLs|la nota 04]]. <mark style="background: #8000E1A6;">Esa es la clave: ETW-TI recoge **el mismo dato** que el hook de userland, pero desde un sitio donde tú no llegas</mark>. Por eso «evadir el hook» dejó de significar «evadir el EDR».

# Lo que lo hace estructuralmente distinto: la pila de llamadas

Aquí está el cambio de 2023-2024 que mató una generación entera de técnicas. <mark style="background: #FFB86CA6;">Los eventos de ETW-TI no traen solo *qué* se pidió: traen la **pila de llamadas** del hilo en el momento de la petición</mark>, con los módulos resueltos. El EDR ya no se pregunta «¿se asignó memoria RWX?», sino «¿**quién** la asignó, y el camino hasta aquí tiene sentido?».

Eso habilita tres señales que no existían antes, y que Elastic documentó públicamente al implementarlas en su motor:

- **Marco no respaldado por imagen** (*unbacked*) — hay un frame en la pila que apunta a memoria que no pertenece a ningún módulo cargado desde disco: shellcode, DLL reflectiva, BOF.
- **`unbacked_rwx`** — un frame no-imagen **y además escribible**.
- **`proxy_call`** — la pila aparenta una llamada legítima pero los marcos no encajan: el síntoma del [[21 - Call-stack spoofing|spoofing de pila]].

Elastic incorporó las pilas de llamadas de kernel en su versión 8.8 y las de ETW en 8.11, con reglas explícitas como *Potential Thread Call Stack Spoofing* (8.11) y *Call Stack Spoofing via Synthetic Frames* (8.12). <mark style="background: #FF5582A6;">Traducido: desde entonces, hacer la llamada de forma sigilosa no basta — hay que **parecer** que la hizo código legítimo</mark>.

> [!info]+ Un matiz operativo que cambia el cálculo
> Elastic documenta que las pilas se capturan y procesan **en el endpoint** para detección, pero no siempre se transmiten al SIEM por su volumen. Consecuencia práctica: <mark style="background: #FFB8EBA6;">la señal te puede detectar en tiempo real y a la vez no estar disponible para el *threat hunter* a posteriori</mark>. No cuentes con que «si nadie lo miró, no pasó».
>
> Fuente: [Elastic Security Labs — *Upping the Ante: Detecting In-Memory Threats with Kernel Call Stacks*](https://www.elastic.co/security-labs/upping-the-ante-detecting-in-memory-threats-with-kernel-call-stacks) y [*Doubling Down: Detecting In-Memory Threats with Kernel ETW Call Stacks*](https://www.elastic.co/security-labs/threat-command/doubling-down-etw-callstacks).

# La barrera PPL: por qué ni siquiera puedes mirar

Consumir ETW-TI no está abierto a cualquiera. Microsoft marcó el proveedor con una restricción —no documentada— que exige que **el controlador de la sesión corra como proceso protegido de nivel antimalware**. Esa es la segunda mitad del muro.

<mark style="background: #ADCCFFA6;">**PPL** (*Protected Process Light*) es un nivel de protección que el kernel aplica a ciertos procesos: limita qué handles se pueden abrir contra ellos y qué código pueden cargar, en función de un **firmante** y un **nivel**</mark>. La jerarquía ordena quién puede tocar a quién:

| Nivel (`PS_PROTECTED_SIGNER`) | Valor típico | Quién lo usa |
| --- | --- | --- |
| `WinTcb` (*Protected*) | Máximo práctico | `csrss.exe`, `services.exe` con PP |
| `Windows` | Alto | `lsass.exe` con `RunAsPPL`, `smss.exe` |
| `Antimalware` | Medio-alto | **El servicio del EDR** y los consumidores de ETW-TI |
| `Authenticode` | Bajo | Firmantes genéricos |

Para que un proceso pueda correr como `PsProtectedSignerAntimalware`, el vendor necesita: (1) solicitar a Microsoft el permiso, (2) publicar un driver **ELAM** ([[20 - ELAM drivers|nota 20]]), y (3) firmar su binario con un certificado que lleve el EKU correspondiente. No es algo que se improvise.

> [!important]+ Las dos consecuencias que importan
> 1. **No puedes leer ETW-TI para auditar tu propia huella** con un consumidor normal. Para investigación se usa **`Sealighter-TI`**, que resuelve el problema cargando un driver propio (o abusando de la ruta PPL), y por tanto solo sirve en tu lab. Hay investigación pública —p. ej. el trabajo de Origin HQ sobre el flag de *security trace*— que describe formas de consumir proveedores restringidos sin ser antimalware-PPL; trátalo como hallazgo de investigación, no como comportamiento documentado.
> 2. **No puedes matar al agente del EDR por las bravas.** Su proceso es PPL `Antimalware`: `OpenProcess` con `PROCESS_TERMINATE` desde un administrador normal falla, porque el *object manager* recorta la máscara antes de dártela ([[10 - Object callbacks y robo de handles|nota 10]]). Esa es la razón por la que el ataque al agente se fue al kernel → [[23 - BYOVD y kill del EDR|BYOVD]] y [[32 - Tamper protection y el fin del kill del agente|protección antimanipulación]].

# Qué se puede hacer de verdad

Ordenado por lo que realmente funciona en 2026, no por lo que suena mejor:

1. **Coexistencia** — no ejecutar las operaciones que emiten los eventos. Sin `VirtualAlloc`/`VirtualProtect`/hilo nuevo no hay `ALLOCVM`/`PROTECTVM`. Es lo que persiguen **Mockingjay** (reusar una sección RWX ya existente) y las variantes *threadless* de [[25 - Inyección moderna y EDR blinding|la nota 25]].
2. **Mantener la memoria respaldada por imagen** — el *module stomping* de [[09 - Manipulación de la imagen de proceso|la nota 09]] hace que la región se clasifique como `Mapped Exe` y no como privada, desactivando la señal de *unbacked*.
3. **[[21 - Call-stack spoofing|Spoofing de pila]]** — si el evento lleva la pila, hay que construir una pila creíble. No elimina el evento: lo hace menos clasificable. Es un bypass de **clasificación**, no perceptual.
4. **Reducir el número de eventos** — una asignación grande y reutilizada genera menos ruido que cien pequeñas; `RW` y luego `RX` en vez de `RWX` directo evita la combinación más marcada.
5. **Desde el kernel** — con un driver propio se puede desregistrar el proveedor o vaciar la estructura de la sesión. Requiere [[23 - BYOVD y kill del EDR|BYOVD]] y pelearse con [[31 - Credential Guard, VBS y HVCI|HVCI]]; es la opción más cara del catálogo.

Lo que **no** funciona, por mucho que aparezca en blogs: parchear `ntdll`, tocar variables de entorno, o cualquier cosa que viva en tu espacio de direcciones. El evento ya salió del kernel antes de que tu código vuelva a ejecutarse.

> [!warning]+ El error de interpretación más caro del área
> «Mi loader evade el EDR porque usa syscalls indirectos y he parcheado ETW.» <mark style="background: #FF5582A6;">Contra un producto que consume ETW-TI, eso evade el sensor que el producto casi no usa y no toca el que sí usa</mark>. Y como el evento trae la pila, los syscalls indirectos sin [[21 - Call-stack spoofing|spoofing]] dejan un marco `ntdll!syscall → memoria no respaldada` que es precisamente lo que las reglas de 8.11 buscan. La comprobación honesta es: ¿emite mi técnica `ALLOCVM`/`PROTECTVM`/`WRITEVM`? Si la respuesta es sí, el EDR lo sabe.

Fuentes: Matt Hand, *Evading EDR* cap. 8 · [SpecterOps — *Uncovering Windows Events*](https://specterops.io/blog/2023/03/15/uncovering-windows-events/) (GUID y `ThreatIntProviderGuid`) · [Elastic Security Labs — *Upping the Ante: kernel call stacks*](https://www.elastic.co/security-labs/upping-the-ante-detecting-in-memory-threats-with-kernel-call-stacks) y [*Doubling Down: ETW call stacks*](https://www.elastic.co/security-labs/threat-command/doubling-down-etw-callstacks) · [Elastic Security Labs — *Kernel ETW is the best ETW*](https://www.elastic.co/security-labs/kernel-etw-best-etw) · [Microsoft — *Protecting anti-malware services* (ELAM / PPL)](https://learn.microsoft.com/en-us/windows/win32/services/protecting-anti-malware-services-) · [pathtofile/Sealighter (Sealighter-TI)](https://github.com/pathtofile/Sealighter) · [Origin HQ — *SecurityTrace, ETW y PPL*](https://www.originhq.com/research/securitytrace-etw-ppl).
