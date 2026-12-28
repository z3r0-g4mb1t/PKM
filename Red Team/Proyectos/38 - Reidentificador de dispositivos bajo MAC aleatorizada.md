---
tags:
  - Proyectos
  - Hardware
  - Python
  - Wi-Fi/Rastreo
  - OSINT
  - Tipo/Proyecto
Descripción: "Reidentifica el mismo dispositivo a lo largo de días pese a la MAC aleatoria, con máquinas de estado sobre tramas de gestión, y publica su precisión medida en ese edificio"
Fecha de actualización: 2026-12-28
Nota previa: "[[37 - Notario de evidencia con raíz de confianza en hardware]]"
Nota siguiente: "[[39 - Banco de correlación hardware y red para dispositivos embebidos]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3 semanas
Lenguaje: Python
Coste: 130 $
---

**Nombre propuesto**: `revenant` — el que vuelve, con otra cara.

Un barrido de Wi-Fi te da una foto fija. La pregunta que de verdad necesita una evaluación física es longitudinal: <mark style="background: #ADCCFFA6;">¿es este el mismo portátil que estaba aquí ayer?</mark> La aleatorización de MAC rompió esa pregunta en 2019 y el instrumental nunca se puso al día: seguimos contando direcciones.

La teoría de cómo se rompe la aleatorización está en el vault, en [[01 - Derrotar la aleatorización de MAC]], y es sólida. Lo que no existe es la **herramienta**: un canal que vaya de las tramas capturadas a «aquí hay 47 dispositivos distintos, 12 de ellos estaban ayer, y este lleva once noches seguidas».

# El problema que resuelve

El barrido de RF que describe [[01 - Wardriving y cartografía de RF]] responde *qué hay*. No responde *quién vuelve*, y es esa segunda pregunta la que produce hallazgos:

- **Cuándo está vacío el edificio**, con una cifra en lugar de una suposición. Es el dato que decide la ventana de una intrusión física autorizada.
- **Qué dispositivo no se va nunca.** Un portátil presente 24/7 en una planta de oficinas no es un portátil: es infraestructura, o es el equipo de alguien que hace guardias. En ambos casos, es un objetivo.
- **Qué apareció el día del consejo de administración** y no había aparecido antes ni volvió después.
- Y el espejo defensivo, que es el que hace la herramienta presentable: <mark style="background: #FFB86CA6;">un implante o un dispositivo no autorizado se parece a cualquier otra MAC aleatoria</mark>, así que el equipo azul no puede detectar que «el mismo desconocido volvió once noches». Con reidentificación, sí.

# Por qué contar MAC es basura, y por qué se sigue publicando

Un teléfono moderno emite decenas de direcciones distintas por hora al sondear. <mark style="background: #FF5582A6;">Cualquier cifra de aforo basada en contar MAC sobreestima en un orden de magnitud</mark>, y es exactamente la cifra que acaba en el informe de un análisis de afluencia o en el apéndice de un pentest físico. El error no es sutil ni raro: es el comportamiento por defecto de todas las herramientas de captura, porque la dirección es el único identificador que traen de fábrica.

Corregirlo no es un refinamiento estadístico. Es la diferencia entre un número y un número mal.

# El estado del arte en 2026, y dónde está el hueco

La literatura ha avanzado mucho y el instrumental cero. Las familias de características, de más clásica a más reciente:

| Familia | Qué explota | Estado |
| --- | --- | --- |
| Huella de elementos de información | Qué IEs van, en qué orden y con qué valores; el `Vendor Specific` es el más distintivo | Clásico, y lo que cubre la nota del vault |
| Números de secuencia | Son incrementales por dispositivo y enlazan tramas a través del cambio de dirección | Clásico, degradado en implementaciones recientes |
| `UUID-E` de WPS | Único por dispositivo, independiente de la MAC | Clásico, cada vez menos presente |
| Temporización (IFAT) y RSSI | El patrón temporal del sondeo y la potencia recibida como señal débil pero acumulativa | Refinamiento, útil en combinación |
| **Máquinas de estado sobre tramas de gestión** | La *secuencia* de estados y sus tiempos, no el contenido de una trama | **Lo nuevo, y lo que nadie ha implementado** |

