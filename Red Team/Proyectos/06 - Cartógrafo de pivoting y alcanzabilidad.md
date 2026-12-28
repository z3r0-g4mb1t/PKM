---
tags:
  - Proyectos
  - Go
  - Pivoting
  - Pentesting/Movimiento-Lateral
  - Tipo/Proyecto
Descripción: "Descubre desde un punto de apoyo qué segmentos son alcanzables y traza el grafo de conectividad interna, convirtiendo el pivoting a ciegas en un mapa de rutas y cuellos de botella"
Fecha de actualización: 2026-12-28
Nota previa: "[[05 - Detector de señuelos defensivos en Active Directory]]"
Nota siguiente: "[[07 - Reconstructor de protocolos binarios]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4-5 semanas
Lenguaje: Go
---

**Nombre propuesto**: `reachmap`

Tienes un punto de apoyo en la DMZ y quince rutas posibles hacia dentro. ¿Cuáles llevan a algún sitio? Hoy eso se averigua a mano: montar un pivote con Ligolo-ng, lanzar un `nmap` a través del túnel, ver qué responde, montar el siguiente pivote, repetir. Es lento, es ruidoso, y —lo importante— <mark style="background: #FFB86CA6;">el mapa mental de la red interna vive solo en tu cabeza y en capturas de pantalla sueltas</mark>. Cuando el engagement termina, ese conocimiento se pierde.

BloodHound te da el grafo de *identidad* (quién puede sobre quién). Nadie te da el grafo de *red* (qué host alcanza a qué host, por qué puerto, a través de qué pivote). Este proyecto construye ese segundo grafo.

# El problema que resuelve

El pivoting moderno resolvió el transporte: Ligolo-ng monta un `TUN` y te deja usar herramientas nativas sin `proxychains`, y es excelente en eso. Lo que ninguna herramienta de pivoting hace es la **cartografía**: descubrir automáticamente, desde uno o varios puntos de apoyo, qué segmentos existen, cuáles son alcanzables desde dónde, y consolidarlo en un modelo consultable.

El resultado es que el pentester improvisa el movimiento lateral en lugar de planificarlo, repite escaneos que ya hizo porque no recuerda el resultado, y no sabe identificar el **cuello de botella**: ese host único a través del cual pasan todas las rutas hacia el segmento crítico, que es tanto la joya para el atacante como el punto de corte para el defensor.

# Alcance del proyecto

Un orquestador que se apoya en agentes ligeros desplegados en los hosts comprometidos y construye incrementalmente un grafo de alcanzabilidad. El transporte no se reinventa —se apoya en lo que ya existe— y el valor está en la capa de descubrimiento y modelado por encima.

**Descubrimiento de segmentos.** Desde cada agente, inventariar de forma pasiva antes que activa: interfaces y máscaras, tabla de rutas, caché ARP y vecinos, tabla de conexiones establecidas (`netstat`), servidores DNS y sufijos, entradas del fichero de hosts. <mark style="background: #ADCCFFA6;">La tabla de rutas y la caché ARP de un host ya te dicen qué redes conoce sin enviar un solo paquete de sondeo</mark>, y eso es oro en un entorno vigilado.

**Prueba de alcanzabilidad calibrada.** Cuando hay que sondear activamente, hacerlo con presupuesto: número de sondas, espaciado y orden configurables, priorizando los puertos que de verdad importan para el movimiento lateral (445, 3389, 5985, 22, 1433) antes que un barrido general.

**Consolidación en grafo.** Nodos que son hosts y segmentos; aristas que son "alcanza a, por el puerto X, a través del agente Y, con la identidad Z". Sobre ese grafo, las consultas que un pentester quiere y hoy no puede hacer:

```shell-session
$ reachmap query --reachable-from dmz-web01 --port 445
sql-cluster01   vía dmz-web01 → app-tier02 (2 saltos)
fileserver03    vía dmz-web01 → app-tier02 (2 saltos)

$ reachmap chokepoints
app-tier02   87% de las rutas al segmento 10.20.50.0/24 pasan por aquí
```

# Funcionalidades principales

