---
tags:
  - Proyectos
  - Go
  - Web/Red-Team
  - Server-Side
  - Tipo/Proyecto
Descripción: "Cazador de SSRF que razona sobre la primitiva que controlas (método, cabeceras, esquema) para elegir bypasses y metadata cloud, con servidor OOB propio correlacionado por payload"
Fecha de actualización: 2026-12-28
Nota previa: "[[09 - Priorizador de superficie de ataque]]"
Nota siguiente: "[[11 - Auditor de visibilidad de EDR]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 4 semanas
Lenguaje: Go
---

**Nombre propuesto**: `farside`

El SSRF es la vulnerabilidad que convierte "el servidor hace una petición por ti" en <mark style="background: #FFB86CA6;">"el servidor te abre su red interna y te presta las credenciales de su rol en la nube"</mark>. Pero encontrarlo y explotarlo en 2026 ya no es mandar `http://169.254.169.254/` y ver qué sale: los filtros han mejorado, IMDSv2 exige un *handshake* que un simple GET no puede hacer, y el caso más común —el SSRF ciego— no devuelve nada por el canal principal. La distancia entre "creo que hay un SSRF aquí" y "he confirmado qué alcanza" es donde se pierde el tiempo.

# El problema que resuelve

Los escáneres tratan el SSRF como una lista de URLs que disparar contra el parámetro y observar. El problema es que <mark style="background: #ADCCFFA6;">SSRF no es una vulnerabilidad, es una familia de primitivas distintas</mark>: a veces controlas solo la URL de destino, a veces el método HTTP, a veces las cabeceras, a veces el esquema, a veces si se siguen redirecciones. Y **lo que puedes conseguir depende por completo de cuál tengas**.

El ejemplo que lo resume es IMDSv2: exige un token que se pide con un `PUT` y una cabecera concreta, así que <mark style="background: #8000E1A6;">es una mitigación sólida si tu primitiva solo permite GET, y trivial si controlas método y cabeceras</mark> —como se demostró en el bloque de *webhooks* de Typebot.io en noviembre de 2025—. Lanzar todos los payloads contra todas las primitivas es ruido. Razonar sobre qué primitiva tienes delante es señal.

# La retícula de capacidades: el núcleo conceptual

Esta es la pieza que convierte la idea en ingeniería. La primitiva se describe por **seis capacidades independientes**, y cada objetivo declara qué capacidades exige. El resto del motor es consecuencia de ese cruce.

| Capacidad | Qué significa |
| --- | --- |
| `dest` | Controlas el host/puerto de destino |
| `scheme` | Puedes cambiar el esquema (`gopher`, `dict`, `file`) |
| `method` | Puedes elegir el método HTTP |
| `header` | Puedes añadir o alterar cabeceras |
| `body` | Puedes controlar el cuerpo de la petición |
| `redirect` | El cliente sigue redirecciones que tú controlas |
| `response` | Ves la respuesta (si no, es ciego) |

Y el cruce con los objetivos reales de 2026:

| Objetivo | Exige | Veredicto si no lo tienes |
| --- | --- | --- |
| AWS IMDSv1 | `dest` | Alcanzable casi siempre — pero cada vez queda menos |
| AWS IMDSv2 | `dest` + `method` + `header` | **No alcanzable**: el token se pide con `PUT` y cabecera de TTL |
| GCP metadata | `dest` + `header` (`Metadata-Flavor: Google`) | **No alcanzable** con GET pelado |
| Azure IMDS | `dest` + `header` (`Metadata: true`) | **No alcanzable** con GET pelado |
| Kubelet / API de k8s | `dest` (+ `header` para el token) | Parcial: enumeración sí, acción no |
| Redis / Memcached vía `gopher` | `dest` + `scheme` | **No alcanzable**: la mayoría de clientes HTTP modernos ya no siguen `gopher` |
| Servicio interno HTTP | `dest` | Alcanzable; es el objetivo que más sobrevive |
| Confirmación OOB | `dest` (y nada más) | Siempre alcanzable — por eso es la base del caso ciego |

