---
tags:
  - Proyectos
  - Hardware
  - Python
  - IA/Machine-Learning
  - Pentesting/Reporting
  - Tipo/Proyecto
Descripción: "Convierte el tailgating de anécdota a tasa con denominador, infiriendo en el dispositivo y emitiendo solo contadores — ningún fotograma se guarda ni sale"
Fecha de actualización: 2026-12-28
Nota previa: "[[40 - Drop box con plano de control fuera de banda]]"
Nota siguiente: ""
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 5-6 semanas
Lenguaje: Python
Coste: 290 $
---

**Nombre propuesto**: `threshold` — el umbral de una puerta y el umbral de una decisión.

Un informe de evaluación física dice: *«se consiguió acceso al vestíbulo mediante tailgating por la entrada principal»*. Es n=1. Es una anécdota. <mark style="background: #FF5582A6;">Un comité de riesgos no puede actuar sobre una anécdota</mark>, porque no sabe si fue casualidad o si pasa el 40 % de las veces, y esas dos realidades tienen presupuestos distintos.

Nadie lo mide porque medirlo significa estar dos semanas en un vestíbulo con una libreta. Esto es exactamente lo que un sensor hace bien y una persona hace mal.

# El problema que resuelve

Los hallazgos físicos se mueren en el comité de riesgos por una razón estructural: **no tienen denominador**.

| Lo que dice el informe hoy | Lo que podría decir | Diferencia |
| --- | --- | --- |
| «Entramos haciendo tailgating» | «El 37 % de los accesos entre 08:40 y 09:10 fueron sin credencial propia, n=214» | De anécdota a tasa: se puede priorizar, presupuestar y volver a medir tras la corrección |
| «La puerta de carga se queda abierta» | «La puerta permaneció abierta >30 s en 48 ocasiones, mediana 1 min 50 s, concentradas en el turno de reparto» | De queja a patrón con hora y causa |
| «La recepción está desatendida a veces» | «4 h 20 min acumuladas sin personal en horario de apertura, en ventanas de 12-25 min» | De percepción a dato auditable |
| «El torno es franqueable» | «En 9 de 214 accesos pasaron dos personas con una credencial» | De posibilidad teórica a frecuencia observada |

Y hay un efecto de segundo orden que vale más que los cuatro hallazgos: <mark style="background: #8000E1A6;">una tasa medida se puede volver a medir después de la corrección</mark>. Es la diferencia entre un hallazgo y un indicador, y es lo que convierte un pentest físico en un programa.

# La restricción que define el proyecto: esto no es un sistema biométrico

No como consecuencia de la ley, sino como requisito de arquitectura del que todo lo demás cuelga.

> [!danger]+ Qué prohíbe el Reglamento de IA y desde cuándo
> El artículo 5 del Reglamento (UE) 2024/1689 lleva en vigor desde el **2 de febrero de 2025**: queda prohibida la categorización biométrica para inferir características protegidas, el rastreo indiscriminado de imágenes faciales, el reconocimiento de emociones en el trabajo y en la educación, y la identificación biométrica remota en tiempo real en espacios públicos por parte de las fuerzas de seguridad. Las directrices de la Comisión añaden un matiz que importa mucho aquí: **instalar cámaras con capacidad biométrica no está prohibido en sí; lo que está prohibido son determinados usos**, entre ellos la identificación indiscriminada de personas físicas.
>
> El 2 de agosto de 2026 entran obligaciones de transparencia y de alto riesgo; el *Digital Omnibus* movió parte de los deberes de los sistemas autónomos del anexo III a diciembre de 2027, y las fuentes secundarias no coinciden en qué exactamente. <mark style="background: #FFB8EBA6;">Las fechas están en movimiento: lo que vale es el texto del DOUE y la asesoría del cliente, no un resumen</mark>.

La consecuencia de diseño es dura y es lo que hace el proyecto presentable:

- **No se genera ninguna plantilla biométrica.** Nada de detección facial, ni de reidentificación por rostro, ni de *embeddings* de persona. Se detecta **geometría y movimiento**: cuerpos cruzando una línea, una hoja de puerta abierta, dos siluetas en el intervalo de una credencial.
- **No se compara contra ninguna base de datos.** No hay identificación porque no hay nadie a quien identificar: hay eventos.
- **Ningún fotograma se guarda ni sale.** Se infiere y se descarta en el mismo ciclo. Lo que abandona el dispositivo son **contadores con marca de tiempo**, y ni siquiera llegan a existir como vídeo en memoria persistente.
- **No se infieren atributos de las personas.** Ni edad, ni género, ni emoción, ni nada que la norma llame característica protegida. No porque esté prohibido, sino porque **no hace falta para medir una tasa de tailgating** — y cualquier cosa que no haga falta es superficie legal regalada.

Y el límite honesto: <mark style="background: #FF5582A6;">la calificación jurídica la confirma el abogado del cliente, no el ingeniero</mark>. La base legítima del tratamiento, la evaluación de impacto y —en España— la obligación de informar expresamente a la plantilla y a su representación legal antes de instalar videovigilancia en el centro de trabajo son del cliente. El proyecto se diseña para que esa conversación sea fácil; no la sustituye.

# El estado del software del acelerador, que es lo que te va a costar las semanas

Aquí es donde este proyecto se hunde si se planifica mirando la hoja de especificaciones, así que va antes que la arquitectura.

| Hecho verificado | Consecuencia práctica |
| --- | --- |
| El **AI HAT+ 2** lleva un Hailo-10H: 40 TOPS en INT4, 8 GB de RAM propia, 200 $, producción garantizada hasta enero de 2036 | Es la plataforma de IA en el borde más barata con memoria propia suficiente para modelos serios |
| El software va por detrás del hardware; la reseña de Tom's Hardware se topa literalmente con un *«HailoRT not ready!»* | Presupuestar tiempo de integración, no solo de modelo |
| El **Dataflow Compiler falla al convertir modelos de visión basados en transformer** (SwinV2, ViT, ConvNeXt) en DFC 5.2.0 | <mark style="background: #FF5582A6;">Elegir un detector **convolucional** de la familia YOLO. Planificar sobre un ViT es perder semanas antes de descubrirlo</mark> |
| La versión del `.hef` compilado debe cuadrar con la de `hailort` (DFC 5.2.0 ↔ hailort 5.2.0) | Fijar el **trío completo** —DFC, HailoRT y model zoo— en el repositorio. Un desajuste da errores crípticos que parecen del modelo |
| Se reporta `hailo-gen-ai-model-zoo` 5.3.0 como no instalable en Pi con Hailo-10H | No dar por hecho que la última versión instala |
| Raspberry Pi afirma rendimiento de visión «comparable» al AI HAT+ de 26 TOPS; Elektor señala que es difícil de verificar, porque el Hailo-8 está optimizado para visión y el 10H cede especialización a cambio de versatilidad generativa | **Para visión pura, el AI HAT+ con Hailo-8 (desde 70 $) puede ser mejor compra que el 10H de 200 $.** Ver materiales |

> [!warning]+ La recomendación de compra se invierte respecto a lo que parece
> Este proyecto hace **visión**, no IA generativa. El acelerador caro existe para ejecutar modelos de lenguaje y visión-lenguaje de hasta ~6.000 millones de parámetros, y eso aquí no aporta nada. El Hailo-8 de 26 TOPS está optimizado para visión, cuesta una fracción y tiene producción asegurada hasta enero de 2030. <mark style="background: #ADCCFFA6;">Comprar el 10H para contar personas es pagar 130 $ por una capacidad que el proyecto no usa</mark>.

# Por qué la inferencia va en el borde, y no es solo por la ley

Tres razones independientes, y cualquiera de ellas bastaría:

