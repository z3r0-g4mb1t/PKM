---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/H3
  - Tipo/Deteccion
Descripción: "El protocolo como eje de evasión: por qué un payload bloqueado por HTTP/2 puede pasar por HTTP/3, y cómo demostrarlo de forma reproducible"
Fecha de actualización: 2026-12-18
Nota previa: "[[05 - Race conditions sobre HTTP-3]]"
Nota siguiente: "[[07 - Detección, herramientas y hardening de HTTP-3]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Toda evasión de WAF se reduce a la misma asimetría: <mark style="background: #ADCCFFA6;">el filtro inspecciona **lo que cree** que es la petición, y el servidor procesa **otra cosa**</mark>. Es lo mismo que hace explotable el [[09 - TE.CL|smuggling]] y el [[04 - Técnicas avanzadas de Cache Poisoning|parameter cloaking]]. HTTP/3 añade un eje nuevo a esa asimetría, y es el menos explorado: **la versión del protocolo**.

> [!important]+ Qué es dato y qué es hipótesis en esta nota
> Lo que sigue mezcla dos cosas, y conviene distinguirlas antes de leerlo. **Dato verificado**: que la pila h3 es código distinto, más joven, y que buena parte del tooling y de los escáneres es ciego a ella ([[01 - Reconocimiento de HTTP-3 y endpoints h3-only|recon]]). **Hipótesis de trabajo**: que esa diferencia produce divergencias de filtrado en productos concretos. <mark style="background: #FFB8EBA6;">No hay, a diciembre de 2026, un estudio público que mida bypasses de WAF por h3 a escala</mark> — a diferencia de lo que sí existe para [[01 - Parsing por stack, WAF bypass y defensa de HPP|parameter pollution]], donde Ethiack midió 17 configuraciones. Esta nota es, por tanto, **metodología de testeo**, no un catálogo de bypasses confirmados. Trátala como un plan de pruebas y verifica cada punto contra el objetivo.

# El principio: tres pilas, tres oportunidades

Una petición puede llegar al mismo origen por tres caminos con **parsers distintos**:

```mermaid
graph LR
    A[Atacante] -->|HTTP/1.1 · TCP 443| W1[Parser h1]
    A -->|HTTP/2 · TCP 443| W2[Parser h2 + HPACK]
    A -->|HTTP/3 · UDP 443| W3[Parser h3 + QPACK]
    W1 --> N[Normalizador / reglas WAF]
    W2 --> N
    W3 --> N
    N --> O[Origen]
```

El diagrama de arriba es el caso **bueno**: un normalizador común donde convergen las tres pilas y se aplican las reglas una sola vez. <mark style="background: #FFB86CA6;">Cuando la convergencia no existe —o existe pero cada pila llega a ella con los campos ya transformados de forma distinta— aparece la divergencia</mark>. Y hay un caso peor y más común de lo que parece: que el dispositivo de inspección sea **inline sobre TCP** y, simplemente, **no vea** el tráfico UDP.

# El test base: la matriz de protocolo

Antes de nada, la prueba que debe hacerse ante **cualquier** bloqueo. Coge el payload que el WAF rechaza y mándalo por los tres caminos:

```shell-session
# El mismo payload, tres protocolos, misma ruta
$ P="/search?q=<script>alert(1)</script>"
$ for v in --http1.1 --http2 --http3-only; do
    printf '%-14s ' "$v"
    curl -sS -o /dev/null -w '%{http_code} %{http_version}\n' $v "https://target.htb$P"
  done
--http1.1      403 1.1
--http2        403 2
--http3-only   200 3
```

Esa tercera línea es el hallazgo. Y conviene insistir en el detalle de `--http3-only` frente a `--http3`: con `--http3` curl aplica *HTTPS eyeballing* (timeout duro de 200 ms, blando de 100 ms) y <mark style="background: #FF5582A6;">puede caer a HTTP/2 sin decírtelo</mark>, con lo que medirías el mismo camino dos veces y concluirías que no hay divergencia.

> [!warning]+ Confirmar que la divergencia es de filtrado, no de enrutamiento
> Un `200` por h3 y un `403` por h2 tiene **dos** explicaciones posibles, y solo una es un bypass de WAF: (a) la regla no se aplica en la pila h3, o (b) h3 va a **otro back-end** que no tiene ni el recurso ni la regla. Se distinguen comparando una petición **benigna** por ambos caminos: si el `ETag`, el `Server`, el tamaño y las cabeceras de la respuesta legítima coinciden, es el mismo back-end y la divergencia es de **filtrado**. Si difieren, has encontrado otra cosa (que también es un hallazgo, pero es enrutamiento por protocolo).

