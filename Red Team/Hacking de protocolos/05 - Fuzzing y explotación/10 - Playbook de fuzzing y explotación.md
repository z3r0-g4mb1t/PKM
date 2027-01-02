---
tags:
  - Fuzzing
  - Corrupcion-Memoria
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de corpus a hallazgo: reparar el framing antes de fuzzear, triar con sanitizers y saber cuándo el control de $pc ya basta"
Fecha de actualización: 2027-01-02
Nota previa: "[[09 - Arsenal de fuzzing y explotación]]"
Nota siguiente:
Area: "[[Fuzzing y explotación.base|Fuzzing y explotación]]"
---

El bucle de este área es corto de enunciar —corpus, fuzzear, minimizar, triar, valorar— y largo de ejecutar bien. <mark style="background: #ADCCFFA6;">Los tres puntos donde se pierde el tiempo son siempre los mismos</mark>: un arnés que mide el validador en vez del parser, un directorio con miles de caídas sin deduplicar, y un exploit que se intenta desarrollar cuando la PoC ya era suficiente para reportar. Esto es el procedimiento con esos tres puntos señalizados.

> [!important]+ Las tres reglas de este procedimiento
> **1 · Si no reparas el framing, estás midiendo el validador.** Con longitud y checksum en el protocolo, un arnés que pasa la entrada cruda hace que **cada caso muera en la comprobación de integridad**. <mark style="background: #FF5582A6;">Puedes estar días al máximo sin que un solo caso pase de la primera comprobación</mark>, y concluir que «el fuzzing no funciona aquí».
>
> **2 · El crash está lejos del bug, así que los sanitizers no son un lujo.** Abortan en el instante exacto, con fichero, línea y —en un *use-after-free*— la pila del `free` original. Y hacen algo que el fuzzer solo no puede: <mark style="background: #8000E1A6;">**detectan errores que no producen ningún crash**</mark>. Un desbordamiento de 4 bytes sobre heap no rompe nada visible y se queda ahí para siempre.
>
> **3 · Piensa en datos antes que en código.** DEP, ASLR, canarios, CET y PAC protegen el **flujo de control**, no la **integridad de los datos**: ninguno impide poner un `is_admin` a 1. Cuatro bytes, sin shellcode, sin ROP, sin pelearse con ASLR.