<mark style="background: #FF5582A6;">El valor operativo de esta tabla es el "no alcanzable"</mark>: un veredicto explícito y justificado vale más que diez minutos de payloads que no podían funcionar, y es lo que ninguna herramienta actual dice.

# Alcance del proyecto

Una navaja especializada en la clase SSRF —no un DAST generalista— con tres piezas:

- **Modelo de la primitiva.** Caracteriza qué controla el operador y de ahí deriva qué objetivos y qué bypasses son siquiera alcanzables. Es lo que evita disparar a ciegas y lo que hace que el veredicto "IMDSv2 no es alcanzable con esta primitiva" sea un resultado, no un silencio.
- **Motor de bypasses de filtro.** Genera las representaciones de una URL que explotan la divergencia entre el parser que *valida* y el que *hace la petición* —el corazón del trabajo de Orange Tsai sobre parsers de URL—: confusión de parser, formas IPv6, codificaciones alternativas de la IP, y DNS rebinding. Automatiza lo que hoy es una *cheat sheet* aplicada a mano.
- **Canal OOB propio.** Un servidor DNS + HTTP autoalojado que registra cada interacción entrante y <mark style="background: #FF5582A6;">la correlaciona con el payload exacto que la disparó</mark>. Para el SSRF ciego es la única confirmación posible, y hacerlo con infraestructura propia evita depender de un Collaborator de pago o de un `interactsh` público al que le mandas la prueba de la vulnerabilidad de tu cliente.

# Funcionalidades principales

| **Funcionalidad**                  | **Por qué importa**                                                                                                |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Perfilado de la primitiva          | Decide qué es alcanzable antes de disparar; menos tráfico, más señal, y un "no alcanzable" honesto                 |
| Cobertura cloud actualizada        | AWS IMDSv1/v2 *method-aware*, GCP (`Metadata-Flavor`), Azure — cada uno con su requisito real, no una URL genérica |
| Bypasses por *parser differential* | Ataca la divergencia validador↔cliente, que es donde viven los filtros rotos de verdad                             |
| DNS rebinding integrado            | Resolver propio con TTL corto para saltarse el filtro que valida el nombre y luego reconecta                       |
| OOB correlacionado por payload     | Convierte el SSRF ciego en confirmado, y dice **qué** payload lo logró, no solo que "algo" llegó                   |
| Escaneo interno con presupuesto    | Si la primitiva permite sondear puertos internos, con cadencia controlada — nunca un barrido a discreción          |
| Huella del cliente objetivo        | Inferir qué librería HTTP hace la petición, porque de eso depende qué bypass de parser funciona                    |

# Funcionalidades secundarias

- **Inferencia del parser del backend** a partir del comportamiento ante URLs malformadas. Qué bypass funciona depende de la implementación, y adivinarla con tres sondas ahorra veinte payloads inútiles.
- **Detección del salto de red**: si la petición sale por un proxy de egreso o por un NAT, la IP que ve el OOB no es la del servicio. Ese dato cambia por completo el informe y suele pasar desapercibido.
- **Medición del tiempo de respuesta por destino** para el caso semi-ciego: la diferencia entre `connection refused` inmediato y `timeout` de tres segundos es un escáner de puertos gratis, y a menudo es lo único que queda.
- **Generación del PoC reproducible** con la petición exacta, la capacidad que la hizo posible y la evidencia OOB correlacionada. Es lo que un triador de bug bounty necesita para no cerrar el reporte como informativo.
- **Modo "qué me falta"**: dada la primitiva actual, qué capacidad adicional desbloquearía qué objetivo. Convierte el callejón sin salida en una línea de investigación concreta («si consiguiera controlar una cabecera, GCP se abre»).

# Casos de uso y actores

**Actores:**

