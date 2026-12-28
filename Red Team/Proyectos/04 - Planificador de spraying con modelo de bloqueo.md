---
tags:
  - Proyectos
  - Go
  - Active-Directory
  - Seguridad/Passwords
  - Tipo/Proyecto
Descripción: "Modela el riesgo real de bloqueo leyendo los PSO por usuario y la mecánica de badPwdCount, y lo cruza con el riesgo de detección, que empuja en sentido contrario"
Fecha de actualización: 2026-12-28
Nota previa: "[[03 - Rastreador de flujo de datos de caja negra]]"
Nota siguiente: "[[05 - Detector de señuelos defensivos en Active Directory]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3 semanas
Lenguaje: Go
---

**Nombre propuesto**: `sprayplan`

Bloquear cuentas durante un engagement es el error que te echa del engagement. Y el detalle incómodo es que <mark style="background: #FFB86CA6;">las herramientas que dicen protegerte de eso solo te protegen del caso fácil</mark>: leen la política de contraseñas del dominio, calculan una cadencia y asumen que esa política aplica a todos los usuarios de la lista. En cualquier dominio con administración seria, esa suposición es falsa.

Este proyecto no es otro sprayer. Es el **modelo de riesgo** que a los sprayers les falta, y puede vivir como herramienta independiente que autoriza —o veta— el plan antes de que se lance el primer intento.

# El problema que resuelve

Hay tres huecos concretos, todos verificables:

**Los PSO rompen la política única.** Las *Fine-Grained Password Policies*, implementadas como `Password Settings Objects`, permiten aplicar umbrales distintos a grupos concretos, y el atributo que manda pasa a ser `msDS-LockoutThreshold` y `msDS-LockoutObservationWindow` del PSO, no el del dominio. El patrón habitual es aplicar la política **más estricta a los administradores** — que son justamente las cuentas que más te interesan y las que más caro sale bloquear. Un sprayer que lee la política de dominio y calcula un intento por ventana puede estar haciendo tres veces los intentos que tolera el PSO de *Tier 0*.

**`badPwdCount` no se replica, pero eso no te da margen.** Es una creencia extendida que repartir los intentos entre varios controladores de dominio multiplica el presupuesto. El comportamiento real: <mark style="background: #ADCCFFA6;">el contador vive en el DC contra el que se autentica, pero ese DC contacta con el PDC para verificar, y el PDC mantiene el valor agregado</mark>. Es decir, el bloqueo puede dispararse aunque ningún DC individual haya llegado al umbral. Repartir la carga te oculta el contador, no te lo amplía — y esa asimetría entre lo que crees y lo que pasa es exactamente cómo se bloquean cuentas.

**El estado inicial se ignora.** Un usuario que ya llega con dos fallos acumulados de esta mañana tiene menos presupuesto que el resto. Sprayear a ciegas sobre la lista completa asume que todos empiezan a cero.

# Alcance del proyecto

Un planificador que produce un **plan ejecutable y auditado**, y opcionalmente lo ejecuta.

**Fase de modelado.** Enumera por LDAP la política de dominio, todos los PSO y sus vínculos (`msDS-PSOAppliesTo`), y resuelve por cada usuario objetivo cuál es su política efectiva teniendo en cuenta la precedencia (`msDS-PasswordSettingsPrecedence`, donde el número más bajo gana, y un PSO vinculado directamente al usuario prevalece sobre uno vinculado a un grupo). Lee además `badPwdCount` y `badPasswordTime` de cada objetivo para conocer el presupuesto real de cada uno.

**Fase de planificación.** Agrupa a los usuarios por política efectiva y calcula una cadencia por grupo, con un margen de seguridad configurable — dejar siempre al menos un intento libre antes del umbral es la práctica sana. Emite el plan antes de tocar nada:

```shell-session
$ sprayplan plan --dc dc01.acme.local --users objetivos.txt --margen 2
Política de dominio       umbral=5  ventana=30m   → 1.847 usuarios   3 intentos/ventana
PSO "Tier0-Admins"        umbral=3  ventana=60m   →    12 usuarios   1 intento/ventana
PSO "Servicio"            umbral=0  ventana=—     →    31 usuarios   sin bloqueo, sin límite

[AVISO] 7 usuarios llegan con badPwdCount > 0 — presupuesto reducido esta ventana
[VETO]  2 usuarios a un intento del bloqueo: svc_backup, a.ferrer — excluidos del plan
Duración estimada para 3 contraseñas: 2 h 10 min
[RIESGO DE DETECCIÓN] la cadencia de 1 intento/30 min sobre 1.847 cuentas coincide
        con el patrón que MDI documenta como spraying. Ver --perfil
```

# La tensión que define el proyecto en 2026

Esto es lo que la versión anterior de esta nota no veía, y es la razón por la que el proyecto merece existir hoy.

El plan que minimiza el riesgo de bloqueo y el plan que minimiza el riesgo de detección **son planes opuestos**. La guía de Microsoft Defender for Identity describe el spraying como «una contraseña contra todas las cuentas conocidas, esperando en torno a treinta minutos entre rondas para evitar los bloqueos por tiempo». Es decir: <mark style="background: #FF5582A6;">la cadencia que un planificador de bloqueo calcula como segura es exactamente la firma que el defensor tiene documentada</mark>. Optimizar solo contra el bloqueo es caminar directo a la alerta.

Un planificador honesto tiene que modelar **dos objetivos en conflicto** y dejar que el operador elija el punto:

| Eje | Lo que pide | Lo que empeora |
| - | - | - |
| Riesgo de bloqueo | Pocos intentos, muy espaciados, uno por ventana | Prolonga la campaña y la hace regular, que es la firma |
| Riesgo de detección | Volumen bajo, irregular, repartido en el tiempo y en el origen, sin tocar cuentas vigiladas | Más ventanas de espera, más riesgo de solape y más exposición acumulada |
| Tiempo de campaña | Concurrencia alta | Dispara ambos |

La salida deja de ser «este plan es seguro» y pasa a ser «este plan tiene este perfil de riesgo en los tres ejes, y aquí está el que lo equilibra». Eso es un modelo de riesgo; lo otro era una calculadora.

# Funcionalidades principales

| Funcionalidad | Detalle |
| --- | --- |
| Resolución de política efectiva por usuario | PSO vinculados a usuario y a grupo, con precedencia correcta |
| Lectura del estado previo | `badPwdCount` y `badPasswordTime` contra el PDC, que es quien tiene el valor bueno |
| Veto automático | Excluye del plan a quien esté a menos del margen configurado del umbral |
| Doble modelo de riesgo | Bloqueo **y** detección, con el perfil de cada plan explícito y el compromiso a la vista |
| Simulación sin tráfico | `--dry-run` completo: el plan se valida sin un solo intento de autenticación |
| Reloj honesto | La ventana se cuenta desde `badPasswordTime`, no desde que arrancó la herramienta |
| Registro de decisiones | Por qué se excluyó cada cuenta. Es material de informe y de defensa si algo se bloquea igualmente |

# Funcionalidades secundarias

- **Perfiles de campaña** (`--perfil cauto|equilibrado|rapido`): tres puntos preconfigurados de la curva bloqueo ↔ detección ↔ tiempo, para no obligar al operador a parametrizar seis variables.
- **Orden de objetivos por telemetría esperada**: dejar al final las cuentas que generan alertas dedicadas (*Tier 0*, `Protected Users`, cuentas honeytoken candidatas) para que lo ruidoso ocurra cuando ya no importe.
- **Cruce con el detector de señuelos**: pasar la lista por `mirage` (05) y marcar lo sospechoso antes de incluirlo en el plan. Es la integración natural entre ambos proyectos.
- **Estimación de la cobertura perdida**: cuántas cuentas quedan sin probar por el veto y qué fracción del dominio representan — para que el informe diga qué **no** se cubrió y por qué.
- **Modo auditoría para el cliente**: el mismo modelo, sin ejecutar nada, como informe de cuántas de sus cuentas son vulnerables a una campaña de tres contraseñas sin llegar a bloquear ninguna. Es el doble uso que lo hace vendible en un ejercicio *purple*.