# Vectores concretos a probar

## 1 · El dispositivo que no habla UDP

El caso más burdo y, en entornos corporativos y on-premise, el más frecuente. Un IPS, un WAF en modo *bridge* o un decryptor TLS inline que solo procesa TCP deja pasar HTTP/3 **sin inspeccionar**. Síntoma: el objetivo anuncia `Alt-Svc: h3` y responde por UDP 443, pero las reglas que se disparan por h2 no se disparan por h3 **para ningún payload**.

Señal inversa que también es información: si UDP 443 está **filtrado** en el perímetro pero el `Alt-Svc` anuncia h3, el anuncio viene de una capa más interna → hay más de un escalón en la cadena.

## 2 · Normalización de nombres de campo

HTTP/3, igual que HTTP/2, <mark style="background: #ADCCFFA6;">exige que los nombres de campo vayan **en minúscula**</mark> (RFC 9114 §4.2). Una regla de WAF escrita contra `X-Forwarded-For` tal cual, sin normalizar mayúsculas, no casa con el `x-forwarded-for` que llega por h3. Es un fallo de regla trivial y sorprendentemente persistente — el mismo que lleva años funcionando en HTTP/2.

Qué probar: cabeceras de bypass conocidas ([[07 - Bypass de autenticación por Host Header|`X-Forwarded-For`, `X-Original-URL`, `X-Rewrite-URL`]]) enviadas por h3, contra endpoints que las rechazan por h1.

## 3 · El par `:authority` / `Host`

En h3 no hay cabecera `Host`: hay pseudo-header `:authority`. Cuando el borde degrada a HTTP/1.1, tiene que **sintetizar** un `Host`. Las preguntas interesantes:

- ¿Qué pasa si mandas **ambos**, un `:authority` y una cabecera `host` explícita, con valores distintos? ¿Cuál usa el WAF y cuál el origen?
- ¿Se aplican a `:authority` las mismas validaciones de allowlist que a `Host`? <mark style="background: #FFB8EBA6;">Los pseudo-headers siguen rutas de validación distintas</mark> y es donde más faltan las comprobaciones.

Si el WAF lee `host` y el origen resuelve por `:authority`, tienes todos los [[06 - Introducción a los Host Header Attacks|host header attacks]] de vuelta, por una puerta que nadie cerró. Con Turbo Intruder se escribe directamente:

```http
GET / HTTP/1.1
:authority: intranet.target.htb
host: www.target.htb
```

## 4 · Campos duplicados y la coma del downgrade

En h3 puedes enviar **el mismo nombre de campo varias veces**. Al degradar a HTTP/1.1, lo habitual es unirlos con `, ` (coma y espacio). Eso es exactamente el motor de la [[01 - Parsing por stack, WAF bypass y defensa de HPP|evasión por parameter pollution]] que Ethiack midió en 17 WAFs con un **70,6 %** de éxito, pero aplicado a **cabeceras** en lugar de a parámetros de query:

```text
h3:  foo: 1'      ·  foo: alert(1)  ·  foo: '2
h1:  Foo: 1', alert(1), '2        ← el WAF vio tres valores inocuos
```

<mark style="background: #FF5582A6;">El WAF evalúa cada valor por separado y ninguno es malicioso; el origen reconstruye uno que sí lo es</mark>. Es la combinación más prometedora de esta nota precisamente porque el mecanismo subyacente **ya está demostrado** en su versión de query string.

## 5 · Fragmentación del cuerpo entre datagramas

El cuerpo de una petición h3 viaja en frames `DATA` que pueden repartirse entre muchos datagramas UDP, entregados **fuera de orden**. Un inspector que no reensamble el stream completo antes de aplicar reglas ve fragmentos, no el payload. Es el equivalente moderno de la vieja evasión por fragmentación IP, y la prueba es directa: partir un payload conocido entre varios `DATA` frames pequeños.

## 6 · Ausencia de `Transfer-Encoding`

Al revés de lo que parece, esto también es evasión. Muchas reglas de WAF y mucha lógica de reensamblado están escritas **alrededor** de `chunked`. En h3 no existe: el cuerpo se delimita por framing. Un filtro cuyo camino de inspección de cuerpo dependa de detectar `Content-Length` o `Transfer-Encoding` puede, simplemente, no activarse.

