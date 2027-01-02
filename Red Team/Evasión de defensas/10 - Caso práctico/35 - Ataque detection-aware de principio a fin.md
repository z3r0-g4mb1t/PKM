---
tags:
  - Evasion
  - Windows
  - EDR
  - Pentesting/Explotacion
Descripción: "Una operación completa contra un endpoint bien defendido, decisión a decisión, con el presupuesto de riesgo acumulado y lo que el SOC vio en cada paso"
Fecha de actualización: 2026-12-26
Nota previa: "[[34 - Evasión de sensores eBPF y rootkits de observabilidad]]"
Nota siguiente: "[[36 - Arsenal de evasión de endpoint]]"
Area: "[[Caso práctico de evasión.base|Caso práctico]]"
---

Las treinta y seis notas anteriores de la cadena describen sensores y técnicas por separado. Esta las pone en una sola operación, porque <mark style="background: #ADCCFFA6;">la evasión no se decide por técnica sino por **secuencia**: lo que puedes hacer en el paso 4 depende de cuánto riesgo acumulaste en los pasos 1 a 3</mark>. El formato sigue el modelo de presupuesto de riesgo de [[03 - Tipos de bypass y la cadena de evasión|la nota 03]].

# El escenario

Un entorno realista de 2026, no un lab:

| Elemento | Configuración |
| --- | --- |
| Endpoint | Windows 11 Enterprise 24H2, equipo nuevo |
| EDR | Microsoft Defender for Endpoint, protección en la nube activa |
| Telemetría extra | Sysmon con configuración madura, reenvío a SIEM, retención 90 días |
| Plataforma | HVCI **activo** · Credential Guard **activo sin bloqueo UEFI** · `RunAsPPL` activo |
| [[30 - Reglas ASR y hardening de Defender\|ASR]] | LSASS en **bloqueo**; hijos de Office en bloqueo; drivers vulnerables en **auditoría** |
| [[29 - Control de aplicaciones - WDAC, AppLocker y Smart App Control\|App Control]] | Política base en **auditoría**, sin reglas de DLL |
| Usuario | Cuenta de dominio estándar, sin privilegios locales |

Primera conclusión antes de tocar nada, y sale entera del [[04 - Enumerar las defensas del objetivo|inventario]]: <mark style="background: #FF5582A6;">con HVCI activo, todo el bloque de kernel ([[23 - BYOVD y kill del EDR|BYOVD]], descarga de minifilter, borrado de callbacks) está muerto</mark>. Y con Credential Guard + `RunAsPPL` + ASR en bloqueo, LSASS también. Dos capítulos enteros del área quedan fuera antes de empezar. El plan tiene que construirse con lo que queda.

# Fase 0 · Reconocimiento de defensas

Lo barato, antes de nada ([[24 - Reconocimiento de defensas y perfilado del EDR|nota 24]]): servicios y drivers, proveedores AMSI, claves de `Autologger`, reglas ASR por política, estado de Device Guard, y escaneo de prólogos en la propia `ntdll`.

**Resultado:** un solo proveedor AMSI (Defender), ETW-TI **presente** en el autologger, hooking de userland prácticamente inexistente.

> [!important]+ La decisión que sale de aquí
> Que el hooking sea irrelevante y ETW-TI esté presente invierte las prioridades respecto a lo que diría un blog de 2022: <mark style="background: #8000E1A6;">el [[05 - Unhooking y remapping de ntdll|unhooking]] no aporta nada y el parche de `ntdll` solo añadiría un `PROTECTVM` gratis</mark>. El esfuerzo va a pila de llamadas y a clasificación de memoria. **Riesgo acumulado: 0.**

# Fase 1 · Acceso inicial

Las macros de Office están bloqueadas por [[27 - Firma, reputación y Mark-of-the-Web|MOTW]], los hijos de Office están bloqueados por ASR, y un ejecutable nuevo sin firma lo para SmartScreen por reputación. Las tres vías clásicas, cerradas.

