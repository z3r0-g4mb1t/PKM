---
tags:
  - Proyectos
  - Go
  - Windows
  - Evasion
  - Tipo/Proyecto
Descripción: "Mide qué ve el EDR —hooks de userland, callbacks de kernel, providers ETW, registros WESP y programas eBPF— y produce un mapa de visibilidad sin desactivar nada"
Fecha de actualización: 2026-12-28
Nota previa: "[[10 - Cazador de SSRF moderno]]"
Nota siguiente: "[[12 - Fuzzer adversarial de clasificadores]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 5-6 semanas
Lenguaje: Go
---

**Nombre propuesto**: `blindspot`

Un red teamer autorizado que va a operar sobre un host con EDR trabaja a ciegas respecto a lo único que de verdad importa: <mark style="background: #FFB86CA6;">qué de lo que va a hacer deja rastro</mark>. ¿Están enganchadas las funciones de `ntdll` que va a tocar? ¿Registra el producto el *callback* de creación de proceso? ¿Consume ETW-Ti? Hoy eso se averigua por prueba y error —haces algo, salta una alerta, aprendes—, y cada iteración es una detección más en el SIEM del cliente. Igual que el `mirror` (02) te dice cómo te ve la red antes de que te bloqueen, `blindspot` te dice qué ve el EDR **antes** de tocarlo.

La distinción es el proyecto entero: <mark style="background: #FF5582A6;">esto mide, no evade</mark>. Lee la telemetría y la reporta; nunca la modifica.

# El problema que resuelve

El EDR moderno no es una fuente de datos, son varias e independientes: hooks *inline* en espacio de usuario (las primeras instrucciones de funciones críticas de `ntdll`), *callbacks* de kernel (aviso privilegiado de que un proceso arranca, una imagen carga o se pide un *handle*), ETW y su variante de kernel ETW-Ti, AMSI para contenido de *scripts*, y los *minifilters* de sistema de ficheros. <mark style="background: #ADCCFFA6;">Cada fuente ve una cosa distinta, y cada despliegue las activa en distinto grado</mark>.

Nadie tiene la foto consolidada de qué está realmente activo en **este** host. El red teamer la reconstruye disparando alertas. Y el defensor sufre el problema simétrico: <mark style="background: #8000E1A6;">asume que su EDR lo ve todo porque está instalado, sin verificar que los callbacks están registrados y que ETW-Ti se está consumiendo de verdad</mark>. Un producto que no consume ETW-Ti tiene un punto ciego enorme y su panel no lo dice.

# El cambio de régimen de noviembre de 2026

> [!danger]+ WESP alcanzó disponibilidad general el 17 de noviembre de 2026, y eso invierte la conclusión del diff de `.text`
> La versión anterior de esta nota daba por sentado el modelo clásico: si el EDR te vigila desde user-land, hay hooks *inline* en `ntdll`, y compararlos contra el disco los revela. La **Windows Endpoint Security Platform** rompe esa premisa. Microsoft expone APIs de modo usuario para que los fabricantes saquen sus protecciones del kernel, y en esta primera versión cubre **cuatro áreas**: sistema de ficheros, procesos, registro y Object Manager.
>
> El efecto para esta herramienta es el peor posible: un producto sobre WESP puede **ver y bloquear más** sin dejar un solo byte modificado en `ntdll`. <mark style="background: #FF5582A6;">«No encuentro hooks» deja de significar «no me está mirando» y pasa a significar «no veo por dónde me mira»</mark>, que es exactamente la conclusión invertida que convierte un mapa de visibilidad en una trampa. Un `blindspot` que solo haga el diff clásico le dirá al operador que el host es ciego justo cuando no lo es.
>
> La respuesta de diseño: el mapa deja de ser una lista de fuentes y pasa a ser **un régimen declarado**. La herramienta tiene que responder «este host está en régimen clásico / en régimen WESP / en régimen mixto», y rechazar emitir veredicto de visibilidad sin haberlo determinado. Es la misma lección estructural que el régimen de IMDS en el proyecto 10, y por el mismo motivo: asumir el régimen produce un informe confiado y falso.

Los detalles que condicionan el alcance, y que conviene no idealizar:

| Hecho | Consecuencia para el auditor |
| - | - |
| GA el **17 de noviembre de 2026**; las APIs siguen marcadas como *preview* en la documentación | El parque real está a medio migrar: hay que medir, no suponer |
| Solo **Windows 11**; **no cubre Windows Server** | En un dominio típico convivirán los dos regímenes: estaciones en WESP y servidores en el clásico |
| Los fabricantes **pueden conservar componentes de kernel** | «Régimen mixto» no es un caso raro, es el esperado |
| Bitdefender y Sophos apuntaban al **cuarto trimestre de 2026** | La adopción empieza ahora; durante 2027 el mapa cambia bajo los pies |
| Escribir sobre WESP exige pertenecer a **MVI** y firmar con Azure Artifact Signing | <mark style="background: #FFB8EBA6;">No puedes escribir una herramienta *sobre* WESP, pero sí **enumerar** quién se ha registrado en él</mark> |

Y el regalo que el cambio trae: con cuatro áreas bien definidas, aparece un hallazgo auditable que antes no existía — **un producto registrado en dos de las cuatro áreas tiene un punto ciego documentable**, y eso es lo más accionable que un informe de visibilidad puede entregar.

# Alcance del proyecto

Una herramienta de auditoría que enumera las fuentes de telemetría activas y produce un mapa de visibilidad. **No desactiva nada, por diseño.** Enumera:

- **Régimen de vigilancia.** La primera pregunta, y la que condiciona la interpretación de todo lo demás: clásico, WESP o mixto.
- **Hooks de espacio de usuario.** Compara el `.text` de `ntdll`/`kernel32` cargado en memoria contra la copia limpia en disco y lista qué funciones están modificadas —es decir, qué llamadas está observando el EDR desde user-land—.
- **Registros WESP.** Qué áreas de las cuatro tienen un consumidor registrado.
- **Callbacks de kernel y minifilters.** Qué notificaciones (proceso, hilo, carga de imagen, *handle*) tienen consumidor, y qué *minifilters* están montados con qué altitud. Con una distinción honesta de privilegio, desarrollada abajo.
- **Sesiones y providers ETW.** Qué se está consumiendo, con foco en **ETW-Ti**, que se genera desde el kernel y sigue viendo lo que un desenganche de user-land no evita.
- **AMSI.** Qué *providers* están registrados para inspeccionar contenido de *scripts*.
- **Plano Linux.** Qué programas eBPF están cargados y a qué puntos enganchan, qué reglas de `auditd` están activas, y si el host tiene el punto ciego de `io_uring`.
- **Correlación.** Cruza cada fuente activa con la clase de técnica que cazaría, para que el resultado no sea una lista de hooks sino un **mapa de qué se ve y qué no**.

# El plano Linux, que la versión anterior ignoraba por completo

El parque que un red teamer pisa hoy no es solo Windows, y en Linux el problema es el mismo con otras piezas. La telemetría vive en **programas eBPF enganchados a tracepoints, kprobes y hooks LSM**, en reglas de `auditd`, y en consumidores tipo Falco. Enumerar qué hay cargado y dónde engancha es el equivalente exacto del inventario de callbacks, y <mark style="background: #ADCCFFA6;">en Linux se puede hacer desde espacio de usuario sin driver ninguno</mark>: el kernel expone la iteración de programas BPF y la información de cada uno por API.

El punto ciego de referencia, el `io_uring` del plano Linux, es el análogo perfecto de ETW-Ti: un EDR que instrumenta llamadas al sistema mediante kprobes sobre `read`/`write`/`openat` **no ve nada** de las mismas operaciones ejecutadas por `io_uring`, porque no pasan por ahí. Es una pregunta binaria, comprobable y de altísimo valor para el defensor: ¿tu sensor engancha en un punto que `io_uring` evita?

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Determinación del régimen | Sin ella, todas las demás respuestas se interpretan mal; es la fase 1 por necesidad |
| Diff de `.text` memoria vs disco | Identifica los hooks de user-land sin depender de una lista precargada de firmas del EDR |
| Inventario de registros WESP | La capa nueva; un producto registrado en 2 de 4 áreas es un hallazgo con nombre y apellidos |
| Inventario de callbacks y minifilters | La capa que el desenganche de user-land no afecta; sin ella, el mapa miente por optimista |
| Enumeración de ETW-Ti | Detecta el punto ciego más caro: un EDR que no consume ETW-Ti ve mucho menos de lo que su panel sugiere |
| Inventario eBPF y puntos de enganche | El plano Linux, con la pregunta de `io_uring` como hallazgo estrella |
| Telemetría en capas, no binaria | Muestra qué fuente ve cada acción; "sin hook" no es "invisible" si el callback de kernel sigue mirando |
| Informe legible por el equipo azul | La salida vale para un purple: dice dónde el despliegue tiene huecos, con lenguaje de defensor |
| Cero escritura sobre la telemetría | Solo lee; es lo que lo separa de una herramienta de evasión y lo que lo hace presentable |