- **Minimización.** Lo que no existe no se filtra, no se requisa y no hay que custodiarlo. Un contador es defendible; dos semanas de grabación de un vestíbulo es un problema nuevo que te has creado tú.
- **Ancho de banda y energía.** Sacar vídeo de un vestíbulo durante catorce días por LTE no es caro: es imposible. La inferencia en el borde reduce el canal de salida a unos kilobytes por hora, que es lo que el [[40 - Drop box con plano de control fuera de banda]] puede transportar.
- **Valor probatorio.** La alternativa obvia —pedirle al cliente las grabaciones de su CCTV— tiene dos problemas: normalmente no te las van a dar, y si te las dan, pasas a estar en posesión de las imágenes de su plantilla. El sensor propio con salida agregada evita las dos cosas.

# Alcance del proyecto

Un instrumento de medición para evaluaciones físicas autorizadas:

- **Detección de eventos** de acceso: cruce de umbral, apertura y cierre de hoja, agrupación de cuerpos en la ventana de una credencial, presencia o ausencia de personal en un puesto.
- **Inferencia exclusivamente en el dispositivo**, con descarte del fotograma en el mismo ciclo.
- **Calibración y verdad-terreno**: una sesión etiquetada a mano al principio y al final del despliegue, que fija la precisión **de esa colocación concreta**.
- **Serie temporal de tasas** con intervalos de confianza, no cifras sueltas.
- **Expediente de cumplimiento**: qué se mide, qué no se mide, qué sale del dispositivo y qué se destruye, en un formato que el cliente pueda enseñar a su asesoría.
- **Informe de evaluación física** con la tasa, su denominador, su error y su ventana horaria.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Detección de eventos sin biometría | La restricción que hace el proyecto desplegable. Es ingeniería, no una política de uso |
| Descarte del fotograma en el ciclo | «No guardamos imágenes» verificable en el código, no prometido en el README |
| Calibración por colocación | <mark style="background: #FFB8EBA6;">El ángulo de la cámara determina la precisión más que el modelo</mark>. Una tasa sin calibración de esa colocación es un número inventado |
| Tasas con denominador e intervalo | Es toda la tesis: «37 % de 214» es accionable, «entramos» no |
| Series por franja horaria | El hallazgo casi nunca es el total: es la media hora de entrada al turno |
| Expediente de cumplimiento | Sin esto, el sensor no entra en el edificio por mucho que funcione |
| Canal de salida mínimo | Kilobytes por hora: compatible con el plano de control fuera de banda del proyecto 40 |

# Funcionalidades secundarias

- **Remedición post-corrección**: volver a desplegar tres meses después y comparar tasas con el mismo protocolo. Es lo que convierte el entregable en un indicador y es la venta recurrente evidente.
- **Correlación con el registro de control de acceso del cliente**, cuando lo cede: eventos observados frente a fichajes registrados. La diferencia **es** la tasa de accesos no registrados, y se obtiene por resta.
- **Detección de puerta forzada o calzada** por duración de apertura anómala, que es un hallazgo de mantenimiento más que de seguridad y por eso suele encontrar cosas.
- **Modo auditoría del propio sensor**: cuántos fotogramas procesó, cuántos descartó y cuánta memoria persistente tocó, reportado en cada informe. Es la honestidad instrumentada del catálogo, aquí aplicada a la privacidad.

# Casos de uso y actores

**Actores:**

- **Equipo de evaluación física y de ingeniería social**, que necesita hallazgos con denominador.
- **Responsable de seguridad física del cliente**, que lleva años pidiendo un torno y necesita una cifra para justificarlo.
- **Comité de riesgos**, que es quien decide y hoy recibe anécdotas.
- **Delegado de protección de datos del cliente**, que es quien puede vetar el despliegue y a quien el expediente de cumplimiento va dirigido.

**Casos de uso:**

- Cuantificar la tasa de tailgating de la entrada principal por franja horaria durante dos semanas.
- Demostrar que la puerta de carga queda calzada durante el turno de reparto, con duraciones.
- Medir la ventana real en la que la recepción está desatendida, para planificar una intrusión autorizada o para corregir el turno.
- Volver tres meses después de instalar el torno y medir la reducción.

