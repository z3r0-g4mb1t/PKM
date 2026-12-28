---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - SQLi
  - Tipo/Proyecto
Descripción: "Convierte un oráculo booleano ciego y ruidoso en una decisión estadística fiable: mide con tests de hipótesis y usa single-packet attack y TCP timestamps para anular el jitter de red"
Fecha de actualización: 2026-12-27
Nota previa: "[[16 - Planificador de presupuesto de cracking]]"
Nota siguiente: "[[18 - Constructor de escapes de plantillas]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 2-3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `oráculo` (`timing-oracle`)

Toda extracción a ciegas —blind SQLi basada en tiempo, RCE ciega con `sleep`, timing side-channels de comparación de credenciales— se reduce a leer un bit por respuesta: verdadero o falso. El método estándar, y el de HTB, es <mark style="background: #FFB8EBA6;">un `SLEEP(5)` y un `if response_time > 2.5`</mark>. Ese umbral fijo es frágil: sobre una red con jitter, un pico de latencia da un falso positivo, un servidor cargado da un falso negativo, y la extracción de 200 caracteres acumula errores hasta corromper el resultado sin avisar.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

El oráculo temporal ingenuo trata una medida ruidosa como si fuera limpia. `oráculo` lo trata como lo que es: <mark style="background: #ADCCFFA6;">un problema de decisión estadística</mark>. En vez de un umbral, calibra la distribución de latencia de la línea base y decide cada bit con un test de hipótesis, reportando su **confianza** en vez de un sí/no ciego.

La formulación que ordena todo el proyecto es la de James Kettle: el éxito de cualquier ataque de temporización se reduce a **dos variables que compiten, señal y ruido**. Un umbral fijo no gestiona ninguna de las dos: ni mide el ruido ni amplifica la señal. `oráculo` ataca las dos por separado — la estadística gestiona el ruido, y el transporte amplifica la señal eliminando el camino de red.

# Alcance del proyecto

Una librería de oráculo pluggable y un CLI de extracción:

1. **Motor de decisión estadística.** Calibra la línea base (histograma de latencia de peticiones de control), y para cada bit ejecuta la prueba y aplica un test —Mann-Whitney U para comparar dos muestras sin asumir normalidad, o un *sequential probability ratio test* (SPRT) que sigue muestreando solo hasta alcanzar la confianza deseada—. Devuelve `(bit, confianza)`.
2. **Familia de transportes.** Varios backends que miden la misma cosa con distinta inmunidad al ruido: latencia de pared, **single-packet attack**, *timeless* clásico y **TCP timestamps**. Negociados por capacidad, con degradación explícita.
3. **Capa de extracción.** Búsqueda binaria sobre el charset, reintento adaptativo cuando la confianza no alcanza el umbral, y presupuesto de peticiones (avisar cuándo la extracción es demasiado cara).

# La corrección importante: el single-packet attack sustituye al timeless

Esta nota se escribió apuntando el hito técnico al *timeless timing attack* de 2020. La investigación posterior lo ha dejado en segundo plano, y el diseño tiene que reflejarlo.

| Técnica | Estado en 2026 |
| - | - |
| Umbral fijo sobre latencia de pared | Línea base. Funciona solo con diferencias enormes y red estable |
| **Timeless timing** (USENIX 2020) | Elimina el jitter multiplexando dos peticiones en un frame HTTP/2. Pero su resincronización por **parámetro dummy** exige configuración por objetivo y <mark style="background: #FF5582A6;">falla del todo contra algunos objetivos</mark> |
| **Single-packet attack** (Kettle, Black Hat USA / DEF CON 32, 2024) | La respuesta al problema anterior: **universal**, sin configuración por objetivo. Es la técnica por defecto hoy |
| **TCP timestamps** (NDSS 2026) | Vía complementaria que no depende de multiplexado HTTP/2 — abre objetivos donde el resto no llega |

La cifra que mide el salto: Kettle llevó la menor diferencia de tiempo que había explotado personalmente **de 30.000 µs a 200 µs**. Y un refinamiento concreto sobre nginx —desactivar `TCP_NODELAY`, esperar 100 ms y enviar un frame `ping` antes de los frames finales— mejora la precisión **más de un 200 %**. Son exactamente el tipo de detalles de implementación que separan un PoC de una herramienta que funciona.

