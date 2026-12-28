---
tags:
  - Proyectos
  - Hardware
  - Python
  - Protocolos
  - IoT
  - Tipo/Proyecto
Descripción: "Sincroniza en un solo reloj el tráfico de red, la consola UART y el bus SPI de un dispositivo embebido, para poder afirmar qué rutina produjo qué paquete"
Fecha de actualización: 2026-12-28
Nota previa: "[[38 - Reidentificador de dispositivos bajo MAC aleatorizada]]"
Nota siguiente: "[[40 - Drop box con plano de control fuera de banda]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4 semanas
Lenguaje: Python
Coste: 110 $
---

**Nombre propuesto**: `lockstep`

Abrir un dispositivo embebido produce tres artefactos que no se hablan entre sí: un `.pcap`, un log de consola serie y un volcado de flash. Cada uno en su herramienta, cada uno con su reloj. <mark style="background: #FF5582A6;">Y la pregunta que de verdad abre el dispositivo —qué parte del código produjo este paquete— vive justo en el hueco que queda entre los tres</mark>.

El vault ya cubre bien cada plano por separado: [[01 - Captura pasiva y sus límites]] para la red, [[05 - Del hex dump a la estructura del protocolo]] para la estructura, [[00 - Cuándo hay que abrir el binario]] para el firmware. Lo que falta es el instrumento que los pone en la misma línea de tiempo.

# El problema que resuelve

El bucle de análisis de un dispositivo propietario es siempre el mismo y siempre caro. Ves un *handshake* cifrado en el cable. Tienes el firmware. Unirlos significa localizar la rutina criptográfica, conjeturar de dónde sale la clave, reconstruir el flujo y volver a probar: **horas por hipótesis**.

Con los cuatro planos en un reloj común, la misma pregunta se lee en vez de deducirse:

```
t=12.441 s  SPI   READ  0x3A0000  len=32
t=12.443 s  UART  "cfg: loaded device key"
t=12.447 s  NET   TX    handshake ClientHello  (32 B de material nuevo)
```

Ahí no hay que reversear nada: <mark style="background: #8000E1A6;">la clave del handshake está en el offset 0x3A0000 de la flash, y acaba de demostrarse con tres marcas de tiempo</mark>. Lo que era un día de desensamblado es una observación.

Esa es toda la tesis del proyecto. Y por eso el corazón no es la captura —capturar sabe hacerlo cualquiera— sino el reloj.

# Los cuatro planos, y por qué nadie los junta

| Plano | Instrumento habitual | Su reloj | El problema |
| --- | --- | --- | --- |
| Red | `tcpdump` sobre un puente | Reloj del kernel del equipo de captura | Es el único que ya viene con marca de tiempo decente |
| Consola serie (UART) | `minicom`, `screen` | **Ninguno**: es un flujo de bytes sin tiempo | Se le añade la hora al leerlo, y el retardo del buffer la falsea |
| Bus SPI / flash | Analizador lógico | Su propio reloj de muestreo, **que deriva** | Dos relojes libres no se alinean solos; a los diez minutos van con cientos de microsegundos de diferencia |
| Depuración (SWD / JTAG) | OpenOCD, GDB | El del depurador | <mark style="background: #FFB86CA6;">Detener la CPU destruye la temporización de los otros tres planos</mark>: el instrumento modifica lo que mide |

El motivo real de que nadie correlacione no es pereza: son cuatro herramientas con cuatro relojes, y la cuarta cambia el fenómeno. Resolverlo requiere una decisión de diseño, y es la que da nombre al proyecto.

# El reloj común es el proyecto entero

La Pi es la **base de tiempo única**. La consola serie entra por su UART y la marca ella. El tráfico pasa por su puente y lo marca ella. Y para el plano que tiene reloj propio —el analizador lógico— se usa un **pulso de sincronía**: la Pi emite un flanco conocido por un GPIO hacia un canal libre del analizador **y** registra su propia marca de tiempo de ese mismo flanco.

