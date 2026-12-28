---
tags:
  - Proyectos
  - Go
  - Web/Red-Team
  - Evasion
  - Tipo/Proyecto
Descripción: "Mide tu propia huella cross-layer (JA4, JA4H, HTTP/2, timing) y detecta las incoherencias que te delatan aunque hayas suplantado el fingerprint TLS"
Fecha de actualización: 2026-12-28
Nota previa: "[[01 - Registro de operación a prueba de manipulación]]"
Nota siguiente: "[[03 - Rastreador de flujo de datos de caja negra]]"
Area: "[[Proyectos ofensivos.base|Proyectos ofensivos]]"
Estado: Idea
Dificultad: 2
Esfuerzo: 2-3 semanas
Lenguaje: Go
---

**Nombre propuesto**: `mirror`

Suplantar el fingerprint TLS de Chrome es un problema resuelto: `uTLS` lleva años permitiéndolo y `curl-impersonate` lo empaqueta. El problema que **no** está resuelto es saber si tu suplantación es coherente. <mark style="background: #ADCCFFA6;">Un `JA4` perfecto de Chrome combinado con un orden de cabeceras que no es el de Chrome, o con una ventana HTTP/2 que no coincide, es más sospechoso que no haber suplantado nada</mark>: los sistemas que importan ya no miran una sola capa, miran la coherencia entre todas.

Este proyecto no suplanta nada. Te dice **cómo te ven**, y en qué capa se rompe tu disfraz.

# El problema que resuelve

En 2026, `JA4+` está desplegado en Cloudflare, AWS —que incorporó JA4 a su WAF en marzo de 2025 y permite agregar reglas de tasa por huella— y VirusTotal, y la recomendación explícita de los defensores es la **detección cruzada**: contrastar `JA4` (TLS) con `JA4H` (cabeceras HTTP), `JA4T` (parámetros TCP) y las `SETTINGS` de HTTP/2 para cazar inconsistencias. Un cliente que dice ser Chrome en el `ClientHello` pero negocia HTTP/1.1, o que declara un `User-Agent` de navegador con una huella TLS de Go, se marca solo.

El pentester y el bug hunter operan a ciegas frente a esto. Sabes que te han bloqueado; no sabes **por qué capa**. Y el ciclo de prueba y error contra un WAF de producción es caro: cada iteración es un baneo de IP.

# Alcance del proyecto

Una herramienta con dos modos que comparten el mismo motor.

**Modo espejo.** Levanta un servidor propio que actúa de superficie de medición: recibe la conexión de tu herramienta y devuelve un informe completo de todo lo observable. El `ClientHello` crudo y su `JA4`; la lista de extensiones, de cifrados y de grupos soportados, **con la advertencia de orden que se explica abajo**; los parámetros TCP de la SYN (`JA4T`); el orden exacto de las cabeceras HTTP y su capitalización (`JA4H`); las `SETTINGS`, la tabla de prioridades y el tamaño de ventana de HTTP/2; y el perfil temporal entre peticiones.

**Modo veredicto.** Compara ese perfil contra una **base de referencia** de clientes reales —Chrome, Firefox, Safari, Edge, y también `curl`, `python-requests` y `Go net/http`— y señala qué campos no cuadran:

```shell-session
$ mirror check --profile chrome-142 --target http://localhost:8443
[ok]    JA4    t13d1516h2_8daaf6152771_b1ff8ab2d16f   coincide con chrome-142
[ok]    ALPN   h2,http/1.1
[nota]  JA4_r  orden de extensiones distinto — esperado: Chrome permuta por conexión
[FALLO] JA4H   orden de cabeceras difiere en posición 3
        esperado: sec-ch-ua, sec-ch-ua-mobile, sec-ch-ua-platform, upgrade-insecure-requests
        recibido: sec-ch-ua, upgrade-insecure-requests, sec-ch-ua-mobile
[FALLO] H2     SETTINGS_INITIAL_WINDOW_SIZE=65535 (chrome-142 usa 6291456)
[FALLO] H3     el perfil chrome-142 intenta h3; este cliente nunca lo ofreció
[AVISO] TIMING intervalo constante de 200 ms ± 3 ms — ningún navegador es tan regular
```

