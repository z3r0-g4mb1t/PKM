---
tags:
  - Proyectos
  - Go
  - C2
  - Evasion
  - Tipo/Proyecto
Descripción: "Un implante C2 para engagements autorizados cuya característica diferenciadora es que mide su propia huella y reporta su detectabilidad, en vez de afirmar su OPSEC por fe"
Fecha de actualización: 2026-12-28
Nota previa: "[[14 - Orquestador de operación]]"
Nota siguiente: "[[16 - Explotador unificado de inyección SQL y NoSQL]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 6-8 semanas
Lenguaje: Go
---

**Nombre propuesto**: `lowprofile`

El área de Desarrollo ofensivo ya construyó un RAT en Go ([[02 - Implante, admin y endurecer el RAT]]). Este proyecto no construye otro C2 —los hay excelentes y *open source*: Sliver, Mythic, Havoc— sino que responde la pregunta que decide si un implante sobrevive a un engagement contra un cliente con EDR maduro: <mark style="background: #FFB86CA6;">¿cuál es tu huella, y cómo sabes que es baja?</mark>. La OPSEC de un implante se suele afirmar por fe —"uso *jitter*, voy por HTTPS"— y `lowprofile` la convierte en una propiedad **medida**.

Antes de nada: esto es una herramienta para engagements **autorizados**, sin capacidades destructivas, y su contribución es la observabilidad de la propia huella, no más potencia ofensiva.

# El problema que resuelve

Un implante deja huella en dos planos. En la **red**: cómo se ve su tráfico —su `JA4`, su perfil temporal, la regularidad de su *beacon*—. En el **sistema**: qué de su comportamiento ven los sensores del host, y qué revela el propio binario de sí mismo. El operador suele diseñar su OPSEC a ciegas: añade *jitter*, cifra el canal y da por hecho que con eso basta. Pero <mark style="background: #ADCCFFA6;">un *beacon* con *jitter* "aleatorio" que resulta estadísticamente regular se detecta igual</mark> —el `mirror` (02) lo caza por la periodicidad—, y un canal cifrado con un `JA4` que grita "esto no es un navegador" se marca solo. <mark style="background: #8000E1A6;">La OPSEC afirmada no es OPSEC medida</mark>, y esa diferencia es la que quema implantes.

# El cambio de método: medirse contra un detector real, no contra la propia estadística

Es la corrección central al planteamiento original. «Mi *jitter* pasa un test de periodicidad» es una afirmación sobre tu propio código; no dice nada sobre lo que haría el detector del cliente. <mark style="background: #FF5582A6;">La auto-auditoría honesta consiste en pasar el tráfico propio por un detector de *beaconing* real y reportar la puntuación que obtiene</mark>, no en comprobar que tu generador de números aleatorios es aleatorio.

Eso cambia el diseño en una dirección concreta: el banco de pruebas deja de ser una suite de tests estadísticos propios y pasa a ser un **laboratorio con detección real** —un Zeek con un analizador de *beaconing* encima— contra el que el implante se mide y del que extrae una cifra. Y como el detector es de código abierto y está en el laboratorio, el bucle es rápido: cambias el perfil, vuelves a medir, ves si la puntuación baja.

El mismo principio en el plano de host: la pregunta no es «¿he desenganchado `ntdll`?», sino **qué extrae de mi binario una herramienta de análisis real**. Correr `GoReSym` y `go version -m` contra tu propio implante y contar cuántos símbolos, rutas de compilación y dependencias quedan expuestos es una medición; «he usado `-ldflags="-s -w"`» es una creencia.

# Alcance del proyecto

Un implante C2 mínimo en Go para engagements autorizados, cuya característica diferenciadora es que **instrumenta y mide su propia huella**. No es un framework completo: es un *beacon* con el bucle de retroalimentación de la detección incorporado. Propiedades de diseño:

- **Canal sobre protocolo de capa de aplicación legítimo** (HTTPS o DoH), cifrado.
- **Beacon con *jitter* cuya distribución se valida** contra un detector real, no contra un test propio.
- **Perfil de tráfico configurable** —tamaño, cadencia, forma—, en la línea del concepto de *malleable profile*.
- **Determinación del régimen de observación**: ¿hay inspección TLS en el camino? ¿el host está en régimen WESP o clásico? Sin esa respuesta, las dos mediciones de abajo se interpretan mal.
- **Auto-auditoría en los dos planos.** En red, contra el motor del `mirror` (02) y contra el detector de *beaconing* del laboratorio. En host, contra lo que vería un `blindspot` (11) y contra las herramientas que analizan binarios de Go. <mark style="background: #FF5582A6;">Reporta su propia detectabilidad</mark>, que es la característica que ningún C2 trae de serie.
- **Teardown fiable**: se retira sin dejar artefactos y lleva la cuenta de lo que tocó.
- **Sin capacidades destructivas**: es un canal de control y un banco de pruebas de OPSEC, no un arma.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Canal cifrado sobre HTTPS/DoH | Se mezcla con tráfico que el perímetro ya deja salir |
| *Jitter* medido contra un detector real | Evita la periodicidad que delata a un *beacon* ingenuo, y lo **demuestra** |
| Auto-auditoría de `JA4` y *timing* | El implante se mira al espejo del `mirror` (02) y reporta si se distingue |
| Auto-auditoría del propio binario | Cuántos símbolos, rutas y dependencias extrae de ti una herramienta de análisis de Go |
| Detección del régimen de observación | Inspección TLS y régimen de sensor; sin eso, las métricas no son interpretables |
| Informe de detectabilidad propia | Convierte la OPSEC de fe en dato: "esto es lo que de mí se ve, y con qué puntuación" |
| Teardown con inventario | Cada artefacto desplegado se registra y se retira; nada olvidado |
| Sin destrucción, por diseño | La frontera que lo hace una herramienta de engagement y no otra cosa |

# Funcionalidades secundarias

- **Modo «deliberadamente visible»**: perfil que hace al implante identificable como el pentester autorizado, con un marcador acordado. En un ejercicio no evasivo es la configuración correcta, y además alimenta el deconflicting del `overwatch` (14).
- **Presupuesto de huella**: un techo configurable de acciones ruidosas por hora, con el implante negándose a superarlo. Es trasladar al C2 la disciplina de cadencia del resto del catálogo.
- **Diferencial de huella entre versiones**: qué cambió en la puntuación de detectabilidad entre dos compilaciones. Es lo que convierte la OPSEC en una métrica que se puede mejorar iterativamente en vez de en una opinión.
- **Export de la verdad-terreno al equipo azul**: el implante sabe exactamente qué hizo y cuándo; eso es un conjunto de etiquetas perfecto para que el SOC afine sus reglas. Es el doble uso más limpio del catálogo.
- **Comprobación de coherencia del perfil**: si el perfil dice «navegador Chrome» pero el proceso que emite es un binario sin interfaz, la incoherencia es la detección. Avisar de esa contradicción antes de desplegar.

# Casos de uso y actores

**Actores:**

- **Red teamer en ejercicio autorizado contra un cliente con EDR maduro**, el caso canónico.
- **Ingeniero de detección del cliente**, que recibe verdad-terreno etiquetada para validar sus reglas.
- **Equipo purple**, donde el implante es a la vez el estímulo y el instrumento de medida.
- **Desarrollador de tooling ofensivo**, que necesita un banco de pruebas para medir el efecto real de una decisión de OPSEC.

**Casos de uso:**

