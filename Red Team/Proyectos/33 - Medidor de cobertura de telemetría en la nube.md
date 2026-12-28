---
tags:
  - Proyectos
  - Python
  - Pentesting
  - Tipo/Proyecto
Descripción: "Mide qué acciones del plano de control de la nube llegan de verdad al SIEM del cliente y con cuánto retraso, acción por acción, en vez de confiar en la media documentada"
Fecha de actualización: 2026-12-27
Nota previa: "[[32 - Triaje de radio de impacto de credenciales filtradas]]"
Nota siguiente: "[[34 - Estándar de ingeniería del catálogo Python]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `telemetrygap`

Todo el mundo asume que el plano de control de la nube está registrado. La pregunta operativa es otra, y nadie la responde con datos: <mark style="background: #ADCCFFA6;">¿qué acciones producen un evento que de verdad llega al SIEM, y cuánto tarda en ser consultable?</mark> La diferencia entre la respuesta documentada y la real es la ventana del atacante. `telemetrygap` la mide: ejecuta acciones canario inocuas en el plano de control, espera a verlas aparecer en el destino de logs del cliente, y produce una matriz de **cobertura y latencia por tipo de acción** — el equivalente cloud de un pre-mortem de detección, pero medido en vez de modelado.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Un assessment de nube comprueba que CloudTrail está activo, que hay un *trail* multi-región y que los logs van a un bucket. Lo que no comprueba casi nadie es si ese pipeline **funciona de punta a punta para cada tipo de acción y con qué retraso**. Y resulta que las dos cosas varían mucho más de lo que la gente cree:

| Hecho medido | Consecuencia |
| - | - |
| AWS documenta una media de **~5 minutos** para la entrega de eventos de CloudTrail, cifra que **actualizó en marzo de 2023** (antes se citaba 15 minutos), y que **no garantiza** | La suposición de «15 minutos» que arrastran muchos runbooks es vieja, y la de «5 minutos» es una media, no un techo |
| Una medición independiente (Tracebit, con Athena) encontró un **p99 de poco más de 5 minutos y una media cercana a 2,5**, con excepciones raras de horas | La distribución tiene cola larga: la media no sirve para dimensionar una ventana de detección |
| La ruta de recolección domina: **sondeo de S3** da típicamente de 5 a 15 minutos y más de 30 durante incidentes de servicio de AWS, mientras que la entrega por **EventBridge** baja de 1 minuto | <mark style="background: #FFB86CA6;">El retraso no lo pone el proveedor: lo pone la arquitectura de recolección del cliente</mark> |
| En Azure, la documentación del propio Microsoft es **inconsistente entre versiones de la misma página**: una da de 30 segundos a 15 minutos, otra de 3 a 20 | Ni el proveedor tiene un número único que dar |

> [!important]+ El número que importa no está en ninguna documentación
> Ninguna de esas cifras describe el entorno concreto del cliente, porque el retraso total es la suma de la entrega del proveedor **más** la ruta de recolección, el agente, la cola intermedia y la indexación del SIEM. El único número honesto es el medido, y `telemetrygap` existe para medirlo. Y de paso responde la pregunta que es todavía más incómoda: cuántos tipos de acción **no aparecen nunca**.

# El hueco de cobertura que casi nadie audita

Más grave que la latencia es la ausencia. En AWS, los **eventos de datos** —acceso a objetos de S3, invocaciones de Lambda, operaciones de DynamoDB— **no se registran por defecto** y cuestan dinero habilitarlos. El resultado típico, repetido en entorno tras entorno: el plano de control está impecablemente registrado y la exfiltración real de datos desde un bucket es invisible. Un assessment que solo mira la configuración del *trail* da el entorno por bueno.

La matriz que el proyecto produce tiene por eso **dos ejes**, y el segundo es el que sorprende al cliente:

- **Latencia**: cuánto tarda cada tipo de acción en ser consultable (p50, p95 y máximo observado, no la media).
- **Cobertura**: qué tipos de acción no generan evento, no llegan al destino, o llegan sin los campos que una detección necesitaría.