> [!important]+ El orden de fases cambia por esto
> En la versión anterior de esta nota la fase 3 era «portar `h2time.py`». Eso es construir primero la técnica frágil. El orden correcto es **SPA primero** (universal, es el que de verdad vas a usar) y timeless después, como backend especializado para los casos donde la resincronización por parámetro dummy sí funciona y aporta.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Decisión por test de hipótesis | Sustituye el umbral fijo por Mann-Whitney/SPRT: cada bit lleva su confianza, y los ambiguos se remuestrean en vez de adivinarse |
| Calibración de línea base continua | Mide el jitter real del objetivo y lo reestima durante la extracción; una red lenta no rompe la extracción, solo la encarece |
| Single-packet attack como transporte por defecto | Anula el camino de red sin configuración por objetivo — es lo que convierte el side-channel de microsegundos en remotamente explotable |
| Presupuesto de peticiones adaptativo | Remuestrea solo lo necesario (SPRT): los bits fáciles cuestan pocas peticiones, los difíciles más, en vez de un número fijo derrochador |
| Oráculo agnóstico al vector | La misma capa sirve para blind SQLi, RCE con `sleep` y timing de comparación de secretos: el vector es un plugin |
| Verificación de capacidad del canal | Antes de confiar en un backend, comprueba que la condición que necesita se cumple de verdad — y lo reporta |

# Funcionalidades secundarias

- **Amplificación de señal**: inflar el trabajo del servidor (muchas cabeceras, payloads que multiplican el coste del lado vulnerable) para separar las dos poblaciones antes de recurrir a más muestras. Atacar la señal sale más barato que atacar el ruido.
- **Detección de contramedidas**: si la latencia deja de correlacionar con la sonda (respuestas constantes, rate-limiting, jitter inyectado a propósito), avisar de que hay una defensa activa en vez de seguir sacando basura.
- **Modo "confirmar, no extraer"**: para triage rápido, decidir con alta confianza si el punto es inyectable antes de comprometerse a una extracción completa.
- **Reproducibilidad**: registrar semilla, muestras y decisiones para poder rehacer y auditar cada bit — clave si el hallazgo va a un informe.
- **Curvas diagnósticas**: histogramas de las dos poblaciones (verdadero/falso) para el informe, que hacen visible por qué el canal funciona.

# Casos de uso y actores

- **Pentester web / bug hunter** frente a un blind SQLi o RCE ciega sobre una red con latencia real (no el lab local donde todo va a 1 ms).
- **Investigador** midiendo un side-channel de timing en comparación de contraseñas/tokens, donde la diferencia es de microsegundos.
- **Extracción de gran volumen** donde el coste en peticiones importa y ser ruidoso dispara defensas.

# Qué existe ya y dónde se queda corto

- **Param Miner** (PortSwigger) incorpora hoy las tres técnicas de Kettle, incluido el single-packet attack. Es el competidor serio y hay que decirlo: para *descubrir* una diferencia de temporización, es la referencia. Lo que no hace es exponer un **oráculo reutilizable con confianza por bit** ni una capa de extracción: descubre el canal, no saca la cadena. Y vive dentro de Burp.
- **sqlmap** tiene `--time-sec` (umbral por defecto 5 s) y algo de comparación estadística interna, pero está atado a SQLi, no expone el oráculo, y su modelo de decisión no es configurable ni reporta confianza por bit.
- **h2time.py** (DistriNet) es el PoC del paper de 2020: demuestra la técnica, no es una capa de extracción, y su resincronización por parámetro dummy es justo la parte que Kettle sustituyó.

El hueco, reformulado con honestidad: <mark style="background: #8000E1A6;">no es «hacer timeless timing» —eso ya está hecho y mejor—, es **la capa de decisión y extracción**</mark>: un oráculo estadísticamente sólido, con confianza por bit y presupuesto adaptativo, que se enchufe a cualquier vector ciego y a cualquiera de los cuatro transportes, fuera de Burp y como librería.

# Lo que la defensa de 2026 te va a romper

Un ataque de temporización es, por construcción, **un ataque de volumen**. Y el volumen es lo que mejor detecta la defensa moderna.

