---
tags:
  - Proyectos
  - Go
  - Web/Red-Team
  - Recon
  - Tipo/Proyecto
Descripción: "Consume la salida de tu recon y la prioriza por frescura y anomalía, para atacar la fatiga de alertas y encontrar lo que el defensor aún no ha endurecido"
Fecha de actualización: 2026-12-28
Nota previa: "[[08 - Escáner de seguridad de servidores MCP]]"
Nota siguiente: "[[10 - Cazador de SSRF moderno]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 4
Esfuerzo: 3-4 semanas
Lenguaje: Go
---

**Nombre propuesto**: `fresheye`

Una pasada de recon sobre un programa de *bug bounty* serio escupe miles de líneas: subdominios, IPs, puertos, tecnologías, certificados. Mirarlas todas es inviable, y volver a mirarlas dos semanas después para ver qué ha cambiado es un ejercicio de fuerza de voluntad que casi nadie hace. Ahí está el problema, porque <mark style="background: #FFB86CA6;">lo que paga en bug bounty no es el activo que lleva un año expuesto —ese ya lo miró todo el mundo— sino el que apareció ayer, antes de que el defensor lo endurezca</mark>. En 2025, entre el 73 % y el 74 % de las organizaciones atribuyeron algún incidente a un activo de cara a internet que no sabían que tenían.

# El problema que resuelve

Las herramientas de descubrimiento son excelentes y están saturadas: `amass`, `subfinder`, `httpx`, `nuclei` resuelven de sobra el *"¿qué hay ahí fuera?"*. Ninguna resuelve el <mark style="background: #ADCCFFA6;">*"¿qué de todo esto merece mi atención ahora mismo?"*</mark>. El resultado es un fichero de 4.000 líneas y ningún criterio para priorizar más allá del instinto, que no escala ni se transmite a un compañero.

`fresheye` no añade otra fuente de descubrimiento al montón. Añade la capa que falta encima: la que <mark style="background: #8000E1A6;">convierte el volcado de recon en una lista corta de "mira esto primero"</mark>.

# Alcance del proyecto

Consume la salida del pipeline de recon que ya usas y construye un **modelo temporal** de la superficie. Tres capas:

- **Ingesta y baseline.** Normaliza y deduplica la salida heterogénea de las herramientas en un modelo único de activo (host, puerto, servicio, tecnología, certificado, `CNAME`), y le pone a cada uno marca de *primera vez visto* y *última vez visto*. Ese registro temporal es lo que ninguna herramienta de descubrimiento guarda.
- **Diff entre pasadas.** Qué apareció, qué cambió (un puerto nuevo, una tecnología que subió —o bajó— de versión, un `CNAME` que ahora apunta a otro sitio) y qué desapareció. El ciclo es el de cualquier monitorización seria: establecer baseline, detectar cambios contra él, enriquecer, y re-baselinar para que el estado nuevo sea la referencia.
- **Puntuación por frescura y anomalía.** Frescura es lo recién aparecido. Anomalía es lo que se sale del patrón de la **propia** superficie, calibrado contra la población observada —el mismo principio que usa el detector de señuelos (05): un umbral fijo no significa nada, la señal solo existe frente a la normalidad del objetivo—.

Señales de anomalía que suben la prioridad:

| Señal | Por qué merece mirarse antes |
| --- | --- |
| Puerto de gestión (22, 3389, 5985) donde el patrón es 443 | Superficie de administración expuesta que rompe la norma del resto de activos |
| Certificado de una CA distinta de la corporativa habitual | *Shadow IT*, un activo montado fuera del proceso, o infraestructura de un tercero |
| `CNAME` colgante hacia un recurso sin reclamar | Candidato directo a *subdomain takeover* |
| Tecnología obsoleta o en fin de vida | Superficie con CVEs conocidas donde el defensor no ha llegado |
| Subdominio que rompe el patrón onomástico (`dev-`, `staging-`, un panel) | Entornos de pre-producción, típicamente menos endurecidos |
| Activo en un ASN o *cloud* distinto del habitual | Posible subsidiaria, adquisición reciente o proveedor fuera del inventario |

# Funcionalidades principales