# Funcionalidades secundarias

- **Declaración explícita del nivel de confianza por fuente**: qué se midió directamente, qué se infirió y qué no se pudo observar con los privilegios disponibles. Es lo que impide que un mapa parcial se lea como completo.
- **Matriz técnica → fuente que la vería**, generada a partir del inventario. Es la traducción del dato crudo a la decisión operativa, y lo único que el operador va a leer de verdad a las dos de la mañana.
- **Diff entre hosts**: dos estaciones del mismo dominio con configuraciones de sensor distintas es el hallazgo más común en un despliegue grande, y nadie lo busca.
- **Huella de la propia auditoría**: qué deja `blindspot` al medir, medido contra sí mismo. Es honestidad instrumentada y además es un buen chiste de ingeniería.
- **Export al informe en lenguaje de defensor**, con la recomendación concreta: «registra el área de Object Manager», «habilita el consumo de ETW-Ti», «tu sensor no cubre `io_uring`».

# Casos de uso y actores

**Actores:**

- **Red teamer autorizado** antes de operar sobre un host, el caso canónico.
- **Equipo purple** que necesita validar que el despliegue ve lo que el panel promete.
- **Ingeniero de detección del cliente**, que descubre que la mitad del parque tiene una configuración distinta de la que cree.
- **Comprador de un EDR**, que puede por fin comparar dos productos por lo que registran en vez de por su folleto.

**Casos de uso:**

- Saber antes de actuar que el host consume ETW-Ti, y por tanto que el desenganche de `ntdll` no serviría de nada.
- Documentar que una estación en régimen WESP está registrada en procesos y ficheros pero no en registro ni Object Manager.
- Encontrar que los servidores del dominio siguen en régimen clásico mientras las estaciones migraron.
- Entregar al cliente la lista de huecos de su propio despliegue, con la recomendación por hueco.

# Qué existe ya y dónde se queda corto

**TelemetrySourcerer** (jthuraisamy) enumera hooks de user-mode y sesiones ETW **y los deshabilita** —resalta precisamente los *providers* "relevantes para desactivar"—. La familia de herramientas de evasión (EDRSandblast y compañía) hace lo mismo: <mark style="background: #FFB8EBA6;">enumeran la telemetría como paso previo a cegarla</mark>. Del otro lado, Moneta o PE-sieve detectan anomalías de memoria con óptica forense de caza de malware.

`blindspot` toma la capacidad de enumeración de las primeras y se detiene ahí, dándole la vuelta al propósito: de *"qué desactivo"* a *"qué ve el EDR, y qué no"*. Es la mitad que a un auditor o a un equipo *purple* le falta: la foto de la vigilancia, sin la palanca para apagarla. Y a diciembre de 2026 hay un hueco adicional que es temporal y por eso vale oro: **ninguna de esas herramientas enumera registros WESP**, porque la plataforma tiene seis semanas de vida.

# Lo que la defensa de 2026 te va a romper