- Saber antes de desplegar que el perfil de *beacon* elegido obtiene una puntuación alta en un detector real, y corregirlo.
- Comprobar que el binario compilado sigue revelando la ruta de compilación pese a los flags, porque alguien olvidó `-trimpath`.
- Medir si el canal está siendo inspeccionado por TLS, y en consecuencia si el `JA4` propio importa o no.
- Entregar al SOC el listado exacto de lo que el implante hizo, para que midan su propia tasa de detección.

# Qué existe ya y dónde se queda corto

**Sliver** (Bishop Fox), **Mythic** y **Havoc** son C2 *open source* maduros, con perfiles de tráfico y múltiples transportes; el RAT del vault (nota 13) es la base didáctica en Go; y el concepto de *malleable profile* de Cobalt Strike es el precedente de moldear el tráfico. Todos permiten configurar la OPSEC. <mark style="background: #FFB8EBA6;">Lo que ninguno hace de serie es medir su propia huella y reportar su detectabilidad</mark>: en esos frameworks la OPSEC es un conjunto de opciones que el operador ajusta por criterio y esperanza. `lowprofile` cierra el bucle midiendo el resultado —un C2 que se auto-audita—. La contribución no es más capacidad ofensiva, sino observabilidad de la huella, que sirve por igual al operador (saber si le ven) y al equipo azul (un banco de pruebas de detección con la verdad-terreno del propio implante).

# Lo que la defensa de 2026 te va a romper

> [!danger]+ En el plano de host, el binario de Go **es** la firma — y eso no se arregla con flags
> Es la objeción más seria al proyecto y hay que ponerla delante. Un binario de Go lleva `gopclntab`, información de compilación legible con `go version -m`, y una estructura de *runtime* que `GoReSym` reconstruye incluso tras eliminar la tabla de símbolos. Es grande, es estático, y su mera presencia en una estación corporativa es anómala. Los binarios de Sliver están, además, profusamente firmados por los productos de detección precisamente por ser Go. <mark style="background: #FF5582A6;">`-ldflags="-s -w"` elimina la tabla de símbolos y **no** elimina `gopclntab`</mark>; `-trimpath` quita tu ruta de compilación y no quita nada más. Afirmar OPSEC de binario por haber pasado dos flags es exactamente el tipo de creencia que este proyecto existe para desmontar.
>
> La resolución honesta —y la que hace al proyecto mejor, no peor— es **medir eso también**: correr las herramientas de análisis contra el propio implante y publicar la cifra. Si tu método consigue bajar la puntuación partiendo de un binario de Go, que es el peor punto de partida posible, el método vale. El detalle de cada técnica está en [[02 - OPSEC del binario Go]], y este proyecto es su banco de pruebas.

- **La inspección TLS decide si tu `JA4` importa.** En una red corporativa con interceptación, el `JA4` que ve el defensor es el del proxy, no el tuyo, y la señal se desplaza al plano HTTP —`JA4H`, cabeceras, orden— y al comportamiento. Al revés: en un camino sin interceptar, el `JA4` del `crypto/tls` de Go clasifica el tráfico como herramienta ofensiva de inmediato, y la única salida es `utls` imitando un perfil de navegador. <mark style="background: #8000E1A6;">Son dos estrategias opuestas y la correcta depende de un dato que hay que medir, no suponer</mark> — tercera aparición en este tramo de la misma lección: determina el régimen antes de optimizar.
- **ECH mueve la señal, y no usarlo puede ser la señal.** Con el cifrado del `ClientHello` ya estandarizado y desplegado a gran escala, el SNI deja de delatar el destino. Eso te ayuda; pero en un entorno donde el tráfico legítimo usa ECH, ser de los pocos que no lo usan es, en sí, una anomalía. La decisión depende otra vez de la base de referencia del entorno.
- **La plataforma de seguridad en modo usuario ve lo que el desenganche no evita.** Con WESP en disponibilidad general desde noviembre de 2026, las operaciones sobre ficheros, procesos, registro y Object Manager pueden observarse y bloquearse sin un solo hook en `ntdll`. Un implante que mide su huella mirando solo los hooks de user-land se va a declarar invisible en el peor momento posible — que es exactamente el fallo de razonamiento que el `blindspot` (11) existe para prevenir.
- **La detección de *beaconing* ya no es un test de periodicidad.** Los productos de red puntúan la **forma** del comportamiento: regularidad de intervalos, uniformidad de tamaños de datagrama, duración de la sesión, relación petición/respuesta. Un *jitter* perfecto con tamaños de respuesta siempre idénticos sigue siendo un *beacon* evidente. Medir solo el eje temporal es medir la mitad.
- **El canal del implante es tu propia superficie de ataque.** Ya estaba apuntado y conviene subrayarlo: un fallo de autenticación en tu canal es una puerta trasera que has instalado tú en la red del cliente. El endurecimiento no es posterior al proyecto, es parte de su criterio de terminado.