La vía que queda no es de endpoint: **phishing de identidad** (consentimiento OAuth o *adversary-in-the-middle*) para obtener sesión y, desde ahí, acceso a un recurso interno. El segundo mejor camino es un servicio expuesto vulnerable. <mark style="background: #FFB86CA6;">En 2026, el acceso inicial dejó de ser un problema de evasión de endpoint y pasó a ser un problema de identidad</mark>, y esta fase lo demuestra: la defensa más eficaz del escenario no detecta nada, simplemente no deja ejecutar nada nuevo.

Supongamos ejecución conseguida en el contexto del usuario a través de una aplicación de línea de negocio comprometida (firmada, con reputación, permitida por la política de App Control).

**Riesgo acumulado: +100** (proceso no-navegador estableciendo HTTPS saliente).

# Fase 2 · Establecer el implante

Tres decisiones, con su justificación:

1. **Nada de proceso sacrificial.** Un `CreateProcess` + inyección remota costaría el callback de proceso, el EID 8 y `ALLOCVM`/`WRITEVM` de ETW-TI. Se ejecuta **in-process** ([[25 - Inyección moderna y EDR blinding|nota 25]]).
2. **Memoria respaldada por imagen.** En vez de `VirtualAlloc` + `RWX`, *module stomping* sobre una DLL benigna ya cargada: la región se clasifica como `Mapped Exe` y desaparecen a la vez el indicador *unbacked* y el `RWX` privado ([[09 - Manipulación de la imagen de proceso|nota 09]], [[22 - Sleep obfuscation y escáneres de memoria|nota 22]]).
3. **Syscalls indirectos + [[21 - Call-stack spoofing|spoofing de pila]].** Como ETW-TI entrega la pila, lo primero sin lo segundo deja el marco `ntdll!syscall → no respaldado` que es precisamente lo que buscan las reglas modernas.

**Riesgo acumulado: +100** (sin cambios: el *stomping* evita el +200 del buffer RWX y el +350 de la memoria no respaldada).

> [!warning]+ Lo que sí se pagó
> El *module stomping* escribe sobre la `.text` de un módulo, así que **existe divergencia módulo↔disco**. Un escaneo de integridad lo vería. Es un intercambio consciente: cambias un indicador que el EDR del escenario puntúa alto (memoria privada ejecutable) por uno que puntúa más bajo y que requiere un escaneo específico.

# Fase 3 · Reconocimiento interno

El tooling natural (SharpHound, Seatbelt, Certify) es C#, y cargarlo costaría el CLR, AMSI y los eventos de `DotNETRuntime` ([[26 - Ejecución in-process de .NET y CLR|nota 26]]).

**Decisión:** el grueso del reconocimiento se hace **desde fuera del host**. Túnel SOCKS, y `bloodhound-ce-python`, `ldapsearch` y `certipy` corren en la máquina del operador. Lo que obligatoriamente es local (contexto de token, políticas) se hace con BOF.

<mark style="background: #ADCCFFA6;">Se cambia telemetría de host por telemetría de red</mark>: desaparecen el CLR, AMSI y los eventos de proceso; aparece un volumen de tráfico mayor y sostenido por el túnel. Como el canal ya está establecido y el destino tiene reputación, el incremento es de volumen, no de anomalía.

**Riesgo acumulado: +100.**

# Fase 4 · Credenciales

LSASS está triplemente cerrado (ASR en bloqueo, `RunAsPPL`, Credential Guard). Intentar un volcado **fallaría y alertaría**: el peor resultado posible.

Vías viables, por coste:

| Vía | Qué da | Coste |
| --- | --- | --- |
| **[[10 - Ataque a Credential Manager y DPAPI\|DPAPI]]** | Credenciales de navegador, bóvedas, secretos de app | Bajo: ficheros y claves de usuario |
| **Captura en el logon** (SSP) | Contraseñas **nuevas** en claro | Admin + escritura vigilada en `Lsa` |
| **[[33 - DCSync\|DCSync]]** | Hashes del dominio sin tocar ningún LSASS | Requiere privilegios de replicación |
| **[[28 - Kerberoasting\|Kerberoasting]]** | Hashes de cuentas de servicio | Bajo, pero la detección de red por TCP/88 existe |
| **ADCS** | Certificado de autenticación persistente | Depende de plantillas mal configuradas |