# Alcance del proyecto

Cuatro piezas:

1. **Catálogo de acciones canario.** Acciones del plano de control deliberadamente **inocuas, idempotentes y reversibles**, una por cada familia que importa a un detector: una lectura de IAM, una enumeración de recursos, una creación-y-borrado de un recurso efímero y barato, una operación sobre datos (si está autorizada), un intento de acción denegada. Cada canario lleva un identificador único que lo hace localizable en el log.
2. **Ejecutor con marca de tiempo.** Lanza el canario y registra el instante exacto, la región, el principal y el identificador. Es la referencia temporal contra la que se mide todo lo demás.
3. **Buscador en el destino.** Consulta el destino de logs del cliente —CloudWatch Logs, el bucket de S3 vía Athena, el workspace de Log Analytics, o el SIEM directamente— buscando el identificador, con reintentos hasta un plazo máximo. Devuelve el instante en que el evento pasó a ser consultable.
4. **Informe de matriz.** Cobertura y latencia por acción, por región y por ruta de recolección, con los percentiles y los casos no encontrados marcados como tales.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| - | - |
| Canarios identificables unívocamente | Sin un identificador propio en el evento, encontrarlo en un log de millones de líneas es inviable y el experimento no se puede repetir |
| Medición de latencia end-to-end hasta *consultable* | No hasta «entregado»: hasta que una consulta del SOC lo encontraría, que es el momento que importa para una detección |
| Percentiles en vez de media | La cola es lo que define la ventana del atacante; la media la oculta |
| **Detección de huecos de cobertura** | El hallazgo que paga el trabajo: los tipos de acción que no llegan nunca, con los eventos de datos de S3 a la cabeza |
| Desglose por región y por ruta de recolección | Un *trail* multi-región mal propagado o una región sin recolección es un hueco entero, y se ve en el desglose |
| Verificación de campos, no solo de presencia | Un evento que llega sin la IP de origen o sin el `userIdentity` completo no sostiene una detección: llegar no es bastar |

# Funcionalidades secundarias

- **Modo multi-nube**: AWS primero, luego Azure (Activity Log) y GCP (Cloud Audit Logs), por adaptadores.
- **Correlación con alertas**: medir no solo cuándo el evento es consultable sino cuándo —si llega a hacerlo— se dispara la alerta correspondiente, que es la latencia que de verdad vive el SOC.
- **Perfil de degradación**: repetir la medición bajo carga o durante una ventana de mantenimiento, donde las colas se alargan.
- **Reutilización defensiva como prueba de regresión**: el mismo canario ejecutado periódicamente detecta el día en que el pipeline se rompió — que es la clase de avería que nadie nota hasta que hace falta el log.

# Casos de uso y actores

- **Red teamer** planificando una operación contra un entorno cloud: saber qué acciones son invisibles y cuánto margen hay antes de que las visibles lleguen al SOC.
- **Equipo de detección e ingeniería de seguridad**: validar que su pipeline funciona para todo y no solo para lo que probaron el día del despliegue.
- **Purple team**: la matriz es el punto de partida objetivo para priorizar qué telemetría habilitar, con el coste de los eventos de datos sobre la mesa.
- **Auditoría de cumplimiento**: la diferencia entre «CloudTrail está activo» y «los eventos llegan en X minutos y estos no llegan» es la diferencia entre una casilla marcada y un control verificado.

# Qué existe ya y dónde se queda corto