| **Funcionalidad**                   | **Detalle**                                                           |
| ------------------------------- | ----------------------------------------------------------------- |
| Inventario pasivo primero       | Rutas, ARP, conexiones y DNS de cada agente antes de sondear nada |
| Sondeo con presupuesto          | Cadencia y volumen controlados; nunca un barrido a discreción     |
| Grafo incremental persistente   | El mapa se construye y sobrevive entre sesiones; reanudable       |
| Detección de cuellos de botella | Centralidad sobre el grafo para hallar el host de corte           |
| Deduplicación de escaneos       | No repetir lo ya sabido; el modelo recuerda qué se probó y cuándo |
| Procedencia de cada arista      | Verificada o inferida, desde qué agente, con qué identidad y cuándo |
| Exportación a Graphviz y JSON   | El mapa entra directo en el informe como figura de topología      |

# Funcionalidades secundarias

- **Generación del *runbook* de pivoting**: a partir del grafo, las órdenes concretas de Ligolo-ng para montar la cadena hasta un destino, con las rutas y la MTU que hacen falta. Es convertir el mapa en acción, que es lo que el operador quiere a las dos de la mañana.
- **Detección de colisión de rangos RFC1918** entre los segmentos descubiertos y la red del propio operador, antes de que el túnel se monte y el enrutado se rompa en silencio.
- **Sondeo de MTU por ruta**, porque un túnel que conecta y luego se cuelga con el primer paquete grande es el fallo más desmoralizante del pivoting y se diagnostica mal.
- **Diferencial entre pasadas**: qué cambió en la topología desde ayer — una regla de firewall nueva, un host que cayó, un segmento que apareció. En un engagement largo, el cliente está parcheando mientras trabajas.
- **Inventario y *teardown* de agentes**: qué se desplegó, dónde y cuándo, con retirada verificada. No es una funcionalidad secundaria por importancia, solo por orden de construcción.
- **Export hacia el informe como figura de topología** con el cuello de botella resaltado, que es la recomendación más accionable que un informe de red puede dar.

# Casos de uso y actores

**Actores:**

- **Pentester interno con un punto de apoyo en la DMZ**, el caso canónico.
- **Red teamer en ejercicio largo**, donde el grafo acumulado entre sesiones es la diferencia entre avanzar y repetir trabajo.
- **Equipo de dos o tres operadores** que necesitan compartir el mapa en vez de cada uno el suyo.
- **Arquitecto de red del cliente** (uso defensivo): recibir el grafo real de su segmentación, que casi nunca coincide con el diagrama de Visio.

**Casos de uso:**

- Decidir cuál de quince rutas posibles desde la DMZ lleva al segmento de bases de datos, sin probarlas todas.
- Identificar el host de corte para recomendarlo en el informe como la mitigación de mayor impacto.
- Reanudar un engagement tres semanas después sin repetir un solo escaneo ya hecho.
- Montar la cadena de pivotes hasta un destino concreto con las órdenes exactas, en vez de improvisarlas.

# Qué existe ya y dónde se queda corto

- **Ligolo-ng** resuelve el túnel y el enrutado con `TUN`, soporta doble pivote y sesiones concurrentes. Es la base de transporte ideal, pero su modelo de la red es la tabla de rutas que tú le configuras a mano: no descubre segmentos ni construye grafo.
- **BloodHound** es el precedente conceptual —grafo, cuellos de botella, consultas— pero sobre el plano de identidad. Su propia investigación empresarial demostró el valor de encontrar el nodo por el que pasan miles de caminos; este proyecto traslada esa idea al plano de red, donde no existe.
- Los **escáneres de red** (`nmap`, `masscan`) descubren hosts, pero no modelan alcanzabilidad multi-pivote ni consolidan resultados entre puntos de apoyo. Cada escaneo es una foto suelta.
- Las **herramientas de microsegmentación** del lado defensivo (Illumio, Zero Networks, Microperimeter de Palo Alto) construyen exactamente este grafo y lo hacen bien — pero desde dentro, con agentes autorizados en todos los hosts, y para el defensor. El atacante no tiene equivalente.

El hueco —cartografía de alcanzabilidad multi-pivote, incremental y consultable, construida desde fuera y con pocos puntos de apoyo— está genuinamente vacío.

# Lo que la defensa de 2026 te va a romper

