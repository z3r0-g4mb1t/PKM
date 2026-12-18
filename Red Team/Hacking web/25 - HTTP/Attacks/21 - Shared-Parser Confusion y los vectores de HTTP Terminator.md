---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
Descripción: "La clase de desync que nace de reutilizar un parser entre peticiones y respuestas, más los vectores nuevos que descubrió el sistema autónomo de Kettle en 2026"
Fecha de actualización: 2026-12-18
Nota previa: "[[20 - CRLF-Powered Desync - de header injection a desync]]"
Nota siguiente: "[[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

En agosto de 2026, James Kettle publicó el resultado de un experimento distinto a todo lo anterior: en vez de buscar desyncs a mano, construyó un sistema que **genera hipótesis a partir de los RFC** y las prueba sola contra Internet. El **HTTP Terminator** produjo una clase de ataque nueva —la **Shared-Parser Confusion**— y varios vectores concretos que esta nota documenta. <mark style="background: #FFB86CA6;">Lo relevante no es que lo encontrara una IA: es que los vectores funcionan y que ninguno estaba publicado</mark>.

> [!info]+ Procedencia
> *Can AI do novel security research? Meet the HTTP Terminator* — **James Kettle**, Director of Research de PortSwigger, publicado el **5-ago-2026** (act. 6-oct-2026). Presentado en Black Hat USA 2026 y DEF CON 34. Código completo en [github.com/portswigger/http-terminator](https://github.com/portswigger/http-terminator).

# Cómo se construyó (y por qué el método importa)

El sistema no es un escáner rápido; Kettle lo llama una *"research factory"* y advierte que **no sirve** para escanear un objetivo concreto. Funciona en cuatro fases encadenadas:

| Fase | Qué hace |
| - | - |
| **Ideation** | Generar hipótesis de vectores de desync |
| **Evaluation** | Probarlas contra sitios donde el testeo está autorizado |
| **Weaponization** | Convertir un trigger probado en impacto, sobre todo [[19 - Response queue poisoning y pause-based desync\|RQP]] |
| **Cascade** | Reinyectar cada hallazgo como inspiración para la siguiente ronda |

La fuente de inspiración es lo interesante: <mark style="background: #ADCCFFA6;">**138 RFC de HTTP y SMTP**, troceados en ~15.000 micro-fragmentos de una a tres frases</mark>. Por cada fragmento, el modelo proponía entre 1 y 5 vectores; tras normalizar duplicados quedaron ~**30.000 vectores únicos**. La evaluación corrió contra **30.000 sitios** 24/7 con 2.000 hilos, limitada a menos de una petición por segundo y dominio. En la fase de weaponization había ~**700 objetivos vulnerables**.

La lección metodológica para un pentester humano, que es gratis: <mark style="background: #8000E1A6;">el espacio de vectores de desync **está escrito en los RFC** y nadie lo había recorrido entero</mark>. Cada frase de un RFC que describe un comportamiento condicional del parser es un candidato. Eso se puede hacer a mano, en pequeño, sobre el RFC 9112.

## La primitiva de evaluación

Simple y reutilizable. Dos conexiones:

1. En una, una petición **baseline** limpia: `GET / HTTP/1.1` → `HTTP/1.1 200 OK`.
2. En otra, el **trigger** candidato contra el front-end.
3. Si la respuesta del baseline **cambia**, hay contaminación.

El ejemplo del artículo: un `POST / HTTP/1.1 X` seguido del baseline devuelve `405 Method Not Allowed`. El baseline era un `GET`; que devuelva 405 significa que algo de la otra conexión alteró su petición.

# Shared-Parser Confusion: la clase nueva

Es el hallazgo que Kettle califica de más significativo. El mecanismo:

<mark style="background: #ADCCFFA6;">Algunos servidores usan **el mismo código** para parsear peticiones y respuestas</mark>. Una regla que solo tiene sentido al procesar una **respuesta** acaba aplicándose a una **petición**. El atacante activa entonces, desde una petición, una ruta de código que nadie diseñó para entrada hostil.

El ejemplo canónico es la regla de `multipart/byteranges`. Ese `Content-Type` aparece en **respuestas** `206 Partial Content` con varios rangos: el cuerpo se parte en secciones con límites propios y su longitud no la determina el `Content-Length` del modo habitual. Un parser compartido aplica esa lógica a una petición entrante:

```http
POST / HTTP/1.1
Host: target.htb
Content-Type: multipart/byteranges; boundary=BOUND
Content-Length: 123

<payload del desync>
```

El resultado es un **CL.0**: el servidor, siguiendo la regla de respuesta, decide que el cuerpo se delimita por los *boundaries* y no por el `Content-Length`, así que <mark style="background: #FFB86CA6;">ignora los 123 bytes y deja el payload huérfano en el stream</mark>. El resumen de Kettle: *"any response-processing feature could be exploited by a request"*.

Este trigger concreto expuso **más de 200 sitios**, incluido un banco estadounidense. Un detalle operativo que vale la pena retener: colocar el payload **después** de un terminador de boundary **no** funcionó; tratarlo como un CL.0 plano, sí.

> [!important]+ Dónde buscar más Shared-Parser Confusion
> La generalización: <mark style="background: #FF5582A6;">cualquier cabecera o construcción que solo tenga semántica en una **respuesta**</mark> es candidata a probarse en una petición. La lista corta para empezar: `Content-Range`, `Content-Location`, `Age`, `Retry-After`, `Trailer`, `Content-Encoding` con valores raros, y todo lo relacionado con `206`/`416`. El trabajo publicado más cercano es la investigación de Orange Tsai sobre Location-SSRF en Apache, con solapamiento solo parcial.

# Dual-matching Content-Length

El patrón de desync nuevo más limpio del trabajo, y el más fácil de probar. La petición lleva **dos cabeceras `Content-Length` idénticas y válidas**:

```http
GET / HTTP/1.1
Host: sso.redacted.com
Content-Length: 28
Content-Length: 28

GET /x HTTP/5.1
X: X
```

<mark style="background: #FFB86CA6;">El servidor trata el cuerpo como de longitud **cero**</mark> y lo que sigue se convierte en el principio de la siguiente petición. Es contraintuitivo: los dos valores **coinciden**, así que la petición no es "ambigua" en el sentido que el RFC define, y por eso ni los WAF ni los normalizadores la marcan. El [RFC 9112 §6.3](https://www.rfc-editor.org/rfc/rfc9112#section-6.3) obliga a rechazar `Content-Length` duplicados con valores **distintos**; con valores iguales el terreno es más gris, y las implementaciones divergen.

> [!warning]+ Una lección de metodología dentro del hallazgo
> Kettle cuenta que un **bug de su propio harness** estaba rompiendo en silencio todas las peticiones con `Content-Length` duplicados, así que durante meses **esos vectores nunca llegaron a evaluarse**. Es el recordatorio más útil de todo el artículo: <mark style="background: #FF5582A6;">cuando una familia entera de pruebas da negativo, sospecha de tu herramienta antes que del objetivo</mark>. Un falso negativo sistemático es invisible por definición.
>
> El artículo tampoco deriva la aritmética del `28` ni especifica qué capa parsea el duplicado de forma distinta en cada caso. Si lo reproduces, cuenta los bytes tú.

# Dangling byte: el RQP que no depende de una carrera

La aportación que arregla el **stacked-response problem**. El problema, primero: cuando el back-end genera dos respuestas para lo que el front-end contó como una petición, el front-end **sobre-lee** la segunda y **resetea la conexión**. El único remedio conocido era volumen altísimo de peticiones — que dispara las defensas anti-DoS.

La solución es quirúrgica: <mark style="background: #ADCCFFA6;">dejar la petición smuggled **incompleta por un solo byte**</mark>.

```http
POST / HTTP/1.1
Content-Type: multipart/byteranges;
Content-Length: 123

POST /smuggled HTTP/1.1
Host: example.com
Content-Length: 1
```

El `Content-Length: 1` de la petición smuggled declara un byte de cuerpo que **no se envía**. Consecuencia: <mark style="background: #8000E1A6;">el back-end **no genera** la segunda respuesta hasta que la petición de la víctima aporte ese byte que falta</mark> y complete la petición smuggled. No hay dos respuestas simultáneas, luego no hay sobre-lectura, luego no hay reset — y no hay carrera que ganar.

La secuencia observada:

```text
1) HTTP/1.1 403 Forbidden     ← respuesta a tu petición smuggled
2) GET /victim  → 404 Not Found
3) GET /stealer → 200 OK  con los datos de la víctima
```

Kettle la describe como *"extremely effective on every target with a method-agnostic back-end"*. De 16 hipótesis probadas para mejorar el RQP, **solo esta sobrevivió**.

> [!info]+ Lo que no está especificado
> El artículo **no** detalla la aritmética exacta del byte omitido ni qué implementaciones de front-end y back-end se probaron. Y "method-agnostic back-end" es la condición operativa: el back-end tiene que aceptar que la petición smuggled use un método distinto al que la víctima envió.

# Otros vectores publicados

Triggers concretos que merece la pena tener en la libreta:

| Trigger | Resultado reportado |
| - | - |
| `Transfer-Encoding: gzip` + `HTTP/1.0` | **CL.0** en un sitio del gobierno de EE. UU. Sale del [RFC 9112 §6.1](https://www.rfc-editor.org/rfc/rfc9112#section-6.1): el camino era `gzip`, no el obvio `chunked` |
| `Early-Data: experimental` | Desync en un objetivo real (aparentemente Azure Application Gateway tras Akamai). El valor no es el `1` que exige [[04 - 0-RTT, replay y migración de conexión\|RFC 8470]] |
| `Expect :\t100-continue` con `OPTIONS / HTTP/1.0` | Variante ofuscada del `Expect` de [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync\|*HTTP/1.1 Must Die*]], con tab tras los dos puntos |
| `Transfer-Encoding: gzip` + `Upgrade: websocket` sobre `HTTP/1.0` | Vector de la lista publicada |
| `DELETE / HTTP/1.1` + `Max-Forwards: 0` | Vector de la lista publicada |
| `OPTIONS *?xyz` | **Early-response gadget** en Apache — <mark style="background: #FFB8EBA6;">pero **no** en su configuración por defecto</mark>. Alternativa al `/con` de IIS para escapar del deadlock del 0.CL |
| `CONNECT` ignorando CL/TE | Un servidor que, contra el RFC, ignora `Content-Length` y `Transfer-Encoding` en un `CONNECT` con respuesta 2xx. Solo explotable si hay un front-end que reenvíe `CONNECT`. Afectó a productos de **BeyondTrust** |

## CVE-2026-63078 — Apache **Traffic Server**

<mark style="background: #FF5582A6;">Ojo con el nombre: es **Apache Traffic Server** (el proxy caché), no Apache HTTP Server</mark>. Parte de la cobertura secundaria lo confundió. El trigger publicado:

```http
DELETE /foo HTTP/1.1
Host: redacted
Content-Location: http://attacker.com/
Max-Forwards: 0
Content-Length: 12

TRACE /?x=yz HTTP/1.1
X: Y
```

El comportamiento observado fue que **cabeceras inline aparecían en una respuesta**, con `Server: ATS`. Kettle lo describe como un 0-day *"now patched"*. El artículo **no** indica versiones afectadas, versión corregida ni causa raíz más allá del comportamiento observado — <mark style="background: #FFB8EBA6;">consulta el advisory de ASF antes de reportar un objetivo concreto</mark>.

Fíjate en que el trigger combina `Content-Location` (¡cabecera de **respuesta**!) con `Max-Forwards: 0`: es Shared-Parser Confusion en estado puro.

# Hipótesis publicadas sin explotación confirmada

Kettle las publica como pistas abiertas. Son, probablemente, la parte más útil para quien busque algo propio:

- **Response forking** — una petición produce **dos** respuestas sin desacuerdo de longitud y sin cuerpo. Ejemplo: `Content-Type: multipart/byteranges` + `Accept-Encoding: gzip, deflate, br` devolvía un `400` y una segunda respuesta estilo HTTP/0.9. **No** se demostró que habilite RQP.
- **Status-line injection** — una petición como `GET / COW<` devuelve una línea de estado que **refleja** el `COW<`. No directamente explotable, pero en un servidor una variante `COW<S>` provocó *"a complete buffering breakdown"*.
- **Range cache poisoning** — `Range: bytes=5-10, 1-2` devolvió un `200 OK` (no un `206`) con `multipart/mixed`. Abre la puerta a reensamblado en el front-end y a escapes sensibles al contexto.

# Defensa

Las recomendaciones de Kettle, en orden de eficacia:

1. <mark style="background: #FF5582A6;">**Nunca usar HTTP/1.1 upstream.** HTTP/2 o superior</mark>. Es la misma conclusión de *HTTP/1.1 Must Die*, reforzada: si el espacio de vectores es el conjunto de los RFC, parchear trigger a trigger es inviable.
2. Si HTTP/1.1 upstream es inevitable, aplicar una **allow-list de métodos en el front-end **y** en el back-end**. Las dos, no una.
3. Una **allow-list separada de métodos que pueden llevar cuerpo**, limitada a `POST` y quizá `PUT`/`PATCH`. <mark style="background: #8000E1A6;">`GET`, `HEAD` y `OPTIONS` **nunca** deben llevar cuerpo</mark> — es lo que desactiva de golpe la mayoría de los triggers de esta nota.

# Actualizaciones del arsenal

| Herramienta | Qué ganó |
| - | - |
| **HTTP Request Smuggler** | Los vectores nuevos más efectivos **y** un mecanismo nuevo de detección de **contaminación de peticiones** |
| **Turbo Intruder** | Interfaz **MCP**, activable en ajustes |
| **Param Miner** | Técnica del *protocol ruler* para analizar las cabeceras descubiertas |

Las tres se instalan desde el BApp Store. El propio HTTP Terminator es open source, pero Kettle avisa de que **no es apto para uso comercial** ni para escanear un objetivo: sus lecciones se trasladaron al diseño de Burp AT, no el sistema.

## Fuentes

- [Can AI do novel security research? Meet the HTTP Terminator](https://portswigger.net/research/can-ai-do-novel-security-research) — James Kettle, PortSwigger, 5-ago-2026 (URL alternativa: `/research/http-terminator`) · código en [portswigger/http-terminator](https://github.com/portswigger/http-terminator)
- [RFC 9112 §6.1 y §6.3 — HTTP/1.1 Message Body Length](https://www.rfc-editor.org/rfc/rfc9112#section-6.3) — base de los vectores de `Transfer-Encoding: gzip` y del `Content-Length` duplicado
- [HTTP Request Smuggler](https://github.com/portswigger/http-request-smuggler) · [Turbo Intruder](https://github.com/portswigger/turbo-intruder) · [Param Miner](https://github.com/portswigger/param-miner)
- [James Kettle — HTTP/1.1 Must Die](https://portswigger.net/research/http1-must-die) (2025) — contexto del `Expect` y de los early-response gadgets