| Herramienta | Qué hace | Por qué no cubre esto |
| - | - | - |
| **Prowler / ScoutSuite / Steampipe** | Auditan la **configuración**: ¿hay trail? ¿es multi-región? ¿está cifrado? | Comprueban que el control existe, no que **funcione end-to-end**. Un trail correctamente configurado cuyo destino no se indexa pasa el check |
| **Stratus Red Team** (DataDog) | Emula TTP de nube para validar detecciones | Está orientado a *si la detección dispara*, no a medir cobertura y latencia por familia de acción de forma sistemática. Son complementarios: Stratus prueba la regla, esto prueba la tubería |
| **Atomic Red Team (cloud)** | Pruebas atómicas de técnicas | Mismo caso: valida la detección, no caracteriza el pipeline |
| **CloudTrail Lake / Athena a mano** | Permiten consultar y medir | Es la herramienta de medición, no la metodología ni el informe. Hacerlo a mano para 30 tipos de acción × 4 regiones no se hace |
| **El auditor de EDR del catálogo de Go** | Mide cobertura de telemetría en el endpoint | El plano de control de la nube es otra superficie y otro pipeline. Son las dos mitades de la misma pregunta |

El hueco: **nadie mide cobertura y latencia del pipeline de telemetría cloud acción por acción y produce la matriz**. Se audita la configuración y se asume lo demás.

# Lo que la defensa de 2026 te va a romper

Aquí la defensa es el objeto de medida, así que el riesgo es medir mal:

- **La detección por aprendizaje automático introduce su propia latencia.** GuardDuty y equivalentes no evalúan evento a evento: acumulan, comparan contra una línea base y pueden tardar sustancialmente más que la indexación del log. Medir «cuándo es consultable» y «cuándo alerta» como dos cosas distintas es obligatorio, porque la segunda es la que vive el SOC y suele ser mucho peor.
- **Las excepciones raras son el punto, no el ruido.** La medición independiente de CloudTrail encontró casos de horas. Un medidor que los descarta como atípicos borra justo el dato que un atacante explotaría. Se reportan y se cuentan.
- **El coste es la razón real de los huecos.** Los eventos de datos cuestan dinero, y por eso están apagados. El informe que solo dice «falta cobertura» no es accionable; el que dice «falta cobertura en estos N tipos, habilitarlos cuesta aproximadamente esto, y sin ellos la exfiltración desde S3 es invisible» sí lo es. <mark style="background: #8000E1A6;">Poner el coste al lado del hueco es lo que convierte el informe en una decisión</mark>.
- **Los proveedores cambian sin avisar.** AWS actualizó su cifra documentada en 2023 sin que casi nadie lo notara. Cualquier número que la herramienta cite como referencia tiene que llevar fecha y fuente, y el valor del proyecto es precisamente no depender de esos números.

> [!warning]+ Los canarios tocan la cuenta del cliente
> Crear y borrar recursos, aunque sean efímeros y baratos, es actividad real en producción: genera cargos, aparece en los informes de cambios y puede disparar las alertas que se están midiendo —lo cual está bien, es el punto, pero hay que haberlo acordado—. El catálogo de canarios debe ser **lista de permitidos** y cada uno debe declarar su coste y su reversibilidad, igual que en [[32 - Triaje de radio de impacto de credenciales filtradas]]. Y el modo de solo lectura tiene que existir, porque a veces es lo único autorizado.

# Por qué Python

`boto3` ejecuta los canarios y consulta CloudWatch Logs, Athena y CloudTrail Lake con la misma librería; los SDK de Azure y GCP para Python son equivalentes. La parte estadística —percentiles, intervalos sobre las latencias observadas, caracterización de la cola— es `numpy`/`scipy` sin esfuerzo. Y el patrón entero es «lanzar una acción, sondear con reintentos y espera exponencial hasta encontrarla, medir»: concurrencia moderada y mucha orquestación, que es terreno cómodo de `asyncio`.

# Arquitectura

El núcleo es un **experimento controlado**, y la arquitectura tiene que proteger su validez: identificador único por canario, reloj de referencia explícito, reintentos acotados, y la distinción entre «no ha llegado todavía» y «no va a llegar». Lo demás es I/O.