El trabajo que marca la frontera es **StateFi** (arXiv 2507.02478): modela el comportamiento de tramas de gestión de cada dispositivo como una máquina de estados finitos, que captura estructura de transición **y** temporización, y embebe esa máquina en un vector compacto para comparar por similitud. Reporta **94-97 % de acierto** en huella intra-red sobre cinco entornos de campus, y hasta **97 % de reidentificación bajo MAC aleatorizada** usando máquinas construidas solo con probes, sobre conjuntos públicos de más de un millón de tramas. Su argumento contra lo anterior es el que importa: las características basadas en contenido de probe **se degradan en entornos densos y bajo aleatorización agresiva**, que son justo las dos condiciones de un edificio de oficinas real.

Y ahí está el hueco del proyecto: <mark style="background: #8000E1A6;">todo esto son prototipos académicos sobre conjuntos de datos estáticos. No hay nada que corra en un sensor, en vivo, durante dos semanas, y produzca un informe</mark>.

# La honestidad que define el proyecto: medir la precisión propia

Cada paper reporta su exactitud sobre su conjunto de datos. En un edificio de verdad —300 dispositivos, canales saturados, dos plantas de solape— esos números no se transfieren, y presentarlos como propios es el error que convierte una herramienta interesante en un informe falso.

La diferencia de `revenant` es que **trae su protocolo de medición**: un puñado de dispositivos propios con direcciones conocidas, repartidos por el entorno durante el despliegue, hacen de verdad-terreno. Cada ejecución reporta precisión y exhaustividad **medidas en ese edificio**, no citadas de un artículo.

```
Despliegue · Sede Norte · 2026-12-14 → 2026-12-28
Verdad-terreno: 6 dispositivos sembrados, 1.412 tramas etiquetadas
  Precisión    0,91   (de 100 pares enlazados, 91 eran el mismo aparato)
  Exhaustividad 0,78   (de cada 100 reapariciones reales, detectó 78)
  Fusiones      4      (clústeres que mezclan dos dispositivos distintos)
  Fragmentación 1,9    (clústeres por dispositivo real; el ideal es 1,0)
Conclusión: el conteo de dispositivos distintos es fiable ±10 %;
            la afirmación "este aparato concreto volvió" exige revisión manual.
```

Ese bloque es el entregable que hace la herramienta usable en un informe. Sin él, cualquier cifra es indefendible en cuanto alguien pregunte.

# El presupuesto de privacidad, que aquí es un requisito de ingeniería

Rastrear dispositivos de personas en un edificio toca datos personales aunque no se sepa el nombre de nadie. El marco legal del vault está en [[03 - Arsenal, legalidad y detección del rastreo]], y las consecuencias de diseño son concretas y no negociables:

- **Identificadores derivados, nunca crudos**: las direcciones y las huellas se almacenan como hash con sal, y la sal se destruye al cerrar el engagement. El dato que sobrevive es el conteo, no el identificador.
- **Presupuesto de retención** explícito: los datos crudos de tramas se descartan en ventana corta; solo persisten las características agregadas.
- **La lista de redes guardadas no se toca.** Los probes dirigidos revelan los SSID a los que el dispositivo se ha conectado antes — es decir, su casa, su hotel, su empresa anterior. <mark style="background: #FF5582A6;">Ahí está la línea entre contar presencias y acosar a una persona</mark>, y el proyecto se queda de este lado por diseño, no por configuración.
- **Geovalla por RSSI**: lo que se recibe por debajo de un umbral se descarta, para no inventariar al vecindario desde la ventana del cliente.

# Alcance del proyecto

Un sensor pasivo y un canal de análisis:

- **Captura pasiva continua** en modo monitor, con salto de canal calibrado y descarte en el borde según el presupuesto de privacidad.
- **Extracción de características** de las cinco familias de arriba, incluida la construcción de la máquina de estados por dispositivo candidato.
- **Enlazado y agrupación** con confianza por clúster, no un sí/no.
- **Verdad-terreno y métricas**: los dispositivos sembrados, y el bloque de precisión medida.
- **Línea temporal de presencia** del edificio, con las clases que la hacen útil: permanente, laboral, esporádico, visitante único.
- **Informe doble**: el del operador (ventanas de baja ocupación, dispositivos permanentes) y el del defensor (dispositivos no autorizados recurrentes).

