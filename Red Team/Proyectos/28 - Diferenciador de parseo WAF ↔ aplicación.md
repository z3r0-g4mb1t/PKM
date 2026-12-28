---
tags:
  - Proyectos
  - Python
  - Web/Red-Team
  - Evasion
  - Tipo/Proyecto
Descripción: "Fuzzea las discrepancias de parseo entre WAF y aplicación (Unicode best-fit, content-type, codificaciones) para derivar bypasses durables de ese despliegue"
Fecha de actualización: 2026-12-27
Nota previa: "[[27 - Cartógrafo de abuso de delegación Kerberos]]"
Nota siguiente: "[[29 - Cazador de cadenas de gadgets pickle]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 5
Esfuerzo: 4 semanas
Lenguaje: Python
---

**Nombre propuesto**: `parsergap`

Los bypasses de WAF más durables no se basan en ofuscar el payload (eso lo parchea una regla nueva), sino en explotar que <mark style="background: #FFB86CA6;">el WAF y la aplicación parsean la petición de forma distinta</mark>: el WAF ve una cosa inofensiva, la aplicación ve otra maliciosa. Es la clase de vulnerabilidad de WorstFit (transformación Best-Fit de Windows ANSI) y de WAFFLED (discrepancias de parseo de content-type). `parsergap` automatiza el descubrimiento de esas grietas para un despliegue concreto: fuzzea el par (WAF, app) buscando entradas donde su interpretación diverge, y de ahí deriva el bypass.

Estándar de ingeniería y stack común: [[34 - Estándar de ingeniería del catálogo Python]].

# El problema que resuelve

Un blocklist de WAF es una carrera perdida a largo plazo; una **discrepancia de parseo** es un fallo estructural que sobrevive a las actualizaciones de reglas. Encontrarlas a mano exige conocer trucos concretos (doble URL-encoding, `%c0%ae`, homoglifos fullwidth `＝＆；`, best-fit mapping, content-type malformado, parámetros duplicados) y probarlos uno a uno. `parsergap` lo trata como lo que es: un problema de **fuzzing diferencial**. Genera transformaciones semánticamente equivalentes o casi-equivalentes de un payload, las envía, y busca el caso donde el WAF **no bloquea** pero la aplicación **sí procesa** el payload — el bypass. La clave es tener dos oráculos: "¿pasó el WAF?" y "¿la app lo interpretó como quería?".

# Alcance del proyecto

Tres piezas:

1. **Generador de transformaciones.** Un corpus de mutaciones basadas en discrepancias conocidas más fuzzing guiado: codificaciones (URL simple/doble, overlong UTF-8, unicode compatibility/NFKC), **best-fit mapping** (los caracteres Unicode que Windows ANSI colapsa a ASCII peligroso), homoglifos fullwidth, estructura de `Content-Type` (boundary malformado, charset, duplicados), parameter pollution, y case/whitespace. `Hypothesis` para explorar el espacio de forma dirigida por propiedades.
2. **Doble oráculo.** Oráculo del WAF: ¿la petición fue bloqueada, pasó limpia, o pasó marcada? Oráculo de la app: ¿el payload llegó y se interpretó? — idealmente un canario reflejado o un efecto observable (error SQL, reflexión XSS, ejecución). Un bypass es "pasó el WAF" ∧ "la app lo procesó".
3. **Minimizador y clasificador.** Cuando encuentra un bypass, lo reduce a la transformación mínima responsable (qué carácter/estructura exacta causa la divergencia) y lo clasifica por tipo de discrepancia — para el informe y para entender la causa raíz.

# El problema que la versión anterior de esta nota no veía: el cliente te delata

Este es **el proyecto del catálogo donde el fingerprint de cliente no es un detalle de implementación, sino una contradicción arquitectónica**. La nota pedía un «cliente de bytes crudos» —correcto, y obligatorio: cualquier librería que normalice la petición destruye el caso de prueba— sin reparar en que un cliente de bytes crudos sobre un socket TLS propio tiene un **JA4 que no se parece a ningún navegador del mundo**.

Y eso ya no es un detalle:

- **AWS WAF incorporó JA4 en marzo de 2025**, con agregación para reglas basadas en tasa: se puede limitar por huella, no solo por IP. Rotar IPs no salva una campaña de fuzzing si la huella es constante.
- **Cloudflare usa señales JA4 en WAF y Bot Management**, y **contrasta la huella JA4 contra el `User-Agent`**: declarar que eres Chrome con un handshake que no es el de Chrome es, en sí, una señal.