<mark style="background: #FF5582A6;">Esa salida es exactamente lo que un pentester no tiene hoy</mark> y lo que convierte "me bloquean y no sé por qué" en una lista de cuatro cosas que arreglar.

# Funcionalidades principales

| Funcionalidad | Detalle |
| --- | --- |
| Cálculo de `JA4`, `JA4H`, `JA4T` y `JA4S` | Implementación propia sobre la especificación de FoxIO, no una dependencia opaca |
| Base de referencia versionada | Perfiles de navegador con número de versión y fecha de captura. **Caducan**: un perfil de Chrome de hace seis meses ya no coincide con el Chrome de hoy |
| Diferencial campo a campo | No un "coincide / no coincide", sino qué extensión sobra, cuál falta y en qué posición — distinguiendo los campos cuyo orden es significativo de los que no |
| Coherencia entre capas | El veredicto no es por capa sino **cruzado**: un `JA4` de navegador con `SETTINGS` de librería es el hallazgo, no cada mitad por separado |
| Análisis de temporización | Distribución de intervalos entre peticiones frente a la de navegación humana; detecta la regularidad de máquina |
| Modo pasivo sobre `pcap` | Calcular los mismos fingerprints sobre una captura, para auditar el tráfico que generó otra herramienta |

# Funcionalidades secundarias

- **Captura de perfiles de referencia**: el flujo que regenera la base lanzando un navegador real contra el servidor espejo y exportando el perfil. No es un script auxiliar, es lo que impide que la herramienta caduque.
- **`mirror diff <perfilA> <perfilB>`**: comparar dos versiones del mismo navegador para ver qué cambió entre ellas, que es la forma de medir la deriva y decidir cada cuánto hay que recapturar.
- **Modo servidor permanente** en un dominio propio, para medir desde la red del objetivo cómo se ve tu tráfico después de atravesar su proxy de salida — que a veces reescribe cabeceras y rompe tu coherencia sin que lo sepas.
- **Veredicto inverso (`--be-visible`)**: comprobar que eres **reconocible** como el pentester autorizado, que es el requisito de un ejercicio no evasivo y el caso que ninguna herramienta cubre.
- **Exportación del perfil a formato `uTLS`**: emitir la especificación de `ClientHello` que haría falta para parecerse al objetivo, como salida de diagnóstico. No suplanta, pero deja el trabajo hecho para quien sí.

# Casos de uso y actores

**Actores:**

- **Bug hunter bloqueado por un WAF** que necesita saber en qué capa le cazan antes de gastar otra IP.
- **Red teamer** que va a operar con un implante y quiere medir su huella antes de desplegarlo — el caso que consume el [[15 - Implante C2 con OPSEC medible]].
- **Equipo azul o *purple*** que quiere verificar que su bot management distingue de verdad lo que cree distinguir, usando clientes con huella conocida como verdad-terreno.
- **Desarrollador de tooling ofensivo** que quiere saber qué firma deja la librería HTTP que acaba de elegir.

**Casos de uso:**

- Diagnosticar un bloqueo: la herramienta pasa el `JA4` pero falla en `JA4H` y en las `SETTINGS`, y ahí está la respuesta.
- Validar una suplantación con `uTLS` antes de usarla contra producción, en local y sin gastar un intento.
- Auditar un `pcap` ya capturado para saber qué huella dejó una campaña pasada.
- Demostrar en un informe *purple* que el despliegue de bot management del cliente no detecta una incoherencia concreta, con la captura que lo prueba.

# Qué existe ya y dónde se queda corto

