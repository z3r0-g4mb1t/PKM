---
tags:
  - Evasion
  - Windows
  - EDR
  - Kernel
Descripción: "Cargar un driver firmado y vulnerable para conseguir escritura en kernel y desarmar al agente: las primitivas reales, y por qué HVCI y la blocklist han cambiado el cálculo"
Fecha de actualización: 2026-12-26
Nota previa: "[[22 - Sleep obfuscation y escáneres de memoria]]"
Nota siguiente: "[[24 - Reconocimiento de defensas y perfilado del EDR]]"
Area: "[[Tradecraft moderno.base|Tradecraft moderno]]"
---

Todas las notas anteriores evitan al agente. Esta lo ataca. La motivación es la que dejó clara [[16 - EtwTi y Protected Processes|la nota 16]]: <mark style="background: #ADCCFFA6;">el servicio del EDR corre como PPL, así que un administrador no puede matarlo, y sus callbacks viven en el kernel, donde no llega ningún código de usuario</mark>. Para desarmarlo hay que estar en el kernel, y la vía practicable es **BYOVD** (*Bring Your Own Vulnerable Driver*): cargar un driver **legítimamente firmado** que contenga una vulnerabilidad explotable, y usarla como primitiva de lectura/escritura arbitraria en memoria de kernel.

Conviene empezar por el veredicto: <mark style="background: #FF5582A6;">BYOVD es ruidoso, requiere administrador, y en 2026 falla de entrada contra una configuración moderna</mark>. Es la técnica estrella del *ransomware* precisamente porque a un operador de ransomware no le importa el sigilo. En un red team, casi siempre hay una opción mejor.

# Por qué un driver firmado ajeno y no uno propio

Desde Windows Vista x64, el kernel solo carga drivers firmados con un certificado de Microsoft, y con *Secure Boot* la cadena se valida desde el firmware. Firmar un driver propio exige un proceso de atestación con Microsoft que no vas a conseguir para un implante. La salida es el **eslabón ya firmado**: miles de drivers legítimos de fabricantes de hardware, utilidades de overclocking, antivirus y herramientas de diagnóstico exponen IOCTLs que permiten leer y escribir memoria física o virtual **sin comprobación alguna del llamante**.

| Driver | Producto de origen | Primitiva que expone |
| --- | --- | --- |
| `RTCore64.sys` | MSI Afterburner | Lectura/escritura de memoria virtual arbitraria |
| `dbutil_2_3.sys` | Dell BIOS utility | Lectura/escritura de memoria física |
| `gdrv.sys` | Gigabyte App Center | Lectura/escritura de memoria física y MSR |
| `iqvw64e.sys` | Intel Network Adapter | *Memory mapping* — base de `KDMapper` |
| `procexp152.sys` | Sysinternals Process Explorer | Handle a procesos **con permisos de kernel**, incluidos PPL |
| `truesight.sys` | Adlice RogueKiller | Terminación de procesos arbitrarios |