> [!danger]+ El grafo host → host → puerto modela una red que está desapareciendo
> El modelo de la primera versión de esta nota asume que la alcanzabilidad es una propiedad de la topología: si A alcanza a B por el 445, lo alcanza siempre. En un entorno con **microsegmentación basada en identidad** eso deja de ser cierto. Las reglas se atan a la identidad de la carga de trabajo, a la cuenta de servicio, al rol del usuario y a la **postura del dispositivo**, y un broker ZTNA decide por sesión. <mark style="background: #FF5582A6;">La misma pareja de hosts es alcanzable para una identidad e inalcanzable para otra, y lo que era alcanzable a las 10:00 puede no serlo a las 14:00</mark>. La consecuencia de diseño es que la arista del grafo no es `(origen, destino, puerto)` sino `(origen, destino, puerto, **identidad**, instante)`, y cualquier consulta que omita las dos últimas dimensiones devuelve una respuesta que parece topología y es una foto caducada. Meter la identidad en el modelo de datos desde la fase 1 cuesta poco; añadirla después obliga a reescribir el grafo entero.

- **El descubrimiento activo este-oeste es el caso de uso canónico del NDR.** El tráfico lateral anómalo es, literalmente, lo que estos productos venden que detectan, y a diferencia del perímetro aquí no hay ruido de fondo de internet donde esconderse: un host de la DMZ que de pronto habla con cuarenta IPs internas no tiene explicación benigna. Es el motivo por el que el inventario pasivo no es una optimización sino el modo por defecto.
- **La velocidad juega en tu contra de forma nueva.** El argumento que los proveedores usan para automatizar la respuesta es que el movimiento lateral ocurre en menos de una hora; el corolario operativo es que la **contención automática** también. Un sondeo que dispara la correlación puede aislar tu punto de apoyo antes de que el grafo esté a medias, y perderlo es perder la cadena entera.
- **El agente en el host tiene el problema del proyecto 11 y del 01.** Un binario desplegado que lee tablas de rutas, caché ARP y conexiones establecidas es reconocimiento de host, y está catalogado como tal. No hay forma de hacerlo invisible; sí la hay de hacerlo **una sola vez y barato**, que es justo el argumento del inventario pasivo frente al sondeo repetido.
- **La política se mueve mientras trabajas.** El *policy drift* que los propios proveedores admiten como su problema principal es tu oportunidad y tu trampa a la vez: hay accesos obsoletos que siguen abiertos, y hay accesos que se cierran a mitad del engagement. El diferencial entre pasadas deja de ser un extra.

# Por qué Go

Es, junto con el 15, el proyecto más claramente Go del catálogo, y por el motivo más simple: **hay que desplegar un agente en un host ajeno**. Un binario estático de unos pocos megabytes, cross-compilado desde el portátil para `windows/amd64` o `linux/arm64` según toque, sin runtime ni dependencias, es la única forma de que el agente exista. Con Python no hay proyecto.

El segundo motivo es la forma del trabajo del orquestador: decenas de comprobaciones de alcanzabilidad en vuelo, a través de varios pivotes, con presupuesto de ruido, cancelables, y un modelo compartido que se actualiza concurrentemente. `errgroup` con límite, `x/time/rate` por pivote y un `sync.RWMutex` sobre el grafo es exactamente eso. Y el tercero es el ecosistema: Ligolo-ng, sobre el que se apoya el transporte, también es Go, así que integrarse con él es natural.

# Arquitectura

La separación que gobierna el diseño es **recolección sucia / grafo puro**. El agente recoge, el orquestador consolida, y el análisis del grafo —caminos, centralidad, cuellos de botella— es una función sobre un grafo cargado desde disco. Eso permite desarrollar y probar toda la parte interesante contra topologías sintéticas, sin red ni laboratorio.

