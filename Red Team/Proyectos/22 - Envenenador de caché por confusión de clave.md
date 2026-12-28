---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - HTTP/Cache-Poisoning
  - Tipo/Proyecto
Descripción: "Mapea automáticamente qué entradas entran en la clave de caché y cuáles no, y descubre las discrepancias clave↔aplicación que habilitan cache poisoning y cache deception"
Fecha de actualización: 2026-12-27
Nota previa: "[[21 - Pre-mortem de detección]]"
Nota siguiente: "[[23 - Verificador de rutas de Active Directory]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 3
Esfuerzo: 3 semanas
Lenguaje: Python
---

**Nombre propuesto**: `cacheconfusion`

El cache poisoning y la cache deception nacen del mismo malentendido: la **caché** y la **aplicación** no se ponen de acuerdo sobre qué identifica una petición. La caché guarda por una *clave* (normalmente método + host + path + algunos headers); la aplicación responde según *más* cosas (headers que la caché ignora, extensiones de fichero, normalización de path distinta). Cuando esos dos modelos divergen, un atacante mete su contenido en la respuesta que se le sirve a otros, o consigue que la caché guarde una respuesta con datos privados. `cacheconfusion` <mark style="background: #ADCCFFA6;">reconstruye ambos modelos y busca dónde discrepan</mark>.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Encontrar estos bugs a mano es tedioso y probabilístico: probar header por header a ver cuál es *unkeyed* pero *reflejado*, adivinar extensiones que engañan a la caché (`/account.css`, `/account/foo.js`), medir si algo se cacheó de verdad.

La buena noticia, y la que reencuadra el proyecto: **la metodología ya está publicada y es sistemática**. Martin Doyhenard la presentó en *Gotta Cache 'em all* (Black Hat USA 2024 y DEF CON 32) y consiste en dos pasos que se automatizan bien:

1. **Descubrir todos los delimitadores que usa cada parser de URL.** Frameworks y servidores HTTP usan caracteres distintos como delimitador, y ahí nace la confusión de path entre el parser del origen y el de la caché. El método es fuzzear con una wordlist de caracteres ASCII, **en crudo y URL-encoded**.
2. **Detectar la normalización comparando respuestas.** Se envía una petición con path traversal contra una ruta conocida y se compara, **usando cache-busting para separar el comportamiento del origen del de la caché**. Las tablas del paper muestran que ante `/hello/..%2fworld` unos servidores resuelven a `/world` y otros no normalizan en absoluto.

El resultado de combinar los dos: una URL como `/path$/../home` produce una **clave de caché** `/home` mientras el **backend sirve** `/path`. Ese es el bug entero, y es lo que `cacheconfusion` automatiza.

<mark style="background: #FF5582A6;">El hueco no es la técnica: es que no existe una herramienta portable que la ejecute de punta a punta.</mark> Doyhenard publicó el método y PortSwigger lo llevó a labs y a Param Miner; lo que falta es un CLI/librería que descubra los delimitadores de *este* despliegue, infiera la clave completa, confirme la persistencia con control de TTL y **purgue** al terminar, sin depender de Burp Pro.

# Alcance del proyecto

Cinco fases:

1. **Fingerprint de la caché.** Identifica si hay caché intermedia y de qué familia (Varnish, Cloudflare, Akamai, Fastly…) por sus cabeceras (`Age`, `X-Cache`, `CF-Cache-Status`, `Via`), y su comportamiento de TTL.
2. **Descubrimiento de delimitadores.** Fuzzing del conjunto ASCII, crudo y codificado, contra el par (caché, origen), para construir la tabla de qué carácter delimita el path en cada uno. **Es el paso que Doyhenard formalizó y el que ninguna herramienta portable implementa.**
3. **Inferencia de la clave de caché.** Sondas diferenciales: variar un componente (un header, el caso del host, la query, el fragmento del path) y observar si dos peticiones comparten o no respuesta cacheada. Deduce qué entra en la clave y qué no.
4. **Búsqueda de discrepancias.** Con la clave y la tabla de delimitadores, busca **entradas unkeyed que la aplicación sí procesa** (poisoning) y **transformaciones de path donde caché y app difieren** (deception).
5. **Confirmación y limpieza.** Verifica desde una identidad limpia que la respuesta maliciosa/privada se sirve cacheada, y **purga la entrada** al terminar.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Descubrimiento automático de delimitadores | El paso fundacional: sin saber qué carácter parte el path en cada parser, la búsqueda de discrepancias es adivinar. Es la aportación de Doyhenard, sin implementación portable |
| Inferencia diferencial de la clave de caché | Saber qué es keyed y qué no convierte la caza a ciegas en un mapa; todo lo demás se deriva de aquí |
| Detección de deception por confusión de path | Encuentra las extensiones y normalizaciones que hacen que la caché guarde una respuesta autenticada — el vector que más crece |
| Confirmación de cacheo con control de TTL | Distingue "reflejado" de "reflejado *y* cacheado para otros", que es la diferencia entre hallazgo y falso positivo |
| Limpieza tras la prueba | Forzar la expiración o purga de la entrada envenenada al terminar — un poisoning que se queda activo daña a usuarios reales |