```python
# Marca de sincronía: el mismo evento, visto por los dos relojes
for n in range(n_marcas):
    t_pi = time.clock_gettime(time.CLOCK_MONOTONIC_RAW)
    pulso.write(1); time.sleep(0.0002); pulso.write(0)   # lo ve el analizador
    marcas.append((n, t_pi))
    time.sleep(INTERVALO_SYNC)

# Tras la captura: el analizador aporta su t_la para cada flanco.
# Dos relojes libres difieren en offset Y en frecuencia, así que una
# regresión lineal sobre las marcas da las dos correcciones de golpe.
pendiente, offset = np.polyfit([m.t_la for m in marcas],
                               [m.t_pi for m in marcas], 1)
t_comun = lambda t_la: pendiente * t_la + offset
```

La corrección por **regresión lineal sobre las marcas** no es un adorno: dos relojes libres no difieren solo en origen, difieren en frecuencia, y sin corregir la pendiente la alineación es buena al principio del trazado y basura al final — que es justo donde está el evento interesante. <mark style="background: #ADCCFFA6;">El residuo de esa regresión es, además, la incertidumbre honesta de la correlación</mark>, y va en la salida: «eventos alineados con ±80 µs» es un dato; una línea de tiempo sin error declarado es una ilusión.

# El plano de depuración y su contrato

SWD es el plano que no puede estar siempre encendido, porque detener la CPU invalida los otros tres. El contrato de diseño, por tanto, es explícito: **el banco funciona en dos modos y nunca los mezcla**.

- **Modo observación**: los tres planos pasivos, reloj común, sin tocar la CPU. Es el modo que produce la línea de tiempo.
- **Modo interrogación**: SWD activo, punto de ruptura puesto, y la línea de tiempo **marcada como no comparable** a partir de ahí. Sirve para confirmar una hipótesis que el modo observación ha generado, no para generarla.

Confundirlos es el error que produce correlaciones falsas con aspecto de hallazgo.

# Alcance del proyecto

Un banco de pruebas de sobremesa, de uso en laboratorio con un dispositivo que se posee o cuyo análisis está autorizado:

- **Captura sincronizada** de red, UART y bus SPI, con pulso de sincronía y corrección de deriva.
- **Línea de tiempo unificada** con error de alineación declarado por evento.
- **Correlación dirigida**: dado un paquete, qué se leyó de la flash y qué imprimió la consola en la ventana previa; y al revés, dado un offset de flash, qué paquetes contienen material derivado de él.
- **Modo interrogación** aislado, con SWD y OpenOCD, para confirmar hipótesis.
- **Exportación reproducible**: la sesión entera —trazas, marcas, correcciones— en un formato que otro analista pueda volver a abrir y recorrer.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Pulso de sincronía y corrección de deriva | Es el proyecto. Sin esto son tres ventanas abiertas, que es lo que ya hay |
| Error de alineación por evento | «Alineado ±80 µs» permite afirmar causalidad a 2 ms y prohíbe afirmarla a 50 µs. Un número sin error invita a inventar |
| Correlación bidireccional paquete ↔ offset | La consulta que convierte el trazado en hallazgo, en las dos direcciones |
| Separación estricta observación / interrogación | Evita la correlación falsa que produce un depurador que detiene la CPU |
| Búsqueda de material de flash en el tráfico | Si 32 bytes leídos de `0x3A0000` aparecen en el handshake, eso es una clave en claro y es un hallazgo con prueba |
| Sesión reproducible | Un hallazgo de hardware que no se puede reabrir no sobrevive a la revisión del informe |

# Funcionalidades secundarias