Se elige DPAPI primero (barato, local, sin handles vigilados) y, con lo que salga, se escala hacia ADCS o DCSync. <mark style="background: #8000E1A6;">Ninguna de estas vías genera un solo evento de handle a `lsass.exe`</mark>: es un bypass perceptual frente a uno lógico, y por eso envejece mejor.

**Riesgo acumulado: +100** por esta fase; el ruido se desplaza a LDAP y a la CA, donde lo recoge otra familia de detecciones.

# Fase 5 · El punto de decisión

Supongamos que se necesita una acción que cruzaría el umbral —cargar algo en el kernel, o tocar un proceso protegido—. Las tres opciones de [[03 - Tipos de bypass y la cadena de evasión|la nota 03]], aplicadas:

- **Aceptar la detección** y correr más que la respuesta. Viable solo si el objetivo está a dos pasos y hay plan de salida.
- **Esperar.** El *scoring* del agente opera en ventanas temporales; con *sleep* largo y *jitter*, el estado recicla. Es gratis y casi siempre es la respuesta correcta.
- **Cambiar de método.** Casi siempre existe: si HVCI cierra el kernel, el objetivo se consigue por identidad (consola de gestión, ADCS, delegación) en vez de por endpoint.

En este escenario, **la respuesta es la tercera**: con HVCI activo no hay ninguna vía de kernel que merezca la pena, y el camino a dominio pasa por Active Directory, no por el host.

# Lo que vio el SOC

El ejercicio obligado: reconstruir la narrativa desde el otro lado ([[08 - Cómo te ve el defensor|nota 08]]).

| Momento | Evidencia disponible | ¿Alertó? |
| --- | --- | --- |
| Acceso inicial | Inicio de sesión desde IP atípica; token OAuth concedido | Depende de las políticas de identidad |
| Implante | Conexión HTTPS saliente desde la app de negocio | No, por sí sola |
| Módulo modificado | Divergencia `.text`↔disco, si se escanea | Solo bajo escaneo dirigido |
| Túnel | Volumen sostenido y periodicidad del canal | Posible, con línea base de red |
| DPAPI | Lectura de ficheros de credenciales del usuario | Según reglas de acceso a `Microsoft\Protect` |
| LDAP masivo | Consultas desde una estación de trabajo | <mark style="background: #FF5582A6;">Sí: es de las señales más fiables de reconocimiento de AD</mark> |

<mark style="background: #FFB8EBA6;">El punto más ruidoso de la operación no fue ninguna técnica de evasión de endpoint: fue el reconocimiento de Active Directory</mark>. Eso es lo que hay que llevarse del caso.

# Las cinco lecciones

Este caso es **un** escenario; el procedimiento generalizado, con sus ramas y sus señales, está en [[37 - Playbook de la evasión de endpoint]].

1. **El inventario decide el plan.** Media área quedó descartada en la fase 0, en tres consultas de registro. Operar sin ese paso es elegir técnicas al azar.
2. **Las defensas preventivas pesan más que las detectivas.** Lo que cerró caminos no fueron alertas, fueron HVCI, ASR en bloqueo y la reputación.
3. **Cada evasión es un intercambio, no una eliminación.** *Stomping* cambia memoria privada por módulo modificado; el túnel cambia host por red; los BOF cambian procesos por acumulación.
4. **El tiempo es una herramienta.** Esperar a que recicle la ventana de correlación es gratis y resuelve más puntos de decisión que cualquier técnica.
5. **La evasión de endpoint no es donde se gana.** En un entorno bien defendido, el camino pasa por identidad, certificados y configuración de AD. Todo este bloque sirve para **no quemarte mientras lo recorres**, no para abrirlo.

Fuentes: Matt Hand, *Evading EDR* cap. 1 (modelo de presupuesto de riesgo) · [Elastic Security Labs — *Doubling Down: ETW call stacks*](https://www.elastic.co/security-labs/threat-command/doubling-down-etw-callstacks) · [Microsoft — *Attack surface reduction rules reference*](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference) · [Microsoft — *Credential Guard overview*](https://learn.microsoft.com/en-us/windows/security/identity-protection/credential-guard/) · [MITRE ATT&CK](https://attack.mitre.org).