```mermaid
flowchart TB
  subgraph hosts["Hosts comprometidos"]
    AG1["Agente · DMZ<br/>inventario pasivo"]
    AG2["Agente · app-tier"]
  end
  AG1 & AG2 -->|"Ligolo-ng · transporte"| ORQ
  subgraph ORQ["Orquestador"]
    REC["Recolector<br/>rutas · ARP · netstat · DNS"]
    PROB["Sondeador calibrado<br/>rate limit por pivote"]
    CONS["Consolidador<br/>dedupe · procedencia"]
    REC --> CONS
    PROB --> CONS
  end
  CONS --> ST[("Grafo persistente<br/>aristas con identidad e instante")]
  ST --> NUC
  subgraph NUC["Análisis puro · sin red"]
    Q1["Caminos<br/>reachable-from"]
    Q2["Centralidad<br/>gonum/graph/network"]
    Q3["Cuellos de botella"]
    Q4["Diff entre pasadas"]
    Q5["Colisión RFC1918 · MTU"]
  end
  NUC --> OUT1["Consultas CLI"]
  NUC --> OUT2["DOT / Graphviz<br/>figura del informe"]
  NUC --> OUT3["Runbook de pivoting<br/>órdenes de Ligolo-ng"]
  INV[("Inventario de agentes<br/>desplegado · retirado")] -.teardown.-> hosts
```

La arista del grafo lleva cuatro atributos no negociables: **cómo se supo** (pasivo o sondeo), **desde dónde**, **con qué identidad** y **cuándo**. Sin los cuatro, el grafo no distingue un hecho verificado de una inferencia caducada, y esa confusión es la que convierte un mapa en una conjetura con aspecto de dato.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Transporte | Ligolo-ng (no se reimplementa) | Resuelve `TUN`, doble pivote y sesiones concurrentes, y está mantenido. El proyecto es la capa de arriba | Túnel propio — un proyecto entero, y peor que el que ya existe |
| Rutas y vecinos en Linux | `github.com/vishvananda/netlink` | Netlink da rutas, vecinos e interfaces sin ejecutar binarios del sistema, que es lo que un EDR observa | Ejecutar `ip route` / `arp -a` y parsear — crea procesos hijo, que es la señal más barata de detectar |
| Rutas y vecinos en Windows | `iphlpapi` vía `golang.org/x/sys/windows` | `GetIpForwardTable2` y `GetIpNetTable2` dan lo mismo por API, sin lanzar `netstat.exe` | `netlink` — es solo Linux; asumirlo deja el agente sin la mitad del parque |
| Grafo y centralidad | `gonum.org/v1/gonum/graph` + `graph/network` | Caminos y **betweenness centrality** ya implementados y probados; el cuello de botella es exactamente esa métrica | Grafo propio con BFS a mano — funciona para caminos y no para centralidad, que es el análisis diferencial |
| Salida de grafo | `gonum.org/v1/gonum/graph/encoding/dot` | DOT lo renderiza cualquiera y entra directo en el informe | Imagen generada por la herramienta — no se reaprovecha ni se reestiliza |
| Sondeo | `net.DialTimeout` + `errgroup.SetLimit` + `x/time/rate` por pivote | Un limitador **por pivote**, no global: cada punto de apoyo tiene su propio presupuesto de ruido | Un límite global — reparte mal y sobrecarga el pivote más frágil |
| Direcciones | `net/netip` + `go4.org/netipx` | Detectar colisión de rangos RFC1918 entre segmentos es intersección de conjuntos de prefijos | Comparar strings de CIDR — falla con representaciones equivalentes |
| Estado | `modernc.org/sqlite` | El grafo sobrevive entre sesiones y se consulta por rango temporal; puro-Go mantiene el binario único | Fichero JSON — se corrompe con una sesión interrumpida y no soporta consultas |
| Agente | Binario mínimo, `CGO_ENABLED=0`, `-trimpath -ldflags="-s -w"` | Es un artefacto que se deja en un host ajeno: cuanto menos lleve y menos diga de ti, mejor. Ver [[02 - OPSEC del binario Go]] | Agente con dependencias o sin `-trimpath` — lleva tu ruta de compilación dentro |
| Trazas | `log/slog` JSON | El grafo es evidencia y el sondeo es actividad que hay que poder justificar | `fmt.Printf` |

# Plan de implementación por fases

