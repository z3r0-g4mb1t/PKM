---
tags:
  - Proyectos
  - Go
  - Reversing
  - Tipo/Proyecto
Descripción: "Infiere la estructura de un protocolo binario propietario desde capturas y emite un dissector usable, cerrando el hueco entre los papers académicos y el arsenal del pentester"
Fecha de actualización: 2026-12-28
Nota previa: "[[06 - Cartógrafo de pivoting y alcanzabilidad]]"
Nota siguiente: "[[08 - Escáner de seguridad de servidores MCP]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4-5 semanas
Lenguaje: Go
---

**Nombre propuesto**: `protoforge`

Un protocolo binario propietario —el que habla un termostato con su nube, un cliente de trading con su bróker, una cámara con su NVR— es una caja negra sin RFC. Antes de fuzzearlo, interceptarlo o encontrarle un fallo, hay que entender su estructura, y hoy eso son horas mirando *hex dumps* en Wireshark buscando a ojo dónde está el campo de longitud y cuál es el checksum. <mark style="background: #FFB86CA6;">Ese trabajo manual es el peaje de entrada a todo lo demás</mark>, y es exactamente lo que el vault describe paso a paso en [[05 - Del hex dump a la estructura del protocolo]]. Este proyecto lo automatiza.

# El problema que resuelve

La inferencia de formato de protocolo lleva quince años resuelta en la academia y sin resolver en la práctica. Hay una línea de investigación sólida —Netzob, NEMESYS, NetPlier, DynPRE, y en 2026 media docena más— que reconstruye la sintaxis de un protocolo a partir de sus mensajes. El problema no es la teoría: es que <mark style="background: #ADCCFFA6;">esas herramientas son artefactos de paper —Python, mantenimiento irregular, pensadas para producir una métrica de precisión sobre un dataset, no para usarse en un engagement</mark>. El pentester que se topa con un protocolo desconocido acaba abriendo Wireshark y contando bytes.

El objetivo de `protoforge` no es mejorar el F1 de identificación de campos. Es <mark style="background: #8000E1A6;">producir el artefacto que un pentester usa **después** de entender el protocolo</mark>: un *dissector* que enchufas al proxy y un modelo que alimenta al fuzzer.

# Alcance del proyecto

Consume capturas (`pcap`/`pcapng`) de un protocolo desconocido y produce un **modelo estructural** del mensaje: fronteras de campo, tipo inferido de cada campo (longitud, tipo/discriminador TLV, offset, checksum, secuencia, texto, *padding*, constante) y la separación cabecera fija ↔ cuerpo variable. Dos motores que se complementan:

- **Inferencia pasiva** sobre el corpus: agrupamiento de mensajes por tipo, alineamiento de secuencias entre mensajes del mismo grupo, más heurísticas de estructura (entropía por *offset* para separar campos estables de variables, correlación entre un valor numérico y la longitud real del mensaje para cazar el campo de tamaño).
- **Verificación activa opcional**, en la línea de DynPRE: sondea el servicio con variaciones controladas de un mensaje conocido y observa la respuesta. Es la única forma de <mark style="background: #FFB8EBA6;">desambiguar lo que la captura pasiva no puede</mark>: un byte que siempre vale `0x04` puede ser una constante o un campo de longitud que casualmente coincidió en todo el corpus; solo cambiándolo y viendo si el servidor se queja lo sabes.

La salida no es un informe de métricas, sino un artefacto: una especificación **Kaitai Struct** y/o un *dissector* de Wireshark en Lua, listos para consumir por el resto del arsenal.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Detección del campo de longitud | Correlaciona cada campo numérico con el tamaño real del mensaje. Es el campo que más gobierna el parseo y el primero que hay que recalcular para fuzzear |
| Detección de checksum / CRC | El campo que varía de forma impredecible y cuya alteración rompe la respuesta del servidor. Sin identificarlo, cada paquete mutado se descarta y el fuzzing no avanza |
| Reconocimiento de TLV | Detecta el patrón tipo-longitud-valor y la multiplexación, que estructura la mayoría de protocolos binarios serios |
| Cabecera fija vs cuerpo variable | Separa lo que se repite en cada mensaje de lo que cambia por tipo — la base para clasificar mensajes |
| Inferencia de máquina de estados | El orden legal de los mensajes (handshake → datos → cierre), como hace NetPlier. Un fuzzer que no respeta el estado nunca pasa del primer mensaje |
| Exportación a Kaitai y a Lua | El resultado se abre en Wireshark y se reutiliza; no se queda en un JSON que nadie vuelve a mirar |
| Confianza por campo y por corpus | Cada inferencia dice en cuántas muestras se apoya. Un campo visto con tres ejemplos no es un hecho |