- **`uTLS`** (Go) da control total sobre el `ClientHello` y trae presets de navegador. Es la pieza con la que se *construye* el disfraz, no con la que se *verifica*.
- **`curl-impersonate`** replica el conjunto TLS + HTTP/2 de navegadores concretos. Resuelve el caso "quiero que mi `curl` parezca Chrome", pero no dice nada sobre una herramienta arbitraria.
- Los **servicios web de fingerprinting** (los `tls.peet.ws` y similares) muestran tu `JA3`/`JA4` y poco más: no comparan contra una referencia, no cubren TCP ni el perfil temporal, y obligan a mandar tu tráfico a un tercero — inaceptable durante un engagement.

El hueco es la **verificación cruzada local y offline**. Nadie te da hoy un veredicto de coherencia.

# Lo que la defensa de 2026 te va a romper

Tres cosas cambiaron desde que se escribió la primera versión de esta nota, y la primera es una corrección a la propia nota.

> [!danger]+ Errata: el orden de las extensiones no es comparable contra Chrome
> La versión anterior proponía medir y comparar «el orden literal de las extensiones y de los grupos soportados». <mark style="background: #FF5582A6;">Para Chrome eso no significa nada</mark>: desde la versión 110 (desplegado desde enero de 2023) Chrome **permuta** el conjunto de extensiones del `ClientHello` en cada conexión —del orden de 15! permutaciones posibles—, precisamente para que servidores y *middleboxes* dejen de fijarse en ese detalle. El efecto práctico es que cada conexión de Chrome produce un `JA3` distinto. `JA4` lo tolera porque **ordena** la lista de extensiones antes de hashear; la variante `JA4_r` conserva el orden original. La consecuencia de diseño: la base de referencia tiene que marcar, campo a campo, **si su orden es significativo**, y el comparador tratar un orden distinto como «esperado» en los clientes que permutan y como señal en los que no — que son, convenientemente, las herramientas. Firefox ha considerado lo mismo; conviene comprobar el estado antes de capturar un perfil nuevo.

- **ECH mueve la superficie de medición.** `TLS Encrypted Client Hello` es ya **RFC 9849** (Proposed Standard, marzo de 2026) y cifra el `ClientHello` completo, SNI incluido. Lo que un observador fingerprintea pasa a ser el `ClientHello` **externo**, no el real, y aparece un campo nuevo: la propia extensión ECH, cuya presencia o ausencia es en sí misma una señal. Hay además una contramedida que complica el análisis: clientes que envían una extensión ECH aleatorizada **aunque no usen ECH**, para que un intermediario no pueda distinguir qué conexiones llevan privacidad reforzada. El despliegue real sigue concentradísimo —en torno al millón de despliegues activos, el 99,99 % bajo Cloudflare, según una medición de IFIP Networking 2026—, así que hoy es un caso a modelar y no la norma; dejarlo fuera de la primera versión es razonable, dejarlo fuera del modelo de datos no.
- **HTTP/3 dejó de ser un extra y pasó a ser una señal por omisión.** El fingerprint de QUIC se calcula **antes de la primera petición HTTP/3**, a partir del handshake TLS 1.3 dentro del `Initial` y de la trama `SETTINGS` de HTTP/3 —que usa el mismo formato que HTTP/2 con claves propias—. Y hay una incoherencia barata que los vendedores ya puntúan: <mark style="background: #8000E1A6;">un cliente que se declara Chrome y **nunca intenta** `h3` contra un servidor que lo ofrece es sospechoso por lo que no hace</mark>. Esa es una comprobación que `mirror` puede hacer y que ninguna herramienta hace.
- **La huella por defecto de Go es peor que la de Python.** Un `JA4` de `python-requests` identifica *un script*. El `JA4` del `crypto/tls` de Go identifica *un binario Go*, y en el tráfico que llega a un WAF los binarios Go que escanean son abrumadoramente `nuclei`, `httpx`, `ffuf` y compañía. Tu huella por defecto no te hace genérico: te clasifica como tooling ofensivo. Es un argumento a favor de este proyecto y una advertencia para el resto del tramo.