# Funcionalidades secundarias

- **Cache poisoning por Host header y por parámetros unkeyed** como casos concretos del modelo general.
- **Encadenamiento**: marcar cuándo una entrada unkeyed reflejada habilita XSS o redirect distribuido a toda la caché (el poisoning como multiplicador de otro bug).
- **Modo pasivo de fingerprint**: identificar la caché sin enviar sondas agresivas, para triage inicial de bajo riesgo.
- **Informe con la clave reconstruida**: mostrarle al cliente exactamente qué componentes clavea su caché, qué delimitadores discrepan y dónde está el desajuste — didáctico y accionable.

# Casos de uso y actores

- **Bug hunter / pentester web** ante cualquier app detrás de CDN o caché inversa (casi todas las modernas).
- **Equipo de plataforma / SRE**: validar que su configuración de CDN no crea deception con las rutas de su app.
- **Investigación**: mapear el comportamiento de clave y los delimitadores de distintos CDNs es material de charla — es literalmente lo que hizo Doyhenard a mano.

# Qué existe ya y dónde se queda corto

- **Gotta Cache 'em all** (Doyhenard, 2024) aporta la **metodología**: descubrimiento de delimitadores y detección de normalización con cache-busting, con tablas de comportamiento por servidor y proxy. Es investigación y labs, no una herramienta de operador reutilizable.
- **Param Miner** (Kettle) es la referencia para hallar headers y parámetros unkeyed, y recoge parte del trabajo posterior. Excelente, pero atado a Burp y centrado en poisoning; la reconstrucción explícita de la clave completa y el descubrimiento sistemático de delimitadores quedan fuera o son manuales.
- **Web Cache Vulnerability Scanner (WCVS)** cubre parte, pero no razona sobre el modelo de clave ni hace fingerprint profundo de familia.
- **Cached and Confused** (arXiv 1912.10190) midió los defectos por defecto de los CDN y mostró que variantes de path confusion explotan sitios que el ataque original no tocaba. Es medición a escala, no herramienta.
- La investigación de *parser differentials* (línea WAFFLED) muestra que el filón sigue ahí; nadie lo explota específicamente para caché de forma sistemática y portable.

# Lo que la defensa de 2026 te va a romper

- **Los CDN han endurecido la normalización, y de forma desigual.** Cloudflare, Akamai y Fastly han ido alineando su parser con el de los orígenes comunes, pero cada uno a su ritmo y con su criterio. Eso **no cierra el bug**: lo desplaza. La tabla de delimitadores de 2024 no es la de hoy, y esa es precisamente la razón por la que el descubrimiento tiene que ser automático y por-despliegue en vez de un corpus fijo. <mark style="background: #8000E1A6;">Una herramienta que redescubre la tabla no caduca; un catálogo de trucos sí</mark>.
- **Reglas de caché configurables por el cliente.** Cloudflare Cache Rules y equivalentes permiten declarar explícitamente la clave. Un objetivo bien configurado puede haber sacado de la clave justo lo que la app usa, o al revés. Para el proyecto es bueno: la clave inferida ya no es la de la familia del CDN, es la de *este* cliente, y solo se obtiene midiendo.
- **El rechazo hay que clasificarlo.** Igual que en [[20 - Diferenciador de autorización multi-identidad]] y [[28 - Diferenciador de parseo WAF ↔ aplicación]]: un `403` del bot management del CDN y un `403` de la app se parecen mucho, y confundirlos corrompe la inferencia de la clave entera. El fuzzing de delimitadores envía cientos de peticiones con caracteres raros — que es el perfil que el WAF del propio CDN bloquea.
- **Cachés ocultas.** Hay capas de caché que no anuncian `Age` ni `X-Cache` y que el fingerprint pasivo no ve. Asumir que no hay caché porque no hay cabecera es un falso negativo caro; el diferencial con cache-busting es la única forma fiable de detectarla.