# Funcionalidades secundarias

- **Informe de diversidad del corpus**: cuántos tipos de mensaje distintos hay, cuántas muestras de cada uno, y qué *offsets* nunca han cambiado. Es el dato que dice si la inferencia vale algo o si hay que capturar más.
- **Recálculo automático de longitud y checksum** como librería reutilizable, que es lo que el harness de fuzzing necesita en cada mutación y lo que hace que el modelo valga para algo más que mirarlo.
- **Verdad-terreno integrada**: modo de autoevaluación contra protocolos documentados (DNS, Modbus, MQTT) para medir la precisión del motor sin fiarse de la intuición.
- **Diferencial entre versiones del protocolo**: dos corpus del mismo servicio capturados con meses de diferencia, y qué cambió en la estructura. Útil cuando el fabricante actualiza el firmware a mitad de engagement.
- **Anotación manual asistida**: el operador corrige un campo y el motor repropaga la consecuencia al resto del modelo. <mark style="background: #8000E1A6;">Asumir que el modelo sale casi correcto y que el humano lo remata es más honesto —y más útil— que perseguir la inferencia perfecta</mark>, que la literatura sigue sin conseguir.

# Casos de uso y actores

**Actores:**

- **Pentester de IoT o de producto**, el caso canónico: un dispositivo, su nube, y un protocolo sin documentar entre medias.
- **Investigador de vulnerabilidades** que necesita un harness de fuzzing y no tiene gramática que darle.
- **Analista de malware** frente al protocolo de C2 de una familia, que es el mismo problema con otro nombre.
- **Equipo de producto del cliente** (uso defensivo): comprobar qué revela su protocolo propietario a quien capture diez minutos de tráfico.

**Casos de uso:**

- Convertir cuatro horas de contar bytes en Wireshark en veinte minutos de revisar un modelo ya casi correcto.
- Producir la gramática que alimenta un fuzzer estructurado, con el recálculo de longitud y checksum resuelto.
- Abrir una captura nueva del mismo protocolo en Wireshark y verla descompuesta, en vez de como un bloque hexadecimal.
- Entender el orden legal de los mensajes antes de intentar saltarse un paso del handshake.

# Qué existe ya y dónde se queda corto

La genealogía académica es clara y conviene conocerla porque es de donde salen las heurísticas:

- **Netzob** (2012) introdujo el alineamiento de secuencias para inferir fronteras de campo alineando valores comunes entre mensajes.
- **NEMESYS** (WOOT 2018) trabaja la estructura intrínseca de cada mensaje individual con heurísticas sobre las características del dato.
- **NetPlier** (NDSS 2021) es el salto probabilístico: agrupa por tipo de mensaje, infiere formato **y** máquina de estados.
- **DynPRE** (NDSS 2024) abandona el análisis puramente pasivo e **interactúa con el servidor** para inferir dinámicamente, que es justo lo que la captura estática no puede resolver.
- **Y en 2026 la lista creció de golpe**: `MDIplier` (inferencia jerárquica capa a capa, que reporta superar a NetPlier, BinaryInferno, Netzob, FieldHunter y NEMESYS), `TransRE` (FSE 2026, transferencia de conocimiento sintáctico desde protocolos estandarizados), `SEMPRE` (análisis dinámico más un bucle de razonamiento recursivo con un LLM para detectar fronteras de sub-payload anidadas) y varios más de segmentación auto-supervisada.

La lista curada `techge/PRE-list` recoge decenas. Y el dato que importa: <mark style="background: #FF5582A6;">cinco trabajos nuevos en un año y el techo no se ha movido ni un milímetro</mark> — todos terminan en "campos identificados con tal exactitud", ninguno en un dissector que un operador enchufa al proxy. El hueco real no es un algoritmo mejor —los que hay bastan— sino una herramienta operativa, en un binario único, que produce el artefacto en vez de la métrica.

> [!important]+ El dato que define el alcance realista
> `TransRE`, presentándose como superior a cinco métodos del estado del arte, reporta un *perfection score* de **0,43** en identificación de campos sobre doce protocolos. Es decir: la mejor inferencia publicada acierta la estructura completa en menos de la mitad de los casos. <mark style="background: #FFB8EBA6;">Un proyecto que prometa un modelo correcto está prometiendo algo que la investigación no sabe hacer</mark>. La promesa honesta —y la que de verdad ahorra horas— es un modelo *casi* correcto, con la confianza de cada campo a la vista y una vía cómoda para que el operador lo corrija.