# Por qué Go

Tres razones, y la primera es decisiva: **el ecosistema de fingerprinting TLS está en Go**. `uTLS` es la referencia para construir y parsear `ClientHello` arbitrarios, y es también la única forma práctica de **deserializar** uno crudo sin escribir el parser de records a mano. Reimplementar eso en Python es trabajo que ya está hecho aquí.

La segunda es que el servidor espejo necesita <mark style="background: #FFB8EBA6;">leer los bytes del handshake antes de que la librería TLS los normalice</mark>, y en Go eso se resuelve limpiamente envolviendo el `net.Conn` con un `io.TeeReader` que captura el primer record antes de entregárselo a `tls.Server`. La tercera es que `gopacket` da los parámetros TCP de la SYN para `JA4T` y `x/net/http2` el framer para leer `SETTINGS` sin inventarse nada: las cuatro capas que hay que medir tienen librería madura en el mismo lenguaje.

# Arquitectura

El núcleo es un conjunto de **funciones puras**: bytes → fingerprint. Ni el cálculo de `JA4` ni el comparador tocan la red, y eso permite que toda la suite corra sobre vectores de la especificación de FoxIO y sobre `pcap` guardados, sin levantar un servidor.

```mermaid
flowchart TB
  CLI["Cliente a medir<br/>curl · requests · Go · uTLS · navegador"] --> CAP
  PCAP["Captura pcap<br/>modo pasivo"] --> CAP
  subgraph CAP["Adquisición · adaptadores"]
    A1["Servidor espejo<br/>TeeReader sobre net.Conn"]
    A2["Lector de pcap<br/>gopacket"]
    A3["Listener QUIC<br/>quic-go"]
  end
  CAP --> NUC
  subgraph NUC["Núcleo puro · bytes → fingerprint"]
    F1["JA4 · TLS<br/>extensiones ORDENADAS"]
    F2["JA4_r · orden original<br/>solo informativo en Chrome"]
    F3["JA4H · cabeceras HTTP"]
    F4["JA4T · opciones TCP de la SYN"]
    F5["H2 SETTINGS · ventana · prioridades"]
    F6["H3 SETTINGS · QUIC transport params"]
    F7["Perfil temporal<br/>distribución de intervalos"]
  end
  NUC --> CMP
  CMP["Comparador cruzado<br/>campo a campo · orden significativo sí/no"]
  BASE[("Base de referencia<br/>versionada y con fecha")] --> CMP
  CMP --> V["Veredicto por capa<br/>+ incoherencias cruzadas"]
  V --> OUT["salida CLI · JSON<br/>export a spec uTLS"]
  NAV["Navegador real"] -.captura de perfil.-> BASE
```

La decisión de diseño que sostiene todo es que **cada campo de la base de referencia lleva un atributo de orden significativo**. Sin eso, el comparador no puede distinguir «Chrome permutó, es lo esperado» de «esta herramienta tiene el orden mal», y el veredicto miente en los dos sentidos.

# Stack de implementación (Go)