# Qué existe ya y dónde se queda corto

La **analítica de aforo de retail** cuenta entradas y salidas, y ahí se acaba: no clasifica un acceso como tailgating porque no le interesa, y buena parte del sector tira de nube y de identificación de visitantes recurrentes, que es justo lo que aquí hay que evitar. El **anti-passback** de los sistemas de control de acceso detecta reutilización de credencial, requiere integrarse con el sistema del cliente y **no ve** a quien pasa detrás sin pasar ninguna credencial, que es el caso mayoritario. El **CCTV con analítica de VMS** lo tiene el cliente, no el evaluador, y pedirle las grabaciones mueve el problema en vez de resolverlo.

Del lado académico hay detección de tailgating publicada, en condiciones de laboratorio y sin nada parecido a un expediente de cumplimiento ni a una calibración por colocación.

<mark style="background: #8000E1A6;">El hueco es que nadie ha construido esto **para el evaluador**: un instrumento portátil, con privacidad por construcción, que produce una tasa defendible y un expediente que el DPO del cliente pueda firmar</mark>. Y es el tipo de proyecto que un reclutador abre porque no ha visto otro igual.

# Lo que el entorno te va a romper

Aquí el adversario no es una defensa: es la física del sitio, y es implacable.

- **La colocación de la cámara decide la precisión, no el modelo.** Un ángulo cenital cuenta cuerpos de maravilla y no distingue quién pasó la credencial; uno frontal ve la credencial y sufre oclusión en cuanto hay cola. La calibración por colocación existe porque este factor domina a todos los demás.
- **Puertas de cristal, reflejos y contraluces.** Un vestíbulo acristalado a mediodía es el peor caso de visión por computador que existe, y es el vestíbulo típico de una sede corporativa.
- **Oclusión en hora punta**, que es exactamente la franja donde está el hallazgo. El modelo rinde peor justo donde más falta hace, y eso tiene que salir en el intervalo de confianza en lugar de esconderse en la media.
- **Tornos frente a puertas batientes**: son dos problemas de detección distintos y conviene no prometer los dos con el mismo modelo.
- **El comité de empresa y el DPO.** No es una defensa técnica y es el bloqueo más frecuente. Un sensor en un espacio de trabajo exige informar a la plantilla y a su representación legal; saltárselo no es un riesgo de proyecto, es un problema laboral del cliente.
- **Lo encuentra el de mantenimiento.** Como toda caja en un edificio ajeno: etiqueta visible, teléfono de contacto y patrocinador que responda, igual que en el proyecto 40.

# Por qué Python

Porque el problema duro es la decisión y el modelo: la línea divisoria del [[34 - Estándar de ingeniería del catálogo Python]]. El canal de inferencia de Hailo es Python de primera clase (`hailo-platform`, los *pipelines* de GStreamer y los ejemplos de Raspberry Pi), el seguimiento y la lógica de eventos son `numpy` y `scipy`, y la estadística de tasas con intervalos es `statsmodels`. En Go no existiría ni el enlace al acelerador.

El contraargumento —el rendimiento en vivo— está resuelto por donde corre el trabajo: <mark style="background: #ADCCFFA6;">la inferencia la hace el acelerador y Python solo orquesta</mark>. Lo que tiene que ser rápido no está en Python, y lo que está en Python no tiene que ser rápido.

# Arquitectura

