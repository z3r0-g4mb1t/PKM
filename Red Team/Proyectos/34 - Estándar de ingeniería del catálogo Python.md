---
tags:
  - Proyectos
  - Python
  - Pentesting
Descripción: "El estándar común de los proyectos Python del catálogo: stack, arquitectura por defecto, huella de cliente que la defensa de 2026 ya fingerprintea, y qué convierte un repo en portfolio"
Fecha de actualización: 2026-12-27
Nota previa: "[[33 - Medidor de cobertura de telemetría en la nube]]"
Nota siguiente: "[[35 - Estándar de ingeniería del catálogo Go]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Referencia
Esfuerzo: —
---

Las notas de proyecto del catálogo Python (de la [[17 - Planificador de presupuesto de cracking]] a la [[33 - Medidor de cobertura de telemetría en la nube]]) repetían como nota al pie una línea sobre el stack común. Esta nota desarrolla esa línea y añade lo que faltaba: la **huella de cliente** que las defensas de 2026 fingerprintean antes de mirar el payload, y la **disciplina de portfolio** que separa un repo que un reclutador abre de uno que cierra.

No es una nota de proyecto. Es el contrato que todas firman.

# Qué hace que un proyecto del catálogo valga

El criterio de admisión es duro a propósito, porque el error por defecto es construir lo que ya existe mejor hecho.

<mark style="background: #ADCCFFA6;">Un proyecto entra en el catálogo solo si responde una pregunta que las herramientas actuales no responden</mark> — no si hace más rápido lo que otra ya hace. Un escáner de puertos no entra: `nmap` y `masscan` llevan veinte años puliéndolo, nadie va a usar el tuyo y el repo no demuestra nada salvo que sabes abrir sockets. Un wrapper de `sqlmap` tampoco. Lo que entra es la pregunta que el operador se hace y ninguna herramienta contesta: *¿esta arista de BloodHound existe de verdad?* ([[24 - Verificador de rutas de Active Directory]]), *¿qué fracción de los hashes cae con cada ataque?* ([[17 - Planificador de presupuesto de cracking]]), *¿bajo esta configuración concreta del sandbox, hay camino?* ([[19 - Constructor de escapes de plantillas]]).

El filtro práctico, antes de escribir una línea:

| Pregunta | Si la respuesta es… |
| - | - |
| ¿Qué herramienta hace esto hoy? | «Ninguna» → sigue. «Una peor» → **para**: mejora la existente con un PR, es más valioso |
| ¿Por qué no lo ha hecho nadie? | «Es difícil» → sigue. «No hace falta» → para |
| ¿Qué cifra vas a poder enseñar? | Si no hay cifra, no hay proyecto: hay una demo |
| ¿Lo usarías tú en un engagement real? | Si la respuesta es «lo usaría si estuviera terminado», mal: lo usarías desde la fase 1 o no lo usarás nunca |

> [!warning]+ El proyecto genérico es peor que ningún proyecto
> Un repo de «escáner de vulnerabilidades web» en un portfolio de pentester dice *no sé distinguir un problema real de un ejercicio*. Resta. El catálogo se diseñó entero contra ese fallo: cada nota tiene una sección «Qué existe ya y dónde se queda corto» precisamente porque el hueco hay que **demostrarlo**, no suponerlo.

# El stack transversal

No es una lista de modas: cada pieza resuelve un problema concreto que aparece en los catorce proyectos.