- **Bug hunter con un parámetro sospechoso**, el caso canónico: hay una URL en el request y no se sabe hasta dónde llega.
- **Pentester web con un webhook configurable**, que es la primitiva más rica que existe —método, cabeceras y cuerpo— y la más infravalorada.
- **Equipo de AppSec del cliente** (uso defensivo): comprobar qué alcanza realmente su servicio de *fetch* antes de que lo compruebe otro.
- **Revisor de una integración con un agente LLM**, donde la herramienta de *fetch* del agente es una primitiva SSRF con otro nombre.

**Casos de uso:**

- Decidir en treinta segundos si vale la pena intentar IMDSv2 con la primitiva que hay.
- Confirmar un SSRF ciego con evidencia correlacionada en vez de con «creo que llegó algo a mi servidor».
- Pasar de «el filtro bloquea `169.254.169.254`» a «el filtro valida con un parser y pide con otro, y aquí está la prueba».
- Escribir el reporte con la capacidad concreta que hizo falta, que es lo que determina la severidad.

# Qué existe ya y dónde se queda corto

- **SSRFmap** fue la referencia, pero es de 2018-2019 y su mantenimiento está parado; no conoce las mitigaciones cloud actuales.
- **SSRFKiller** es un framework reciente y capaz (bypass, cosecha de metadata, escaneo de puertos, `gopher`/`dict`/`ldap`), en la línea "lanza el catálogo completo".
- **interactsh** resuelve el OOB, pero su modo público manda la señal a infraestructura de terceros.
- **Gopherus** genera los payloads `gopher` para Redis/Memcached y similares.

Son buenas piezas y `farside` no reinventa el catálogo de payloads. <mark style="background: #FFB8EBA6;">El hueco es el enfoque</mark>: los frameworks disparan a discreción y asumen GET; `farside` razona sobre la primitiva para no malgastar ruido, trae el OOB autoalojado y correlacionado, y mantiene la cobertura cloud al día de las mitigaciones de 2026.

# Lo que la defensa de 2026 te va a romper

> [!important]+ IMDSv1 no ha muerto: se ha estratificado — y eso es más difícil de modelar que si hubiera muerto
> Es tentador escribir «IMDSv1 ya no existe». No es cierto, y creérselo lleva a dos errores opuestos. Lo que AWS ha hecho es **escalonar** el cambio: los tipos de instancia lanzados desde mediados de 2024 solo ofrecen IMDSv2; las AMI con `ImdsSupport=v2.0` —Amazon Linux 2023 entre ellas— exigen v2 desde el arranque; y existe un **valor por defecto y una aplicación a nivel de cuenta** que hace que una instancia nueva configurada con IMDSv1 ni siquiera arranque. Pero todo eso es opt-in o depende de la AMI y del tipo, y <mark style="background: #FFB8EBA6;">cambiar el defecto de la cuenta no toca las instancias que ya existían</mark>. La consecuencia para la herramienta es que no puede asumir ningún régimen: tiene que **probar cuál aplica** —un GET pelado a `/latest/meta-data/` contra un `PUT` de token— y reportar cuál encontró, porque esa distinción es el hallazgo.
>
> El segundo escalón es el que casi nadie modela: el **límite de saltos** del token de IMDSv2, que por defecto vale 1. Un SSRF desde dentro de un contenedor con su propio *namespace* de red consume ese salto, así que el token no llega aunque la primitiva tenga `method` y `header`. <mark style="background: #FF5582A6;">El mismo SSRF alcanza IMDS desde el host y no lo alcanza desde el contenedor</mark>, y un "no alcanzable" sin esa explicación parece un fallo de la herramienta.