> [!danger]+ La contradicción, y cómo se resuelve
> El proyecto necesita **bytes crudos en la capa HTTP** y simultáneamente **un handshake TLS indistinguible de un navegador**. No es lo mismo que el resto del catálogo, donde basta con cambiar de cliente HTTP: aquí la malformación es el producto, así que `curl_cffi` tal cual no sirve (no te deja emitir un `Content-Type` deliberadamente roto con la facilidad que hace falta).
>
> La salida es separar las dos capas: <mark style="background: #8000E1A6;">un transporte TLS con huella de navegador (uTLS vía `tls-client`, o `curl_cffi` configurado para ceder el socket) sobre el que se escriben los bytes HTTP a mano</mark>. Es trabajo real —y la razón principal de que la estimación de esta nota suba a cuatro semanas—, pero sin ello el fuzzer es trivialmente bloqueable por huella y los resultados contra cualquier WAF de CDN no son interpretables: no sabes si te bloqueó la regla o el fingerprint.
>
> Y la consecuencia operativa: **la rotación tiene que ser de huella, no solo de IP**. Un pool de perfiles JA4 verosímiles es parte del diseño, no una mejora futura.

# El WAF ya no responde sí o no

El segundo supuesto que la versión anterior arrastraba es que el oráculo del WAF es binario: 403 o pasa. Los WAF de 2026 puntúan.

Cloudflare tiene un **Attack Score** de aprendizaje automático y AWS WAF tiene reglas basadas en modelo; ninguno de los dos decide solo por firma. Eso rompe la premisa «el WAF ve algo inofensivo» de dos maneras que importan:

| Efecto | Consecuencia para el diseño |
| - | - |
| Una transformación best-fit puede **puntuar alto** aunque no case ninguna firma | El bypass por discrepancia no está garantizado contra un scorer: hay que medirlo, no asumirlo |
| El WAF puede **dejar pasar y marcar** (log, challenge diferido, degradación de reputación) | <mark style="background: #FF5582A6;">«Pasó» y «pasó sin dejar rastro» son resultados distintos</mark>, y un pentest que no los separa reporta un bypass que el SOC vio entero |
| El bloqueo puede llegar **después**, por tasa o reputación acumulada | Un resultado positivo temprano puede invalidarse al minuto 10; el fuzzer necesita detectar el cambio de régimen y no atribuirlo al payload |

Por eso el `WafOracle` del proyecto tiene **cuatro estados**, y modelarlo así desde el principio es lo que separa una herramienta de auditoría de un generador de ruido.

```mermaid
stateDiagram-v2
  [*] --> Enviada
  Enviada --> Bloqueada : 403 / challenge inmediato
  Enviada --> PasadaLimpia : 2xx y score bajo<br/>(si el WAF lo expone)
  Enviada --> PasadaMarcada : 2xx pero con señal<br/>(header de score, challenge diferido,<br/>latencia anómala)
  Enviada --> Estrangulada : 429 / bloqueo por tasa<br/>agregada por IP o JA4

  Bloqueada --> [*] : no es bypass
  PasadaLimpia --> AppOracle : candidato fuerte
  PasadaMarcada --> AppOracle : candidato, pero el SOC lo vio
  Estrangulada --> Pausa : NO es información sobre el payload
  Pausa --> Enviada : rotar huella + origen,<br/>reencolar el caso

  AppOracle --> Bypass : la app procesó
  AppOracle --> FalsoPositivo : la app tampoco lo procesó
```

El estado `Estrangulada` es el que más errores evita: <mark style="background: #FFB8EBA6;">un 429 no dice nada sobre el payload</mark>, y tratarlo como «no bloqueado» o como «bloqueado» contamina todo el espacio de búsqueda. El caso se reencola después de rotar, no se clasifica.

# Funcionalidades principales