- **Terminación en el borde mata la premisa del multiplexado.** La condición del timeless y del SPA es que las dos peticiones lleguen juntas **al servidor que procesa**. Detrás de un CDN o de un balanceador que termina HTTP/2 y reenvía HTTP/1.1 al origen, el multiplexado se acaba en el edge. Las fuentes discrepan sobre cuánto daño hace: el paper de 2020 argumenta que **aun así mejora** al timing clásico, porque cancela el jitter del tramo atacante↔CDN; el trabajo de NDSS 2026 sostiene que contra orígenes tras CDN **generalmente no es usable** y recomienda localizar el origen. La lectura operativa es la misma en los dos casos: <mark style="background: #FF5582A6;">la verificación de capacidad del canal no es opcional</mark>, y localizar el origen ([[28 - Origen real tras WAF, CDN y balanceadores]]) entra en el flujo del proyecto.
- **Rate limiting y bot management.** Miles de peticiones casi idénticas desde un origen son el patrón canónico. El presupuesto adaptativo mitiga el volumen, pero no la huella: la huella TLS del cliente ya te clasifica antes del primer `SLEEP` (ver la sección de huella de cliente en [[34 - Estándar de ingeniería del catálogo Python]]).
- **Jitter inyectado como contramedida.** Algunos despliegues añaden retardo aleatorio a propósito. No elimina el canal —aumenta la varianza, y la varianza se compensa con muestras—, pero multiplica el coste. El proyecto tiene que **detectarlo y decir cuánto va a costar**, en vez de seguir muestreando a ciegas.
- **Comparación en tiempo constante** se ha generalizado en las librerías de autenticación. Contra una comparación bien hecha no hay canal; el valor del proyecto es poder afirmar eso con fundamento, que es un hallazgo negativo de informe perfectamente válido.

La consecuencia de diseño es que **el backend se elige midiendo, no suponiendo**: un `oráculo` que arranca comprobando qué transportes son viables contra este objetivo concreto, y que reporta «aquí solo tienes latencia de pared y va a costarte 40.000 peticiones», vale más que uno que asume HTTP/2 extremo a extremo.

# Por qué Python

Es estadística aplicada más manipulación fina de HTTP/2, y ambas cosas son de Python: `scipy.stats` da Mann-Whitney, bootstrap y los ingredientes del SPRT sin implementar nada a mano, y `h2`/`httpx` dan control de bajo nivel sobre streams multiplexados. El PoC de referencia (`h2time.py`) ya es Python, y los detalles de bajo nivel del SPA (manipular `TCP_NODELAY`, inyectar un frame `ping`) se tocan desde `socket` sin pelearse con nada. Reescribir esto en Go sería reimplementar `scipy.stats` para no ganar nada.

# Arquitectura

Dos abstracciones ortogonales que no deben conocerse: el **oráculo** (decide un bit) y el **transporte** (mide un tiempo u orden). El oráculo estadístico trabaja sobre muestras numéricas; de dónde vienen es un detalle detrás de una interfaz `TimingBackend`. Esa separación es lo que permite añadir un backend nuevo sin tocar la estadística, y testear la estadística con muestras sintéticas sin red.

```mermaid
flowchart TB
  EX["Extractor<br/>(búsqueda binaria + presupuesto)"] --> OR["Oráculo estadístico<br/>Mann-Whitney / SPRT"]
  OR --> CAP["Verificador de capacidad<br/>¿qué transporte es viable?"]
  CAP --> BK{"TimingBackend"}
  BK --> SPA["Single-packet attack<br/>(por defecto)"]
  BK --> TS["TCP timestamps<br/>(sin H2)"]
  BK --> TL["Timeless<br/>(h2, resync por dummy)"]
  BK --> C["Clásico<br/>(latencia de pared)"]
  SPA --> V["Vector (plugin):<br/>SQLi / RCE / secreto"]
  TS --> V
  TL --> V
  C --> V
```

- **Oráculo** (`Oracle`): recibe una función-sonda y un `TimingBackend`, devuelve `(bit, confianza)`. Contiene el SPRT y la calibración; puro y testeable con distribuciones conocidas.
- **`TimingBackend`** (Strategy): cuatro implementaciones, cada una declarando su **precondición** (¿HTTP/2 extremo a extremo? ¿concurrencia real en el servidor? ¿timestamps TCP activos?).
- **Verificador de capacidad**: ejecuta la precondición de cada backend contra el objetivo y ordena los viables. Es una *feature*, no una comprobación interna.
- **Vector** (plugin): la sonda concreta (payload SQLi, `sleep` de RCE, comparación de secreto) es inyectada; el oráculo no la conoce.

## El ciclo de decisión de un bit

Donde vive la diferencia con el umbral fijo es en el bucle, no en la fórmula. El SPRT no decide con un número fijo de muestras: sigue muestreando hasta cruzar un umbral de verosimilitud, y **puede declarar indecisión**, que es lo que el umbral fijo nunca hace.