```mermaid
flowchart TB
  CAT["Catálogo de canarios<br/>(lista de permitidos,<br/>coste y reversibilidad)"] --> EXEC["Ejecutor<br/>(marca t0 + id único)"]
  EXEC --> CLOUD["Plano de control<br/>de la nube"]
  CLOUD -.->|pipeline bajo medición| DEST{"Destinos"}
  DEST --> CWL["CloudWatch Logs"]
  DEST --> S3A["Bucket + Athena"]
  DEST --> SIEM["SIEM del cliente"]
  CWL --> SEEK["Buscador por id<br/>(reintentos acotados)"]
  S3A --> SEEK
  SIEM --> SEEK
  SEEK --> T1["t1 = consultable"]
  ALERT["API de alertas<br/>(GuardDuty, Defender)"] --> T2["t2 = alertado"]
  T1 --> STAT["Estadística<br/>(p50 / p95 / máx / no hallados)"]
  T2 --> STAT
  STAT --> MTX["Matriz cobertura × latencia<br/>por acción, región y ruta"]
```

- **Catálogo**: los canarios como datos revisables, no como código. Cada uno declara familia de acción, coste, reversibilidad y si requiere permisos de escritura.
- **Ejecutor**: marca `t0` con el reloj de referencia y siembra el identificador único donde el evento lo conserve (nombre de recurso, etiqueta, `userAgent`).
- **Buscador**: sondea el destino con espera exponencial hasta un plazo máximo configurado; al agotarlo, el resultado es **`no hallado`**, que es un dato, no un fallo.
- **Estadística**: percentiles y conteo de no hallados. Nunca una media sola.

## La medición, instante a instante

Los tres instantes que el proyecto separa son la razón de ser del diseño. Confundirlos es el error que hace que un informe de cobertura cloud no valga nada:

```mermaid
sequenceDiagram
  participant T as telemetrygap
  participant API as API del proveedor
  participant TR as Trail / Activity Log
  participant COL as Ruta de recolección<br/>(sondeo o streaming)
  participant SIEM as SIEM / destino
  participant DET as Motor de detección

  T->>API: canario con id único
  Note over T: t0 — instante de la acción
  API->>TR: el proveedor registra el evento
  Note over API,TR: entrega del proveedor:<br/>media ~5 min, NO garantizada,<br/>cola de horas en casos raros
  TR->>COL: entrega al destino
  Note over COL: aquí vive la diferencia real:<br/>sondeo de S3 → 5-15 min (30+ en incidentes)<br/>EventBridge → menos de 1 min
  COL->>SIEM: ingesta e indexación
  T->>SIEM: sondear por id (espera exponencial)
  SIEM-->>T: encontrado
  Note over T: t1 — CONSULTABLE<br/>(lo que mide un assessment honesto)
  SIEM->>DET: evaluación de reglas y modelos
  DET-->>T: alerta con el id
  Note over T: t2 — ALERTADO<br/>(lo que vive el SOC, y suele ser mucho peor)
  Note over T,DET: si t1 nunca llega → hueco de COBERTURA<br/>si t1 llega y t2 no → hueco de DETECCIÓN
```

<mark style="background: #FF5582A6;">La distinción entre un hueco de cobertura y uno de detección es el resultado más accionable de todo el proyecto</mark>: el primero se arregla con configuración y presupuesto, el segundo con reglas. Un informe que los mezcla manda al cliente a arreglar lo que no estaba roto.

