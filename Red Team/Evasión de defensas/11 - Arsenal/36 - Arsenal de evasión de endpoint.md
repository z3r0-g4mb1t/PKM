---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Arsenal
Descripción: "El set de herramientas del área organizado por el sensor que ataca cada una, con el cómo invocarlas y el criterio de cuándo es la elección correcta"
Fecha de actualización: 2026-12-26
Nota previa: "[[35 - Ataque detection-aware de principio a fin]]"
Nota siguiente: "[[37 - Playbook de la evasión de endpoint]]"
Area: "[[Arsenal de evasión.base|Arsenal de evasión]]"
---

Un arsenal de evasión no se organiza por popularidad sino **por el sensor que ataca cada pieza**, porque esa es la decisión que tomas en una operación. Y conviene abrir con la mitad que casi todo el mundo se salta: <mark style="background: #FF5582A6;">las herramientas más valiosas de esta lista son las **defensivas**, las que mides contra ti mismo antes de operar</mark>.

# 1 · Medir tu propia huella (primero, siempre)

| Herramienta | Qué hace | Cómo se usa |
| --- | --- | --- |
| **`Moneta`** | Clasifica anomalías de memoria de un proceso: regiones *unbacked*, `RWX`, cabeceras PE huérfanas, módulos modificados, hilos con inicio no respaldado | `Moneta64.exe -m ioc -p <PID>` · `-m ioc --region <dir>` |
| **`PE-sieve` / `Hollows Hunter`** | Detecta *hollowing*, hooks y parches de módulo comparando memoria contra disco; vuelca lo que encuentra | `pe-sieve64.exe /pid <PID> /imp 3` · `hollows_hunter64.exe /loop` |
| **`Hunt-Sleeping-Beacons`** | Busca hilos en espera cuya pila o `StartAddress` delatan un implante dormido | `HuntSleepingBeacons.exe --all` |
| **`Sealighter` / `Sealighter-TI`** | Consumidor ETW genérico por JSON; la variante TI llega a `Microsoft-Windows-Threat-Intelligence` | `Sealighter.exe -c config.json` |
| **`SilkETW`** | Suscripción a proveedores con filtrado YARA y salida a JSON/EventLog | `SilkETW.exe -t user -pn Microsoft-Windows-DotNETRuntime -ot file -p out.json` |
| **`EtwExplorer`** | Inspecciona el manifiesto de un proveedor: eventos, campos y keywords | GUI; imprescindible antes de preocuparte por un provider |
| **Sysmon** + config madura | La línea base de telemetría de host, gratis | `sysmon64 -accepteula -i config.xml` |

> [!important]+ El flujo de validación, en cuatro pasos
> 1. Lab con el producto objetivo, Sysmon y una sesión ETW abierta.
> 2. Ejecuta **una** técnica aislada.
> 3. Clasifica: ¿no se ejecutó / se ejecutó y alertó / se ejecutó y no alertó? <mark style="background: #8000E1A6;">Solo el tercero es evasión</mark>.
> 4. Pasa `Moneta` y `PE-sieve` contra tu propio proceso. Si tu implante sale en rojo en tu lab, sale en rojo en el cliente.

# 2 · Firmas estáticas

| Herramienta | Qué hace | Cómo se usa |
| --- | --- | --- |
| **`ThreatCheck`** | Bisección del binario contra Defender o AMSI; devuelve el offset y el *hexdump* del bloque que quema | `ThreatCheck.exe -f payload.exe -e Defender` · `-e AMSI` |
| **`DefenderCheck`** | El original de la idea, solo Defender | `DefenderCheck.exe payload.exe` |
| **`GoCheck`** | Reimplementación en Go, más rápida con binarios grandes | `gocheck defender payload.exe` |
| **`AMSITrigger`** | Localiza la **línea** exacta de un script que AMSI marca | `AmsiTrigger_x64.exe -i script.ps1 -f 3` |
| **Ofuscación en compilación** (`Obfuscator-LLVM`, `Alcatraz`) | Aplanamiento de flujo y cifrado de cadenas en el compilador, sin capa de desempaquetado | Como *passes* del toolchain |

> [!danger]+ Aislamiento obligatorio
> `MpCmdRun` con protección en la nube envía muestras a Microsoft. Haz la bisección en VM sin red y con `Set-MpPreference -DisableBlockAtFirstSeen $true -MAPSReporting 0 -SubmitSamplesConsent 2`. <mark style="background: #FF5582A6;">Y nunca subas tu implante a VirusTotal: eso es publicarlo</mark>. Detalle en [[17 - Scanners de firmas y YARA|la nota 17]].

