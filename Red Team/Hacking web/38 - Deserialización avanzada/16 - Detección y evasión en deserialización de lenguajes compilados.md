---
tags:
  - Web/Red-Team
  - Deserializacion
  - Tipo/Deteccion
Descripción: "Qué telemetría deja un ataque de deserialización Java/.NET y qué técnicas siguen evadiendo detección hoy: sink de bytecode, ViewState con MAC válido y staging por JRMP"
Fecha de actualización: 2026-12-03
Nota previa: "[[15 - Defensa en .NET - TypeNameHandling y SerializationBinder]]"
Nota siguiente: "[[17 - Arsenal de deserialización en lenguajes compilados]]"
Area: "[[Deserialización avanzada.base|Deserialización avanzada]]"
---

En un lab, lanzar `CommonsCollections6 'id'` funciona y se acabó. En real hay EDR en el servidor de aplicaciones, un WAF delante y logging de la JVM/CLR. Esta nota es el eje de detección/evasión del sub-tema: qué huellas deja el ataque y qué técnicas siguen siendo silenciosas hoy — <mark style="background: #FFB86CA6;">la misma tesis que en el resto del vault: deformar el payload está muerto; parecerse a lo legítimo sigue vivo</mark>.

# Qué telemetría deja el ataque

| Capa | Señal | De qué ataque |
| --- | --- | --- |
| **Proceso (EDR)** | El proceso de la app (`java`, `w3wp.exe`, `dotnet`) **engendra un hijo** (`cmd`, `powershell`, `sh`, `bash`) | Sink `Runtime.exec` / `Process.Start` |
| **Red** | Conexión saliente a RMI/LDAP/DNS hacia infra del atacante | URLDNS, JNDI, `JRMPClient`, factory remota |
| **Logs de app** | `ClassNotFoundException`, `InvalidClassException`, `ForbiddenClassException` (XStream), `ObjectInputFilter REJECTED` | Cadena que choca con el `classpath` o con un filtro |
| **ASP.NET** | **Fallo de validación de MAC** del ViewState (evento en el log de ASP.NET) | ViewState forjado **sin** la clave correcta |
| **WAF/IDS** | Firmas de `rO0`/`AC ED`, `$type`, nombres de clase gadget conocidos, `__VIEWSTATE` anómalo | Payload sin ofuscar |

<mark style="background: #FF5582A6;">La señal más fiable para el defensor es el proceso hijo</mark>: un servidor web que de repente lanza un shell es casi siempre RCE. Es la telemetría que el atacante más quiere evitar.

# Evasión: lo que sigue funcionando

**Sink de bytecode en vez de comando.** `TemplatesImpl` (Java, ver [[04 - TemplatesImpl y la ejecución de bytecode]]) y gadgets .NET que corren en proceso ejecutan Java/.NET **dentro de la JVM/CLR**, sin lanzar `cmd`/`sh`. <mark style="background: #8000E1A6;">Si tu objetivo lo logras en proceso (cargar un agente en memoria, abrir un socket), no hay proceso hijo que delate</mark> — se evita la señal número uno del EDR. El momento en que lanzas un `Runtime.exec`/`Process.Start` es el momento en que te ven.

**ViewState con MAC válido.** Si tienes el `machineKey`, el ViewState forjado **pasa la validación de firma**: no hay evento de fallo de MAC, y para el servidor es un postback legítimo. Es la RCE de deserialización .NET más silenciosa que existe, precisamente porque la telemetría de "ViewState inválido" nunca se dispara (ver [[13 - ViewState de ASP.NET de punta a punta]]).

**Staging por `JRMPClient` para filtros de blacklist.** Si hay un `ObjectInputFilter` que bloquea clases de gadget pero permite las clases RMI del JRE, el primer objeto (solo clases JRE) pasa el filtro y el gadget real llega por la segunda conexión RMI (ver [[07 - ysoserial y GadgetProbe por dentro]]). Evade filtros mal diseñados sin tocar la firma del primer blob.

**Ofuscación para WAF de firma.** gzip del stream, base64 anidado, o trocear el envío derrota las firmas estáticas de `rO0`/`AC ED`. Es evasión de WAF, no de EDR: útil para *llegar* al sink, inútil una vez dentro.

**Gadget en librería permitida.** Contra un filtro de allow-list bien hecho, la vía es una cadena **en una clase permitida** — y en 2026 el descubrimiento de cadenas nuevas se ha acelerado con IA (ver [[07 - ysoserial y GadgetProbe por dentro]]), así que las blacklists envejecen rápido.

> [!warning]+ Lo que está muerto
> La decisión de cuándo elegir el sink de bytecode y qué hacer ante cada rebote está operativizada en [[18 - Playbook de deserialización avanzada]]. Apoyarse en `Runtime.exec`/`Process.Start` contra un objetivo con EDR (proceso hijo → alerta), y en la **codebase remota** JNDI contra JDK parcheado (`trustURLCodebase=false`, ver [[05 - JNDI injection y la familia Log4Shell]]). La fragmentación/ofuscación del blob solo ayuda a cruzar el WAF, no a evitar la telemetría del host.

> [!info]+ Fuentes
> Telemetría de proceso hijo y deser: [MITRE ATT&CK T1059 (Command and Scripting Interpreter)](https://attack.mitre.org/techniques/T1059/) y detecciones de Elastic/Sigma para `w3wp`/`java` spawning shells. Evasión de filtros por JRMP: [frohoff/ysoserial](https://github.com/frohoff/ysoserial). ViewState sin fallo de MAC: nota [[13 - ViewState de ASP.NET de punta a punta]].
