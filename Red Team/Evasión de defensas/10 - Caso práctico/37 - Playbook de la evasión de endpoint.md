---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Playbook
Descripción: "El procedimiento de evasión de endpoint: inventariar antes de elegir técnica, distinguir defensa preventiva de detectiva y medir cada intercambio"
Fecha de actualización: 2027-01-02
Nota previa: "[[36 - Arsenal de evasión de endpoint]]"
Nota siguiente:
Area: "[[Caso práctico de evasión.base|Caso práctico]]"
---

La cadena de esta área describe sensores y técnicas por separado; [[35 - Ataque detection-aware de principio a fin|la nota 35]] las pone en **un** escenario concreto. Esta es la otra cara: <mark style="background: #ADCCFFA6;">el procedimiento, con sus ramas y su criterio de decisión, para cualquier escenario</mark> — qué se pregunta primero, qué responde cada respuesta y cuándo hay que dejar de pelear con el agente y cambiar de camino.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El inventario decide el plan, y va antes de elegir una sola técnica.** <mark style="background: #8000E1A6;">Media área se descarta en tres consultas de registro</mark>: con HVCI activo muere todo el bloque de kernel, y con `RunAsPPL` + Credential Guard + ASR en bloqueo muere LSASS. Operar sin ese paso es elegir técnicas al azar y pagar el coste de las que no aplicaban.
>
> **2 · Contra una defensa detectiva se evade; contra una preventiva se cambia de camino.** Lo que cierra caminos no son las alertas: son ASR en bloqueo, App Control en *enforce*, HVCI y la reputación de SmartScreen. <mark style="background: #FF5582A6;">Una acción que la prevención bloquea **falla y alerta**: el peor resultado posible</mark>. No se disfraza, no se hace.
>
> **3 · Cada evasión es un intercambio, y solo cuenta si lo mediste.** El criterio es de tres cubos —no se ejecutó / se ejecutó y alertó / se ejecutó y **no** alertó— y solo el tercero es evasión. Si la respuesta a «¿lo has medido?» es «lo pone el README», no lo has medido.

