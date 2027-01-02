---
tags:
  - Wi-Fi/WEP
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento contra WEP gobernado por una sola métrica —IVs únicos por segundo— y por el riesgo que de verdad importa: tumbar una red industrial"
Fecha de actualización: 2027-01-02
Nota previa: "[[12 - WEP en 2026 y arsenal]]"
Nota siguiente:
Area: "[[WEP.base|WEP]]"
---

Contra WEP no se adivina nada: <mark style="background: #ADCCFFA6;">se acumulan IVs únicos hasta que el criptoanálisis estadístico determina la clave, y todo el procedimiento existe para acumularlos rápido</mark>. La elección de ataque no depende de cuál es «más potente» —todos terminan en el mismo `aircrack-ng`— sino de qué material tienes delante: cliente con tráfico ARP, cliente sin ARP, cliente lejos de su red, o ningún cliente.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El cuello de botella nunca es el cracking, es la recolección.** PTW resuelve una clave de 104 bits en segundos con 40.000 IVs; reunir esos 40.000 es lo que cuesta entre dos minutos y nunca. <mark style="background: #FFB86CA6;">Por eso una clave WEP de 104 bits no es más segura que una de 40</mark>: solo necesita el doble de IVs, que se consiguen en el doble de nada.
>
> **2 · Aquí el riesgo no es que te detecten, es que rompas la red.** El entorno donde WEP sobrevive casi nunca tiene WIDS, pero sí tiene PLCs, lectores de almacén y telemetría médica. <mark style="background: #FF5582A6;">Un AP de 2003 que no vuelve a arrancar es un incidente que se atribuye al pentest, y en planta puede no haber repuesto</mark>.
>
> **3 · Pasivo mientras rinda, y captura completa siempre.** Con un cliente navegando, `airodump-ng` reúne los 40.000 IVs en 15–30 minutos sin inyectar nada y sin ser detectable. Y `--ivs` ahorra disco a cambio de perder lo único que convence al cliente: el tráfico descifrado.