| Capa | Elección | Por qué (fundamento senior) | Alternativa descartada |
| --- | --- | --- | --- |
| Parseo de `ClientHello` | `refraction-networking/utls` | Es la única librería que deserializa un `ClientHello` crudo conservando extensiones, cifrados y grupos tal como llegaron | `crypto/tls` como servidor — `GetConfigForClient` entrega un `ClientHelloInfo` **ya parseado y normalizado**: pierdes exactamente lo que vas a medir |
| Captura del handshake | `io.TeeReader` sobre el `net.Conn` antes de `tls.Server` | Los bytes crudos del primer record sin reimplementar el handshake ni renunciar a terminar la conexión TLS | Sniffer externo — añade dependencia de privilegios y desacopla la medición de la conexión que la originó |
| TCP y `JA4T` | `github.com/gopacket/gopacket` | Opciones de la SYN (MSS, window scale, SACK, orden) que no son accesibles desde un socket aceptado. Es el *fork* vivo; `google/gopacket` está muerto | Leer `/proc/net/tcp` — no da las opciones del paquete, solo el estado del socket |
| HTTP/2 | `golang.org/x/net/http2` (framer) | Acceso directo a `SETTINGS`, `WINDOW_UPDATE` y la tabla de prioridades, que es lo que se compara | `net/http` con `http2` implícito — la capa alta no expone los frames |
| HTTP/3 y QUIC | `github.com/quic-go/quic-go` | Implementación madura en Go; da los *transport parameters* y las `SETTINGS` de H3, que es el fingerprint que se calcula antes de la primera petición | Dejar H3 fuera del modelo — se convierte en reescritura cuando el objetivo negocia `h3` |
| Hashes de JA4 | `crypto/sha256` + implementación propia de la spec | La spec de FoxIO es corta y explícita; implementarla deja la herramienta auditable y sin dependencia opaca. <mark style="background: #FFB8EBA6;">Ojo con la licencia: `JA4` es BSD de 3 cláusulas, pero `JA4S`/`JA4H` y otras van bajo FoxIO License</mark>, relevante solo si el proyecto fuera comercial | Librería de terceros que calcula JA4 — opaca, y la deriva de la spec te pilla sin saber qué cambió |
| Base de referencia | Ficheros JSON versionados en el repo, con versión de navegador y fecha de captura | El perfil **es** un dato con fecha de caducidad; tratarlo como código fuente obliga a verlo en el `git diff` | Base embebida en el binario sin fecha — miente con confianza a los tres meses |
| Estadística temporal | `gonum.org/v1/gonum/stat` | Comparar la distribución de intervalos contra la de navegación humana es un test de dos muestras, no una media | Umbral sobre la media — un jitter constante pasa el umbral y sigue siendo una máquina |
| CLI | `spf13/cobra` | `serve`, `check`, `diff`, `capture`, `pcap` | Flags a mano |

# Plan de implementación por fases

1. **Servidor espejo y `JA4` (días 1-4).** Captura del `ClientHello` crudo con `TeeReader`, parseo con `uTLS`, cálculo de `JA4` validado contra los vectores de la especificación. Criterio: `curl`, `python-requests` y un `Go net/http` desnudo ya se distinguen entre sí.
2. **Capas HTTP y la base de referencia (días 5-9).** `JA4H` con el orden y la capitalización de cabeceras, `SETTINGS` de HTTP/2, y el formato de perfil con el atributo de **orden significativo** por campo. Captura del primer perfil de navegador real.
3. **Comparador cruzado y veredicto (días 10-13).** El diferencial campo a campo, la lógica de coherencia entre capas y la salida legible. Aquí es donde el proyecto empieza a valer.
4. **TCP, temporización y modo pasivo (días 14-17).** `JA4T` sobre `gopacket`, perfil temporal con el test de distribución, y lectura de `pcap` para auditar tráfico ya capturado.
5. **HTTP/3, ECH y entregable (días 18+).** Listener QUIC con `quic-go`, modelado de la extensión ECH como campo de primera clase, `mirror diff` entre versiones y el laboratorio reproducible.

# Cosas a tener en cuenta

> [!warning]+ La base de referencia es el proyecto, no un accesorio
> Un perfil de navegador se queda obsoleto en semanas. <mark style="background: #FFB8EBA6;">Si la base no se puede regenerar de forma trivial, la herramienta miente con confianza a los tres meses</mark>. Diseña desde el principio el flujo de captura (un navegador real contra tu propio servidor espejo, exportando el perfil) y trátalo como parte del producto.