```mermaid
flowchart TB
  CAM["Cámara CSI"] --> PIPE
  subgraph PIPE["Canal de visión · en el dispositivo"]
    INF["Detección de personas<br/>CNN tipo YOLO en el acelerador"]
    TRK["Seguimiento y cruce de línea"]
    DOOR["Estado de la hoja de puerta<br/>abierta · cerrada · duración"]
    INF --> TRK --> DOOR
  end
  PIPE --> DROP["DESCARTE DEL FOTOGRAMA<br/>en el mismo ciclo"]
  PIPE --> EV["Eventos sin identidad<br/>cruce · agrupación · apertura"]
  EV --> NUC
  subgraph NUC["Núcleo puro · sin cámara"]
    CLS["Clasificación del acceso<br/>con credencial · agrupado · sin registrar"]
    RATE["Tasas por franja<br/>con intervalo de confianza"]
    CLS --> RATE
  end
  CAL["Sesión de calibración<br/>etiquetada a mano · inicio y fin"] --> PREC["Precisión DE ESTA colocación"]
  NUC --> PREC
  PREC --> INF2["Informe de evaluación física<br/>tasa · denominador · error · franja"]
  RATE --> INF2
  AUD["Auditoría del sensor<br/>fotogramas procesados · descartados<br/>memoria persistente tocada: 0"] --> INF2
  NUC -->|kB/hora| OOB["Salida fuera de banda<br/>proyecto 40"]
  NADA["NO hay: detección facial ·<br/>plantillas · base de datos ·<br/>atributos de persona · vídeo"]:::no
  classDef no fill:#ffe5ea,stroke:#d33,stroke-dasharray:4 3
```

La decisión estructural es el nodo `DESCARTE`: **no hay un buffer de vídeo del que se pueda tirar**, ni un modo depuración que lo guarde. Si el fotograma puede sobrevivir al ciclo, la promesa de minimización deja de ser verificable y el expediente de cumplimiento se cae.

# Stack de implementación (Python)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Acelerador | **Hailo-8 (AI HAT+ 26 TOPS)** | Optimizado para visión, un tercio del precio del 10H y la capacidad generativa de este no aporta nada aquí | Hailo-10H — 130 $ más por funciones que el proyecto no usa |
| Modelo | **Detector convolucional de la familia YOLO** del Hailo Model Zoo | <mark style="background: #FF5582A6;">El compilador falla con modelos de visión basados en transformer</mark>: no es una preferencia, es lo que compila | ViT / SwinV2 / ConvNeXt — conversión rota en DFC 5.2.0 |
| Cadena de herramientas | **DFC, HailoRT y model zoo fijados al mismo trío de versiones** en el repositorio | El desajuste de versiones produce fallos crípticos que parecen del modelo y queman días | «La última de cada uno» — con casos reportados de 5.3.0 no instalable |
| Captura | `picamera2` + GStreamer | Es el camino soportado en Raspberry Pi OS y el que los ejemplos de Hailo asumen | OpenCV `VideoCapture` — funciona y pelea con el canal del acelerador |
| Seguimiento | ByteTrack o similar **sin reidentificación por apariencia** | El seguimiento por apariencia es, a efectos prácticos, una huella de persona. Solo movimiento y caja | Seguimiento con *embeddings* — cruza la línea del diseño |
| Eventos y tasas | `numpy` + `statsmodels` | Intervalos de confianza de proporciones (Wilson, no la normal: con n pequeña la normal da intervalos absurdos) | Porcentaje pelado — es la cifra que el comité va a cuestionar primero |
| Persistencia | SQLite **solo de eventos**, sin blobs, con esquema que no admite imágenes | La minimización en el esquema: lo que no tiene columna no se guarda por descuido | Base con campo binario «por si acaso» — el «por si acaso» acaba lleno |
| Informe | `jinja2` + `matplotlib` | La serie por franja horaria hay que verla; la tabla no la lee el comité | — |
| Pruebas | Vídeo etiquetado propio + eventos sintéticos | La lógica de clasificación y de tasas se prueba en CI sin cámara | Solo pruebas de campo — sin regresión y sin reproducibilidad |

# Plan de implementación por fases