```mermaid
flowchart TD
    A["Corpus del tráfico real:<br/>un mensaje por fichero,<br/>un comando por semilla"] --> B["afl-cmin + afl-tmin<br/>+ diccionario de fronteras"]
    B --> C{"¿Tienes<br/>el código fuente?"}
    C -->|"Sí"| D["Arnés persistente:<br/>el fuzzer controla el CUERPO,<br/>el marco lo generas tú"]
    C -->|"No, binario"| E{"¿Una conexión<br/>y sin estado?"}
    E -->|"Sí"| F["libdesock: sockets a stdin<br/>→ AFL++ a toda velocidad"]
    E -->|"No, handshake largo"| G["AFLNet / StateAFL<br/>o boofuzz con gramática"]
    D --> H["Compilar con<br/>ASan + UBSan"]
    F --> H
    G --> I["Por la red: decenas<br/>de ejec/s, y tumba el servicio"]
    H --> J{"¿Sube cov?"}
    J -->|"No"| K["Faltan comandos en el corpus,<br/>o estás fuzzeando el validador"]
    J -->|"Sí"| L["Caídas → deduplicar por<br/>stack hash → afl-tmin"]
    I --> L
    L --> M["Triaje: ¿$pc controlado?<br/>¿escritura controlada?<br/>¿mov rax,[rax] + call rax?"]
    M --> N["checksec: ¿qué mitigaciones<br/>hay realmente?"]
    N --> O{"¿El alcance pide<br/>demostrar ejecución?"}
    O -->|"No"| P["PoC de control de $pc<br/>+ CWE + causa raíz<br/>→ CRÍTICO. FIN"]
    O -->|"Sí"| Q{"¿Qué dato,<br/>si lo cambio,<br/>me da lo que busco?"}
    Q -->|"Existe"| R["Data-only: flag de privilegio,<br/>longitud, descriptor"]
    Q -->|"No"| S["Fuga para ASLR → ROP<br/>→ mprotect o execve"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `exec/s` por debajo de 1.000 con arnés en proceso | Algo va mal en el arnés | Quita la red, usa modo persistente. Por la red son decenas por segundo; desocketizado, decenas de miles |
| `cov` estancado pese a millones de ejecuciones | Las semillas no llegan a código nuevo | Faltan comandos en el corpus o valores en el diccionario — <mark style="background: #FFB86CA6;">o estás fuzzeando el validador</mark> |
| Muchas ejecuciones y **ninguna ruta nueva** | La firma de la regla 1 | Revisa que el arnés recalcule longitud y checksum alrededor de la entrada del fuzzer |
| Decenas de ficheros de 0 bytes en el corpus | `tshark` emite una línea vacía por cada paquete sin carga (los ACK puros) | El `grep -v '^$'` no es opcional al extraer semillas |
| Pusiste `if (datos[0] != 0x03) return 0;` en el arnés | Filtrado por estructura | <mark style="background: #FF5582A6;">Reduce el espacio explorable a una fracción</mark>. Acotar el tamaño para no reservar gigabytes está bien; filtrar contenido, no. Guárdate de tus propios desbordamientos, no del fuzzer |
| El arnés consume RAM hasta agotarla | Fuga en cada ejecución, acumulada por ASan | El `free()` del buffer que construyes es obligatorio en modo persistente |
| Las caídas no reproducen al volver a lanzarlas | Estado global entre ejecuciones | El modo persistente no reinicia el proceso: si el parser deja estado, un caso contamina el siguiente |
| ASan sale con código 1 y AFL++ no cuenta la caída | Falta `abort_on_error=1` | Sin `SIGABRT`, **el fuzzer no registra el hallazgo**. Y sin `symbolize=1` + `llvm-symbolizer` verás direcciones en vez de líneas |
| UBSan avisa y el programa continúa | Es su comportamiento por defecto | `-fno-sanitize-recover=all`, o el fuzzer no ve nada |
| Compilaste con ASan **y** MSan | Usan el mismo mecanismo de sombra | No combinan. ASan+UBSan sí; TSan con ASan tampoco |
| `libdesock` funciona pero el protocolo exige autenticarse | Solo sirve para **una** conexión y sin estado entre conexiones | Prefija la secuencia de autenticación en cada caso, o pasa a AFLNet |
| 4.000 ficheros en `crashes/` | Probablemente **tres bugs** repetidos mil veces | Deduplica por el *stack hash* de ASan antes de abrir un depurador. Un directorio sin triar no es un hallazgo, es ruido |
| El servidor «funciona bien» mientras el fuzzer reporta caídas | Modelo `fork()` por conexión: <mark style="background: #8000E1A6;">el crash está en el hijo</mark> | `set follow-fork-mode child` en gdb, `.childdbg 1` en cdb. En lldb **no hay opción**: otra instancia con `process attach --waitfor`. Si se te olvida, pierdes una tarde |
| `$pc` = `0x4141414141414141` y `bt` dice *corrupt stack* | Control directo del flujo… y has destruido el contexto | Busca por debajo de la zona corrupta una dirección de retorno superviviente, o repite con patrón cíclico para el desplazamiento exacto |
| `mov (%rax),%rax` seguido de `call *%rax`, con `RAX` lleno de tu patrón | <mark style="background: #FFB8EBA6;">La firma inconfundible de una llamada a función virtual</mark> | Corrupción de heap sobre un objeto C++. Y aquí la pila **sobrevive**: `bt` te señala directamente la función a revisar |
| `MALLOC_PERTURB_=42` convierte un silencio en una caída sobre `0xdbdbdbdb` | glibc rellena la memoria liberada con un patrón | El apaño de coste cero cuando no puedes recompilar con ASan. `MALLOC_CHECK_=3` añade consistencia del heap |
| Desreferencia de `0x0` | Normalmente **solo DoS** en sistemas modernos | No lo reportes como RCE. Igual que división por cero, aserción y agotamiento de pila por recursión |
| `!exploitable` dice *probably not exploitable* sobre un UAF | Las herramientas de clasificación se equivocan **en ambos sentidos** | Sirven para priorizar, no para concluir. Un «probably not» sobre un UAF ha resultado ser RCE más de una vez |
| `checksec` devuelve `No canary` + `No PIE` | Cualquier desbordamiento en ese binario es explotable con esfuerzo mínimo | <mark style="background: #FF5582A6;">Es un hallazgo reportable por sí mismo</mark>, aunque no encuentres ninguna vulnerabilidad: la recomendación son banderas del compilador, barata y de alto valor |
| `readelf -n` muestra `IBT, SHSTK` | El binario está compilado con CET | Pero en Linux **glibc decidió no activar el shadow stack por defecto**: hay que pedirlo con `GLIBC_TUNABLES`. Disponible ≠ activo: compruébalo, no lo asumas |
| El desbordamiento llega por `strcpy` | `\x00` corta la copia | Y en x86-64 las direcciones de usuario son tipo `0x00007fff…`, **con dos bytes nulos arriba**: es de las razones por las que 64 bits es más incómodo |
| El servidor hace `fork()` **sin `exec`** | Todos los hijos comparten el mapa de memoria **y el canario** | Fuerza bruta byte a byte: 256 intentos por byte, cada fallo mata al hijo y el padre acepta otra conexión. Es BROP: <mark style="background: #8000E1A6;">un modelo de concurrencia elegido por rendimiento derrota ASLR sin ninguna fuga</mark> |
| Tienes una escritura de **un solo byte** | ASLR aleatoriza a granularidad de página | Los 12 bits bajos no cambian: una sobrescritura parcial mueve el puntero dentro de la misma página **sin conocer la base** |
| Tienes una escritura de valor **fijo** (típicamente cero) | Sigue sirviendo | Poner a cero un contador, un límite, una longitud o una bandera de comprobación |
| El objetivo era `__malloc_hook` o `atexit` | Eliminados de glibc ≥ 2.34 | Igual que la GOT con RELRO completo. Lo que queda vivo son **los punteros de la propia aplicación**: manejadores por comando, callbacks, tablas de despacho |
| `system()` casca con `RSP` desalineado | Algunas versiones exigen alineamiento a 16 bytes | Intercala un gadget `ret` suelto. Se ve en `rop.dump()` antes de disparar |
| El bug no está en la pila (heap, UAF) | Tu control está en otra región | Hace falta un ***stack pivot***: un gadget que traiga `RSP` a la memoria que sí controlas |
| El objetivo es firmware, industrial o médico | Sin ASLR, sin DEP, sin canarios, toolchain de hace ocho años | <mark style="background: #FFB86CA6;">Ahí el shellcode en la pila sigue funcionando tal cual</mark>, con las restricciones de bytes como única complicación real. Y es justo donde viven los protocolos propietarios |
| Usaste `-e x86/shikata_ga_nai` esperando evadir el antivirus | Los codificadores eliminan **bytes prohibidos**, no detección | El *stub* de decodificación es la firma, y lleva más de una década catalogado |
| ASan aborta pero el binario de producción no se cae | ASan detecta cosas que en el binario real no causan caída ni son explotables | **Verifica sin sanitizer** antes de reportar: ahí vuelve el depurador |

> [!danger]+ Control de alcance
> Un fuzzer manda miles de mensajes malformados por segundo: <mark style="background: #FF5582A6;">satura el servicio, llena logs y dispara alertas aunque no encuentre nada</mark>. Nunca contra producción sin autorización explícita, ventana pactada y contacto disponible — y lo razonable casi nunca es fuzzear producción, sino **montar una réplica en tu laboratorio**, que además te deja instrumentarla con sanitizers y multiplica la tasa de detección. Dos cautelas más que la gente aprende a la mala: hacer la bisección y las pruebas en una VM **aislada**, y recordar que `gflags +hpa` en Windows consume al menos una página por reserva, así que un servicio que reserve mucho se queda sin memoria — es modo de depuración, y se desactiva al terminar (`-hpa`).

# Fase 0 · El corpus decide más que la herramienta

<mark style="background: #ADCCFFA6;">Un fuzzer bien montado con un corpus mediocre encuentra menos que un fuzzer sencillo con un corpus bueno</mark>. Las cuatro reglas: las semillas **salen del tráfico real** y cada comando del protocolo tiene al menos una; **un mensaje por fichero**, no la sesión entera, para que el fuzzer mute unidades con sentido; **pequeñas**, porque el tiempo de ejecución crece con el tamaño; y **sin duplicados por cobertura**, que es lo que resuelven `afl-cmin` (reduce el conjunto) y `afl-tmin` (recorta cada fichero).

Y el diccionario, que no es opcional: un mutador aleatorio **nunca** va a inventar un número mágico de cuatro caracteres ni generar `0x40000001` en la posición correcta. Los valores frontera de los errores de enteros van **todos** ahí: `0`, `1`, `0x7F`, `0x80`, `0xFF`, `0x7FFF`, `0x8000`, `0xFFFF`, `0x7FFFFFFF`, `0x80000000`, `0xFFFFFFFF` y el clásico `0x40000001`.

# Fase 1 · El arnés, en tres niveles

Cuanto más cerca del código objetivo, mejor. Y la elección es por lo que tienes, no por gusto:

| Nivel | Cuándo | Velocidad |
| - | - | - |
| **1 · Persistente en proceso** (libFuzzer / AFL++) | Con fuente, aislando la función de parseo | Decenas de miles ejec/s |
| **2 · Servidor desocketizado** (`libdesock`) | Sin fuente, una conexión, sin estado | Velocidad de fichero contra un binario de red |
| **3 · Por la red con estado** (`boofuzz`, AFLNet) | Cuando no queda otra: handshake largo, respuestas que importan | Decenas de ejec/s |

El nivel 1 tiene **una** sutileza y es la de la regla 1: el fuzzer controla el **cuerpo**, y el marco —longitud y checksum— lo construyes tú alrededor, siempre válido. Con el arnés ingenuo estarías midiendo la robustez del validador de checksum; con este, la del parser de verdad.

El nivel 2 es el truco que más rinde del área: `LD_PRELOAD` intercepta `socket`/`bind`/`accept` y hace que el servidor lea de `stdin`, así que AFL++ corre en modo persistente a toda velocidad, sin pila de red de por medio.

# Fase 2 · Qué se fuzzea, por rentabilidad

1. **Campos de longitud** — la fuente número uno de corrupción.
2. **Campos de tag o comando** — barrido **completo** del rango, no aleatorio.
3. **Cadenas** — muy largas, sin terminador, con NUL embebido, con Unicode raro.
4. **Contadores y números de elementos** — desbordamientos de enteros.
5. **Estructuras anidadas** — profundidad extrema, agotamiento de pila.
6. **Bloques comprimidos o cifrados** — bombas de expansión.
7. **Orden de los mensajes** — el comando 5 antes de autenticarse, dos handshakes seguidos, cerrar a mitad de mensaje.

<mark style="background: #8000E1A6;">El punto 7 es donde el fuzzing de protocolo se separa del de ficheros</mark>, y donde salen los fallos de máquina de estados. Un fuzzer de ficheros no lo explora nunca, porque para él un caso de prueba es un mensaje y no una secuencia.

# Fase 3 · De 4.000 caídas a un hallazgo

Los dos pasos que la gente se salta son exactamente los que dan valor: **minimizar** y **triar**. Un caso de 4 KB no dice nada; el mismo reducido a 12 bytes te enseña el bug directamente.

La lectura de la caída se reduce a dos patrones, y conviene conocer la diferencia práctica entre ellos: <mark style="background: #FFB8EBA6;">la corrupción de **pila** te da control inmediato pero destruye el contexto; la de **heap** conserva el contexto pero exige más trabajo para llegar a ejecutar</mark>. En la primera, `$pc` son tus bytes y `bt` no reconstruye nada. En la segunda, `$pc` está en una función legítima, el registro desreferenciado lleva tu patrón, y `bt` te da el camino completo hasta el parser.

Para estimar explotabilidad sin análisis completo, el orden es: `$pc` con datos controlados → probablemente RCE · escritura en dirección controlada → normalmente explotable · `call`/`jmp` sobre registro controlado → alta probabilidad · lectura de dirección controlada → fuga, y con suerte derrota ASLR · escritura cerca del búfer sin control de dirección → depende de qué haya al lado · desreferencia de `NULL` → DoS.

# Fase 4 · Cuándo parar, que es la decisión que importa

> [!important]+ En un pentest, la PoC no es el exploit
> Salvo que el alcance pida demostrar impacto con ejecución, <mark style="background: #FF5582A6;">**una prueba de concepto que demuestre control del puntero de instrucción es suficiente** para reportar la vulnerabilidad como crítica</mark>. Desarrollar un exploit fiable con evasión de todas las mitigaciones es trabajo de días —o de semanas en heap con ASLR, y dependiente de la versión exacta del binario, del *allocator* y del estado del proceso— y casi nunca está en el alcance. Documenta el control de `$pc`, las mitigaciones presentes o ausentes, y deja la valoración argumentada.

Si el alcance sí pide impacto, la primera pregunta no es «¿cómo monto la cadena ROP?» sino **«¿qué datos hay en el proceso que, cambiados, me den lo que busco?»**. Es el error de enfoque más común del área: en cuanto aparece una primitiva de escritura, la gente va directa a ROP y shellcode. La vía de datos es más rápida, más fiable, sobrevive a las mitigaciones y es mucho más fácil de convertir en una PoC limpia.

Los objetivos de datos que funcionan en un servicio de red: bandera de privilegio (`is_admin`, `uid`) · bandera de autenticación · longitud o límite de un búfer, que convierte el bug en fuga de información · puntero a la configuración · y el más elegante, **el descriptor de fichero de la estructura de sesión**: cambiarlo por el de un fichero abierto hace que la respuesta del servidor se escriba en el fichero en vez de en la red — escritura de fichero sin salir del protocolo.

Y si hace falta flujo de control, la cadena en 2026 es siempre la misma: **fuga para derrotar ASLR → ROP con gadgets del binario o de las librerías ya cargadas → `mprotect` para hacer ejecutable una región, o directamente `system`/`execve`**. Saltar a la pila no funciona en ningún sistema moderno.

## Límites de alcance

Este playbook cubre la corrupción de memoria encontrada por fuzzing. Lo que el fuzzing **no** encuentra —fallos de lógica, de autorización y de autenticación— se prueba de forma dirigida, en [[08 - Fallos de autenticación y autorización en protocolos]]. El análisis previo que te da la gramática y las primitivas de reserva está en [[05 - Del hex dump a la estructura del protocolo]] y [[06 - Identificación de estructuras con Kaitai Struct]]; la capa de parseo que amortiza el *framing*, en [[07 - Modificar el protocolo en vuelo]]. El catálogo de clases de vulnerabilidad al que se mapea cada hallazgo está en [[00 - Clases de vulnerabilidad en un servicio de red]].

# Criterio de abandono

1. **`cov` no sube y `exec/s` es alto.** No sigas horas: estás fuzzeando el validador o te faltan comandos en el corpus. Arregla el arnés, no la duración.
2. **Solo tienes el binario y el protocolo tiene handshake largo.** `libdesock` no aplica. Valora si el coste de AFLNet compensa frente a `boofuzz` con gramática.
3. **Solo hay desreferencias de `NULL`, aserciones y recursión.** Es DoS. Repórtalo como tal y no inviertas en explotabilidad.
4. **ASan aborta pero el binario real no.** Verifica antes de reportar: puede no ser explotable ni causar caída en producción.
5. **El alcance no pide demostrar ejecución.** Para en el control de `$pc`. Es el criterio que más tiempo ahorra de todo el área.
6. **`checksec` muestra el binario endurecido y no tienes fuga.** Sin derrotar ASLR no hay cadena. Antes de invertir días, mira si existe una vía de datos.
7. **El exploit depende de la versión exacta del binario y del allocator.** En un pentest eso no es entregable: es un artefacto frágil que no reproducirá en el entorno del cliente.
8. **Estás fuzzeando producción sin réplica.** Para. El resultado no vale lo que cuesta el incidente, y una réplica con sanitizers encuentra más.
9. **Ya tienes caso mínimo, función, causa raíz y CWE.** <mark style="background: #FFB86CA6;">El hallazgo está completo</mark>. Un fichero de 4 KB y «se cae» no es reportable; esto sí.

> [!info]+ Las notas que sostienen cada fase
> **Las cuatro generaciones de fuzzer y el problema del estado**: [[00 - Fuzzing de protocolos de red]] · **Semillas, diccionario, arnés y reparación del framing**: [[01 - Construir el corpus y el harness]] · **Deduplicar, leer una caída y estimar explotabilidad**: [[02 - Triage de crashes con depurador]] · **ASan, UBSan, MSan, Page Heap y MTE**: [[03 - Sanitizers y heap de depuración]] · **Offset exacto, bytes prohibidos y el canario**: [[04 - Explotación de desbordamiento de pila]] · **Allocator, grooming y VTables**: [[05 - Explotación de heap y VTables]] · **La primitiva más versátil y la vía de datos**: [[06 - Escritura arbitraria y subversión de lógica]] · **Syscalls, restricciones de bytes y cuándo compensa msfvenom**: [[07 - Shellcode - de las syscalls al payload]] · **DEP, ASLR, CET, PAC, BTI, MTE y qué sobrevive a todo**: [[08 - Mitigaciones modernas y cómo se saltan]] · **El set con versiones verificadas**: [[09 - Arsenal de fuzzing y explotación]]
>
> **Transversales**: [[00 - Clases de vulnerabilidad en un servicio de red]] · [[01 - Desbordamientos de búfer - fijos y variables]] · [[02 - Errores de enteros - overflow, truncamiento y signo]] · [[03 - Indexación fuera de límites y expansión de datos]] · [[04 - Use-after-free, double-free y confusión de tipos]] · [[05 - Vulnerabilidades de agotamiento de recursos]] · [[06 - Format strings e inyección en servicios de red]] · [[08 - Fallos de autenticación y autorización en protocolos]] · [[01 - Arquitectura y ABI - lo mínimo para leer desensamblado]] · [[05 - Del hex dump a la estructura del protocolo]] · [[06 - Identificación de estructuras con Kaitai Struct]] · [[07 - Modificar el protocolo en vuelo]] · [[01 - Datos de longitud variable]]