| Funcionalidad | Detalle |
| --- | --- |
| Modelo de activo con historia | Cada activo recuerda cuándo se vio por primera y última vez; la frescura es una propiedad, no una conjetura |
| Ingesta agnóstica de herramienta | Consume JSON de `httpx`/`nuclei`, listas de `amass`/`subfinder` y feeds de CT; no obliga a cambiar de pipeline |
| Diff con clasificación de cambio | Distingue "activo nuevo" de "activo que mutó" de "activo que se cayó" — cada uno pide una acción distinta |
| Scoring calibrado y explicado | La prioridad se justifica señal a señal; el operador ve por qué algo subió, y puede discrepar |
| Filtro de alcance de primera clase | Cruza contra el scope declarado y no prioriza lo que no se puede tocar |
| Exportación a cola de trabajo | La lista corta sale en un formato que alimenta el siguiente paso (fuzzing, nuclei dirigido, revisión manual) |

# Funcionalidades secundarias

- **Perfil de la superficie** como artefacto propio: la distribución real de puertos, CAs, tecnologías y patrones de nombre del objetivo. Es el subproducto de la calibración y responde sola a la pregunta «¿qué es normal aquí?».
- **Agrupación de activos por "cohorte de despliegue"**: activos que aparecieron juntos, con la misma tecnología y la misma CA, suelen ser el mismo proyecto. Priorizar el grupo en vez del host ahorra la mitad del trabajo.
- **Marcado de lo ya revisado**, con fecha y veredicto. La fatiga de alertas no se arregla solo priorizando: se arregla **dejando de mostrar** lo que ya miraste y no cambió.
- **Alerta de reaparición**: un activo que desapareció y vuelve es más interesante que uno nuevo, porque suele ser un despliegue restaurado sin el endurecimiento que tenía.
- **Export del razonamiento** para el informe de bug bounty: «este activo apareció el día X, es el único del programa con el puerto Y abierto, y su certificado no es de la CA corporativa» es contexto que sube la severidad percibida de un hallazgo.

# Casos de uso y actores

**Actores:**

- **Bug hunter con un programa grande y de larga duración**, el caso canónico: el valor está en volver cada semana y ver solo lo que cambió.
- **Pentester con una ventana corta** que necesita decidir dónde gastar los tres días que tiene.
- **Equipo de dos o tres cazadores** compartiendo objetivo, donde el marcado de «ya revisado» evita duplicar trabajo.
- **Equipo de ASM del cliente** (uso defensivo): el mismo modelo, aplicado a su propia superficie, sin pagar un SaaS.

**Casos de uso:**

- Tras la segunda pasada de recon sobre un programa, ver las nueve cosas que cambiaron en vez de las 4.000 que hay.
- Encontrar el `dev-` recién aparecido antes de que el equipo de plataforma le ponga el WAF delante.
- Justificar en un reporte por qué ese activo merecía atención, con su historia temporal.
- Dejar de mirar por tercera vez los mismos 300 hosts que ya se descartaron hace un mes.

# Qué existe ya y dónde se queda corto

El **Attack Surface Management** comercial (CyCognito, Censys ASM, Recorded Future y compañía) hace exactamente este ciclo —baseline, detección de cambios, enriquecimiento, priorización— y lo hace bien. Pero es <mark style="background: #FF5582A6;">producto SaaS, caro y opaco, y está diseñado para el defensor que vigila su propia superficie</mark>, no para el pentester o el bug hunter que trabaja la superficie de un objetivo autorizado. Para ese perfil no hay equivalente: una herramienta CLI, local y offline, que corra sobre su propio pipeline sin mandar la superficie del cliente a un tercero.

Hay además una diferencia de criterio, no solo de empaquetado. El ASM prioriza por *explotabilidad* y *actividad de amenaza* genéricas; <mark style="background: #FFB8EBA6;">`fresheye` prioriza por frescura y por anomalía respecto al patrón propio</mark>, que es la señal que de verdad busca el cazador y la que se pierde en el ruido de una lista plana.

# Lo que la defensa de 2026 te va a romper

Dos cambios del ecosistema de certificados, ninguno pensado contra ti, invalidan parte del diseño original. Son el mejor ejemplo del catálogo de por qué una herramienta de recon caduca sola.