| Funcionalidad | Por qué importa |
| --- | --- |
| Fuzzing diferencial con doble oráculo | La idea central: un bypass es una divergencia WAF↔app, no "el WAF no bloqueó"; medir ambos lados elimina falsos positivos |
| Corpus best-fit / Unicode compatibility | Reproduce WorstFit y la familia de transformaciones Unicode que colapsan a ASCII peligroso — bypasses durables, no ofuscación |
| Fuzzing de estructura de Content-Type | La línea WAFFLED: el WAF y la app disienten sobre dónde empieza el cuerpo/parámetro; fértil y poco explorada |
| **Transporte con huella de navegador + rotación de JA4** | Sin esto, el fuzzer es bloqueable por huella y los resultados contra un WAF de CDN no son interpretables |
| **Oráculo de WAF de cuatro estados** | Separa bloqueo, paso limpio, paso marcado y estrangulamiento: los dos últimos son los que corrompen los resultados si se ignoran |
| Minimización del bypass | Reduce a la transformación mínima responsable: un informe con "este carácter concreto" vale mucho más que "esta cadena de 200 bytes" |
| Fingerprint del WAF | Adaptar el corpus al WAF detectado (Cloudflare, AWS WAF, ModSecurity/CRS) porque cada uno normaliza distinto |

# Funcionalidades secundarias

- **Payload-agnóstico**: el mismo motor sirve para colar SQLi, XSS, command injection o path traversal — el payload objetivo es un parámetro, la discrepancia es lo que se busca.
- **Diagnóstico del inspector**: como en el bloque de evasión de perímetro del vault, usar las divergencias también para *identificar* qué inspecciona el WAF (dónde normaliza, dónde no), no solo para evadirlo.
- **Regresión de bypass**: guardar el bypass encontrado y reejecutarlo tras un cambio del WAF para ver si sigue vivo (útil en retests y para el cliente).
- **Medición contra scorer vs. firma**: comparar la tasa de éxito del corpus contra ModSecurity/CRS (firmas) y contra un WAF con puntuación ML, para cuantificar cuánto del bypass por discrepancia sobrevive al cambio de paradigma. Es material de charla por sí solo.

# Casos de uso y actores

- **Bug hunter / pentester web** frente a una app protegida por WAF donde el payload directo rebota.
- **Equipo de AppSec / plataforma**: validar que su WAF y su app normalizan igual, antes de confiar en el WAF como control.
- **Investigación**: caracterizar las discrepancias de un WAF concreto es material de charla (la línea WorstFit/WAFFLED sigue dando frutos).

# Qué existe ya y dónde se queda corto

- **WAFFLED** (Akhavani et al., ACSAC 2025) demostró el fuzzing de discrepancias de content-type; es investigación, no una herramienta de operador reutilizable y payload-agnóstica.
- **WorstFit** (Orange Tsai & splitline, DEVCORE, Black Hat EU 2024) documentó el best-fit mapping; hay PoCs, no un fuzzer que lo integre con otras discrepancias y un doble oráculo.
- **Herramientas de bypass de WAF** (payloads de HackTricks, `nuclei` templates, one-liners): son catálogos de trucos conocidos, no descubren la grieta específica de *este* despliegue.
- **`curl_cffi` / `tls-client`**: resuelven la huella TLS, no el fuzzing ni la malformación HTTP. Son el transporte, no el proyecto.

El hueco: **un fuzzer diferencial de propósito general con doble oráculo, transporte con huella creíble, que descubra la discrepancia de parseo del objetivo concreto**, en vez de reprobar la lista de trucos públicos.

# Lo que la defensa de 2026 te va a romper

Además del fingerprint y del scoring, que ya tienen sección propia por lo estructurales que son:

- **Es el proyecto más ruidoso del catálogo.** Fuzzear genera miles de peticiones, muchas bloqueadas, contra un control cuya razón de existir es detectar justo eso. El régimen `low-and-slow` no es una mejora de OPSEC: es la condición para que los resultados sean válidos, porque en cuanto entras en estrangulamiento dejas de medir el parser.
- **La reputación de origen es acumulativa.** Cloudflare y AWS degradan la confianza de una IP y de una huella tras una ráfaga; el efecto persiste después de parar. Un fuzzing agresivo puede inutilizar tu infraestructura de pruebas para el resto del engagement.
- **Los WAF de CDN normalizan en el edge, y cada vez más.** Varias de las discrepancias históricas se cerraron al unificar la normalización; el corpus público envejece rápido. El valor está en **descubrir la grieta de este despliegue**, no en reprobar la lista — y eso hay que repetirlo en el README porque es contraintuitivo.
- **El alcance tiene que mencionar el WAF explícitamente.** Muchos programas de bug bounty prohíben de forma expresa las pruebas automatizadas contra el WAF o las limitan en tasa. Es una de las pocas herramientas del catálogo cuyo uso normal puede violar el alcance aunque el objetivo esté autorizado.

