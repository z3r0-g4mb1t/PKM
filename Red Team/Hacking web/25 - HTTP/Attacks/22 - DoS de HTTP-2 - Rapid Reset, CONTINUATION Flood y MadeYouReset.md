---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H2
Descripción: "Tres familias de denegación de servicio propias de HTTP/2 que explotan la asimetría de coste entre abrir un stream y procesarlo, con el récord de 398 millones de rps"
Fecha de actualización: 2026-12-18
Nota previa: "[[21 - Shared-Parser Confusion y los vectores de HTTP Terminator]]"
Nota siguiente: "[[23 - Evasión de WAF y filtros en ataques HTTP]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

El bloque de [[13 - Introducción a HTTP2|HTTP/2]] cubre lo que el protocolo arregla y lo que rompe **en integridad** (smuggling por downgrade). Falta la otra mitad: HTTP/2 introdujo tres familias de ataque a la **disponibilidad** que no tienen análogo en HTTP/1.1, y que han producido los DDoS más grandes de la historia de Internet.

La causa raíz es común a las tres y conviene fijarla antes de los detalles: <mark style="background: #ADCCFFA6;">la multiplexación hace **baratísimo** para el cliente crear trabajo que al servidor le sale **caro**</mark>. En HTTP/1.1, una petición costaba una conexión TCP o un turno en la cola. En HTTP/2, un cliente abre cientos de streams sobre un solo socket. Toda la defensa de HTTP/2 descansa en un único límite —`SETTINGS_MAX_CONCURRENT_STREAMS`— y las tres familias consisten, literalmente, en burlarlo de tres maneras distintas.

> [!danger]+ Esto es DoS y no se prueba contra terceros
> Las tres técnicas **tumban el servicio**. Fuera de infraestructura propia, lanzarlas exige autorización escrita de prueba de carga, que prácticamente ningún programa de bug bounty concede. <mark style="background: #FF5582A6;">El entregable profesional es identificar la versión vulnerable y la ausencia de los límites defensivos</mark>, no demostrar la caída. Esta nota está escrita con ese criterio: entender el mecanismo para poder auditarlo.

# 1 · Rapid Reset (`CVE-2023-44487`)

## El mecanismo

El más elegante de los tres, y el más devastador. Un stream solo cuenta contra `SETTINGS_MAX_CONCURRENT_STREAMS` mientras está en estado **open** o **half-closed**. El cliente:

1. Envía un `HEADERS` con el flag `END_STREAM` (el stream pasa de *idle* → *open* → *half-closed*).
2. Envía **inmediatamente** un `RST_STREAM` (*half-closed* → *closed*).

<mark style="background: #FFB86CA6;">Al cancelarlo, el slot de concurrencia se libera **al instante**, así que el cliente puede abrir otro enseguida</mark> — pero el servidor **ya ha despachado** la petición al back-end y está haciendo el trabajo. El contador dice cero streams activos; la CPU dice lo contrario.

La frase de Cloudflare que resume el problema: *"stream concurrency on its own cannot mitigate rapid reset"*. El límite existe y se respeta; es el **modelo de contabilidad** el que está mal.

En su PoC, el servidor anunciaba 100 streams y <mark style="background: #FF5582A6;">un solo paquete (el nº 15) contenía **525 peticiones**</mark>, con stream IDs hasta 1051. Y ni un solo `RST_STREAM` del servidor en la traza.

## Las cifras

| Proveedor | Pico medido |
| - | - |
| **Google Cloud** | **398 millones de rps** (el récord; el anterior era de 46 M rps) |
| **Cloudflare** | **201 millones de rps**, casi 3× su récord previo |

El dato que mejor transmite la asimetría: Cloudflare atribuyó su ataque a una botnet de <mark style="background: #FFB86CA6;">**apenas 20.000 máquinas**</mark>. Google midió el suyo en un ataque de **dos minutos**. CVSS 7.5 (High).

## Mitigación

Contar lo que de verdad cuesta, no lo que está "abierto":