> [!danger]+ «Certificado reemitido» ha dejado de ser una señal
> La versión anterior de esta nota contaba la reemisión de un certificado entre las señales de cambio. Eso era razonable con certificados de 398 días y ha dejado de serlo. El ballot **SC-081v3** del CA/Browser Forum, aprobado en 2025, escalona la vida máxima de un certificado TLS público: **200 días desde el 15 de marzo de 2026**, 100 días desde marzo de 2027 y **47 días desde marzo de 2029**; y la reutilización de la validación de dominio baja en paralelo hasta 10 días. <mark style="background: #FF5582A6;">Con certificados de 47 días, la reemisión es el estado natural de todo el parque</mark>: la automatización rota constantemente y un cambio de certificado no significa absolutamente nada. La señal que sobrevive no es *que* se reemitió, sino **qué cambió en él**: la CA, el conjunto de SAN, la clave, la plantilla. El modelo de datos tiene que guardar esos atributos y diferenciarlos, no un hash del certificado entero.
>
> El efecto secundario es peor para el otro lado del diseño: con rotaciones cada mes y medio, el **volumen de CT crece varias veces** y el ruido de fondo del que hay que extraer la señal de frescura se multiplica.

- **El transporte de CT cambió de forma, no solo de volumen.** Los logs dominantes ya no sirven `get-entries` por API: el **Static CT API** guarda el log como **tiles** planos y cacheables, servibles desde almacenamiento de objetos y CDN sin servidores de API. Let's Encrypt escribió `Sunlight`, Cloudflare su implementación `Azul`, Google tiene `TesseraCT`, y los navegadores que imponen CT ya admiten estos logs como de confianza pública. Y lo decisivo: Let's Encrypt **apagó sus logs RFC 6962** —solo lectura el 30 de noviembre de 2025, apagado el 28 de febrero de 2026—. Un ingestor escrito contra RFC 6962 no es que sea lento: es que apunta a logs que se están apagando. La buena noticia es que el formato nuevo es más fácil de consumir, no menos: un *tile* es un fichero estático que se descarga con un `GET` y se cachea.
- **Los activos recién aparecidos ya nacen endurecidos.** La premisa «el defensor aún no ha llegado» asumía despliegues manuales. En un objetivo con plataforma madura, un subdominio nuevo entra con WAF, con cabeceras y con su registro en el inventario desde el primer `terraform apply`. <mark style="background: #8000E1A6;">La frescura sigue valiendo, pero su valor depende de la madurez de la plataforma del objetivo</mark>, y eso se puede **medir**: si los últimos veinte activos nuevos nacieron todos con el mismo WAF, la señal de frescura de ese programa vale poco y conviene decirlo en vez de seguir priorizando por ella.
- **El ruido de CT incluye activos que no son del objetivo.** Ya estaba en la nota y se agrava con el volumen: certificados de CDN, de SaaS de terceros y de subsidiarias fuera del programa. El filtro de alcance no es una comprobación final, es parte de la ingesta.

# Por qué Go

Por el perfil del trabajo, que es **mucha E/S y poco cálculo**. Ingerir decenas de miles de líneas de JSON de varias herramientas, descargar y verificar cientos de *tiles* de CT en paralelo, y resolver un montón de consultas DNS es exactamente lo que las goroutines resuelven bien, y lo que en Python exige meterse en `asyncio` para la mitad del código.

El segundo motivo es el ecosistema: **el pipeline de recon cuyo volcado se consume ya es Go** —`subfinder`, `httpx`, `nuclei`, `katana`, `amass`—, así que la herramienta se integra en el mismo flujo, con los mismos formatos y el mismo estilo de CLI, y se instala igual. Y el tercero es `crypto/x509` en la biblioteca estándar: parsear certificados, extraer SAN, emisor y clave sin dependencias es stdlib, y es la mitad del enriquecimiento.

# Arquitectura

El núcleo es un **modelo temporal de activos** más un motor de puntuación calibrada, ambos puros. Las fuentes son adaptadores, y la decisión que gobierna todo es que **la herramienta nunca genera tráfico hacia el objetivo**: solo consume lo que otras produjeron.