1. **Modelo de grafo y análisis puro (días 1-6).** El grafo con sus cuatro atributos de procedencia, caminos, centralidad y cuellos de botella sobre `gonum`, probado contra topologías sintéticas de tres y cinco segmentos. Sin red, sin agentes. Al final de esta fase, `chokepoints` ya funciona sobre un grafo cargado de un fichero.
2. **Agente de inventario pasivo (días 7-13).** Lectura de rutas, vecinos, conexiones y DNS por API nativa en Linux y Windows, sin crear procesos hijo. Criterio: inventariar un host sin que aparezca un solo proceso nuevo en la telemetría.
3. **Orquestador y consolidación (días 14-20).** Transporte sobre Ligolo-ng, deduplicación, grafo incremental persistente y el inventario de agentes con su *teardown*.
4. **Sondeo calibrado (días 21-26).** Alcanzabilidad activa con presupuesto por pivote, orden de puertos por utilidad, y la distinción explícita entre arista verificada e inferida.
5. **Runbook, MTU, diff y entregable (días 27+).** Generación de las órdenes de Ligolo-ng, sondeo de MTU por ruta, diferencial entre pasadas y la figura del informe.

# Cosas a tener en cuenta

> [!warning]+ El descubrimiento activo es el momento más ruidoso de un engagement
> Un barrido de puertos a través de un pivote enciende IDS, NetFlow y correlación de conexiones anómalas. <mark style="background: #FF5582A6;">La herramienta tiene que hacer del sigilo un parámetro de primera clase, no una opción escondida</mark>: por defecto, pasivo; el sondeo activo, explícito, calibrado y registrado. Un cartógrafo que barre a discreción es un generador de alertas con grafo bonito.

- **El grafo es tan sensible como el registro de operación.** Es el plano de la red interna del cliente; cifrado en reposo y destrucción tras la retención, igual que en el proyecto 01.
- **Gestión de agentes = disciplina de limpieza.** Cada agente desplegado es un artefacto en un host del cliente que hay que retirar. La herramienta debe llevar la cuenta de qué desplegó y dónde, y tener un teardown fiable — un agente olvidado es un hallazgo del equipo azul con tu nombre.
- **Cuidado con inferir alcanzabilidad de más.** Que A vea a B y B vea a C no implica que A alcance a C: puede haber un firewall con estado o segmentación L3 en medio. El grafo debe distinguir "alcanzabilidad **verificada** salto a salto" de "alcanzabilidad **inferida**", y no vender la segunda como la primera.
- **La caché ARP miente por diseño.** Es información volátil y a veces envenenada. Úsala como pista de descubrimiento, no como verdad de topología.
- **Un puerto cerrado no es un host ausente, y un timeout no es un puerto cerrado.** Los tres estados —abierto, cerrado con `RST`, filtrado sin respuesta— significan cosas distintas para la topología: un `RST` dice que hay host y que el camino L3 funciona; un timeout no distingue entre firewall, host caído y segmento inexistente. Colapsarlos en «no alcanzable» tira la mitad de la información del sondeo.

# Dónde se tuerce

- **Se empieza por los agentes.** Es lo tangible y es la fase 2 por una razón: sin el modelo de grafo y el análisis de centralidad ya resueltos, lo que sale es un recolector de `netstat` distribuido, que no es el proyecto.
- **El sondeo activo se convierte en el producto.** La rama fácil: ya que hay transporte y agentes, un escáner. Ahí compite con `nmap` y pierde. El producto es el grafo y su procedencia.
- **Se deriva hacia un C2.** Agentes, orquestador y *tasking* son tres cuartas partes de un framework de post-explotación, y la tentación de cerrar el círculo es fuerte. Ahí el perfil de riesgo del proyecto cambia por completo y el `lowprofile` (15) ya cubre ese terreno con disciplina propia.
- **El *teardown* se deja para el final.** Y entonces no se hace. El inventario de agentes desplegados es parte de la fase 3, no un apaño posterior.

# Fuera de alcance

No reimplementa el túnel: se apoya en Ligolo-ng o equivalente para el transporte. No explota nada: mapea. Y no es un C2 — la gestión de agentes es la mínima para la cartografía, no un framework de post-explotación. Tampoco modela la política de microsegmentación del cliente: observa su efecto, no lee sus reglas.

# El entregable