Decisión de ingeniería: el reloj. Comparar el `t0` de la máquina del operador con un `eventTime` generado por el proveedor introduce una deriva que puede ser del mismo orden que lo que se mide. El diseño usa el `eventTime` del propio proveedor como referencia para la latencia de entrega, y el reloj local solo para la latencia de indexación, declarando qué tramo se mide con qué reloj. Es un detalle aburrido y es la diferencia entre un número y una anécdota.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| - | - | - | - |
| AWS | `boto3` | Ejecuta canarios y consulta CloudWatch Logs, Athena y CloudTrail Lake con una sola librería | Llamadas a mano — sin motivo |
| Azure / GCP | `azure-monitor-query` + `google-cloud-logging` | Adaptadores por proveedor: los destinos y los formatos de log no son traducibles | Abstracción común prematura |
| Catálogo de canarios | datos versionados (YAML) | Lista de permitidos con coste y reversibilidad declarados; auditable en PR | Hardcodear acciones — imposible de revisar antes de ejecutarlas en producción |
| Sondeo | `asyncio` + `tenacity` | Muchos canarios en vuelo a la vez, cada uno con su espera exponencial y su plazo máximo | Bucle secuencial — una campaña de 30 canarios tardaría horas |
| Estadística | `numpy` / `scipy.stats` | Percentiles, caracterización de la cola e intervalos sobre las latencias observadas | Reportar la media — oculta justo lo que importa |
| Informe | `jinja2` + `rich` | La matriz es el entregable; plantilla para informe y vista en consola para el operador | Volcado de JSON — nadie lo lee |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Canario de solo lectura + buscador + relojes (semana 1)**: una sola acción inocua en AWS, identificador único, sondeo de CloudWatch Logs con espera exponencial, y la separación de relojes resuelta. El esqueleto que valida que la medición es medición.
2. **Catálogo de canarios + matriz por región**: las familias de acción como datos, ejecución concurrente y desglose por región. Aquí aparecen los primeros huecos.
3. **Rutas de recolección + eventos de datos + cobertura de campos**: comparar sondeo contra streaming sobre el mismo canario, incluir los eventos de datos donde estén autorizados, y verificar que los campos necesarios para una detección están presentes.
4. **Latencia de alerta + multi-nube + informe con coste**: el instante `t2`, los adaptadores de Azure y GCP, y el informe que pone el coste al lado de cada hueco.

# Cosas a tener en cuenta

- **«No hallado» no es «no existe».** Puede ser un plazo de espera demasiado corto, una región sin cubrir o un filtro del destino. Clasificar la causa cuando se pueda y declarar la ambigüedad cuando no.
- **La medición es cara en tiempo, no en cómputo.** Cada canario implica esperar minutos. La concurrencia es lo que hace la campaña viable, y el diseño async no es un lujo.
- **Los eventos de datos cuestan y hay que pedirlos aparte.** Medirlos sin autorización explícita puede generar un cargo inesperado en la factura del cliente, que es una forma rápida y tonta de arruinar un engagement.
- **No es una emulación de adversario.** Los canarios son inocuos a propósito; si se quiere saber si una técnica concreta dispara una regla, eso es Stratus Red Team y es complementario.

# Dónde se tuerce

- **Medir con un solo reloj.** Es el fallo silencioso: produce números plausibles y equivocados, y nadie lo detecta porque no hay con qué contrastarlos. Los relojes van resueltos en la fase 1.
- **Reportar la media.** Mata el valor del proyecto en una línea, porque la media dice que todo va bien precisamente en los entornos cuya cola es el problema.
- **Canarios que crean recursos antes de tener el modo de solo lectura.** El primer cliente que solo autorice lectura deja la herramienta inútil, y encima la restricción se descubre con la campaña ya planificada.
- **Mezclar cobertura y detección.** Ya está dicho arriba y vale la pena repetirlo: son dos problemas con dos dueños distintos y dos presupuestos distintos.

# Fuera de alcance

No emula adversarios ni ejecuta TTP (Stratus Red Team y Atomic Red Team ya existen y hacen eso). No audita la configuración del entorno (Prowler, ScoutSuite). No escribe reglas de detección — mide si la tubería que las alimenta funciona. No cubre la telemetría de endpoint, que es el auditor de EDR del catálogo de Go. No modifica la configuración de logging del cliente.

# El entregable