```mermaid
flowchart TD
    A["airodump-ng -t WEP<br/>(pasivo, tres bandas)"] --> B["Fijar canal y BSSID<br/>vigilar #Data y #/s"]
    B --> C{"¿#/s suficiente<br/>para llegar solo?"}
    C -->|"20-50 y hay tiempo"| P["Capturar pasivo<br/>15-30 min, indetectable"]
    P --> K
    C -->|"0-5"| D{"¿Hay clientes<br/>asociados?"}
    D -->|"Sí, con ARP en el aire"| E["ARP Replay -3<br/>300-800 #/s"]
    D -->|"Sí, sin ARP"| F["Deauth -0 3 para<br/>forzar la primera ARP"]
    F --> E
    D -->|"Sí, pero fuera del<br/>alcance de su AP"| G["Café Latte -6<br/>+ airbase-ng -W 1 -L"]
    D -->|"No hay ninguno"| H["Fake auth -1 1000 -o 1 -q 5"]
    H --> I["Fragmentación -5<br/>segundos"]
    I -->|"El AP no reensambla"| J["ChopChop -4<br/>~2 min, y descifra"]
    E --> K["aircrack-ng<br/>PTW por defecto"]
    I --> L["packetforge-ng -0<br/>+ aireplay-ng -2"]
    J --> L
    L --> K
    G --> K
    K -->|"PTW falla con IVs de sobra"| M["-K KoreK:<br/>no hay ARP en la captura"]
    K -->|"Pocos IVs"| N["Diccionario -a 1 -w<br/>filtrado a 5 y 13 caracteres"]
    K --> O["airdecap-ng<br/>→ tráfico en claro"]
    M --> O
    N --> O
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| `ENC: WEP` en un beacon | <mark style="background: #FF5582A6;">Ausencia efectiva de cifrado</mark>, no «cifrado débil» | Esto solo ya es evidencia suficiente para el informe si el sistema no admite que lo toques |
| `AUTH` en `OPN` | *Open System*: el AP asocia sin comprobar nada | Suficiente para inyectar, que es todo lo que hacen falta para ChopChop y fragmentación |
| `AUTH` en `SKA` | *Shared Key*, y es **peor** que Open | Capturar una autenticación regala **128 bytes de keystream** (`KS = desafío_claro ⊕ desafío_cifrado`): `aireplay-ng` lo guarda solo en un `.xor` y con `-y` te autentica sin la clave |
| Columna `#Data` | En WEP no son paquetes: son **tramas de datos con IV** | Es el material exacto del cracking; `#/s` dice si hace falta inyectar |
| `Key Index` distinto de `0` | <mark style="background: #FFB8EBA6;">WEP admitía cuatro claves y casi nadie usó más de una</mark> | Configuración poco común: anótalo, y confirma que capturas la misma clave que crackeas |
| `Got 12000 out of 95000 IVs` | No hay material suficiente todavía | Sigue capturando **antes de irte del sitio**: descubrirlo en la oficina es un segundo viaje |
| 200.000 paquetes pero pocos IVs únicos | El AP reutiliza IVs | Con IV secuencial desde cero tras un reinicio la repetición es masiva: lo que cuenta son IVs **únicos** |
| `The interface MAC (02:00:00:00:01:00) doesn't match the specified MAC (-h)` | Es un aviso, no un error, pero <mark style="background: #FF5582A6;">muchos APs descartan tramas cuya MAC de origen no coincide con la radio que las emite</mark> | Alinea la MAC de la interfaz con `ip link set … address`. **Es la causa habitual de que el contador de ARP suba y los IVs no** |
| `got 0 ARP requests, sent 0 packets` sostenido | No hay ARP en el aire que reinyectar | Desautentica tres ráfagas: al reconectar el cliente emite ARP de inmediato |
| `Got RELAYED packet!!` | El AP reensambló y retransmitió | La fragmentación funciona: 8 → 384 → 1500 bytes de keystream |
| `Trying to get 1500 bytes of a keystream` sin relay | El AP no reensambla fragmentos | Cae a ChopChop; es más lento pero más compatible |
| `Offset 87`, con `xor` y `pt` en la misma línea | Un byte resuelto: `xor` es el byte de keystream, `pt` el de texto en claro | El número de tramas varía de 4 a 239 según cuándo aparece el valor correcto; los `pt = 00` son relleno |
| `The AP appears to drop packets shorter than 40 bytes. Enabling standard workaround: IP header re-creation` | El AP tiene tamaño mínimo de trama | `aireplay-ng` lo resuelve solo reconstruyendo una cabecera IP: no hay que hacer nada |
| `Completed in 141s (0.44 bytes/s)` | El coste real de ChopChop | Dos minutos y medio para 100 bytes, frente a segundos de la fragmentación |
| `Authentication failed` con fake auth | Shared Key sin el `.xor`, o filtrado MAC | Con filtrado, clona una MAC autorizada de una captura previa |
| Asociado por fake auth pero sin capturar nada | <mark style="background: #FFB86CA6;">El cuello de botella de la cadena sin clientes</mark>: los routers modernos no generan broadcast ante un cliente que se autentica falsamente | No hay paquete semilla que truncar ni fragmentar. Espera, provoca tráfico desde el lado cableado, o cambia de extremo |
| `Got a deauth/disassoc packet` | El AP expulsa activamente | Baja el ritmo o cambia de MAC |
| PTW falla teniendo IVs de sobra | <mark style="background: #FF5582A6;">PTW necesita paquetes **ARP** en la captura</mark>, no solo IVs | Ese es el único caso legítimo de `-K`: KoreK acepta cualquier IV, a cambio de diez veces el volumen |
| `depth 1/ 2` en la salida de `-K` | Hay ambigüedad en ese byte de la clave | `0/ 1` es certeza; los votos miden el peso estadístico |
| `WEP ICV errors: 48213` en el AP | Evidencia clara de ChopChop | Un flujo sostenido de ICV inválidos no tiene explicación legítima: asume que quedó registrado |
| Dos APs con el mismo BSSID en el aire | La firma de Café Latte y del evil twin | Es lo que un defensor debería alertar, y casi nunca lo hace |
| `00:c0:ca` como OUI propio | Es ALFA | En una red con inventario es lo primero que destaca: `macchanger -a`, que mantiene un OUI plausible |
| Un AP en modo migración WPA/WEP | Una red «WPA» que es WEP en la práctica | `aireplay-ng -8` lo comprueba: el hallazgo cuenta igual |
| `Number of decrypted WEP packets 7` | La clave es correcta, confirmada por descifrado | Ese es el oráculo que importa — y **no parsees esa línea por índice de carácter** |