- **WESP, que ya está desarrollado arriba**, y cuya consecuencia práctica es que el diff de `.text` pasa de ser la fuente principal a ser una fuente más — y en los hosts migrados, la menos informativa.
- **Enumerar es, en sí, comportamiento de reconocimiento de defensas.** Abrir `ntdll` desde disco y leer el `.text` de procesos ajenos es, conductualmente, lo que hace un desenganchador antes de desenganchar. Un EDR que modela intención no distingue tu auditoría de un `EDRSandblast` en su primer paso. <mark style="background: #FF5582A6;">Esta herramienta genera exactamente la telemetría que mide</mark>, y hay que decirlo en el README, no en una nota al pie.
- **La enumeración de callbacks de kernel se ha ido cerrando.** El camino clásico —leer los arrays de notificación del kernel— exige un driver, y con arranque seguro, integridad de código impuesta por hipervisor y la lista de bloqueo de drivers vulnerables, cargar uno en 2026 no es una opción para una herramienta de auditoría. La respuesta honesta no es intentarlo: es **degradar y decirlo**.
- **La firma y la pertenencia a MVI cierran la puerta de delante.** No se puede escribir un consumidor WESP sin ser fabricante acreditado. La única posición disponible es la de observador externo del registro, y eso limita la profundidad del dato — límite que hay que declarar, no disimular.
- **En Linux, el sensor puede estar oculto a propósito.** Un rootkit eBPF puede esconderse de la propia enumeración, así que un inventario vacío no prueba que no haya nada enganchado. Para el caso de uso de auditoría autorizada es aceptable; para el de reconocimiento, no.

# Por qué Go

Por el acceso a la API nativa sin ceremonia: `golang.org/x/sys/windows` da las llamadas que hacen falta con un solo binario estático de salida y cross-compilación desde el portátil, que es justo lo que una herramienta que se deja caer en un host del cliente necesita. Y `debug/pe` está en la **biblioteca estándar**: parsear el PE limpio del disco para obtener el `.text` de referencia no añade ninguna dependencia.

El argumento decisivo, sin embargo, es el plano Linux: <mark style="background: #ADCCFFA6;">`cilium/ebpf` es la librería de referencia del ecosistema eBPF y es Go</mark>. Iterar los programas BPF cargados y consultar su información y sus puntos de enganche se hace desde Go mejor que desde cualquier otro lenguaje, y es lo que convierte el proyecto en multiplataforma de verdad en vez de en «una herramienta de Windows con una nota sobre Linux».

> [!warning]+ Los dos costes honestos de Go aquí
> **ETW es territorio de C.** Consumir ETW desde Go significa envolver `advapi32` a mano o depender de un *wrapper* poco mantenido. Para *enumerar* sesiones y providers —que es lo que este proyecto necesita— basta con llamadas puntuales envueltas sobre `x/sys/windows`; para consumir eventos en caliente, Go no es el lenguaje. Conviene acotar el alcance a enumeración y no prometer consumo.
>
> **Sin driver no hay arrays de callbacks.** Desde modo usuario no se pueden leer las tablas de notificación del kernel. Lo que **sí** es accesible desde user-mode es la enumeración de *minifilters* por la API de `fltlib`, y la lista de drivers cargados. El mapa honesto dice «minifilters: medidos; callbacks de notificación: inferidos a partir de los drivers presentes; confianza: media» — y esa honestidad es más valiosa que una cifra inventada.

# Arquitectura

Cada fuente es un **sonda independiente** que implementa la misma interfaz y devuelve un resultado con su nivel de confianza. El correlador y el generador del mapa son puros, y por tanto la parte interesante se prueba contra inventarios guardados, sin host ni EDR.

```mermaid
flowchart TB
  REG["Determinación del régimen<br/>clásico · WESP · mixto"] --> SONDAS
  subgraph SONDAS["Sondas · una interfaz común, solo lectura"]
    direction LR
    subgraph win["Windows"]
      S1["Diff .text<br/>memoria ↔ debug/pe"]
      S2["Registros WESP<br/>4 áreas"]
      S3["Minifilters<br/>fltlib · medido"]
      S4["Drivers cargados<br/>callbacks · inferido"]
      S5["Sesiones y providers ETW<br/>foco ETW-Ti"]
      S6["Providers AMSI"]
    end
    subgraph lnx["Linux"]
      L1["Programas eBPF<br/>cilium/ebpf · puntos de enganche"]
      L2["Reglas auditd"]
      L3["Punto ciego io_uring<br/>¿engancha donde no pasa?"]
    end
  end
  SONDAS --> CONF["Resultado + nivel de confianza<br/>medido · inferido · no observable"]
  CONF --> NUC
  subgraph NUC["Núcleo puro · sin host"]
    MAPA["Mapa de visibilidad por capas"]
    MATRIZ["Matriz técnica → fuente que la vería"]
    HUECO["Detector de huecos<br/>2 de 4 áreas · sin ETW-Ti · sin io_uring"]
    MAPA --> MATRIZ
    MAPA --> HUECO
  end
  NUC --> OUT1["Informe de operador<br/>qué deja rastro"]
  NUC --> OUT2["Informe de defensor<br/>hueco + recomendación"]
  DIFFH["Diff entre hosts"] --- MAPA
  SELF["Huella de la propia auditoría"] -.mide.-> SONDAS
```