# Por qué Go

Aquí hay una tensión real y vale la pena resolverla en voz alta en vez de recitar las ventajas de siempre.

**Go es una mala elección para la OPSEC de binario** —el apartado anterior lo detalla— y **es una buena elección para todo lo demás que este proyecto es**: un instrumento de medida portable, un binario único que corre en el host del cliente sin runtime, concurrencia natural para mantener el canal mientras se auto-audita, y un ecosistema donde ya viven las dos piezas con las que se mide (`utls` para la huella TLS, `gopacket` para analizar su propio tráfico) y los C2 con los que se compara.

La resolución es que <mark style="background: #ADCCFFA6;">este proyecto es un **instrumento** antes que un implante</mark>. Su entregable es el método de medición y el informe, no la supervivencia máxima. Y partir del peor caso en el plano de host es, para un instrumento, una ventaja: una mejora medida sobre un binario de Go es una mejora demostrada sobre el suelo, no sobre un punto de partida cómodo. Si el proyecto fuera «el implante más sigiloso posible», Go sería la respuesta equivocada y habría que decirlo; como es «el implante que sabe cuánto se le ve», es la correcta.

# Arquitectura

La pieza que define el proyecto es el **arnés de medición**, no el implante. El implante es deliberadamente mínimo; lo que se construye con cuidado es el laboratorio que lo observa y el informe que produce.

```mermaid
flowchart TB
  subgraph IMP["Implante · mínimo, sin capacidades destructivas"]
    B1["Beacon<br/>perfil de tráfico configurable"]
    B2["Canal HTTPS / DoH<br/>utls · perfil de navegador"]
    B3["Presupuesto de huella<br/>techo de acciones por hora"]
    B4["Inventario y teardown"]
    B5["Marcador de engagement<br/>obligatorio"]
  end
  REG{"Régimen de observación<br/>¿inspección TLS? ¿WESP o clásico?"}
  IMP --> REG
  REG --> MED
  subgraph MED["Arnés de medición · el verdadero producto"]
    subgraph red["Plano de red"]
      R1["mirror · 02<br/>JA4 · JA4H · coherencia"]
      R2["Detector de beaconing real<br/>Zeek + analizador"]
      R3["Forma del tráfico<br/>tamaños · duración · ratio"]
    end
    subgraph host["Plano de host"]
      H1["blindspot · 11<br/>qué fuente me vería"]
      H2["Análisis del propio binario<br/>GoReSym · go version -m"]
      H3["Artefactos dejados<br/>contrastados con el inventario"]
    end
  end
  MED --> SC["Puntuación de detectabilidad<br/>por plano y por eje"]
  SC --> OUT1["Informe de huella propia"]
  SC --> OUT2["Diff entre compilaciones"]
  SC --> OUT3["Verdad-terreno etiquetada<br/>→ equipo azul"]
  OUT2 -.bucle de mejora.-> IMP
```