> [!danger]+ Control de alcance
> Este es el sub-tema del path con más capacidad de causar daño colateral, y por un motivo que no tiene que ver con la seguridad. **Inyectar 500 paquetes por segundo satura un medio de 11 Mb/s**, y las redes que aún usan WEP no son redes de invitados: son lectores de códigos de barras en un almacén, PLCs en una planta, telemetría de equipamiento médico. Tumbar esa red cinco minutos puede parar una línea de producción. Y hay algo peor que el ruido: <mark style="background: #FF5582A6;">el AP puede colgarse</mark> — firmware de 2003 no está preparado para decenas de miles de tramas malformadas. Por eso el pre-engagement tiene que fijar por escrito **ventana horaria fuera de producción**, **contacto técnico localizable**, y un **criterio de parada**: si el AP deja de responder, se detiene y se avisa. Y si el sistema es crítico y no admite interrupción, <mark style="background: #8000E1A6;">se documenta la vulnerabilidad sin explotarla</mark>: un beacon anunciando `ENC: WEP` ya es evidencia bastante. La herramienta para reducir el impacto sin renunciar al ataque es `-x 200`, que baja de ~500 a 200 pps: tarda cuatro minutos en vez de dos, y esos dos minutos extra no cuestan nada.

# Fase 1 · Localizar y medir

`airodump-ng --band abg -t WEP` filtra por esquema y evita revisar decenas de redes WPA2. Barrer las tres bandas merece la pena: el parque legado vive en 2,4 GHz, pero <mark style="background: #FFB8EBA6;">un AP en modo mixto puede anunciar WEP en una banda y WPA2 en otra</mark>, y la clave WEP sigue dando acceso a la red.

Con el objetivo fijado —canal, BSSID y `-w` para escribir—, lo que se mide es `#Data` y `#/s`. Esa medida decide la fase siguiente entera, y hay una cuarta columna que conviene mirar: `RXQ`. Por debajo de 80 se pierden respuestas, y acercarse o cambiar de antena rinde más que cualquier ajuste de parámetros.

| Escenario | `#/s` típico | Tiempo hasta 40.000 IVs |
| - | - | - |
| AP sin clientes | 0 | Nunca |
| Un cliente inactivo | 1–5 | Horas o días |
| Un cliente navegando | 20–50 | 15–30 min |
| Con ARP replay | 300–800 | **1–3 min** |

<mark style="background: #FFB86CA6;">La inyección no descubre nada nuevo: solo comprime días en minutos</mark>. Si la fila de «cliente navegando» te sirve y tienes media hora, esa es la opción correcta, porque es indetectable y no toca la red de producción.

Sobre `--ivs`: reduce el fichero en más de un orden de magnitud, pero un `.ivs` **solo sirve para crackear**. No se puede descifrar después con `airdecap-ng` ni abrir en Wireshark, y el tráfico descifrado es lo que convierte un hallazgo técnico en presupuesto.

# Fase 2 · Hay cliente con tráfico ARP

ARP Request Replay es el más fiable y el más simple: se captura una petición ARP cifrada y se reenvía una y otra vez, y el AP la retransmite cada vez **con un IV nuevo**. No hay que descifrar nada — se reenvía el paquete cifrado tal cual; el AP lo descifra con su clave, ve un ARP legítimo y lo vuelve a emitir.

ARP es el paquete perfecto por cuatro razones: tamaño fijo y conocido (28 bytes, identificable por longitud sin descifrarlo), va a broadcast (el AP lo retransmite siempre), no lleva estado (reenviarlo mil veces no rompe nada) y es abundante (cualquier cliente que se conecte genera varios).

