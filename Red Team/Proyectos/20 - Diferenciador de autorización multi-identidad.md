---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - API
  - IDOR
  - Tipo/Proyecto
Descripción: "Conduce una app bajo varias identidades a la vez, siembra y rastrea los IDs de objeto que cada una crea, y replaya cross-identidad para cazar BOLA/IDOR sin necesitar OpenAPI"
Fecha de actualización: 2026-12-27
Nota previa: "[[19 - Auditor de predicción de tokens de sesión]]"
Nota siguiente: "[[21 - Pre-mortem de detección]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `authdiff`

BOLA/IDOR es, año tras año, el bug nº1 del OWASP API Security Top 10 (edición 2023, que sigue siendo la vigente) y su equivalente `A01 Broken Access Control` encabeza también el Top 10 web de 2025. Y sigue siendo el que **los scanners no ven**: requiere dos sesiones autenticadas a la vez y entender qué objeto pertenece a quién. Un DAST clásico escanea con una identidad y no tiene con qué comparar. `authdiff` ataca justo eso: <mark style="background: #ADCCFFA6;">opera la aplicación bajo N identidades simultáneas, aprende qué IDs de objeto genera cada una, y prueba sistemáticamente si la identidad A puede tocar los objetos de B</mark>.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

La autorización a nivel de objeto solo se prueba de verdad con **acceso diferencial**: crear un recurso como Alice, intentar leerlo/modificarlo/borrarlo como Bob (horizontal) y como usuario sin privilegio (vertical), y comprobar property-level (¿puede Bob escribir un campo que no le corresponde?). Hacerlo a mano no escala; hacerlo con un scanner de una sola identidad es imposible.

El estado del arte académico resuelve otras variantes del problema, y conviene ser preciso sobre cuáles, porque es lo que define el hueco:

| Trabajo | Qué hace | Por qué no cubre este caso |
| - | - | - |
| **BOLARAY** (Huang et al., CCS '24) | Análisis **estático** sobre apps PHP respaldadas por base de datos, combinando SQL y análisis de código. 27 vulnerabilidades reales identificadas | Necesita **código fuente** y es PHP-only. En bug bounty no tienes ni lo uno ni lo otro |
| **BolaZ** (arXiv 2507.02309) | Framework **defensivo**: deriva reglas de autorización del flujo de datos de los resource ID, clasifica APIs en productoras y consumidoras, y restringe en runtime | Es blue team. Reporta 8 vulnerabilidades que BOLARAY no ve, pero su producto es una defensa, no un test |
| **AuthProbe** (Barach, arXiv 2607.20574) | Blackbox, multi-identidad, confirma por comparación con la respuesta del dueño real. Apache 2.0 | **Conduce sus tests desde una OpenAPI** y su evaluación es sobre APIs de reclutamiento sintéticas. Sin spec, no funciona |
| **Autorize / AutoRepeater** (Burp) | Replay con una segunda identidad | Dos identidades, sin grafo de procedencia, sin clasificación sistemática por diferencia de cuerpo |
| **Invicti / StackHawk** | Multi-identidad comercial | Guiados por spec o configuración; el descubrimiento de IDs no es autónomo |

<mark style="background: #FF5582A6;">El hueco que queda, y es real: blackbox + sin spec + N>2 identidades + grafo de procedencia + clasificación por contenido.</mark> Nadie junta las cinco, y es exactamente la situación del bug hunter: dos cuentas de prueba, una app sin documentación, GraphQL por medio y endpoints que no están en ningún sitio.

`authdiff` no necesita la spec: **descubre los IDs observando el tráfico**. Cada respuesta que devuelve un objeto con identificador se marca con la identidad que lo obtuvo; esos IDs se convierten en el material de los intentos cross-identidad.

> [!info]+ BolaZ valida la arquitectura desde el otro lado
> Que un framework defensivo infiera la autorización clasificando las APIs en **productoras y consumidoras de resource ID** es la confirmación de que el grafo de procedencia es el modelo correcto del problema. BolaZ lo construye desde dentro (las sentencias `SELECT` del código); `authdiff` construye el mismo modelo desde fuera (el tráfico observado). Mismo grafo, acceso opuesto.

# Alcance del proyecto

Cuatro piezas:

1. **Gestor de identidades.** Mantiene N sesiones vivas en paralelo (login, refresh de token, cookies), cada una etiquetada por rol/tenant. Soporta niveles: admin, dos usuarios estándar del mismo tenant, un usuario de otro tenant.
2. **Grafo de procedencia de objetos.** Con `networkx`, un nodo por (identidad, objeto-ID) y aristas "esta identidad vio/creó este ID". Se llena pasivamente observando el tráfico de una sesión de navegación/crawling normal.
3. **Motor de replay diferencial.** Toma cada petición que referenció un ID y la **reejecuta bajo las otras identidades**, sustituyendo el ID por los de otros dueños. Clasifica el resultado: acceso concedido (BOLA), denegado (correcto), o ambiguo (mismo status pero contenido distinto — hay que mirar el cuerpo).
4. **Clasificador de respuesta.** Distingue "acceso concedido" de "denegado disfrazado de 200" comparando cuerpos entre la respuesta legítima del dueño y la del atacante.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| N identidades concurrentes | La condición sine qua non de BOLA/BFLA: sin dos sesiones simultáneas no hay diferencial que medir |
| Descubrimiento de IDs sin spec | Aprende los identificadores del tráfico observado; funciona donde AuthProbe/Invicti no llegan por falta de OpenAPI |
| Replay cross-identidad sistemático | Prueba horizontal (peer), vertical (privilegio) y cross-tenant de forma exhaustiva, no a mano |
| Clasificación por diferencia de cuerpo | Caza el "200 pero es tu propio objeto vacío" vs. "200 con los datos de la víctima" — el falso negativo típico de los scanners |
| Modelado del recurso compartido | Distingue el acceso a objeto ajeno privado del acceso legítimo a un recurso compartido. **Es lo que decide si el informe es creíble** |
| Detección de property-level (BOPLA) | Prueba escribir campos ajenos (rol, precio, owner_id) y verifica si persisten — el BOLA de escritura que casi nadie testea |

# Funcionalidades secundarias

- **GraphQL nativo**: los IDs viajan en variables y en el cuerpo de queries/mutations; el mismo grafo de procedencia aplica, y GraphQL es terreno fértil de IDOR.
- **Mutación de referencias codificadas**: si el ID va en base64/hash/UUID, intentar decodificar y predecir vecinos (reutiliza el trabajo de [[19 - Auditor de predicción de tokens de sesión]]).
- **Modo pasivo-primero**: aprender el grafo sin atacar, y solo lanzar el diferencial cuando el operador lo autoriza — reduce ruido y riesgo.
- **Informe con matriz de acceso**: tabla identidad × objeto × verbo con el veredicto, directamente pegable al reporte.

# Casos de uso y actores

- **Pentester de API / bug hunter** con dos cuentas de prueba y una app sin documentación: el escenario más común y peor cubierto.
- **Equipo de AppSec** integrándolo en CI con credenciales de test multi-rol, al estilo del multi-profile de StackHawk pero sin exigir spec.
- **GraphQL / multi-tenant SaaS**: donde el aislamiento entre tenants es el control crítico y más frágil.

# Lo que la defensa de 2026 te va a romper

Este es el proyecto del catálogo al que más le afecta la defensa moderna, porque su patrón de tráfico *es* el patrón que los controles buscan.

- **N sesiones concurrentes es la firma del bot.** Varias cuentas autenticándose desde la misma IP, con la **misma huella TLS**, pidiendo los mismos endpoints en el mismo orden: no hace falta un modelo de ML para eso. <mark style="background: #FFB86CA6;">El fallo que arruina el resultado es silencioso</mark>: el servidor empieza a devolver 403 por throttling y el clasificador los lee como «autorización correcta». El informe sale limpio y la app era vulnerable.
- **La contramedida de diseño es clasificar el rechazo, no solo contarlo.** Igual que el doble oráculo de [[28 - Diferenciador de parseo WAF ↔ aplicación]], hay que distinguir tres cosas que parecen la misma: `403` de autorización, `403` del WAF/bot management, y `429` de rate limit. Un control que no separa esos tres casos produce falsos negativos sistemáticos. Y una canary request con la identidad del dueño legítimo, intercalada periódicamente, detecta cuándo el objetivo ha empezado a estrangular la sesión.
- **La autorización se está centralizando.** OpenFGA, Cedar, SpiceDB y los motores estilo Zanzibar mueven la decisión de autorización de «un `if` en cada handler» a «una política y unas tuplas de relación». <mark style="background: #8000E1A6;">Eso cambia la clase de bug, no su existencia</mark>: desaparece el *olvidé la comprobación* en un endpoint suelto y aparece la *relación mal modelada*, que falla de forma uniforme en todos los endpoints a la vez. Para `authdiff` es buena noticia —un solo hallazgo prueba un fallo sistémico— pero cambia el informe: ya no se reporta «este endpoint», se reporta «esta relación».
- **Defensas en runtime tipo BolaZ** empiezan a aparecer: si el objetivo restringe los resource ID que una API consumidora acepta a un intervalo inferido, el replay cross-identidad rebota por construcción. Distinguir eso de una autorización correcta es, otra vez, clasificar el rechazo.

# Por qué Python

Es orquestación de HTTP concurrente + modelado de grafos + comparación de estructuras, todo cómodo en Python: `httpx.AsyncClient` mantiene N sesiones asíncronas, `networkx` da el grafo de procedencia y sus consultas gratis, y comparar cuerpos JSON/HTML es trivial con `deepdiff`/`jsondiff`. El ecosistema de proxies programables (mitmproxy es Python) permite además el modo pasivo sin reinventar la captura.

# Arquitectura

Tres subsistemas con estado bien delimitado: **sesiones** (N identidades vivas), **grafo de procedencia** (qué identidad vio qué ID) y **motor de replay** (reejecuta cross-identidad). El grafo es la fuente de verdad; el replay lo consulta y el clasificador interpreta el resultado. Modelar el grafo como pieza central —no como efecto secundario del tráfico— es lo que hace el proyecto escalable a N identidades y a GraphQL.

```mermaid
flowchart TB
  IDM["IdentityManager<br/>(N sesiones async)"] --> CAP["Captura pasiva<br/>(mitmproxy)"]
  CAP --> G["Grafo de procedencia<br/>(identidad, objeto-ID)"]
  G --> REP["Motor de replay<br/>diferencial"]
  IDM --> REP
  REP --> CLS["Clasificador de respuesta"]
  HLT["Canary del dueño legítimo<br/>(¿sigue viva la sesión?)"] --> CLS
  CLS --> M["Matriz de acceso<br/>identidad × objeto × verbo"]
```

- **`IdentityManager`**: mantiene N clientes con su login/refresh; cada uno etiquetado por rol/tenant, con **huella y cadencia configurables por sesión**. Encapsula la fragilidad de las sesiones que caducan.
- **Grafo de procedencia** (`networkx`): nodos `(identidad, objeto-ID)`, aristas de observación. Se puebla pasivamente; es consultable ("dame los IDs que solo Alice vio").
- **Motor de replay**: para cada petición con ID, la reejecuta bajo las otras identidades. **Dry-run por defecto para verbos mutantes** — decisión de diseño, no opción.
- **Clasificador**: no devuelve un booleano. Devuelve una de cinco etiquetas, y esa es la decisión de diseño que hace el proyecto fiable.

## El clasificador de cinco estados

Un `authdiff` que devuelve «vulnerable / no vulnerable» produce informes que no se sostienen. Los dos estados que hay que añadir son los que distinguen el bug del ruido.

```mermaid
stateDiagram-v2
  [*] --> Enviada
  Enviada --> Analizando : llega respuesta
  Analizando --> Concedido : cuerpo ≈ el del dueño legítimo
  Analizando --> Denegado : 401/403 y la canary del dueño sigue viva
  Analizando --> Compartido : concedido Y el modelo de negocio<br/>lo prevé (doc colaborativo, recurso público)
  Analizando --> Estrangulado : 403/429 pero la canary del dueño<br/>TAMBIÉN falla → es throttling, no authz
  Analizando --> Ambiguo : mismo status, cuerpo distinto<br/>y no concluyente
  Estrangulado --> Enviada : reintentar tras backoff
  Ambiguo --> Enviada : reintentar con otro verbo/ruta
  Concedido --> [*] : HALLAZGO
  Compartido --> [*] : descartado con razón
  Denegado --> [*]
```

<mark style="background: #FFB8EBA6;">`Estrangulado` y `Compartido` son los dos estados que separan una herramienta usable de un generador de ruido.</mark> Sin el primero, la defensa te convierte los hallazgos en negativos; sin el segundo, el informe se llena de accesos legítimos y pierde credibilidad a la primera revisión del cliente.

Decisión de ingeniería: la concurrencia es `asyncio` estructurado (`anyio` task groups) con un **límite de concurrencia y rate-limit configurables por sesión**; sin ellos, N identidades martilleando la API generan ruido y el estado `Estrangulado` pasa a ser el más frecuente.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Sesiones | `httpx.AsyncClient` tras puerto | N sesiones concurrentes con cookie jar y estado independientes; el puerto permite cambiar a un cliente con huella de navegador en producción | `requests` — síncrono, y sin salida al problema de huella |
| Concurrencia | `anyio` | Task groups estructurados con límite de concurrencia → sin fugas ni martilleo | `asyncio` crudo — cancelación y límites a mano |
| Grafo | `networkx` | Procedencia como grafo consultable; escala a N identidades y a GraphQL sin rediseño | Tablas ad-hoc — consultas cross-identidad tediosas |
| Diff de cuerpo | `deepdiff` / `jsondiff` | Distinguir "200 con tus datos" de "200 con los de la víctima" es comparación estructural, no de status | Comparar strings — falsos positivos por orden/campos |
| Captura pasiva | `mitmproxy` (addon) | Poblar el grafo desde navegación real sin reimplementar el proxy | Escribir un proxy propio |
| Modelo/CLI | `pydantic` + `Typer` | Perfiles de identidad validados; CLI testeable y apta para CI | `dict`/`argparse` |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Dos identidades + replay manual (semana 1)**: `IdentityManager` con dos sesiones, replay de una lista dada de IDs, y el clasificador **ya con los cinco estados** (incluida la canary). El BOLA horizontal más simple, end-to-end, pero con el clasificador correcto desde el principio — meterlo después obliga a reinterpretar todos los resultados.
2. **Grafo de procedencia + descubrimiento de IDs**: captura pasiva que puebla el grafo; el replay pasa a consultar el grafo en vez de una lista. Elimina la dependencia de spec, que es el diferenciador frente a AuthProbe.
3. **N identidades + vertical/cross-tenant + BOPLA**: escalar a admin + peers + otro tenant; property-level writes; etiquetado de tenant para priorizar.
4. **GraphQL + salvaguardas + matriz**: soporte de variables/mutations, dry-run robusto en verbos mutantes, y la matriz de acceso para el informe.

# Cosas a tener en cuenta

> [!warning]+ El estado compartido genera falsos positivos
> Si dos identidades comparten un recurso legítimamente (un documento colaborativo, un objeto público), el acceso cruzado *no* es un bug. El clasificador debe modelar la expectativa. Sin esto, el informe se llena de ruido y pierde credibilidad — y la pierde entera, no en proporción: un cliente que encuentra un falso positivo deja de leer el resto.

- **Los efectos secundarios son reales.** Replayar un `DELETE` o un `POST` cross-identidad puede borrar o crear datos de verdad. Modo dry-run por defecto para verbos mutantes, y confirmación explícita antes de tocar estado.
- **Sesiones que caducan.** Mantener N sesiones vivas durante una campaña larga exige refresco de token robusto; una sesión muerta a mitad convierte todos los resultados posteriores en falsos negativos. La canary del dueño legítimo también resuelve esto.
- **Cross-tenant es el hallazgo caro.** Un IDOR intra-tenant es malo; uno cross-tenant (acceso a datos de otro cliente) es crítico. El grafo debe etiquetar el tenant para priorizar.
- **No confundir 401/403 con seguridad.** Un `403` puede convivir con una ruta alternativa que sí concede acceso (mass assignment, endpoint hermano). Probar el objeto por todos los verbos y rutas que lo referencian.

# Dónde se tuerce

- **Dejar el clasificador para el final.** Es el error estructural de este proyecto: el replay es fácil y gratificante, el clasificador es tedioso, y sin el clasificador el replay no produce nada utilizable. Los cinco estados van en la fase 1.
- **Martillear el laboratorio porque no se defiende.** Un lab sin rate limit esconde el estado `Estrangulado` y el proyecto llega a producción sin saberlo. El límite configurable es parte del lab desde el principio.
- **Convertirse en un crawler.** «Para poblar el grafo necesito descubrir endpoints» lleva directo a escribir un crawler, que es un proyecto entero y ya está resuelto. El grafo se puebla de tráfico observado; descubrir endpoints es de otro.
- **Replayar verbos mutantes «solo para probar».** Una vez. Contra el entorno equivocado. Y se acabó el engagement. El dry-run es el defecto y la confirmación es explícita, siempre.

# Fuera de alcance

No descubre endpoints por fuzzing (eso es recon, cubierto por ffuf/nuclei) — parte del tráfico observado. No prueba authn (login bypass, MFA) — solo authz a nivel de objeto/función/propiedad. No explota más allá de demostrar el acceso: no exfiltra masivamente.

# El entregable

**Criterio de terminado.** Sobre una API de laboratorio multi-tenant, descubre los IDs navegando y detecta un BOLA horizontal, uno vertical y un BOPLA de escritura, **sin recibir ninguna spec**; clasifica correctamente un recurso compartido como *no* vulnerable y un estrangulamiento como *no concluyente*; y emite la matriz de acceso identidad × objeto × verbo.

**La métrica de impacto.** Dos cifras, y la segunda es la que de verdad importa:

1. **Hallazgos sin spec.** Cuántos de los BOLA plantados encuentra `authdiff` partiendo solo de tráfico, frente a AuthProbe con la OpenAPI completa y frente a Autorize con dos identidades. La comparación justa es con spec para ellos y sin spec para `authdiff`, porque ese *es* el escenario real.
2. **Tasa de falsos positivos sobre recursos legítimamente compartidos.** <mark style="background: #FF5582A6;">Es la métrica incómoda y la que vende: «cero falsos positivos sobre los N recursos compartidos del laboratorio»</mark>. Cualquiera encuentra accesos cruzados; distinguir los que son bugs es el producto.

**El laboratorio.** Una API multi-tenant con: tres BOLA plantados (horizontal, vertical, BOPLA de escritura), **al menos tres recursos legítimamente compartidos** que deben clasificarse como no vulnerables (la trampa de falsos positivos), una capa GraphQL sobre los mismos objetos, y rate limit conmutable para ejercitar el estado `Estrangulado`. Los recursos compartidos y el rate limit son la parte del lab que nadie monta y la que hace honesta la cifra.

**La demo.** La matriz de acceso, con las celdas en cinco colores. Treinta segundos: se ve de un vistazo qué identidad alcanza qué objeto por qué verbo, con los compartidos marcados como esperados y los estrangulados como no concluyentes. El README abre con el problema, no con la herramienta: *un scanner con una sola identidad no puede ver un BOLA, y los que usan dos no saben distinguir un bug de un documento compartido*.

# Conexiones en el vault

Es la industrialización de [[07 - Identificación de IDORs]], [[08 - Enumeración masiva de IDOR]] y [[11 - Encadenamiento de IDOR]], y del BOLA de API en [[01 - Broken Object Level Authorization (API1)]] y [[03 - Broken Object Property Level Authorization (API3)]]. El caso GraphQL conecta con [[05 - BOLA e IDOR en GraphQL]]; el second-order (IDs que solo emergen tras un flujo) con [[02 - Second-Order IDOR (blackbox)]]. La predicción de referencias codificadas se apoya en [[19 - Auditor de predicción de tokens de sesión]] y en [[09 - Bypass de referencias codificadas]]; la clasificación del rechazo, en el doble oráculo de [[28 - Diferenciador de parseo WAF ↔ aplicación]].

> [!info]+ Fuentes
> - OWASP, [API Security Top 10 2023 — API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/) — definición y metodología; sigue siendo la edición vigente (consultado 2026-12-27).
> - Huang et al., [*Detecting Broken Object-Level Authorization Vulnerabilities in Database-Backed Applications*](https://dl.acm.org/doi/pdf/10.1145/3658644.3690227) (BOLARAY, CCS '24) — el SOTA estático, y por qué exige código fuente.
> - [*Rethinking Broken Object Level Authorization Attacks Under Zero Trust Principle*](https://arxiv.org/abs/2507.02309) (BolaZ) — el modelo productor/consumidor de resource ID, que es el grafo de procedencia visto desde la defensa.
> - Barach, [*AuthProbe: Specification-Driven, Multi-Identity Detection of BOLA in Recruitment APIs*](https://arxiv.org/pdf/2607.20574) — el enfoque multi-identidad y su dependencia de spec, que este proyecto elimina.