1. **Núcleo, eventos y estadística (días 1-7).** Clasificación de accesos, tasas por franja e intervalos de Wilson, contra eventos sintéticos. Sin cámara ni acelerador.
2. **Canal de visión (días 8-18).** Cámara, detector en el acelerador, seguimiento y cruce de línea, **con el trío de versiones fijado el primer día**. Criterio: sobre un vídeo propio etiquetado a mano, el conteo de cruces cuadra al 95 %.
3. **Calibración y privacidad por construcción (días 19-28).** Protocolo de colocación, sesión de verdad-terreno, descarte verificado del fotograma y auditoría del sensor. Criterio: una inspección del proceso no encuentra ningún fotograma en memoria persistente en ningún momento.
4. **Despliegue y expediente (días 29+).** Carcasa, alimentación, salida fuera de banda, expediente de cumplimiento y el informe. Validación en un entorno real con permiso y con la plantilla informada.

# Lista de materiales

> [!danger]+ El AI HAT y un SSD NVMe **no caben a la vez**: la Pi 5 tiene un solo carril PCIe
> El AI HAT+ y el M.2 HAT+ compiten por el mismo PCIe 2.0 x1. O acelerador, o almacenamiento NVMe, salvo que se meta un divisor PCIe con los problemas de alimentación y estabilidad que eso trae. Para este proyecto la decisión es fácil —no hay vídeo que almacenar, así que gana el acelerador y la microSD basta—, pero conviene saberlo antes de pedir las dos piezas.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Placa | **Raspberry Pi 5, 4 GB** | ~110-130 $ | El canal de visión sí necesita memoria, y 2 GB se queda justo con GStreamer y el *runtime* del acelerador. Es el único proyecto del tramo donde subir de RAM se justifica |
| Acelerador | **AI HAT+ 26 TOPS (Hailo-8)** | desde 70 $ | Optimizado para visión y producción asegurada hasta enero de 2030. Ver el aviso de arriba sobre por qué **no** el 10H |
| Acelerador (si además se quiere VLM) | AI HAT+ 2 (Hailo-10H) | 200 $ | 40 TOPS INT4 y 8 GB propios, modelos de hasta ~6B parámetros, producción hasta enero de 2036. Solo si el proyecto crece hacia descripción de escena, que **no** está en el alcance |
| Cámara | **Camera Module 3** (gran angular si el vestíbulo es estrecho) | desde 15 $ el conjunto de sensor | Enfoque automático y buen rango dinámico, que es lo que salva un vestíbulo acristalado a contraluz |
| Alimentación | Fuente oficial 27 W (5 V/5 A) | ~14 $ | El acelerador suma consumo y la Pi 5 limita los periféricos USB a 600 mA con fuente de 3 A |
| Refrigeración | Cooler activo oficial | ~5 $ | Inferencia continua durante dos semanas en una carcasa cerrada: sin disipación activa, estrangula y las tasas se degradan sin aviso |
| Almacenamiento | microSD A2 32 GB | ~10 $ | Solo eventos, que son kilobytes. Raíz de solo lectura, como en el proyecto 40 |
| Carcasa | Caja con ventana óptica, soporte orientable, **etiqueta visible** | ~30 $ | El soporte orientable no es comodidad: el ángulo es el factor que más pesa en la precisión |
| Opcional | HAT LTE para la salida fuera de banda | ~25 £ | Solo si el sensor no puede ir a la red del cliente, que suele ser el caso |
| Opcional | Contacto magnético de puerta | ~5 $ | <mark style="background: #ADCCFFA6;">Un sensor de 5 $ da el estado de la hoja con certeza absoluta y descarga al modelo de la mitad del trabajo</mark>. Es la mejor relación coste-precisión de toda la lista |

**Total de referencia: ~290 $** con el Hailo-8; **~420 $** con el 10H, que este proyecto no necesita.

> [!important]+ La variante sin cámara existe y es defendible
> Si el cliente veta la cámara —pasa, y es razonable— el proyecto se reduce a contacto magnético de puerta más conteo de presencia por RF reutilizando el [[38 - Reidentificador de dispositivos bajo MAC aleatorizada]]. Pierde la clasificación del acceso (no distingue quién pasó credencial) y conserva la duración de apertura y las ventanas de desatención. Es un entregable más flojo y sin fricción legal, y conviene tenerlo preparado como plan B en lugar de perder el engagement.

# Cosas a tener en cuenta