> [!info]+ El inventario público: LOLDrivers
> El proyecto **[LOLDrivers](https://www.loldrivers.io/)** mantiene el catálogo abierto de drivers vulnerables y maliciosos conocidos, con hashes, IOCTLs y reglas de detección. Es la referencia que usan tanto los atacantes para elegir driver como los defensores para construir bloqueos — y es el sitio donde comprobar si el driver que piensas usar lleva años en todas las blocklists.

# Qué se consigue una vez dentro

Con lectura/escritura arbitraria en kernel, las primitivas interesantes son cuatro, y conviene saber qué arregla cada una:

1. **Quitar los callbacks.** Localizar el array `nt!PspCreateProcessNotifyRoutine` (y sus equivalentes de hilo e imagen, y la `CallbackList` de `PsProcessType`), y poner a cero la entrada del driver del EDR — o, al estilo de `mimidrv`, sobrescribir el primer byte de la rutina con `0xC3` (`RETN`) para que retorne sin hacer nada. <mark style="background: #8000E1A6;">Es el único modo de cegar los sensores de [[07 - Notificaciones de creación de proceso e hilo|las notas 07–11]]</mark>.
2. **Quitarle el PPL al agente.** El nivel de protección vive en el campo `Protection` de la `EPROCESS`. Poniéndolo a cero, el proceso deja de ser protegido y **ya se puede matar desde userland** con un `OpenProcess`/`TerminateProcess` normal. Es lo que hace `Backstab` por otra vía (abriendo el handle desde el driver de Process Explorer).
3. **Apagar ETW-TI.** Desregistrar el proveedor o invalidar la sesión desde el kernel. Es la única forma de tocar [[16 - EtwTi y Protected Processes|ETW-TI]].
4. **Descargar el minifilter.** Forzar la baja del filtro de filesystem sin pasar por su `FilterUnloadCallback` ([[12 - Minifilter drivers de filesystem|nota 12]]).

| Herramienta | Qué hace | Driver que usa |
| --- | --- | --- |
| **`EDRSandblast`** | Elimina callbacks de kernel y notificaciones ETW-TI; también desprotege LSASS | `RTCore64.sys` (y otros) |
| **`Backstab`** | Mata procesos PPL abriendo handles desde el driver de Process Explorer | `procexp152.sys` |
| **`KDMapper`** | *Manual mapping* de un driver propio **sin firmar** en el kernel | `iqvw64e.sys` |
| **`Blackout` / `TrueSightKiller`** | Terminación de procesos protegidos | `truesight.sys` y similares |
| **`mimidrv`** (Mimikatz) | Driver propio firmado: callbacks, protección de procesos, tokens | El suyo |

# Por qué hoy casi nunca funciona

Esta es la parte que la literatura de 2022-2023 no refleja y que hay que tener clarísima antes de prometerle nada a un cliente.

> [!danger]+ La blocklist de drivers vulnerables está **activada por defecto**
> Desde la *Windows 11 2022 Update*, la **Microsoft vulnerable driver blocklist** viene habilitada por defecto en todos los dispositivos, y su **aplicación** se activa cuando está encendido alguno de estos tres: <mark style="background: #FFB86CA6;">**integridad de memoria (HVCI)**, **Smart App Control** o **modo S**</mark> — y HVCI viene activado de fábrica en la mayoría de equipos Windows 11 nuevos. La lista se actualiza una o dos veces al año con cada release mayor, y en abril de 2026 (KB5094459) Microsoft amplió el bloqueo de versiones vulnerables de drivers concretos, rompiendo de paso software de backup legítimo.
>
> Cuando un driver cae por la blocklist, queda el **Event ID 3077** en el log `CodeIntegrity/Operational` — que es a la vez cómo lo diagnosticas y cómo te cazan.
>
> Fuentes: [Microsoft — *Microsoft recommended driver block rules*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/design/microsoft-recommended-driver-block-rules) · [KB5020779](https://support.microsoft.com/en-us/topic/3fcbe13a-6013-4118-b584-fcfbc6a09936) · [KB5094459 (abril 2026)](https://support.microsoft.com/en-us/help/5094459).

Y el segundo muro, que es el que mata la variante más potente: **HVCI**. Con *Hypervisor-protected Code Integrity* activo, la validación de firma de código de kernel la hace el hipervisor y <mark style="background: #FF5582A6;">el *manual mapping* de código sin firmar en el kernel —el truco de `KDMapper`— deja de funcionar</mark>. La escritura arbitraria sigue siendo escritura arbitraria, pero no puedes meter tu propio código ejecutable ahí dentro, así que te limitas a manipular datos. Detalle completo en [[31 - Credential Guard, VBS y HVCI|la nota 31]].

> [!warning]+ El matiz que te da la ventana
> La blocklist **no es exhaustiva** y su aplicación depende de HVCI. El propio NVD, al documentar CVE-2025-59033, recoge la postura del fabricante: la blocklist está pensada para usarse **con** HVCI, y los sistemas sin HVCI deberían usar App Control. <mark style="background: #FFB8EBA6;">Traducción operativa: en una flota con Windows 10, hardware antiguo o HVCI desactivado por compatibilidad —que son muchísimas—, BYOVD sigue siendo viable</mark>. Comprobarlo es la consulta de `DeviceGuard` del [[04 - Enumerar las defensas del objetivo|inventario]], y si HVCI está apagado, eso **ya es un hallazgo del informe** independientemente de que lo exploten o no.

# La huella que deja

Aunque funcione, no es discreto:

- **`Sysmon` EID 6** (*DriverLoad*) registra la carga con hash y firma.
- **`Microsoft-Windows-CodeIntegrity`** emite eventos de validación de imagen de kernel; el 3077 marca el bloqueo.
- **ETW-TI** emite eventos de carga de driver, y el [[11 - Image-load y registro - KAPC injection|image-load callback]] ve `SystemModeImage = 1`.
- **La escritura del servicio** en `HKLM\SYSTEM\CurrentControlSet\Services\<driver>` pasa por el callback de registro, y la carga exige `SeLoadDriverPrivilege`.
- **El silencio posterior.** Igual que con el [[13 - Filtros de red y WFP|silenciado por WFP]]: un endpoint que deja de reportar pero sigue autenticándose es una alerta de severidad alta.

# Cuándo tiene sentido, y la parte legal

> [!danger]+ Esto es una acción destructiva sobre un control de seguridad del cliente
> Desarmar el EDR de una flota de producción puede dejar máquinas desprotegidas, provocar BSOD (estás escribiendo en memoria de kernel con un driver vulnerable) y romper el cumplimiento normativo del cliente. <mark style="background: #FF5582A6;">No se hace sin autorización explícita y por escrito en las reglas de enfrentamiento</mark>, con ventana acordada y plan de restauración verificado. Es exactamente el tipo de acción que exige la conversación de [[01 - Reglas, legalidad y conducta|reglas y conducta]] y [[04 - Pre-engagement II - RoE y kick-off|el kick-off]].

Casos en los que de verdad compensa: un ejercicio cuyo objetivo declarado es **probar la resistencia a manipulación** del producto (y entonces el hallazgo es el entregable), o un *threat emulation* de un actor que se sabe que usa BYOVD. Para todo lo demás, el cálculo honesto es que <mark style="background: #8000E1A6;">es más barato **no pelear con el agente**: coexistir, no generar los eventos, y operar desde fuera del host</mark>. Un red team que necesita matar el EDR para avanzar suele tener un problema de tradecraft, no de privilegios.

Fuentes: Matt Hand, *Evading EDR* cap. 5 y 7 · [LOLDrivers](https://www.loldrivers.io/) · [Microsoft — *Microsoft recommended driver block rules*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/design/microsoft-recommended-driver-block-rules) · [Microsoft — KB5020779, *vulnerable driver blocklist*](https://support.microsoft.com/en-us/topic/3fcbe13a-6013-4118-b584-fcfbc6a09936) · [Microsoft — KB5094459 (abril 2026)](https://support.microsoft.com/en-us/help/5094459) · [NVD — CVE-2025-59033](https://nvd.nist.gov/vuln/detail/cve-2025-59033) · [wavestone-cdt/EDRSandblast](https://github.com/wavestone-cdt/EDRSandblast) · [Yaxser/Backstab](https://github.com/Yaxser/Backstab) · [TheCruZ/KDMapper](https://github.com/TheCruZ/kdmapper) · [gentilkiwi/mimikatz — mimidrv](https://github.com/gentilkiwi/mimikatz).