No se asocia a ninguna red, no transmite una trama, no deautentica a nadie.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Máquina de estados por dispositivo | La característica de 2025-26 y la que aguanta en entornos densos, que son los únicos que importan |
| Verdad-terreno sembrada y métricas medidas | Convierte la salida en algo defendible ante una pregunta. Sin esto, es una demo |
| Confianza por clúster | «Probablemente el mismo» y «el mismo» son afirmaciones distintas y el informe debe distinguirlas |
| Clasificación de patrón de presencia | Permanente / laboral / esporádico / único es la traducción del dato a la decisión operativa |
| Descarte en el borde | El presupuesto de privacidad implementado, no prometido: lo que no se guarda no se filtra |
| Detección de dispositivos recurrentes no autorizados | La salida que hace al equipo azul usuario de la herramienta |

# Funcionalidades secundarias

- **Degradación medida en el tiempo**: la precisión de la huella cae conforme los sistemas operativos aleatorizan también los IEs. Reportar la propia degradación entre despliegues es el dato que dice cuándo la técnica ha muerto.
- **Correlación con BLE**: muchos dispositivos emiten por los dos radios y las dos aleatorizaciones no están sincronizadas. Es la vía de enlace más barata que queda y casi nadie la usa.
- **Fusión multi-sensor**: dos Pi en plantas distintas permiten trayectoria además de presencia, y de paso reducen fragmentación.
- **Exportación a la base de datos del engagement** en el formato de [[02 - La base de datos del engagement]], para que la línea temporal entre en el informe con su procedencia.

# Casos de uso y actores

**Actores:**

- **Equipo de intrusión física autorizada**, que necesita la ventana real de baja ocupación.
- **Pentester Wi-Fi** en la fase de reconocimiento de [[00 - Metodología de un engagement Wi-Fi]].
- **Equipo azul**, que no tiene forma de detectar un dispositivo desconocido recurrente.
- **Responsable de seguridad física**, que descubre que su edificio publica su calendario laboral por radio.

**Casos de uso:**

- Fijar la ventana de intrusión con datos de dos semanas en vez de con la intuición del equipo.
- Identificar el dispositivo que no se va nunca, y con ello al administrador de guardia.
- Demostrarle al cliente que su recuento de aforo basado en MAC se equivoca en un factor de 20.
- Detectar que el mismo dispositivo desconocido aparece de madrugada tres noches por semana.

# Qué existe ya y dónde se queda corto

**Kismet** captura, clasifica y alerta, y es la base sobre la que todo el mundo construye — pero no reidentifica: te da las tramas y las direcciones, con la aleatorización intacta. **WiGLE** es una base de datos de geolocalización de BSSID, otro problema. `probequest` y los scripts de captura de probes se quedan en el volcado. **Nzyme** hace detección de dispositivos no autorizados desde el lado defensivo, y tampoco enlaza a través de la aleatorización. La analítica comercial de retail (Cisco Spaces y familia) cuenta direcciones, que es justamente el error que este proyecto existe para corregir.

Y el código de investigación es lo que suele ser: cuadernos sobre conjuntos públicos, sin captura en vivo, sin presupuesto de privacidad, sin verdad-terreno propia y sin informe. <mark style="background: #FFB8EBA6;">El hueco no es de algoritmo —el algoritmo está publicado— sino de ingeniería: convertirlo en un sensor que aguanta dos semanas y produce un entregable</mark>.

# Lo que la defensa de 2026 te va a romper

