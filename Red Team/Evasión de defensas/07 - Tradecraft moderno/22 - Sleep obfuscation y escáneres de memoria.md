---
tags:
  - Evasion
  - Windows
  - EDR
  - Tradecraft
Descripción: "Un implante pasa el 99 % de su vida dormido con el shellcode en claro: qué busca un escáner de memoria y por qué cifrarse mientras duermes genera su propia señal"
Fecha de actualización: 2026-12-26
Nota previa: "[[21 - Call-stack spoofing]]"
Nota siguiente: "[[23 - BYOVD y kill del EDR]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Hay una asimetría temporal que define el problema de esta nota: <mark style="background: #ADCCFFA6;">un implante está **ejecutando** unos milisegundos cada varios minutos, y **dormido** todo lo demás</mark>. Las notas 21 y 06 se ocupan del instante de la llamada; esta se ocupa del 99 % restante, que es exactamente cuando un escáner de memoria pasa por tu proceso y encuentra un buffer con shellcode legible, un bloque de configuración con la URL del C2 y un hilo cuya dirección de inicio apunta a memoria privada.

# Qué busca realmente un escáner de memoria

No busca «malware». Busca **inconsistencias estructurales** entre lo que el gestor de memoria dice de una región y lo que debería ser:

| Indicador | Qué es | Por qué es fiable |
| --- | --- | --- |
| **Ejecutable y no respaldado** (`MEM_PRIVATE` + `PAGE_EXECUTE_*`) | Código que no proviene de ningún fichero | Casi todo el código legítimo viene de una imagen en disco |
| **`PAGE_EXECUTE_READWRITE`** | Región escribible y ejecutable a la vez | Un compilador moderno no produce esto; solo JIT y shellcode |
| **Cabecera PE en memoria privada** | `MZ`/`PE\0\0` al inicio de una región que no es un módulo | DLL reflectiva sin borrar cabeceras |
| **`StartAddress` de hilo anómalo** | El hilo arranca en memoria privada, no en un módulo | Hilo creado sobre shellcode |
| **Divergencia módulo ↔ disco** | La `.text` en memoria no coincide con el fichero | Hooks, [[05 - Unhooking y remapping de ntdll\|unhooking]], *module stomping* |
| **Coincidencia YARA** | Patrón conocido en el contenido de la región | Config de Beacon, stagers públicos |

Las herramientas que materializan esto son públicas y conviene usarlas **contra ti mismo** antes que contra nadie:

- **`Moneta`** (Forrest Orr) — el más completo en clasificación de anomalías de región: *unbacked*, `RWX`, cabeceras PE huérfanas, módulos modificados, hilos con inicio no respaldado.
- **`PE-sieve` / `Hollows Hunter`** (hasherezade) — detección de *hollowing*, *hooking* y parches de módulo; vuelca lo que encuentra.
- **`Hunt-Sleeping-Beacons`** (thefLink) — específico: busca hilos en espera cuya pila o dirección de inicio delatan un implante dormido.
- **`BeaconHunter`** — detección de Beacon por comportamiento de hilos y red.

<mark style="background: #FF5582A6;">Si `Moneta` marca tu implante en rojo en tu propio lab, el EDR del cliente también lo hará</mark>. Es la prueba de humo más barata que existe y mucha gente se la salta.

# La idea: cifrarse mientras se duerme

Si el problema es que el contenido es legible durante el *sleep*, la respuesta es cifrarlo durante el *sleep*. El obstáculo es evidente: <mark style="background: #FFB8EBA6;">¿quién ejecuta el descifrado si el hilo está dormido?</mark> No se puede llamar a `Sleep()` y esperar: hay que orquestar, **desde fuera del hilo principal**, una secuencia de operaciones que lo rodee.

La solución canónica es encadenar contextos de ejecución (una *ROP chain* de llamadas a APIs) disparados por temporizadores o APCs:

```text
Secuencia típica (modelo Ekko):
  1. NtProtectVirtualMemory   RX  -> RW      (para poder escribir sobre el propio código)
  2. SystemFunction032        cifrar la región con RC4
  3. WaitForSingleObject      dormir N ms, con el contenido ilegible
  4. SystemFunction032        descifrar
  5. NtProtectVirtualMemory   RW  -> RX      (restaurar)
  6. NtContinue               devolver el control al flujo normal
```

| Implementación | Año | Mecanismo de orquestación |
| --- | --- | --- |
| **Gargoyle** (Josh Lospinoso) | 2017 | El original: ROP + `CreateTimerQueueTimer`, marca su memoria como no ejecutable mientras duerme |
| **Foliage** (waldo-irc) | 2021 | APC: `NtQueueApcThread` + `NtTestAlert` con contextos preparados |
| **Ekko** (C5pider) | 2022 | Cola de temporizadores: `CreateTimerQueueTimer` encadenando `NtContinue` |
| **Cronos** (Idov31) | 2022 | *Waitable timers* + `NtContinue`, RC4, alterna `RW`↔`RX` |
| **ShellcodeFluctuation** (mgeeky) | 2021 | *Fluctuación* de permisos `RX`↔`RW` sin cifrar: barato, menos efectivo |
| **AceLdr** (kyleavery) | 2022 | Cifrado en reposo **+** spoofing de dirección de retorno, integrado |

# El problema de fondo, medido

