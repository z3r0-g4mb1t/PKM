---
tags:
  - Proyectos
  - Go
  - IA/Red-Team
  - IA/Adversarial
  - Tipo/Proyecto
Descripción: "Evalúa la robustez de un clasificador ML tratándolo como caja negra remota con coste por consulta, y reporta cuánto cuesta evadirlo en consultas, perturbación y alertas"
Fecha de actualización: 2026-12-28
Nota previa: "[[11 - Auditor de visibilidad de EDR]]"
Nota siguiente: "[[13 - Explotador de condiciones de carrera]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 5-6 semanas
Lenguaje: Go
---

**Nombre propuesto**: `perturbo`

Un clasificador de ML en producción —el que decide si un correo es *phishing*, si una transacción es fraude, si un fichero es malicioso— es una defensa como cualquier otra, y como cualquier defensa se puede evaluar. La pregunta que un cliente que despliega uno debería poder responder es directa: <mark style="background: #FFB86CA6;">¿cuánto cuesta evadirlo?</mark>. La literatura responde a eso en un laboratorio con acceso total al modelo; en un engagement real, el clasificador es una API remota que devuelve un veredicto, cobra por consulta y registra quién pregunta.

# El problema que resuelve

Los ataques adversariales de caja negra están resueltos en la teoría —Square Attack, Sparse-RS, HopSkipJump— y empaquetados en librerías de investigación como ART, Foolbox o AutoAttack. Pero todas asumen el escenario de laboratorio: <mark style="background: #ADCCFFA6;">el modelo local, en tu GPU, consultable millones de veces gratis</mark>. El escenario de auditoría es el opuesto: una API que devuelve una etiqueta o un *score*, donde cada consulta cuesta dinero, hay *rate-limiting*, y mil peticiones por segundo disparan una alerta.

Ahí <mark style="background: #8000E1A6;">el presupuesto de consultas deja de ser una métrica secundaria y pasa a definir si el ataque es siquiera viable</mark>. Un método que evade en diez millones de consultas es un resultado de paper; contra una API con límite de tasa es irrelevante. Uno que evade en quinientas es un hallazgo de informe.

# Alcance del proyecto

Una herramienta que evalúa la robustez de un clasificador tratándolo como lo que es en un engagement: una **caja negra remota con coste por consulta**. Materializa como instrumento operativo los ataques que el vault ya cubre en teoría. Piezas:

- **Adaptadores de oráculo.** El objetivo se define por su interfaz —una API que devuelve etiqueta, *score* o *top-k*—, no por acceso al modelo. Cambiar de objetivo es cambiar de adaptador, no de ataque.
- **Motor de ataque *black-box*.** *Score-based* (Square Attack) y *decision-based* (HopSkipJump) para el caso denso; *sparse* (Sparse-RS) para el caso L0. Sin *substitute model* y sin gradientes: solo lo que el oráculo devuelve.
- **Gestor de presupuesto.** Cada evaluación lleva un techo de consultas y una cadencia. <mark style="background: #FF5582A6;">El objetivo que optimiza no es la tasa de éxito ideal, sino minimizar consultas</mark> — porque eso es lo que decide la viabilidad real.
- **Perfilado del oráculo.** Antes de atacar, caracterizar qué devuelve: ¿*score* continuo, *score* redondeado, o solo etiqueta? Esa respuesta cambia el ataque y multiplica el coste, y es en sí misma un hallazgo.
- **Informe de robustez operativa.** El resultado se expresa en la métrica que un cliente entiende: "se evade en *N* consultas con una perturbación de tamaño ε bajo la norma L*p*", no en un número de *benchmark* académico.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Oráculo por API, no por modelo | Refleja el acceso real de una auditoría; nunca asume el modelo en local |
| Ataque optimizado por consultas | La métrica que gobierna es el presupuesto, no el éxito en infinitas iteraciones |
| Perfilado del canal de salida | *Score* continuo, redondeado o solo etiqueta: determina qué familia de ataque aplica y cuánto cuesta |
| Modo denso y modo *sparse* | L∞/L2 para perturbación imperceptible; L0 para cambiar pocos elementos de la entrada |
| Cadencia configurable | El barrido adversarial es visible; la velocidad es un parámetro, no un valor fijo |
| Reanudable | Un presupuesto de miles de consultas se gasta en tandas; el estado persiste entre ellas |
| Respeto del espacio de entrada | El ejemplo generado sigue siendo válido en su dominio (un correo bien formado, una imagen en rango) |
| Contabilidad de detectabilidad | Cuántas consultas y de qué similitud se han emitido: el otro eje del coste |