| Capa | Elección | El porqué senior |
| - | - | - |
| Entorno y lock | `uv` | Resuelve e instala en segundos y produce un `uv.lock` reproducible. En un proyecto de seguridad el lock **es** parte del artefacto: un resultado que no se puede reproducir con las mismas versiones no es evidencia |
| Lint y formato | `ruff` | Un solo binario para lo que antes eran `flake8` + `isort` + `black`; en CI pasa de segundos a milisegundos, y eso decide si el hook pre-commit sobrevive |
| Tipos | `mypy --strict` | En herramientas ofensivas el bug caro es el silencioso: un `None` que se cuela y convierte un «no vulnerable» en un falso negativo. `--strict` desde el commit 1, no «a ver si luego» |
| Test | `pytest` + `Hypothesis` | Lo que estos proyectos verifican son **invariantes**, no ejemplos: que el keyspace crece con la longitud, que una Deny siempre gana a una Allow posterior. Tres casos de ejemplo no cubren eso; la generación dirigida sí, y además *minimiza* el contraejemplo |
| Modelo de datos | `pydantic` v2 | Los contratos entre fases (`TokenSample → RecoveredState → Prediction`) son el sitio donde un pipeline se rompe en silencio. Validación en la frontera y `frozen=True` en el dominio |
| CLI | `Typer` | Subcomandos tipados y `--help` gratis, pero sobre todo testeable con `CliRunner` sin lanzar procesos — la CLI entra en la suite |
| Salida | `rich` | Tablas y progreso legibles para el operador |
| Trazas | `structlog` | JSON estructurado. **No es higiene, es la evidencia del informe**: un hallazgo sin traza reproducible no se sostiene en una reunión de cierre |
| Distribución | `uv tool` / `pipx` | Instalación aislada de la herramienta, sin contaminar el entorno del operador ni pelearse con el `python` del sistema |

> [!important]+ `structlog` no es logging, es cadena de custodia
> Los proyectos que producen hallazgos ([[21 - Diferenciador de autorización multi-identidad]], [[23 - Envenenador de caché por confusión de clave]], [[29 - Diferenciador de parseo WAF ↔ aplicación]]) tienen que poder responder *«¿qué enviaste exactamente y qué volvió?»* meses después. Traza estructurada, append-only, con la petición cruda y la respuesta cruda. Es lo que convierte «creo que encontré un bypass» en un hallazgo defendible.

# La arquitectura por defecto, y cuándo no usarla

Casi todos los proyectos del catálogo comparten una forma: un **núcleo puro y determinista** rodeado de adaptadores sucios. No es dogma de *clean architecture*; es que el valor de estas herramientas está en una decisión (¿es explotable? ¿cuál es el plan? ¿existe esta arista?) y esa decisión tiene que poder testearse **sin red, sin GPU y sin un dominio de AD**.

```mermaid
classDiagram
  class Dominio {
    <<puro, determinista>>
    +decidir(entrada) Veredicto
  }
  class PuertoEntrada {
    <<interface>>
    +recoger() Datos
  }
  class PuertoSalida {
    <<interface>>
    +emitir(Veredicto)
  }
  class AdaptadorRed {
    +recoger() Datos
  }
  class AdaptadorOffline {
    +recoger() Datos
  }
  class AdaptadorInforme {
    +emitir(Veredicto)
  }
  Dominio ..> PuertoEntrada : usa
  Dominio ..> PuertoSalida : usa
  PuertoEntrada <|.. AdaptadorRed
  PuertoEntrada <|.. AdaptadorOffline
  PuertoSalida <|.. AdaptadorInforme
  note for AdaptadorOffline "El que hace la suite\nejecutable sin objetivo"
```

El patrón que más se repite es **Strategy** sobre el paso central: los solvers de PRNG en [[20 - Auditor de predicción de tokens de sesión]], los ataques MIA en [[27 - Auditor de inferencia de pertenencia]], los backends de temporización en [[18 - Discriminador de oráculos temporales]]. Todos declaran la misma interfaz y se prueban por hipótesis, ordenados por coste.

<mark style="background: #FFB8EBA6;">El adaptador offline no es un extra de testing: es un requisito de producto.</mark> Los proyectos de AD ([[24 - Verificador de rutas de Active Directory]], [[28 - Cartógrafo de abuso de delegación Kerberos]]) necesitan modo offline porque releer descriptores contra un DC es una actividad enumerable; el modo «trabaja sobre el export» reduce ruido *y* hace la herramienta demostrable sin laboratorio.

**Cuándo no aplicarla**: [[29 - Diferenciador de parseo WAF ↔ aplicación]] y [[30 - Cazador de cadenas de gadgets pickle]] son fuzzers, y la arquitectura de un fuzzer es la de `Hypothesis` —estrategia + oráculo + *shrinking*—, no la hexagonal. Forzar puertos y adaptadores ahí añade capas sin comprar nada.