Aquí está el dato que cambia la lectura de toda la familia, y viene de investigación defensiva, no de un README. **Binary Defense** probó las PoC de referencia y publicó un resultado incómodo: <mark style="background: #FFB86CA6;">Foliage, Ekko y Cronos se detectaban de forma razonablemente consistente, mientras que los payloads de Havoc no</mark>. Y la explicación es estructural, no de firma:

> [!danger]+ Las tres alteran los permisos de memoria durante el ciclo de sueño
> Cada iteración del *sleep* genera **dos `NtProtectVirtualMemory`** sobre la misma región — y `PROTECTVM` es un evento de [[16 - EtwTi y Protected Processes|ETW-TI]]. <mark style="background: #FF5582A6;">Un proceso que cambia los permisos de la misma región de memoria cada 60 segundos, indefinidamente, es un patrón periódico perfecto</mark>: no hace falta reconocer el cifrado, basta con contar. El implante que intentaba esconderse de un escaneo puntual se delata con una señal de ritmo.
>
> Binary Defense también observó que Foliage emite eventos de `SetThreadContext` remoto, mientras que Ekko y Cronos generan menos telemetría nativa — pero las tres comparten la huella de permisos.
>
> Fuente: [Binary Defense — *Understanding Sleep Obfuscation*](https://binarydefense.com/resources/blog/understanding-sleep-obfuscation).

# Qué se hace en 2026

La conclusión de la industria ofensiva fue dejar de pelear por esconder una región anómala y **dejar de tener una región anómala**:

1. **Memoria respaldada por imagen.** Si el código vive en la `.text` de una DLL legítima cargada (*module stomping*) o en una sección `RWX` que ya existía (**Mockingjay**), la región se clasifica como `Mapped Exe`: desaparecen a la vez el indicador *unbacked*, el `RWX` privado y la necesidad de cambiar permisos. Es la jugada con mejor relación coste/beneficio que existe hoy → [[09 - Manipulación de la imagen de proceso|nota 09]].
2. **Menos ciclos.** Un *sleep* largo con mucho *jitter* reduce el número de transiciones de permisos y de ventanas de escaneo. Es la misma lógica del [[07 - Low-and-slow y evasión de umbrales|low-and-slow]] aplicada a la memoria.
3. **Enmascarar el hilo, no solo la región.** `CallStackMasker` clona la pila de un hilo real del sistema como plantilla durante el reposo, de modo que `Hunt-Sleeping-Beacons` no encuentre la pila anómala. Complementa el cifrado, no lo sustituye → [[21 - Call-stack spoofing|nota 21]].
4. **Limpiar lo que no hace falta.** Cabeceras PE borradas tras la carga reflectiva, configuración descifrada solo el tiempo mínimo, y **nada** de cadenas en claro en el buffer (la URL del C2 en texto plano dentro de una región privada es el hallazgo más fácil de un *hunter*).
5. **No estar en el proceso.** La versión radical: el implante no reside en un proceso de larga vida. Ejecución efímera, persistencia fuera de memoria, y reconexión. Cambia telemetría de memoria por telemetría de proceso y de red.

> [!info]+ Detectar que te están escaneando
> Hay una línea de investigación interesante en la dirección contraria: `NtGetWriteWatch` y las *write watch* del gestor de memoria permiten a un proceso saber qué páginas propias se han tocado. Con eso un implante puede **detectar que alguien ha leído su memoria** y reaccionar (cifrarse, abortar, mentir). Es nicho y no está en producción, pero marca hacia dónde va la carrera: del ocultamiento pasivo a la detección activa del escáner.

> [!important]+ Regla operativa
> Antes de añadir cifrado en reposo, pregúntate si puedes evitar tener una región privada ejecutable. <mark style="background: #8000E1A6;">El *sleep obfuscation* es la solución correcta a un problema que a menudo no deberías tener</mark>: es imprescindible si tu implante es shellcode en memoria privada, e innecesario si consigues vivir en memoria respaldada por imagen. Y en cualquier caso, mídelo: `Moneta` + `Hunt-Sleeping-Beacons` + una sesión de ETW-TI en lab, antes de la operación.

Fuentes: [Binary Defense — *Understanding Sleep Obfuscation*](https://binarydefense.com/resources/blog/understanding-sleep-obfuscation) · [Forrest Orr — *Masking Malicious Memory Artifacts*](https://www.forrest-orr.net/post/masking-malicious-memory-artifacts-part-i-phantom-dll-hollowing) y [forrest-orr/moneta](https://github.com/forrest-orr/moneta) · [hasherezade/pe-sieve](https://github.com/hasherezade/pe-sieve) · [thefLink/Hunt-Sleeping-Beacons](https://github.com/thefLink/Hunt-Sleeping-Beacons) · [Josh Lospinoso — *Gargoyle: a memory scanning evasion technique*](https://lospi.net/security/assembly/c/cpp/developing/software/2017/03/04/gargoyle-memory-analysis-evasion.html) · [Cracked5pider/Ekko](https://github.com/Cracked5pider/Ekko) · [Idov31/Cronos](https://github.com/Idov31/Cronos) · [mgeeky/ShellcodeFluctuation](https://github.com/mgeeky/ShellcodeFluctuation) · [kyleavery/AceLdr](https://github.com/kyleavery/AceLdr) · [Microsoft — `NtGetWriteWatch` / `GetWriteWatch`](https://learn.microsoft.com/en-us/windows/win32/api/memoryapi/nf-memoryapi-getwritewatch).