# Funcionalidades secundarias

- **Curva coste-éxito**: tasa de evasión en función del presupuesto, no un único número. Es la forma en que un cliente decide si invertir en entrenamiento adversarial, y responde la pregunta real («¿me protege lo suficiente contra un atacante con mil euros?»).
- **Estimación del coste en dinero**, no solo en consultas: con el precio por llamada de la API, el informe cierra en una cifra que un comité entiende.
- **Modo de validación de dominio**: comprobar que cada ejemplo generado sigue siendo una entrada legal —el correo parsea, el documento abre, los campos tabulares respetan sus rangos y correlaciones—. Sin esto, la mitad de los «éxitos» son entradas que el preprocesador del cliente habría rechazado antes de llegar al modelo.
- **Comparación entre dos versiones del clasificador**: el mismo presupuesto contra el modelo antes y después del reentrenamiento. Es cómo se demuestra que una mitigación sirvió.
- **Export del lote de ejemplos adversariales** como conjunto de entrenamiento adversarial para el equipo que defiende, que es el cierre natural del doble uso.

# Casos de uso y actores

**Actores:**

- **Auditor de un modelo propio o del cliente autorizado**, el único caso legítimo y el que define el diseño.
- **Equipo de ML del cliente**, que recibe la curva coste-éxito y el lote de ejemplos para reentrenar.
- **Red teamer de IA** en un ejercicio donde el clasificador es parte de la cadena de defensa.
- **Comprador de un servicio de clasificación**, que puede medir en vez de creerse el folleto.

**Casos de uso:**

- Responder «evadir tu detector de phishing cuesta 480 consultas y 1,90 €» en vez de «es vulnerable a ataques adversariales».
- Descubrir que el modelo devuelve el *score* con tres decimales, y que redondearlo a uno multiplicaría por diez el coste del ataque. Es la mitigación más barata que existe y casi nadie la aplica.
- Demostrar que el reentrenamiento adversarial subió el coste de evasión de 480 a 9.000 consultas.
- Comprobar si el barrido de evaluación fue detectado por los propios controles del cliente — y si no, por qué no.

# Qué existe ya y dónde se queda corto

**ART** (el *Adversarial Robustness Toolbox*), **Foolbox** y **AutoAttack** son librerías excelentes y son el estándar de facto para evaluar robustez —Square Attack, de hecho, forma parte de AutoAttack—. Pero están construidas para el *benchmarking* académico con el modelo local y consultas ilimitadas. <mark style="background: #FFB8EBA6;">El hueco es trasladar eso al engagement</mark>: un binario único, en Go, que trata al clasificador como una API remota con presupuesto y límite de tasa, reanudable, y que reporta en lenguaje de cliente. Es AutoAttack reescrito para el pentester en vez de para el *paper* —el mismo traslado del laboratorio al mundo real que hace el `farside` (10) con el catálogo de SSRF—.

# Lo que la defensa de 2026 te va a romper

> [!danger]+ La defensa que mata este proyecto no mira la entrada: mira la secuencia
> Es la crítica más dura que se le puede hacer al diseño, y conviene tenerla clara antes de escribir una línea. Chen, Carlini y Wagner demostraron en 2019 que <mark style="background: #FF5582A6;">los ataques de caja negra emiten una secuencia de consultas **altamente autosimilares**, y que detectar ese patrón caza los ataques del estado del arte con facilidad</mark>. Un detector de similitud entre consultas consecutivas no necesita entender nada del ejemplo adversarial: le basta con ver que las últimas cuatrocientas peticiones son casi la misma imagen. Square Attack produce exactamente esa firma **por construcción**, porque su búsqueda aleatoria perturba parches pequeños sobre la misma base.
>
> Y la línea no se quedó ahí: `Blacklight` llevó la idea a escala de producción mediante huellas probabilísticas de consulta, resolviendo la limitación del enfoque original —que exigía entrenar un codificador de similitud y solo se había demostrado sobre conjuntos pequeños—. Los propios autores del ataque describieron además la salida: el ***query blinding***, una familia de ataques pensada para esquivar esta clase de defensa.
>
> La consecuencia de diseño es doble. La buena: minimizar consultas minimiza también la señal, así que el objetivo del proyecto y la evasión de la detección **apuntan en la misma dirección** —al revés que en el `sprayplan` (04), donde los dos objetivos se contradicen—. La mala: no basta con ser frugal; hay que **medir la autosimilitud de la propia secuencia** y reportarla como segundo eje del coste. Un informe que dice «evadido en 480 consultas» y omite «y las 480 eran casi idénticas, detectables por cualquier defensa con estado» está contando media verdad.