```mermaid
sequenceDiagram
  participant E as Extractor
  participant O as Oráculo (SPRT)
  participant B as TimingBackend
  participant T as Objetivo

  E->>O: decidir_bit(sonda)
  O->>B: muestra de control (baseline)
  B->>T: petición de referencia
  T-->>B: t_control
  loop hasta cruzar umbral o agotar presupuesto
    O->>B: muestra de prueba
    B->>T: par de peticiones (SPA)
    T-->>B: orden / Δt
    B-->>O: observación
    O->>O: actualiza razón de verosimilitud<br/>y varianza (Welford)
  end
  alt razón cruza H1 o H0
    O-->>E: (bit, confianza)
  else presupuesto agotado
    O-->>E: INDECISO + coste estimado<br/>para resolverlo
  end
```

<mark style="background: #FFB8EBA6;">El estado `INDECISO` es la pieza que hace honesta a la herramienta.</mark> Un umbral siempre devuelve un bit, y por eso corrompe la cadena en silencio; devolver «no lo sé, y resolverlo te costaría 4.000 peticiones más» es información accionable.

Decisión de ingeniería: la calibración se modela como **estado que se actualiza online** (media y varianza incrementales, Welford) en vez de recalibrar de cero, porque la varianza del servidor deriva durante la extracción.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Decisión estadística | `scipy.stats` + `numpy` | Mann-Whitney U, bootstrap y los ingredientes del SPRT ya implementados y validados; reescribirlos es introducir bugs sutiles | Umbral fijo — el problema que el proyecto elimina |
| Transporte HTTP/2 | `httpx` + `h2` (hyper-h2) | Control de bajo nivel sobre streams multiplexados, imprescindible para emparejar peticiones en un frame | `requests` — no habla HTTP/2 ni expone streams |
| Control de socket | `socket` (opciones TCP) | El SPA necesita tocar `TCP_NODELAY` y el orden de frames; los timestamps TCP se leen del propio socket | Solo cliente de alto nivel — no llega a esa capa |
| Concurrencia | `asyncio` / `anyio` | Disparar el par de forma concurrente y controlada; `anyio` da estructura (task groups) sin fugas | Hilos crudos — coordinación frágil |
| Referencia | Param Miner + `h2time.py` | Las implementaciones de referencia de SPA y timeless; se estudian, no se copian | Reimplementar a ciegas el ataque |
| Test | `pytest` + `Hypothesis` + `pytest-httpx` | Property-based sobre el oráculo con jitter sintético inyectado, y mock de HTTP para el extractor | Test contra un servidor real — no reproducible |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Núcleo estadístico aislado (semana 1)**: `Oracle` con Mann-Whitney/SPRT y el estado `INDECISO`, probado contra distribuciones sintéticas con separación y jitter controlados. Sin red aún — se valida que decide bien y reporta confianza. El laboratorio parametrizable se monta aquí.
2. **Backend clásico + extractor**: `ClassicBackend` sobre `httpx` y la búsqueda binaria con presupuesto adaptativo; extracción de una cadena conocida en laboratorio. Primera cifra comparable.
3. **Single-packet attack + verificador de capacidad**: el backend por defecto, con la precondición comprobada y el refinamiento de nginx (`TCP_NODELAY`, espera, frame `ping`). **El hito técnico**, y el que de verdad se usa.
4. **Timeless, TCP timestamps y detección de contramedidas**: los backends especializados, el aviso de rate-limiting/jitter inyectado, histogramas para el informe y la reproducibilidad (semilla + trazas).

# Cosas a tener en cuenta

> [!warning]+ El multiplexado exige concurrencia real en el servidor
> Timeless y SPA dependen de que el servidor procese las dos peticiones del frame en paralelo. Si hay serialización (un lock global, un solo worker), el orden deja de codificar la diferencia. Verificar que el canal existe antes de confiar en él — y ese propio chequeo es una feature.

- **Latencia ≠ jitter.** Una red lenta pero estable es fácil; una rápida pero errática es dura. El parámetro que manda es la varianza, no la media, y por eso el umbral fijo falla: no la mide.
- **El servidor puede ser el ruido.** Bajo carga, la varianza del propio backend domina. La calibración tiene que ser continua, no una sola vez al arrancar.
- **Amplificar la señal antes que acumular muestras.** Duplicar la separación entre las dos poblaciones cuesta una petición mejor construida; reducir el ruido a la mitad cuesta cuadruplicar las muestras. El orden de ataque es señal primero.
- **No inventar cifras.** El «~100 ns con ~40.000 pares de peticiones» es del paper de 2020 y los 200 µs son de Kettle en 2024; son escenarios distintos y no se extrapolan el uno al otro sin medir.

# Dónde se tuerce