> [!warning]+ Envenenar una caché afecta a usuarios reales
> Una entrada envenenada se sirve a todo el que la pida hasta que expira. En un objetivo vivo esto es disruptivo y potencialmente dañino. Trabajar sobre paths inocuos, TTLs cortos, purga inmediata tras confirmar, y solo dentro del alcance firmado. La confirmación de un hallazgo no justifica dejar caído un recurso compartido.

# Por qué Python

Es manipulación fina de HTTP + control de temporización (TTL, `Age`) + análisis diferencial, y Python lo hace cómodo. La confusión de path exige generar y comparar centenares de variantes de URL codificadas (`urllib.parse`, `codecs`), que es trivial en Python; el fuzzing de delimitadores es el mismo problema sobre el conjunto ASCII; y el fingerprint de caché es puro parseo de cabeceras. La independencia de Burp Pro es un plus que define el público.

# Arquitectura

Un **pipeline de sondas diferenciales** con un modelo de clave de caché como estado que se va refinando. La pieza delicada no es enviar peticiones sino **razonar sobre el TTL**: la caché tiene memoria, así que cada sonda debe usar un *cache-buster* para no leer una respuesta contaminada por la anterior. El "reloj" (TTL/`Age`) es un componente de primera clase.

```mermaid
flowchart TB
  FP["Fingerprint de caché<br/>(Varnish/CF/Akamai)"] --> DEL["Descubrimiento de delimitadores<br/>(ASCII crudo + encoded)"]
  DEL --> KEY["Inferencia de clave<br/>(sondas diferenciales)"]
  KEY --> DISC["Búsqueda de discrepancias<br/>poisoning / deception"]
  DISC --> CONF["Confirmación de cacheo<br/>(identidad limpia)"]
  CONF --> CLEAN["Purga / expiración<br/>tras la prueba"]
  CLOCK["Modelo de TTL/Age"] -.-> DEL
  CLOCK -.-> KEY
  CLOCK -.-> CONF
  LEDGER["Registro append-only<br/>de lo envenenado"] -.-> CLEAN
```

- **Fingerprinter**: familia de caché por cabeceras; condiciona sondas y expectativas.
- **Descubridor de delimitadores**: para cada carácter ASCII, en crudo y codificado, determina si parte el path en el parser de la caché, en el del origen, o en ninguno. Produce la **tabla de discrepancias**, que es el artefacto central.
- **`CacheKeyModel`**: se construye por inferencia diferencial (variar un componente y ver si dos peticiones comparten respuesta). Es el estado que se refina.
- **Buscador de discrepancias**: dos estrategias separadas (`poisoning` por entradas unkeyed reflejadas; `deception` por confusión de path/extensión), porque son bugs distintos con impacto distinto.
- **Confirmador + limpieza**: verifica persistencia desde identidad limpia y **purga la entrada al terminar** — obligación de diseño, no opción.

## El problema del reloj

Lo que hace difícil este proyecto no es el fuzzing: es que **cada sonda contamina el medio que estás midiendo**. Una respuesta cacheada de la sonda anterior falsea la siguiente, y un TTL mal interpretado produce falsos negativos ("no se cacheó" cuando sí, pero ya expiró) y falsos positivos por igual.

```mermaid
stateDiagram-v2
  [*] --> Limpio : cache-buster nuevo
  Limpio --> Sondeado : enviar sonda
  Sondeado --> Observando : leer respuesta
  Observando --> Cacheado : Age=0 → Age>0<br/>en la 2ª petición
  Observando --> NoCacheado : Age ausente tras N lecturas
  Observando --> Contaminado : Age>0 en la PRIMERA<br/>lectura → no es tu respuesta
  Contaminado --> Limpio : descartar y rotar buster
  Cacheado --> Confirmando : pedir desde identidad limpia
  Confirmando --> Hallazgo : sirve la respuesta envenenada
  Confirmando --> NoExplotable : sirve la original
  Hallazgo --> Purgando : obligatorio
  Purgando --> [*]
  NoCacheado --> [*]
  NoExplotable --> [*]
```