# La huella de cliente: lo que la defensa de 2026 ve antes del payload

Esta es la capa que faltaba en todo el catálogo, y la que más cambia el diseño.

Ocho de los proyectos llevan `httpx` como transporte contra objetivos de producción. En 2026 eso ya no es neutral: <mark style="background: #FF5582A6;">el WAF te clasifica por la huella del cliente antes de evaluar lo que envías</mark>. AWS WAF incorporó **JA4** en marzo de 2025 y permite agregar reglas de tasa por huella JA3/JA4; Cloudflare usa señales JA4 en su WAF y en Bot Management, donde además cruza la huella TLS con el `User-Agent` declarado — un `User-Agent` de Chrome con un JA4 de Python es la discrepancia más barata de detectar que existe.

El detalle que arruina el trabajo sin avisar:

> [!danger]+ Activar HTTP/2 en httpx no cambia tu JA4
> JA4 lee **solo el primer valor de ALPN** del `ClientHello`. Con `http2=True` en `httpx`, la huella sigue declarando `h1`. Es decir: crees que te pareces a un navegador porque negocias HTTP/2, y la huella dice lo contrario. Verificado contra Chrome 156/157, que emiten el mismo JA4 y el mismo hash HTTP/2 entre versiones — o sea, hay un objetivo estable al que parecerse, y `httpx` no lo alcanza por configuración.

Consecuencias por proyecto, en orden de gravedad:

- **[[29 - Diferenciador de parseo WAF ↔ aplicación]]** es el más expuesto, y de forma irónica: su núcleo es *enviar bytes crudos* para que la librería no «arregle» la malformación, y un cliente crudo es el más fingerprinteable que existe. Si el WAF bloquea por JA4 antes de parsear, el doble oráculo mide la huella, no la discrepancia de parseo. **El fingerprint del cliente es una variable de control del experimento**, no un detalle de despliegue.
- **[[21 - Diferenciador de autorización multi-identidad]]**: N sesiones concurrentes desde una IP, con la misma huella TLS, autenticándose contra la misma API, es el patrón canónico que dispara bot management y los límites por cuenta. Sin control de concurrencia y de origen, los resultados posteriores son falsos negativos por *throttling*, no por autorización correcta.
- **[[18 - Discriminador de oráculos temporales]]**, **[[23 - Envenenador de caché por confusión de clave]]**, **[[26 - Modelador de máquina de estados OAuth-OIDC]]**: menos crítico porque suelen operar contra un objetivo autorizado y con volumen bajo, pero el fingerprint explica picos de latencia y 403 que de otro modo se atribuyen al fenómeno que se está midiendo.

Qué hacer con ello, como decisión de arquitectura del catálogo:

1. **El transporte es un puerto, no una importación.** Ningún proyecto debe llamar a `httpx` desde el dominio. Detrás del puerto caben `httpx` (rápido, para laboratorio), `curl_cffi` o un cliente con `uTLS` (huella de navegador, para producción) y el cliente de bytes crudos del fuzzer.
2. **Medir la propia huella es una *feature*, no una precaución.** Un subcomando `fingerprint` que reporta el JA4/JA4H que emite la herramienta vale más en una demo que tres funciones de ataque: demuestra que entiendes al defensor.
3. **Distinguir el 403 del WAF del 403 de la aplicación.** Es la misma disciplina del doble oráculo de la nota 29, generalizada a todo el catálogo: un rechazo sin clasificar envenena cualquier medición.

La doctrina detrás de esto vive en [[08 - Cómo te ve el defensor]] y [[27 - Evasión en recon y fuzzing]]; el caso concreto de atravesar la capa, en [[28 - Origen real tras WAF, CDN y balanceadores]].

# El entregable de portfolio

Un proyecto terminado y un proyecto presentable no son lo mismo. Las notas tienen «Criterio de terminado» para lo primero; esto es lo segundo, y cada nota lo instancia con su cifra concreta.

