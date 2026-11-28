---
tags:
  - C2
  - Red-Team
  - Pentesting/Post-Explotacion
  - Tipo/Introduccion
Descripción: "Qué es un framework de Command and Control, sus componentes y el modelo de operación por tareas encoladas que lo diferencia de una reverse shell"
Fecha de actualización: 2026-11-23
Nota previa: ""
Nota siguiente: "[[01 - Beacon vs sesión interactiva]]"
Area: "[[Fundamentos de C2.base|Fundamentos de C2]]"
---
---

<mark style="background: #ADCCFFA6;">Un **C2** (*Command and Control*) es la infraestructura y el protocolo con los que un operador controla de forma remota los hosts que ha comprometido durante un engagement</mark>. En MITRE ATT&CK es una táctica entera —**TA0011**—, pero cuando un red teamer dice "C2" normalmente se refiere al **framework**: la pieza de software que genera los *payloads*, levanta los *listeners*, recibe las conexiones de vuelta, y te da una consola desde la que operar sobre decenas de máquinas a la vez. Es la **columna vertebral** de la operación: persistencia, movimiento lateral, recolección y exfiltración pasan todos por aquí.

# Por qué un C2 y no una reverse shell

Una `reverse shell` con `nc` resuelve el caso trivial: un host, un canal de texto plano, una sesión que muere si se cae la conexión. No escala a un engagement real. El C2 añade lo que falta:

- **Multi-host y multi-operador.** Una consola gobierna todos los implantes; varios miembros del equipo comparten el mismo servidor (*multiplayer*).
- **Multi-protocolo y resiliencia.** El mismo implante puede hablar HTTPS, DNS o un canal cifrado propio, y reconectar por canales alternativos si uno cae.
- **Post-explotación integrada.** Inyección de procesos, manipulación de tokens, carga de herramientas en memoria, pivoting y túneles — sin soltar binarios sueltos en disco.
- **OPSEC como ciudadano de primera clase.** `sleep`, `jitter`, cifrado, ofuscación del tráfico y del binario. <mark style="background: #FFB86CA6;">Cada byte que el implante pone en la red, en disco o en memoria es un IOC potencial</mark>, y el framework existe para controlarlos.

# Los componentes

Todo framework de C2, sea Cobalt Strike, Sliver o Havoc, se organiza igual:

| Componente | Qué es | Dónde vive |
| - | - | - |
| **Implante / agente** | El código que corre en la máquina víctima y hace *check-in* | Host comprometido |
| **Listener** | El endpoint que recibe las conexiones del implante | Servidor C2 (o un redirector delante) |
| **Servidor / team server** | El cerebro: gestiona implantes, tareas, resultados y operadores | Tu infraestructura |
| **Consola / cliente** | La interfaz del operador | Tu caja (o el propio servidor) |
| **Redirector** | Proxy intermedio que oculta el servidor real | Infra desechable de cara a Internet |

El implante recibe muchos nombres según el framework —`Beacon` en Cobalt Strike, `Demon` en Havoc, *session*/*beacon* en Sliver— pero el rol es el mismo. El detalle de la infraestructura (redirectores, capas, dominios) es un sub-tema aparte: [[05 - Diseño de infraestructura por capas]].

# El modelo de operación — no tienes una shell, encolas tareas

Esta es la idea que hay que interiorizar. <mark style="background: #ADCCFFA6;">Con un C2 moderno no controlas el host en tiempo real: le **encolas trabajos** que el implante recoge en su siguiente *check-in*, ejecuta, y cuyo resultado devuelve después</mark>. El operador trabaja contra el servidor; el servidor habla con el implante cuando al implante le toca.

<mark style="background: #8000E1A6;">Esto significa que la latencia de cada acción la marca el intervalo de *check-in*</mark>: si el implante llama a casa cada 60 segundos, tu `whoami` tarda hasta un minuto en responder. Es una renuncia deliberada a la inmediatez a cambio de **sigilo**: un canal que habla poco y a intervalos irregulares se parece a tráfico legítimo; uno constante grita "shell interactiva". Ese compromiso —asíncrono vs. interactivo— es el eje de [[01 - Beacon vs sesión interactiva]], y la elección del canal por el que viaja el check-in, el de [[02 - Canales y protocolos de C2]].

El encuadre operativo de cómo se traslada esto a un pentest de Active Directory —por qué no lanzas `impacket` desde Kali sino desde el implante— está en [[05 - Operar AD desde un C2]].

# Dónde encaja en el engagement

El C2 entra **después del acceso inicial y la ejecución**. El *stage 0* (un phishing, un exploit, un payload en un USB) solo tiene que conseguir que corra tu primer *stager* o implante; a partir de ahí todo el engagement se opera desde el C2. Ese salto desde el acceso inicial hasta el implante completo es el problema del [[03 - Staging - stagers, stageless y las etapas|staging]].

> [!warning]+ Dual-use y deconfliction
> Los mismos frameworks que usa un red team los usan ransomware y APTs — Sliver, Cobalt Strike y Brute Ratel están todos documentados en campañas reales. <mark style="background: #FF5582A6;">Esto tiene dos consecuencias prácticas</mark>: las detecciones de C2 son maduras (tu tráfico por defecto *será* cazado), y tu actividad puede confundirse con un incidente real. En un engagement serio se acuerda un canal de **deconfliction** con el cliente y se documentan IPs/dominios de tu infra. Ver [[Doctrina pentesting.base|Doctrina pentesting]] y el marco legal en [[00 - Fases del Pentesting.base|Fases del Pentesting]].

La herramienta open source sobre la que profundiza este vault es [[00 - Qué es Sliver y por qué|Sliver]]; el panorama completo de frameworks y cuándo usar cada uno, en [[04 - Panorama de frameworks C2 en 2026]].

> [!info]+ Fuentes
> [MITRE ATT&CK — Command and Control (TA0011)](https://attack.mitre.org/tactics/TA0011/); [Microsoft — *Sliver C2 leveraged by threat actors*](https://www.microsoft.com/en-us/security/blog/2022/08/24/looking-for-the-sliver-lining-hunting-for-emerging-command-and-control-frameworks/); [Cybereason — Sliver abuse](https://www.cybereason.com/blog/sliver-c2-leveraged-by-many-threat-actors). Consultadas 2026-11-23.