- **Aleatorización de elementos de información.** La contramedida propuesta es variar también los campos técnicos del probe, no solo la dirección. En cuanto se despliegue, las familias clásicas de características se caen y solo queda la temporal y la de máquina de estados — por eso el proyecto se construye sobre esta última y no sobre la huella de IEs.
- **6 GHz es un desierto de probes a propósito.** El estándar restringe el sondeo en la banda de 6 GHz; los clientes no van soltando probes a ciegas como en 2,4 GHz. <mark style="background: #FFB86CA6;">La banda más limpia es la más callada</mark>, y la cobertura del sensor se sostiene en 2,4 y 5 GHz, que es donde está el ruido.
- **MLO de Wi-Fi 7 multiplica las direcciones por diseño.** Un dispositivo con *Multi-Link Operation* mantiene direcciones por enlace: un aparato, varias MAC simultáneas y legítimas. El modelo tiene que tratarlo o inflará el recuento justo donde pretendía corregirlo. El contexto está en [[02 - MLO y la superficie de Wi-Fi 7]].
- **Tramas de gestión protegidas (PMF) y la deriva general al cifrado de gestión** reducen lo observable de la fase de asociación, que es la mitad de la máquina de estados completa.
- **El sensor es un hallazgo físico.** No transmite, pero es una caja con antenas en el vestíbulo de un cliente. Lo encuentra el de mantenimiento, no el WIPS. Eso se gestiona con autorización escrita y una etiqueta con un teléfono, no con sigilo.

# Por qué Python

Por la línea divisoria del catálogo, que el [[34 - Estándar de ingeniería del catálogo Python]] fija: <mark style="background: #ADCCFFA6;">aquí lo caro de escribir es la decisión, no el transporte</mark>. La captura es trivial —`tshark` vuelca a disco—; lo difícil es el embebido de la máquina de estados, la agrupación con confianza calibrada y la estadística de la verdad-terreno. Eso es `numpy`, `scikit-learn` y `scipy`, y en Go se construiría a mano sin ganar nada.

El contraargumento razonable es el rendimiento en vivo, y se resuelve separando: la captura escribe, el análisis consume en lotes. En un edificio no hace falta responder en milisegundos; hace falta no perder tramas, y de eso se encarga el anillo de captura, no Python.

# Arquitectura

```mermaid
flowchart TB
  RF["Radio en modo monitor<br/>salto de canal calibrado"] --> BORDE
  subgraph BORDE["Borde · lo que NO se guarda"]
    G1["Geovalla por RSSI"]
    G2["Hash con sal de identificadores"]
    G3["Descarte de probes dirigidos<br/>la lista de redes guardadas no se toca"]
  end
  BORDE --> RING["Anillo de captura<br/>lotes en disco"]
  RING --> EXT
  subgraph EXT["Extracción de características"]
    F1["Huella de IEs y su orden"]
    F2["Números de secuencia"]
    F3["IFAT · temporización"]
    F4["RSSI"]
    F5["Máquina de estados<br/>transiciones + tiempos"]
  end
  EXT --> NUC
  subgraph NUC["Núcleo puro · sin radio"]
    EMB["Embebido de la FSM<br/>vector compacto"]
    LINK["Enlazado de candidatos"]
    CLUS["Agrupación con confianza"]
    EMB --> LINK --> CLUS
  end
  GT["Dispositivos sembrados<br/>verdad-terreno"] --> MET["Precisión · exhaustividad<br/>fusiones · fragmentación"]
  CLUS --> MET
  CLUS --> TL["Línea temporal de presencia<br/>permanente · laboral · esporádico · único"]
  MET --> R1["Informe de operador<br/>ventanas de baja ocupación"]
  TL --> R1
  MET --> R2["Informe de defensor<br/>desconocidos recurrentes"]
  TL --> R2
```

La decisión estructural: **la verdad-terreno no es una fase de validación, es un camino permanente**. Cada informe lleva las métricas de su propio despliegue o no se emite.