```mermaid
flowchart TB
  subgraph ING["Ingesta · adaptadores · sin tráfico al objetivo"]
    I1["httpx / nuclei<br/>JSON streaming"]
    I2["subfinder / amass<br/>listas"]
    I3["CT tiles<br/>Static CT API · GET + caché"]
    I4["Pasada anterior<br/>baseline"]
  end
  ING --> NORM["Normalizador y deduplicador<br/>→ modelo de activo único"]
  NORM --> SCOPE["Filtro de alcance<br/>YAML de scopeguard · 00"]
  SCOPE --> NUC
  subgraph nucleo["Núcleo puro · sin red"]
    HIST[("Modelo temporal<br/>primera vez · última vez · historia")]
    DIFF["Motor de diff<br/>nuevo · mutado · caído · reaparecido"]
    CAL["Calibrador de la población<br/>puertos · CAs · tecnologías · nombres"]
    SC["Señales de anomalía<br/>interfaz común"]
    MAD["Madurez de la plataforma<br/>¿nacen endurecidos?"]
    AGG["Puntuación explicada<br/>frescura × anomalía"]
    HIST --> DIFF --> AGG
    CAL --> SC --> AGG
    MAD -.pondera frescura.-> AGG
  end
  SEEN[("Marcado de revisados<br/>fecha + veredicto")] -.suprime.-> AGG
  AGG --> OUT1["Lista corta explicada"]
  AGG --> OUT2["Cola de trabajo<br/>→ nuclei dirigido · fuzzing"]
  AGG --> OUT3["Perfil de la superficie"]
```

El detalle que hay que acertar en el modelo de datos: el certificado **no se guarda como un blob ni como un hash**, sino descompuesto en los atributos que sí son señal —emisor, conjunto de SAN, clave pública, validez—. Con rotaciones cada mes y medio, comparar certificados enteros produce un cambio en cada pasada y ninguna información.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Ingesta de CT | Cliente propio del **Static CT API** sobre `net/http` con caché en disco | Un *tile* es un fichero estático: se descarga con un `GET`, se cachea y se reanuda. No hace falta librería, y es el formato de los logs que quedan en pie | `certstream` u otro *firehose* de terceros — depende de un servicio ajeno al que le mandas tu objetivo, y bebe de logs RFC 6962 que se están apagando |
| Certificados | `crypto/x509` (stdlib) | SAN, emisor, clave y validez sin dependencias; es la mitad del enriquecimiento | Parsear con una librería externa — innecesario, y `x509` es el parser que los navegadores validan |
| Ingesta de herramientas | `encoding/json` con `Decoder` en modo *streaming* | Las salidas de `httpx`/`nuclei` son JSON por líneas y llegan a cientos de MB | `json.Unmarshal` del fichero entero — reserva memoria proporcional al volcado |
| Modelo temporal | `modernc.org/sqlite` | La consulta «qué apareció entre estas dos fechas» es SQL con índice temporal; y puro-Go mantiene el binario único | Fichero JSON por pasada — no permite consultar la historia, que es el producto |
| Calibración | `gonum.org/v1/gonum/stat` | Cuantiles y MAD sobre la distribución propia del objetivo; la media no describe una superficie con colas largas | Umbrales fijos — la crítica exacta que el proyecto hace al ASM comercial |
| Patrón onomástico | Tokenización del nombre y comparación de **forma**, no de cadena | `dev-api-02` rompe el patrón `api-prod-NN` por su estructura, no por su distancia de edición | Levenshtein sobre el subdominio — mide parecido entre nombres, no conformidad con el patrón |
| Resolución DNS | `github.com/miekg/dns` con resolvers propios y límite | Detectar un `CNAME` colgante exige ver el encadenamiento y el `NXDOMAIN` del destino, que `net.LookupCNAME` esconde | `net.LookupCNAME` — colapsa la cadena y pierde justo el dato |
| Alcance | El mismo YAML de `scopeguard` (00) | Un solo fichero de alcance para todo el engagement; la priorización no puede tentar al operador con lo que no puede tocar | Lista de dominios aparte — se desincroniza del alcance real a la segunda semana |
| Concurrencia | `errgroup.SetLimit` + `x/time/rate` | Descarga de *tiles* y resolución DNS en paralelo, con límite — nunca contra el objetivo | Sin límite — satura el resolver y, en CT, provoca `429` |
| CLI | `spf13/cobra` | `ingest`, `diff`, `score`, `profile`, `seen` | Flags a mano |

# Plan de implementación por fases

