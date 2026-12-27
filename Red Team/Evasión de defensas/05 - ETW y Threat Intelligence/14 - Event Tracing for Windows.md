---
tags:
  - Evasion
  - Windows
  - EDR
  - ETW
Descripción: "La infraestructura de trazas que el EDR consume gratis: proveedores, sesiones, autologgers y los seis providers que deciden si te ven ejecutar .NET, PowerShell o WMI"
Fecha de actualización: 2026-12-26
Nota previa: "[[13 - Filtros de red y WFP]]"
Nota siguiente: "[[15 - Evasión de ETW]]"
Area: "[[ETW y Threat Intelligence.base|ETW y Threat Intelligence]]"
---

Todos los sensores vistos hasta ahora los tiene que **construir** el vendor: un hook, un driver, un minifilter, un callout. <mark style="background: #ADCCFFA6;">**Event Tracing for Windows** (ETW) es distinto: es un subsistema de trazas de alto rendimiento que ya está dentro de Windows, que el propio sistema operativo y sus componentes alimentan, y del que un EDR solo tiene que **suscribirse**</mark>. Sin driver, sin hook, sin coste de desarrollo.

Esa asimetría lo convierte en el sensor con mejor relación coste/beneficio del catálogo, y explica por qué los productos punteros han ido desplazando peso desde el [[04 - Function-hooking DLLs|hooking de userland]] hacia aquí. Entender ETW es entender de dónde sale la mitad de la telemetría que vas a generar.

# Las tres piezas, y por qué importan las tres

```mermaid
flowchart LR
  subgraph PROV[Proveedores]
    P1["Microsoft-Windows-DotNETRuntime"]
    P2["Microsoft-Windows-PowerShell"]
    P3["Microsoft-Windows-Kernel-Process"]
    P4["Microsoft-Windows-DNS-Client"]
  end
  P1 --> S["Sesión de traza<br/>(buffers en kernel)"]
  P2 --> S
  P3 --> S
  P4 --> S
  S --> C1["Consumidor: agente EDR"]
  S --> C2["Consumidor: SilkETW / Sealighter"]
  S --> C3["Consumidor: Event Log Service"]
  classDef edr fill:#FF5582A6,stroke:#333;
  class C1 edr
```

- <mark style="background: #ADCCFFA6;">**Proveedor**: el componente que *emite* eventos</mark>. Lo hace llamando a `EventWrite`/`EventWriteTransfer` (o, por debajo, a `ntdll!EtwEventWrite` → `NtTraceEvent`). Hay miles: el CLR de .NET, el motor de PowerShell, el cliente DNS, la pila TCP/IP, el *loader*, el propio kernel.
- **Sesión** (*trace session*): el búfer en el kernel donde se depositan los eventos, creado por un **controlador** que decide **qué proveedores** y **con qué nivel y keywords**. Crear una sesión requiere el privilegio correspondiente; el EDR crea la suya al arrancar.
- **Consumidor**: quien lee la sesión en tiempo real o desde un `.etl`.

La consecuencia práctica de esta separación es la que gobierna toda la evasión del capítulo siguiente: <mark style="background: #8000E1A6;">el proveedor vive **dentro de tu proceso**; la sesión y el consumidor, **fuera**</mark>. Lo que está dentro lo puedes tocar; lo que está fuera, no.

# Los proveedores que deciden si te ven

De los miles disponibles, la telemetría ofensiva se concentra en un puñado. Esta es la tabla que conviene tener presente antes de ejecutar nada:

| Proveedor | Qué emite | Qué técnica tuya delata |
| --- | --- | --- |
| `Microsoft-Windows-DotNETRuntime` | Carga de ensamblados, métodos JIT, dominios de aplicación | `execute-assembly`, cualquier tooling en C# en memoria → [[26 - Ejecución in-process de .NET y CLR\|nota 26]] |
| `Microsoft-Windows-PowerShell` | Bloques de script, pipelines, invocaciones | PowerShell ofuscado, `IEX`, descarga en memoria (EID **4104**) |
| `Microsoft-Antimalware-Scan-Interface` | Resultados de escaneo AMSI, con el **contenido** escaneado | Scripts y payloads que AMSI vio → [[18 - AMSI - cómo funciona y cómo se evade\|nota 18]] |
| `Microsoft-Windows-DNS-Client` | Consultas DNS con proceso | Resolución del dominio del C2, DNS tunneling |
| `Microsoft-Windows-WMI-Activity` | Operaciones WMI con el filtro/consumidor y el usuario | Ejecución remota por WMI, persistencia por suscripción |
| `Microsoft-Windows-Kernel-Process` | Creación/fin de proceso e hilo, con PID del creador real | [[08 - Command-line y PPID spoofing\|PPID spoofing]] (cabecera vs cuerpo) |
| `Microsoft-Windows-Kernel-File` / `…-Registry` | E/S de ficheros y registro | Redundancia del [[12 - Minifilter drivers de filesystem\|minifilter]] y de los callbacks `Cm*` |
| `Microsoft-Windows-CodeIntegrity` | Verificación de firma de imágenes y drivers | Carga de binarios sin firmar, [[23 - BYOVD y kill del EDR\|BYOVD]] |
| `Microsoft-Windows-Threat-Intelligence` | Operaciones sensibles de memoria **desde el kernel** | Casi todo → [[16 - EtwTi y Protected Processes\|nota 16]], es el caso especial |

> [!important]+ ETW no es el registro de eventos de Windows
> Se confunden constantemente. El **Event Log** (`Security`, `System`, `Application`, los canales *Operational*) es **un consumidor más** de ETW: el servicio `EventLog` mantiene sesiones y persiste lo que recibe en ficheros `.evtx`. <mark style="background: #FFB8EBA6;">Hay muchísimos proveedores ETW cuyos eventos **nunca** llegan a ningún `.evtx`</mark>: solo existen mientras alguien tenga una sesión abierta. Por eso borrar los logs de Windows no borra lo que el EDR ya consumió, y por eso hay telemetría que no vas a encontrar mirando el visor de eventos.

# El autologger: cómo el EDR escucha desde el primer segundo

Un EDR necesita telemetría desde el arranque, antes de que su servicio esté corriendo. ETW lo resuelve con los **autologgers**: sesiones definidas en el registro que el kernel levanta en el boot.

```text
HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\<NombreSesión>
      ├── Start, BufferSize, MaximumBuffers, LogFileMode
      └── {GUID-del-proveedor}\  →  Enabled, EnableLevel, MatchAnyKeyword
```

Enumerar esta clave es la forma más directa de saber **qué proveedores escucha el producto del host**, y es información de reconocimiento de primer orden:

```powershell
# Qué sesiones arrancan en boot y qué proveedores tiene cada una
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger' |
    Select-Object PSChildName
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\EventLog-System' |
    Select-Object PSChildName   # GUIDs de proveedores

# Sesiones vivas ahora mismo (requiere elevación)
logman query -ets
logman query providers | Select-String 'DotNET|PowerShell|Threat'
```

<mark style="background: #FF5582A6;">Si en esa clave encuentras una sesión del vendor con el GUID `f4e1897c-bb5d-5668-f1d8-040f4d8dd344`, el host consume ETW-TI</mark> y la mitad de las técnicas de userland de esta área se quedan sin efecto. Es la comprobación de un minuto que más decisiones cambia.

# Por qué el defensor lo prefiere

Tres razones, y las tres juegan en tu contra:

1. **Coste cero de desarrollo.** El vendor no escribe el sensor; lo escribió Microsoft. Y los eventos vienen con esquema, versionado y documentación.
2. **Es un punto de observación que el atacante no eligió.** Tu código llama a `AmsiScanBuffer` o carga el CLR porque lo necesita, no porque quiera emitir un evento. El proveedor emite igual.
3. **Redundancia.** Casi todo lo que recoge un callback de kernel lo recoge también algún proveedor ETW. Cegar uno no es cegar el dato — la lección de [[01 - Mapa de telemetría de Windows|la nota 01]].