- **El filtrado de egreso convierte el SSRF en una primitiva interna.** En una arquitectura moderna el servicio sale por un proxy de egreso con lista de permitidos, y el DNS interno no resuelve nombres externos. Eso no mata el SSRF: mata la **confirmación OOB**, que es la base de todo el caso ciego. La herramienta debe distinguir «no hay SSRF» de «hay SSRF y no puede hablar hacia fuera», y para lo segundo la vía es el canal temporal, no el OOB.
- **La metadata se está sacando del plano de red.** Donde las cargas usan identidad de carga de trabajo federada o proyección de tokens por el sistema de ficheros, no hay endpoint HTTP que alcanzar. Es el final del camino clásico, y el objetivo se desplaza a los servicios internos y a la API del clúster.
- **El WAF ya conoce la cheat sheet.** Las representaciones alternativas de `169.254.169.254` —decimal, octal, IPv6 mapeada, `instance-data`— llevan años en las reglas gestionadas. Lo que sigue funcionando no es la codificación exótica sino la **divergencia de parser**, porque ataca una diferencia de implementación, no un patrón.
- **Y aparece una primitiva nueva donde nadie la audita.** La herramienta de *fetch* de un agente LLM es, literalmente, «el servidor hace una petición por ti», y además con una capa de instrucción en medio que puede hacer que la URL la elija el contenido. Es SSRF con `dest` controlado indirectamente y a menudo sin ninguna validación, porque el equipo que la integró no estaba pensando en SSRF. Merece ser un tipo de primitiva de primera clase en el modelo.

# Por qué Go

Por el **canal OOB**, que es la pieza más exigente del proyecto: hay que levantar a la vez un servidor DNS autoritativo con TTL manipulable y un servidor HTTP, correlacionar lo que llega a ambos con el payload que lo disparó, y mantener ese estado mientras el motor sigue disparando. `miekg/dns` junto a `net/http` en el mismo binario, con goroutines y un mapa protegido, es exactamente eso — y es lo que hace que la herramienta se despliegue en un VPS con un `scp` y nada más.

La segunda razón es el **DNS rebinding**, que exige un resolver propio que responda distinto en la primera y la segunda consulta. Eso es servidor DNS con lógica de estado, no una librería cliente.

Y la tercera es el control fino de la petición saliente: `net/http` con `Transport` y `DialContext` propios permite forzar la resolución, inspeccionar el `net.Conn` y construir peticiones malformadas a propósito — y, cuando hace falta una petición que `net/http` se niega a emitir, bajar a `net.Conn` y escribir los bytes a mano sin salir del mismo programa.

# Arquitectura

El núcleo es el **evaluador de la retícula**: entra el perfil de la primitiva, sale la lista ordenada de objetivos alcanzables y los veredictos de los que no lo son. Es una función pura y es donde vive el valor diferencial.

```mermaid
flowchart TB
  PERF["Perfil de la primitiva<br/>dest · scheme · method · header<br/>body · redirect · response"] --> RET
  subgraph nucleo["Núcleo puro · sin red"]
    RET["Evaluador de la retícula<br/>capacidades × objetivos"]
    ALC["Objetivos alcanzables<br/>ordenados por impacto"]
    NOALC["Veredictos de NO alcanzable<br/>con la capacidad que falta"]
    BYP["Generador de bypasses<br/>parser differential · IPv6 · encoding"]
    RET --> ALC
    RET --> NOALC
    ALC --> BYP
  end
  FING["Huella del cliente HTTP<br/>3 sondas malformadas"] -.selecciona bypass.-> BYP
  BYP --> EMIT
  subgraph EMIT["Emisor · adaptadores"]
    E1["net/http con Transport propio"]
    E2["net.Conn crudo<br/>peticiones que http rechaza"]
    E3["Rate limit por objetivo"]
  end
  EMIT --> TGT(["Objetivo"])
  subgraph OOB["Canal OOB autoalojado"]
    D["DNS autoritativo<br/>miekg/dns · TTL corto"]
    H["HTTP receptor"]
    CORR["Correlador<br/>subdominio único ↔ payload"]
    D --> CORR
    H --> CORR
  end
  TGT -.interacción.-> OOB
  REB["Motor de rebinding<br/>1ª respuesta legal · 2ª interna"] --- D
  CORR --> REP
  EMIT --> REP["Informe<br/>PoC + capacidad usada + evidencia"]
  NOALC --> REP
  FALTA["Modo «qué me falta»<br/>capacidad → objetivo desbloqueado"] --- NOALC
```