> [!important]+ Empezar siempre por aquí
> Fragmentación y ChopChop existen para los casos en que esto no es aplicable, **no como alternativa preferente**. Si hay un cliente asociado con tráfico, esto resuelve en minutos sin forjar ni descifrar nada.

Si no hay ARP en el aire, tres ráfagas de deauth bastan: al reconectar, el cliente lo emite inmediatamente. Es ruidoso, pero WEP implica equipamiento anterior a 2004, donde `PMF` no existe.

# Fase 3 · No hay ARP: fabricar el keystream

Sin ARP que reinyectar, el objetivo cambia: ya no es la clave sino **1500 bytes de keystream**, con los que se puede cifrar un paquete arbitrario para ese IV.

El punto de partida son los **8 bytes constantes de la cabecera LLC/SNAP** (`AA AA 03 00 00 00 08 06` para ARP), que entregan 8 bytes de keystream por XOR directo, sin cálculo y sin la clave. Ocho no sirven para nada, y ahí entra la amplificación: como WEP cifra cada fragmento por separado reutilizando el mismo keystream, se parte un paquete de contenido conocido en fragmentos de 8 bytes, el AP los reensambla y retransmite, y del retransmitido salen muchos más bytes. <mark style="background: #8000E1A6;">El AP hace el trabajo: cifra por nosotros contenido que ya conocemos, y cada vuelta multiplica el material</mark> — 8 → 384 → 1500.

**Probar siempre fragmentación primero.** Cuando funciona tarda segundos; ChopChop tarda minutos. Pero si el AP no reensambla, ChopChop es más compatible y trae una ventaja que la fragmentación no da: **el paquete descifrado**, y con él el direccionamiento IP real de la red, que ahorra tener que adivinarlo.

Con el `.xor` en la mano, `packetforge-ng -0` construye un ARP cifrado válido y `aireplay-ng -2` lo reinyecta. Si las IPs no se conocen, `255.255.255.255` en `-k` y `-l` suele funcionar: el paquete se trata como broadcast, que es lo único que garantiza que el AP lo retransmita.

# Fase 4 · No hay clientes

Todos los ataques de inyección necesitan una MAC asociada que suplantar. Sin clientes, se crea con *fake authentication*: `-1 1000 -o 1 -q 5`, donde `-q` es el keep-alive que evita la expulsión y `-h` es **la MAC propia**, no la de un tercero. Se confirma viendo la MAC propia en la lista de estaciones de `airodump-ng`.

Contra *Open System* funciona siempre, porque el AP no comprueba nada. Contra *Shared Key* hace falta el `.xor` de un intercambio capturado — y la ironía del diseño es que ese es precisamente el modo que regala el material para conseguirlo.

<mark style="background: #FF5582A6;">Esta es la parte frágil de toda la cadena</mark>, y hay que saberlo antes de invertir tiempo: la asociación puede tener éxito y aun así no haber nada que capturar, porque los routers modernos no generan peticiones broadcast ante un cliente que se autentica falsamente. Sin paquete semilla no arrancan ni la fragmentación ni ChopChop. Un AP WEP sin ningún cliente **y sin tráfico alguno** es la única configuración que resiste, y solo porque no hay nada que capturar: en cuanto un lector, un PLC o un portátil de mantenimiento se conecta, la clave cae en minutos.

# Fase 5 · El cliente como objetivo

Café Latte invierte el planteamiento: en lugar del AP, ataca al **cliente**, y el AP legítimo no participa. Un dispositivo con un perfil WEP guardado arrastra la clave indefinidamente, y al asociarse a algo que parece esa red emite ARP gratuito cifrado con ella para reclamar su IP anterior. Se reinyecta, responde con IVs nuevos, y cae.

Tres propiedades lo hacen posible, y son las mismas que sostienen KARMA, MANA y el evil twin contra WPA2-Enterprise: **el cliente no autentica al AP**, **el perfil guardado conserva la clave** aunque el dispositivo esté a mil kilómetros, y **el cliente habla primero**. <mark style="background: #8000E1A6;">Un dispositivo con un perfil de red guardado es un secreto ambulante</mark>.