1. **Modelo de activo y almacén temporal (días 1-5).** El modelo único con historia, la deduplicación, y el certificado **descompuesto en atributos**. Criterio: dos volcados del mismo objetivo separados en el tiempo se ingieren y la historia queda consultable.
2. **Motor de diff (días 6-10).** Nuevo, mutado, caído y reaparecido, con el tipo de mutación clasificado. Probado contra pares de *snapshots* sintéticos con los cuatro casos. Aquí la herramienta ya es útil.
3. **Calibrador y señales (días 11-17).** Distribuciones de la población, las seis señales de anomalía como implementaciones de una interfaz común, y la puntuación explicada. Más el subcomando `profile`.
4. **Ingesta de CT por tiles (días 18-22).** Cliente del Static CT API con caché y reanudación, filtro de alcance en la ingesta, y la verificación de que una aparición en CT **no** es un activo vivo.
5. **Madurez de plataforma, marcado y entregable (días 23+).** La ponderación de la frescura según lo endurecidos que nazcan los activos del objetivo, el marcado de revisados que suprime ruido, y la cola de trabajo hacia el siguiente paso.

# Cosas a tener en cuenta

> [!warning]+ Monitorización continua es disciplina de alcance
> Un baseline que se alimenta de CT logs arrastra subdominios que no son tuyos para tocar: un `*.acme.com` que resuelve al CDN, el subdominio de una subsidiaria fuera del programa, la infraestructura de un proveedor. <mark style="background: #FF5582A6;">Priorizar un activo fuera de alcance es invitar al operador a salirse del scope</mark>. El filtro contra el alcance declarado —el del proyecto 00— no es opcional: es lo que separa esta herramienta de un generador de tentaciones.

- **Los CT logs mienten sobre la vida del activo.** Un certificado aparece en el log antes de que el servicio esté en pie, y a veces se emite para algo que nunca llega a existir. <mark style="background: #FFB8EBA6;">Frescura de certificado no es igual a activo vivo</mark>; la aparición en CT es una pista que hay que verificar, no un hallazgo.
- **La frescura es relativa a cuándo empezaste a mirar**, no a cuándo nació el activo. Un subdominio de hace cinco años que ves por primera vez hoy es "nuevo" para ti y viejo para el mundo. La herramienta debe declarar ese sesgo y no venderlo como recién nacido.
- **Sin calibración, la anomalía es ruido.** Una organización cuya superficie entera vive en un *cloud* poco común convierte esa señal en falso positivo constante. Las señales solo significan algo medidas contra la distribución del propio objetivo.
- **No re-escanea.** El sondeo activo es trabajo de las herramientas de descubrimiento; `fresheye` solo consume lo que ellas producen. Esa separación es la que mantiene el sigilo: la capa de decisión no genera tráfico.
- **Priorizar no basta: hay que suprimir.** La fatiga de alertas no se cura ordenando mejor una lista de 4.000 elementos. Se cura cuando la segunda pasada muestra nueve líneas porque las otras 3.991 ya se miraron y no han cambiado. El marcado de revisados es parte del problema que el proyecto dice resolver, no un extra.

# Dónde se tuerce

- **Se añade descubrimiento.** La rama fácil y la que mata el proyecto: «ya que ingiero, resuelvo yo los subdominios». Ahí deja de ser la capa de decisión, empieza a generar tráfico, y compite con `subfinder`.
- **Se puntúa sin calibrar.** Las seis señales con pesos fijos son una heurística bonita y un generador de falsos positivos en cuanto el objetivo tiene una normalidad distinta de la que el autor imaginó.
- **Se guarda el certificado como un blob.** El bug específico de 2026: con certificados de 200 días —y pronto de 47— cada pasada reporta «certificado cambiado» para todo el parque, y la señal útil queda enterrada bajo su propio ruido.
- **Se ignora la supresión.** El proyecto se juzga en la segunda y la tercera pasada, no en la primera. Si en la tercera sigue mostrando los mismos 300 hosts, no ha resuelto nada.

# Fuera de alcance

No descubre ni escanea nada por su cuenta: orquesta y prioriza sobre la salida de otros. No es un SaaS ni guarda estado en la nube —el modelo temporal vive en un fichero local por objetivo, con la misma custodia que el resto de artefactos del engagement—. Y no explota: termina en la lista corta priorizada. Tampoco valida la propiedad de un activo: cruza contra el alcance declarado, no decide de quién es.

# El entregable

**Criterio de terminado.** Dados dos *snapshots* de recon del mismo objetivo separados en el tiempo, produce la lista de lo que apareció y cambió con el `CNAME` colgante y el puerto de gestión anómalo en cabeza y la razón de cada puntuación a la vista; un activo fuera del alcance declarado queda filtrado en la ingesta en lugar de priorizado; una reemisión de certificado **sin cambios de atributo** no genera ninguna entrada; y en la tercera pasada la lista solo contiene lo que cambió desde la segunda.