**Criterio de terminado.** En un laboratorio de tres segmentos con doble pivote, la herramienta descubre la topología partiendo solo del punto de apoyo en la DMZ y **sin un solo paquete de sondeo** en la primera pasada; identifica correctamente el host de corte hacia el segmento interno; distingue en el grafo cada arista verificada de cada arista inferida; y produce un diagrama de topología listo para el informe más el *runbook* de Ligolo-ng que monta la cadena hasta el objetivo.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Qué fracción de la topología se descubre sin enviar un paquete de sondeo</mark>, medida sobre el laboratorio: de los N enlaces del grafo real, cuántos salen solo de tablas de rutas, caché ARP y conexiones establecidas. La forma de la cifra es «el 60 % del grafo, con cero sondas» — y es exactamente el argumento del inventario pasivo. La métrica de apoyo: número de sondas necesarias para completar el resto, frente a las que gasta un `nmap` a través del túnel para el mismo resultado.

**El laboratorio.** `docker compose` o máquinas virtuales con tres segmentos, un host de corte único hacia el segmento interno, y los casos difíciles plantados: dos segmentos con rangos RFC1918 que colisionan entre sí, un túnel con MTU reducida que rompe con paquetes grandes, un firewall con estado que permite A→B y no B→A, y un par de hosts cuya alcanzabilidad depende de la identidad con la que se conecta.

**La demo.** El cuello de botella, en treinta segundos: el grafo de tres segmentos con un nodo resaltado y la frase *«el 87 % de las rutas al segmento de bases de datos pasan por aquí»*. Vale a la vez como hallazgo ofensivo y como la recomendación de mitigación de mayor impacto del informe — y esa doble lectura es lo que hace presentable el proyecto. El README abre con el problema: *tienes quince rutas posibles hacia dentro y ninguna forma de saber cuáles llevan a algún sitio*.

# Conexiones en el vault

Los fundamentos de red que hacen posible el descubrimiento pasivo están en [[01 - Fundamentos de red del pivoting]]; el transporte sobre el que se construye, en [[13 - Pivoting moderno con Ligolo-ng]]. La cara de detección —qué enciende el sondeo activo— vive en [[21 - Detección y evasión de túneles]], y el resto del arsenal de la fase, en [[22 - Arsenal de herramientas de pivoting]]. La disciplina de fabricar la ventana de menor vigilancia para el sondeo ruidoso está en [[04 - Explotar y crear circunstancias]].

El grafo que produce es una de las tres fuentes del [[14 - Orquestador de operación]], junto al [[00 - Guardián de alcance para engagements]] y al [[01 - Registro de operación a prueba de manipulación]]. La huella del agente desplegado se rige por [[02 - OPSEC del binario Go]], y el contrato de ingeniería del tramo, por el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Nicolas Chatelain, [Ligolo-ng](https://github.com/nicocha30/ligolo-ng) — modelo de transporte `TUN` y pivoting multi-hop sobre el que se apoya el proyecto (consultado 2026-08-04).
> - SpecterOps, [documentación de pathfinding de BloodHound](https://bloodhound.specterops.io/analyze-data/explore/search) — el precedente de grafo y cuellos de botella en el plano de identidad.
> - IBM, [*Microsegmentation and lateral movement*](https://www.ibm.com/think/insights/microsegmentation-lateral-movement) — el modelo de contención este-oeste y el papel del NDR sobre los segmentos que fugan (consultado 2026-12-28). Buena parte de la literatura de microsegmentación es material de proveedor y conviene leerla como posicionamiento: lo aprovechable aquí es **qué miran**, no sus cifras de eficacia.
> - `gonum/graph/network`, [documentación del paquete](https://pkg.go.dev/gonum.org/v1/gonum/graph/network) — *betweenness centrality*, que es la métrica exacta del cuello de botella.

> [!info]+ Los dos problemas que el cartógrafo tiene que modelar
> Una cadena de varios saltos falla por dos cosas que no se ven en el grafo: los **rangos RFC1918 que colisionan** entre redes del cliente (y con la VPN propia), que obligan a *policy routing* o a un SOCKS por cadena, y la **MTU**, que hace que el túnel conecte y luego se cuelgue con el primer paquete grande. Ambos están desarrollados en [[18 - Encadenar pivots - doble salto y rutas múltiples]] y [[19 - MTU, MSS y el rendimiento real de un túnel]], junto con el formato de *runbook* que este proyecto debería generar.