# 3 · Hooks y syscalls

| Herramienta | Enfoque | Cuándo es la elección correcta |
| --- | --- | --- |
| **`SysWhispers3`** (modo `-jumper`) | Genera *stubs* de syscall **indirectos** | Por defecto, para cualquier loader nuevo |
| **`Hell's Hall`** | Indirectos con resolución de SSN y dirección de `syscall` emparejadas | Cuando quieres evitar el *mismatch* SSN↔dirección |
| **`TartarusGate` / `Halo's Gate`** | Resolución de SSN cuando la función está enganchada | Entornos con hooking real (gama baja) |
| **`\KnownDlls` + unhooking selectivo** | Copia limpia de `ntdll` sin tocar disco | Solo si **necesitas** que una API concreta funcione intacta |

<mark style="background: #FFB8EBA6;">Syscalls **directos**: nunca</mark>. Llevan detectados de forma fiable desde ~2022 por la pila de llamadas ([[06 - Syscalls directos e indirectos|nota 06]]).

# 4 · AMSI y ETW

| Técnica | Herramienta / referencia | Veredicto |
| --- | --- | --- |
| Romper la firma del script | `AMSITrigger` + edición quirúrgica | **Lo primero que hay que probar**: barato y sin huella de memoria |
| *Patchless* con HWBP + VEH | **[CCob/SharpBlock](https://github.com/CCob/SharpBlock)** (donde se aplicó primero) · [gist de CCob](https://gist.github.com/CCob/fe3b63d80890fafeca982f76c8a3efdf) (la implementación C++ de referencia) · [vxCrypt0r/AMSI_VEH](https://github.com/vxCrypt0r/AMSI_VEH) (PowerShell) · [racoten/BetterNetLoader](https://github.com/racoten/BetterNetLoader) (loader .NET con HWBP para AMSI y ETW) | El estándar actual ([[19 - Hooking sin parches - hardware breakpoints y VEH\|nota 19]]) |
| Parche de `AmsiScanBuffer` / `EtwEventWrite` | PoC públicos | Solo gama baja: añade `PROTECTVM` sobre imagen |
| `DOTNET_ETWEnabled=0` | Variable de entorno | Efectivo y gratis contra el CLR; usa el prefijo moderno |
| No usar un anfitrión con AMSI | BOF, nativo | El que mejor envejece |

# 5 · Memoria, pila y reposo

| Herramienta | Qué resuelve | Nota |
| --- | --- | --- |
| **`Ekko`, `Cronos`, `Foliage`** | Cifrado del implante mientras duerme | Generan dos `PROTECTVM` por ciclo → patrón periódico ([[22 - Sleep obfuscation y escáneres de memoria\|nota 22]]) |
| **`ShellcodeFluctuation`** | Fluctúa `RX`↔`RW` sin cifrar | Barato, menos efectivo |
| **`AceLdr`** | Cifrado en reposo + spoofing de dirección de retorno | Integrado, buen punto de partida |
| **`SilentMoonwalk`** | *Call-time spoofing* por desincronización con *gadget* | La referencia conceptual ([[21 - Call-stack spoofing\|nota 21]]) |
| **`Draugr`** | Marcos sintéticos a partir de *unwind info* real | Pilas más plausibles |
| **`CallStackMasker`** | Enmascaramiento dinámico clonando la pila de un hilo real | *Sleep-time*, el más creíble |
| **`Unwinder`** (Kudaes) | Librería de recorrido de *unwind info* | Para construir la tuya |
| **BeaconGate / Sleepmask-VS** | El spoofing de `Draugr`, ya integrado en Cobalt Strike (jun. 2025) | <mark style="background: #FFB8EBA6;">Cómodo y, por lo mismo, lo más firmado</mark> |
| **Module stomping / Mockingjay** | Elimina el indicador *unbacked* de raíz | <mark style="background: #FFB86CA6;">Mejor relación coste/beneficio del bloque</mark> |

# 6 · Inyección y ejecución

| Herramienta | Qué elimina | Coste |
| --- | --- | --- |
| **BOF** (`inline-execute`) | Proceso sacrificial + inyección remota | Acumula huella en un proceso de larga vida |
| **`ThreadlessInject`** | `CreateRemoteThread` y APCs | Escribe sobre memoria de imagen del objetivo |
| **Pool party** (SafeBreach) | Creación de hilo, APC y `SetThreadContext` | Requiere handle al proceso |
| **`Donut`** | Convierte ensamblado .NET / PE a shellcode con `AppDomain` descargable | Sigue cargando el CLR |
| **`BOF.NET`** | Ejecutar C# dentro del agente | El CLR sigue cargándose |
| **DLL sideloading / proxying** | Casi todos los indicadores de memoria y proceso | Escritura en disco + patrón de firma |

# 7 · Kernel y manipulación (alto riesgo)

| Herramienta | Qué hace | Realidad 2026 |
| --- | --- | --- |
| **`EDRSandblast`** | Elimina callbacks de kernel y ETW-TI; desprotege LSASS | Necesita driver vulnerable **y** HVCI apagado |
| **`Backstab`** | Mata procesos PPL con el driver de Process Explorer | En todas las blocklists |
| **`KDMapper`** | *Manual mapping* de driver sin firmar | <mark style="background: #FF5582A6;">Muerto con HVCI</mark> |
| **`EDRSilencer`** | Bloquea el tráfico saliente del agente vía [[13 - Filtros de red y WFP\|WFP]] | Reglas públicas de Sigma/Splunk por el nombre del filtro |
| **`LOLDrivers`** | Catálogo de drivers vulnerables con hashes y reglas | Consulta obligada **antes** de elegir driver |

Nada de este apartado se usa sin autorización explícita por escrito ([[23 - BYOVD y kill del EDR|nota 23]], [[32 - Tamper protection y el fin del kill del agente|nota 32]]).

# 8 · Control de aplicaciones y reputación

| Recurso | Para qué |
| --- | --- |
| **LOLBAS** | Binarios firmados que ejecutan código arbitrario: la vía contra [[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control\|App Control]] |
| **`UltimateAppLockerByPassList`** | Rutas escribibles dentro de directorios confiados y bypasses conocidos |
| **Microsoft recommended block rules** | Lo que la política *debería* bloquear; comprobar si está |
| **`CodeIntegrity/Operational`** (3076 / 3077) | Auditoría vs bloqueo real |

# 9 · Linux

| Herramienta | Para qué |
| --- | --- |
| **`bpftool`** | `prog list`, `map list`, `perf list`: el `fltmc filters` de Linux ([[33 - Telemetría de Linux - auditd, eBPF y los sensores modernos\|nota 33]]) |
| **`auditctl -l` / `-s`** | Reglas activas y contador de eventos perdidos |
| **Falco / Tetragon / Tracee** | Montarlos en tu lab para medir qué dispara tu actividad |
| **`Furtex`** | Catálogo de bypasses contra reglas de Falco — como mapa, no como ejecutable a subir |

El procedimiento completo donde encajan estas nueve familias —con sus ramas y su criterio de abandono— es [[37 - Playbook de la evasión de endpoint]].

# Cómo elegir, en una línea

> [!important]+ El orden de preguntas
> 1. **¿Qué sensor tiene el cliente?** → [[04 - Enumerar las defensas del objetivo|inventario]] y [[24 - Reconocimiento de defensas y perfilado del EDR|perfilado]].
> 2. **¿La defensa es detectiva o preventiva?** Contra una detección se evade; contra ASR, App Control o HVCI se **cambia de camino**.
> 3. **¿Puedo no generar el dato?** Perceptual > configuración > clasificación > lógico.
> 4. **¿Lo he medido?** Si la respuesta es «lo pone el README», no lo has medido.
>
> <mark style="background: #ADCCFFA6;">Ninguna herramienta de esta lista evade «el EDR». Cada una quita **un** indicador, y el oficio consiste en saber cuál y a cambio de qué</mark>.

Fuentes: las de las notas 04–35 del área · [forrest-orr/moneta](https://github.com/forrest-orr/moneta) · [hasherezade/pe-sieve](https://github.com/hasherezade/pe-sieve) · [thefLink/Hunt-Sleeping-Beacons](https://github.com/thefLink/Hunt-Sleeping-Beacons) · [pathtofile/Sealighter](https://github.com/pathtofile/Sealighter) · [rasta-mouse/ThreatCheck](https://github.com/rasta-mouse/ThreatCheck) · [RythmStick/AMSITrigger](https://github.com/RythmStick/AMSITrigger) · [klezVirus/SysWhispers3](https://github.com/klezVirus/SysWhispers3) · [klezVirus/SilentMoonwalk](https://github.com/klezVirus/SilentMoonwalk) · [TheWover/donut](https://github.com/TheWover/donut) · [wavestone-cdt/EDRSandblast](https://github.com/wavestone-cdt/EDRSandblast) · [LOLBAS](https://lolbas-project.github.io/) · [LOLDrivers](https://www.loldrivers.io/) · [`bpftool`](https://man7.org/linux/man-pages/man8/bpftool.8.html).
