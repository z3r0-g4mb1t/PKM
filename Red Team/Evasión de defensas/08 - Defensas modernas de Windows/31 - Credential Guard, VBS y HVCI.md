---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Defensa
Descripción: "La defensa que no detecta sino que aísla: cómo el hipervisor saca las credenciales y la validación de código fuera del alcance del kernel, y qué sigue siendo posible"
Fecha de actualización: 2026-12-26
Nota previa: "[[30 - Reglas ASR y hardening de Defender]]"
Nota siguiente: "[[32 - Tamper protection y el fin del kill del agente]]"
Area: "[[Defensas modernas.base|Defensas modernas]]"
---

Las defensas vistas hasta aquí viven *dentro* de Windows y, por tanto, al alcance de quien controle Windows con privilegios suficientes. <mark style="background: #ADCCFFA6;">**VBS** (*Virtualization-Based Security*) cambia el modelo: usa el hipervisor para crear un segundo mundo de ejecución más privilegiado que el propio kernel, y mueve allí lo que no quiere que nadie toque</mark>. Es la diferencia entre poner un guardia en la habitación y sacar el objeto de la casa.

Para un operador, VBS es la razón por la que dos capítulos enteros del tradecraft clásico —volcar LSASS y cargar un driver en el kernel— pasaron de rutina a excepción.

# El modelo: dos niveles de confianza

```mermaid
flowchart TD
  subgraph VTL1["VTL1 · Mundo seguro (Secure Kernel)"]
    SK["Secure Kernel"]
    HVCIv["Validación de integridad de código"]
    LSAISO["LSAIso · trustlet de credenciales"]
  end
  subgraph VTL0["VTL0 · Windows normal"]
    K["ntoskrnl · kernel"]
    LSASS["lsass.exe"]
    U["Procesos de usuario"]
  end
  HV["Hipervisor (Hyper-V)"] --> VTL1
  HV --> VTL0
  K -.->|"pide validación"| HVCIv
  LSASS -.->|"RPC, nunca el secreto"| LSAISO
  classDef sec fill:#ADCCFFA6,stroke:#333;
  class SK,HVCIv,LSAISO sec
```

El hipervisor define dos **Virtual Trust Levels**. En VTL0 corre Windows tal cual lo conoces, kernel incluido. En VTL1 corre el *Secure Kernel*, con un conjunto mínimo de componentes llamados *trustlets*. <mark style="background: #8000E1A6;">VTL1 es más privilegiado que el kernel de VTL0: comprometer el kernel **no** da acceso a VTL1</mark>. Esa inversión es toda la idea.

# HVCI: por qué murió el BYOVD moderno

**HVCI** (*Hypervisor-protected Code Integrity*, «integridad de memoria» en la interfaz de usuario) mueve la validación de firma del código de kernel a VTL1 e impone una regla adicional: en el kernel, una página **no puede ser escribible y ejecutable a la vez** (W^X).

Las dos consecuencias son directas:

1. <mark style="background: #FFB86CA6;">**No se puede introducir código de kernel sin firmar.**</mark> El *manual mapping* de un driver propio —la técnica de `KDMapper`— falla, porque la página donde copiarías tu driver nunca podrá volverse ejecutable. La primitiva de escritura arbitraria que te da un [[23 - BYOVD y kill del EDR|driver vulnerable]] sigue permitiendo manipular **datos** (quitar callbacks, poner a cero el campo `Protection` de una `EPROCESS`), pero no **ejecutar** código propio en el kernel.
2. **Habilita la aplicación de la blocklist.** Como se vio en la nota 23, la lista de drivers vulnerables de Microsoft se *aplica* cuando HVCI (o Smart App Control, o el modo S) está activo. HVCI viene activado de fábrica en la mayoría de equipos Windows 11 nuevos.

```powershell
Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard |
    Select-Object SecurityServicesConfigured, SecurityServicesRunning,
                  VirtualizationBasedSecurityStatus, AvailableSecurityProperties
# SecurityServicesRunning  → 0 = ninguno · 1 = Credential Guard · 2 = HVCI
# VirtualizationBasedSecurityStatus → 0 = desactivado · 1 = activado pero NO corriendo · 2 = activado y corriendo
```

