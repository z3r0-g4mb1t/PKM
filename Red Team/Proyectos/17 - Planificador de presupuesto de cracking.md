---
tags:
  - Proyectos
  - Python
  - Seguridad/Passwords
  - Tipo/Proyecto
Descripción: "Decide qué ataque de cracking lanzar dado un presupuesto de horas, modelando keyspace × velocidad × probabilidad de acierto en vez de tirar rockyou y esperar"
Fecha de actualización: 2026-12-27
Nota previa: "[[16 - Explotador unificado de inyección SQL y NoSQL]]"
Nota siguiente: "[[18 - Discriminador de oráculos temporales]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 1
Esfuerzo: 1-2 semanas
Lenguaje: Python
---

**Nombre propuesto**: `crackbudget`

Abre el tramo Python del catálogo (notas 17 a 33, más el estándar de ingeniería de la 34). Es el proyecto más sencillo de los diecisiete y, como el `scopeguard` en el tramo de Go, el que más veces te va a ahorrar horas muertas: el cracking se hace casi siempre a ojo —`hashcat -m 22000 hash rockyou.txt`, esperar, probar `best64`, esperar más— cuando es un problema de **asignación de recursos** que se puede planificar con aritmética antes de tocar la GPU.

El estándar de ingeniería, stack y disciplina de portfolio comunes a todo el tramo están en [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

En un engagement tienes N hashes de un tipo concreto, una GPU con un rendimiento medible y una ventana de tiempo. La pregunta real no es "¿lanzo `rockyou`?", es <mark style="background: #ADCCFFA6;">qué secuencia de ataques maximiza contraseñas recuperadas por hora invertida</mark>. Un `bcrypt` a 200 kH/s y un `NTLM` a 288 GH/s son universos distintos: la máscara de 8 caracteres que en NTLM revientas en minutos, en bcrypt no la terminas ni dejándola el fin de semana. El operador experto lo intuye; la intuición falla justo cuando el hash es raro (`-m` que no tocas a menudo) o cuando hay que justificarle al cliente por qué no se sacaron más credenciales.

`crackbudget` convierte esa intuición en un plan: le das el modo de hashcat, el número de hashes, el rendimiento de tu equipo y las horas disponibles, y te devuelve una **secuencia ordenada de ataques con su ETA y su rendimiento esperado**, de más barato a más caro por contraseña.

# Alcance del proyecto

Una herramienta CLI + librería con tres piezas:

1. **Modelo de keyspace.** Calcula el tamaño del espacio de cada ataque: diccionario (líneas), diccionario × reglas (líneas × reglas, con el conteo real de los `.rule`), máscara (producto de charsets), combinator e híbridos. Reproduce la aritmética que hashcat imprime en `--keyspace`, pero *antes* de lanzarlo y para comparar varios de una vez.
2. **Modelo de rendimiento.** Lee un perfil de benchmark (`hashcat -b -m <modo>` parseado, o una tabla calibrada) para tu hardware. La velocidad depende del modo, no del ataque; el ETA es `keyspace / velocidad`.
3. **Modelo de rendimiento esperado (*yield*).** Aquí está el valor real y lo que nadie automatiza: estimar <mark style="background: #FFB86CA6;">qué fracción de los hashes cae con cada ataque</mark>, a partir de curvas de éxito publicadas (Weir/PCFG, análisis de brechas reales) y de la política de contraseñas del objetivo si se conoce. Ordena el plan por *coste marginal por contraseña*, no por ETA absoluto.

# Funcionalidades principales

| Funcionalidad                  | Por qué importa                                                                                                                                                     |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Plan de ataque escalonado      | Emite la secuencia `wordlist → best64 → OneRule → híbrido → máscara`, cada paso con ETA y rendimiento esperado acumulado, para saber cuándo parar                   |
| Comparador de modos            | El mismo plan sobre NTLM vs bcrypt vs WPA2 deja ver de un vistazo qué es tratable y qué es fantasía dentro del presupuesto                                          |
| Punto de corte por presupuesto | Dado "tengo 12 horas", marca hasta qué ataque llegas y descarta lo que no cabe, en vez de dejarte una máscara de 10 días a medias                                   |
| Incorporación de la política   | Si conoces la `password policy` (longitud mínima, complejidad), poda el keyspace de las máscaras a lo que la política permite — reduce el espacio de forma legítima |
| Coste marginal                 | Ordena por contraseñas nuevas esperadas por hora, no por ETA: un ataque lento que saca el 40% va antes que uno rápido que saca el 2%                                |

# Funcionalidades secundarias

- **Reparto multi-GPU / multi-nodo**: escalar el ETA por el número de dispositivos y avisar del punto en que el `bcrypt` sigue sin ser tratable ni con un rig.
- **Estimación de coste en nube**: traducir el ETA a horas de instancia GPU y a euros, para decidir si compensa alquilar (con el aviso de que los rangos y precios caducan — no hardcodear catálogos como hace HTB con las Tesla K80 muertas).
- **Post-mortem**: tras el crack real, comparar rendimiento esperado vs. obtenido y recalibrar las curvas de éxito. Cada engagement mejora el modelo.
- **Export a informe**: tabla lista para pegar en el reporte justificando la estrategia de cracking y su cobertura.

# Casos de uso y actores

- **Pentester / red teamer** con un volcado de NTDS o un `-m 22000` de Wi-Fi y poco tiempo: planifica antes de quemar la ventana.
- **Bug hunter** con hashes filtrados en un dump: decide si vale la pena el cómputo.
- **Formación**: enseña de forma tangible por qué el `work factor` de bcrypt/argon2 importa — se ve en el ETA, no en la teoría.

# Qué existe ya y dónde se queda corto

- **hashcat** imprime `--keyspace` y un ETA *por ataque ya lanzado*, para un solo comando. No planifica una secuencia, no compara modos, no modela rendimiento esperado ni ordena por coste marginal.
- Guías como la de [Synacktiv "Unleash the dino"](https://www.synacktiv.com/en/publications/unleash-the-dino-time-based-strategies-to-improve-password-cracking) formalizan la estrategia *fast-to-thorough* como conocimiento humano, pero no hay herramienta que la ejecute sobre tus números.
- Los generadores tipo **PCFG / OMEN** modelan probabilidad de contraseñas para *generar* candidatas, no para *presupuestar* una campaña. `crackbudget` los usaría como fuente de las curvas de éxito, no compite con ellos.

El hueco real: **planificación de campaña**, no generación ni cracking. Nadie lo cubre.

# Lo que cambió con hashcat 7

La versión **7.0.0** (agosto de 2025) y la 7.1 no son un incremento menor: son un refactor de más de 900.000 líneas que toca justo lo que este proyecto modela.

| Cambio | Qué implica para `crackbudget` |
| - | - |
| **Assimilation Bridge** | CPU, FPGA e intérpretes embebidos entran en el pipeline de cracking junto a la GPU. El modelo de rendimiento deja de ser «una cifra por GPU»: pasa a ser **heterogéneo por dispositivo** |
| **Python Bridge Plugin** (y Rust en 7.1) | Se puede añadir un modo de hash escribiendo la lógica en Python, **sin compilar un kernel**. Cambia la relación del proyecto con hashcat: ya no es solo un planificador externo |
| Autotune y gestión de memoria reescritos, fuera el tope de 4 GB | Los benchmarks anteriores a la 7.0 **no son comparables**. Un perfil de rendimiento tiene que llevar la versión de hashcat con la que se midió |
| 58 tipos de hash nuevos y 20 extractores | El comparador de modos tiene más terreno, y más modos raros — que es justo donde la intuición del operador falla |
| Soporte Docker oficial | El laboratorio reproducible del proyecto deja de ser un problema |

> [!important]+ El Python Bridge reabre el alcance, no lo rompe
> La nota mantenía «no envuelve a hashcat para ejecutarlo». Sigue siendo cierto para el **núcleo** (el planificador no lanza cracks), pero el bridge abre una integración legítima y barata: exponer el modelo de *yield* como plugin Python para que hashcat consulte el presupuesto. Es trabajo de la fase 4, no del primer entregable, y es exactamente el tipo de integración que hace que un proyecto se use en vez de admirarse.

# Lo que la defensa de 2026 te va a romper

El cracking es offline, así que aquí no hay WAF ni EDR. La defensa que degrada este proyecto es **la política de contraseñas moderna**, y es más efectiva que cualquier control técnico.

- **NIST SP 800-63B-4 es final desde julio de 2025** y sustituye a la versión de marzo de 2020. Prohíbe las reglas de composición obligatorias y exige soportar contraseñas largas (hasta 64 caracteres). <mark style="background: #8000E1A6;">Eso invierte el supuesto sobre el que se construyen las máscaras</mark>: la complejidad obligatoria era lo que concentraba a los usuarios en patrones predecibles (`Empresa2026!`), y el modelo de keyspace podado por política se apoyaba en ella. Una organización que ha migrado a la rev 4 produce contraseñas más largas y menos patronizadas — el ataque de máscara pierde su mejor aliado.
- **El cribado contra corpus de brechas**, donde se aplica, mata la fase de diccionario entera: si la política rechaza toda contraseña que esté en una lista de filtraciones, `rockyou` tiene *yield* cero por construcción. El modelo tiene que poder representar esa poda, o el plan empieza con un paso inútil.
- **Argon2id como defecto** en los frameworks modernos es el final del camino: su coste es configurable en memoria además de en tiempo, lo que arruina la ventaja de la GPU (el paralelismo masivo no compra nada si cada intento necesita cientos de MB).

La consecuencia de diseño: <mark style="background: #FF5582A6;">el modelo de *yield* tiene que tomar la política como entrada de primera clase, no como un ajuste opcional</mark>. Sin ella, el plan está calibrado contra una población de contraseñas que en un cliente maduro ya no existe. Y el propio hecho de poder decir «con vuestra política, ningún ataque dentro del presupuesto supera el 4 % de cobertura» es un entregable de valor para el cliente: la planificación también sirve para **certificar que la contraseña está bien defendida**.

# Por qué Python

Es un problema de modelado numérico y datos, el terreno natural de Python: `numpy`/`pandas` para la aritmética de keyspace y las curvas de éxito, `matplotlib` para las gráficas coste-beneficio del informe, y parseo trivial de la salida de `hashcat -b`. En Go escribirías a mano lo que aquí es una línea de `pandas`, y el output visual (curvas de cobertura) es donde Python brilla y Go sufre. Con el Python Bridge de hashcat 7, además, el lenguaje pasa a ser el camino de integración, no solo el de análisis.

# Arquitectura

Arquitectura **hexagonal** (puertos y adaptadores): el valor está en el modelo de decisión, y ese modelo no debe saber nada de hashcat ni de ficheros. El núcleo es puro y determinista —recibe números, devuelve un plan—, y los detalles sucios (parsear `hashcat -b`, leer datasets) viven en adaptadores intercambiables. Así el planificador se testea sin GPU ni ficheros, solo con datos en memoria.

```mermaid
flowchart LR
  CLI["CLI (Typer)"] --> P["Planner<br/>coste marginal"]
  KS["KeyspaceModel"] --> P
  YM["YieldModel<br/>curvas de éxito"] --> P
  HW["PerfProfile<br/>(por dispositivo)"] --> P
  POL["PolicyModel<br/>(NIST 800-63B-4)"] --> YM
  P --> R["Plan + ETA + cobertura"]
  R --> REP["Informe (matplotlib)"]
  subgraph Adaptadores
    HB["parser hashcat -b<br/>(+ versión)"] --> HW
    DS["loader de datasets"] --> YM
  end
```

- **Dominio** (`keyspace`, `yield`, `planner`): funciones puras, sin efectos. `KeyspaceModel` y `YieldModel` son estrategias intercambiables (un ataque diccionario, uno por máscara, uno híbrido implementan la misma interfaz `Attack`).
- **Adaptadores**: `PerfProfile` (parsea `hashcat -b` o una tabla calibrada, **anotando la versión**), `DatasetLoader` (curvas de éxito). Aislados tras interfaces → mockeables en test.
- **Presentación**: CLI y generador de informe. Nunca contienen lógica de decisión.

## El algoritmo que lo hace no-trivial

El *coste marginal* no se calcula ataque a ataque de forma independiente: cada paso **descuenta los hashes que los pasos anteriores ya recuperaron**. Esto es lo que evita recomendar dos ataques que cubren lo mismo, y es donde está la ingeniería del proyecto.

```mermaid
flowchart TB
  S0["Estado: 0 recuperados<br/>0 h gastadas"] --> E{"Para cada ataque<br/>candidato"}
  E --> C["coste = keyspace / velocidad"]
  E --> Y["yield marginal =<br/>cobertura(ataque) − solapamiento<br/>con lo ya recuperado"]
  C --> R["ratio = yield marginal / coste"]
  Y --> R
  R --> PICK["Elegir el de ratio máximo<br/>que quepa en el presupuesto"]
  PICK --> S1["Estado: n recuperados<br/>h gastadas"]
  S1 --> STOP{"¿Queda presupuesto<br/>y ratio > umbral?"}
  STOP -->|sí| E
  STOP -->|no| OUT["Plan final<br/>+ punto de corte justificado"]
```

<mark style="background: #FFB8EBA6;">El solapamiento es la parte difícil y la que nadie modela</mark>: `best64` sobre `rockyou` y `OneRule` sobre `rockyou` comparten buena parte de su cobertura. Tratarlos como independientes sobreestima el plan de forma optimista; es el error que convierte una estimación en un adorno. La aproximación honesta de la fase 3 es modelar el solapamiento por familias de reglas con un coeficiente calibrado por los post-mortem, y **declarar el supuesto en la salida**.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Núcleo numérico | `numpy` + `pandas` | Las curvas de éxito y el keyspace son series; vectorizar evita bucles Python y hace el modelo legible como un `DataFrame` | Cálculo a mano en listas — lento e ilegible |
| Modelo de datos | `pydantic` v2 | Valida el perfil de hardware, los modos y el fichero de presupuesto con tipos y fail-fast; frozen para inmutabilidad del dominio | `dict` crudos — errores silenciosos en runtime |
| CLI | `Typer` | Subcomandos tipados, `--help` autogenerado y testeable con `CliRunner` sin lanzar procesos | `argparse` (boilerplate), `click` (menos integración con tipos) |
| Gráficas | `matplotlib` | Exporta PNG/SVG estático para el informe, sin servidor | `plotly` — interactividad que un informe offline no usa |
| Test | `pytest` + `Hypothesis` | *Property-based*: verificar invariantes del keyspace (monotonía respecto a longitud, cota superior) con casos generados, no tres ejemplos | Solo unit tests — no cubre el espacio |
| Laboratorio | `hashcat` 7.x en Docker | El soporte Docker oficial de la 7.0 hace el benchmark y la validación reproducibles en cualquier máquina | Depender de la GPU del autor — nadie reproduce la cifra |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, distribución con `uv tool`/`pipx`. Desarrollado en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Walking skeleton (semana 1)**: CLI mínima que, para un solo modo y un solo ataque diccionario, calcula keyspace → ETA con un `PerfProfile` hardcodeado. Atraviesa las tres capas de punta a punta; nada de yield todavía. El laboratorio Docker se monta **aquí**, no al final.
2. **Modelo de rendimiento real**: adaptador que parsea `hashcat -b` anotando versión y dispositivo; añadir máscaras, reglas (conteo real de `.rule`) e híbridos al `KeyspaceModel`.
3. **Modelo de yield, solapamiento y coste marginal**: cargar curvas de éxito, implementar la programación dinámica del plan escalonado con descuento de solapamiento, y el `PolicyModel`. Aquí aparece el valor diferenciador.
4. **Comparador de modos + informe (+ plugin del bridge)**: la vista multi-modo, la poda por política, el export gráfico, el post-mortem de recalibración y, si da tiempo, el plugin del Python Bridge.

# Cosas a tener en cuenta

> [!warning]+ El rendimiento esperado es una estimación, no una promesa
> La fracción de hashes que cae depende de la población de usuarios, que no conoces del todo. Presenta el *yield* como un rango con su fuente, nunca como un número exacto — es la diferencia entre un plan honesto y un adorno que se desmiente en cuanto arranca el crack.

- **La velocidad es del modo, no del ataque.** Un error clásico es asumir la velocidad de NTLM para todo. El benchmark hay que tenerlo por `-m`, y bcrypt/argon2/scrypt son órdenes de magnitud más lentos por diseño (ese *es* su propósito).
- **Las reglas no multiplican linealmente el rendimiento.** Dos ficheros de 100 reglas dan 10.000 combinaciones por palabra en keyspace, pero muchas colisionan o generan candidatas absurdas. El *yield* marginal cae rápido; modelar eso es parte de la gracia.
- **No hardcodear catálogos de nube.** Precios e instancias GPU caducan (la receta de HTB con `8× Tesla K80` en GCP es literalmente irreproducible desde 2024). Si se estima coste cloud, que sea con datos consultados en el momento.
- **Sal e iteraciones.** En `-m 22000` la sal es el ESSID y hashcat la amortiza; en bcrypt cada hash tiene su sal y su coste. El modelo tiene que distinguir hashes con sal única de los que la comparten.

# Dónde se tuerce

- **Convertirse en un wrapper de hashcat.** La tentación de «ya que planifico, lo lanzo» es la que mata el proyecto: pasa de tener una idea propia a ser una capa fina sobre una herramienta excelente. El núcleo no ejecuta nada.
- **Coleccionar curvas de éxito en vez de modelar el solapamiento.** Añadir el décimo dataset es cómodo; modelar que dos ataques cubren lo mismo es incómodo y es donde está el valor. La fase 3 primero.
- **Prometer precisión que el dominio no tiene.** Un plan que dice «recuperarás 47 contraseñas» se desmiente en la primera ejecución y se lleva por delante la credibilidad de la herramienta entera. Rangos, siempre.

# Fuera de alcance

No crackea nada — el núcleo no envuelve a hashcat para ejecutarlo, solo planifica (el plugin del bridge es integración opcional, no el producto). No genera wordlists ni reglas (eso ya lo hacen PCFG/OMEN/maskprocessor). Mantener ese límite es lo que lo hace terminable en una o dos semanas y evita reimplementar medio ecosistema.

# El entregable

**Criterio de terminado.** Dado un `-m`, un recuento de hashes y un presupuesto de horas, emite un plan escalonado con ETA y cobertura esperada por paso; compara al menos tres modos dejando claro cuál es tratable; y un post-mortem sobre un crack real recalibra la curva y mejora la siguiente estimación.

**La métrica de impacto.** Error absoluto medio entre la cobertura predicha y la obtenida, medido sobre al menos cinco cracks reales de corpus públicos. <mark style="background: #FF5582A6;">La cifra que se enseña es «predice la cobertura con ±N puntos»</mark>, no «calcula keyspaces». Métrica secundaria y más vendible: horas de GPU ahorradas frente a la secuencia ingenua `rockyou → best64 → máscara`, sobre el mismo corpus y el mismo presupuesto.

**El laboratorio.** `hashcat` 7.x en Docker (soporte oficial desde la 7.0) con un corpus de hashes derivado de una brecha pública conocida, para la que la cobertura real es verificable. Dos perfiles de hardware en el repo —uno rápido, uno lento— para que la comparativa de modos se reproduzca sin GPU.

**La demo.** Treinta segundos: el mismo volcado de 5.000 hashes NTLM y 5.000 bcrypt, el mismo presupuesto de 12 horas, y los dos planes lado a lado. El contraste —«en NTLM llegas hasta la máscara de 8; en bcrypt no terminas ni el diccionario»— cuenta la tesis del proyecto sin una línea de explicación. El README abre con el error que corrige: *el cracking se planifica con aritmética, no con intuición*.

# Conexiones en el vault

El modelo de ataques sale directamente de [[00 - Introducción a los ataques a contraseñas]] y de [[03 - Wordlists y reglas personalizadas]]; el detalle de modos, máscaras y benchmark vive en el arsenal de [[00 - Introducción a Hashcat]], [[03 - Máscaras y charsets personalizados]] y [[04 - Backends, dispositivos y tuning]]. Alimenta la fase de [[11 - Ataque a Active Directory y NTDS.dit]] (qué hacer con el volcado) y complementa al planificador [[04 - Planificador de spraying con modelo de bloqueo]] del tramo de Go: aquel modela el riesgo de bloqueo *online*, este el presupuesto de cracking *offline*. El estándar común del tramo Python, en [[34 - Estándar de ingeniería del catálogo Python]].

> [!info]+ Fuentes
> - hashcat, [v7.0.0 release thread](https://hashcat.net/forum/thread-13330.html) y [v7.1.0](https://hashcat.net/forum/thread-13353.html) — Assimilation Bridge, Python/Rust Bridge Plugin, autotune y memoria reescritos (consultado 2026-12-27).
> - hashcat wiki, [mask_attack](https://hashcat.net/wiki/doku.php?id=mask_attack) — cálculo de keyspace de máscaras.
> - NIST, [SP 800-63B-4 — Digital Identity Guidelines: Authentication and Authenticator Management](https://csrc.nist.gov/pubs/sp/800/63/B/4/final) (final, julio de 2025) — retirada de las reglas de composición obligatorias; sustituye a la edición de 2020.
> - Synacktiv, [Unleash the dino: time-based strategies to improve password cracking](https://www.synacktiv.com/en/publications/unleash-the-dino-time-based-strategies-to-improve-password-cracking) — la estrategia fast-to-thorough como método.
> - Weir, Aggarwal et al., *Password Cracking Using Probabilistic Context-Free Grammars* (IEEE S&P) — base teórica de las curvas de éxito.
