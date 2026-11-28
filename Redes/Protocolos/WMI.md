---
tags:
  - Redes
  - Protocolos
  - Windows
Descripción: "WMI de 0: WBEM/CIM sobre DCOM/RPC, namespaces y clases Win32, ejecución remota con Win32_Process, y la persistencia por suscripción de eventos"
Fecha de actualización: 2026-11-28
Area: "[[Protocolos de red.base|Protocolos de red]]"
---
---

<mark style="background: #ADCCFFA6;">`WMI` (*Windows Management Instrumentation*) es la implementación de Microsoft de los estándares **WBEM/CIM**</mark>: una interfaz uniforme para consultar y operar sobre casi cualquier componente de Windows (procesos, servicios, hardware, red, registro, software) de forma programática. Es la columna vertebral de la administración de Windows — y, por lo mismo, una navaja ofensiva.

# Qué son WBEM y CIM

- **CIM** (*Common Information Model*) — el modelo de datos: describe los objetos gestionables como **clases** (`Win32_Process`, `Win32_Service`, `Win32_UserAccount`…) con propiedades y métodos.
- **WBEM** (*Web-Based Enterprise Management*) — el estándar que define cómo acceder a ese modelo por red.

Los objetos se agrupan en **namespaces** (el principal es `root\cimv2`) y se consultan con **WQL** (*WMI Query Language*, una sintaxis tipo SQL: `SELECT * FROM Win32_Process`).

# Transporte y puertos

WMI viaja clásicamente sobre **DCOM/RPC**:

- **`TCP 135`** — el *RPC Endpoint Mapper*: le preguntas por el servicio y te da el **puerto alto dinámico** donde atender.
- **Puertos altos dinámicos** (49152-65535) — la comunicación real tras negociar con el 135.

<mark style="background: #FFB8EBA6;">Que WMI use el 135 + un rango dinámico lo hace incómodo de atravesar firewalls</mark> (hay que abrir el rango). Por eso Microsoft añadió **WMI sobre WinRM** (la nueva API `MI`), que usa los puertos fijos 5985/5986.

# Dos capacidades ofensivas

- **Consulta** (`SELECT ... FROM Win32_*`) — reconocimiento detallado del host: procesos, software (→ CVEs), usuarios, servicios, parches, antivirus instalado.
- **Ejecución**: el método `Win32_Process.Create` **crea un proceso en remoto**. <mark style="background: #8000E1A6;">Eso convierte WMI en un método de movimiento lateral</mark> (`wmiexec.py`): sin dejar binario en disco ni instalar servicio, abusando de un mecanismo legítimo de administración.

# WMI como persistencia

Un uso avanzado que conviene conocer: las **suscripciones de eventos permanentes** de WMI. Se registran tres objetos —un `__EventFilter` (qué evento disparar, p. ej. "cada vez que arranca el sistema"), un `__EventConsumer` (qué ejecutar) y un `__FilterToConsumerBinding` (que los une)— y el resultado es <mark style="background: #FFB86CA6;">ejecución automática *fileless*, sin tarea programada ni clave de arranque</mark>, que sobrevive a reinicios y es difícil de detectar. Es una técnica de persistencia clásica del *tradecraft* ofensivo (y de APTs).

# Relevancia ofensiva

Con credenciales válidas (o un hash), WMI ejecuta comandos en remoto (`wmiexec.py`), a menudo de forma más sigilosa que `psexec` porque no instala servicio ni deja binario; además sirve para reconocimiento profundo y persistencia. La enumeración y explotación se tratan en [[16 - Gestión remota Windows]] y [[05 - Ataque a SMB (RCE y movimiento lateral)]].

> [!info]+ Fuentes
> - [MS-WMI]/[MS-WMIO] (Microsoft) y la documentación de clases `Win32_*`. La técnica de persistencia por suscripción está en MITRE ATT&CK **T1546.003**.