La temporización es lo que suele fallar: el cliente solo emite el ARP gratuito en los primeros instantes tras asociarse, así que `airbase-ng -W 1 -L` tiene que estar levantado **antes** de que la víctima reconecte. Si arranca tarde, se pierde la ventana. Y si Café Latte no arranca, `-7` (*cfrag*, la variante Hirte) combina el ataque con fragmentación y recupera la clave a partir de **cualquier** paquete que el cliente emita, no solo ARP.

Operativamente, además, es la opción **más limpia**: el intercambio ocurre entre el atacante y el cliente, así que no satura el medio de producción ni arriesga colgar el AP.

# Fase 6 · De los IVs a la clave

PTW es el método por defecto desde `aircrack-ng` 1.0 y no hay que pedirlo. Se puede lanzar sobre el `.cap` **mientras `airodump-ng` sigue escribiendo**: reintenta solo a medida que entran IVs, así que lo habitual es arrancarlo al superar los 20.000 y dejarlo trabajar.

`-K` tiene un único caso legítimo, y es el que el material clásico no explica: **PTW aprovecha la estructura conocida de los paquetes ARP**, así que si la captura no los contiene falla aunque sobren IVs. KoreK acepta cualquier IV, a cambio de multiplicar por diez el volumen. También hace falta para claves de 152 o 256 bits, fuera del estándar.

Y con pocos IVs queda el diccionario, porque muchas claves WEP se generan de una palabra ASCII: 5 caracteres para 40 bits, 13 para 104. Filtrar el diccionario a esas dos longitudes ahorra casi todo el trabajo.

> [!warning]+ El oráculo de `airdecap-ng`, bien hecho
> La idea de recorrer un diccionario invocando `airdecap-ng` y comprobar si descifra algo es correcta: si descifra un solo paquete, la clave es buena. Pero parsear su salida por posición no lo es. <mark style="background: #FF5582A6;">Tomar el último carácter de la línea descarta la clave correcta en cuanto descifra 10 paquetes</mark>, porque la línea termina en `0` — solo funciona por casualidad entre 1 y 9. Se busca el número **por su etiqueta**, con una expresión regular sobre `Number of decrypted WEP packets`. La lección general: nunca parsear salida de herramientas por índice de línea y de carácter, que cambia con la versión y falla en silencio.

# Fase 7 · Demostrar y reportar

La clave no convence a nadie. Lo que convence es `airdecap-ng` y el `.cap` resultante abierto en Wireshark, enseñando credenciales, nombres de host, protocolos internos y qué sistemas hablan con qué. <mark style="background: #FFB86CA6;">Ver su propia red en claro es lo que convierte un hallazgo técnico en presupuesto para sustituir equipamiento</mark>. Y a diferencia de WPA2, en WEP **no hace falta ningún handshake** para descifrar: la clave es la misma para todos los clientes y para todo el tráfico, incluido el capturado antes de empezar la auditoría.

Los cinco puntos que van al informe:

1. **La longitud de la clave es irrelevante.** 40 o 104 bits caen igual; solo cambia el número de IVs. Cualquier recomendación de «clave más larga» es incorrecta.
2. **El compromiso es retroactivo**, porque no hay derivación por sesión.
3. **Sin clientes no está a salvo**, solo tarda más.
4. **El perímetro no protege.** Café Latte recupera la clave desde otra ciudad, a través de un portátil con el perfil guardado — lo que eleva el hallazgo de un problema de configuración del AP a un problema de gestión del parque de clientes, y suele ser el que consigue que se actúe.
5. **La única corrección es migrar.** Si no es posible, aislar en VLAN sin encaminamiento y tratar el segmento como no confiable.

Y un matiz sobre cómo se redacta: nadie mantiene WEP por ignorancia. <mark style="background: #FF5582A6;">Lo mantiene porque migrar exige recertificar, parar producción o sustituir hardware caro</mark>, así que proponer «cambiar a WPA3» sin más será ignorado. La recomendación que se acepta es la que distingue la medida provisional —aislamiento— de la definitiva, y pone plazo a la segunda.