- **El expediente de cumplimiento se escribe antes que el código.** Si no se puede explicar en una página qué se mide, qué no y qué sale del dispositivo, el sensor no va a entrar en el edificio por bueno que sea.
- **La calibración caduca con la colocación.** Mover el soporte diez centímetros invalida la precisión medida. Si se mueve, se recalibra o la tasa deja de ser defendible.
- **La tasa sin su error es una mentira cómoda.** «37 %» con n=214 tiene un intervalo de varios puntos, y el comité preguntará. Intervalo de Wilson, y en el informe.
- **No se infiere nada sobre personas, ni «solo para depurar».** El modo depuración que guarda fotogramas es la grieta por la que se cae el proyecto entero, y es la primera que un DPO va a buscar.
- **Esto mide exposición, no culpa.** Una tasa alta de tailgating es un fallo de diseño del control de acceso, no de los empleados, y el informe tiene que decirlo así o el hallazgo se usará mal.

# Dónde se tuerce

- **Se mete reconocimiento facial.** El modo de fallo definitivo: multiplica la precisión aparente, destruye la autorización, el expediente y el proyecto.
- **Se guarda vídeo «para revisar los casos dudosos».** Es razonable, es tentador y es exactamente la grieta.
- **Se planifica sobre un modelo de visión basado en transformer.** Y se descubre en la semana tres que el compilador no lo convierte.
- **No se fijan las versiones de la cadena de Hailo.** Y una actualización de rutina deja el `.hef` incompatible a mitad del despliegue.
- **Se publica la tasa sin calibrar esa colocación.** Y el primer número del informe es indefendible.
- **Se queda en «contador de personas».** La analítica de aforo ya existe; el valor está en **clasificar el acceso**, que es la parte difícil.

# Fuera de alcance

No identifica personas, no detecta rostros, no genera plantillas biométricas, no infiere atributos, no reconoce emociones y no compara contra ninguna base de datos. No guarda ni transmite imágenes. No es un sistema de control de acceso ni de videovigilancia, y no sustituye al CCTV del cliente. No evalúa a empleados individuales. Mide tasas de exposición física en un punto concreto durante una ventana acordada, y se detiene ahí.

# El entregable

**Criterio de terminado.** Tras catorce días en un acceso real con permiso y con la plantilla informada, produce la tasa de accesos sin credencial propia por franja horaria con su denominador y su intervalo de confianza; esa tasa cuadra, dentro del intervalo, con una sesión de verdad-terreno etiquetada a mano al final del despliegue y distinta de la de calibración; la auditoría del sensor reporta **cero** fotogramas en memoria persistente durante toda la ejecución; y el expediente de cumplimiento cabe en una página que el DPO del cliente puede firmar.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El denominador</mark>, literalmente. La forma de la cifra es «el informe del año pasado decía *entramos haciendo tailgating*; este dice *el 37 % de 214 accesos entre 08:40 y 09:10*», y es la diferencia entre un hallazgo que se archiva y uno que se presupuesta. La métrica de apoyo, la de honestidad: **fotogramas procesados frente a fotogramas retenidos**, reportado siempre, siendo el segundo cero.

**El laboratorio.** Un acceso controlado propio —una oficina pequeña, un espacio de *coworking* con permiso— con las cuatro configuraciones: puerta batiente con lector, torno, puerta de carga y un puesto de recepción. Casos difíciles plantados: hora punta con cola y oclusión, contraluz de mediodía sobre cristal, una persona empujando un carro (que es un cuerpo raro para un detector), dos personas pasando muy pegadas, y alguien que mantiene la puerta abierta por cortesía durante veinte segundos — que es tailgating de manual y nadie lo vive como tal.

**La demo.** Dos pantallas, cuarenta segundos. A la izquierda, la frase del informe del año pasado. A la derecha, la gráfica de dos semanas con el pico de las 08:40 dibujado, el intervalo de confianza sombreado y el contador de fotogramas retenidos en cero. El README abre con la frase: *tu hallazgo de tailgating no tiene denominador, y por eso tu cliente no ha hecho nada con él*.