La decisión estructural: **el nivel de confianza viaja con cada dato**, no en una nota al final. Un mapa que no distingue lo medido de lo inferido es el fallo de diseño que hace que un operador se crea invisible.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| API de Windows | `golang.org/x/sys/windows` | Llamadas nativas sin cgo, binario estático y cross-compilación desde el portátil | cgo con cabeceras del SDK — rompe la compilación cruzada, que es el requisito de despliegue |
| PE limpio de disco | `debug/pe` (stdlib) | Obtener el `.text` de referencia sin dependencias; la comparación es byte a byte sobre secciones | Librería externa de PE — innecesaria, y `debug/pe` es la del propio toolchain |
| Lectura de memoria remota | `ReadProcessMemory` vía `x/sys/windows` | Es la operación mínima; cuanto menos se toque el proceso objetivo, menos huella | Inyección para leer desde dentro — eso ya es comportamiento de ataque, no de auditoría |
| Minifilters | API de `fltlib` (`FilterFindFirst`/`FilterFindNext`) envuelta | **Accesible desde modo usuario**: da nombre y altitud de cada filtro montado, que es dato medido y no inferido | Driver propio para leer callbacks — con arranque seguro y la lista de bloqueo, inviable y además desproporcionado |
| ETW | Envoltorios puntuales de `advapi32` (`QueryAllTraces`, `EnumerateTraceGuidsEx`) | Enumerar sesiones y providers activos es un puñado de llamadas; es el alcance correcto | Consumir eventos ETW en caliente desde Go — es trabajo de C y no hace falta para el mapa |
| eBPF | `github.com/cilium/ebpf` | Itera los programas cargados y consulta su información y enganches **sin cargar nada**: es exactamente la postura de solo lectura | `bpftool` por shell — crea un proceso hijo, depende del binario y es la señal más fácil de detectar |
| auditd y tracing | Lectura de `/proc` y `/sys/kernel/tracing` | Ficheros de texto; cero dependencias y cero procesos nuevos | Ejecutar `auditctl -l` — otra vez, proceso hijo evitable |
| Sondas | Interfaz común con resultado + confianza | Añadir una fuente es implementar una interfaz; el núcleo no cambia. Es lo que permitió meter WESP sin reescribir nada | Funciones sueltas por fuente — cada fuente nueva toca el correlador |
| Fixtures de prueba | Inventarios serializados en JSON en el repo | El mapa y el detector de huecos se prueban en CI sin host, sin EDR y sin privilegios | Probar solo en laboratorio manual — nada es reproducible y la regresión no se ve |
| Informe | `text/template` + `log/slog` JSON | Dos salidas del mismo dato: operador y defensor | Una sola salida — el defensor no lee «hook en `NtWriteVirtualMemory`» |

# Plan de implementación por fases

1. **Modelo, confianza y régimen (días 1-6).** La interfaz de sonda, el resultado con nivel de confianza, el mapa por capas y el detector de huecos, todo probado contra inventarios guardados. Más la lógica que determina el régimen. Sin tocar ningún host.
2. **Sondas de Windows clásicas (días 7-15).** Diff de `.text` con `debug/pe`, minifilters por `fltlib`, drivers cargados, sesiones ETW con foco en ETW-Ti, y providers AMSI. Criterio: sobre un host con un EDR conocido, las funciones enganchadas salen bien.
3. **Sondas de Linux (días 16-23).** Inventario eBPF con `cilium/ebpf`, puntos de enganche, reglas de `auditd`, y la comprobación del punto ciego de `io_uring`. Es la fase que convierte el proyecto en multiplataforma.
4. **Registros WESP (días 24-30).** Enumeración de las cuatro áreas y su cruce con el régimen. Es la capacidad diferencial y la que ninguna herramienta pública tiene todavía.
5. **Correlación, diff entre hosts y entregable (días 31+).** Matriz técnica → fuente, comparación entre máquinas del mismo dominio, los dos informes y la medición de la propia huella.

