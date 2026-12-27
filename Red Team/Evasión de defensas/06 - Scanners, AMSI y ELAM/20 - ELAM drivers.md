---
tags:
  - Evasion
  - Windows
  - EDR
  - Kernel
Descripción: "El driver que arranca antes que los demás: casi irrelevante como sensor, decisivo porque es la puerta de entrada a PPL y por tanto a ETW-TI"
Fecha de actualización: 2026-12-26
Nota previa: "[[19 - Hooking sin parches - hardware breakpoints y VEH]]"
Nota siguiente: "[[21 - Call-stack spoofing]]"
Area: "[[Scanners AMSI y ELAM.base|Scanners, AMSI y ELAM]]"
---

**ELAM** (*Early Launch Anti-Malware*) es el componente del que más se habla sin entender para qué sirve. Como sensor de detección es casi irrelevante para un pentester: <mark style="background: #ADCCFFA6;">es un driver *boot-start* que Windows carga **antes** que los demás drivers de arranque, para que el antimalware pueda clasificar cada uno como bueno, malo o desconocido y decidir si se inicializa</mark>. Si no estás cargando un driver en el arranque —y casi nunca lo estás— no te afecta.

Su importancia real es otra, y es grande: <mark style="background: #FFB86CA6;">ELAM es el **mecanismo de certificación** que permite a un vendor ejecutar su servicio como proceso protegido de nivel antimalware</mark>. Sin ELAM no hay PPL; sin PPL no hay consumo de [[16 - EtwTi y Protected Processes|ETW-TI]] ni resistencia a que mates el agente. Entender esta nota es entender dónde está la raíz de las dos barreras más duras del área.

# Qué hace como sensor, en concreto

El flujo de arranque se parte en dos: primero el *boot loader* carga el driver ELAM, y después, mientras se inicializan los drivers *boot-start*, el kernel pide al ELAM un veredicto por cada uno.

```mermaid
flowchart TD
  WL[Winload] --> HIVE["Carga el hive ELAM<br/>HKLM\\ELAM\\&lt;Vendor&gt;"]
  HIVE --> ELAM["Driver ELAM del vendor<br/>(WdBoot.sys, CSBoot, SentinelELAM…)"]
  ELAM --> REG["IoRegisterBootDriverCallback"]
  REG --> LOOP{"Por cada driver boot-start"}
  LOOP --> CB["Callback de clasificación"]
  CB --> VER["KnownGood / Unknown /<br/>KnownBadBoot / KnownBad"]
  VER --> POL{"DriverLoadPolicy"}
  POL -->|permitido| INIT[Se inicializa]
  POL -->|denegado| SKIP[No se inicializa]
```

El driver se registra con `IoRegisterBootDriverCallback` y su callback devuelve una de cuatro clasificaciones (`BdCbClassificationKnownGoodImage`, `…UnknownImage`, `…KnownBadImageBoot`, `…KnownBadImage`). Quién acaba cargándose lo decide una política del sistema:

```text
HKLM\System\CurrentControlSet\Control\EarlyLaunch\DriverLoadPolicy
```

> [!warning]+ No te fíes de las tablas de valores que circulan
> <mark style="background: #FF5582A6;">Las fuentes públicas **se contradicen** sobre qué valor numérico corresponde a cada política y cuál es el defecto</mark> (hay tablas de foro que dan `8` como «solo buenos» y otras que dan `3` como defecto). Lo que sí está claro y es lo que importa operativamente: la política por defecto de Windows es **permisiva con los drivers desconocidos** — un driver que el ELAM no reconoce **se carga igual**, porque bloquear desconocidos rompería medio ecosistema de hardware. Lee el valor del host con `Get-ItemProperty` en vez de asumirlo, y si vas a apoyar una decisión en él, verifícalo contra la build concreta.
>
> Documentación: [Microsoft — *ELAM driver requirements*](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/elam-driver-requirements).

Las firmas que el ELAM usa para clasificar no pueden estar en un fichero (el filesystem aún no está disponible del todo), así que viven en un **hive propio** que Winload carga en memoria: `HKLM\ELAM\<Vendor>\`, con hasta tres blobs por vendor (`Measured`, `Policy`, `Config`).

# La parte que de verdad importa: ELAM es la llave de PPL

Aquí está el mecanismo que hay que llevarse de esta nota. Un driver ELAM se compila con un **recurso** especial, `MSElamCertificateInfo` (localizable en el PE como la sección/recurso `MicrosoftELAMCertificateInfo` → `MSELAMCERTINFOID`), que contiene los **hashes TBS de los certificados** con los que el vendor firma su servicio de userland, junto con el EKU correspondiente.

El sistema lo instala con `InstallELAMCertificateInfo`, y a partir de ahí: <mark style="background: #8000E1A6;">un servicio firmado con un certificado que aparezca en el recurso del ELAM puede arrancar como **`PsProtectedSignerAntimalware`**</mark>. Ese es el puente completo:

```text
Certificado ELAM de Microsoft
        └── firma el driver ELAM  ──┐
                                    ├── recurso MSElamCertificateInfo (hash TBS + EKU)
        └── firma el servicio AV  ──┘
                                    └── el servicio arranca como PPL Antimalware
                                              └── puede consumir ETW-TI
                                              └── no se le puede abrir un handle con TERMINATE
