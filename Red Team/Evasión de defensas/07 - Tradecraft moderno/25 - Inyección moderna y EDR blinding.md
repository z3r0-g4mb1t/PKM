---
tags:
  - Evasion
  - Windows
  - EDR
  - Tradecraft
Descripción: "De la cadena clásica open-alloc-write-createthread a la inyección sin hilo y sin asignación: qué indicador elimina cada familia y por qué cegar no es desaparecer"
Fecha de actualización: 2026-12-26
Nota previa: "[[24 - Reconocimiento de defensas y perfilado del EDR]]"
Nota siguiente: "[[26 - Ejecución in-process de .NET y CLR]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

La inyección de código es el punto donde converge todo lo anterior, porque genera a la vez telemetría de **handles**, de **memoria**, de **hilos** y de **pila**. Esta nota ordena la familia por el criterio que importa: <mark style="background: #ADCCFFA6;">no «¿es nueva?», sino **qué indicador concreto elimina cada técnica**</mark>.

# La cadena clásica y su factura

```c
HANDLE h = OpenProcess(PROCESS_ALL_ACCESS, FALSE, pid);                  // (1)
LPVOID p = VirtualAllocEx(h, NULL, len, MEM_COMMIT, PAGE_EXECUTE_READWRITE); // (2)
WriteProcessMemory(h, p, shellcode, len, NULL);                          // (3)
CreateRemoteThread(h, NULL, 0, (LPTHREAD_START_ROUTINE)p, NULL, 0, NULL); // (4)
```

Cuatro líneas, y la factura completa:

| Paso | Sensores que lo registran |
| --- | --- |
| (1) `OpenProcess` | [[10 - Object callbacks y robo de handles\|Object callback]] con la máscara pedida · hook de `NtOpenProcess` |
| (2) `VirtualAllocEx` | [[16 - EtwTi y Protected Processes\|ETW-TI `ALLOCVM`]] con pila · `RWX` privado para el [[22 - Sleep obfuscation y escáneres de memoria\|escáner de memoria]] |
| (3) `WriteProcessMemory` | ETW-TI `WRITEVM` — escritura entre procesos, altísima fidelidad |
| (4) `CreateRemoteThread` | [[07 - Notificaciones de creación de proceso e hilo\|Callback de hilo]] (`Sysmon` EID 8) · ETW-TI |

<mark style="background: #FF5582A6;">Son cuatro indicadores independientes y de alta fidelidad en cuatro llamadas</mark>. Contra cualquier producto de 2026 esto es una alerta, no una técnica. Todo lo que sigue consiste en quitar indicadores de esa tabla.

# Familia A — No inyectar en otro proceso

La más eficaz y la menos vistosa: si el código corre **dentro del proceso que ya controlas**, desaparecen los pasos (1), (3) y (4) de golpe.

- **BOF** (*Beacon Object Files*) — objetos COFF en C que el agente carga y ejecuta en su propio espacio. Cero creación de proceso, cero inyección remota. Es el cambio de tradecraft que explica [[07 - Notificaciones de creación de proceso e hilo|la nota 07]].
- **PE y DLL en memoria** dentro del propio agente.
- **Tooling fuera del host** — `impacket`, `BloodHound`, todo lo que solo necesita red y credenciales, ejecutado en tu máquina a través de un túnel.

> [!warning]+ El intercambio que nadie menciona
> Los BOF **no** eliminan la telemetría del trabajo en sí: los handles, los ficheros y el tráfico siguen generándose, y ahora **se acumulan todos en un único proceso de larga vida**. Un agente que a lo largo de tres horas abre handles a LSASS, consulta LDAP, escribe en `%TEMP%` y habla por 443 es un perfil de riesgo acumulado más llamativo que cuatro procesos efímeros que hacen una cosa cada uno. Y si el BOF revienta, te llevas el agente. Es un intercambio de forma de la huella, no una reducción.

# Familia B — Inyectar sin crear un hilo

El paso (4) es el más caro de todos, y hay varias formas de no darlo.

## *Threadless injection*

En vez de crear un hilo que ejecute tu shellcode, se hace que **un hilo que ya existe en el objetivo** lo ejecute por ti. La implementación de referencia (`ThreadlessInject`, CCob, 2023) localiza una función **exportada** de una DLL cargada en el proceso remoto, escribe el shellcode en la cueva de memoria cercana y parchea el prólogo de esa función con un salto: <mark style="background: #8000E1A6;">la próxima vez que el proceso llame a esa API —cosa que hará solo, en su flujo normal— ejecuta tu código</mark>.

Elimina `CreateRemoteThread` y `QueueUserAPC` por completo. Mantiene (1) y (3), y añade una escritura sobre memoria de imagen, con lo que la señal se desplaza de «hilo nuevo» a «módulo modificado».

## *Pool party*

La investigación más elegante de la familia: **Alon Leviev (SafeBreach)** presentó en Black Hat Europe 2023 ocho variantes que abusan de los **thread pools** de Windows. Todo proceso tiene un *worker factory* y colas asociadas (cola de completado de E/S, cola de trabajo, cola de temporizadores); insertar un elemento de trabajo en esas estructuras hace que un hilo **del propio objetivo, ya existente**, ejecute el código.

No hay creación de hilo, no hay APC encolada, no hay `SetThreadContext`. En su publicación, las ocho variantes funcionaron contra los productos probados. Es el mejor ejemplo del área de que <mark style="background: #FFB86CA6;">las evasiones duraderas salen de encontrar una primitiva que el defensor no modeló, no de ofuscar una que sí modeló</mark>.

## Mecanismos de IPC legítimos