# Cosas a tener en cuenta

> [!warning]+ El valor depende de que NO sea una herramienta de evasión
> En el momento en que se le añade la capacidad de deshabilitar la telemetría, deja de ser un auditor y se convierte en `TelemetrySourcerer`. <mark style="background: #FF5582A6;">La línea es el propósito: `blindspot` lee y reporta, jamás escribe sobre la telemetría</mark>. Mantener esa línea es lo que lo hace usable por el equipo azul, presentable en un informe y defendible en un portfolio. Cruzarla lo convierte en otra cosa que ya existe.

- **Auditar también tiene huella.** Leer el `.text` de otro proceso o abrir *handles* para inventariar es actividad que algunos EDR alertan. La propia auditoría no es invisible, y eso hay que documentarlo, no esconderlo.
- **Requiere privilegios y hay que ser honesto sobre ello.** El inventario de callbacks de kernel necesita visibilidad de kernel; sin ella, la herramienta debe degradar a lo observable desde user-land y **decir** que su mapa es parcial, no fingir una foto completa.
- **El mapa es información sensible.** Le dice a un atacante exactamente dónde el cliente no tiene ojos. Se custodia y se destruye como el registro de operación (01) y el grafo de red (06).
- **Ausencia de hook no es vía libre.** Es el error de razonamiento clásico: se desengancha `ntdll` y se cree uno invisible, ignorando que ETW-Ti y los callbacks siguen reportando. El mapa por capas existe precisamente para no cometerlo — y con WESP el error se vuelve más fácil de cometer, no menos.
- **El mapa caduca.** Una actualización del sensor, una política nueva o un reinicio cambian el inventario. Un mapa con fecha es un dato; un mapa sin fecha es una suposición. Y durante 2027, con la migración a WESP en marcha, la caducidad se mide en semanas.
- **Un inventario vacío no prueba ausencia.** Ni en Windows ni —sobre todo— en Linux, donde un programa eBPF puede ocultarse de la enumeración. «No observé nada» y «no hay nada» son afirmaciones distintas.

# Dónde se tuerce

- **Se le pone el interruptor.** El modo de fallo que mata el proyecto: una vez enumerada la telemetría, desactivarla son cincuenta líneas más, y con ellas se evapora todo lo que hacía presentable la herramienta.
- **Se asume el régimen clásico.** El bug específico de 2026-2027: el diff de `.text` sale vacío en un host migrado y la herramienta informa «sin vigilancia de user-land», que el operador lee como «vía libre». Es el fallo más caro posible, y por eso el régimen es la fase 1.
- **Se queda en Windows.** La deriva natural —el ecosistema de referencia es Windows— y la que deja la mitad del parque sin cubrir, justo la mitad donde Go tiene la mejor librería del ecosistema.
- **Se persigue el consumo de ETW.** Intentar consumir eventos en caliente desde Go consume semanas y no aporta al mapa, que solo necesita saber qué está activo.
- **Se reporta lo inferido como medido.** Y entonces el informe es peor que no tenerlo, porque induce confianza donde hay conjetura.

# Fuera de alcance

No desactiva, no desengancha, no evade, no manipula la telemetría de ninguna forma. No es un EDR ni un producto de detección. No carga drivers ni programas eBPF: solo enumera lo que ya está. No consume eventos ETW en caliente. Enumera la superficie de visibilidad, la reporta y se detiene —esa frontera es el diseño, no una limitación temporal—.

# El entregable

**Criterio de terminado.** Sobre un host con un EDR conocido, determina correctamente el régimen de vigilancia; lista las funciones enganchadas, los minifilters montados y las sesiones ETW-Ti activas, distinguiendo en el informe lo medido de lo inferido; sobre un host Linux con un sensor eBPF, lista los programas cargados y sus puntos de enganche y responde si el sensor cubre `io_uring`; y produce un informe con el que un defensor detecta un punto ciego real —que ETW-Ti no se está consumiendo, o que el producto se registró en dos de las cuatro áreas de WESP— sin que la herramienta haya modificado un solo byte de la telemetría.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuántas de las fuentes activas no habrían aparecido mirando solo los hooks de user-land</mark>, medida por host. La forma de la cifra es «el diff de `ntdll` ve 1 de las 6 fuentes activas de este host», y es el argumento entero contra el razonamiento de «me desenganché, soy invisible». La métrica de apoyo, la de honestidad: **qué porcentaje del mapa es medido frente a inferido**, reportado en cada ejecución. Un auditor que no publica su propia incertidumbre no es un auditor.

