---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Request-Smuggling
Descripción: "Cualquier bug de parseo que haga discrepar a dos sistemas en la longitud de una petición produce smuggling, y cómo fingerprintear la cadena para encontrarlo"
Fecha de actualización: 2026-12-18
Nota previa: "[[09 - TE.CL]]"
Nota siguiente: "[[11 - Explotación de Request Smuggling]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

Las variantes [[07 - CL.TE|CL.TE]]/[[09 - TE.CL|TE.CL]]/[[08 - TE.TE|TE.TE]] nacen del conflicto `CL`/`TE`. Pero <mark style="background: #8000E1A6;">cualquier **bug de parseo** que haga a dos sistemas discrepar en la longitud de una petición produce smuggling</mark>, aunque no toque `CL` ni `TE`. Esta nota muestra bugs de implementación concretos y, sobre todo, **cómo se busca** uno.

# Caso: bug de Gunicorn con `Sec-Websocket-Key1`

**Gunicorn 20.0.4** (servidor Python) tenía un bug: al encontrar la cabecera `Sec-Websocket-Key1` (de la especificación vieja de WebSockets, *Hybi-00*), <mark style="background: #FFB8EBA6;">**truncaba el cuerpo a 8 bytes**</mark> ignorando por completo `CL` y `TE`. Como el proxy inverso **no** sufre el bug, se crea la desync.

```http
GET / HTTP/1.1
Host: gunicorn.htb
Content-Length: 49
Sec-Websocket-Key1: x

xxxxxxxxGET /404 HTTP/1.1
Host: gunicorn.htb
```

- **Proxy (CL:49)**: el cuerpo son 49 bytes; ve un `GET /` y luego el `GET /` normal siguiente.
- **Gunicorn (bug)**: en cuanto ve `Sec-Websocket-Key1`, el cuerpo son **8 bytes** = `xxxxxxxx`. Lo que sigue lo parsea como peticiones nuevas: `GET /404` (→ 404) y el `GET /` siguiente como tercera.

Enviadas por una sola conexión, la **segunda** respuesta llega con `404` en vez del index → desync confirmada.

Lo instructivo del caso no es Gunicorn: es que <mark style="background: #FFB86CA6;">el disparador fue una cabecera **de un protocolo distinto** que el parser trataba de forma especial</mark>. Ese patrón —una cabecera con tratamiento especial que altera la longitud del cuerpo— es exactamente lo que el [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]] industrializó en 2026 buscándolo sistemáticamente en los RFC.

# El principio general

<mark style="background: #ADCCFFA6;">El smuggling es, en el fondo, **cualquier discrepancia de parseo** entre front-end y back-end sobre dónde acaba una petición</mark>. El conflicto CL/TE es el caso más común, pero un bug específico de un servidor (una cabecera que malinterpreta, un límite de tamaño distinto, un carácter que uno acepta y el otro no) sirve igual.

# Fingerprintear la cadena

Antes de lanzar sondas conviene saber **qué hay delante y qué hay detrás**, porque eso decide qué vectores tienen sentido. El método, de menos a más intrusivo:

## 1 · Cabeceras de respuesta

```shell-session
$ curl -sS -o /dev/null -D- https://target.htb/ | grep -iE 'server|via|x-cache|cf-ray|x-amz|x-served-by|x-varnish|akamai'
```

| Pista | Qué delata |
| - | - |
| `Server:` | El **último** que escribió la respuesta. Suele ser el front-end, no el origen |
| `Via:` | Intermediarios explícitos y su versión de HTTP (`Via: 1.1 varnish`) |
| `X-Cache`, `Age`, `X-Varnish` | Hay una capa de caché → más de un escalón, y un vector de [[01 - Introducción a Web Cache Poisoning\|poisoning]] |
| `CF-Ray`, `X-Amz-Cf-Id`, `X-Served-By` | Cloudflare, CloudFront, Fastly |
| `X-Powered-By` | A veces el **back-end** real asoma por aquí |

## 2 · Divergencias entre rutas

La señal más útil y la que casi nadie busca: <mark style="background: #FF5582A6;">pedir dos rutas distintas y comparar **el estilo de las respuestas de error**</mark>. Si `/noexiste` devuelve un 404 con el HTML de Nginx y `/api/noexiste` devuelve un 404 en JSON con otra cabecera `Server`, hay **dos back-end** detrás del mismo borde — y cada uno puede parsear distinto.

## 3 · Respuestas a lo malformado

Cómo reacciona la cadena a entradas inválidas es un *fingerprint* en sí mismo, y se obtiene sin dañar nada:

```shell-session
# ¿Quién responde al método desconocido, y cómo?
$ curl -sS -o /dev/null -w '%{http_code}\n' -X FOOBAR https://target.htb/
# ¿Se acepta un GET con cuerpo? (precondición de muchos vectores)
$ curl -sS -o /dev/null -w '%{http_code}\n' -X GET -d 'x=1' https://target.htb/
# ¿Qué pasa con una versión imposible? (501/505 = llegó al parser)
$ printf 'GET / HTTP/13.37\r\nHost: target.htb\r\n\r\n' | openssl s_client -quiet -connect target.htb:443 2>/dev/null | head -1
```

## 4 · Versión y CVEs

Con el producto identificado, el camino es buscar CVEs de smuggling **de esa versión concreta** en NVD y en el advisory del fabricante. Han caído, a lo largo de los años, `nginx`, `HAProxy`, `Apache Traffic Server`, `Squid`, `Varnish`, `AWS ALB`/`CloudFront`, `Akamai`, `Envoy`, `Gunicorn`, `Node.js` y muchos más.