## La métrica de impacto

<mark style="background: #8000E1A6;">Si el proyecto no produce una cifra, no hay nada que enseñar.</mark> «Hice una herramienta que verifica rutas de BloodHound» no dice nada; «poda el 23 % de las aristas de un dominio de 4.000 objetos, todas verificadas contra el descriptor real» es un resultado. La métrica tiene tres propiedades obligatorias:

- **Es del dominio, no del código.** Cobertura de tests y líneas no son métricas de impacto. Falsos positivos eliminados, tasa de bypass, peticiones ahorradas para la misma fiabilidad, sí.
- **Tiene un punto de comparación.** Contra la herramienta actual, contra el método manual, o contra la propia línea base del proyecto.
- **Se mide en el laboratorio reproducible**, no en el engagement del cliente, que no se puede publicar.

## El laboratorio reproducible

Es parte del entregable, no del `tests/`. Un `docker compose up` que levanta el objetivo vulnerable y deja la herramienta lista para correr contra él. Sin eso, nadie reproduce la cifra y el proyecto es una afirmación.

Concreta por familia: ModSecurity + CRS delante de una app vulnerable (29), Varnish o nginx como caché inversa (23), Keycloak (26), GOAD o `samba` para AD (24, 28), un `venv` con dependencias fijadas (30), un servicio que emite tokens con `random` (20).

> [!important]+ El laboratorio es lo primero que se construye, no lo último
> El orden natural —escribir la herramienta y luego montar con qué probarla— es el que mata estos proyectos. Sin objetivo contra el que medir desde la semana 1, el desarrollo se vuelve especulativo y el «walking skeleton» de la fase 1 no atraviesa nada.

## El README en treinta segundos

Es lo que decide si se abre el código. Orden no negociable:

1. **Una frase con el problema**, no con la solución. «Las rutas de BloodHound incluyen falsos positivos porque solo ingiere ACEs Allow» antes que «herramienta de verificación de rutas».
2. **La cifra**, arriba, en negrita.
3. **Un asciinema o GIF** de treinta segundos: comando → salida real. No un vídeo de cinco minutos.
4. **Cómo reproducirlo**: las tres líneas del laboratorio.
5. **Qué *no* hace**, honestamente. La sección «Fuera de alcance» de la nota, traducida. Un repo que declara sus límites se lee como trabajo de ingeniero; uno que promete todo, como marketing.
6. La arquitectura y el porqué, al final, para quien siga leyendo.

La demo enseña **el caso difícil**, no el fácil: el veredicto «no explotable» fundamentado de [[19 - Constructor de escapes de plantillas]] impresiona más que el escape clásico, porque el negativo razonado es lo que ninguna lista de payloads sabe dar.

# Riesgo, publicación y divulgación

No todos los proyectos se publican igual. Tres niveles:

| Nivel | Proyectos | Disciplina |
| - | - | - |
| Publicable entero | 17, 18, 21, 22, 23, 24, 26, 27, 28, 33 | Repo público. El lab y la métrica se publican con él |
| Publicable con el arma fuera | 19, 20, 25, 29, 31, 32 | El motor sí; el corpus de gadgets efectivos, las cadenas que funcionan, los bypasses minimizados y las inyecciones que acertaron contra un agente real, no. Se publica el **método**, no la munición |
| Divulgación previa | 30 | Una cadena de gadgets nueva en una librería popular **es** una vulnerabilidad de supply chain. Se reporta al mantenedor y se espera; publicar antes es hacer daño con tu nombre encima |

Transversal a los tres: las notas que producen primitivas de acceso no autorizado ([[20 - Auditor de predicción de tokens de sesión]] predice el token de reset de otro; [[21 - Diferenciador de autorización multi-identidad]] toca objetos ajenos; [[31 - Inferencia de Conditional Access en Entra ID]] enumera identidades) solo se ejecutan dentro del alcance firmado que impone el [[00 - Guardián de alcance para engagements]], y bajo las reglas de [[01 - Reglas, legalidad y conducta]]. El repo público debe decirlo en el README, no en el `LICENSE`.