## Límites de alcance

Este playbook cubre WEP de principio a fin. La migración lleva casi siempre a WPA2-PSK, que no se rompe por estadística sino por diccionario contra el handshake: modelo de ataque distinto, punto de partida en [[00 - Metodología del cracking de PSK]]. El bypass de filtrado MAC, cuando la asociación falla siempre, está en [[08 - Bypass de filtrado MAC]]; y la nota al pie de que FragAttacks también aplica a WEP no tiene valor ofensivo pero sí conceptual → [[00 - Por qué WPA3 no arregla la capa de trama]].

# Criterio de abandono

1. **El sistema es crítico y no admite interrupción.** Criterio prioritario y no técnico: se documenta el hallazgo desde el beacon y no se inyecta. `ENC: WEP` basta.
2. **El AP deja de responder.** Se para y se avisa, según el criterio de parada pactado. No se reintenta «a ver si vuelve».
3. **Fake auth asocia pero no hay tráfico que capturar.** Con un AP moderno sin clientes, la cadena no arranca: ni fragmentación ni ChopChop tienen semilla. Espera a que aparezca un cliente o provoca tráfico desde el lado cableado.
4. **Ni fragmentación ni ChopChop producen keystream** tras alinear la MAC y confirmar `RXQ` aceptable. Es un problema de enlace o de firmware, no de parámetros.
5. **`RXQ` sostenido por debajo de 80.** Se pierden respuestas y los contadores suben sin que los IVs lo hagan. Acercarse o cambiar de antena antes de seguir tocando opciones.
6. **PTW y `-K` fallan con volumen de sobra.** Revisa que los IVs sean **únicos** y que el `Key Index` sea el mismo en toda la captura antes de concluir nada.
7. **La red no encamina a ninguna parte.** Una VLAN industrial aislada con la clave recuperada es un hallazgo completo: seguir pivotando desde ahí no añade nada y sí riesgo.
8. **Ya tienes la clave.** Con ella descifras retroactivamente todo lo capturado y entras como cliente legítimo. Seguir inyectando solo suma ruido y riesgo de tumbar el AP.

> [!info]+ Las notas que sostienen cada fase
> **Los tres fallos de diseño, y Shared Key peor que Open**: [[00 - WEP, qué fue y por qué murió]] · **El keystream y por qué RC4 no es el culpable**: [[01 - RC4 y la generación del keystream]] · **La linealidad que permite corregir el ICV a ciegas**: [[02 - El ICV CRC-32 y su linealidad]] · **El algoritmo completo y dónde ataca cada técnica**: [[03 - Cifrado y descifrado WEP paso a paso]] · **Localizar, leer el IV y contar IVs únicos**: [[04 - Identificar el IV en la captura]] · **El ataque de referencia**: [[05 - ARP Request Replay]] · **Amplificar 8 bytes a 1500**: [[06 - Ataque de fragmentación]] · **El oráculo de descifrado byte a byte**: [[07 - KoreK ChopChop]] · **Atacar al cliente sin el AP presente**: [[08 - Café Latte y ataques al cliente]] · **Fake auth y la cadena desde cero**: [[09 - Atacar un AP WEP sin clientes]] · **PTW, KoreK y el diccionario**: [[10 - Cracking - PTW, FMS y KoreK]] · **Firmas, impacto operativo y qué sí evade**: [[11 - Detección y evasión de ataques WEP]] · **Árbol de decisión, arsenal y dónde sigue habiendo WEP**: [[12 - WEP en 2026 y arsenal]]
>
> **Transversales**: [[00 - La suite Aircrack-ng]] · [[04 - Aireplay-ng]] · [[05 - Airdecap-ng]] · [[10 - Arsenal de herramientas Wi-Fi]] · [[08 - Bypass de filtrado MAC]] · [[00 - Metodología del cracking de PSK]] · [[04 - Anatomía de una contraseña Wi-Fi]] · [[00 - Por qué WPA3 no arregla la capa de trama]]