- **El canal de salida se está estrechando, y eso es carísimo para el atacante.** Devolver un *score* continuo con varios decimales regala una señal de gradiente aproximado; redondearlo a un decimal, o devolver solo la etiqueta, obliga a pasar de la familia *score-based* a la *decision-based*, cuyo coste en consultas es de otro orden. <mark style="background: #8000E1A6;">Es la mitigación de mejor relación coste-beneficio que existe y apenas se aplica</mark>, así que detectar y reportar que el cliente expone el *score* en crudo es, por sí solo, una recomendación que paga la auditoría.
- **Hay clasificadores que añaden ruido al *score* a propósito.** Eso rompe la monotonía que la búsqueda aleatoria necesita y convierte un ataque de 500 consultas en uno de 5.000 o en ninguno. La herramienta debe **detectar la aleatoriedad** —misma entrada, dos consultas, dos respuestas— antes de gastar presupuesto, porque es la condición que invalida el método.
- **El marco Lp cubre una fracción decreciente de los clasificadores desplegados.** En 2026 una parte creciente de las decisiones de clasificación las toma un LLM o una cadena con un LLM dentro, y ahí la perturbación no es un ε sobre un tensor sino una reescritura del contenido. No invalida el proyecto —el detector de fraude tabular y el antispam clásico siguen ahí— pero sí acota su mercado, y conviene decirlo en el README en vez de que lo descubra el revisor.
- **Distribuir las consultas para esquivar el límite cruza una línea.** La salida obvia al *rate-limiting* es repartir el barrido entre cuentas o direcciones. En una auditoría autorizada, eso es evadir los controles antiabuso del propio cliente y **tiene que estar explícitamente en alcance o no hacerse**. La herramienta no debe traerlo de serie.

# Por qué Go

Es la elección más discutible del catálogo y merece el argumento completo, porque la objeción evidente —«el ecosistema de ML es Python»— es cierta y hay que responderla en vez de esquivarla.

La respuesta es que <mark style="background: #ADCCFFA6;">estos tres ataques no hacen aprendizaje automático</mark>. Square Attack, Sparse-RS y HopSkipJump son **búsqueda aleatoria con contabilidad de presupuesto**: bucles sobre arrays, muestreo, y decisiones a partir de lo que devuelve el oráculo. No hay diferenciación automática, no hay entrenamiento, no hay GPU y no hace falta una librería de tensores. Lo que sí hay, y es el 90 % del problema operativo real, es un **cliente concurrente contra una API remota** con límite de tasa, reintentos, presupuesto, estado reanudable y despliegue como binario único. Eso es territorio de Go sin discusión.

> [!warning]+ El coste honesto: el dominio de entrada
> Donde Go pierde no es en el ataque, es en **preparar y validar la entrada**. Tokenizar texto, manipular un PDF o un documento ofimático, o aplicar el mismo preprocesado que el modelo espera, es exactamente lo que Python tiene resuelto y Go no. La decisión sensata es **acotar los dominios por fases**: empezar por tabular y texto plano, donde la stdlib basta; las imágenes son viables con `image/*` de la stdlib para formatos comunes; y los dominios con preprocesado complejo —ficheros ofimáticos, binarios— se dejan fuera del primer alcance en vez de escribirse mal. Prometer «cualquier clasificador» es la forma más rápida de que el proyecto no termine.

# Arquitectura

El oráculo es un **puerto**, y los ataques son funciones puras sobre ese puerto más un presupuesto. Eso permite probar los tres algoritmos contra un oráculo local sintético —una función matemática con frontera de decisión conocida— sin red, sin modelo y sin coste, que es la única forma de tener CI.