# Lo que la defensa de 2026 te va a romper

- **El corpus es el problema, no el algoritmo.** El dispositivo ya no habla con su NVR por la LAN: habla con la nube del fabricante por TLS con certificado fijado (*pinning*), y a menudo con mTLS. Conseguir diez minutos de tráfico en claro pasó de ser el paso cero a ser el proyecto entero. Si el protocolo viaja sobre TLS, primero hay que estar en medio del canal (el terreno de [[07 - Modificar el protocolo en vuelo]]); si además hay pinning, hay que tocar el cliente.
- **El cifrado a nivel de aplicación mata la inferencia estructural.** Cuando el *payload* va cifrado dentro de un sobre en claro, la entropía por *offset* —la heurística central del motor pasivo— devuelve ruido uniforme en todo el cuerpo. La herramienta debe **detectar ese caso y decirlo**: «el cuerpo tiene entropía de datos cifrados, la inferencia estructural no aplica» es un resultado útil; inventarse campos sobre ruido es peor que no hacer nada.
- **El sondeo activo puede tumbar el dispositivo, y eso sí se nota.** Mandar variaciones malformadas a un termostato es la vía más rápida a un *watchdog* que lo reinicia, y un dispositivo que se reinicia durante un engagement es un incidente con el cliente. Peor: muchos dispositivos reportan los reinicios y los errores de parseo a la nube del fabricante, así que el sondeo deja telemetría **fuera** del perímetro que auditas. La verificación activa es para tu laboratorio o para un objetivo explícitamente autorizado, con cadencia y con el dispositivo en una red aislada.
- **La atestación y el anti-tamper estrechan la ventana.** Un dispositivo con arranque verificado y atestación remota puede detectar que el cliente ha sido modificado, que es justo lo que hace falta para sortear el pinning.

# Por qué Go

Tres razones concretas. La primera es **`gopacket`**: leer `pcap`/`pcapng`, reensamblar flujos TCP y segmentar mensajes es la mitad del trabajo de ingesta, y en Go está resuelto y mantenido —ojo, el *fork* vivo es `gopacket/gopacket`, el `google/gopacket` original está muerto—.

La segunda es el perfil de cómputo: el agrupamiento de mensajes y el alineamiento de secuencias sobre un corpus de decenas de miles de mensajes es trabajo **vergonzosamente paralelizable** sobre datos inmutables, y una goroutine por grupo con `errgroup` lo reparte sin estructura adicional. La tercera es la de todo el tramo: un binario único que se ejecuta sobre un `pcap` en la máquina del operador, sin montar un entorno de investigación.

> [!warning]+ El coste honesto: la parte LLM y la estadística pesada
> Si el proyecto quisiera incorporar la línea de 2026 —razonamiento recursivo con un modelo para detectar anidamientos, o transferencia de conocimiento desde protocolos conocidos—, el ecosistema vive en Python. La decisión sensata es **dejar eso fuera del núcleo y exponer un formato de intercambio**: `protoforge` produce y consume un modelo estructural en JSON, y quien quiera meter un paso de LLM lo hace como herramienta aparte sobre ese formato. Forzar una dependencia de inferencia dentro del binario rompería la promesa del proyecto.

# Arquitectura

Sigue las cuatro etapas con las que la propia literatura de 2026 ordena el problema —agrupamiento, inferencia de formato, semántica de campo e inferencia de máquina de estados— y cada una es una función pura sobre el corpus. La ingesta y el sondeo son los únicos adaptadores sucios.