# Por qué Python

Es manipulación byte a byte de codificaciones y Unicode, y fuzzing dirigido por propiedades — el terreno de `codecs`, `unicodedata` e `Hypothesis`. La tabla de best-fit mapping y las normalizaciones Unicode se manejan nativamente; `Hypothesis` da el fuzzing guiado y la minimización (*shrinking*) casi gratis, que es justo lo que hace falta para reducir el bypass. En Go reimplementarías el shrinking de Hypothesis y pelearías con las tablas Unicode. El precio a pagar es el transporte: la huella TLS creíble hay que traerla de `curl_cffi` o de un binding a `tls-client`, porque el stack TLS nativo de Python no la da.

# Arquitectura

Es un **fuzzer diferencial**, y su arquitectura es la de `Hypothesis`: una *estrategia* que genera transformaciones y un *doble oráculo* que decide si hay divergencia. La minimización (*shrinking*) —reducir un bypass de 200 bytes a "este carácter"— la da `Hypothesis` casi gratis y es media utilidad del proyecto. La pieza que hay que diseñar bien es el **transporte**: bytes crudos en HTTP sobre un TLS con huella de navegador, con rotación de perfil.

```mermaid
flowchart TB
  FP["Fingerprint WAF<br/>+ stack backend"] --> STRAT["Estrategia de mutación<br/>(Hypothesis)"]
  CORP["Corpus: best-fit,<br/>Unicode NFKC, content-type, PP"] --> STRAT
  STRAT --> TR["Transporte<br/>TLS huella navegador<br/>+ bytes HTTP crudos"]
  POOL["Pool de perfiles JA4<br/>+ orígenes"] --> TR
  TR --> W["WafOracle<br/>(4 estados)"]
  TR --> A["AppOracle<br/>(canario/efecto)"]
  W --> THR{"¿Estrangulada?"}
  THR -->|sí| ROT["Rotar perfil + origen<br/>y reencolar"]
  ROT --> TR
  THR -->|no| DIFF["Doble oráculo:<br/>pasó ∧ procesó = bypass"]
  A --> DIFF
  DIFF --> MIN["Minimización (shrink)<br/>→ transformación mínima"]
```

- **Estrategia de mutación**: corpus de discrepancias conocidas (best-fit, NFKC, content-type malformado, parameter pollution) + generación dirigida de `Hypothesis`.
- **Transporte**: envía exactamente los bytes generados sobre un handshake que no delata; no delega la codificación a la librería ni la huella al stack TLS por defecto.
- **Doble oráculo**: `WafOracle` (cuatro estados) + `AppOracle` (¿canario reflejado/efecto observable?). Bypass = pasó ∧ procesó, con el matiz de si pasó marcado.
- **Minimizador**: `Hypothesis` reduce al carácter/estructura responsable, y el clasificador etiqueta el tipo de discrepancia.

Decisión de ingeniería: el `AppOracle` es la mitad difícil y se diseña como **interfaz pluggable** (canario reflejado, error SQL, ejecución OOB), porque "el WAF no bloqueó" sin confirmar que la app procesó genera falsos positivos. El fingerprint del backend condiciona el corpus (best-fit solo aplica a ANSI de Windows) — se comprueba antes de fuzzear para no perder el tiempo.

# Stack de implementación (Python)

| Capa | Librería | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Fuzzing diferencial | `Hypothesis` | Generación dirigida por propiedades y *shrinking* automático al caso mínimo — justo lo que se necesita, sin escribirlo | Fuzzer propio — reimplementar el shrinking |
| Unicode/codecs | `codecs` + `unicodedata` | Normalización NFKC y transformaciones Unicode con la semántica real; base para reproducir best-fit | Tablas a mano — incompletas y con errores |
| Corpus best-fit | tablas de Windows (WorstFit) | El conjunto de caracteres que ANSI colapsa a ASCII peligroso; corpus de alto valor | Adivinar caracteres — cobertura pobre |
| Transporte | `curl_cffi` / `tls-client` (uTLS) + escritura de bytes a mano | Huella TLS de navegador **y** malformación HTTP; `httpx` declara `h1` en JA4 aunque uses HTTP/2, y un socket propio no se parece a nada | `requests`/`httpx` a secas — normalizan la petición y la huella delata |
| Test | `pytest` + WAF en Docker (ModSecurity+CRS) | Validar bypass y minimización contra un WAF real reproducible | Probar contra un WAF de producción — ruidoso, no reproducible |