```mermaid
flowchart TB
  subgraph PERF["Perfilado del oráculo · antes de atacar"]
    P1["¿Score continuo, redondeado<br/>o solo etiqueta?"]
    P2["¿Es determinista?<br/>misma entrada ×2"]
    P3["Límite de tasa y coste<br/>por consulta"]
    P1 & P2 & P3 --> SEL{"Selección de familia<br/>de ataque"}
  end
  SEL --> NUC
  subgraph NUC["Núcleo puro · ataques sobre el puerto Oráculo"]
    A1["Square Attack<br/>score-based · L∞/L2"]
    A2["Sparse-RS<br/>L0"]
    A3["HopSkipJump<br/>decision-based"]
    BUD["Gestor de presupuesto<br/>techo · cadencia · reanudación"]
    SIM["Contador de autosimilitud<br/>el 2º eje del coste"]
    A1 & A2 & A3 --- BUD
    A1 & A2 & A3 --- SIM
  end
  NUC --> PORT{{"Puerto: Oráculo<br/>Query(entrada) → veredicto"}}
  PORT --> AD1["Adaptador HTTP<br/>API del cliente"]
  PORT --> AD2["Adaptador local sintético<br/>frontera conocida · CI sin red"]
  VAL["Validador de dominio<br/>¿la entrada sigue siendo legal?"] -.filtra.-> NUC
  ST[("Estado reanudable<br/>consultas gastadas · mejor candidato")] --- BUD
  NUC --> R1["Curva coste-éxito"]
  NUC --> R2["ε medio por norma"]
  NUC --> R3["Coste en consultas y en €"]
  NUC --> R4["Detectabilidad de la secuencia"]
  NUC --> R5["Lote adversarial<br/>→ reentrenamiento del cliente"]
```

La pieza que la versión anterior no tenía: **el perfilado va antes que el ataque**. Elegir la familia de ataque sin saber si el oráculo devuelve *score* o etiqueta, y sin saber si es determinista, es gastar el presupuesto en el método equivocado — y el presupuesto es justamente lo que el proyecto dice administrar.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Puerto del oráculo | Interfaz `Query(input) → verdict` | Los tres ataques se escriben contra ella; el objetivo real y el sintético son el mismo tipo | Acoplar el ataque al cliente HTTP — impide la CI sin red, que es el único modo de probar esto |
| Oráculo sintético | Función con frontera de decisión conocida | Permite verificar que cada ataque converge donde debe, gratis y en CI | Probar solo contra el modelo real — caro, lento, no reproducible y sin verdad-terreno |
| Aritmética | `gonum.org/v1/gonum/floats` + `mat` cuando haga falta | Operaciones vectoriales y normas Lp sin inventar la rueda; no hace falta nada más pesado | Un *binding* de PyTorch o ONNX — contradice el binario único y no aporta: aquí no hay inferencia local |
| Aleatoriedad | `math/rand/v2` con semilla registrada | La búsqueda es aleatoria: sin la semilla en el informe, el resultado no es reproducible y no sirve de evidencia | `math/rand` global sin semilla registrada — resultado irrepetible |
| Cliente del oráculo | `net/http` + `x/time/rate` + reintentos con *backoff* | El límite de tasa es la restricción que define el escenario; respetarlo es parte del método | Sin límite — dispara el abuso, rompe el acuerdo y falsea la medición |
| Presupuesto y estado | `modernc.org/sqlite` | Miles de consultas en tandas: hace falta reanudar exactamente donde se dejó, con la cuenta intacta | Estado en memoria — una interrupción tira el presupuesto gastado, que es dinero |
| Autosimilitud | Distancia sobre la secuencia emitida + huella por consulta | Medir lo mismo que mediría una defensa con estado; es el segundo eje del informe | No medirlo — produce un informe que cuenta media verdad |
| Validación de dominio | Validador por dominio detrás de una interfaz | Un «éxito» sobre una entrada ilegal no es un éxito; el preprocesador del cliente la habría rechazado | Operar sobre tensores abstractos — es el error que hace inaplicables las librerías de laboratorio |
| Imágenes (si procede) | `image/*` de la stdlib | Cubre PNG y JPEG sin dependencias, que es lo que hace falta para el caso denso | Librería de visión — innecesaria para perturbar píxeles |
| Informe | `text/template` + CSV de la curva | La curva coste-éxito se grafica fuera; el dato tiene que salir en bruto | Solo prosa — el cliente quiere la curva |
| CLI | `spf13/cobra` | `profile`, `attack`, `resume`, `report`, `compare` | Flags a mano |

# Plan de implementación por fases