```mermaid
flowchart TB
  subgraph ING["Ingesta · adaptadores"]
    I1["pcap / pcapng<br/>gopacket + reensamblado TCP"]
    I2["Corpus de mensajes<br/>fichero plano o JSON"]
  end
  ING --> NUC
  subgraph NUC["Núcleo puro · 4 etapas, sin red"]
    E1["1 · Agrupamiento<br/>mensajes por tipo"]
    E2["2 · Inferencia de formato<br/>alineamiento + entropía por offset"]
    E3["3 · Semántica de campo<br/>longitud · checksum · TLV · secuencia · padding"]
    E4["4 · Máquina de estados<br/>orden legal de mensajes"]
    E1 --> E2 --> E3 --> E4
    CONF["Confianza por campo<br/>nº de muestras · diversidad"]
    E3 --- CONF
  end
  ENT{"¿Entropía de cifrado<br/>en el cuerpo?"}
  E2 --> ENT
  ENT -->|"sí"| STOP["Declarar: inferencia<br/>estructural no aplicable"]
  ENT -->|"no"| E3
  NUC --> MOD[("Modelo estructural<br/>JSON · formato de intercambio")]
  PROBE["Verificación activa opcional<br/>mutar 1 campo · observar respuesta"] -.desambigua.-> E3
  MOD --> G1["Kaitai Struct .ksy"]
  MOD --> G2["Dissector Lua<br/>Wireshark"]
  MOD --> G3["Librería de recálculo<br/>longitud + checksum"]
  G3 -.alimenta.-> FUZZ["Harness de fuzzing"]
  MOD <-.corrección manual.-> OP["Operador"]
```

El bloque que la versión anterior de esta nota no tenía y que es imprescindible: **la comprobación de entropía antes de inferir semántica**. Sin ella, el motor produce un modelo precioso y completamente inventado sobre un payload cifrado, y lo presenta con la misma confianza que uno real.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Lectura de capturas | `github.com/gopacket/gopacket` (+ `tcpassembly`) | `pcap`/`pcapng`, decodificación por capas y **reensamblado de flujos TCP**, que es imprescindible: un mensaje de aplicación no coincide con un segmento | `google/gopacket` — el repositorio original está archivado. Parsear `pcap` a mano — el reensamblado TCP es un proyecto en sí |
| Agrupamiento y alineamiento | Implementación propia sobre `[]byte` inmutables | El alineamiento de secuencias es un algoritmo corto y específico del dominio; depender de una librería genérica de bioinformática trae un modelo de datos ajeno | Portar Netzob — es Python y su valor está en las heurísticas, no en el código |
| Estadística | `gonum.org/v1/gonum/stat` | Entropía por *offset*, correlación entre campo numérico y longitud, y cuantiles para la confianza. En Go no hay `scipy` | Calcular a mano — la correlación se implementa mal con facilidad y aquí decide un veredicto |
| Paralelismo del corpus | `x/sync/errgroup` con `SetLimit` | Un grupo de mensajes por goroutine sobre datos inmutables: sin candados y con cancelación limpia | `sync.WaitGroup` a pelo — sin límite ni propagación de error |
| Checksums candidatos | `hash/crc32`, `hash/crc64`, `hash/adler32` (stdlib) + variantes propias | Probar la batería de CRC conocidos contra cada ventana del mensaje es fuerza bruta barata y resuelve el campo más molesto | Asumir CRC32 — la mitad de los protocolos propietarios usan una variante con polinomio o inicialización propios |
| Salida Kaitai | Generación de `.ksy` (YAML) con `gopkg.in/yaml.v3` | `.ksy` es el formato que abre Wireshark y del que Kaitai genera parsers en nueve lenguajes: **un artefacto, muchos consumidores** | Formato propio — vuelve a dejar el resultado en un JSON que nadie reabre |
| Salida Lua | Plantilla `text/template` sobre el modelo | El dissector de Wireshark es código generado, y una plantilla lo hace legible y auditable | Concatenar strings — ilegible y se rompe al primer campo anidado |
| Sondeo activo | `net` + `x/time/rate`, con parada ante error repetido | Mutar un campo y observar; con cadencia, y abortando si el servicio deja de responder —porque puede haberse reiniciado— | Barrido de mutaciones sin control — tumba el dispositivo y contamina el corpus |
| CLI | `spf13/cobra` | `infer`, `probe`, `export`, `diff`, `evaluate` | Flags a mano |

# Plan de implementación por fases

1. **Ingesta y corpus (días 1-5).** `pcap` con reensamblado TCP, segmentación en mensajes de aplicación, y el informe de diversidad del corpus. Criterio: sobre una captura de DNS, los mensajes salen correctamente delimitados.
2. **Agrupamiento y formato (días 6-12).** Etapas 1 y 2: agrupar por tipo, alineamiento, entropía por *offset*, y la **comprobación de cifrado** que corta el flujo cuando no hay estructura que inferir.
3. **Semántica de campo (días 13-20).** Longitud por correlación, batería de checksums, reconocimiento TLV, constantes y *padding*, cada uno con su confianza. Evaluado contra DNS y Modbus como verdad-terreno.
4. **Exportación a artefacto (días 21-26).** `.ksy` de Kaitai y dissector Lua, más la librería de recálculo. Es la fase que convierte el proyecto en lo que ninguna herramienta académica entrega.
5. **Estados, sondeo activo y corrección manual (días 27+).** Inferencia del orden legal de mensajes, verificación activa con cadencia, y la anotación asistida con repropagación.