```mermaid
flowchart TD
    A["Nivel 1: producto<br/>servicios, procesos, drivers"] --> B["Nivel 2: políticas<br/>ASR, AMSI, PPL, DeviceGuard, WDAC"]
    B --> C{"¿Defensa<br/>preventiva activa?"}
    C -->|"HVCI"| D["Kernel MUERTO:<br/>BYOVD, KDMapper,<br/>borrado de callbacks"]
    C -->|"ASR bloqueo<br/>+ RunAsPPL + CG"| E["LSASS MUERTO:<br/>credenciales por DPAPI,<br/>ADCS, DCSync, Kerberoast"]
    C -->|"App Control<br/>enforce"| F["Nada nuevo ejecuta:<br/>LOLBAS y binarios firmados"]
    C -->|"Solo detectivas"| G["Se puede evadir:<br/>seguir al nivel 3"]
    D --> H["Nivel 3 (solo si hace falta):<br/>hooks, minifilter, ETW-TI"]
    E --> H
    F --> H
    G --> H
    H --> I{"¿Hay hooking<br/>de userland?"}
    I -->|"No, y ETW-TI presente"| J["Unhooking NO aporta:<br/>solo añade un PROTECTVM.<br/>El esfuerzo va a pila y memoria"]
    I -->|"Sí"| K["Syscalls indirectos<br/>+ Halo's/Tartarus Gate"]
    J --> L["Loader: in-process<br/>+ memoria respaldada por imagen<br/>+ spoofing de pila"]
    K --> L
    L --> M["MEDIR en lab:<br/>Moneta, PE-sieve,<br/>Hunt-Sleeping-Beacons"]
    M -->|"Rojo"| N["Arreglar antes de operar:<br/>rojo en tu lab = rojo<br/>en el cliente"]
    M -->|"Limpio"| O{"¿La acción siguiente<br/>cruza el umbral?"}
    O -->|"Sí"| P["Tres opciones: aceptar,<br/>ESPERAR a que recicle,<br/>o cambiar de método"]
    O -->|"No"| Q["Ejecutar y volver a O"]
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `HKLM\SOFTWARE\Microsoft\AMSI\Providers` con un solo CLSID `{2781761E-…}` | Solo Defender está enganchado en el pipeline de scripting | <mark style="background: #FFB86CA6;">La consulta más rentable del inventario y casi nadie la hace</mark>: tres proveedores es un entorno mucho más duro que uno |
| `AttackSurfaceReductionRules_Actions` = `2` | **Auditoría**, no bloqueo | La acción se ejecuta y queda registrada. Es la diferencia entre fallar y ser visto, y es un hallazgo de informe por sí sola |
| `AttackSurfaceReductionRules_Actions` = `1` | **Bloqueo** | Regla 2: no lo intentes. Cambia de camino antes de generar el evento |
| `RunAsPPL=1` o Credential Guard activo | LSASS fuera de alcance | Intentar el volcado **falla y alerta**. Ve a DPAPI, ADCS, DCSync o Kerberoasting, que no generan un solo handle a `lsass.exe` |
| `HypervisorEnforcedCodeIntegrity` activo | HVCI: la firma de código de kernel la valida el hipervisor | <mark style="background: #FF5582A6;">El *manual mapping* de `KDMapper` deja de funcionar</mark>. Queda escritura de datos, no código propio en kernel |
| HVCI **apagado** en la flota | La aplicación de la blocklist depende de él | BYOVD sigue siendo viable en Windows 10 y hardware antiguo — y que esté apagado **ya es el hallazgo**, lo exploten o no |
| `CodeIntegrity/Operational` Event ID **3077** | Un driver cayó por la blocklist | Es a la vez cómo lo diagnosticas y cómo te cazan. El 3076 es el equivalente en auditoría |
| `WdFilter` en altitud **328010** | Grupo *FSFilter Anti-Virus* (320000–329999) | Te sitúa al EDR en el orden del stack de ficheros. Sysmon y los monitores viven más arriba (360000–389999) |
| Prólogo distinto de `4C 8B D1 B8` en una `Nt*` | Hook: `E9` detour · `FF 25` salto indirecto · `68…C3` · `CC` breakpoint · `49 BA…FF E2` absoluto | La lista de funciones enganchadas es la lista de lo que estás a punto de disparar **antes de disparar nada** |
| `NtdllDefWindowProc_A` o `NtGetTickCount` «enganchadas» | <mark style="background: #FFB8EBA6;">Nunca tuvieron el prólogo de syscall stub</mark>: no entran al kernel | Falso positivo de medición. Valida que el SSN leído es coherente: en una `ntdll` limpia son **monótonos crecientes** con la dirección, que es la base de `Halo's Gate` |
| Mediste los hooks en `notepad.exe` y no viste ninguno | Muchos productos enganchan más en `powershell.exe`, `winword.exe`, `rundll32.exe` | Error de medición. Repite en los anfitriones que vas a usar de verdad |
| Usaste `GetProcAddress` para resolver la dirección | Esa API también es enganchable | El producto puede devolverte un trampolín limpio y no verás nada. Resuelve desde el EAT a mano |
| `RtlLookupFunctionEntry` devuelve `NULL` en tu marco | Sin `.pdata` el recorrido **termina ahí** | Es literalmente la línea que te delata: tu shellcode, tu DLL reflectiva y tu BOF viven en memoria no respaldada por imagen |
| El EDR registra `unbacked_rwx` o `proxy_call` | Marco no respaldado **y** escribible · la pila aparenta una llamada legítima pero los marcos no encajan | El segundo es **spoofing mal hecho**: una pila incoherente es tan anómala como una que termina en shellcode |
| Tu pila termina en cero (estilo `ThreadStackSpoofer`) | Rompe el recorrido en vez de hacerlo creíble | <mark style="background: #FF5582A6;">«Pila que termina en cero» es tan sospechoso como «pila que termina en shellcode»</mark>. Desincronización con *gadget*, no marcos sintéticos sueltos |
| Tu implante casca en la siguiente llamada que usa SSE | `RSP` desalineado | La convención x64 exige **16 bytes** de alineamiento en la entrada de cada función. Es el bug número uno de las implementaciones caseras de spoofing, y el fallo es silencioso |
| Usas BeaconGate / Sleepmask-VS con la configuración por defecto | El spoofing de `Draugr`, de fábrica en Cobalt Strike desde junio de 2025 | <mark style="background: #FFB8EBA6;">Lo que viene de fábrica en el C2 más usado es lo que más incentivo tienen los vendors en detectar</mark>. Envejecerá como el perfil *malleable* de ejemplo |
| Dos `NtProtectVirtualMemory` por ciclo de sueño | Ekko, Cronos y Foliage alternan `RX`↔`RW` para cifrarse | No hace falta reconocer el cifrado: **basta con contar**. Un proceso que cambia permisos de la misma región cada 60 s indefinidamente es un patrón periódico perfecto |
| `Moneta` marca tu proceso en rojo en tu propio lab | Region *unbacked*, `RWX`, cabecera PE huérfana o hilo con inicio no respaldado | También lo marcará el EDR del cliente. Es la prueba de humo más barata que existe y mucha gente se la salta |
| `clr.dll` cargado en un proceso cuyo PE no declara el runtime | Correlación de `Sysmon` EID 7 con la cabecera del anfitrión | El indicador estrella de `execute-assembly`. Elegir un proceso sacrificial **que ya sea .NET** lo elimina: es el ajuste de una línea con más retorno del bloque |
| El ensamblado sigue en memoria tras ejecutarlo | <mark style="background: #FF5582A6;">Un ensamblado cargado en el `AppDomain` por defecto **no se puede descargar**</mark> | Cualquier volcado posterior contiene el nombre de tus herramientas y a menudo sus argumentos. `AppDomain` separado, o `Donut` |
| Pusiste `COMPlus_ETWEnabled=0` y no `DOTNET_` | El prefijo canónico desde .NET 6 es `DOTNET_` | El legacy aún se soporta, pero comprueba cuál lee tu runtime en vez de copiar la guía |
| Tu tooling corre sobre .NET Framework | *Write-Xor-Execute* por defecto llegó en **.NET 7** | No te aplica: ni el beneficio (menos `RWX` propio) ni la pérdida (menos ruido legítimo de `RWX` como tapadera) |
| `Zone.Identifier` con `ZoneId=3` | Procedencia «internet» | La marca no hace nada sola: su valor está en quién la lee. SmartScreen evalúa reputación, Office bloquea macros, AMSI eleva el escrutinio |
| Extraes con 7-Zip y el fichero sale `ZoneId=0` | `CVE-2026-58052`: un registro RAR5 llamado `:Zone.Identifier:$DATA` no casa con la guarda de nombre exacto, pero NTFS lo resuelve al mismo *stream* | <mark style="background: #8000E1A6;">No es que la marca no se propague: es que la **sobrescribes** con la que tú eliges</mark>. Las fuentes discrepan del rango afectado: comprueba la versión del objetivo, no el rango publicado |
| Montaste una ISO para romper la propagación | *«Proceso de usuario monta una ISO»* y *«ejecutable lanzado desde unidad montada recientemente»* son detecciones maduras | Has quitado una barrera de tres y **has añadido un indicador nuevo**. MOTW, escáner estático y comportamiento siguen en pie |
| `EnableCertPaddingCheck` ausente del registro | La corrección de `CVE-2013-3900` quedó **opt-in** porque rompía software legítimo | En la gran mayoría de hosts la comprobación estricta no está activa. Es una línea de tu inventario y un hallazgo si falta |
| SmartScreen bloquea un binario limpio y nuevo | Hash nunca visto, publicador sin historial | <mark style="background: #FF5582A6;">La reputación es un bypass perceptual **imposible**</mark>: no hay telemetría que silenciar ni hook que quitar. La única forma de evadirla es no presentarle nada que evaluar |
| Tu Mythic lleva `killdate` sin tocar | `default_value=365` | Tu agente vive **un año**. Y en Cobalt Strike la fecha se fija en el *team server*, no en el implante: un beacon de otro servidor no la lleva, y sin perfil Malleable no se embebe nada |
| El `kill_date` aparece en la config extraída del beacon | Elastic lo publica entre los campos que recupera | Si te cazan la muestra, el defensor sabe cuándo termina tu ejercicio |
| El payload se entregó antes de que nadie hiciera clic | <mark style="background: #FFB86CA6;">Los escáneres de correo recorren los enlaces antes que el destinatario</mark> | Se lo entregaste al defensor. El filtro va en el redirector —IP, `User-Agent`, ventana— no en el binario |
| Consultas de entorno agrupadas justo antes de una asignación de memoria | La firma del *environmental keying* | Blob de alta entropía + stub pequeño, y un veredicto limpio en sandbox que por sí mismo es sospechoso |
| El cliente detonó tu artefacto y dio «limpio», pero funcionó en su red | Su cobertura de análisis no detecta lo dirigido específicamente a ellos | Hallazgo estructural, de los que cambian presupuesto |
| LDAP masivo desde una estación de trabajo | La señal más fiable de reconocimiento de AD | <mark style="background: #FF5582A6;">El punto más ruidoso de una operación bien hecha no es ninguna técnica de evasión de endpoint</mark>: es el recon de Active Directory |
| El cliente está migrando a **WESP** | GA el 17 de noviembre de 2026; adopción por vendor, sin plazo de migración | Durante 2027 conviven los dos modelos. Y **sigue habiendo un driver debajo**: mueve la lógica a userland, no elimina el sensor. No esperes un retorno de las evasiones clásicas |