La decisión estructural: **el bucle de retroalimentación es explícito**. El valor no está en una configuración de OPSEC concreta, sino en poder cambiar una y volver a medir — que es la diferencia entre ajustar por criterio y mejorar por evidencia.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Huella TLS | `github.com/refraction-networking/utls` | Es la única forma de que el `ClientHello` no delate a Go; y es la misma pieza que el `mirror` (02) usa para medir | `crypto/tls` a secas — su `JA4` clasifica como herramienta ofensiva en la primera conexión |
| Transporte | `net/http` sobre `utls` + DoH como alternativa | Se mezcla con lo que el perímetro ya deja salir; DoH cubre el caso de egreso restringido | Protocolo propio sobre puerto alto — anómalo por definición |
| Análisis del propio tráfico | `github.com/gopacket/gopacket` | El implante captura y analiza su propia conversación para la auto-auditoría, sin depender del laboratorio | Confiar solo en el laboratorio — impide la auto-auditoría durante el engagement |
| Detector de *beaconing* | Zeek con analizador de *beaconing*, en el laboratorio | Medirse contra un detector real y no contra tests propios es **la** tesis del proyecto | Test de periodicidad propio — mide tu creencia, no la del defensor |
| *Jitter* | Distribución parametrizable + validación contra el detector | El objetivo no es «aleatorio» sino «con la puntuación baja en el detector», que no es lo mismo | `rand.Intn` sobre un intervalo — es el *jitter* ingenuo que se detecta |
| Forma del tráfico | Relleno y troceado configurables por perfil | Tamaños siempre iguales delatan igual que intervalos siempre iguales | Solo controlar el tiempo — mide y oculta la mitad del problema |
| Endurecimiento del binario | `-trimpath`, `-ldflags="-s -w"`, `CGO_ENABLED=0`, y **medición de lo que queda** | Los flags son el punto de partida; el entregable es la cifra de lo que `GoReSym` sigue extrayendo | Dar los flags por suficientes — es la creencia que el proyecto desmonta |
| Canal de control | mTLS con certificado del engagement + autenticación mutua | Un fallo de autenticación en tu canal es una puerta trasera instalada por ti en la red del cliente | Clave precompartida en el binario — se extrae del propio binario que estás midiendo |
| Marcador de engagement | Identificador obligatorio, sin el cual no arranca | Lo que lo hace defendible y lo que alimenta el deconflicting del `overwatch` (14) | Binario que arranca sin contexto — indefendible en un portfolio y en un juicio |
| Teardown | Inventario persistido + verificación posterior | Un artefacto olvidado es un hallazgo del equipo azul con tu nombre | Limpieza «de memoria» al final — no se verifica y por tanto no ocurre |
| Informe | `text/template` + JSON con la puntuación por eje | El diff entre compilaciones necesita datos comparables, no prosa | Solo salida humana — mata el bucle de mejora |

# Plan de implementación por fases

1. **Arnés de medición de red (días 1-9).** El laboratorio con Zeek y su analizador de *beaconing*, más la captura y análisis del propio tráfico. **Antes que el implante**, porque sin la medida no hay proyecto. Criterio: un *beacon* ingenuo de prueba obtiene una puntuación alta y queda documentada.
2. **Implante mínimo y perfiles (días 10-19).** Beacon sobre `utls`, canal mTLS endurecido, perfiles de tráfico con control de tiempo **y de forma**, marcador de engagement obligatorio.
3. **Arnés de medición de host (días 20-27).** Análisis del propio binario con las herramientas reales, inventario de artefactos y contraste con lo que vería el `blindspot` (11).
4. **Régimen de observación (días 28-33).** Detección de inspección TLS y del régimen de sensor, con la selección de estrategia que de ahí se deriva.
5. **Bucle de mejora, teardown y entregable (días 34+).** Diff de huella entre compilaciones, presupuesto de huella, teardown verificado y el export de verdad-terreno al equipo azul.

# Cosas a tener en cuenta

