---
tags:
  - Active-Directory
  - Windows
  - Pentesting/Post-Explotacion
Descripción: "El encuadre operativo de CRTO: por qué no lanzas impacket desde Kali contra el DC sino desde un implante, y cómo las técnicas del área se ejecutan y pivotan desde un C2"
Fecha de actualización: 2026-11-23
Nota previa: "[[04 - Introducción a la enumeración y ataques en AD]]"
Nota siguiente: "[[06 - Reconocimiento y enumeración externa]]"
Area: "[[AD Enumeración.base|Enumeración]]"
---

Las notas de esta área muestran los comandos "en crudo" —`impacket-GetUserSPNs`, `nxc`, `certipy` desde Linux contra el DC—. Eso encaja en un lab o en un pentest interno con tu equipo enchufado a la red. <mark style="background: #ADCCFFA6;">Un red team realista opera desde un **implante** sobre un host ya comprometido, no conectando tu Kali directamente al Domain Controller</mark>. Esta nota es el encuadre: cómo se traslada lo que lees en el área al modelo de un C2. El ejemplo es **Cobalt Strike** (la herramienta de CRTO), pero el modelo —contexto de identidad, ejecución en memoria, pivoting— se repite en Sliver, Mythic o Havoc. La herramienta en sí y la evasión de EDR a fondo son una fase aparte del vault; aquí va el *modelo de ejecución*, no el tradecraft de evasión.

# El implante, no la terminal

Un *implante* (en Cobalt Strike, un `Beacon`) es un proceso en el host comprometido que hace *check-in* periódico contra tu servidor (HTTP/S o DNS hacia fuera; SMB/TCP entre hosts internos), con `sleep` y `jitter` para no parecer un canal constante. No tienes una shell en vivo: **encolas trabajos** que el implante ejecuta y cuyo resultado recoge en el siguiente check-in. <mark style="background: #FFB86CA6;">La regla que gobierna todo es hacer el trabajo en memoria y en el propio proceso del implante siempre que se pueda</mark>, porque cada proceso nuevo y cada fichero en disco es una oportunidad para el EDR.

# Bridge 1 — con qué identidad actúas

En Linux pasas `-u user -p pass` a cada comando. En un implante la identidad es el **contexto de seguridad del token** de la sesión, y el C2 ofrece primitivas para asumir la que te interesa: suplantar el token de otro proceso, inyectar un ticket Kerberos obtenido, o usar un hash en lugar de una contraseña (las verbas concretas están en la [documentación de Cobalt Strike](https://hstechdocs.helpsystems.com/manuals/cobaltstrike/current/userguide/content/topics/post-exploitation_security-contexts.htm)).

Lo que de verdad hay que tener presente no es la sintaxis, sino la lección que ya está en el área: <mark style="background: #8000E1A6;">el **logon type** y si tu credencial queda cacheada en el host determinan tu exposición</mark>, igual que en el movimiento lateral directo. Esa mecánica —qué deja rastro, qué credencial queda volcable— está en [[44 - Movimiento lateral]] y el problema de que no viaje al segundo salto, en [[46 - El problema Double Hop de Kerberos]]. El material (hash/ticket) sale de [[15 - Pass the Hash (PtH)]] y [[16 - Pass the Ticket (PtT)]].

# Bridge 2 — ejecutar el arsenal del área sin tocar disco

El área usa dos familias de herramientas; desde un implante se ejecutan así:

- **Herramientas .NET de Windows** (`Rubeus`, `Certify`, `SharpHound`, `SharpSCCM`): se cargan y corren **en memoria** con `execute-assembly`, sin escribirlas en disco. Así se lanzan el [[26 - Kerberoasting|Kerberoasting]], la enumeración de [[38 - Enumeración de ADCS|ADCS]] o la [[01 - Recolección con SharpHound|colección de BloodHound]].
- **Herramientas de Linux** (`impacket`, `certipy`, `nxc`, `ntlmrelayx`): no corren en el host Windows. <mark style="background: #FF5582A6;">Se tunelizan</mark>: el implante abre un proxy **SOCKS**, y con `proxychains` lanzas esas herramientas desde tu caja **a través del implante**, llegando a la red interna como si estuvieras dentro. Es la reconciliación entre "las notas muestran impacket" y "estás en un implante Windows": el comando es el mismo, viaja por el túnel.

Para PowerShell ofensivo sin `powershell.exe`, el C2 usa un *runtime* no gestionado (en Cobalt Strike, `powerpick` / `powershell-import`). Evitar soltar binarios y evitar engendrar procesos es lo que diferencia una operación limpia de una que enciende el EDR.

# Bridge 3 — moverse y relayar a través del pivote

El movimiento lateral desde un implante (crear un implante nuevo en otro host, o ejecutar sin traerlo) y los *implantes SMB* enlazados por *named pipe* están en [[44 - Movimiento lateral]]. Y para las cadenas de [[20 - Coerción de autenticación|coerción]] → [[21 - NTLM Relay|relay]] a través del pivote, un *reverse port-forward* en el host del implante recibe la autenticación coaccionada y la entrega a tu `ntlmrelayx` por el túnel.

> [!info]+ Esto es el encuadre, no el tradecraft de evasión
> Operar desde un implante y operar **sin que el EDR te vea** son cosas distintas. Lo primero —el modelo— es esta nota. Lo segundo —AMSI/ETW, inyección, *sleep masking*, *malleable profiles*, la herramienta Cobalt Strike a fondo— es el bloque de **evasión de endpoint**, fase propia del vault. La OPSEC específica de AD (qué eventos evita cada técnica) está en [[66 - OPSEC en AD - el modelo de detección y el mindset]].

> [!info]+ Fuentes
> [Cobalt Strike — User Guide](https://hstechdocs.helpsystems.com/manuals/cobaltstrike/current/userguide/content/topics/welcome_main.htm), [SpecterOps / CRTO — Red Team Ops](https://training.zeropointsecurity.co.uk/courses/red-team-ops). El modelo se generaliza a Sliver, Mythic y Havoc.

> [!info]+ El pivoting que ya trae el framework
> El mismo implante que ejecuta la enumeración puede dar SOCKS, reenvío de puertos y pivots *peer-to-peer* por *named pipe* sobre SMB, con una propiedad que ninguna herramienta de túnel iguala: **un solo canal de egress para todo el árbol de implantes**. El compromiso que impone —la latencia del `sleep`— y cómo repartir lo ruidoso frente a lo valioso, en [[16 - Pivoting desde un C2 moderno]].