# Cosas a tener en cuenta

> [!warning]+ La inferencia pasiva miente con confianza
> Un campo que es constante en todo tu corpus parece un *magic number*, pero puede ser un *flag* que nunca se activó en tu captura, o un campo de versión con un solo valor observado. <mark style="background: #FFB8EBA6;">La confianza del modelo depende por completo de la diversidad del tráfico que le des</mark>. La herramienta debe reportar el tamaño y la variedad del corpus junto a cada inferencia, y bajar la confianza cuando un campo se apoya en pocas muestras — nunca presentar una conjetura como un hecho.

- **El sondeo activo es tráfico y es ruido.** Cambiar bytes y ver cómo responde el servicio genera paquetes anómalos y puede tumbar un servicio frágil. Es una capacidad para tu propio laboratorio o para un objetivo explícitamente autorizado, con la cadencia bajo control; nunca el modo por defecto.
- **El cifrado corta el análisis en seco.** Si el protocolo viaja sobre TLS, primero hay que estar en medio del canal (el terreno de [[07 - Modificar el protocolo en vuelo]] y el MITM de red); si el cifrado es a nivel de aplicación sobre el propio *payload*, la inferencia estructural no ve nada útil y hay que atacar antes la capa cripto.
- **Longitud y checksum no son campos cualesquiera.** Son precisamente los que un fuzzer tiene que recalcular en cada mutación o el objetivo descarta el paquete antes de procesarlo. Por eso la salida del reconstructor tiene que poder alimentar directamente el harness de [[01 - Construir el corpus y el harness]] — es la razón de ser de todo el proyecto.
- **"Campo que varía" no es "campo importante".** La entropía te dice dónde está el cambio, no dónde está el interés. Un *timestamp* varía en cada mensaje y rara vez lleva a nada; un discriminador de tipo con tres valores posibles es la puerta a tres parseadores distintos. El modelo debe priorizar por rol inferido, no por variabilidad.
- **El reensamblado TCP no es opcional y es donde se cuela el primer bug.** Un mensaje de aplicación se parte entre segmentos, se reordena, o llegan dos en un mismo segmento. Segmentar «un paquete = un mensaje» produce un corpus basura que hace que todas las etapas posteriores infieran sobre ruido — y el síntoma aparece tres etapas más tarde, donde nadie lo busca.

# Dónde se tuerce

- **Se persigue el F1.** Es la deriva natural al leer la literatura: mejorar el algoritmo, publicar la métrica. Pero el hueco **no es el algoritmo**, y el proyecto que compite en precisión con `MDIplier` pierde y además no entrega nada. El artefacto es el producto.
- **La fase 4 nunca llega.** Las tres primeras fases son un reimplementador de NetPlier en Go, es decir, nada nuevo. Todo el valor diferencial está en el `.ksy` y el dissector, y el patrón de fracaso es pulir las heurísticas hasta que se acaba el tiempo. La exportación se empieza con la fase 3 a medias.
- **Se infiere sobre payload cifrado.** El fallo silencioso más caro: un modelo completo, confiado y falso. La comprobación de entropía es de la fase 2, no un apaño posterior.
- **Se añade el fuzzer.** «Ya que tengo la gramática y el recálculo…». Ahí empieza otro proyecto, y el harness de fuzzing del vault ya cubre ese terreno.

# Fuera de alcance

No es un fuzzer ni un proxy: produce el modelo que ambos consumen. No rompe cifrado ni hace MITM. Y no pretende certeza total sobre protocolos arbitrariamente complejos —los formatos con compresión o cifrado interno quedan fuera del primer alcance—; el objetivo es convertir horas de conteo manual de bytes en minutos de revisión de un modelo ya casi correcto. No incorpora inferencia por modelo de lenguaje en el núcleo: expone el formato de intercambio para que eso viva fuera.

# El entregable