- **Detección de entropía en el bus**: un bloque de alta entropía leído de la flash justo antes de un handshake es, casi siempre, material criptográfico. Es una heurística barata que señala dónde mirar.
- **Diferencia entre arranques**: dos arranques del mismo dispositivo, alineados por el primer evento común, revelan qué es determinista y qué no — y lo no determinista es donde viven el *nonce* y la semilla.
- **Correlación con el mapa de particiones**: cruzar los offsets leídos con el diseño de la flash (extraído con `binwalk`) traduce «offset 0x3A0000» a «partición de configuración», que es lo que entiende quien lea el informe.
- **Reproducción de la sesión**: recorrer el trazado hacia delante y hacia atrás con los tres planos a la vez, que es lo que convierte el análisis en algo enseñable.

# Casos de uso y actores

**Actores:**

- **Investigador de IoT** con un dispositivo sobre la mesa y la obligación de producir un hallazgo reproducible.
- **Pentester de protocolos** en la fase de [[00 - Modelo de análisis de protocolos de red]], cuando la captura pasiva se ha quedado sin contexto.
- **Equipo de producto del fabricante**, que puede usar el mismo banco para verificar que su firmware no filtra material sensible al bus.
- **Formador**, porque la línea de tiempo correlacionada es la mejor explicación visual de cómo funciona un dispositivo por dentro.

**Casos de uso:**

- Demostrar que la clave del canal cifrado está en claro en la flash, con la lectura y el paquete en la misma línea de tiempo.
- Identificar qué rutina del firmware produce un campo del protocolo que no se entiende.
- Verificar si un dispositivo deriva su identidad de un valor único o de una constante compartida entre todas las unidades.
- Documentar un hallazgo de forma que el fabricante pueda reproducirlo sin tener el banco.

# Qué existe ya y dónde se queda corto

Las piezas son todas excelentes y todas de un solo plano. **Sigrok** y **PulseView** hacen análisis lógico con decodificadores de SPI, I²C y UART, y son la referencia. **Wireshark** y `tcpdump` hacen la red. **Flashrom** y **binwalk** hacen la flash. **OpenOCD** hace la depuración. El flujo que documenta VoidStar en su serie de *hardware hacking* es exactamente el estado del arte: usar cada herramienta en su plano, a mano, y hacer la correlación en la cabeza del analista.

<mark style="background: #FFB8EBA6;">Esa correlación mental es el cuello de botella, y es la que no escala ni se documenta ni se revisa</mark>. Nadie ha publicado un banco que imponga un reloj común, declare su error de alineación y permita consultar los planos cruzados. El hueco no es de capacidad —todas las piezas existen— sino de integración, que es exactamente el tipo de proyecto que demuestra criterio de ingeniería en un portfolio.

# Lo que la defensa de 2026 te va a romper

- **Arranque seguro y flash cifrada.** Un ESP32 con *flash encryption* o un SoC con arranque verificado convierte el volcado de la flash en ruido. <mark style="background: #FFB86CA6;">Y eso **aumenta** el valor del proyecto</mark>: cuando no se puede leer la flash en claro, observar qué se lee y cuándo, correlacionado con lo que sale al cable, es de las pocas vías que quedan.
- **JTAG y SWD deshabilitados por fusible.** Lo normal en producto maduro. El modo interrogación simplemente no estará disponible, y por eso el banco tiene que ser útil sin él — el modo observación es el primario y el de depuración un extra.
- **Atestación remota y anclaje al servidor.** Muchos dispositivos de 2026 se niegan a operar si el canal no valida, así que el banco debe poder dejar pasar el tráfico íntegro (puente transparente) en lugar de interceptarlo, o el dispositivo no llega al estado interesante.
- **Buses rápidos.** Un QSPI a 80 MHz necesita un analizador que muestree muy por encima de eso; un analizador de 24 MS/s no lo ve. Esto condiciona la compra más que ninguna otra cosa, y está desarrollado abajo.
- **Detección de manipulación física.** Tornillos con pegamento, mallas y sensores de apertura. No es una defensa del protocolo, pero destruye la unidad de pruebas, y eso significa comprar dos.

# Por qué Python