- **Construir el backend frágil primero.** Es el error que la versión anterior de esta nota inducía: tres semanas portando `h2time.py` para descubrir que no funciona contra el objetivo. SPA antes que timeless.
- **Competir con Param Miner.** Si el proyecto deriva hacia «encontrar diferencias de temporización», pierde: esa batalla está ganada por otro. El territorio propio es la **extracción con confianza**, y hay que defenderlo en cada decisión de alcance.
- **Validar solo en localhost.** Un oráculo que funciona a 1 ms de latencia no ha demostrado nada; el proyecto *existe* por el jitter. El laboratorio tiene que inyectar retardo y varianza configurables desde la fase 1.

# Fuera de alcance

No detecta el punto de inyección (eso es fuzzing, otro problema) ni construye el payload SQL/OS — recibe una función-sonda y devuelve bits. No es un reemplazo de sqlmap ni de Param Miner: es el motor de decisión que ninguno de los dos expone.

# El entregable

**Criterio de terminado.** Extrae una cadena conocida por blind SQLi sobre una red con jitter inyectado a propósito, sin errores, reportando confianza por bit; el backend SPA resuelve un side-channel que el timing de pared no distingue; y el presupuesto adaptativo gasta menos peticiones que el muestreo fijo para la misma fiabilidad.

**La métrica de impacto.** Dos cifras, y las dos son comparativas:

1. **Peticiones por bit a fiabilidad fija.** Con el mismo objetivo y una tasa de error objetivo del 0,1 %, cuántas peticiones gasta el SPRT frente al muestreo fijo. <mark style="background: #FF5582A6;">Es la cifra que se enseña: «extrae la misma cadena con un N % menos de peticiones y sin errores»</mark>.
2. **Diferencia mínima resuelta.** La menor separación temporal (en µs) que el oráculo distingue con confianza del 99 %, por backend, sobre el laboratorio parametrizable. Es la que demuestra que la arquitectura de transportes no es decorativa.

Métrica de honestidad, y conviene publicarla: **tasa de bits corruptos** del umbral fijo frente a la del oráculo sobre la misma extracción. Es el argumento entero del proyecto en una tabla.

**El laboratorio.** Una app detrás de nginx con **tres parámetros configurables**: la separación temporal real que introduce el "secreto", la varianza del jitter inyectado, y si hay o no terminación HTTP/2 en el borde. Eso convierte el lab en un banco de pruebas y no en una demo: se puede barrer el espacio y dibujar la curva de dónde cada backend deja de funcionar. Ese barrido **es** el resultado publicable.

**La demo.** La curva, no la extracción. Un gráfico con el eje X en microsegundos de separación y una línea por backend, marcando dónde cada uno cruza el 99 % de confianza — con el umbral fijo plano y fallando desde el principio. El README abre con la frase que lo resume: *un `if response_time > 2.5` corrompe la cadena y no te avisa*.

# Conexiones en el vault

El diseño del oráculo booleano y temporal viene directo de [[03 - Diseño del oráculo booleano]], [[07 - Diseño del oráculo temporal]] y [[05 - Optimización de la extracción]]; la exfiltración alternativa cuando el timing no basta, de [[09 - Exfiltración Out-of-Band por DNS]]. El single-packet attack es el mismo de [[02 - El single-packet attack (modernización 2023)]] aplicado a temporización en vez de a condiciones de carrera, y se apoya en [[13 - Introducción a HTTP2]]. La automatización de blind SQLi, en [[13 - Herramientas para Blind SQLi]]; la localización del origen tras CDN, en [[28 - Origen real tras WAF, CDN y balanceadores]].

> [!info]+ Fuentes
> - James Kettle / PortSwigger, [*Listen to the whispers: web timing attacks that actually work*](https://portswigger.net/research/listen-to-the-whispers) (Black Hat USA 2024 / DEF CON 32) — señal vs ruido, el single-packet attack como técnica universal, los 30.000 µs → 200 µs y el refinamiento de nginx (consultado 2026-12-27).
> - Van Goethem, Pöpper, Joosen, Vanhoef, [*Timeless Timing Attacks*](https://www.usenix.org/system/files/sec20-van_goethem.pdf) (USENIX Security 2020) — el ataque original, sus condiciones y su lectura del caso CDN.
> - Vanhoef et al., [*Time and Time Again: Leveraging TCP Timestamps to Improve Remote Timing Attacks*](https://papers.mathyvanhoef.com/ndss2026-timestamps.pdf) (NDSS 2026) — el backend de timestamps y la revisión del caso «origen tras CDN».
> - DistriNet, [timeless-timing-attacks / h2time.py](https://github.com/DistriNet/timeless-timing-attacks) — implementación de referencia del timeless.