# Stack de implementación (Python)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Captura | `tshark` a anillo de ficheros (`-b`) | Es C, no pierde tramas y rota solo. La captura no se escribe en Python | Scapy en modo sniff — pierde tramas bajo carga en un vestíbulo lleno |
| Lectura | `pyshark` para prototipar, `scapy` para el parseo fino de IEs | `pyshark` es cómodo y lento; para el orden exacto de los IEs hace falta el control de Scapy | Solo `pyshark` — no da el orden crudo de los elementos, que es media huella |
| Características | `numpy` + `pandas` | Vectorización obligada: dos semanas de tramas no se recorren con bucles | Bucles puros — el análisis tarda más que la captura |
| FSM y embebido | Implementación propia sobre `networkx` + vectorización propia | El embebido es la contribución; `networkx` solo da la estructura | Librería de *graph embedding* genérica — pesada y poco interpretable |
| Agrupación | `scikit-learn` (HDBSCAN) con calibración | HDBSCAN no exige fijar el número de clústeres, que es desconocido por definición | K-means — hay que decirle cuántos dispositivos hay, que es lo que se quiere averiguar |
| Métricas | `scipy.stats` + métricas propias de fusión y fragmentación | Precisión y exhaustividad no bastan: fusionar dos personas en un clúster es el error caro | Solo exactitud — oculta exactamente el error que importa |
| Persistencia | SQLite con esquema de retención y purga programada | El presupuesto de privacidad se implementa en el esquema, no en la buena voluntad | Ficheros sueltos — nadie purga un directorio |
| Informe | `jinja2` + `matplotlib` | La línea temporal **tiene** que verse; una tabla de presencias no la lee nadie | — |

# Plan de implementación por fases

1. **Núcleo y métricas (días 1-5).** Extracción de características y agrupación sobre un conjunto público etiquetado, con las métricas de fusión y fragmentación ya puestas. Sin radio.
2. **Máquina de estados (días 6-11).** Construcción, embebido y comparación, contrastado contra las cifras de StateFi en el mismo conjunto. Criterio: reproducir el orden de magnitud, no el número exacto.
3. **Sensor y borde (días 12-16).** Captura continua, salto de canal, geovalla, hash con sal y purga. Criterio: 72 h sin pérdida de tramas ni crecimiento ilimitado del disco.
4. **Verdad-terreno e informe (días 17+).** Dispositivos sembrados, métricas del despliegue, línea temporal y las dos salidas. Validación en un entorno real con permiso.

# Lista de materiales

> [!danger]+ Dos adaptadores Wi-Fi en una Pi 5 con fuente de 3 A no arrancan, y el fallo no se parece a un problema de corriente
> La documentación oficial es explícita: la Pi 5 limita el consumo **total** de periféricos USB a **1,6 A con una fuente de 5 V/5 A, y a 600 mA con una de 3 A**. Un adaptador en modo monitor pide del orden de medio amperio; dos, con las dos radios activas, no caben en 600 mA. El síntoma es desconexión intermitente del USB y tramas perdidas sin mensaje de error claro. `usb_max_current_enable=1` en `config.txt` **levanta el límite software pero no fabrica corriente**: con una fuente de 3 A sigue sin haberla. <mark style="background: #FF5582A6;">Fuente oficial de 5 V/5 A, o hub USB con alimentación propia. No es opcional</mark>.

| Pieza | Modelo | Precio | Por qué este |
| --- | --- | --- | --- |
| Placa | **Raspberry Pi 5, 2 GB** | ~60-70 $ | El análisis va por lotes desde disco, así que 2 GB sobran. Con la DRAM como está en diciembre de 2026, subir de ahí es tirar el presupuesto |
| Radio principal | **Netgear Nighthawk A9000** (MT7925U, Wi-Fi 7) | ~90-100 $ | El repositorio `morrownr/USB-WiFi` reporta que **pasa todas las pruebas de modo monitor** con el driver `mt7925u` del kernel, en 6.12 y 6.18. Necesita el paquete `firmware-mediatek`. <mark style="background: #FFB8EBA6;">Su inyección en 5 GHz está rota (cae a banda 0), y a este proyecto le da exactamente igual: es pasivo</mark> |
| Radio alternativa | **ALFA AWUS036ACM** (MT7612U) | ~35 $ | Driver `mt76` nativo, monitor e inyección probados durante años. La opción aburrida y fiable si no hace falta Wi-Fi 7 |
| Radio de 6 GHz | ALFA AWUS036AXML (MT7921AU) | ~55 $ | Solo si se quiere cubrir 6 GHz, sabiendo que allí casi no hay probes que capturar |
| Alimentación | **Fuente oficial 27 W USB-C (5 V/5 A)** | ~14 $ | Ver el aviso de arriba. Es la pieza que más fallos de «no sé por qué pierde tramas» causa |
| Hub | Hub USB 3.0 con alimentación externa | ~25 $ | Alternativa a lo anterior si se van a usar dos o tres radios |
| Almacenamiento | NVMe 256 GB + **M.2 HAT+** | 12 $ + ~25 $ | Dos semanas de captura rotada matan una microSD. El M.2 HAT+ da PCIe 2.0 x1 y hasta 3 A al módulo |
| Antenas | 2× omnidireccional 5-7 dBi, dual-band | ~20 $ | Las de fábrica valen; ganancia moderada y patrón amplio, que aquí interesa cobertura y no alcance |
| Opcional | GPS USB (u-blox 7/8) | ~15 $ | Para la geovalla y para fechar con hora disciplinada sin red |
| Opcional | UPS HAT con 18650 | ~30 $ | Para que un corte de luz no parta la serie temporal en dos despliegues |