Por la línea divisoria del [[34 - Estándar de ingeniería del catálogo Python]]: lo caro aquí es la **decisión**. La captura de cada plano la hacen binarios en C que ya existen (`tcpdump`, `sigrok-cli`); lo que hay que escribir es la alineación, la regresión de deriva, la propagación del error y las consultas cruzadas. Eso es `numpy` y `scipy`, y el ecosistema de hardware embebido —`pyserial`, `pylibftdi`, los enlaces de sigrok, `binwalk`, `pyocd`— es Python de principio a fin.

El otro argumento, menos técnico y más real: <mark style="background: #ADCCFFA6;">un banco de laboratorio es un cuaderno interactivo</mark>. Querer explorar la línea de tiempo desde un REPL no es un capricho, es el modo de trabajo, y es donde Python gana sin discusión.

# Arquitectura

```mermaid
flowchart TB
  DUT["Dispositivo bajo análisis"]
  subgraph PLANOS["Captura · tres planos pasivos"]
    NET["Red<br/>puente transparente · tcpdump"]
    UART["Consola serie<br/>UART de la Pi"]
    SPI["Bus SPI<br/>analizador lógico · sigrok"]
  end
  DUT --- NET
  DUT --- UART
  DUT --- SPI
  SYNC["Generador de pulso<br/>GPIO vía lgpio"] -->|flanco| SPI
  SYNC -->|marca t_pi| ALIGN
  NET --> ALIGN
  UART --> ALIGN
  SPI --> ALIGN
  ALIGN["Alineación<br/>regresión lineal sobre marcas<br/>offset + pendiente + residuo"]
  ALIGN --> TL["Línea de tiempo unificada<br/>cada evento con su ±error"]
  subgraph CONS["Consultas · núcleo puro"]
    Q1["paquete → ventana previa<br/>de flash y consola"]
    Q2["offset de flash → paquetes<br/>con material derivado"]
    Q3["entropía del bus<br/>antes de un handshake"]
    Q4["diff entre arranques"]
  end
  TL --> CONS
  CONS --> OUT["Hallazgo reproducible<br/>sesión reabrible"]
  SWD["Modo interrogación<br/>SWD · OpenOCD"] -.->|marca el trazado<br/>como NO comparable| TL
```

La decisión estructural es la flecha punteada del SWD: **no entra en la línea de tiempo, la invalida**. Un banco que dejara mezclar la depuración con la observación produciría correlaciones falsas, que es peor que no correlacionar.

# Stack de implementación (Python)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Analizador lógico | `sigrok-cli` + `libsigrok` | Decodificadores de SPI, I²C y UART ya escritos y probados; se invoca como proceso y se consume la salida | Decodificar la señal a mano — meses de trabajo ya resuelto |
| Red | `tcpdump` sobre puente `br0` | El puente transparente deja al dispositivo alcanzar su servidor, que es condición para que llegue al estado interesante | Proxy de interceptación — rompe la atestación y el dispositivo no arranca |
| UART | `pyserial` con marca por byte recibido | Marcar byte a byte y no línea a línea: el retardo del buffer de línea es de milisegundos y arruina la correlación | `minicom` a fichero — sin tiempo y con buffer |
| GPIO del pulso | **`lgpio`** (o `gpiozero` sobre él) | <mark style="background: #FF5582A6;">En la Pi 5 los GPIO cuelgan del RP1 y `RPi.GPIO` falla</mark>; ver el aviso de materiales | `RPi.GPIO`, `pigpio` — ninguno soporta RP1 |
| Alineación | `numpy.polyfit` sobre las marcas | Dos correcciones (origen y frecuencia) de una regresión, y el residuo como incertidumbre | Alinear por un solo evento — correcto al principio, basura al final |
| Flash | `flashrom` y `binwalk` | Volcado y mapa de particiones, que es lo que traduce offsets a nombres | — |
| Depuración | `pyocd` u OpenOCD, aislado | Modo interrogación, nunca simultáneo | — |
| Sesión | Parquet o HDF5 con metadatos de corrección | Millones de eventos con consulta rápida y la corrección guardada junto a los datos | JSON — ni cabe ni se consulta |
| Exploración | Cuaderno + `matplotlib` | La línea de tiempo se mira, y las hipótesis se generan mirando | Solo CLI — mata el modo de trabajo real |

