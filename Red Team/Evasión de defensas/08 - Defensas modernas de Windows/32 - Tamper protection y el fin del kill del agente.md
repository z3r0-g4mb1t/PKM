---
tags:
  - Evasion
  - Windows
  - EDR
  - Tipo/Defensa
Descripción: "Por qué un administrador local ya no puede apagar el EDR, dónde está realmente la llave para desinstalarlo y por qué el camino pasa por la identidad y no por el endpoint"
Fecha de actualización: 2026-12-26
Nota previa: "[[31 - Credential Guard, VBS y HVCI]]"
Nota siguiente: "[[33 - Telemetría de Linux - auditd, eBPF y los sensores modernos]]"
Area: "[[Defensas modernas.base|Defensas modernas]]"
---

Durante años, la primera acción de post-explotación con privilegios de administrador era `Set-MpPreference -DisableRealtimeMonitoring $true`. <mark style="background: #ADCCFFA6;">La **protección antimanipulación** (*tamper protection*) acabó con eso: la configuración del producto deja de ser editable desde el propio host, incluso como `SYSTEM`, y pasa a gobernarse exclusivamente desde la consola de gestión en la nube</mark>.

Es el cambio de modelo que cierra el área: la defensa ya no vive solo en el endpoint, vive en un plano de control al que el endpoint **obedece** pero no manda.

# Qué bloquea exactamente

En Defender, con *tamper protection* activa:

| Intento | Resultado |
| --- | --- |
| Desactivar la protección en tiempo real | Se ignora o se revierte |
| Desactivar la protección en la nube / IOAV | Se ignora |
| Añadir o quitar **exclusiones** | Se ignora |
| Cambiar reglas [[30 - Reglas ASR y hardening de Defender\|ASR]] | Se ignora |
| Detener el servicio o desinstalar el agente | Falla |
| Escribir `DisableAntiSpyware` en el registro | Sin efecto |

Las claves siguen existiendo y la escritura **parece** tener éxito; lo que no ocurre es el cambio de comportamiento. <mark style="background: #FF5582A6;">Ese detalle importa: vas a creer que has desactivado algo que sigue encendido, y seguirás operando sobre una suposición falsa</mark> — exactamente el modo *deceive* de [[00 - Anatomía de un EDR|la nota 00]] aplicado a la configuración.

La aplicación se apoya en lo visto en las notas 16 y 20: el servicio corre como **PPL antimalware**, así que no se le puede abrir un handle con `PROCESS_TERMINATE` ni inyectarle nada desde userland. No es una comprobación lógica que se pueda saltar; es una propiedad del *object manager*.

# Los equivalentes de terceros: la llave está fuera del host

Cada vendor tiene su mecanismo, y aquí está la parte que más se pasa por alto en un red team:

| Producto | Mecanismo | Dónde está la llave |
| --- | --- | --- |
| Microsoft Defender | Tamper protection | Intune / portal de Defender |
| CrowdStrike Falcon | **Uninstall token** por host | Consola de Falcon |
| SentinelOne | **Passphrase** de desinstalación | Consola de gestión |
| Palo Alto Cortex XDR | Contraseña de `cytool` | Consola de Cortex |
| Sophos Intercept X | Tamper protection password | Sophos Central |

> [!important]+ El camino real no es técnico, es de identidad
> <mark style="background: #8000E1A6;">Si consigues acceso a la consola de gestión, desinstalas el agente de forma **limpia, soportada y silenciosa**</mark> — o, mejor aún, añades una exclusión global que neutraliza el producto sin apagarlo. Eso convierte al administrador de la plataforma de seguridad en uno de los objetivos de mayor valor del dominio, y al acceso a esa consola (SSO, MFA, roles, API keys) en una superficie que pertenece al mundo de la identidad, no al del endpoint.
>
> Y es donde aparecen los hallazgos de verdad: tokens de desinstalación guardados en una wiki de TI, una cuenta de servicio de la consola con contraseña en un *share*, administradores de Falcon sin MFA, API keys de la plataforma en un repositorio. Vale más que cualquier técnica de las notas 04 a 28.

# El ecosistema de «EDR killers» (y por qué no es tu camino)

Existe una familia de herramientas dedicada a matar agentes por la fuerza, y conviene conocerla como **inteligencia de amenazas** más que como arsenal: `AuKill`/`Backstab`, `Terminator`/`Spyboy`, `EDRKillShifter` (usado por RansomHub en 2024), `POORTRY`/`STONESTOP`, además de los *killers* basados en [[23 - BYOVD y kill del EDR|BYOVD]].

Todas comparten tres características que las hacen inadecuadas para un red team:

1. **Son ruidosas por diseño.** Su objetivo es que el agente deje de funcionar *ya*, no pasar desapercibidas.
2. **Dependen de drivers vulnerables** que están en la blocklist de Microsoft y en todas las firmas comerciales.
3. **Son destructivas.** Dejan la máquina desprotegida y, con frecuencia, inestable.

Son la firma del *ransomware* precisamente porque a un operador de ransomware el sigilo le sobra una vez empieza a cifrar. Si en un ejercicio alguien propone usarlas, la pregunta correcta es qué objetivo del ejercicio lo justifica.

# Lo que todavía funciona, con su precio