**Total de referencia: ~130 $** con la ALFA y microSD, **~230 $** con A9000 y NVMe.

> [!warning]+ La radio interna de la Pi no sirve para esto
> El chip Infineon integrado (CYW43455) tiene modo monitor solo mediante los parches de *nexmon*, con cobertura parcial, sin soporte oficial y rompiéndose en cada actualización de kernel. Para un sensor que tiene que aguantar dos semanas, es una dependencia inaceptable. Radio USB con driver en el kernel, siempre.

# Cosas a tener en cuenta

- **Autorización escrita y alcance físico.** Un sensor pasivo en un espacio con personas necesita permiso explícito, y el permiso tiene que cubrir *qué se mide*, no solo *dónde se pone*. El marco está en [[03 - Arsenal, legalidad y detección del rastreo]].
- **El informe es información sensible de las personas, no solo del cliente.** El calendario laboral de un edificio es el calendario de la gente que trabaja en él. Se custodia, se entrega y se destruye con la disciplina del [[01 - Registro de operación a prueba de manipulación]].
- **La precisión caduca más rápido que el informe.** Cada versión de iOS y de Android cambia la aleatorización. Una medición de precisión tiene fecha o no vale.
- **Fusionar dos dispositivos es peor que no enlazar ninguno.** Un clúster que mezcla dos personas produce una conclusión falsa con aspecto de dato. Por eso la métrica de fusión va en el informe y no solo en los tests.
- **El salto de canal es una decisión, no un detalle.** Barrer los 13 canales de 2,4 GHz te hace perder el 92 % del tiempo en cada uno. Fijar uno o dos canales con el grueso del tráfico y aceptar la ceguera en el resto suele dar mejor resultado que barrer, y conviene medirlo en el entorno.

# Dónde se tuerce

- **Se reporta la cifra del paper.** El modo de fallo definitivo: 97 % en el README, 60 % en el edificio, y un informe que no sobrevive a la primera pregunta.
- **Se construye sobre la huella de IEs.** Es lo más fácil y lo que primero muere con la aleatorización mejorada. La máquina de estados es más cara de escribir y es la que queda.
- **Se tira de los probes dirigidos.** Dan muchísima señal y cruzan la línea: ahí están los SSID de las casas de los empleados. Pasar de «presencia» a «dónde vive esta persona» es un párrafo de código y un delito.
- **Se queda en el conteo de dispositivos.** Que es la mitad floja; el valor está en la recurrencia y la clasificación de patrón.
- **Se mete en vivo.** Querer clasificar en tiempo real convierte el proyecto en un problema de rendimiento en Python y mata el análisis, que es donde estaba el valor.

# Fuera de alcance

No transmite, no deautentica, no se asocia, no inyecta. No identifica personas ni cruza con ninguna fuente externa. No recoge la lista de redes guardadas de nadie. No hace geolocalización de BSSID (eso es [[02 - Geolocalizar un BSSID y a quien lo lleva encima]]). Cuenta presencias y reapariciones, publica su propia precisión y se detiene.

# El entregable

**Criterio de terminado.** Tras catorce días en un entorno real con permiso, produce una línea temporal de presencia que distingue las cuatro clases de patrón; sobre seis dispositivos sembrados, reporta precisión, exhaustividad, fusiones y fragmentación medidas en **ese** entorno; identifica correctamente al menos un dispositivo permanente y una ventana de baja ocupación verificables a mano; y el conteo de dispositivos distintos difiere del conteo ingenuo de MAC en al menos un orden de magnitud, con la diferencia explicada.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El factor de sobreconteo que corrige, medido contra la verdad-terreno</mark>. La forma de la cifra es «contar direcciones da 1.240 dispositivos en esta planta; los distintos son 61». Es un número que el cliente entiende en tres segundos y que invalida de un golpe su analítica de aforo.