**Criterio de terminado.** Tomando un protocolo binario conocido como verdad-terreno —DNS y Modbus sirven: están documentados pero la herramienta no los conoce—, reconstruye correctamente el campo de longitud, el discriminador de tipo y la estructura de cabecera sin información previa; el *dissector* Kaitai/Lua que genera abre y descompone bien una captura **nueva** del mismo protocolo dentro de Wireshark; y ante un corpus con el cuerpo cifrado, declara que la inferencia estructural no aplica en vez de inventarse campos.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El tiempo hasta tener un dissector funcional, frente al proceso manual</mark>, medido sobre un protocolo que el operador no conoce. La forma de la cifra es «de cuatro horas contando bytes en Wireshark a veinticinco minutos revisando y corrigiendo el modelo», con el proceso manual cronometrado sobre el mismo protocolo por alguien que no lo había visto. Es la única métrica que mide lo que el proyecto promete; el F1 mide lo que la academia ya hace mejor. La métrica de apoyo, la que un revisor técnico pedirá: precisión por **rol de campo** —longitud, checksum, discriminador— sobre la batería de protocolos documentados, porque esos tres son los que determinan si el modelo sirve para fuzzear.

**El laboratorio.** Un `docker compose` con servicios que hablan protocolos documentados —un servidor DNS, un esclavo Modbus, un broker MQTT— más un servicio propio con un protocolo binario inventado a propósito, cuya especificación se guarda sellada en el repo como verdad-terreno. Los casos difíciles van plantados: un mensaje que se parte entre segmentos TCP, dos mensajes en un mismo segmento, un campo constante que en realidad es un *flag* que nunca se activa, un CRC con polinomio propio, y una variante con el cuerpo cifrado.

**La demo.** El salto del hex dump al árbol, en treinta segundos: Wireshark mostrando un bloque hexadecimal opaco, se carga el dissector generado, y el mismo paquete aparece descompuesto en campos con nombre. El README abre con el problema: *la academia lleva quince años resolviendo esto y entregando métricas; lo que falta es el fichero que se enchufa a Wireshark*.

# Conexiones en el vault

El proceso manual que automatiza está en [[05 - Del hex dump a la estructura del protocolo]]; las estructuras que infiere, en [[00 - Anatomía de un protocolo binario]], [[01 - Datos de longitud variable]] y [[02 - El patrón TLV, multiplexación y fragmentación]]; el formato de salida, en [[06 - Identificación de estructuras con Kaitai Struct]]. La salida alimenta el fuzzing de [[01 - Construir el corpus y el harness]], y una vez se tiene la estructura, el terreno natural de caza son los [[09 - Conversión de codificaciones y parser differentials]]. El paso previo cuando el protocolo va cifrado es [[07 - Modificar el protocolo en vuelo]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Ye et al., [*NetPlier — Probabilistic Network Protocol Reverse Engineering from Message Traces*](https://www.ndss-symposium.org/wp-content/uploads/ndss2021_4A-5_24531_paper.pdf), NDSS 2021 — inferencia de formato y de máquina de estados (consultado 2026-08-04).
> - Luo et al., [*DynPRE — Protocol Reverse Engineering via Dynamic Inference*](https://fouzhe.github.io/publications/paper/NDSS24-DynPRE.pdf), NDSS 2024 — la inferencia activa por interacción con el servicio.
> - Kleber et al., [*NEMESYS — Network Message Syntax Reverse Engineering*](https://www.usenix.org/system/files/conference/woot18/woot18-paper-kleber.pdf), WOOT 2018 — heurísticas de estructura sobre el mensaje individual.
> - [*Scalable hierarchical protocol format inference via feature-heuristic message delimiter*](https://link.springer.com/article/10.1007/s10664-026-10814-6), Empirical Software Engineering, 2026 — `MDIplier` y su comparación frente a NetPlier, BinaryInferno, Netzob, FieldHunter y NEMESYS (consultado 2026-12-28).
> - [*Protocol Reverse Engineering via Deep Transfer Learning*](https://conf.researchr.org/details/fse-2026/fse-2026-research-papers/77/Protocol-Reverse-Engineering-via-Deep-Transfer-Learning), FSE 2026 — `TransRE` y el *perfection score* de 0,43 que fija el techo realista de la inferencia automática.
> - [*SEMPRE — Semantic-Aware Protocol Reverse Engineering*](https://arxiv.org/pdf/2610.31844) — el bucle de razonamiento recursivo con LLM para fronteras de sub-payload anidadas, y su propio aviso de que una pasada única y no restringida de un modelo no basta.
> - [`techge/PRE-list`](https://github.com/techge/PRE-list) — inventario curado de herramientas de *protocol reverse engineering*, útil para no reinventar heurísticas.