> [!warning]+ Dos campos que se confunden y llevan a conclusiones falsas
> `SecurityServicesConfigured` dice lo que la **política pide**; `SecurityServicesRunning` dice lo que de verdad **está corriendo**. <mark style="background: #FF5582A6;">Un host puede tener Credential Guard configurado y no corriendo</mark> —falta un requisito de hardware, o VBS quedó a medias— y eso es simultáneamente una vía abierta para ti y un hallazgo de informe de severidad alta.
>
> Ojo también con `AvailableSecurityProperties`, que es una **lista de capacidades del equipo**, no de servicios activos, y usa una numeración distinta (ahí el `2` es *VBS activo*, el `3` *System Guard Secure Launch* y el `4` *SMM Firmware Measurement*). Mezclar las dos escalas es el error más repetido en los scripts de enumeración que circulan; y los valores varían con la build, así que lee la documentación de la versión que tengas delante en lugar de fiarte de una tabla copiada.

# Credential Guard: lo que protege y lo que no

**Credential Guard** aísla en VTL1 (en el *trustlet* `LSAIso`) el material de credenciales que LSASS usaría en VTL0. El `lsass.exe` que ves en el administrador de tareas se convierte en un intermediario: pide operaciones criptográficas a `LSAIso` por RPC y **nunca recibe el secreto**.

| Protegido por Credential Guard | **No** protegido |
| --- | --- |
| Hashes NTLM de contraseña de dominio | Credenciales de **cuentas locales** (SAM) |
| TGT de Kerberos y su clave de largo plazo | Contraseñas en claro tecleadas en aplicaciones o navegadores |
| Credenciales de dominio del Credential Manager | Secretos de **DPAPI** y bóvedas de usuario |
| | Captura de teclado y *phishing* de credenciales |
| | Cuentas de Microsoft y credenciales de servicios locales |

> [!important]+ El matiz que decide tu plan: impide **extraer**, no **usar**
> <mark style="background: #FF5582A6;">Con Credential Guard activo sigues pudiendo **autenticarte** como el usuario desde esa máquina</mark>: pides el *pass-the-hash* o el ticket y `LSAIso` hace la operación por ti; lo que no consigues es **exportar** el hash o el TGT para usarlo en otro sitio. Operativamente, eso significa que el movimiento lateral *desde ese host* sigue siendo viable (con `Rubeus` pidiendo tickets de servicio, con SSPI, con el propio runtime de Windows), y lo que se rompe es la recolección masiva de credenciales para usarlas fuera. Confundir las dos cosas lleva a dar por muerto un camino que sigue abierto.

Y la vía que sigue funcionando para obtener material nuevo: **capturar en el momento del inicio de sesión**. Un *Security Support Provider* registrado en LSASS (al estilo de `mimilib`) ve la contraseña en claro cuando el usuario se autentica, porque ese dato entra por VTL0 antes de llegar a ninguna parte. No recuperas lo viejo; recoges lo nuevo. A cambio, registrar un SSP es una escritura en `HKLM\SYSTEM\CurrentControlSet\Control\Lsa\Security Packages`, vigilada por el [[11 - Image-load y registro - KAPC injection|callback de registro]].

# LSA protection (`RunAsPPL`): no es lo mismo

Se confunden constantemente y son controles independientes:

| | **LSA protection** (`RunAsPPL`) | **Credential Guard** |
| --- | --- | --- |
| Qué hace | Ejecuta `lsass.exe` como proceso protegido (PPL) | Saca los secretos a VTL1 |
| Contra qué protege | Abrir handles a LSASS desde userland | Extracción del secreto, aunque leas la memoria |
| Dónde se configura | `HKLM\SYSTEM\CurrentControlSet\Control\Lsa\RunAsPPL` | VBS / Device Guard |
| Se evade con | Driver de kernel, [[20 - ELAM drivers\|abuso de PPL]] | No se evade: el dato no está ahí |