> [!warning]+ No te fíes de la cabecera `Server`
> Muchos despliegues la reescriben, la ocultan o mienten. <mark style="background: #FFB8EBA6;">La versión real se deduce mejor del **comportamiento** que de la cabecera</mark>: qué códigos devuelve ante entradas raras, qué cabeceras ordena cómo, qué tolera. Verificar la versión antes de reportar un CVE es obligatorio; reportar "usas Nginx 1.18, vulnerable a X" cuando la cabecera está falseada es la forma más rápida de que te cierren un informe.

# Vectores modernos que HTB no cubre

> [!info]+ La familia CL.0 (Kettle, 2022)
> Desde *Browser-Powered Desync Attacks* hay toda una familia más allá de CL/TE:
> - **CL.0**: el back-end **ignora** el `Content-Length` para ciertos endpoints (ficheros estáticos, redirects, endpoints que no esperan cuerpo) y lo trata como `0`. El front lo respeta → desync. No necesita `TE` en absoluto.
> - **0.CL**: la inversa (el front ignora el CL).
> - **Client-side desync**: el desync ocurre entre el **navegador de la víctima** y el servidor, explotable <mark style="background: #FFB8EBA6;">**sin** proxy intermedio</mark>, disparado con JavaScript desde una web del atacante ([[17 - Client-side desync y browser-powered desync]]).
> - **Connection-state attacks** (`first-request routing`, `first-request validation`): el front-end aplica reglas solo a la **primera** petición de una conexión.

> [!danger]+ 2025: "HTTP/1.1 Must Die" (Kettle, Black Hat USA / DEF CON)
> La familia basada en la cabecera **`Expect`** ([HTTP/1.1 Must Die](https://portswigger.net/research/http1-must-die), ago 2025):
> - Un simple `Expect: 100-continue` provoca **0.CL** en muchos servidores; ofuscándolo (`Expect: y 100-continue`, o con *obsolete line folding*) se logra **CL.0**, sin tocar `Transfer-Encoding`. Víctimas reales: T-Mobile, GitLab, Netlify, Akamai.
> - **Early-response gadgets**: para escapar del *deadlock* del 0.CL hace falta un endpoint que responda **antes** de leer el cuerpo; el nombre reservado de Windows `/con` en IIS es el gadget canónico.
> - **Double-desync chaining**: encadenar dos peticiones para convertir un 0.CL en un CL.0 weaponizado.
> - Caso estrella: un desync HTTP/1.1 interno de **Cloudflare** (Tier 1→Tier 2) expuso <mark style="background: #FFB86CA6;">**>24 millones de sitios**</mark> a takeover. `CVE-2025-32094` (Akamai — `Expect` + *obsolete line folding* → CL.0) es el ejemplo con CVE asignada.
>
> Desarrollado en [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync]].

> [!danger]+ 2026: los dos trabajos que cambian el mapa otra vez
> - **[[20 - CRLF-Powered Desync - de header injection a desync|CRLF-Powered Desync]]** (Stacey/Righi, ago 2026) — la causa raíz no es un producto, es una **línea de configuración**: `proxy_pass http://backend$uri;` en Nginx (y en OpenResty y Tengine). Nginx decodifica `$uri`, así que un `%0d%0a` de la URL se convierte en CRLF real upstream. <mark style="background: #FF5582A6;">Esto no se parchea actualizando: se parchea cambiando el `nginx.conf`</mark>, y por eso los autores dicen que estos desyncs *"aren't going anywhere, while Nginx exists"*.
> - **[[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]]** (Kettle, ago 2026) — ~30.000 vectores generados a partir de 138 RFC. Productos nombrados: **Apache Traffic Server** (`CVE-2026-63078`, ya parcheado — ojo, **no** es Apache HTTP Server), productos de **BeyondTrust** (un `CONNECT` que ignora CL/TE), y **F5 Big-IP** como causa raíz de un caso de RQP. El trigger `multipart/byteranges` expuso más de **200 sitios**, entre ellos un banco estadounidense.

# Qué hacer con todo esto en un engagement

1. **Fingerprintear** la cadena con los pasos de arriba.
2. **Comprobar si se habla HTTP/1.1 upstream** — es la precondición de casi todo.
3. **Buscar CVEs** de las versiones identificadas.
4. **Lanzar la matriz** automatizada (HTTP Request Smuggler, `smuggler.py`) — ver [[12 - Herramientas y prevención de Request Smuggling]].
5. **Probar los vectores de 2025-2026** que los escáneres aún cubren peor: `Expect`, `multipart/byteranges`, `Content-Length` duplicado, `%0d%0a` en la URL.
6. **Buscar el gadget** antes de declarar impacto. Un desync sin gadget demostrado se cierra como informativo.

La lección de fondo: <mark style="background: #8000E1A6;">mantener actualizado **todo** el camino de la petición</mark> (CDN, WAF, proxy, servidor) es necesario pero no suficiente, porque una parte creciente de estos bugs son de **configuración** y de **diseño del protocolo**, no de versión.

## Referencias

- [PortSwigger — Browser-Powered Desync Attacks (Kettle, 2022)](https://portswigger.net/research/browser-powered-desync-attacks)
- [PortSwigger — HTTP/1.1 Must Die (Kettle, 2025)](https://portswigger.net/research/http1-must-die) · [CVE-2025-32094 (Akamai)](https://nvd.nist.gov/vuln/detail/CVE-2025-32094)
- [Meet the HTTP Terminator (Kettle, 2026)](https://portswigger.net/research/can-ai-do-novel-security-research) · [CRLF-Powered Desync Attacks (Stacey/Righi, 2026)](https://portswigger.net/research/crlf-powered-desync-attacks)
- [Gunicorn 20.0.4 request smuggling (grenfeldt.dev)](https://grenfeldt.dev/2021/04/01/gunicorn-20.0.4-request-smuggling/)