> [!danger]+ Control de alcance
> Dos bloques de este procedimiento no se tocan sin autorización explícita y por escrito. **Desarmar el agente** —BYOVD, descarga de minifilter, borrado de callbacks, `EDRSilencer`— es una acción destructiva sobre un control de seguridad del cliente: puede dejar máquinas desprotegidas, provocar BSOD (estás escribiendo en memoria de kernel con un driver vulnerable) y romper su cumplimiento normativo. Exige ventana acordada y plan de restauración verificado. Y la **firma de código**: usar un certificado robado o que suplante a una organización real <mark style="background: #FF5582A6;">no es evasión, es falsificación de identidad</mark> y queda fuera de cualquier regla de enfrentamiento razonable; se firma con un certificado propio y atribuible, o no se firma. Añade dos reglas de higiene que no son opcionales: **nunca subas tu implante a VirusTotal** —eso es publicarlo— y haz la bisección de firmas en una VM sin red, porque `MpCmdRun` con protección en la nube **envía la muestra a Microsoft**. Marco en [[01 - Reglas, legalidad y conducta]] y [[04 - Pre-engagement II - RoE y kick-off]].

# Fase 0 · El inventario, en tres niveles y por coste

No es preparación: es la fase que determina todas las demás, y se hace con las consultas más baratas que existan.