> **Transversal**: `uv`, `ruff`, `mypy --strict`, `rich`/`structlog`, `uv tool`/`pipx` — detalle en [[34 - Estándar de ingeniería del catálogo Python]].

# Plan de implementación por fases

1. **Transporte + doble oráculo (semanas 1-2)**: bytes HTTP crudos sobre TLS con huella de navegador, y el `WafOracle` de cuatro estados contra ModSecurity+CRS en Docker delante de una app vulnerable, con canario reflejado. Es la fase larga y la que decide si el proyecto es interpretable; **no se acorta**.
2. **Corpus + fuzzing con Hypothesis**: integrar codificaciones y estructura de content-type como estrategia, con generación dirigida y minimización automática.
3. **Best-fit / Unicode + fingerprint de backend**: reproducir WorstFit, comprobar el stack antes de aplicar el corpus ANSI; encontrar el primer bypass durable minimizado.
4. **Rotación de huella + AppOracle pluggable + informe**: pool de perfiles JA4 y orígenes con reencolado, oráculos alternativos (error SQL, OOB), reejecución del bypass tras cambio de regla (durabilidad), y el informe con la transformación responsable.

# Cosas a tener en cuenta

> [!warning]+ El cliente HTTP puede sabotear el fuzzing — de dos maneras
> La primera, conocida: muchas librerías normalizan o corrigen la petición antes de enviarla (reordenan headers, arreglan el content-type, re-codifican la URL), destruyendo justo la malformación que quieres probar. Si el cliente lo "arregla", estás fuzzeando tu propio cliente, no el WAF.
> La segunda, menos obvia y más cara: el cliente que **no** normaliza suele tener una huella TLS inexistente en la naturaleza, y entonces mides el bloqueo por fingerprint creyendo que mides el parser. Hay que verificar en el cable **las dos cosas**: que los bytes salen como se generaron, y que el `ClientHello` se parece al de un navegador real.

- **Necesitas un oráculo de app fiable.** "El WAF no bloqueó" no basta: quizá la app tampoco lo procesó. Sin un canario reflejado o un efecto observable, generas falsos positivos. Diseñar el oráculo de app es la mitad del trabajo.
- **Best-fit depende del backend.** Las transformaciones best-fit son de la API ANSI de Windows; contra un backend Linux/UTF-8 no aplican igual. Fingerprint del stack para no perder el tiempo con un corpus irrelevante.
- **Ruidoso y potencialmente disruptivo.** Fuzzear un WAF genera muchos 403 y puede disparar bloqueos de IP, de huella y degradación de reputación. Cruzar con la doctrina de evasión de perímetro (low-and-slow, rotación de origen *y de huella*) y respetar el alcance.
- **La grieta es del despliegue, no universal.** Un bypass contra este WAF+app puede no funcionar contra otro. Es una feature, no un límite: encuentra el de *tu* objetivo, que es lo que un catálogo público no te da.

# Dónde se tuerce

- **Empezar por el corpus.** Es la parte divertida y la que no se puede interpretar sin transporte ni oráculo. Con un `requests` «provisional» en la fase 1, los primeros resultados son indistinguibles de ruido y además generan confianza falsa en el corpus.
- **Oráculo binario.** Tratar todo 2xx como «pasó» mete en el corpus efectivo transformaciones que el WAF vio y registró, y mezcla los 429 con los éxitos. Cuatro estados o nada.
- **Rotar solo IPs.** Es el reflejo heredado de la evasión clásica y ya no basta: con agregación por JA4, mil IPs con una huella son una huella. El pool de perfiles va en el diseño.
- **Fuzzear producción del cliente sin acordarlo.** Es la herramienta del catálogo con más probabilidad de degradar un servicio o de quemar la infraestructura de pruebas. El alcance tiene que nombrar el WAF, la tasa y la ventana.

# Fuera de alcance

No es un escáner de vulnerabilidades (no busca el SQLi/XSS: recibe un payload que ya sabes que la app procesaría sin WAF, y busca cómo colarlo). No ataca el TLS ni descubre el origen real (eso es el bloque de evasión de perímetro; aquí el TLS solo se imita). No hace DoS del WAF.