# Plan de implementación por fases

1. **Alineación y error (días 1-6).** Pulso, regresión, propagación del error y las consultas cruzadas, contra trazados sintéticos con deriva inyectada a propósito. Sin hardware. Criterio: con una deriva simulada de 50 ppm, la alineación corregida se queda por debajo de 100 µs a los veinte minutos.
2. **Dos planos reales (días 7-13).** Red y UART sobre un dispositivo conocido y dócil (un ESP32 propio, con el código a la vista). Criterio: la correlación reproduce causas que ya se saben ciertas.
3. **El bus y el analizador (días 14-21).** SPI con sigrok, el pulso de sincronía por un canal libre, y la validación de la deriva con hardware real en vez de simulada.
4. **Consultas, interrogación y entregable (días 22+).** Búsqueda de material de flash en el tráfico, `diff` entre arranques, modo SWD aislado y el formato de sesión reabrible.

# Lista de materiales

> [!danger]+ Tres erratas de hardware que cuestan una semana cada una
> **1 · El CH341A negro mata flash de 3,3 V.** La placa clon más vendida alimenta el chip a 3,3 V pero conduce las líneas de datos a 5 V. Un chip de 3,3 V aguanta un rato y después se degrada o se lleva por delante el dispositivo entero. O se le aplica la modificación conocida, o se usa un programador con lógica de 3,3 V de verdad. <mark style="background: #FF5582A6;">Es el error más caro y más común del hardware hacking de entrada</mark>.
>
> **2 · El camino de `flashrom` por SPI no está documentado para la Pi 5.** La guía oficial de `flashrom` para Raspberry Pi describe `spi_bcm2835` sobre modelos anteriores; en la Pi 5 el SPI cuelga del **RP1** y no hay confirmación oficial de que el programador `linux_spi` funcione igual. Antes de comprar nada, comprobarlo con `flashrom -VV -p linux_spi:dev=/dev/spidev0.0,spispeed=2000`. Plan B barato y seguro: usar una **Pi 4 o una Pi Zero 2 W** como lector de flash, que es el camino que la documentación sí cubre.
>
> **3 · Los GPIO de la Pi 5 están detrás del RP1.** `RPi.GPIO` falla con `RuntimeError: Cannot determine SOC peripheral base address` y `pigpio` directamente no soporta RP1. Usar `lgpio`, `gpiozero` o `libgpiod` — y ojo, `libgpiod` 2.x eliminó `gpiofind`, así que los *scripts* de internet de hace dos años tampoco corren.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Placa | **Raspberry Pi 5, 2 GB** | ~60-70 $ | El análisis es por lotes desde disco. Con la DRAM como está, más memoria es presupuesto que se va del analizador, que es donde importa |
| Analizador lógico | **8 canales, 24 MS/s** (clon de Saleae, `fx2lafw`) | ~12 $ | Suficiente para SPI de hasta ~4-5 MHz y para UART. Es el punto de entrada y donde la mayoría se queda |
| Analizador serio | **Saleae Logic 8** o DSLogic Plus (~100 MS/s) | 400 $ / ~150 $ | <mark style="background: #FFB8EBA6;">Si el objetivo es QSPI a 80 MHz, el de 24 MS/s no lo ve y no hay truco que lo arregle</mark>. Decidir **después** de medir la frecuencia del bus del objetivo, no antes |
| Pinza de flash | **Pomona 5250** (SOIC-8) | ~25 $ | Las pinzas baratas pierden contacto a mitad del volcado y el fallo parece del chip. La Pomona es la diferencia entre media hora y una tarde |
| Programador de flash | Pi como programador, o CH341A **con mod de 3,3 V** | 0 $ / ~8 $ | Ver la errata 1 y 2. Lo barato sale caro aquí |
| Adaptador serie | **USB-TTL con CP2102 o FT232RL** | ~10 $ | Con selector de 1,8 / 3,3 V. Los de 5 V fijos no sirven para nada moderno |
| Red | 2× NIC USB Gigabit (**AX88179A**) | ~30 $ | El puente transparente necesita dos interfaces y las dos deben soportar modo promiscuo sin sorpresas |
| Sonda SWD | **Pico como `debugprobe`** | 5 $ | El camino oficial y el más barato. Solo para el modo interrogación |
| Taller | Estación de aire caliente, flux, mecha, lupa | ~80 $ | Antes o después hay que desoldar un chip. Presupuestarlo desde el principio evita improvisar |
| Unidades | **Dos ejemplares del dispositivo objetivo** | variable | La primera se rompe. Siempre. Y si tiene detección de apertura, se rompe en el minuto uno |