| Nivel | Privilegio | Qué responde | Coste |
| - | - | - | - |
| **1 · Producto** | Usuario raso | Qué agente, qué versión, qué drivers | Casi nulo |
| **2 · Políticas** | Usuario raso / admin | Qué está en bloqueo y qué solo audita | Bajo, con excepciones |
| **3 · Sensores vivos** | Admin / kernel | Qué callbacks, minifilters y sesiones ETW hay activos | Medio-alto |

Casi siempre se para en el 2. El 3 solo compensa cuando vas a hacer algo caro y necesitas saber **exactamente** quién te mira.

Un EDR no puede esconder su propio agente —tiene que arrancar en boot y vivir en `Program Files`—, así que los servicios, los procesos y los drivers registrados lo delatan con una consulta al SCM, que es ruido de fondo. <mark style="background: #FF5582A6;">Lo que no se hace es dropear `SharpEDRChecker.exe` para averiguar si hay un EDR</mark>: ese binario no lo firma nadie, tiene firmas públicas y su único trabajo es tocar exactamente lo que el agente vigila. Úsalo como diccionario de nombres, no como ejecutable en el objetivo; si hace falta automatizarlo, que sea un BOF dentro del agente.

# Fase 1 · De inventario a decisión

El inventario solo vale si se traduce en una elección, y la traducción es mecánica:

| Lo que encuentras | Clase de bypass que queda |
| - | - |
| Solo Defender, ASR sin configurar, sin Sysmon | Casi cualquier cosa; el hooking apenas existe |
| **ASR en bloqueo** (LSASS, hijos de Office, USB) | Hay que **no hacer** la acción, no disfrazarla |
| `RunAsPPL=1` o Credential Guard | Credenciales sin tocar LSASS |
| **HVCI** activo | Nada de kernel; todo en userland |
| **WDAC** en *enforce* | *Living off the land*, proxy de binarios firmados |
| Sysmon + reenvío a SIEM | Importa el **volumen**, no el sigilo puntual |
| Agente de terceros con driver propio + ETW-TI | Solo quedan perceptuales y de clasificación |

Y el orden de preferencia entre clases, que es lo que decide cuánto dura tu técnica: <mark style="background: #8000E1A6;">**perceptual > configuración > clasificación > lógico**</mark>. Un perceptual significa silencio total porque el dato no existe; un lógico vive de una exención concreta y se rompe cuando la parchean.

# Fase 2 · Perfilar el sensor, no el producto

El inventario dice qué producto hay; el perfilado dice **qué recoge, sensor a sensor**. Es la diferencia entre saber que hay un EDR y saber de qué es ciego, y casi todo se hace **en tu lab, antes del engagement**: durante la operación solo se ejecutan las tres o cuatro consultas baratas.

La comprobación con mejor relación valor/riesgo de toda el área es el **escaneo de prólogos en tu propia `ntdll`**: lectura de tu propia memoria, sin privilegios, sin tocar nada, y devuelve la lista de funciones vigiladas del producto. Cruzada con la tabla función→técnica, te dice qué estás a punto de disparar antes de disparar nada.

La fila que más decide de toda la matriz es **ETW-TI**: si el producto lo consume, las técnicas de userland dejan de ser suficientes y hace falta el combo completo. Y de ahí sale la inversión de prioridades que contradice a casi todo blog de 2022: <mark style="background: #FFB86CA6;">si no hay hooking y sí hay ETW-TI, el unhooking no aporta nada y parchear `ntdll` solo añade un `PROTECTVM` gratis</mark>. El esfuerzo va a pila de llamadas y a clasificación de memoria.

# Fase 3 · Construir el loader con las cuatro piezas

El combo que define el tradecraft de endpoint en 2026 es **syscalls indirectos + spoofing de pila + memoria respaldada por imagen + enmascaramiento en reposo**. Las cuatro atacan señales distintas y ninguna basta sola: los indirectos arreglan el `RIP` del syscall, el spoofing arregla el recorrido, el *module stomping* arregla la clasificación de la región y el *sleep masking* arregla la ventana de escaneo. Quitar cualquiera deja en pie una señal de alta fidelidad.

La pieza que la gente subestima es la tercera, y es la de mejor relación coste/beneficio. El problema no es esconder una región anómala: es **dejar de tener una región anómala**. Si el código vive en la `.text` de una DLL legítima (*module stomping*) o en una sección `RWX` que ya existía (*Mockingjay*), la región se clasifica como `Mapped Exe` y desaparecen a la vez el indicador *unbacked*, el `RWX` privado y la necesidad de cambiar permisos.

> [!important]+ La pregunta antes de añadir cifrado en reposo
> <mark style="background: #8000E1A6;">El *sleep obfuscation* es la solución correcta a un problema que a menudo no deberías tener</mark>: es imprescindible si tu implante es shellcode en memoria privada, e innecesario si consigues vivir en memoria respaldada por imagen. Y tiene factura propia: los dos `PROTECTVM` por ciclo convierten al implante que se escondía de un escaneo puntual en un patrón periódico perfecto. Binary Defense midió que Foliage, Ekko y Cronos se detectan de forma razonablemente consistente por esa huella de permisos.