La variante de bajo perfil: `SetWindowsHookEx` (el sistema carga tu DLL en los procesos que reciben el mensaje), callbacks de ventana, COM out-of-process, RPC. Más limitados y más ruidosos de lo que parecen, pero con atribución de ejecución legítima.

# Familia C — Inyectar sin asignar memoria nueva

Ataca el paso (2) y, con él, al [[22 - Sleep obfuscation y escáneres de memoria|escáner de memoria]]:

- **Module stomping** — sobrescribir la `.text` de una DLL benigna ya cargada. La región sigue siendo `Mapped Exe`.
- **Mockingjay** — localizar una DLL que ya exponga una sección `RWX` por defecto y escribir ahí. Sin `VirtualAlloc`, sin `VirtualProtect`, sin hilo: se eliminan las tres llamadas más vigiladas.
- **Phantom DLL hollowing** — sección transaccionada respaldada por una DLL firmada que diverge en memoria.

Las tres están desarrolladas en [[09 - Manipulación de la imagen de proceso|la nota 09]]; aquí importa su lugar en la taxonomía: son las únicas que apagan el indicador de memoria no respaldada.

# Familia D — Que lo cargue el propio sistema

**DLL sideloading**: colocar una DLL con el nombre que un binario firmado busca, en una ruta que precede a la legítima. El proceso resultante es genuino, firmado, con padre correcto y memoria respaldada por imagen — y carga tu código porque el *loader* de Windows se lo dice. El coste es que requiere escritura en disco y que el patrón *«binario firmado en ruta no estándar cargando una DLL sin firmar»* es una detección madura (el [[11 - Image-load y registro - KAPC injection|image-load callback]] trae `ImageSignatureLevel`). **DLL proxying** —reexportar las funciones originales hacia la DLL real— evita romper la aplicación anfitriona.

# La tabla que hay que tener en la cabeza

| Técnica | Quita handle | Quita `ALLOCVM` | Quita `WRITEVM` | Quita hilo nuevo | Quita *unbacked* |
| --- | --- | --- | --- | --- | --- |
| Cadena clásica | — | — | — | — | — |
| BOF / in-process | ✅ | — | ✅ | ✅ | — |
| Threadless injection | — | — | — | ✅ | ✅ |
| Pool party | — | — | — | ✅ | — |
| Module stomping | — | ✅ | — | — | ✅ |
| Mockingjay | — | ✅ | ✅ | ✅ | ✅ |
| DLL sideloading | ✅ | ✅ | ✅ | ✅ | ✅ |

Ninguna fila está llena de ✅ sin contrapartida: `sideloading` paga con disco y firma, `Mockingjay` depende de encontrar la DLL adecuada en el objetivo, `pool party` exige handle al proceso. <mark style="background: #ADCCFFA6;">La elección correcta depende de qué sensor tiene el cliente, que es justo lo que resuelve [[24 - Reconocimiento de defensas y perfilado del EDR|el perfilado]]</mark>.

# *EDR blinding*: qué es y qué no es

Qué medida aplicar en cada fase, y contra qué sensor, en [[37 - Playbook de la evasión de endpoint]].

Se llama así al conjunto de medidas que un *loader* aplica al arrancar para reducir la visibilidad del agente sobre su propio proceso. La lista canónica de 2026:

1. [[06 - Syscalls directos e indirectos|Syscalls indirectos]] con SSN resuelto en runtime.
2. [[21 - Call-stack spoofing|Spoofing de pila]] en las llamadas sensibles.
3. [[19 - Hooking sin parches - hardware breakpoints y VEH|Patchless]] para AMSI y ETW de userland.
4. Memoria respaldada por imagen y [[22 - Sleep obfuscation y escáneres de memoria|enmascaramiento en reposo]].
5. Nada de `fork&run`: ejecución in-process.

> [!danger]+ «Blinding» es un nombre engañoso
> <mark style="background: #FF5582A6;">Ninguna de esas cinco medidas toca el kernel, ETW-TI, el minifilter, el filtro de red ni el backend del vendor</mark>. Lo que ciegan es la visibilidad **de userland sobre tu proceso**, que en un producto moderno es la parte menos importante del conjunto. Un loader que aplica las cinco y a continuación abre un handle a `lsass.exe` genera exactamente la misma alerta que uno que no aplica ninguna.
>
> El término correcto para lo que consiguen es **reducción de huella**, no ceguera. Y la pregunta que lo valida no es «¿qué he evadido?» sino la de [[24 - Reconocimiento de defensas y perfilado del EDR|el paso 4 del perfilado]]: ¿se ejecutó **y** no alertó?

Fuentes: Matt Hand, *Evading EDR* caps. 3 y 7 · [SafeBreach — *The Pool Party You Will Never Forget* (Black Hat Europe 2023)](https://www.safebreach.com/blog/process-injection-using-windows-thread-pools/) · [CCob/ThreadlessInject](https://github.com/CCob/ThreadlessInject) · [Security Joes — *Process Mockingjay*](https://www.securityjoes.com/post/process-mockingjay-echoing-rwx-in-userland-to-achieve-code-execution) · [Forrest Orr — *Masking Malicious Memory Artifacts*](https://www.forrest-orr.net/post/masking-malicious-memory-artifacts-part-i-phantom-dll-hollowing) · [Microsoft — `SetWindowsHookEx`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowshookexw) · [Elastic Security Labs — *Doubling Down: ETW call stacks*](https://www.elastic.co/security-labs/threat-command/doubling-down-etw-callstacks) · [Cobalt Strike — *Beacon Object Files*](https://hstechdocs.helpsystems.com/manuals/cobaltstrike/current/userguide/content/topics/beacon-object-files_main.htm).