Con solo `RunAsPPL`, un atacante con kernel sigue pudiendo leer LSASS y encontrar los hashes. Con Credential Guard, los hashes **no están en el espacio de direcciones de LSASS**, así que leerlo entero no sirve de nada. Son capas complementarias y conviene reportarlas por separado.

# El estado por defecto en 2026

Esto es lo que hay que saber antes de prometer nada, y está lleno de matices:

- <mark style="background: #ADCCFFA6;">**Credential Guard viene activado por defecto desde Windows 11 22H2**</mark> en dispositivos que cumplen los requisitos de licencia, hardware y software y que no se hayan configurado explícitamente para desactivarlo.
- **Solo en Enterprise y Education.** <mark style="background: #FFB8EBA6;">Windows 11 **Pro no soporta** Credential Guard</mark>, y una parte enorme del parque corporativo es Pro. Comprobar la edición es parte del inventario.
- **El activado por defecto va *sin* bloqueo UEFI**, de modo que un administrador puede desactivarlo en remoto. Es la diferencia práctica con un despliegue intencionado y bloqueado por firmware: en el primer caso, administrador + reinicio sigue siendo un camino; en el segundo, no.
- **Si estaba explícitamente deshabilitado antes de la actualización, se respeta esa configuración.** Muchas flotas actualizadas desde Windows 10 con GPO heredadas lo tienen apagado sin que nadie lo sepa.
- **LSA protection**: la referencia de Microsoft en su sesión de *default hardening* indica que se activa **solo en instalaciones limpias** de Windows 11 22H2, no en actualizaciones in-place. <mark style="background: #FFB8EBA6;">Ese punto proviene de un comentario de Microsoft en un hilo de comunidad y no de la documentación oficial</mark>: compruébalo leyendo `RunAsPPL` en el host antes de apoyarte en ello.

# Qué llevarte

| Si encuentras… | Entonces… |
| --- | --- |
| HVCI activo | Olvida el kernel: nada de BYOVD con código propio, nada de `KDMapper` |
| HVCI inactivo en hardware compatible | Camino abierto **y hallazgo de informe de severidad alta** |
| Credential Guard activo sin bloqueo UEFI | Puedes usar credenciales localmente; extraerlas exige desactivarlo y reiniciar (ruidoso, y es *tampering*) |
| Credential Guard activo con bloqueo UEFI | Da por cerrada la extracción: ve a [[33 - DCSync\|DCSync]], DPAPI, SAM o captura en el logon |
| Windows 11 **Pro** en la flota | Credential Guard no es una opción para ellos: es una recomendación de licenciamiento en el informe |
| `RunAsPPL` sin Credential Guard | Kernel → lectura de LSASS sigue dando hashes |

<mark style="background: #8000E1A6;">La lección de fondo: contra aislamiento por hipervisor no hay evasión, hay **cambio de objetivo**</mark>. Ninguna técnica de las notas 04 a 28 cruza la frontera VTL0→VTL1; lo que queda es atacar lo que sigue estando en VTL0 (DPAPI, SAM, tickets en uso, el usuario) o conseguir que el propio administrador baje el control.

Fuentes: [Microsoft — *Credential Guard overview*](https://learn.microsoft.com/en-us/windows/security/identity-protection/credential-guard/) y [*Configure Credential Guard*](https://learn.microsoft.com/en-us/windows/security/identity-protection/credential-guard/configure) · [Microsoft — *Virtualization-based security (VBS)*](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/oem-vbs) · [Microsoft — *Enable memory integrity (HVCI)*](https://learn.microsoft.com/en-us/windows/security/hardware-security/enable-virtualization-based-protection-of-code-integrity) · [Microsoft — *Configuring additional LSA protection*](https://learn.microsoft.com/en-us/windows-server/security/credentials-protection-and-management/configuring-additional-lsa-protection) · [Microsoft TechCommunity — *Default hardening in Windows 11 version 22H2*](https://techcommunity.microsoft.com/event/windowsevents/default-hardening-in-windows-11-version-22h2/3652798) · [Microsoft — *Microsoft recommended driver block rules*](https://learn.microsoft.com/en-us/windows/security/application-security/application-control/app-control-for-business/design/microsoft-recommended-driver-block-rules).