El *call-time spoofing* tampoco es gratis, y conviene no sobrevender lo que hace: **es un bypass de clasificación, no perceptual**. El evento se emite igual, la memoria sigue siendo no respaldada, el hilo sigue teniendo un `StartAddress` anómalo que `NtQueryInformationThread` devuelve sin tocar la pila, y los sensores que no capturan pila —el minifilter, el filtro de red, los callbacks de proceso— no se enteran de nada.

# Fase 4 · Ejecutar el trabajo sin pagarlo dos veces

La inyección es donde converge todo, porque genera telemetría de handles, memoria, hilos y pila a la vez. La cadena clásica —`OpenProcess`, `VirtualAllocEx`, `WriteProcessMemory`, `CreateRemoteThread`— son **cuatro indicadores independientes de alta fidelidad en cuatro llamadas**. Todo el catálogo moderno consiste en quitar filas de esa tabla, y cada familia quita unas y paga otras: los BOF eliminan tres pasos pero **acumulan toda la huella en un proceso de larga vida** y, si el BOF revienta, te llevas el agente; *threadless injection* y *pool party* eliminan el hilo nuevo pero mantienen el handle; el *sideloading* lo limpia casi todo y paga con disco y firma.

Para C# la jerarquía está clara, y cada escalón hacia abajo añade entre dos y cuatro eventos de alta fidelidad: **(1)** BOF o nativo si existe · **(2)** tooling desde tu máquina a través de un túnel · **(3)** .NET in-process con AMSI y ETW silenciados sin parche y un `AppDomain` descargable · **(4)** `execute-assembly` clásico, y solo si el proceso sacrificial ya es .NET. <mark style="background: #FF5582A6;">El salto del (3) al (4) es el más caro de todos</mark>.

Y hay una frontera que ninguna técnica de esta fase cruza: **la telemetría del trabajo en sí**. Rubeus pide tickets, Certify habla con la CA, SharpHound consulta LDAP masivamente. Eso se resuelve con el tradecraft del dominio correspondiente, no con el del runtime.

# Fase 5 · El punto de decisión, y la opción que es gratis

Llega un momento en que la acción siguiente cruzaría el umbral de *scoring*. Hay exactamente tres salidas:

- **Aceptar la detección** y correr más que la respuesta. Viable solo si el objetivo está a dos pasos y hay plan de salida.
- **Esperar.** El agente correla eventos dentro de una ventana temporal: con *sleep* largo y *jitter* el estado recicla y el score vuelve a cero. <mark style="background: #ADCCFFA6;">Es gratis y casi siempre es la respuesta correcta</mark> — el tiempo es una herramienta, no una espera.
- **Cambiar de método.** Casi siempre existe: si HVCI cierra el kernel, el objetivo se consigue por identidad (consola de gestión, ADCS, delegación) en vez de por endpoint.

## Límites de alcance

Este playbook cubre el endpoint. El perímetro de red —llegar hasta el host, y el canal de salida del implante— está en [[12 - Playbook de la evasión de perímetro]], y es un problema distinto con otras herramientas. La parte de credenciales, ADCS y movimiento lateral que aparece aquí como alternativa a LSASS pertenece a los playbooks de Active Directory. Los *guardrails* que atan el payload al alcance autorizado están en [[28 - Guardrails de ejecución y alcance del payload]], y son obligatorios, no refinamiento.

# Criterio de abandono