> [!warning]+ Herramienta de engagement autorizado, no de uso libre
> Un implante C2 fuera de una autorización escrita es una intrusión, y punto. <mark style="background: #FF5582A6;">La herramienta debe operar atada a un identificador de engagement, sin capacidades destructivas y con *teardown* obligatorio</mark>. El propósito —y lo único que la hace defendible en un portfolio— es medir y controlar la huella, no maximizar el impacto. Un C2 que añade *wiping*, *ransomware* o sabotaje deja de ser este proyecto.

- **OPSEC medida supera a OPSEC afirmada, pero se mide contra tu modelo.** El `mirror` compara contra una base de perfiles de navegador; si esa base caduca, tu "coherente" miente con confianza. La auto-auditoría hereda la fecha de caducidad del `mirror` (02), y hay que tratarla como tal.
- **La mejor huella no siempre es la más oculta.** En un ejercicio no evasivo, un implante honesto y reconocible es la decisión correcta —y el equipo azul lo agradece—. La herramienta debe servir igual para parecerse a tráfico normal que para ser deliberadamente identificable como el pentester autorizado.
- **Un C2 propio es un pasivo de seguridad.** Si el implante tiene un fallo de autenticación en su canal, le has entregado al mundo una puerta trasera. Endurecer el canal —lo que ya trata la nota 13— es parte del proyecto, no un adorno posterior.
- **No competir en capacidades con Sliver o Mythic.** El día que intentas igualar su cobertura de transportes y funciones, has perdido el foco. El proyecto es la OPSEC medible; todo lo demás es de esos frameworks, y está bien que lo sea.
- **La incoherencia delata más que la firma.** Un perfil de tráfico que imita a Chrome emitido por un proceso que no es un navegador, o un `JA4` de navegador sin el `JA4H` correspondiente, es más llamativo que no disimular en absoluto. El perfil tiene que ser coherente en todos sus ejes o no serlo en ninguno.
- **Medir durante el engagement también deja huella.** Capturar el propio tráfico y analizar el propio binario son operaciones, y se contabilizan en el presupuesto de huella como cualquier otra. Un instrumento que no se incluye a sí mismo en la medida no es honesto.

# Dónde se tuerce

- **Se construye el implante primero.** Es el error de orden que vacía el proyecto: sin el arnés de medición, lo que sale es un C2 mediocre más, y la fase 1 existe exactamente para evitarlo.
- **Se mide contra tests propios.** La trampa cómoda: escribir un test de periodicidad, pasarlo, y declarar la OPSEC validada. El detector del cliente no es tu test.
- **Se cree en los flags.** `-s -w` y `-trimpath` son el principio, no el resultado. Un proyecto sobre OPSEC medible que no mide su propio binario se contradice en su premisa.
- **Se añaden capacidades.** El camino de Sliver está recorrido y mejor; cada transporte nuevo es una semana que no se dedica a la medición, que es lo único diferencial.
- **Se omite el marcador de engagement** «para que no se detecte». Ahí deja de ser una herramienta defendible, y ningún reclutador querrá verla en un GitHub público.

# Fuera de alcance

No es un framework de post-explotación completo ni compite con Sliver/Mythic en capacidades. **Sin capacidades destructivas de ningún tipo.** No incluye exploits ni técnicas concretas de evasión de EDR: mide la huella, no la esconde a la fuerza. El acceso inicial es otro problema —esto asume ejecución ya lograda dentro de un engagement autorizado— y la ejecución del ataque no es su cometido. No implementa ofuscación de binario propia: usa lo que existe y **mide el resultado**.

# El entregable