El contrapeso, y donde vive tu margen, es el **volumen**. ETW emite muchísimo más de lo que nadie puede consumir: una sesión con los providers de kernel sin filtrar puede generar decenas de miles de eventos por segundo. <mark style="background: #FFB86CA6;">Ningún agente consume todo: cada producto elige proveedores, niveles y keywords — y cada elección es un punto ciego</mark>. Eso convierte la enumeración del autologger en el mapa de qué puedes hacer impunemente en *este* host.

> [!info]+ La tendencia de 2026: ETW de kernel
> John Uhlmann (Elastic Security Labs) lo resumió en *«Kernel ETW is the best ETW»*: los proveedores ETW **emitidos desde el kernel** son estructuralmente superiores para seguridad porque el atacante no puede silenciarlos desde su proceso, a diferencia de los de userland. La industria se ha movido en esa dirección y es la base sobre la que se construye [[16 - EtwTi y Protected Processes|ETW-TI]] y, ahora, el [[04 - Enumerar las defensas del objetivo|Windows Endpoint Security Platform]]. Traducción ofensiva: <mark style="background: #8000E1A6;">las técnicas de parcheo de ETW de la nota siguiente son cada vez menos relevantes contra productos modernos, y conviene saber exactamente contra qué sirven</mark>.
>
> Fuente: [Elastic Security Labs — *Kernel ETW is the best ETW*](https://www.elastic.co/security-labs/kernel-etw-best-etw).

# Verlo tú mismo

Medir tu propia huella en ETW es la mitad del trabajo de un red teamer, y es barato:

| Herramienta | Para qué | Nota |
| --- | --- | --- |
| **SilkETW / SilkService** | Suscribirse a proveedores y volcar a JSON/EventLog, con filtrado por YARA | El estándar para investigación; abandonado pero funcional |
| **Sealighter** | Consumidor ETW genérico con configuración JSON | Más moderno y mantenido; su variante `Sealighter-TI` llega a ETW-TI |
| **`logman` / `wpr`** | Nativos: crear sesiones, volcar `.etl` | Cero dependencias, disponible en cualquier host |
| **`tracerpt`** | Convertir `.etl` a XML/CSV | Para analizar lo capturado |
| **EtwExplorer** | Inspeccionar el manifiesto de un proveedor (eventos, campos, keywords) | Imprescindible para saber qué contiene un evento antes de preocuparte |

El flujo de trabajo que recomiendo: montar una sesión con los 4-5 proveedores de la tabla de arriba, ejecutar tu tooling, y mirar **qué apareció**. Es la única forma honesta de afirmar que una técnica es sigilosa — y es lo que diferencia una nota de informe («esta acción emite estos tres eventos») de una afirmación de blog.

Fuentes: Matt Hand, *Evading EDR* cap. 8 · [Microsoft — *Event Tracing* (About)](https://learn.microsoft.com/en-us/windows/win32/etw/about-event-tracing) · [Microsoft — *Configuring and starting an AutoLogger session*](https://learn.microsoft.com/en-us/windows/win32/etw/configuring-and-starting-an-autologger-session) · [Elastic Security Labs — *Kernel ETW is the best ETW*](https://www.elastic.co/security-labs/kernel-etw-best-etw) · [Trail of Bits — *ETW internals for security research and forensics*](https://blog.trailofbits.com/2023/11/22/etw-internals-for-security-research-and-forensics/) · [FuzzySecurity/SilkETW](https://github.com/mandiant/SilkETW) · [pathtofile/Sealighter](https://github.com/pathtofile/Sealighter) · [zodiacon/EtwExplorer](https://github.com/zodiacon/EtwExplorer).