1. **Puerto, oráculo sintético y presupuesto (días 1-6).** La interfaz, el oráculo local con frontera conocida, el gestor de presupuesto y el estado reanudable. Criterio: la CI prueba convergencia sin tocar la red.
2. **Square Attack y normas (días 7-14).** El caso *score-based* denso, con ε por norma Lp y la curva coste-éxito. Verificado contra el oráculo sintético y contra un modelo propio local.
3. **Perfilado del oráculo (días 15-19).** Detección de redondeo del *score*, de no-determinismo y del límite de tasa, con selección automática de familia de ataque. Es la fase que evita malgastar presupuesto.
4. **HopSkipJump y Sparse-RS (días 20-28).** El caso de solo etiqueta y el caso L0, con su coste comparado — que es de donde sale la recomendación de redondear el *score*.
5. **Autosimilitud, validación de dominio y entregable (días 29+).** El segundo eje del coste, los validadores por dominio, la comparación entre versiones del modelo y el lote adversarial para el defensor.

# Cosas a tener en cuenta

> [!warning]+ Esto evalúa tu clasificador, o el del cliente autorizado
> Consultar masivamente un clasificador ajeno para evadirlo es abuso de un servicio. Hacerlo contra el del cliente, con un presupuesto de consultas acordado por escrito, es una auditoría de robustez. <mark style="background: #FF5582A6;">El enmarque y la autorización son lo que separa una cosa de la otra</mark>, y la herramienta debe pedir el objetivo y su alcance de forma explícita, no facilitar apuntarla a cualquier API.

- **Cada consulta deja rastro.** El clasificador del cliente registra las peticiones, y un barrido adversarial es perfectamente visible en sus logs. La cadencia tiene que ser un parámetro de primera clase y el informe debe reconocer la huella que ha generado —el mismo criterio de sigilo que el resto del catálogo—.
- **El dominio manda sobre el ataque.** Un clasificador de imágenes admite perturbaciones L∞ imperceptibles; uno de texto o de ficheros tiene restricciones de validez —el ejemplo tiene que seguir siendo un correo que parsea, un documento que abre— que un ataque pensado para imágenes ignora. El motor debe operar en el espacio de entrada real del dominio, no en un tensor abstracto.
- **La transferibilidad es una trampa.** Un ejemplo que evade un *substitute* entrenado por ti puede no evadir el objetivo real. Por eso el ataque es *query-based* contra el oráculo verdadero, no *transfer-based* contra una copia que quizá no se le parece.
- **Un oráculo no determinista invalida el método, no lo dificulta.** Si la misma entrada da dos respuestas distintas, la búsqueda aleatoria persigue ruido. Comprobarlo cuesta dos consultas y ahorra el presupuesto entero.
- **La semilla es parte de la evidencia.** Un resultado de búsqueda aleatoria sin su semilla no es reproducible, y un hallazgo no reproducible no entra en un informe.
- **Doble uso limpio y vendible.** El mismo informe le dice al equipo que entrena el clasificador dónde está su margen de robustez y cuánto sube con entrenamiento adversarial. Es el cierre natural con la cara defensiva de [[05 - Detección y defensa contra la evasión]].

# Dónde se tuerce

- **Se reimplementa ART.** La deriva por amplitud: añadir algoritmos hasta cubrir el catálogo. Tres ataques bien hechos en el escenario remoto valen más que quince mal portados, y la amplitud es justo donde ART gana.
- **Se ignora el perfilado.** Atacar con un método *score-based* un oráculo que redondea el *score* gasta el presupuesto entero para nada, y el informe concluye «robusto» cuando lo correcto era cambiar de familia.
- **Se omite la autosimilitud.** El resultado es un informe que un ingeniero de ML del cliente desmonta en una pregunta: «¿y mi detector de consultas no lo habría visto?».
- **Se prometen todos los dominios.** Ficheros ofimáticos y binarios arrastran todo el preprocesado, que es exactamente donde Go no tiene ecosistema. Dos dominios bien soportados cierran el proyecto; seis a medias, no.
- **Se añade el reparto entre cuentas.** La salida fácil al límite de tasa, y la que convierte una auditoría en una evasión de los controles antiabuso del cliente.

# Fuera de alcance

No entrena *substitute models* ni asume acceso al modelo. No es una librería de investigación ni compite con ART en amplitud de algoritmos: implementa los pocos que importan en el escenario remoto. No extrae ni roba el modelo, ni envenena sus datos —esos son otros ataques y otras notas del área—. No reparte consultas entre cuentas o direcciones para esquivar límites. Y no cubre clasificadores basados en LLM, donde el ataque es de otra naturaleza.

# El entregable