- **Go tiene una limitación real aquí y tiene solución.** Su `crypto/tls` no te da el `ClientHello` crudo con las extensiones en orden si actúas como cliente estándar, y como servidor, `tls.Config.GetConfigForClient` te entrega un `ClientHelloInfo` que **ya está parseado y normalizado**. La salida es leer los bytes del record antes de entregárselos a la librería y deserializarlos con `uTLS` — no hay que elegir entre medir y terminar la conexión.
- **Suplantar mejor no siempre es lo correcto.** Contra un objetivo con detección madura, un `Go net/http` honesto con un `User-Agent` que te identifica como el pentester autorizado puede ser la decisión acertada — y el equipo azul lo agradece. La herramienta debe servir igual para *parecerse* que para *comprobar que eres reconocible*, que es lo que pide un ejercicio no evasivo.
- **Cuidado con el efecto rebote.** Un fingerprint idéntico al de un navegador es indistinguible por definición, y algunas defensas responden a eso puntuando el *comportamiento* (secuencia de recursos cargados, ausencia de peticiones a favicon y fuentes). Medir la huella no te hace invisible; te quita las señales groseras.
- **La coherencia cruzada es el veredicto, no la suma de veredictos.** Un `JA4` correcto y unas `SETTINGS` incorrectas no son «uno bien y uno mal»: son **una** incoherencia, y es peor que tener las dos capas mal de forma consistente. El modelo de salida tiene que reflejarlo o el operador prioriza al revés.
- **El perfil temporal necesita volumen.** Decidir que un intervalo «es demasiado regular» con diez muestras es ruido. El test de distribución necesita decenas de peticiones, y la herramienta debe decir cuántas tiene y rebajar la confianza cuando no llegan.

# Dónde se tuerce

- **Se implementa la suplantación.** Es la tentación permanente: «ya que sé medir, suplanto». Ahí deja de ser `mirror` y se convierte en un `curl-impersonate` peor. La frontera es el proyecto.
- **Se captura la base una vez y no se vuelve.** El modo de fallo silencioso: a los seis meses la herramienta sigue dando veredictos, todos equivocados. `capture` y `diff` existen para que la caducidad sea visible, y si no se construyen en la fase 2 ya no se construyen.
- **Se mide capa por capa y no cruzado.** Un informe que lista siete fingerprints sin decir cuáles se contradicen es un volcado, no un veredicto — y es lo que ya ofrecen gratis los servicios web que el proyecto quiere sustituir.
- **Se descarta HTTP/3 del modelo, no solo de la versión 1.** Dejar `h3` fuera del alcance inicial es sensato; dejarlo fuera de las estructuras de datos obliga a reescribir el comparador cuando llegue.

# Fuera de alcance

No es un cliente HTTP evasivo ni un sustituto de `uTLS`. No hace la suplantación: la audita. Fusionar ambas cosas duplica un proyecto excelente que ya existe. Tampoco es un servicio web público —el tráfico que mide es el de un engagement y no sale de la máquina del operador— ni un detector de bots del lado del defensor.

# El entregable

**Criterio de terminado.** `curl`, `python-requests` y un `Go net/http` desnudo se distinguen entre sí y de un Chrome real solo con la salida de la herramienta; un cliente construido con `uTLS` que suplanta Chrome pasa el `JA4` y la herramienta caza al menos una incoherencia de capa superior; el orden distinto de extensiones de Chrome se reporta como **esperado** y no como fallo; y un `pcap` capturado aparte produce los mismos fingerprints que la medición en vivo.

**La métrica de impacto.** <mark style="background: #FF5582A6;">Cuántas capas de incoherencia quedan en una suplantación «buena» hecha con las herramientas actuales</mark>, medido sobre `curl-impersonate` y sobre un cliente `uTLS` con preset de Chrome. La forma de la cifra es «de las seis capas medibles, un `uTLS` con preset de Chrome falla en N», y es un dato que hoy nadie publica porque nadie lo mide. La métrica de apoyo: cero falsos fallos sobre los vectores de la especificación de FoxIO y sobre un Chrome real a lo largo de veinte conexiones consecutivas —que es donde la permutación de extensiones hunde a un comparador ingenuo—.