La decisión estructural: **el subdominio único por payload** es lo que hace que la correlación exista. Sin él, el OOB dice «algo llegó» y el informe no vale; con él, dice qué payload concreto lo logró, que es lo que un triador necesita.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Servidor DNS del OOB | `github.com/miekg/dns` | Servidor autoritativo con control total del TTL y lógica por consulta: es el requisito del rebinding, no un extra | Delegar en `interactsh` público — le mandas a un tercero la prueba de la vulnerabilidad del cliente |
| Receptor HTTP | `net/http` en el mismo binario | Un solo proceso que se despliega con un `scp` en un VPS; el estado de correlación vive en memoria compartida | Dos servicios separados — complica el despliegue y rompe la correlación |
| Correlación | Subdominio único por payload + mapa con `sync.RWMutex` | El identificador viaja en el nombre DNS, que es lo único que sobrevive en un ciego | Correlación por tiempo de llegada — se rompe con dos payloads concurrentes |
| Emisión de peticiones | `net/http` con `Transport` y `DialContext` propios, y caída a `net.Conn` crudo | Forzar resolución y emitir peticiones malformadas que `net/http` normaliza o rechaza | Solo `net/http` — su normalización elimina justo lo que el bypass necesita |
| Parsing de URL | `net/url` **más** un parser propio laxo | El ataque **es** la diferencia entre dos parsers; hace falta poder representar lo que `net/url` rechaza | Solo `net/url` — es el parser correcto, y por eso no puede expresar el bypass |
| Direcciones | `net/netip` | Clasificar un destino como interno (RFC1918, link-local, loopback, IPv6 ULA) es trabajo de tipos, no de strings | Comparar strings — falla con todas las representaciones alternativas, que son el punto |
| Retícula de capacidades | Tabla de datos en YAML embebida con `embed` | Un objetivo nuevo —o un requisito que cambia, como el de IMDS— es una entrada de datos, no código | `switch` en el código — cada cambio de la nube obliga a recompilar |
| Cadencia | `x/time/rate` por objetivo | El escaneo interno por SSRF es el momento ruidoso; presupuesto explícito y registrado | Sin límite — barrido interno inadvertido, que es el riesgo de alcance del proyecto |
| Evidencia | `log/slog` JSON + PoC reproducible | El informe necesita la petición exacta, la capacidad usada y la evidencia OOB enlazadas | Captura de pantalla — no es reproducible y el triador la rechaza |
| CLI | `spf13/cobra` | `profile`, `probe`, `listen`, `report` | Flags a mano |

# Plan de implementación por fases

1. **Retícula y perfil (días 1-5).** El modelo de capacidades, la tabla de objetivos en YAML y el evaluador puro, con sus veredictos de "no alcanzable" y el modo «qué me falta». Sin red. Al final de la fase la herramienta ya responde la pregunta que ninguna otra responde.
2. **Canal OOB (días 6-12).** DNS autoritativo y receptor HTTP en un binario, subdominio único por payload y correlación. Criterio: dos payloads concurrentes producen dos evidencias inequívocamente distinguibles.
3. **Emisor y bypasses (días 13-20).** `Transport` propio, caída a `net.Conn`, generador de representaciones por divergencia de parser y la huella del cliente objetivo.
4. **Cobertura cloud y rebinding (días 21-26).** IMDSv1/v2 con su detección de régimen y su límite de saltos, GCP, Azure, kubelet; y el rebinding con TTL corto.
5. **Escaneo con presupuesto, PoC y entregable (días 27+).** Sondeo interno explícito y limitado, informe reproducible y la detección del salto de red.

# Cosas a tener en cuenta

> [!warning]+ Confirmar un ciego puede tocar a terceros
> Un payload que resuelve a un dominio que controlas es limpio. Uno que aprovecha la primitiva para barrer los rangos internos del cliente es un escaneo interno con todas sus consecuencias —ruido, IDS, y potencialmente tocar sistemas fuera de alcance—. <mark style="background: #FF5582A6;">El escaneo por SSRF tiene que ser explícito, con presupuesto y registrado</mark>, nunca un efecto colateral de la confirmación.