# Casos de uso y actores

**Actores:**

- **Pentester interno de AD** con credenciales de usuario raso y una lista de objetivos, que es el caso canónico.
- **Red teamer en ejercicio evasivo**, para quien el eje de detección pesa más que el de tiempo.
- **Operador sin privilegios para leer PSO**, el caso incómodo: la herramienta tiene que degradar con honestidad en vez de asumir la política de dominio.
- **Equipo de identidad del cliente** (uso defensivo): validar que sus PSO están donde creen y que su detección de spraying realmente cubre la cadencia lenta.

**Casos de uso:**

- Autorizar o vetar el plan de spraying antes del primer intento, con el registro de por qué se excluyó cada cuenta.
- Decidir entre terminar la campaña en dos horas con riesgo de alerta o en dos días sin ella, con el compromiso cuantificado y no a ojo.
- Reanudar una campaña interrumpida sin perder la cuenta de las ventanas ya consumidas — que es donde un planificador ingenuo acumula deriva y bloquea.
- Explicarle al cliente, tras un bloqueo accidental, exactamente qué se sabía y qué no en el momento de lanzar.

# Qué existe ya y dónde se queda corto

**`DomainPasswordSpray`** (PowerShell) y **`SharpSpray`** (C#) ya obtienen automáticamente la *observation window* del dominio y limitan los intentos a uno por ventana; `SharpSpray` además excluye a las cuentas que están a un intento del bloqueo. Es honesto reconocerlo: <mark style="background: #FFB8EBA6;">la parte básica del problema está resuelta desde hace años y este proyecto no la reinventa</mark>.

Lo que ninguno de los dos hace es resolver PSO por usuario, distinguir grupos con políticas distintas dentro de la misma lista de objetivos, modelar el estado inicial de cada cuenta, ni —sobre todo— reconocer que la cadencia segura es la cadencia detectable. Y esa es precisamente la parte que rompe engagements en dominios grandes, que son donde se hace pentesting de verdad.

# Lo que la defensa de 2026 te va a romper

- **MDI tiene una alerta específica para spraying por LDAP**, además de la de fuerza bruta Kerberos/NTLM. Si el planificador valida credenciales por LDAP simple bind porque es cómodo, está escribiendo directamente en el detector que tiene nombre propio.
- **Los periodos de aprendizaje son la ventana real.** La alerta de fuerza bruta de MDI tiene un periodo mínimo de aprendizaje de **una semana** antes de poder dispararse, y la de reconocimiento de principales por LDAP, de **diez días** tras el despliegue del sensor. <mark style="background: #8000E1A6;">En un dominio donde MDI se desplegó hace cinco días, esas alertas no existen todavía</mark>. Es un dato operativo de primer orden que el planificador puede aprovechar si sabe cuándo se desplegó el sensor, y que conviene preguntar en el kick-off en vez de descubrir por las malas.
- **La enumeración previa también se detecta, y ADWS ya no es la salida.** Leer los PSO y el `badPwdCount` de dos mil usuarios es reconocimiento LDAP, y MDI lo cubre con la alerta de reconocimiento de principales de seguridad (ID externo 2038), que se dispara ante «consultas de enumeración sospechosas o dirigidas a grupos sensibles con métodos no observados antes». La vía alternativa que popularizó SOAPHound —recolectar por **ADWS** en vez de por LDAP— dejó de ser invisible: las notas de versión de MDI de **enero de 2026** añaden una alerta de *posible enumeración de Active Directory vía ADWS*, junto con otra de Kerberoasting por LDAP sigiloso. El camino silencioso de 2024 es el camino detectado de 2026.
- **Windows Server 2025 cambia los defaults de LDAP.** En **despliegues nuevos**, la firma del servidor LDAP se **exige** por defecto (`Domain controller: LDAP server signing requirements`, que llega como *Not Configured* y se traduce en *Require Signing*), y el *channel binding* queda en *When supported*; las actualizaciones in-place conservan la configuración anterior. Consecuencia práctica: <mark style="background: #FF5582A6;">un cliente LDAP que no sepa firmar ni hacer channel binding simplemente no conecta contra un DC 2025 nuevo</mark>, y el fallo se parece a «no hay PSO» más que a «no puedo hablar». Es un requisito de la fase de modelado, no un extra.
- **Entra ID juega con otras reglas y la mitad del parque es híbrido.** El *smart lockout* bloquea por combinación de usuario y ubicación, tiene su propia ventana y no expone contadores por LDAP. Declararlo fuera de alcance en la primera versión es la decisión correcta; fingir que el modelo del dominio aplica, no.

# Por qué Go

Es el proyecto del tramo con el argumento más matizado, y conviene decirlo: la parte de **modelado** —resolver precedencias y calcular una cadencia— sería igual de cómoda en Python. Lo que decanta la balanza es dónde se ejecuta y qué hace mientras.

Primero, **el binario único en el equipo desde el que se opera**, que en un engagement interno suele ser una máquina Windows del cliente sin Python y con PowerShell vigilado — y un ejecutable propio levanta menos sospechas que un script de PowerShell que una política de ejecución va a registrar entero. Segundo, la fase de ejecución es una campaña de horas con concurrencia controlada contra varios DC, reanudable, con un reloj que no puede derivar: `x/time/rate` por grupo de política más `testing/synctest` para probar la lógica de ventanas en microsegundos es exactamente lo que el problema pide. Tercero, `net/netip` y el ecosistema de red de Go hacen trivial repartir el origen de los intentos, que es una de las palancas del eje de detección.

> [!warning]+ El coste honesto de Go aquí
> El ecosistema LDAP de Go es más pobre que el de Python o .NET. `go-ldap/ldap/v3` es la opción, pero **firma, sellado y channel binding sobre GSSAPI** requieren montar Kerberos con `jcmturner/gokrb5` y son el punto donde este proyecto va a consumir más tiempo del previsto. Con los defaults de Windows Server 2025, eso ya no es opcional. Hay que presupuestarlo en la fase 1, no descubrirlo en la 3.

# Arquitectura

El núcleo es un **resolutor de políticas puro** y un **planificador determinista**: dado un conjunto de PSO, de vínculos y de estados iniciales, la política efectiva de cada usuario y el plan son funciones, sin red y sin reloj real. Todo lo demás es adaptador, y eso es lo que permite probar la precedencia de PSO y la expiración de ventanas contra casos construidos a mano.

```mermaid
flowchart TB
  subgraph adapt["Adaptadores de recolección"]
    L1["Cliente LDAP<br/>firma + channel binding"]
    L2["Export offline<br/>JSON de una recolección previa"]
  end
  L1 & L2 --> MOD
  subgraph nucleo["Núcleo puro · sin red, sin reloj real"]
    MOD["Modelo del dominio<br/>política + PSO + vínculos + estado"]
    RES["Resolutor de política efectiva<br/>precedencia: usuario > grupo, menor número gana"]
    RB["Modelo de riesgo de BLOQUEO<br/>umbral − badPwdCount − margen"]
    RD["Modelo de riesgo de DETECCIÓN<br/>cadencia · regularidad · cuentas vigiladas"]
    PLAN["Planificador<br/>compromiso en 3 ejes"]
    MOD --> RES --> RB & RD --> PLAN
  end
  CLK["Clock inyectado<br/>ventana desde badPasswordTime"] --> RB
  MIR["mirage · 05<br/>marca de señuelo"] -.enriquece.-> RD
  PLAN --> OUT["Plan auditado<br/>+ vetos con su razón"]
  OUT -->|"--dry-run"| REP["Informe · sin tráfico"]
  OUT -->|"--execute"| EXE["Ejecutor<br/>rate limiter por grupo · reanudable"]
  EXE --> LOG["slog JSON<br/>evidencia y deconflicting"]
```

La decisión de diseño que importa: **el veto se calcula en el núcleo, no en el ejecutor**. Si la exclusión de una cuenta a punto de bloquearse depende de una comprobación en tiempo de ejecución, un fallo de red la salta. En el núcleo, el plan que sale ya no contiene esa cuenta.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| LDAP | `github.com/go-ldap/ldap/v3` | Es la opción madura del ecosistema; cubre la consulta y el `StartTLS` | Construir ASN.1/BER a mano — trabajo enorme para reinventar un cliente |
| Kerberos y firma | `github.com/jcmturner/gokrb5` para GSSAPI | Firma, sellado y channel binding, que con los defaults de Server 2025 son requisito y no mejora | Simple bind sobre LDAPS — funciona a veces, y es justo lo que la alerta de spraying por LDAP mira |
| Reloj y ventanas | Interfaz `Clock` + `testing/synctest` | La lógica de ventanas es el dominio del proyecto; con reloj virtual se prueba en microsegundos y sin *flakes*. Probar una ventana de 30 min con `Sleep` es cómo esa cobertura acaba desactivada | `time.Now()` directo — tests lentos, inestables y finalmente borrados |
| Cadencia | `golang.org/x/time/rate` por grupo de política + jitter | Un limitador independiente por política efectiva; el jitter rompe la regularidad que es la firma | Un `Sleep` global — trata a todos los grupos igual, que es el bug original del problema |
| Concurrencia | `x/sync/errgroup` con `SetLimit` | Campaña de horas con cancelación limpia y sin goroutines colgadas | Goroutines sin límite — el error que convierte un plan prudente en un barrido |
| Estado y reanudación | `modernc.org/sqlite` | La campaña se reanuda sabiendo qué ventanas consumió cada grupo; es SQL y es puro-Go | Fichero JSON reescrito — se corrompe en una interrupción, que es exactamente el caso que hay que soportar |
| Modelo de dominio | Tipos de valor con constructores validantes | <mark style="background: #FFB8EBA6;">El valor cero de Go es el enemigo aquí</mark>: un `Politica{}` vacío tiene `Umbral: 0`, que significa «sin bloqueo». Un fallo de lectura silencioso se convierte en barra libre | Structs con campos exportados rellenados a mano — un campo olvidado se lee como «sin límite» |
| Trazas | `log/slog` JSON | El registro de vetos es material de informe y de defensa | `fmt.Printf` |
| CLI | `spf13/cobra` | `model`, `plan`, `execute`, `resume`, `explain` | Flags a mano |

# Plan de implementación por fases

1. **Cliente LDAP con firma y channel binding (días 1-5).** La fase más larga y la que se subestima: GSSAPI sobre `gokrb5`, verificado contra un DC de Windows Server 2025 con los defaults nuevos. Criterio: enumerar el contenedor de PSO sin degradar a simple bind.
2. **Resolutor de política efectiva (días 6-9).** Precedencia completa, probada contra un árbol de PSO construido a mano con solapes deliberados. Sin red: el modelo entra como JSON. Al final de esta fase, `sprayplan explain <usuario>` ya dice qué política le aplica y por qué.
3. **Modelo de bloqueo y veto (días 10-13).** `badPwdCount`, `badPasswordTime`, margen, ventanas con `synctest`, y el veto calculado en el núcleo. El plan en `--dry-run` ya es utilizable.
4. **Modelo de detección y compromiso (días 14-18).** El segundo eje: regularidad, volumen, cuentas vigiladas, origen. Los tres perfiles de campaña y la salida que enseña el compromiso. Es la fase que distingue al proyecto.
5. **Ejecutor y entregable (días 19+).** Ejecución reanudable con limitador por grupo, registro de decisiones, cruce con `mirage` (05) y el laboratorio con dos PSO solapados.

# Cosas a tener en cuenta

> [!warning]+ Leer los PSO requiere permisos que quizá no tengas
> Los objetos PSO viven en `CN=Password Settings Container,CN=System,DC=…` y por defecto **solo los administradores del dominio pueden leerlos**. Con una cuenta de usuario raso vas a obtener un resultado vacío que parece decir "no hay PSO". <mark style="background: #FF5582A6;">Tratar "no puedo leerlo" como "no existe" es el fallo que bloquea cuentas</mark>: si la lectura falla, el planificador tiene que degradar a la política más conservadora que conozca y decirlo en voz alta, no asumir la del dominio.

- **El reloj de la ventana no se reinicia con un éxito.** Una autenticación correcta pone `badPwdCount` a cero, pero mientras no la haya, la ventana corre desde el último fallo. Un planificador que cuenta desde su propio arranque acumula deriva y acaba solapando ventanas.
- **Cruzar con el detector de señuelos.** Una cuenta trampa bien puesta no se bloquea nunca y está ahí para que la toques: el spraying es el disparador clásico. Antes de lanzar el plan conviene pasar la lista por el proyecto siguiente y marcar lo sospechoso — es la integración natural entre ambos.
- **Los grupos protegidos generan telemetría distinta.** Los fallos contra cuentas de `Protected Users` o de *Tier 0* suelen tener alertas dedicadas en el SIEM. El plan debería poder ordenar los objetivos para dejar lo ruidoso al final, cuando ya no importe.
- **`umbral=0` significa «sin bloqueo», no «sin datos».** Es la ambigüedad más peligrosa del modelo y hay que resolverla en el tipo, no en un comentario: un PSO con umbral cero permite intentos ilimitados, y un fallo de lectura que devuelve cero permite lo mismo. Si no se distinguen, el planificador autoriza una campaña ilimitada sobre *Tier 0*.
- **La cuenta de servicio sin bloqueo es la trampa perfecta.** `umbral=0` es también el atributo más común en un honeytoken bien montado: no se bloquea nunca precisamente para que sigas intentándolo. La herramienta debe tratar «sin bloqueo» como señal de interés para el eje de detección, no como permiso.

# Dónde se tuerce

- **Se subestima el cliente LDAP.** La fase 1 parece fontanería y es, con diferencia, la que más días consume en un dominio moderno. Empezar por el resolutor de políticas con un JSON de entrada y dejar LDAP para después es tentador y deja el proyecto sin poder probarse contra nada real.
- **Se convierte en otro sprayer.** Es la rama fácil: ya que valida credenciales, que las pruebe todas, por todos los protocolos. Ahí deja de ser un modelo de riesgo y pasa a competir con `netexec`, que lo hace mejor. El veredicto es el producto.
- **Se modela solo el bloqueo.** El plan de 2026 que ignora el eje de detección es el plan que no bloquea nada y dispara la alerta documentada. Si la fase 4 no llega, el proyecto es `SharpSpray` con PSO.
- **Se confía en el `--dry-run` sin probar la degradación.** El caso que importa no es el plan correcto: es el plan cuando la lectura de PSO falla por permisos. Si ahí no degrada a lo más conservador y lo dice a gritos, la herramienta es peor que no tenerla.

# Fuera de alcance

No implementa el ataque contra otros protocolos (SMB, Kerberos, OWA, SMTP) más allá de lo mínimo para validar el modelo; el objetivo es el planificador, no un sprayer multiprotocolo. Tampoco cubre Entra ID en la primera versión, ni modela el *smart lockout*, ni sustituye a un SIEM para medir qué alertas se dispararon de verdad — estima el riesgo, no lo observa.

# El entregable

**Criterio de terminado.** En un laboratorio con al menos dos PSO de umbrales distintos vinculados a grupos solapados, el planificador resuelve correctamente la política efectiva de cada usuario y cita el PSO responsable; una campaña completa termina con **cero cuentas bloqueadas** y con la exclusión documentada de las que llegaban con el contador alto; ante una lectura de PSO denegada por permisos, degrada a la política más conservadora y lo declara; y los tres perfiles de campaña producen planes con perfiles de riesgo medibles y distintos entre sí.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuántas cuentas bloquearía un sprayer que lee solo la política de dominio, sobre un dominio con PSO realistas</mark>. La forma de la cifra es «con la política de dominio, N de las 12 cuentas de *Tier 0* se bloquean en la segunda ronda; con el modelo de PSO, cero». Es un resultado concreto, reproducible y directamente comparable contra las herramientas de referencia. La métrica de apoyo: cero errores de resolución de política efectiva sobre una batería de casos de precedencia construidos a mano, cada uno contrastado contra lo que el DC decide de verdad.

**El laboratorio.** Un dominio con GOAD o `samba` como base, sobre un DC de Windows Server 2025 con los defaults de LDAP nuevos, y un script que planta los casos difíciles: dos PSO con precedencias cruzadas sobre grupos solapados, un PSO vinculado directamente a un usuario que ya está en un grupo con otro PSO, un PSO con `umbral=0`, varias cuentas con `badPwdCount` precargado, y una cuenta a un solo intento del bloqueo. Esos seis casos son la verdad-terreno y van versionados con el repo.

**La demo.** El veto, en treinta segundos: la lista de objetivos entra con 1.890 cuentas, el plan sale con 1.888 y dos líneas que dicen exactamente por qué faltan las otras dos, con el PSO y el `badPwdCount` que lo justifican. Y justo debajo, el aviso de que la cadencia segura coincide con la firma documentada por el defensor, con la alternativa. El README abre con el problema: *tu sprayer lee una política que no aplica a las cuentas que te importan*.

# Conexiones en el vault

La técnica base está en [[24 - Password Spraying - visión general]] y su ejecución en [[27 - Password Spraying interno]]; la enumeración de la que parte el modelo, en [[25 - Enumerar políticas de contraseñas]] y [[26 - Construir la lista de usuarios objetivo]]. El cruce con el [[05 - Detector de señuelos defensivos en Active Directory]] es directo y bidireccional: el planificador consume sus puntuaciones. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Fox-IT, [*Further abusing the badPwdCount attribute*](https://blog.fox-it.com/2017/11/28/further-abusing-the-badpwdcount-attribute/) — mecánica real de replicación del contador y el papel del PDC.
> - Microsoft Learn, documentación de *Fine-Grained Password Policies* — atributos `msDS-LockoutThreshold`, `msDS-LockoutObservationWindow`, `msDS-PasswordSettingsPrecedence` y reglas de precedencia.
> - `dafthack/DomainPasswordSpray` y `iomoath/SharpSpray` — estado del arte del que parte este proyecto (consultado 2026-08-04).
> - Microsoft Learn, [*Compromised credential alerts* de Defender for Identity](https://learn.microsoft.com/en-us/defender-for-identity/compromised-credentials-alerts) — la descripción del patrón de spraying con espera de ~30 minutos y el periodo de aprendizaje de una semana de la alerta de fuerza bruta (consultado 2026-12-28).
> - Microsoft Learn, [*What's new in Defender for Identity*](https://learn.microsoft.com/defender-for-identity/whats-new) — la alerta de posible enumeración de Active Directory vía **ADWS**, añadida en enero de 2026, y la de Kerberoasting por LDAP sigiloso.
> - Microsoft Learn, [*LDAP signing*](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing) y TrustedSec, [*LDAP Channel Binding and LDAP Signing*](https://trustedsec.com/blog/ldap-channel-binding-and-ldap-signing) — los defaults de Windows Server 2025 y su alcance (despliegues nuevos frente a actualizaciones in-place).