**El laboratorio.** `docker compose` con el servidor espejo y una batería de clientes: `curl`, `curl-impersonate`, `python-requests`, `Go net/http`, un cliente `uTLS` con preset, y un Chrome headless real. Cada uno con su perfil esperado versionado. Los casos difíciles plantados: veinte conexiones de Chrome seguidas para ejercitar la permutación, un cliente que declara `User-Agent` de Chrome sobre TLS de Go, y uno que negocia HTTP/2 sin ofrecer `h3`.

**La demo.** El `uTLS` que pasa el `JA4` y cae por las `SETTINGS`, en treinta segundos. Es el caso difícil y el argumento entero del proyecto: la suplantación que todo el mundo da por buena, con la capa que la delata señalada con el valor concreto que debería tener. El README abre con el problema: *sabes que te bloquean; no sabes por qué capa*.

# Conexiones en el vault

Los fundamentos del handshake que se está midiendo están en [[02 - Handshake TLS 1.2 y 1.3]]; el contexto de PKI y ALPN, en [[00 - Introducción a HTTPS y TLS]]. La huella es el peldaño más bajo de la Pyramid of Pain y conviene leerlo con [[01 - Frameworks de threat intelligence y la Pyramid of Pain]] delante: cambiar un `JA4` es barato para ti y por eso los defensores no se quedan ahí. La doctrina de cómo te ve el defensor está en [[08 - Cómo te ve el defensor]] y su aplicación al recon, en [[27 - Evasión en recon y fuzzing]].

Es el espejo al que se miran otros dos proyectos: el [[15 - Implante C2 con OPSEC medible]] usa su motor para auto-auditarse, y el [[11 - Auditor de visibilidad de EDR]] es esta misma idea trasladada de la red al sistema. La capa de huella de cliente del tramo Python se apoya en los mismos hechos ([[34 - Estándar de ingeniería del catálogo Python]]), y el contrato de ingeniería del tramo Go, en el [[35 - Estándar de ingeniería del catálogo Go]].

> [!info]+ Fuentes
> - FoxIO, [especificación de JA4+](https://github.com/FoxIO-LLC/ja4) — definición de `JA4`, `JA4S`, `JA4H`, `JA4T`, el ordenado de extensiones y el reparto de licencias por variante (consultado 2026-08-04).
> - `refraction-networking/utls`, [documentación](https://pkg.go.dev/github.com/refraction-networking/utls) — control y parseo del `ClientHello` en Go.
> - Fastly, [*A first look at Chrome's TLS ClientHello permutation in the wild*](https://www.fastly.com/blog/a-first-look-at-chromes-tls-clienthello-permutation-in-the-wild) — la permutación desde Chrome 110, el volumen de permutaciones y la caída del `JA3` común a partir de enero de 2023 (consultado 2026-12-28).
> - Cloudflare, [*JA4 signals*](https://blog.cloudflare.com/ja4-signals/) — uso en WAF y Bot Management, el cruce huella ↔ `User-Agent`, y por qué `JA3` no servía para QUIC.
> - AWS, [*AWS WAF adds JA4 fingerprinting*](https://aws.amazon.com/about-aws/whats-new/2025/03/aws-waf-ja4-fingerprinting-aggregation-ja3-ja4-fingerprints-rate-based-rules/) (marzo 2025) — la huella como control de primera clase y como clave de agregación para reglas de tasa.
> - IETF, [RFC 9849 — *TLS Encrypted Client Hello*](https://datatracker.ietf.org/doc/rfc9849/) (Proposed Standard, marzo 2026) — el cifrado del `ClientHello` completo y el desplazamiento de la superficie medible al `ClientHello` externo.
> - Devesh Shetty, [*JA4 in the Wild — Signal, Drift, and Evasion*](https://deveshshetty.com/blog/ja4-client-fingerprinting/) — deriva de perfiles entre versiones de navegador y detección cruzada de capas.
