---
tags:
  - Evasion
  - Windows
  - EDR
  - Kernel
Descripción: "El sensor que ve cada fichero y cada named pipe que tocas, por qué su altitud es a la vez huella y vector de ataque, y las tres formas reales de cegarlo"
Fecha de actualización: 2026-12-26
Nota previa: "[[11 - Image-load y registro - KAPC injection]]"
Nota siguiente: "[[13 - Filtros de red y WFP]]"
Area: "[[Minifilters y red.base|Minifilters y red]]"
---

Los callbacks de kernel vigilan procesos, hilos, handles y registro. Falta el recurso que más toca cualquier operación: **el filesystem**. Windows no expone un callback de objeto para ficheros ([[10 - Object callbacks y robo de handles|nota 10]]), así que los productos de seguridad usan otro mecanismo, más antiguo y mucho más potente: <mark style="background: #ADCCFFA6;">un **minifilter**, un driver que se inserta en la pila de E/S del sistema de ficheros y ve —y puede alterar— cada operación antes y después de que el sistema de ficheros la atienda</mark>.

No es un detalle menor. El minifilter es el sensor que caza la escritura de tu *dropper*, la lectura del `ntdll.dll` de disco para el [[05 - Unhooking y remapping de ntdll|unhooking]], el volcado de LSASS a `C:\Windows\Temp\lsass.dmp` y —lo que casi nadie tiene en cuenta— **el tráfico de tus *named pipes***.

# Por qué un minifilter y no un filtro clásico

Antes de Windows XP SP2 había *legacy filter drivers*: drivers que se adjuntaban directamente al objeto de dispositivo del volumen. El orden de adjuntado dependía del orden de carga, era impredecible, y descargar uno en caliente era inviable. Microsoft introdujo el **Filter Manager** (`FltMgr.sys`): un driver propio que se adjunta al volumen una sola vez y que ofrece a los demás una API ordenada.

```mermaid
flowchart TD
  APP["Tu código<br/>CreateFile / WriteFile"] --> IOM[I/O Manager]
  IOM --> FLT[FltMgr.sys · Filter Manager]
  FLT --> F1["Altitud 385201<br/>Monitor de actividad (Sysmon)"]
  F1 --> F2["Altitud 328010<br/>WdFilter (Defender)"]
  F2 --> F3["Altitud 321410<br/>CSAgent (CrowdStrike)"]
  F3 --> FS["NTFS / ReFS"]
  FS --> DISK[(Volumen)]
  classDef edr fill:#FF5582A6,stroke:#333;
  class F2,F3 edr
```

<mark style="background: #ADCCFFA6;">La posición de cada minifilter la fija su **altitud**: un número que Microsoft asigna por solicitud y que determina el orden de ejecución</mark> — a mayor altitud, más arriba en la pila y antes se ve la operación en el camino de bajada. Las altitudes se agrupan en rangos por función, y los dos que importan aquí son **FSFilter Anti-Virus** (320000–329999) y **FSFilter Activity Monitor** (360000–389999). `WdFilter`, el minifilter de Microsoft Defender, vive en **328010**.

> [!info]+ La altitud es tu mejor huella de reconocimiento
> `fltmc filters` (elevado) lista cada minifilter cargado con su altitud y su número de instancias. Es más fiable que mirar servicios: un vendor puede renombrar su servicio, pero no puede cambiar el rango de altitud que le corresponde sin romper el orden del stack. Ver [[04 - Enumerar las defensas del objetivo|nivel 3 del inventario]].

# Qué ve exactamente

El minifilter registra callbacks por **tipo de operación** (`IRP_MJ_*`), en pre y/o post. El array de registro es lo que define su visibilidad:

```c
CONST FLT_OPERATION_REGISTRATION Callbacks[] = {
    { IRP_MJ_CREATE,          0, PreCreate,  PostCreate  },  // abrir/crear
    { IRP_MJ_WRITE,           0, PreWrite,   NULL        },  // escribir
    { IRP_MJ_SET_INFORMATION, 0, PreSetInfo, NULL        },  // renombrar/borrar
    { IRP_MJ_OPERATION_END }
};
```

La correspondencia operación → técnica es la chuleta que necesitas:

| Operación | Qué captura | Técnica que delata |
| --- | --- | --- |
| `IRP_MJ_CREATE` | Apertura y creación, con la ruta completa y la máscara de acceso | Lectura de `\Device\HarddiskVolume3\Windows\System32\ntdll.dll` desde un proceso de usuario |
| `IRP_MJ_WRITE` | Contenido escrito — el *buffer* entero está disponible | Escritura de un PE en `%TEMP%`, volcado de LSASS, *herpaderping* |
| `IRP_MJ_READ` | Lectura de contenido | Robo de ficheros, lectura de hives |
| `IRP_MJ_SET_INFORMATION` | Renombrado, borrado, `FILE_DELETE_ON_CLOSE` | [[09 - Manipulación de la imagen de proceso\|Process ghosting]], limpieza de artefactos |
| `IRP_MJ_CREATE` sobre `\Device\NamedPipe\…` | **Named pipes**: creación y conexión, con el nombre | Beacon SMB de Cobalt Strike, canal de BOF, comunicación de *lateral movement* |
| `IRP_MJ_DEVICE_CONTROL` | IOCTLs | Acceso a dispositivos raros, drivers de terceros |

> [!warning]+ Los named pipes pasan por aquí, y la gente lo olvida
> `\Device\NamedPipe` es un sistema de ficheros (`NPFS`) a efectos del Filter Manager. <mark style="background: #FFB86CA6;">Significa que el nombre de cada pipe que creas es telemetría de filesystem</mark>, y los nombres por defecto de los frameworks de C2 son firmas conocidas: `\\.\pipe\msagent_##`, `\\.\pipe\status_##` y `\\.\pipe\postex_####` de Cobalt Strike llevan años en las reglas públicas de Sigma y Elastic. Cambiar el nombre del pipe en el *malleable profile* es una de las mitigaciones de un minuto con más retorno que existe — y aun así el patrón de un pipe creado por un proceso que no debería crear pipes sigue visible.

El Filter Manager también permite al minifilter **escanear el contenido en `PostCreate`** antes de devolver el handle, que es el enganche con el que un antivirus analiza un fichero al abrirlo ([[17 - Scanners de firmas y YARA|nota 17]]).

# Las tres vías de evasión, por orden de realismo

## 1 · No tocar el disco (bypass perceptual)

Es, de lejos, la mejor. Si el payload nunca aterriza en el filesystem no hay `IRP_MJ_WRITE` que registrar: carga reflectiva de PE, ejecución desde memoria, BOF en el proceso del agente ([[25 - Inyección moderna y EDR blinding|nota 25]]), tooling que corre en **tu** máquina y sale por un túnel ([[11 - Image-load y registro - KAPC injection|nota 11]]). <mark style="background: #8000E1A6;">No es «evadir el minifilter»: es que el minifilter no tenga nada que ver</mark>, que es la definición de bypass perceptual de [[03 - Tipos de bypass y la cadena de evasión|la nota 03]].

Cuando el disco es inevitable (necesitas persistencia, o una DLL que el *loader* tiene que mapear), las palancas son: escribir en rutas **de alto volumen legítimo** (`%LOCALAPPDATA%\Microsoft\…`, cachés de navegador, perfiles de Teams) en vez de `%TEMP%\a.exe`, y evitar las extensiones y cabeceras que disparan escaneo inmediato.

## 2 · Interferir con el camino, no con el filtro

El minifilter se adjunta **por volumen y por sistema de ficheros**. Todo lo que salga de ese camino le es invisible:

- **Acceso crudo al volumen.** Abrir `\\.\PhysicalDrive0` o `\\.\C:` y leer/escribir sectores se salta **toda** la pila de NTFS, y con ella el minifilter. Es cómo funciona el acceso a ficheros bloqueados (`$MFT`, hives en uso) de herramientas como `RawCopy` o el modo raw de `Invoke-NinjaCopy`. Potente, pero requiere `SeBackupPrivilege`/admin y la apertura del handle a `\Device\Harddisk0\DR0` es en sí misma un evento llamativo.
- **Volúmenes y sistemas de ficheros sin instancia.** Un minifilter solo está activo en los volúmenes donde tiene instancia (`fltmc instances`). Un disco montado nuevo, una imagen VHDX adjuntada, un recurso de red o el 9p de WSL pueden quedar fuera. Comprobarlo cuesta un comando y a veces regala un hueco entero.
- **Nombres y *streams* alternativos.** Los *Alternate Data Streams* de NTFS (`fichero.txt:oculto`) siguen pasando por el filtro, pero muchas **reglas de detección** solo miran el nombre base. Es un bypass lógico, no perceptual: el evento existe, la regla no lo casa.
- **Rutas no canónicas.** `\\?\C:\…`, `\\.\GLOBALROOT\Device\HarddiskVolume3\…`, nombres cortos 8.3 (`PROGRA~1`) y enlaces simbólicos producen la misma operación con una cadena distinta. Otra vez: ataca la regla, no el sensor.