```

CrowdStrike documentó un detalle que explica por qué esto es atacable: <mark style="background: #FFB8EBA6;">el kernel solo necesita **encontrar el recurso**; el driver ELAM no tiene por qué contener código funcional</mark>, basta con que sea una imagen PE válida con ese recurso dentro.

## El ángulo ofensivo: traerte tu propio ELAM

De ahí sale la familia de técnicas más interesante de esta nota. Si consigues registrar un driver ELAM cuyo recurso contenga el hash de **tu** certificado, puedes lanzar **tu** proceso como PPL antimalware — y con eso:

- Te vuelves inmune a que lo mate un administrador normal.
- Puedes abrir handles contra otros procesos PPL del mismo nivel o inferior, incluido `lsass.exe` con `RunAsPPL`.
- Puedes crear sesiones de traza sobre proveedores restringidos.

El precio: cargar un driver requiere `SeLoadDriverPrivilege` y, sobre todo, pasar **Code Integrity** — un driver sin firmar no carga con *Secure Boot*, y con [[31 - Credential Guard, VBS y HVCI|HVCI]] el listón sube otro escalón. En la práctica esto solo es viable con un driver firmado legítimo y vulnerable ([[23 - BYOVD y kill del EDR|BYOVD]]) o en entornos sin Secure Boot.

> [!info]+ Las tres investigaciones que hay que conocer
> - **`PPLdump`** (itm4n) — no toca ELAM: abusa de un secuestro de DLL dentro de un proceso que ya es PPL para ejecutar código en su contexto y volcar `lsass.exe` protegido. Demuestra que PPL protege contra *acceso externo*, no contra *ejecución interna*.
> - **`PPLFault`** (Gabriel Landau, Elastic) — explota el gestor de ficheros en la nube y el *pagefile* para hacer que un proceso PPL mapee código atacante, rompiendo la garantía de integridad del propio nivel de protección.
> - **El trabajo de Jonathan Johnson sobre ELAM y Threat-Intelligence** — la demostración práctica de que registrar un ELAM propio permite consumir ETW-TI, que es la forma honesta de auditar tu huella en ese proveedor desde un lab.
>
> Ninguna es tradecraft de rutina. Son las referencias que explican **por qué** PPL es una barrera fuerte pero no absoluta, y las que citarás si un cliente pregunta si su configuración PPL le protege de verdad.

# Qué significa para tu operación

Ordenado por utilidad:

1. **Como sensor, ignóralo** salvo que vayas a cargar un driver en el arranque. Tu shellcode y tu beacon no pasan por ELAM.
2. **Como indicador de reconocimiento, es excelente.** La presencia de `WdBoot`, `CSBoot`, `SentinelELAM` o equivalentes en los servicios *boot-start* identifica al producto y, más importante, **confirma que su servicio corre como PPL** — lo que te dice de antemano que no vas a poder matarlo ni abrirle handles, y que probablemente consume ETW-TI. Es parte del [[04 - Enumerar las defensas del objetivo|inventario de nivel 1]].
3. **Como superficie de ataque, es una vía de alto coste.** La cadena ELAM→PPL es real y se ha explotado, pero vive en el mismo terreno que BYOVD: administrador, driver, Code Integrity y mucho ruido.

<mark style="background: #ADCCFFA6;">La lección transferible es que las defensas más duras de Windows no se apoyan en detección sino en **criptografía y jerarquía de confianza**</mark>: PPL, Code Integrity, HVCI y WDAC no intentan reconocerte, intentan que tu código no pueda llegar al sitio desde el que haría daño. Contra eso no hay firma que romper — hay que encontrar un eslabón firmado y vulnerable, o no ir por ahí.

Fuentes: Matt Hand, *Evading EDR* cap. 10 · [Microsoft — *ELAM driver requirements*](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/elam-driver-requirements) · [Microsoft — *Early launch antimalware*](https://learn.microsoft.com/en-us/windows-hardware/drivers/install/early-launch-antimalware) · [Microsoft — `IoRegisterBootDriverCallback`](https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntddk/nf-ntddk-ioregisterbootdrivercallback) · [Microsoft — `InstallELAMCertificateInfo`](https://learn.microsoft.com/en-us/windows/win32/api/sysinfoapi/nf-sysinfoapi-installelamcertificateinfo) · [CrowdStrike — *Protected Processes Part 3: Windows PKI Internals*](https://www.crowdstrike.com/en-us/blog/protected-processes-part-3-windows-pki-internals-signing-levels-scenarios-signers-root-keys/) · [tofile.dev — *Experimenting with Protected Processes and Threat-Intelligence*](https://blog.tofile.dev/2020/12/16/elam) · [itm4n/PPLdump](https://github.com/itm4n/PPLdump) · [Elastic Security Labs — *PPLFault*](https://www.elastic.co/security-labs).