- **Contar los `RST_STREAM` enviados por el cliente** por conexión y cerrarla al superar un umbral.
- Enviar `GOAWAY` cuando los resets por conexión se disparan (mecanismo que Cloudflare ya tenía de sus mitigaciones de 2019).
- Limitar el trabajo **en vuelo** en el back-end, no los streams nominalmente abiertos.

> [!warning]+ Por qué bajar `MAX_CONCURRENT_STREAMS` no funciona
> Cloudflare lo intentó: bajó el límite a **64** y tuvo que **revertirlo a 100**. La razón es instructiva y poco conocida: <mark style="background: #FFB8EBA6;">muchos clientes **asumen** 100 streams antes de haber leído el `SETTINGS` del servidor</mark>, así que un valor menor provoca cierres de conexiones legítimas. El tuning agresivo de ese parámetro rompe tráfico real sin detener el ataque.

# 2 · CONTINUATION Flood (2024)

## El mecanismo

Descubierto por **Bartek Nowotarski** el 5-ene-2024, con aviso de CERT/CC el 3-abr-2024. Parte de una función normal del protocolo: cuando el bloque de cabeceras no cabe en un solo frame, se parte en un `HEADERS` (sin el flag `END_HEADERS`), cero o más frames `CONTINUATION`, y un frame final **con** `END_HEADERS`.

El ataque es de una simplicidad brutal: <mark style="background: #ADCCFFA6;">**nunca** poner el flag `END_HEADERS`</mark>. Un bloque de cabeceras infinito que el servidor sigue parseando y almacenando para siempre.

El caso de Go lo ilustra a nivel de código: en `h2_bundle.go` (Go 1.21.3), `readMetaFrame` sigue alimentando el decodificador HPACK hasta que `HeadersEnded()` devuelve verdadero. Pasado `maxHeaderListSize` **se desactiva la emisión** de cabeceras… pero <mark style="background: #FFB86CA6;">el **decodificado continúa**</mark>, así que el atacante controla cuánto dura el bucle.