Licencia: permisiva (MIT/Apache-2.0) para los del primer nivel, porque el objetivo es que se use y se cite. Para los del segundo, la licencia no es el control — el control es qué no subes.

# Dónde se tuercen estos proyectos

Los cuatro modos de fallo que se repiten, y que no son técnicos:

- **La fase 3 nunca llega.** En casi todas las notas, el valor diferenciador está en la fase 3 (el modelo de *yield*, el backend timeless, z3, el grafo de procedencia) y las fases 1-2 son infraestructura. El patrón de fracaso es pulir las fases 1-2 hasta que se acaba el tiempo. **Contramedida**: el walking skeleton de la semana 1 se hace feo a propósito, y la fase 3 se empieza con la 2 a medias.
- **El alcance se ensancha por la rama fácil.** «Ya que tengo el grafo, añado Azure»; «ya que parseo Sigma, hago un conversor». Cada nota tiene «Fuera de alcance» por esto. Lo que está fuera, está fuera hasta que el criterio de terminado se cumpla.
- **La herramienta funciona solo en el laboratorio.** Es el fallo que la sección de huella de cliente previene: el lab no tiene WAF, ni bot management, ni jitter, ni sesiones que caducan. Un proyecto que no se ha probado contra algo que se defiende no ha demostrado nada.
- **Se mide lo que es fácil de medir.** El sesgo hacia la métrica cómoda (peticiones por segundo) y en contra de la cara pero relevante (falsos positivos eliminados, verificados a mano uno a uno). La métrica incómoda es la que vale.

# Conexiones en el vault

Rige sobre el tramo Python del catálogo, hoy **contiguo y sin excepciones**: de la [[17 - Planificador de presupuesto de cracking]] a la [[33 - Medidor de cobertura de telemetría en la nube]], más esta misma nota. El [[16 - Explotador unificado de inyección SQL y NoSQL]] ocupaba un hueco dentro de este rango siendo un proyecto en Go; la renumeración del 2026-12-28 lo movió a la cola del tramo Go, que es donde le corresponde. Su gemela para el tramo Go es el [[35 - Estándar de ingeniería del catálogo Go]], que no repite lo común de aquí (criterio de admisión, métrica de impacto, laboratorio y niveles de publicación) y añade lo propio del lenguaje: la línea que decide Go frente a Python, el tiempo virtualizado como herramienta de test y la huella doble —red y binario— de una herramienta que se deja en el host del cliente. La capa de huella de cliente se apoya en [[08 - Cómo te ve el defensor]], [[27 - Evasión en recon y fuzzing]] y [[28 - Origen real tras WAF, CDN y balanceadores]]; la disciplina de publicación, en [[01 - Reglas, legalidad y conducta]].

> [!info]+ Fuentes
> - AWS, [AWS WAF adds JA4 fingerprinting and aggregation on JA3/JA4 for rate-based rules](https://aws.amazon.com/about-aws/whats-new/2025/03/aws-waf-ja4-fingerprinting-aggregation-ja3-ja4-fingerprints-rate-based-rules/) (marzo 2025) — la huella como control de primera clase en un WAF gestionado (consultado 2026-12-27).
> - Cloudflare, [JA4 signals](https://blog.cloudflare.com/ja4-signals/) y [JA3/JA4 fingerprint](https://developers.cloudflare.com/bots/concepts/ja3-ja4-fingerprint/) — uso en WAF y Bot Management, y el cruce huella ↔ `User-Agent`.
> - ScrapingBee, [Bypassing JA4 Fingerprinting in Python with curl_cffi and uTLS](https://www.scrapingbee.com/blog/how-to-bypass-ja4-fingerprint-in-python/) — la medición de que `httpx` con `http2=True` sigue declarando `h1` en el JA4, por leerse solo el primer ALPN.
> - FoxIO, [JA4+ network fingerprinting](https://blog.apnic.net/2023/11/22/ja4-network-fingerprinting/) — definición de JA4/JA4H y su licencia (FoxIO License para JA4H/JA4S, relevante si el proyecto es comercial).