## 7 · Early data sin inspeccionar

Si el objetivo acepta 0-RTT ([[04 - 0-RTT, replay y migración de conexión|ver early data]]), merece preguntarse si el WAF inspecciona **esas** peticiones. Un dispositivo que necesita completar el handshake para obtener las claves puede estar procesando el early data por un camino distinto, o dejándolo pasar.

## 8 · Migración para evadir bloqueo por IP

Cuando el control que te frena no es una regla de contenido sino un **rate limit o un bloqueo por IP**, la [[04 - 0-RTT, replay y migración de conexión|migración de conexión]] lo evade sin perder la sesión: cambias de dirección de origen y la conexión QUIC sigue viva. Es la evasión más limpia de todo el bloque porque <mark style="background: #8000E1A6;">no explota ningún bug: explota una propiedad documentada del protocolo contra un control que asume TCP</mark>.

## 9 · El bypass definitivo sigue siendo el desync

Si consigues un [[02 - Downgrade de HTTP-3 y smuggling en la conversión|desync en la conversión h3 → h1]], ya no estás evadiendo una regla: estás escondiendo una petición entera donde el WAF ve un cuerpo inocuo. Es el techo del capítulo, igual que en HTTP/1.1.

# Protocolo de prueba reproducible

Para que esto sea un hallazgo y no una anécdota, el procedimiento:

1. **Línea base benigna** por h1, h2 y h3 → confirmar que es el mismo back-end (`Server`, `ETag`, tamaño, cabeceras).
2. **Payload de control** que el WAF bloquea con certeza por h1 → anotar el código y el cuerpo del bloqueo.
3. **El mismo payload por h3**, con `--http3-only` o el HTTP/3 Adapter de Burp.
4. **Repetir 3 veces** con cache busters distintos. Una respuesta puede ser un `HIT` de caché, no un bypass.
5. **Variar una sola cosa cada vez** (protocolo, mayúsculas del nombre, duplicado, fragmentación). Si cambias dos, no sabes cuál funcionó.
6. **Documentar** la petición exacta y el comando que la reproduce. Un bypass de WAF que el triador no puede reproducir se cierra como informativo.

> [!danger]+ No conviertas un bypass en un incidente
> Demostrar un bypass de WAF significa probar que **un payload de control** pasa, no explotar lo que haya detrás. Usa un payload inofensivo y verificable (un `alert(1)` reflejado, un `X-Probe` que se refleje) y <mark style="background: #FF5582A6;">para en cuanto esté demostrado</mark>. El valor del hallazgo está en el bypass, no en lo que podrías haber hecho con él.

# Defensa

- <mark style="background: #FF5582A6;">**Un solo punto de normalización** para las tres pilas</mark>: las reglas se aplican **después** de normalizar a una representación canónica, nunca sobre los bytes de cada protocolo.
- **Paridad explícita de reglas**: auditar que cada regla se dispara por h1, h2 **y** h3. Es una prueba de regresión, no una revisión de código.
- **Inspección real de UDP 443** o, si el dispositivo no puede, **desactivar HTTP/3** en el borde. Lo que no se puede inspeccionar y no se puede apagar es un agujero conocido.
- Normalizar **mayúsculas, duplicados y pseudo-headers** antes de evaluar, y **rechazar** lo ambiguo en vez de unirlo con comas.
- Y la medida de fondo que atraviesa todo este bloque: <mark style="background: #8000E1A6;">**que el control de seguridad viva en la aplicación, no solo en el borde**</mark>. Un WAF es una capa de mitigación, nunca la autorización.

## Fuentes

- [RFC 9114 §4.2 — HTTP/3 field formatting and compression](https://www.rfc-editor.org/rfc/rfc9114#section-4.2) — nombres en minúscula, campos duplicados, ausencia de `Transfer-Encoding`
- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (2026) — sobrescritura de pseudo-headers y superficie h3 oculta
- [curl — manpage 8.24.1](https://curl.se/docs/manpage.html) y [HTTP/3](https://curl.se/docs/http3.html) — `--http3-only` frente a `--http3` y el *HTTPS eyeballing*
- [Ethiack — Bypassing WAFs with Parameter Pollution](https://blog.ethiack.com/blog/bypassing-wafs-for-fun-and-js-injection-with-parameter-pollution) (2025) — el 70,6 % de éxito que fundamenta el vector 4