**Criterio de terminado.** El implante mantiene un canal de control estable sobre HTTPS/DoH en el laboratorio; se auto-audita en los dos planos y reporta una **puntuación de un detector real**, no de un test propio; determina si está siendo inspeccionado por TLS y ajusta la estrategia en consecuencia; publica cuántos símbolos, rutas y dependencias sigue extrayendo `GoReSym` de su propio binario tras el endurecimiento; no arranca sin identificador de engagement; y el *teardown* deja el host sin artefactos, con el inventario verificado a cero.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La puntuación de detectabilidad propia, por plano y por eje, y su evolución entre compilaciones</mark>. La forma de la cifra es «el *beacon* ingenuo puntúa 0,94 en el detector; el perfil ajustado, 0,11 — y en el plano de host el binario sigue revelando 1.400 símbolos de `gopclntab` pese a `-s -w`». Las dos mitades importan: la primera demuestra que el método funciona, la segunda que el informe es honesto. La métrica de apoyo: **la tasa de detección que el SOC obtiene contra la verdad-terreno que el implante exporta**, que es la única validación externa del conjunto.

**El laboratorio.** Un entorno de detección real, no simulado: Zeek con un analizador de *beaconing* sobre el tráfico, un EDR de evaluación en el host, y dos caminos de salida —uno con inspección TLS y otro sin ella— para que la determinación del régimen tenga dos respuestas. Más un `beacon` deliberadamente ingenuo como control de la medición, y un Windows 11 en régimen WESP junto a un Windows Server en régimen clásico, para ejercitar las dos lecturas del plano de host.

**La demo.** El bucle cerrado, en treinta segundos: la misma herramienta, dos perfiles, dos puntuaciones —`0,94` y `0,11`— con el gráfico de intervalos al lado, y debajo la línea incómoda que ningún C2 publica de sí mismo: *«plano de host: 1.400 símbolos recuperables, ruta de compilación eliminada, tamaño anómalo para el parque — detectabilidad alta»*. Publicar tu propia mala nota es lo que hace creíble la buena. El README abre con el problema: *todos los C2 te dejan configurar la OPSEC; ninguno te dice si funcionó*.

# Conexiones en el vault

La base técnica es el RAT de [[02 - Implante, admin y endurecer el RAT]], con su [[01 - El servidor C2 - proxy con channels]] y su [[00 - Diseñar la API C2 con gRPC y Protobuf]]; el endurecimiento del binario y la medición de lo que queda, [[02 - OPSEC del binario Go]]. La auto-auditoría de red se apoya en el [[02 - Espejo de huella del atacante]] y la de sistema en el [[11 - Auditor de visibilidad de EDR]] —este proyecto es, en cierto modo, lo que se pone **frente** a esos dos espejos—. El marcador de engagement alimenta el deconflicting del [[14 - Orquestador de operación]], y el presupuesto de huella es la misma disciplina de cadencia del [[04 - Planificador de spraying con modelo de bloqueo]]. Por qué la huella importa y hasta qué peldaño persigue el defensor, en [[01 - Frameworks de threat intelligence y la Pyramid of Pain]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Bishop Fox, [`Sliver`](https://github.com/BishopFox/sliver) — C2 *open source* de referencia en Go; el estado del arte de perfiles y transportes que `lowprofile` **no** intenta igualar (consultado 2026-08-04).
> - MITRE ATT&CK, [*Application Layer Protocol* (T1071)](https://attack.mitre.org/techniques/T1071/) — la técnica de canal que el implante emula, y la telemetría que el defensor busca.
> - FoxIO, [especificación de JA4+](https://github.com/FoxIO-LLC/ja4) — el fingerprint de red que la auto-auditoría calcula sobre el propio tráfico, compartido con el `mirror` (02).
> - Mandiant, [`GoReSym`](https://github.com/mandiant/GoReSym) — la herramienta que reconstruye metadatos de un binario de Go incluso sin tabla de símbolos; es contra ella contra la que el implante mide su plano de host (consultado 2026-12-28).
> - [`refraction-networking/utls`](https://github.com/refraction-networking/utls) — el `ClientHello` parametrizable sin el cual el `JA4` del `crypto/tls` de Go delata la herramienta en la primera conexión.