<mark style="background: #FFB8EBA6;">El estado `Contaminado` es el que distingue una medición de una suposición</mark>: si `Age` ya viene por encima de cero en la primera lectura, lo que estás midiendo es la sonda de otro —o la tuya de hace cinco minutos—, y cualquier conclusión que saques de ahí es ruido.

Decisión de ingeniería: toda sonda pasa por un **cliente que envía bytes crudos** y verifica lo que sale por el cable; las librerías que "arreglan" la petición (re-codifican la URL, reordenan headers) destruyen justo la malformación a probar — y en el fuzzing de delimitadores eso es fatal, porque el carácter que quieres probar es exactamente el que la librería normaliza. El cache-buster y el **registro append-only de qué se envenenó** (para poder purgar) son transversales.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| HTTP | `httpx` tras puerto, con transporte crudo | Control de headers, timing y sesiones; el puerto permite el cliente de bytes crudos para el fuzzing de delimitadores | `requests` — normaliza y destruye el caso |
| Variantes de URL | `urllib.parse` + `codecs` | Generar el producto ASCII × codificaciones (`%2F`, doble encoding, overlong, trailing) es manipulación de strings, terreno nativo | Regex a mano — cobertura pobre |
| Captura de rutas | `mitmproxy` (opcional) | Descubrir rutas cacheables y autenticadas desde navegación real | Crawler propio |
| Modelo/CLI | `pydantic` + `Typer` | Modelar la clave inferida, la tabla de delimitadores y el estado de TTL con tipos; CLI testeable | `dict`/`argparse` |
| Test | `pytest` + matriz de cachés y orígenes en Docker | Validar inferencia, descubrimiento y confirmación de forma reproducible, y **contrastar contra las tablas publicadas** | Probar contra un CDN real — no reproducible, disruptivo |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Fingerprint + modelo de reloj (semana 1)**: contra un Varnish/nginx en Docker, detectar la caché y, sobre todo, implementar la máquina de estados del TTL con cache-buster y detección de contaminación. Sin esto, todo lo demás mide ruido.
2. **Descubrimiento de delimitadores**: el fuzzing ASCII crudo + codificado contra el par (caché, origen), produciendo la tabla de discrepancias. **El núcleo, y el paso que valida el proyecto**: su salida se contrasta con las tablas publicadas de Doyhenard.
3. **Inferencia de clave + poisoning por entrada unkeyed**: deducir qué componentes son keyed; hallar un header o parámetro unkeyed reflejado y confirmar que se cachea desde una identidad limpia, con purga.
4. **Deception por confusión de path + multi-CDN + informe**: combinar la tabla de delimitadores con las extensiones para hacer que la caché guarde una respuesta autenticada; adaptar el corpus a Varnish/CF/Akamai; informe con la clave y la tabla reconstruidas.

# Cosas a tener en cuenta

- **La caché tiene memoria: cuidado con contaminar el diagnóstico.** Hay que variar la clave (cache-buster) entre pruebas para no leer basura, y detectar cuándo lo que lees no es tuyo.
- **TTL y `Age` son tu reloj.** Interpretar mal la ventana lleva a falsos negativos y positivos por igual. Modelar el TTL es parte del núcleo, no un extra.
- **Cada CDN normaliza distinto, y cambia con el tiempo.** El caso del host, el trailing slash, el orden de query, la decodificación de `%2F`: lo que confunde a Akamai no confunde a Cloudflare, y lo que confundía a Akamai en 2024 puede no hacerlo hoy. Por eso la tabla se descubre, no se hardcodea.
- **Deception ≠ poisoning.** Deception sirve *tu propia* respuesta autenticada a un tercero por un fallo de clave o path; poisoning inyecta contenido en la respuesta de otros. Son bugs distintos con impacto distinto; el informe debe separarlos.

# Dónde se tuerce

- **Saltarse el modelo de reloj para llegar antes al fuzzing.** Es el error fatal de este proyecto: sin detección de contaminación, el descubrimiento de delimitadores produce una tabla plausible y falsa, y no hay forma de saberlo. El reloj va primero.
- **Hardcodear la tabla de delimitadores del paper.** Tentador, rápido, y convierte el proyecto en un catálogo que caduca. El valor es *redescubrirla* para el despliegue que tienes delante.
- **Probar contra un CDN de producción «solo un poco».** El fuzzing de delimitadores son cientos de peticiones con caracteres raros contra un recurso compartido. El laboratorio existe por esto.
- **Olvidar la purga.** Un hallazgo confirmado y no purgado es un incidente que has causado tú. El registro append-only y la purga son parte del criterio de terminado, no del backlog.