**Criterio de terminado.** Contra una cuenta de laboratorio con dos rutas de recolección configuradas a propósito (una por sondeo de S3 y otra por EventBridge), `telemetrygap` mide la latencia hasta consultable de al menos ocho familias de acción en dos regiones, reporta p50/p95/máximo y los no hallados, **demuestra la diferencia de latencia entre las dos rutas sobre el mismo canario**, e identifica como hueco de cobertura los eventos de datos de S3 deshabilitados.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La diferencia entre la ventana de detección que el cliente cree tener y la que tiene</mark>, en minutos y por familia de acción. La cifra que se enseña: «vuestro runbook asume 15 minutos; vuestro p95 real es de 21 y vuestro máximo observado de 48; y estas tres familias de acción no aparecen nunca en el SIEM». Es el tipo de dato que un responsable de seguridad no puede obtener de ninguna otra forma y que cambia decisiones de presupuesto. Métrica secundaria, y la que más impresiona en un portfolio: **cuántos minutos de ventana compra el cambio de sondeo a streaming**, medido sobre el mismo canario — porque es una recomendación concreta con su beneficio cuantificado.

**El laboratorio.** Una cuenta de AWS de pruebas con el pipeline montado **dos veces**, por sondeo y por streaming, sobre el mismo trail; eventos de datos deshabilitados en un bucket y habilitados en otro (para que el hueco de cobertura sea demostrable y no teórico); dos regiones, una de ellas deliberadamente fuera de la recolección; y GuardDuty activo para poder medir `t2`. Todo como infraestructura como código, porque el valor de la medición depende de que el escenario sea exactamente reproducible.

**La demo.** La matriz con dos columnas de la misma acción. Treinta segundos: una tabla donde cada fila es una familia de acción y hay dos columnas de latencia, `sondeo S3` y `EventBridge`, con los p95 lado a lado — y tres filas en rojo con la palabra `nunca`. Debajo, una línea: *habilitar los eventos de datos sobre `prod-customer-backups` cuesta aproximadamente X al mes y es la diferencia entre ver y no ver una exfiltración*. El README abre con la pregunta: *sabes que CloudTrail está activo. ¿Sabes cuánto tarda un evento en ser consultable en tu SIEM, y cuáles no llegan nunca?*

# Conexiones en el vault

Es la contraparte cloud de [[22 - Pre-mortem de detección]] —aquel modela la detección antes de operar, este la mide después— y comparte con él la idea de que la telemetría es el objeto de estudio. Conecta con la doctrina defensiva de [[02 - Cómo se construye una detección]], [[01 - Sensores defensivos - tipos y colocación]] y [[01 - Mapa de telemetría de Windows]] (el mismo problema en el endpoint), y con [[01 - Frameworks de threat intelligence y la Pyramid of Pain]] para situar qué telemetría duele de verdad. El contexto de nube viene de [[02 - Recursos cloud]] y [[17 - Pivoting en cloud y entornos gestionados]]; la disciplina de canarios como lista de permitidos y con coste declarado, de [[32 - Triaje de radio de impacto de credenciales filtradas]]; y la de reportar cobertura en vez de fingir exhaustividad, de [[24 - Verificador de rutas de Active Directory]]. El entregable se redacta según [[06 - Cómo redactar un hallazgo]].

> [!info]+ Fuentes
> - AWS, [documentación de CloudTrail sobre entrega de eventos](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/how-cloudtrail-works.html) — la media de ~5 minutos, actualizada en marzo de 2023 desde los 15 que se citaban antes, y explícitamente **no garantizada** (consultado 2026-12-27).
> - Tracebit, [*How fast is CloudTrail today? Investigating CloudTrail delays using Athena*](https://tracebit.com/blog/how-fast-is-cloudtrail-today-investigating-cloudtrail-delays-using-athena) — medición independiente: p99 de poco más de 5 minutos, media cercana a 2,5, y excepciones raras de horas.
> - Microsoft Learn, [Log data ingestion time in Azure Monitor](https://learn.microsoft.com/azure/azure-monitor/logs/data-ingestion-time) — los rangos de Activity Log, inconsistentes entre versiones de la propia página.
> - DataDog, [Stratus Red Team](https://github.com/DataDog/stratus-red-team) — emulación de TTP de nube, complementaria: valida la regla donde este proyecto valida la tubería.