**Total de referencia: ~110 $** sin el analizador serio ni el taller, **~450 $** con Saleae y estación de soldadura.

# Cosas a tener en cuenta

- **La legitimidad del análisis es previa al banco.** Analizar un dispositivo propio es legítimo; analizar el de un cliente requiere que esté en el alcance firmado, y publicar el resultado exige divulgación coordinada. Esto se decide antes de desoldar nada.
- **La incertidumbre es parte del hallazgo.** Afirmar «esta lectura causó este paquete» con un error de alineación de ±80 µs sobre eventos separados por 50 µs es inventar. El banco propaga el error precisamente para que el informe no pueda cometer ese salto.
- **Correlación no es causalidad, y aquí la tentación es enorme.** Dos eventos próximos en una línea de tiempo invitan a una historia. La confirmación llega en el modo interrogación o con el `diff` entre arranques, no mirando el trazado.
- **La flash se degrada al leerla mal.** Una pinza mal puesta y un volcado a destiempo pueden dejar el dispositivo sin arrancar. Volcar dos veces y comparar, siempre, antes de tocar nada más.
- **Medir la frecuencia del bus es el paso cero.** Antes de comprar analizador, saber a qué velocidad va el bus del objetivo. Es la decisión de compra más cara del proyecto y se toma con un dato, no con un catálogo.

# Dónde se tuerce

- **Se abren tres ventanas y se llama a eso correlación.** El modo de fallo que deja el proyecto siendo lo que ya existe, y además invisible: funciona, parece que funciona y no aporta nada.
- **Se alinea por un solo evento.** Perfecto en el minuto uno, inservible en el veinte, y el analista no se entera porque el error crece despacio.
- **Se mete el depurador en la línea de tiempo.** Y nacen correlaciones falsas con el aspecto exacto de un hallazgo.
- **Se compra el analizador antes de medir el bus.** Y el QSPI del objetivo va a 80 MHz.
- **Se persigue el reversing del firmware.** El agujero sin fondo: el proyecto no es un desensamblador, es el instrumento que dice **dónde** desensamblar. Perder tres semanas en Ghidra es abandonarlo sin darse cuenta.

# Fuera de alcance

No es un desensamblador ni un emulador de firmware. No ataca el arranque seguro ni descifra flash cifrada. No hace fuzzing (eso es [[00 - Fuzzing de protocolos de red]]). No sustituye a Wireshark, sigrok ni Ghidra: los coordina. Produce una línea de tiempo correlacionada con su error declarado y las consultas que esa línea permite, y se detiene ahí.

# El entregable

**Criterio de terminado.** Sobre un dispositivo con firmware conocido usado como control, la línea de tiempo identifica correctamente qué lectura de flash alimenta un campo del protocolo, y lo hace con un error de alineación declarado y por debajo de 200 µs tras treinta minutos de captura; la consulta inversa, partiendo de un offset, encuentra los paquetes que contienen material derivado de él; y la sesión se reabre en otra máquina y reproduce las mismas conclusiones.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuántas horas de reversing sustituye una observación</mark>, medida contra el camino manual sobre el mismo dispositivo de control. La forma de la cifra es «localizar el origen de este campo: 6 h desensamblando, 40 s en el trazado», y es el argumento del proyecto en una línea. La métrica de apoyo, la de honestidad: el **error de alineación** reportado en cada sesión.