# Fuera de alcance

No explota el bug subyacente que el poisoning distribuye (XSS, redirect) — lo detecta y marca el encadenamiento. No ataca la caché del navegador ni service workers (es caché de red/CDN). No hace DoS de caché ni *cache overflow* (llenarla para desalojar entradas) — es otro problema, ruidoso y de dudoso valor en un engagement.

# El entregable

**Criterio de terminado.** Sobre un laboratorio con caché inversa, descubre la tabla de delimitadores del par (caché, origen), reconstruye la clave (qué es keyed y qué no), detecta un cache poisoning por header unkeyed y una cache deception por confusión de path, confirma la persistencia desde una identidad limpia, y purga la entrada al terminar.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Reproducir automáticamente las tablas de normalización publicadas</mark>: sobre la matriz del laboratorio, qué fracción del comportamiento documentado a mano por Doyhenard redescubre la herramienta sola, y cuántos delimitadores encuentra que no están en la tabla publicada. Es la métrica perfecta para este proyecto porque tiene **ground truth publicado**: se puede demostrar corrección, no solo afirmarla. Métrica secundaria: discrepancias confirmadas por despliegue frente a WCVS sobre el mismo laboratorio.

**El laboratorio.** Una **matriz de docker-compose**: tres cachés (Varnish, nginx como proxy inverso, Squid) × tres orígenes con parsers distintos (Flask/Werkzeug, Express, Spring). Nueve combinaciones, cada una con su tabla de delimitadores esperada. Más un escenario de deception completo: una ruta autenticada que devuelve datos de sesión y una configuración de caché que guarda por extensión.

**La demo.** La tabla, generada en vivo. Treinta segundos: la herramienta fuzzea y pinta la matriz carácter × (caché, origen) con las celdas discrepantes resaltadas, y debajo el payload derivado — `/path$/../home` con su clave `/home` y su cuerpo de `/path`. El README abre con el bug en una línea: *la caché guarda bajo una clave y el backend sirve otra cosa, y basta un carácter que uno de los dos interprete distinto*.

# Conexiones en el vault

Es la automatización de todo el sub-tema [[01 - Introducción a Web Cache Poisoning]], [[02 - Identificación de parámetros unkeyed]], [[03 - Ataques de Web Cache Poisoning]] y [[04 - Técnicas avanzadas de Cache Poisoning]], más el vector Host de [[09 - Web Cache Poisoning por Host Header]]. La confusión de parseo enlaza con [[28 - Diferenciador de parseo WAF ↔ aplicación]] (misma raíz: dos parsers que no coinciden) y con [[06 - Introducción a HTTP Request Smuggling]], que es la discrepancia de parseo por excelencia entre front y back. El encadenamiento con XSS, con [[01 - XSS Almacenado]].

> [!info]+ Fuentes
> - Martin Doyhenard / PortSwigger, [*Gotta Cache 'em all: bending the rules of web cache exploitation*](https://portswigger.net/research/gotta-cache-em-all) ([whitepaper](https://portswigger.net/kb/papers/kapvrid/gotta-cache-em-all.pdf), Black Hat USA 2024 y DEF CON 32) — descubrimiento de delimitadores por fuzzing ASCII crudo y codificado, detección de normalización con cache-busting, y las tablas por servidor y proxy (consultado 2026-12-27).
> - James Kettle / PortSwigger, [Practical Web Cache Poisoning](https://portswigger.net/research/practical-web-cache-poisoning) y [Web Cache Entanglement](https://portswigger.net/research/web-cache-entanglement) — el modelo keyed/unkeyed y las vías de envenenamiento por clave.
> - PortSwigger, [Web cache deception](https://portswigger.net/web-security/web-cache-deception) — el vector de confusión de path y sus labs.
> - Mirheidari et al., [*Cached and Confused: Web Cache Deception in the Wild*](https://arxiv.org/pdf/1912.10190) — medición a escala de los defectos por defecto de los CDN y las variantes de path confusion.
> - Akhavani et al., *WAFFLED: Exploiting Parsing Discrepancies* (ACSAC 2025) — fuzzing estructural de discrepancias de parseo, la línea que inspira la búsqueda.