**El laboratorio.** Máquinas virtuales con tres configuraciones de sensor distintas —un producto en régimen clásico, uno en régimen WESP, y uno mixto—, más un host Linux con un sensor eBPF que engancha por kprobes y otro que engancha por LSM, para que la pregunta de `io_uring` tenga respuestas opuestas. Los casos difíciles plantados: un host sin consumo de ETW-Ti, un producto registrado en solo dos áreas de WESP, dos estaciones del mismo dominio con políticas distintas, y un Windows Server que por definición no puede estar en WESP.

**La demo.** La inversión de la conclusión, en treinta segundos: dos hosts, en el primero el diff de `ntdll` encuentra treinta funciones enganchadas y en el segundo ninguna — y `blindspot` informa de que **el segundo te ve más**, porque está en régimen WESP con las cuatro áreas registradas. Es contraintuitivo, es nuevo desde noviembre de 2026, y es el fallo de razonamiento que la herramienta existe para prevenir. El README abre con el problema: *«no encontré hooks» y «no me está mirando» dejaron de ser la misma frase el 17 de noviembre de 2026*.

# Conexiones en el vault

El marco es [[00 - Anatomía de un EDR]] y, sobre todo, [[01 - Mapa de telemetría de Windows]] —la herramienta es, en esencia, ese mapa hecho instrumento—; el porqué de cada fuente, en [[02 - Cómo se construye una detección]]. Las capas que enumera están en [[04 - Function-hooking DLLs]], [[06 - Syscalls directos e indirectos]] y [[07 - Notificaciones de creación de proceso e hilo]]; y [[05 - Unhooking y remapping de ntdll]] es la contraparte exacta —`blindspot` detecta lo que esa técnica quita—. Filosóficamente es el [[02 - Espejo de huella del atacante]] trasladado de la red al sistema, y comparte con el [[10 - Cazador de SSRF moderno]] la misma lección de ingeniería: el régimen se mide, no se supone. El mapa que produce alimenta las decisiones del [[14 - Orquestador de operación]] y las del [[15 - Implante C2 con OPSEC medible]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Vaadata, [*EDR — How It Works and Detection Mechanisms*](https://www.vaadata.com/en/blog/edr-endpoint-detection-and-response-how-it-works-and-detection-mechanisms/) — hooking de user-land y callbacks de kernel como fuentes de telemetría (consultado 2026-08-04).
> - Praetorian, [*ETW Threat Intelligence and Hardware Breakpoints*](https://www.praetorian.com/blog/etw-threat-intelligence-and-hardware-breakpoints/) — por qué ETW-Ti ve lo que el desenganche de user-land no evita.
> - Jackson Thuraisamy, [`TelemetrySourcerer`](https://github.com/jthuraisamy/TelemetrySourcerer) — la capacidad de enumeración de la que `blindspot` se queda solo con la mitad de lectura.
> - Microsoft, [*Windows endpoint security platform*](https://learn.microsoft.com/en-us/windows/win32/w11endpointsecurity/) — las APIs de modo usuario y las cuatro áreas cubiertas (sistema de ficheros, procesos, registro, Object Manager); a diciembre de 2026 siguen marcadas como *preview* pese al GA (consultado 2026-12-28).
> - TechRepublic, [*Microsoft launches new Windows 11 security platform to reduce antivirus crashes*](https://www.techrepublic.com/article/news-windows-11-antivirus-security-platform/) — el GA del 17 de noviembre de 2026, el requisito de MVI y Azure Artifact Signing, la exclusión de Windows Server y los plazos de adopción de los fabricantes. Es fuente secundaria: contrastar cada detalle contra la documentación de Microsoft antes de codificar una sonda sobre él.
> - [`cilium/ebpf`](https://github.com/cilium/ebpf) — la librería con la que se enumeran los programas BPF cargados y sus puntos de enganche sin cargar nada.