**El laboratorio.** Un ESP32 con firmware propio como control positivo —se sabe la respuesta de antemano, que es la única forma de validar un instrumento—, un dispositivo comercial barato con UART abierta y flash en claro como caso fácil, y uno con *flash encryption* activa y SWD fusible quemado como caso duro, para comprobar que el modo observación sigue siendo útil cuando todo lo demás está cerrado. Casos plantados: un bus a frecuencia por encima de lo que el analizador puede muestrear (para que la herramienta lo **detecte y lo diga** en vez de producir basura), y un dispositivo cuyo material criptográfico se deriva en tiempo de ejecución y por tanto nunca aparece en el bus.

**La demo.** Noventa segundos. Tres carriles sincronizados en pantalla. Se señala un paquete de handshake, el banco resalta la lectura de flash de cuatro milisegundos antes, y se muestra que esos 32 bytes están literalmente dentro del paquete. Sin abrir un desensamblador. El README abre con la frase: *tienes el pcap, tienes el log y tienes el volcado; lo que no tienes es el reloj que los une, y es lo único que hacía falta*.

# Conexiones en el vault

El marco metodológico es [[00 - Modelo de análisis de protocolos de red]], y el límite que este banco rompe está descrito literalmente en [[01 - Captura pasiva y sus límites]]. La estructura que ayuda a inferir es la de [[05 - Del hex dump a la estructura del protocolo]], y el resultado se formaliza en un dissector según [[06 - Dissectors de Wireshark en Lua]]. La frontera con el reversing la marca [[00 - Cuándo hay que abrir el binario]], y [[02 - Localizar el código de red en un binario]] es la continuación natural cuando el trazado ya ha dicho dónde mirar. Para redirigir el tráfico del dispositivo, [[04 - Redirigir el tráfico hacia tu proxy]]; para lo que viene después del hallazgo, [[00 - Fuzzing de protocolos de red]] y [[01 - Construir el corpus y el harness]]. En el área Wi-Fi, [[05 - Firmware de router y el salto al dispositivo]] es el caso de uso canónico. Comparte con el [[07 - Reconstructor de protocolos binarios]] el objetivo —entender un protocolo propietario— por el camino contrario: aquel infiere desde capturas, este observa desde dentro. El contrato de ingeniería del tramo está en el [[34 - Estándar de ingeniería del catálogo Python]].

> [!info]+ Fuentes
> - flashrom, [*RaspberryPi*](https://www.flashrom.org/user_docs/raspberry_pi.html) — el programador `linux_spi`, el driver `spi_bcm2835`, la velocidad estable de ~2000 kHz y el consejo de los condensadores de desacoplo cuando las lecturas fallan tras la detección. **No cubre la Pi 5 ni el RP1**: de ahí el aviso de verificar antes de comprar (consultado 2026-12-28).
> - VoidStar Security, [*Brushing Up on Hardware Hacking Part 2 — SPI, UART, Pulseview and Flashrom*](https://voidstarsec.com/blog/brushing-up-part-2) — el flujo manual plano a plano que es el estado del arte y el punto de partida de este proyecto.
> - Raspberry Pi Forums, [*Raspberry Pi 5 — gpiod vs RPi.GPIO*](https://forums.raspberrypi.com/viewtopic.php?t=359742) y [*GPIO Registers Failed on Raspberry Pi 5*](https://forums.raspberrypi.com/viewtopic.php?t=359829) — el fallo `Cannot determine SOC peripheral base address` por los GPIO en el RP1, la falta de soporte de `pigpio`, y `rpi-lgpio` / `lgpio` como camino.
> - [sigrok · libsigrok y PulseView](https://sigrok.org/) — los decodificadores de protocolo sobre los que se apoya el plano del bus.