1. **HVCI activo.** Todo el bloque de kernel está muerto: no lo recorras. Y si está apagado, eso ya es el hallazgo.
2. **La defensa es preventiva, no detectiva.** ASR en bloqueo, App Control en *enforce* o reputación: la acción fallaría **y** alertaría. Cambia de camino, no de ofuscación.
3. **LSASS está triplemente cerrado.** No intentes el volcado. DPAPI, ADCS, DCSync y Kerberoasting no generan un solo handle a `lsass.exe`.
4. **`Moneta` o `PE-sieve` marcan tu implante en tu propio lab.** Arréglalo antes de operar: rojo en el lab es rojo en el cliente.
5. **No lo has medido.** Si no puedes decir «se ejecutó y no alertó» con telemetría delante, no tienes una evasión: tienes un README.
6. **No hay autorización escrita para tocar el agente.** El apartado de kernel no existe, con ventana acordada o sin ella.
7. **Necesitas matar el EDR para avanzar.** <mark style="background: #8000E1A6;">Eso suele ser un problema de tradecraft, no de privilegios</mark>. Es más barato coexistir, no generar los eventos y operar desde fuera del host.
8. **El camino pasa por identidad y AD, no por el host.** En un entorno bien defendido es lo normal: toda esta área sirve para **no quemarte mientras lo recorres**, no para abrirlo.
9. **Ya tienes la matriz de visibilidad rellenada.** <mark style="background: #FFB86CA6;">Es el entregable</mark>: «ETW-TI no está en el autologger», «el minifilter no tiene instancia en `D:`», «la regla ASR de LSASS estaba en auditoría en 340 de 1.200 endpoints». Cada fila es una recomendación verificable, y vale más que la mitad de la operación.

> [!info]+ Las notas que sostienen cada fase
> **Qué es un EDR y su mapa de telemetría**: [[00 - Anatomía de un EDR]] · [[01 - Mapa de telemetría de Windows]] · **Cómo se construye una detección y las cuatro clases de bypass**: [[02 - Cómo se construye una detección]] · [[03 - Tipos de bypass y la cadena de evasión]] · **El inventario en tres niveles**: [[04 - Enumerar las defensas del objetivo]] · **Hooks y syscalls**: [[04 - Function-hooking DLLs]] · [[05 - Unhooking y remapping de ntdll]] · [[06 - Syscalls directos e indirectos]] · **Callbacks de kernel**: [[07 - Notificaciones de creación de proceso e hilo]] · [[08 - Command-line y PPID spoofing]] · [[09 - Manipulación de la imagen de proceso]] · [[10 - Object callbacks y robo de handles]] · [[11 - Image-load y registro - KAPC injection]] · **Ficheros y red**: [[12 - Minifilter drivers de filesystem]] · [[13 - Filtros de red y WFP]] · **ETW y la frontera**: [[14 - Event Tracing for Windows]] · [[15 - Evasión de ETW]] · [[16 - EtwTi y Protected Processes]] · **Estático, scripts y arranque**: [[17 - Scanners de firmas y YARA]] · [[18 - AMSI - cómo funciona y cómo se evade]] · [[19 - Hooking sin parches - hardware breakpoints y VEH]] · [[20 - ELAM drivers]] · **Tradecraft**: [[21 - Call-stack spoofing]] · [[22 - Sleep obfuscation y escáneres de memoria]] · [[23 - BYOVD y kill del EDR]] · [[24 - Reconocimiento de defensas y perfilado del EDR]] · [[25 - Inyección moderna y EDR blinding]] · [[26 - Ejecución in-process de .NET y CLR]] · [[27 - Firma, reputación y Mark-of-the-Web]] · [[28 - Guardrails de ejecución y alcance del payload]] · **Prevención moderna**: [[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control]] · [[30 - Reglas ASR y hardening de Defender]] · [[31 - Credential Guard, VBS y HVCI]] · [[32 - Tamper protection y el fin del kill del agente]] · **Linux**: [[33 - Telemetría de Linux - auditd, eBPF y los sensores modernos]] · [[34 - Evasión de sensores eBPF y rootkits de observabilidad]] · **El caso trabajado y el arsenal**: [[35 - Ataque detection-aware de principio a fin]] · [[36 - Arsenal de evasión de endpoint]]
>
> **Transversales**: [[12 - Playbook de la evasión de perímetro]] · [[01 - Reglas, legalidad y conducta]] · [[04 - Pre-engagement II - RoE y kick-off]] · [[06 - Cómo redactar un hallazgo]] · [[08 - Cómo te ve el defensor]]