# Conexiones en el vault

El encaje metodológico es [[01 - Escenario, alcance y arranque del engagement]] y [[00 - Anatomía de un engagement completo]]; la traducción a hallazgo, [[06 - Cómo redactar un hallazgo]] y [[04 - Componentes de un informe I (cadena de ataque y resumen ejecutivo)]], que es donde una tasa con denominador se gana su sitio en el resumen ejecutivo. La disciplina de evidencia y custodia es la de [[02 - Evidencias, capturas y redacción]]. El marco de IA aplicada y sus límites está en el área de AI Hacking, y la ética de la medición conecta con [[00 - GEOINT e IMINT - qué dice una imagen]] y [[01 - Reducción de huella personal y corporativa]]. Comparte presupuesto de privacidad y filosofía de diseño con el [[38 - Reidentificador de dispositivos bajo MAC aleatorizada]] —del que además es el plan B sin cámara—, se transporta por el [[40 - Drop box con plano de control fuera de banda]], firma su evidencia con el [[37 - Notario de evidencia con raíz de confianza en hardware]], y comparte con el [[27 - Auditor de inferencia de pertenencia]] la tesis de publicar la métrica honesta en lugar de la ventaja inflada. El contrato de ingeniería del tramo está en el [[34 - Estándar de ingeniería del catálogo Python]].

> [!info]+ Fuentes
> - Comisión Europea, [*Guidelines on prohibited artificial intelligence practices (Reg. UE 2024/1689)*](https://ai-act-service-desk.ec.europa.eu/sites/default/files/2025-08/guidelines_on_prohibited_artificial_intelligence_practices_established_by_regulation_eu_20241689_ai_act_english_ied3r5nwo50xggpcfmwckm3nuc_112367-1.PDF) — las prohibiciones del artículo 5 en vigor desde el 2 de febrero de 2025 y el matiz de que instalar cámaras con capacidad biométrica no está prohibido en sí, sino determinados usos (consultado 2026-12-28).
> - [*Article 5 EU AI Act — Prohibited AI practices (texto consolidado)*](https://www.regulation-ai.eu/en/articles/article-5/) — categorización biométrica e identificación remota en tiempo real. Las fechas posteriores al *Digital Omnibus* las dan fuentes secundarias que **no coinciden entre sí**: verificar contra el DOUE antes de citarlas en un entregable.
> - Raspberry Pi, [*AI HAT+*](https://www.raspberrypi.com/products/ai-hat/) y [*AI HAT+ 2*](https://www.raspberrypi.com/products/ai-hat-plus-2/) — Hailo-8L/Hailo-8 a 13/26 TOPS desde 70 $ y producción hasta enero de 2030; Hailo-10H a 40 TOPS INT4 con 8 GB propios por 200 $ y producción hasta enero de 2036 (consultado 2026-12-28).
> - Tom's Hardware, [*Raspberry Pi AI HAT+ 2 review*](https://www.tomshardware.com/uk/raspberry-pi/raspberry-pi-ai-hat-plus-2-review) y Elektor, [*Raspberry Pi AI HAT+ 2*](https://www.elektormagazine.com/news/raspberry-pi-ai-hat-2) — el software por detrás del hardware (*«HailoRT not ready!»*) y por qué la equivalencia de rendimiento en visión frente al Hailo-8 es difícil de verificar.
> - Comunidad de Hailo, [*Hailo-10H on RPi5 — undocumented API findings, DFC conversion failures with transformer-based models (SwinV2, ViT, ConvNeXt)*](https://community.hailo.ai/t/hailo-10h-on-rpi5-undocumented-api-findings-dfc-conversion-failures-with-transformer-based-models-swinv2-vit-convnext/18979) — el fallo de conversión que obliga a elegir un detector convolucional, y el acoplamiento de versiones entre `.hef`, DFC y HailoRT. Fuente comunitaria: contrastar con la matriz de soporte del Model Zoo en el momento de empezar.