**La métrica de impacto.** <mark style="background: #FF5582A6;">La reducción de la lista que el operador tiene que mirar, entre la primera pasada y la tercera</mark>. La forma de la cifra es «de 4.000 líneas a 9», y es exactamente el problema que el proyecto dice resolver. La métrica de apoyo, la que decide si la reducción es honesta: **recall** sobre los hallazgos plantados — de los N activos deliberadamente interesantes del laboratorio, cuántos están en la lista corta. Una reducción del 99 % que pierde el `CNAME` colgante es peor que no priorizar.

**El laboratorio.** Dos o tres *snapshots* de recon versionados en el repo, sintetizados sobre una superficie ficticia pero realista de varios cientos de activos, con los casos difíciles plantados entre pasadas: un `CNAME` colgante nuevo, un puerto de gestión que aparece en un host que antes solo tenía 443, un subdominio `staging-` recién creado, una reemisión de certificado **idéntica en atributos** (que no debe generar ruido), una reemisión **con cambio de CA** (que sí), un activo que desaparece y reaparece, y treinta activos de un CDN de terceros fuera de alcance.

**La demo.** La tercera pasada, en treinta segundos: el mismo comando que la primera vez devolvía 4.000 líneas devuelve nueve, cada una con su razón de una línea, y el `CNAME` colgante arriba. El README abre con el problema: *tu pipeline de recon ya te dice todo lo que hay; lo que no te dice es a qué mirar primero, y volver a mirarlo todo cada semana no es una opción*.

# Conexiones en el vault

Las fuentes que consume están en [[07 - Certificate Transparency logs]], [[05 - Enumeración de subdominios]], [[25 - Cloud asset recon]] y la [[14 - Automatización del recon]] que produce el volcado que hay que priorizar; la detección que dispara después, en [[26 - Escaneo dirigido con nuclei]]. La señal estrella —el `CNAME` colgante— lleva directa a [[00 - Fundamentos de Subdomain Takeover]]. El filtro de alcance es el [[00 - Guardián de alcance para engagements]], y la lógica de puntuar por anomalía calibrada contra la población es la misma del [[05 - Detector de señuelos defensivos en Active Directory]]. El contrato de ingeniería del tramo está en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - Vectra AI, [*Attack surface monitoring — continuous change detection*](https://www.vectra.ai/topics/attack-surface-monitoring) — el ciclo baseline → cambio → enriquecer → re-baseline (consultado 2026-08-04).
> - CyCognito, [*Attack Surface Management 2026 Guide*](https://www.cycognito.com/learn/attack-surface-management/) — proceso, señales de descubrimiento pasivo y el dato de incidentes por activos no gestionados.
> - Laurie, Langley & Kasper, [RFC 6962 — *Certificate Transparency*](https://www.rfc-editor.org/rfc/rfc6962) — cómo y cuándo aparece un certificado en el log, y por qué eso precede (o no) al activo. **Atención**: es el formato que los logs dominantes están abandonando.
> - Let's Encrypt, [*Reflections on a year of Sunlight*](https://letsencrypt.org/2025/06/11/reflections-on-a-year-of-sunlight) y [*Shutting down our RFC 6962 logs*](https://letsencrypt.org/2025/08/14/rfc-6962-logs-eol.html) — el Static CT API, los *tiles* servidos desde almacenamiento de objetos, y el calendario de apagado: solo lectura el 30 de noviembre de 2025, apagado el 28 de febrero de 2026 (consultado 2026-12-28).
> - SSL.com, [*Preparing for 47-day SSL/TLS certificates*](https://ssl.com/article/preparing-for-47-day-ssl-tls-certificates) y Sectigo, [*200-day SSL certificate expiration risk*](https://www.sectigo.com/blog/200-day-ssl-certificate-expiration-risk) — el calendario del ballot SC-081v3: 200 días desde el 15 de marzo de 2026, 100 desde marzo de 2027, 47 desde marzo de 2029, y la reutilización de validación de dominio hasta 10 días. Son fuentes de CA comercial; el texto normativo son las *TLS Baseline Requirements* del CA/Browser Forum.