## 3 · Descargar o impedir el filtro (caro y ruidoso)

`fltmc unload <filtro>` descarga un minifilter… si el filtro lo permite. <mark style="background: #FF5582A6;">Ningún EDR serio lo permite</mark>: su `FilterUnloadCallback` devuelve `STATUS_FLT_DO_NOT_DETACH`, con lo que la descarga falla, o directamente registra el filtro con `FLTFL_REGISTRATION_DO_NOT_SUPPORT_SERVICE_STOP`. Y aunque lo permitiese, hace falta `SeLoadDriverPrivilege` y el intento queda registrado por el propio producto y por la protección antimanipulación ([[32 - Tamper protection y el fin del kill del agente|nota 32]]).

Impedir la carga desde el registro (borrar o alterar el servicio del driver) tiene el mismo problema y además exige reinicio.

> [!danger]+ La técnica que sí funciona: colisión de altitud
> Hay una variante mucho más elegante, documentada por **Tier Zero Security**, que no toca al EDR sino al **Filter Manager**: <mark style="background: #FF5582A6;">dos minifilters no pueden compartir altitud en el mismo volumen</mark>. Si escribes la altitud del EDR (p. ej. `328010`, la de `WdFilter`) en la clave `Instances` de **otro** driver que cargue antes, el del EDR falla al adjuntarse y **el sensor de filesystem no llega a existir**.
> ```text
> HKLM\SYSTEM\CurrentControlSet\Services\<driver>\Instances\<instancia>\Altitude
> ```
> Requiere administrador y un reinicio, y es exactamente el tipo de manipulación que la protección antimanipulación y las reglas de *tampering* buscan — pero ataca una suposición del sistema operativo, no del producto, y por eso ha afectado a varios vendors a la vez. Trátala como lo que es: una técnica de *high-risk, high-reward* para un objetivo concreto, no tradecraft rutinario.
>
> Fuente: [Tier Zero Security — *Minifilter altitude collision*](https://tierzerosecurity.co.nz/) · [Microsoft — *Load order groups and altitudes*](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/load-order-groups-and-altitudes-for-minifilter-drivers).

# Cómo te cazan

- **`Sysmon` EID 11** (*FileCreate*) y **EID 23/26** (*FileDelete* / *FileDeleteDetected*) son la cara pública de `IRP_MJ_CREATE` y `IRP_MJ_SET_INFORMATION`. EID 23 además **archiva una copia** del fichero borrado: tu limpieza no borra la evidencia, la duplica.
- **`Sysmon` EID 17 y 18** (*PipeCreated* / *PipeConnected*) cubren los named pipes.
- **Provider ETW `Microsoft-Windows-Kernel-File`** entrega creación, escritura, borrado y renombrado sin coste de driver. Es la redundancia que hace inútil cegar solo el minifilter ([[14 - Event Tracing for Windows|nota 14]]).
- **Project Zero** publicó en 2021 un trabajo sobre *bugs* en el propio Filter Manager (James Forshaw) que sigue siendo la mejor lectura sobre dónde se rompen estos drivers — útil para entender por qué los vendors son conservadores aquí.

> [!important]+ Regla operativa
> El minifilter es el sensor con la mejor relación visibilidad/coste que tiene un EDR, y **no tiene un fallo estructural que explotar**. <mark style="background: #FFB8EBA6;">La evasión práctica es de diseño operativo: minimizar lo que toca disco, y cuando toque, que toque donde ya hay ruido</mark>. Las vías de descarga y colisión existen, pero son operaciones de administrador, ruidosas y con reinicio — reserva para cuando el objetivo lo justifique.

Fuentes: Matt Hand, *Evading EDR* cap. 6 · [Microsoft — *Filter Manager concepts*](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/filter-manager-concepts) · [Microsoft — *Load order groups and altitudes for minifilter drivers*](https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/load-order-groups-and-altitudes-for-minifilter-drivers) · [Microsoft — `FLT_OPERATION_REGISTRATION`](https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/fltkernel/ns-fltkernel-_flt_operation_registration) · [Project Zero — *Hunting for bugs in Windows mini-filter drivers*](https://projectzero.google/2021/01/hunting-for-bugs-in-windows-mini-filter.html) · [Sysmon — Event IDs 11, 17, 18, 23](https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon).