| Vía | Requisitos | Huella |
| --- | --- | --- |
| **Consola de gestión** | Credenciales/rol en la plataforma | Mínima en el endpoint; auditada **en la consola** |
| **Token / passphrase de desinstalación** | Obtenerlo de un admin, una wiki o la consola | Desinstalación legítima registrada |
| **Arranque en modo seguro** | Admin + reinicio | <mark style="background: #FFB86CA6;">Existe una regla ASR específica para bloquearlo</mark>; el reinicio es visible |
| **Matar el canal** ([[13 - Filtros de red y WFP\|WFP]], `hosts`, proxy, DNS) | Admin | El silencio es la alerta |
| **[[23 - BYOVD y kill del EDR\|BYOVD]]** | Admin + driver + sin HVCI | Alta, con riesgo de BSOD |
| **Coexistir** | Tradecraft | Ninguna por esta vía |

> [!danger]+ Autorización, otra vez
> Desinstalar o neutralizar el control de seguridad de una flota de producción es una acción destructiva y con implicaciones de cumplimiento. <mark style="background: #FF5582A6;">Requiere autorización explícita por escrito, ventana acordada y procedimiento de restauración verificado</mark>, igual que en [[23 - BYOVD y kill del EDR|la nota 23]]. Y, a diferencia de casi todo lo demás del área, deja al cliente materialmente desprotegido mientras dura.

# Cómo se detecta un intento

En **`Microsoft-Windows-Windows Defender/Operational`**, los eventos que importan:

| EID | Significado | Por qué importa |
| --- | --- | --- |
| **5001** | Protección en tiempo real **desactivada** (`MALWAREPROTECTION_RTP_DISABLED`) | <mark style="background: #FF5582A6;">De los eventos mejor vigilados que existen</mark>: casi todo SIEM lo tiene como alerta directa |
| **5004** | Cambio en la configuración **de la protección en tiempo real** | Más granular que el 5007 |
| **5007** | Cambio en la configuración de la plataforma antimalware | El que recoge exclusiones y ajustes de ASR |
| **5010** | Escaneo de spyware desactivado | Mismo patrón |
| **3002** | Fallo de la protección en tiempo real | Distingue avería de manipulación |

> [!warning]+ El texto de estos eventos cambia entre versiones
> El significado de los IDs es estable, pero la redacción del mensaje varía entre versiones de Windows, y <mark style="background: #FFB8EBA6;">no existe una tabla de referencia vigente y completa en Microsoft Learn</mark> — la documentación detallada es de la época de Windows Server 2008 R2 y la actual está repartida en la página de *troubleshooting*. Si vas a escribir una detección (o a predecir una), confírmala contra la build del objetivo en lugar de contra una tabla copiada de un blog.

Y fuera del log local, tres señales más:

- **Alertas de *tampering* en la consola** del producto, normalmente con severidad alta y notificación inmediata.
- **El patrón precursor**: leer la configuración antes de intentar cambiarla. `Get-MpPreference`, `Get-MpComputerStatus` y la enumeración del servicio son, para varios productos, parte de la firma comportamental de manipulación ([[04 - Enumerar las defensas del objetivo|nota 04]]).
- **Silencio.** Un endpoint que deja de reportar y sigue vivo en el dominio.

# El cierre del bloque defensivo

Las cuatro notas de este bloque describen una misma tendencia, y conviene formularla explícitamente porque es la conclusión operativa de toda el área: <mark style="background: #ADCCFFA6;">las defensas que de verdad frenan a un operador en 2026 no son detectivas, son **preventivas y basadas en confianza**</mark> — [[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control|control de aplicaciones]], [[30 - Reglas ASR y hardening de Defender|ASR y Exploit Protection]], [[31 - Credential Guard, VBS y HVCI|aislamiento por hipervisor]] y protección antimanipulación. Ninguna intenta reconocerte; todas intentan que lo que harías no sea posible.

Contra una detección se evade. Contra una prohibición se cambia de camino. Esa es la diferencia que resume el salto del libro de 2023 al terreno de hoy, y el motivo por el que la nota siguiente sale de Windows: <mark style="background: #8000E1A6;">cuando el endpoint Windows se encarece, el atacante se va a donde el control es más joven</mark> — Linux, contenedores y cloud.

Fuentes: [Microsoft — *Protect security settings with tamper protection*](https://learn.microsoft.com/en-us/defender-endpoint/prevent-changes-to-security-settings-with-tamper-protection) · [Microsoft — *Microsoft Defender Antivirus event IDs*](https://learn.microsoft.com/en-us/defender-endpoint/troubleshoot-microsoft-defender-antivirus) · [Microsoft — *Attack surface reduction rules reference*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference) · [Microsoft — *Protecting anti-malware services* (PPL)](https://learn.microsoft.com/en-us/windows/win32/services/protecting-anti-malware-services-) · [Sophos X-Ops — *AuKill: EDR killer malware*](https://news.sophos.com/en-us/2023/04/19/aukill-edr-killer-malware-abuses-process-explorer-driver/) · [Sophos X-Ops — *EDRKillShifter*](https://news.sophos.com/en-us/2024/08/14/ransomware-attackers-introduce-new-edr-killer-to-their-arsenal/) · [LOLDrivers](https://www.loldrivers.io/).