El propio Nowotarski señala el hueco normativo: el [RFC 9113 §10.5.1](https://www.rfc-editor.org/rfc/rfc9113#section-10.5.1) trata el tamaño del bloque de campos y los problemas de `CONTINUATION`, pero **no** contempla el caso de enviar `CONTINUATION` sin un `END_HEADERS` final.

Cuatro clases de impacto, de menor a mayor gravedad:

1. **Agotamiento de CPU** (el caso de Go).
2. **OOM con varias conexiones** — al no haber *timeout* de cabeceras, cada conexión retiene cabeceras hasta el límite de tamaño, indefinidamente.
3. **OOM con una sola conexión**.
4. **Crash tras unos pocos frames**, si la conexión cae a mitad de la secuencia `CONTINUATION`. La más severa.

## La propiedad que lo hace especial: no deja rastro

Esto es lo que hay que recordar de esta nota. Una petición HTTP/2 solo se despacha —y se **registra**— cuando llega el `END_HEADERS`. Como el ataque nunca lo envía, en palabras del propio autor:

> *"During CONTINUATION Flood attack not a single request is made (no END_HEADERS flag)! Admins do not see any requests in the logs!"*

<mark style="background: #FF5582A6;">El servidor se cae y el log de acceso está vacío</mark>. No hay IP sospechosa, no hay ruta martilleada, no hay nada. Para el equipo defensivo, esto convierte un incidente de disponibilidad en un misterio: la detección exige análisis de **frames y conexiones en crudo**, no los logs de aplicación. Es, con diferencia, el detalle más valioso de esta familia tanto para red team como para blue team.

## Alcance

| Proyecto | CVE | Versiones afectadas |
| - | - | - |
| **Apache httpd** | `CVE-2024-27316` | 2.4.17 – 2.4.58 |
| Apache Tomcat | `CVE-2024-24549` | ≤11.0.0-M16, ≤10.1.18, ≤9.0.85, 8.5.0–8.5.98 |
| Apache Traffic Server | `CVE-2024-31309` | 8.0.0–8.1.9, 9.0.0–9.2.3 |
| nghttp2 | `CVE-2024-28182` | ≤1.60.0 |
| Node.js | `CVE-2024-27983` | ≤18.20.0, ≤20.12.0, ≤21.7.1 |
| Golang | `CVE-2023-45288` | ≤1.20, ≤1.21.8, ≤1.22.1 |
| Envoy (oghttp / nghttp2) | `CVE-2024-27919` / `CVE-2024-30255` | 1.29.0–1.29.1 / ≤1.29.2 |
| Mozilla Firefox | `CVE-2024-3302` | <125 (variante **cliente**) |
| amphp/http | `CVE-2024-2653` | ≤1.7.2, 2.0.0–2.1.0 |
| IBM WebSphere | `CVE-2024-27268` | 18.0.0.2 – 24.0.0.4 |
| Tempesta FW | `CVE-2024-2758` | 0.7.0 |

<mark style="background: #ADCCFFA6;">**No afectados**</mark>: Nginx, Jetty, HAProxy, NetScaler, Varnish y Cloudflare. Nota sobre el CVE de Go: el propio autor señala que `CVE-2023-45288` es *"an allocated-but-unused CVE ID left over from 2023"* — no es un error de fecha.

La mitigación es actualizar; si no hay parche, **desactivar HTTP/2** temporalmente.

# 3 · MadeYouReset (`CVE-2025-8671`)

## El mecanismo

Publicado el **13-ago-2025** por investigadores de la Universidad de Tel Aviv e Imperva, con revisión del aviso en marzo de 2026. Es la respuesta directa a las mitigaciones de Rapid Reset.

Si la defensa consiste en contar los `RST_STREAM` que envía **el cliente**, la evasión es obvia en retrospectiva: <mark style="background: #FFB86CA6;">hacer que el **servidor** emita el reset</mark>. El atacante provoca que el propio servidor cancele el stream —según CERT/CC, *"using malformed frames or flow control errors"*— después de que la petición ya se haya despachado al back-end.

```text
Rapid Reset:    cliente → RST_STREAM     → el contador del cliente se dispara → mitigado
MadeYouReset:   cliente → frame inválido
                servidor → RST_STREAM    → el contador del cliente NO se mueve → evade
```

El efecto es idéntico: el stream cuenta como cerrado y deja de ocupar slot, pero <mark style="background: #FFB86CA6;">el back-end sigue procesando la petición</mark>. Impacto, en palabras de CERT/CC: *"Victims will have to address either high CPU overload or memory exhaustion depending on their implementation of HTTP/2."*

> [!info]+ Lo que CERT/CC no especifica
> El aviso [VU#767506](https://kb.cert.org/vuls/id/767506) describe el ataque a alto nivel y **no nombra qué frames concretos** provocan el reset del servidor; solo menciona `RST_STREAM` y `SETTINGS_MAX_CONCURRENT_STREAMS`. El detalle a nivel de frame vive en el sitio de los investigadores (`galbarnahum.com/made-you-reset`), que <mark style="background: #FFB8EBA6;">no he consultado</mark>. Si necesitas reproducirlo, ve ahí y no a una fuente secundaria.
>
> Postura del IETF HTTP Working Group, que conviene citar en un informe: *"This is not a vulnerability in the HTTP protocol, but instead an implementation issue."*

## Alcance

| Estado | Productos |
| - | - |
| **Afectados** | AMPHP · **Apache Tomcat** (también `CVE-2025-48989`) · Eclipse Foundation · **Fastly** · gRPC · **Mozilla** (sus webs y servicios, **no** Firefox) · **Netty** (`CVE-2025-55163`) · SUSE Linux · Varnish Software · Wind River · Zephyr Project |
| **No afectados** | Akamai · Apache HTTP Server · Apache Traffic Server · **Envoy** · GitHub · **Go** · **HAProxy** · hyperium · lighttpd · LiteSpeed · Meta · Microsoft · Netflix · **Node.js** · Traefik |

Versiones corregidas conocidas: **Tomcat** 11.0.10 / 10.1.44 / 9.0.108 (afectadas 11.0.0-M1–11.0.9, 10.1.0-M1–10.1.43, 9.0.0.M1–9.0.107) · **Varnish Cache** 7.6.4, 7.7.2 y 6.0.15 (13-ago-2025), Enterprise 6.0.14r5 · **Fastly** en la release 25.17 de su fork interno de H2O, desplegada el 2-jun-2025.

## Por qué unos se salvaron: la lección defensiva

Los "no afectados" lo son porque su mitigación **no dependía del origen del reset**. Las tres explicaciones publicadas son la mejor guía de diseño que hay sobre esto:

- **HAProxy**: cuenta y cierra los streams en cuanto ve un `RST` <mark style="background: #FF5582A6;">**en cualquiera de las dos direcciones**</mark>.
- **Go** (`net/http`): limita los *handlers* concurrentes y las peticiones encoladas, así que su mitigación *"does not depend on the mechanism used to reset streams"*.
- **Envoy**: sus mitigaciones de Rapid Reset en el `HTTPConnectionManager` cubrían ya este caso.

<mark style="background: #8000E1A6;">El patrón: limitar **el trabajo en vuelo** es robusto; contar **un tipo concreto de frame del cliente** es frágil</mark>. Es la misma distinción entre defender la causa y defender el síntoma que aparece una y otra vez en este módulo.

La recomendación formal de CERT/CC es *"limit the number/rate of RST_STREAMs sent from the server"*.

# Auditoría: qué se comprueba sin disparar nada

1. **Fingerprintear la versión** del servidor HTTP/2 y contrastarla con las tablas de arriba. Es el 80 % del hallazgo.
2. **Leer el `SETTINGS`** del servidor: `SETTINGS_MAX_CONCURRENT_STREAMS` y `SETTINGS_MAX_HEADER_LIST_SIZE`. Ausencia de límites, o límites muy altos, es señal.
3. **Comprobar si hay mitigación de resets**: abrir unos pocos streams y cancelarlos educadamente, observando si el servidor manda `GOAWAY` tras un número razonable. Decenas, no millones.
4. **Preguntar por el *timeout* de cabeceras** — su ausencia es la precondición de la clase 2 del CONTINUATION Flood.
5. **Revisar la cadena entera**: CDN, WAF, balanceador y origen. Que el CDN esté parcheado no protege al origen si alguien alcanza la IP directa.

> [!success]+ Resumen comparativo
> | | Rapid Reset | CONTINUATION Flood | MadeYouReset |
> | - | - | - | - |
> | Año | 2023 | 2024 | 2025 |
> | CVE | `CVE-2023-44487` | `CVE-2024-27316` *(httpd)* | `CVE-2025-8671` |
> | Quién resetea | **Cliente** | — (no hay reset) | **Servidor** |
> | Burla el límite | Liberando el slot al cancelar | No completando nunca el bloque | Haciendo que el reset lo mande el servidor |
> | Visible en logs | Sí | <mark style="background: #FF5582A6;">**No**</mark> | Sí |
> | Defensa robusta | Contar trabajo en vuelo | Límite y *timeout* de cabeceras **durante** el parseo | Contar `RST` en **ambas** direcciones |

La defensa correcta en los tres casos es la misma idea: <mark style="background: #FF5582A6;">medir y limitar **recursos consumidos**, no artefactos del protocolo</mark>.

## Fuentes

- **Rapid Reset**: [Cloudflare — HTTP/2 Rapid Reset: deconstructing the record-breaking attack](https://blog.cloudflare.com/technical-breakdown-http2-rapid-reset-ddos-attack/) (10-oct-2023) · [Google Cloud — 398 million rps](https://cloud.google.com/blog/products/identity-security/google-cloud-mitigated-largest-ddos-attack-peaking-above-398-million-rps) (10-oct-2023)
- **CONTINUATION Flood**: [Bartek Nowotarski — technical details](https://nowotarski.info/http2-continuation-flood-technical-details/) y [advisory](https://nowotarski.info/http2-continuation-flood/) (3-abr-2024)
- **MadeYouReset**: [CERT/CC VU#767506](https://kb.cert.org/vuls/id/767506) (13-ago-2025, rev. 17-mar-2026) · [CVE-2025-8671](https://nvd.nist.gov/vuln/detail/CVE-2025-8671)
- [RFC 9113 §10.5.1 — DoS considerations de HTTP/2](https://www.rfc-editor.org/rfc/rfc9113#section-10.5.1)