# El entregable

**Criterio de terminado.** Contra un laboratorio con WAF (p. ej. ModSecurity + CRS) delante de una app vulnerable, `parsergap` descubre al menos un bypass por discrepancia de parseo (Unicode/best-fit o content-type), lo minimiza a la transformación responsable, y verifica con el doble oráculo que el WAF no bloquea pero la app sí procesa; distingue correctamente los cuatro estados del oráculo, incluido el estrangulamiento inducido a propósito; y un cambio de regla del WAF que no toque la discrepancia deja el bypass vivo (demostrando su durabilidad).

**La métrica de impacto.** <mark style="background: #FF5582A6;">La durabilidad del bypass frente a la actualización de reglas</mark>: se encuentra un bypass, se actualiza el CRS a la versión siguiente, y se mide si sigue vivo — contrastado contra un bypass por ofuscación clásica, que muere. La cifra que se enseña: «de los N bypasses por ofuscación, cero sobreviven a la actualización de reglas; de los M por discrepancia de parseo, M siguen vivos». Esa comparación **es** la tesis del proyecto, y es medible de forma barata y reproducible. Métrica secundaria y original: **qué fracción del corpus por discrepancia sobrevive a un WAF con puntuación ML** frente a uno por firmas — nadie ha publicado ese número.

**El laboratorio.** Dos WAF delante de la misma app vulnerable: ModSecurity + CRS en Docker (firmas, versionable, es donde se mide la durabilidad) y un segundo con puntuación —el modo de evaluación de un WAF comercial o un scorer propio— para la métrica secundaria. Backends duplicados: uno Linux/UTF-8 y uno Windows/ANSI, porque el corpus best-fit solo tiene sentido contra el segundo y esa comparación es parte del resultado. Y un escalón de tasa configurable para poder **inducir el estrangulamiento** y verificar que el oráculo lo clasifica bien.

**La demo.** El antes y el después de la actualización de reglas. Treinta segundos: una tabla con dos columnas, «bypass por ofuscación» y «bypass por discrepancia», y dos filas, CRS 4.x y CRS 4.x+1. La primera columna se pone roja; la segunda no. Debajo, la transformación mínima responsable: un solo carácter. El README abre con la tesis: *ofuscar el payload te dura hasta la próxima actualización de reglas; una discrepancia de parseo es un fallo estructural que sigue ahí*.

# Conexiones en el vault

Comparte raíz con el proyecto [[22 - Envenenador de caché por confusión de clave]] (dos parsers que no coinciden) y con [[06 - Introducción a HTTP Request Smuggling]] (la discrepancia de parseo por excelencia entre front y back). La evasión de WAF y el fingerprint conectan con [[27 - Evasión en recon y fuzzing]] y [[28 - Origen real tras WAF, CDN y balanceadores]]; el corpus de codificaciones, con [[05 - Bypass de caracteres comunes]] de SQLi avanzado. La doctrina de "deformar el paquete está muerto, parecerse a lo normal sobrevive" viene de [[08 - Cómo te ve el defensor]], y la capa de huella de cliente está desarrollada en [[34 - Estándar de ingeniería del catálogo Python]].

> [!info]+ Fuentes
> - Orange Tsai & splitline (DEVCORE), [WorstFit: Unveiling Hidden Transformers in Windows ANSI](https://devco.re/blog/2025/01/09/worstfit-unveiling-hidden-transformers-in-windows-ansi/) (Black Hat EU 2024) — best-fit mapping.
> - Akhavani et al., *WAFFLED: Exploiting Parsing Discrepancies* (ACSAC 2025) — fuzzing de estructura de content-type.
> - AWS, [anuncio de soporte JA3/JA4 en AWS WAF](https://aws.amazon.com/about-aws/whats-new/2025/03/aws-waf-ja4-fingerprinting/) (marzo de 2025) — huella como señal y como clave de agregación para reglas de tasa (consultado 2026-12-27).
> - Cloudflare, [JA4 signals en WAF y Bot Management](https://developers.cloudflare.com/bots/additional-configurations/ja3-ja4-fingerprint/) — y el contraste huella ↔ `User-Agent`.
> - HackTricks, [Proxy / WAF Protections Bypass](https://hacktricks.wiki/en/pentesting-web/proxy-waf-protections-bypass.html) — catálogo de discrepancias conocidas como corpus base.