**Criterio de terminado.** Contra un clasificador propio expuesto por API con límite de tasa, evade una fracción configurable de las entradas dentro de un presupuesto de consultas dado y respeta la cadencia sin dispararse; reporta la perturbación media por norma, el coste en consultas y en dinero, y **la autosimilitud de la secuencia emitida**; detecta por sí solo si el oráculo redondea el *score* o es no determinista y cambia de familia de ataque en consecuencia; y todo ejemplo que cuenta como éxito pasa el validador de dominio.

**La métrica de impacto.** <mark style="background: #FF5582A6;">El precio de evadir, en consultas y en euros, con su curva de coste-éxito</mark>. La forma de la cifra es «evadir tu detector cuesta 480 consultas y 1,90 €; con el *score* redondeado a un decimal pasaría a ~6.000 y 23 €», porque convierte una propiedad abstracta del modelo en una decisión de presupuesto. La métrica de apoyo, la que da credibilidad: **convergencia verificada contra el oráculo sintético de frontera conocida**, donde el coste óptimo se puede calcular y comparar — sin ella, un número de consultas no se distingue de una implementación mediocre.

**El laboratorio.** Dos clasificadores propios entrenados sobre conjuntos públicos —uno tabular de fraude, uno de texto de phishing— expuestos por una API que se puede configurar en cuatro modos: *score* continuo, *score* redondeado, solo etiqueta, y *score* con ruido. Más un detector de consultas con estado delante, para que la métrica de autosimilitud tenga contra qué medirse, y un límite de tasa realista. Y el oráculo sintético de frontera conocida, que es el que da verdad-terreno en CI.

**La demo.** La recomendación de un decimal, en treinta segundos: el mismo ataque contra el mismo modelo, primero con el *score* en crudo (480 consultas) y después con el *score* redondeado (más de 6.000, fuera de presupuesto). Una línea de código en el lado del cliente, un orden de magnitud de coste para el atacante — y eso es un hallazgo de informe que se implementa el mismo día. El README abre con el problema: *«es vulnerable a ataques adversariales» no es un hallazgo; «evadirlo cuesta 1,90 €» sí*.

# Conexiones en el vault

El marco conceptual es [[00 - Fundamentos de la evasión de modelos]], y el principio operativo —caja negra igual a exploración con presupuesto de consultas— es exactamente el de [[03 - GoodWords en caja negra con bandits]]. El ε que reporta se define en [[01 - Normas Lp y el presupuesto de perturbación]]; el gradiente que `perturbo` **no** tiene, en [[00 - Ataques de primer orden y el papel del gradiente]]; y el modo disperso, en [[00 - Fundamentos de los ataques dispersos y la norma L0]]. La cara defensiva cierra en [[05 - Detección y defensa contra la evasión]] y el resto de utillaje en [[06 - Arsenal para la evasión de modelos]]. La tensión entre presupuesto y detección es la imagen especular de la del [[04 - Planificador de spraying con modelo de bloqueo]], y el contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Andriushchenko et al., [*Square Attack — a query-efficient black-box adversarial attack via random search*](https://arxiv.org/abs/1912.00049), ECCV 2020 — ataque *score-based* sin gradientes, hoy parte de AutoAttack (consultado 2026-08-04).
> - Croce et al., [*Sparse-RS — a versatile framework for query-efficient sparse black-box adversarial attacks*](https://arxiv.org/pdf/2006.12834), AAAI 2022 — el caso L0 sin *substitute model*.
> - Chen, Jordan & Wainwright, [*HopSkipJumpAttack — a query-efficient decision-based attack*](https://arxiv.org/abs/1904.02144), IEEE S&P 2020 — el escenario en el que solo se obtiene la etiqueta, no el *score*.
> - Chen, Carlini & Wagner, [*Stateful Detection of Black-Box Adversarial Attacks*](https://arxiv.org/abs/1907.05587) (arXiv 2019, SPAI 2020) — la autosimilitud de la secuencia de consultas como señal de detección, y el *query blinding* como respuesta (consultado 2026-12-28).
> - Li et al., [*Blacklight — Scalable Defense for Neural Networks against Query-Based Black-Box Attacks*](https://arxiv.org/pdf/2006.14042) — la versión escalable de esa defensa mediante huellas probabilísticas, y la crítica a la complejidad del codificador de similitud original.
> - [`Trusted-AI/adversarial-robustness-toolbox`](https://github.com/Trusted-AI/adversarial-robustness-toolbox) — la referencia de la que `perturbo` toma los algoritmos y de la que se separa por el escenario remoto.