- **IMDSv2 no es un reto a superar siempre.** Si la primitiva no da método y cabecera, no hay *handshake* posible, y forzarlo es perder el tiempo. Reportar la limitación es parte del trabajo; fingir que se intentó, no.
- **El OOB propio necesita infraestructura del pentester.** Un dominio y un DNS que controles, documentados como tuyos —igual que el receptor de correo del `dyetrace` (03)—, nunca montados sobre activos del cliente.
- **Los esquemas exóticos envejecen.** `gopher`, `dict` y `file` amplían el impacto, pero muchos clientes HTTP modernos ya no los siguen. Comprobar que el cliente objetivo los acepta antes de construir el payload sobre esa suposición.
- **La confusión de parser depende del backend.** El bypass que funciona contra el parser de un lenguaje falla contra otro. El motor tiene que saber —o probar— contra qué implementación juega, no asumir una universal.
- **La ausencia de interacción OOB no es ausencia de SSRF.** Con filtrado de egreso, la petición se hace y no sale. Confundir «mi servidor no recibió nada» con «no hay vulnerabilidad» es el falso negativo más caro del proyecto, y la herramienta tiene que decirlo con esas palabras.
- **El rebinding necesita que el objetivo resuelva dos veces.** Si el cliente HTTP cachea la resolución o el filtro valida y pide con la misma conexión, no hay ventana. Comprobar la cacheabilidad antes de invertir en el payload.

# Dónde se tuerce

- **Se convierte en otro lanzapayloads.** La deriva por defecto: el catálogo crece, la retícula se queda sin usar, y el resultado es un `SSRFKiller` peor. La fase 1 existe para que el modelo esté antes que los payloads.
- **Se empieza por el OOB.** Es la parte técnicamente más satisfactoria —un DNS autoritativo propio— y sin la retícula produce una herramienta que confirma ciegos y no sabe qué pedirles.
- **Se asume un régimen de IMDS.** Tanto «IMDSv1 sigue vivo» como «IMDSv1 ha muerto» son falsos. La detección del régimen es parte de la cobertura cloud, no una suposición de configuración.
- **Se añade el crawler.** «Ya que detecto SSRF, busco yo los parámetros». Ahí empieza un DAST, y el proyecto se diluye.
- **Se escanea la red interna sin darse cuenta.** El riesgo real de alcance: una confirmación agresiva que acaba siendo un barrido. El presupuesto por objetivo es de la fase 5 por orden, no por importancia.

# Fuera de alcance

No es un DAST ni un *crawler*: se le entrega el punto de inyección, no lo busca. No explota más allá de demostrar el alcance (leer un endpoint de metadata, confirmar la interacción OOB); el pivote posterior hacia la red interna es otro trabajo y otro proyecto ([[06 - Cartógrafo de pivoting y alcanzabilidad]]). No implementa la cadena de post-explotación cloud una vez obtenidas las credenciales.

# El entregable

**Criterio de terminado.** En un laboratorio con SSRF filtrado y endpoints de metadata de los tres proveedores, confirma el ciego mediante la interacción OOB correlacionada con su payload concreto; completa el *handshake* IMDSv2 **si y solo si** la primitiva da método y cabecera, y cuando no los da lo declara con la capacidad que falta en lugar de reportar un falso negativo silencioso; detecta cuál de los dos regímenes de IMDS tiene delante en vez de asumirlo; y ante un objetivo con egreso filtrado distingue «no hay SSRF» de «hay SSRF y no puede salir».

**La métrica de impacto.** <mark style="background: #FF5582A6;">Payloads disparados hasta la confirmación, frente a un framework que lanza el catálogo completo</mark>, medido sobre las mismas primitivas del laboratorio. La forma de la cifra es «11 peticiones frente a 340», y es el argumento entero del proyecto: menos ruido, menos WAF, menos riesgo de tocar lo que no toca. La métrica de apoyo, imprescindible para que la reducción sea honesta: **cero falsos negativos** sobre los objetivos que sí eran alcanzables — una herramienta que dispara poco porque descarta de más no ha mejorado nada.