**El laboratorio.** Una oficina o un espacio compartido con permiso, catorce días, y un conjunto de dispositivos sembrados que cubra los casos: un iPhone reciente, un Android reciente, un portátil Windows, un portátil Linux, un dispositivo con Wi-Fi 7 y MLO, y un dispositivo viejo sin aleatorización como control positivo. Los casos difíciles plantados: dos teléfonos del mismo modelo y versión (la pesadilla de la huella de IEs), un dispositivo que entra y sale cada hora, y una hora punta con solape de plantas.

**La demo.** Dos gráficas, una debajo de otra. Arriba, el conteo de MAC a lo largo de una semana: ruido que sube y baja sin forma. Abajo, el de dispositivos reidentificados: el horario laboral del edificio dibujado con nitidez, con el fin de semana vacío y una línea plana que no se va nunca. El README abre con la frase: *si tu informe cuenta direcciones MAC, su cifra de aforo se equivoca en un factor de veinte*.

# Conexiones en el vault

La teoría que operacionaliza es [[01 - Derrotar la aleatorización de MAC]], con [[00 - Qué revela un dispositivo sin conectarse a nada]] como marco y [[03 - Arsenal, legalidad y detección del rastreo]] como límite legal — que aquí es requisito de diseño y no advertencia. El encaje metodológico es [[00 - Metodología de un engagement Wi-Fi]] y [[01 - Wardriving y cartografía de RF]], del que este proyecto es la versión longitudinal; la salida se registra en [[02 - La base de datos del engagement]] y entra en el informe por [[06 - Checklist y entregables del informe]]. El contexto de MLO y las direcciones por enlace está en [[02 - MLO y la superficie de Wi-Fi 7]]. Comparte con el [[41 - Sensor de exposición física con inferencia en el borde]] el mismo presupuesto de privacidad y con el [[27 - Auditor de inferencia de pertenencia]] la disciplina de reportar la métrica honesta en vez de la ventaja inflada. El contrato de ingeniería del tramo está en el [[34 - Estándar de ingeniería del catálogo Python]].

> [!info]+ Fuentes
> - [*StateFi: Effectively Identifying Wi-Fi Devices through State Transitions*](https://arxiv.org/abs/2507.02478) (arXiv 2507.02478) — máquinas de estado sobre tramas de gestión: 94-97 % en huella intra-red en cinco entornos de campus y hasta 97 % de reidentificación bajo aleatorización con máquinas solo de probes, sobre más de un millón de tramas. Es un *preprint*: las cifras dependen del conjunto de datos, que es precisamente el motivo de que este proyecto mida la suya (consultado 2026-12-28).
> - [*Can Machine Learning Break Wi-Fi Privacy? A Study on MAC Address Randomization*](https://arxiv.org/html/2606.25788) — la combinación de características de IE, temporización (IFAT) y RSSI frente a la agrupación no supervisada.
> - [*Compact Probe Request Fingerprinting with Asymmetric Pairwise Boosting*](https://arxiv.org/pdf/2412.10548) — útil sobre todo como bibliografía del campo, de los ataques de temporización a los métodos de asociación.
> - Bravenec et al., [*Exploration of User Privacy in 802.11 Probe Requests with MAC Address Randomization Using Temporal Pattern Analysis*](https://arxiv.org/pdf/2206.10927) — números de secuencia incrementales y el `UUID-E` de WPS como identificadores residuales.
> - [`morrownr/USB-WiFi`](https://github.com/morrownr/USB-WiFi/issues/682) — las pruebas de modo monitor que respaldan la elección del A9000 (MT7925U) y el estado de la inyección en 5 GHz del MT7925.
> - Raspberry Pi, [*Raspberry Pi computer hardware*](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html) — el límite de 1,6 A de periféricos USB con fuente de 5 A y 600 mA con fuente de 3 A, y qué hace y qué no hace `usb_max_current_enable` (consultado 2026-12-28).