**El laboratorio.** `docker compose` con un servicio vulnerable que expone **cuatro primitivas distintas** sobre el mismo backend —solo destino, destino + cabecera, webhook completo con método y cuerpo, y una herramienta de *fetch* de agente—, más simuladores de IMDS (v1 y v2 con límite de saltos), de la metadata de GCP y de Azure. Los casos difíciles plantados: un filtro que valida con un parser y pide con otro, un cliente que cachea la resolución DNS (y por tanto es inmune al rebinding), un proxy de egreso que bloquea la salida pero no el acceso interno, y el mismo SSRF alcanzable desde el host e inalcanzable desde el contenedor.

**La demo.** El veredicto negativo, en treinta segundos, que es lo contraintuitivo y por tanto lo memorable: se le da una primitiva de solo-GET, y en vez de disparar trescientos payloads la herramienta responde *«IMDSv2: no alcanzable — falta `method` y `header`. GCP y Azure: no alcanzables — falta `header`. Alcanzable: servicios internos HTTP y confirmación OOB»*, y acto seguido confirma el ciego con once peticiones. El README abre con el problema: *tu escáner tira trescientos payloads contra una primitiva que solo permite GET; trescientos de ellos no podían funcionar*.

# Conexiones en el vault

La base está en [[01 - Introducción a SSRF]] y el caso ciego en [[04 - Blind SSRF]]; los bypasses que sistematiza, en [[05 - Evasión de defensas SSRF]] y [[01 - Bypasses básicos de filtros SSRF]]; el rebinding, en [[02 - DNS Rebinding para bypass de filtros SSRF]] e [[00 - Introducción a DNS Rebinding]]. El arsenal del que parte, en [[08 - Arsenal de herramientas SSRF]]. El OOB correlacionado por payload es el mismo patrón de marcadores del [[03 - Rastreador de flujo de datos de caja negra]], y la primitiva de *fetch* de un agente conecta con [[01 - Prompt injection y por qué no tiene parche]]. El pivote posterior, cuando lo hay, es trabajo del [[06 - Cartógrafo de pivoting y alcanzabilidad]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Orange Tsai, [*A New Era of SSRF — Exploiting URL Parsers in Trending Programming Languages*](https://www.blackhat.com/docs/us-17/thursday/us-17-Tsai-A-New-Era-Of-SSRF-Exploiting-URL-Parser-In-Trending-Programming-Languages.pdf), Black Hat USA 2017 — la base de los bypasses por confusión de parser (consultado 2026-08-04).
> - YesWeHack, [*The ultimate Bug Bounty guide to exploiting SSRF vulnerabilities*](https://www.yeswehack.com/learn-bug-bounty/server-side-request-forgery-ssrf) — estado del arte de explotación 2026, incluido el *method-aware* de IMDSv2.
> - AWS, [*Configure instance metadata options for new instances*](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-IMDS-new-instances.html) y [*Transition to using IMDSv2*](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/instance-metadata-transition-to-version-2.html) — el requisito real del token (`PUT` + cabecera de TTL), el **límite de saltos** por defecto, el valor por defecto y la aplicación a nivel de cuenta, y el hecho de que cambiarlo no afecta a las instancias existentes (consultado 2026-12-28).
> - AWS, [*Set IMDSv2 as default for all new instance launches in your account*](https://aws.amazon.com/about-aws/whats-new/2024/03/set-imdsv2-default-new-instance-launches) — el anuncio del defecto por cuenta y de que los tipos de instancia nuevos solo ofrecen IMDSv2.
> - ProjectDiscovery, [`interactsh`](https://github.com/projectdiscovery/interactsh) — el modelo de OOB que `farside` autoaloja en vez de delegar en un tercero.
