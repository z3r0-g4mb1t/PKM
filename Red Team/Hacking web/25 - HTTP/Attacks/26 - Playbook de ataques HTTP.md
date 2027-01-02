---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP
  - HTTP/Request-Smuggling
  - HTTP/CRLF
  - Tipo/Playbook
Descripción: "El procedimiento de los ataques al protocolo - fingerprint de la cadena, sondas de frontera, dirección del desync y gadget - sin dañar a usuarios reales"
Fecha de actualización: 2027-01-01
Nota previa: "[[25 - De la cabecera al middleware - cache compartida y bypass de service mesh]]"
Nota siguiente: ""
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

Las 26 notas anteriores explican cada vector. Esta es la capa que falta: <mark style="background: #ADCCFFA6;">qué se prueba, en qué orden, y qué rama se toma según lo que reacciona al otro lado</mark>. Para tenerla abierta durante un engagement — es el único bloque del vault donde una prueba mal calibrada **daña a terceros**, así que el orden no es una comodidad, es la diferencia entre auditar y romper.

Tres reglas gobiernan todo lo que sigue: <mark style="background: #FF5582A6;">**la cadena se fingerprintea antes de lanzar nada**</mark> —sin dos parsers y sin HTTP/1.1 upstream, media familia no aplica—; **se detecta por reacción del parser** (timing o código de estado), nunca por el método de las dos peticiones; y <mark style="background: #8000E1A6;">un desync sin gadget demostrado no es un hallazgo</mark>, es ruido que se cierra como informativo.

# El flujo

```mermaid
flowchart TD
    A["Web con proxy,<br>CDN o malla delante"] --> B["0 · Fingerprint de la cadena"]
    B --> C{"¿HTTP/1.1 upstream<br>y sockets reutilizados?"}
    C -->|"No: Connection close<br>o h2 extremo a extremo"| Z["La familia desync no aplica<br>→ ir al eje de cabecera de respuesta"]
    C -->|"Sí"| D["1 · Sondas de frontera"]
    D --> E{"¿Qué reacciona?"}
    E -->|"Retardo reproducible"| F["2 · CL.TE / TE.CL<br>→ determinar la dirección"]
    E -->|"505 / 501 / 400"| G["2 · CRLF upstream<br>(proxy_pass con variable)"]
    E -->|"100 Continue"| H["2 · Familia Expect<br>0.CL / CL.0"]
    E -->|"Nada de lo anterior"| I["2 · Shared-parser:<br>cabeceras de respuesta<br>metidas en la petición"]
    F --> J["3 · Buscar gadget"]
    G --> J
    H --> J
    I --> J
    J --> K{"¿Hay tráfico real<br>que contaminar?"}
    K -->|"Sí"| L["Captura de petición · RQP ·<br>XSS en cabecera ajena"]
    K -->|"No"| M["Bypass de WAF y tunnelling<br>(no necesitan víctima)"]
    L --> N["4 · Reporte y parada"]
    M --> N
```

# Señales

| Lo que devuelve el objetivo | Qué significa | Paso |
| - | - | - |
| Retardo reproducible de ~10 s donde el benigno tarda ~100 ms | El back-end espera un chunk que el front-end se quedó → discrepancia `CL`/`TE` | 2 |
| `-TIMEOUT-` en Turbo Intruder / `smuggler.py` | Lo mismo, reportado por la herramienta. **Confirmar a mano**: la detección es por reloj y la red miente | 2 |
| `405 Method Not Allowed` en una petición de seguimiento | Tu prefijo huérfano se antepuso. <mark style="background: #FF5582A6;">Ya has contaminado el socket: ese 405 se lo puede llevar un usuario real</mark> | — |
| `505 Version Not Supported` | Colaste una request line con `HTTP/13.37`: el CRLF **llegó al parser upstream** | 1 |
| `501 Not Implemented` | Colaste un `Transfer-Encoding: x`: idem, y además el parser lo evaluó | 1 |
| `400 Bad Request` ante una petición que estaba bien formada | Tu `Content-Length: X` inyectado se parseó como cabecera → inyección confirmada a ciegas | 1 |
| `HTTP/1.1 100 Continue` | `Expect` inyectado o aceptado → sonda de 0.CL con el mejor ratio señal/ruido | 2 |
| `Injected-Header: true` en las cabeceras de respuesta | CRLF clásico reflejado. <mark style="background: #FFB8EBA6;">No cierres aquí: prueba también la vía upstream</mark> | 1 |
| `Transfer-Encoding: chunked` o `Connection: keep-alive` **en la respuesta** | Hay un tramo HTTP/1.1 en la cadena: ambas están prohibidas en HTTP/2 | 0 |
| `Via: 1.1 varnish` · `X-Cache` · `Age` · `CF-Ray` · `X-Served-By` | Más de un escalón, y de propina un vector de cache poisoning | 0 |
| `Connection: close` en **toda** respuesta | No hay socket compartido que contaminar → la familia no aplica | 0 |
| `Server: ATS` | Apache Traffic Server (**no** Apache HTTP Server) → `CVE-2026-63078` | 0 |
| `RBAC: access denied.` en el cuerpo de un `403` | La decisión es del *sidecar* de Istio, no de la app → candidato a bypass por `Upgrade` | 3 |
| `X-Cache-Status: HIT` tras inyectar `X-Accel-Expires` | Has forzado la caché de NGINX pese al `no-store` de la app | 3 |
| `got a response that appears to have been poisoned by the body of the previous request` | Hallazgo `CL.0` del HTTP Request Smuggler, con PoC adjunto para verificar a mano | 2 |
| `Invalid HTTP request line: ''` en el log del servidor | Confirmación del lado del objetivo: una tercera petición malformada quedó en el stream | 2 |
| Mismo `403` para todas las variantes de codificación | El filtro actúa antes que el parser: atacar el filtro, no el payload | 1 |
| Nada se refleja y nada cambia | Ciego: sondas de **código de estado**, no de reflejo | 1 |

> [!danger]+ Sin control, no hay oráculo
> Toda sonda de este playbook se lee **contra una línea base**, nunca sola:
> - **Para el timing**: la misma petición sin la ofuscación, enviada varias veces por el mismo camino. Buscas un salto **cualitativo** (100 ms → 10 s), no un 20 % más. Un solo retardo no prueba nada.
> - **Para la contaminación**: la primitiva del HTTP Terminator — dos conexiones, en una un `GET / HTTP/1.1` limpio que devuelve `200 OK`, en la otra el trigger. <mark style="background: #FF5582A6;">Si la respuesta del baseline **cambia**, hay contaminación</mark>; un `405` donde esperabas un `200` es la firma.
> - **Para la caché**: un `?cb=<aleatorio>` distinto en cada prueba. Sin él, un `HIT` ajeno te hace creer que envenenaste algo.
>
> Y la regla que Kettle aprendió por las malas: <mark style="background: #8000E1A6;">cuando una familia **entera** de pruebas da negativo, sospecha de tu herramienta antes que del objetivo</mark>. Un bug en su harness rompió en silencio todas las peticiones con `Content-Length` duplicado durante meses. Un falso negativo sistemático es invisible por definición.

# 0 · Fingerprint de la cadena (antes de tocar nada)

Cuatro preguntas deciden qué familia tiene sentido. Contestarlas cuesta cuatro peticiones inocuas y ahorra días:

| Pregunta | Cómo se responde | Si la respuesta es «no» |
| - | - | - |
| ¿Hay **más de un escalón**? | `Via`, `X-Cache`, `CF-Ray`, `Server` que cambia según la ruta, estilos de error distintos entre `/noexiste` y `/api/noexiste` | No hay dos parsers → solo client-side desync y pause-based |
| ¿Se habla **HTTP/1.1 upstream**? | `Transfer-Encoding`/`Connection` en la respuesta; `curl -sS -o /dev/null -w '%{http_version}\n' --http2` para el tramo tuyo | h2 extremo a extremo cierra la familia entera |
| ¿Se **reutilizan** las conexiones? | `Connection: close` en cada respuesta lo mata | Sin socket compartido no hay víctima |
| ¿Qué **métodos** se aceptan, y cuáles con cuerpo? | `curl -X FOOBAR`, y un `GET` con `-d 'x=1'` | La allow-list de métodos con cuerpo desactiva la mayoría de triggers modernos |

> [!warning]+ No te fíes de la cabecera `Server`
> Muchos despliegues la reescriben, la ocultan o mienten. <mark style="background: #FFB8EBA6;">La versión real se deduce del **comportamiento** —qué códigos devuelve ante entradas raras, qué tolera— y no de la cabecera</mark>. Reportar «usas Nginx 1.18, vulnerable a X» con la cabecera falseada es la forma más rápida de que te cierren un informe.

El vector de 2026 no es de versión sino de **configuración**: `proxy_pass http://backend$uri;` en Nginx, OpenResty o Tengine. Nginx decodifica `$uri` al interpolarlo, así que un `%0d%0a` de tu URL se convierte en CRLF real upstream. Aplica igual a `$document_uri` y a la directiva `return`. <mark style="background: #FF5582A6;">Eso no se parchea actualizando</mark>, así que la versión identificada no te dice si el objetivo es vulnerable a este.

# 1 · Sondas de frontera

Tres sondas cubren el espacio entero, y se lanzan en este orden porque así van de menos a más invasivas.

**Sonda de timing** (CL.TE). El front-end usa `CL: 4` y reenvía `1\r\nA`; el back-end lee el chunk y espera el siguiente, que nunca llega:

```http
POST / HTTP/1.1
Host: target.htb
Content-Length: 4
Transfer-Encoding: chunked
Connection: close

1
A
X
```

El `Connection: close` es higiene obligatoria **en esta fase**: reduce —no elimina— la probabilidad de que tu prefijo alcance a un tercero. En la fase de explotación estorba, porque entonces necesitas el socket vivo.

**Sondas de código de estado** (CRLF upstream). No necesitan que nada se refleje, y por eso funcionan contra endpoints opacos y APIs sin salida:

```http
GET /%20HTTP/1.1%0d%0aContent-Length:%20X%0d%0aX:%20x HTTP/1.1
Host: target.htb
```

El `Content-Length: X` —una `X`, no un número— es inválido upstream → `400`. Ese 400 es la prueba, porque tu petición original estaba perfectamente formada. Codifica la región inyectada con **Hackvertor** (`<@urlencode_all>`); escribir estos payloads a mano es donde se cometen los errores.

**Sonda `Expect`**. Un `Expect: 100-continue` válido dispara un 0.CL en una cantidad sorprendente de servidores y CDNs, sin tocar `Transfer-Encoding` — así que sobrevive a los WAF que ya normalizan el `TE`. Casos reales publicados: T-Mobile, GitLab, Netlify y Akamai.

# 2 · Determinar la dirección, que es donde se falla

<mark style="background: #FF5582A6;">Nunca asumas quién ignora qué</mark>. Construir el payload en el sentido equivocado da un `400` que no te dice nada. Dos sondas lo discriminan:

| Resultado | Diagnóstico | Qué se explota |
| - | - | - |
| La sonda con `CL: 4` da timeout | Front-end usa `CL`, back-end usa `TE` | Como [[07 - CL.TE\|CL.TE]] |
| La sonda con `CL: 6` y chunk `0` da timeout | Front-end usa `TE`, back-end usa `CL` | Como [[09 - TE.CL\|TE.CL]] |
| Ninguna | Esa ofuscación concreta no abre nada | Siguiente variante de [[23 - Evasión de WAF y filtros en ataques HTTP\|la matriz]] |

Y la aritmética, que es el 90 % de los intentos fallidos:

- `Content-Length` cuenta **todos** los bytes tras la línea en blanco, y cada salto son **dos** (`\r\n`). Compruébalo: `printf '0\r\n\r\nHELLO' | wc -c` → `10`.
- El tamaño del chunk va en **hexadecimal** y cubre la petición smuggled hasta el último CRLF de sus cabeceras — la línea en blanco siguiente es el CRLF terminador del chunk, no parte del tamaño.
- En Burp, <mark style="background: #FF5582A6;">desactivar `Update Content-Length`</mark> antes de tocar nada: si no, Burp recalcula el `CL` y destruye el ataque en silencio. El payload se ve bien en pantalla y sale mal por el cable.
- `Send group in sequence (**single connection**)`, nunca *parallel* (ese es el single-packet attack, para race conditions) ni *separate connections*.
- Para la aritmética hex, `Convert to chunked` del HTTP Request Smuggler. <mark style="background: #FFB8EBA6;">Es razón suficiente para tenerla instalada aunque no uses su escáner</mark>.

Si nada de lo anterior abre, queda el eje que los escáneres cubren peor: **shared-parser confusion**. Cualquier cabecera o construcción que solo tenga semántica en una **respuesta**, metida en una petición. La lista corta: `Content-Type: multipart/byteranges`, `Content-Range`, `Content-Location`, `Age`, `Retry-After`, `Trailer`. Y el patrón más limpio del trabajo de 2026, el **dual-matching Content-Length**: dos `Content-Length` **idénticos y válidos**, que ni los WAF ni los normalizadores marcan porque el RFC solo obliga a rechazar los que difieren.

# 3 · Del desync al gadget

| Gadget | Mecánica | ¿Necesita víctima? |
| - | - | - |
| **Bypass de WAF / control del borde** | Esconder la ruta prohibida en lo que el front-end cree que es cuerpo | <mark style="background: #FFB86CA6;">**No** — empieza siempre por aquí</mark> |
| **Tunnelling** | El borde no reutiliza conexiones: cuelas una segunda petición que solo tú ves | No. Vale como hallazgo propio |
| Acción con sesión ajena | Prefijo `POST /admin...` terminado en `Dummy: ` **sin CRLF final**, para que la request line de la víctima caiga como valor | Sí |
| Captura de la petición ajena | `Content-Length` interno **mayor** que tu cuerpo: esos bytes los rellena la petición de la víctima | Sí |
| XSS masivo | Inyectar el payload en una cabecera de **su** petición (`User-Agent`, `Referer`) | Sí |
| **Response queue poisoning** | Dos respuestas donde el front contó una → cosechas respuestas autenticadas ajenas | Sí |
| **Dangling byte** | La petición smuggled declara `Content-Length: 1` y no envía ese byte: el back-end no genera la segunda respuesta hasta que la víctima lo aporte → <mark style="background: #8000E1A6;">no hay sobre-lectura, no hay reset, no hay carrera que ganar</mark> | Sí, pero sin volumen |
| Envenenar la caché | Fijar una respuesta atacante para un recurso popular | No (la caché multiplica) |

> [!important]+ El orden no es estético
> Los dos primeros **no tocan a nadie** y bastan para un informe. <mark style="background: #FF5582A6;">Si tu desync «no afecta a otros usuarios», no lo descartes: comprueba si al menos tuneliza</mark> — un bypass de control de acceso del borde es un hallazgo válido por sí mismo, y es lo que salva el informe cuando el objetivo no reutiliza sockets.
>
> Y si el objetivo tiene **poco tráfico**, puede que sencillamente no haya víctima que contaminar. Ahí el camino es el [[17 - Client-side desync y browser-powered desync\|client-side desync]]: la víctima la traes tú con un `fetch` desde tu página. Los desyncs por CRLF son además entregables desde el navegador, porque el payload vive en la **URL**.

Para el bucle de ataque, Turbo Intruder con motor `THREADED` o `BURP`, **nunca `AUTO`** (multiplexa y reordena, lo que destruye la premisa). Y se lee la columna de **longitud de respuesta**, no el código de estado: la fila atípica es la que recibió la respuesta del recurso smuggled.

## Si solo tienes una cabecera de respuesta

Sin desync completo, una cabecera controlada **no es un informativo**. Por orden de impacto: `No-Vary-Search: params` + `max-age` largo convierte un XSS reflejado en persistente en la caché del navegador; `NEL` con `success_fraction: 1.0` y `max_age: 2147483647` deja un registrador de todas las URLs que visita la víctima durante ~68 años; `Content-Encoding: br` hace irrelevante el escapado del servidor porque este se aplicó a bytes comprimidos; `X-Accel-Expires` fuerza la caché de NGINX pese al `no-store` de la app; y `Upgrade` + `Connection` inyectadas en la respuesta hacen que Envoy dé la conexión por tunelizada sin haber visto un `101`, con lo que la `AuthorizationPolicy` de Istio deja de evaluarse. <mark style="background: #FFB8EBA6;">Firefox parte cabeceras en un `\n` suelto</mark>, así que un filtro que solo busca CRLF no te frena ahí — solo en HTTP/1.1.

# 4 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| Las dos peticiones crudas y la respuesta contaminada | Reproducibilidad. Sin el par, no hay desync |
| **Variante y dirección** (CL.TE, H2.TE, 0.CL, CRLF upstream…) | Fija la corrección: no es el mismo fix |
| El **gadget** ejecutado, no la detección | Una desync «detectada» se cierra como informativa |
| La **línea base** con la que lo comparaste | Descarta caché, balanceador y ruido de red |
| Si es de configuración, la línea exacta | `proxy_pass http://backend$uri;` se arregla en el `nginx.conf`, no actualizando |
| Versión del componente, **verificada por comportamiento** | Un CVE citado contra una cabecera falseada hunde el informe |
| Corrección | HTTP/2 upstream; allow-list de métodos en **los dos** escalones y otra separada para los que pueden llevar cuerpo (`GET`, `HEAD`, `OPTIONS` nunca); rechazar, no normalizar; cerrar la conexión ante ambigüedad → [[12 - Herramientas y prevención de Request Smuggling\|12]] |
| Detección recomendada | Alertar sobre **la ofuscación**, no sobre el payload: un `TE` con espacio antes de los dos puntos o un `CL` duplicado no tienen uso legítimo → [[23 - Evasión de WAF y filtros en ataques HTTP\|23]] |
| Qué dejaste en el socket | Un prefijo huérfano sobrevive a tu sesión |

<!-- Formato y severidad → Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md -->

> [!danger]+ Límites de alcance — aquí no son retórica
> - **Datos de terceros**: en el momento en que el gadget funciona, estás leyendo la sesión de alguien. <mark style="background: #FF5582A6;">**Para y reporta.**</mark> Captura lo mínimo —idealmente la petición de una cuenta de prueba tuya abierta en otro navegador—, redacta la cookie y no vuelvas a lanzarlo. Seguir recolectando es acceso no autorizado por mucho que el programa esté abierto.
> - **RQP activo**: roba respuestas de personas reales **y** causa denegación de servicio al resto. Los propios autores de la investigación de 2026 dedican una sección a un incidente propio por esto.
> - **DoS de HTTP/2** (Rapid Reset, CONTINUATION Flood, MadeYouReset): no se dispara. El entregable es la **versión vulnerable y la ausencia de límites** —`SETTINGS_MAX_CONCURRENT_STREAMS`, timeout de cabeceras, conteo de `RST` en ambas direcciones—, no la caída.
> - **Persistencia en el navegador**: `No-Vary-Search` y `NEL` sobreviven al reinicio. Pruébalas contra tu propio navegador y documenta la limpieza (`max_age=0`, `Clear-Site-Data`).
> - **Ritmo**: ~1 petición/segundo durante varios minutos rinde más que una ráfaga, porque lo que decide el éxito es la **proximidad temporal** con la víctima, no el volumen. Y no te saca del programa por abuso.

# Criterio de abandono

- <mark style="background: #FF5582A6;">Toda respuesta trae `Connection: close`, o el borde negocia HTTP/2 con el origen</mark> → no hay socket compartido ni ambigüedad de longitud. Cierra la familia y pasa al eje de **cabeceras de respuesta** (notas 24 y 25) y a [[01 - Introducción a Web Cache Poisoning|cache poisoning]].
- <mark style="background: #FF5582A6;">Hay un solo escalón</mark> → descarta el smuggling servidor-a-servidor, pero **no** el CSD ni el pause-based: ambos funcionan contra un servidor aislado.
- <mark style="background: #FF5582A6;">El CRLF se refleja pero no llega upstream</mark> (las sondas de estado no mueven nada) → tienes response splitting, severidad media. No lo infravalores ni lo infles: mira si hay caché o si puedes hacer cookie tossing, y reporta eso.
- <mark style="background: #FF5582A6;">Hay desync pero ningún gadget se sostiene</mark> → baja a tunnelling; si tampoco, el hallazgo es el incumplimiento del RFC (aceptar la petición ambigua y **mantener** la conexión abierta), con severidad baja y honesta.
- <mark style="background: #FF5582A6;">El payload del catálogo falla</mark> → antes de concluir que hay un filtro, vuelve al paso 0: la cadena puede ser otra de la que creías, y el `Server` puede estar mintiendo. Cambia **una** variable por intento.
- <mark style="background: #FF5582A6;">Una familia entera da negativo</mark> → revisa tu herramienta antes que el objetivo.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a los HTTP Attacks|00 · el concepto raíz]] · [[01 - Introducción a CRLF Injection|01 · CRLF y sus codificaciones]] · [[03 - HTTP Response Splitting|03 · splitting vs desync]] · [[04 - SMTP Header Injection|04 · SMTP y el dummy header]] · [[05 - Prevención y herramientas de CRLF|05 · arsenal CRLF]] · [[06 - Introducción a HTTP Request Smuggling|06 · RFC 9112 y elección de objetivo]] · [[07 - CL.TE|07 · timing y aritmética]] · [[08 - TE.TE|08 · ofuscación y dirección]] · [[09 - TE.CL|09 · bypass de WAF]] · [[10 - Software vulnerable a smuggling|10 · fingerprint de la cadena]] · [[11 - Explotación de Request Smuggling|11 · las cinco primitivas]] · [[12 - Herramientas y prevención de Request Smuggling|12 · arsenal y h2c]] · [[14 - HTTP2 Downgrading|14 · H2.CL y H2.TE]] · [[15 - Más vulnerabilidades HTTP2|15 · pseudo-headers y tunnelling]] · [[16 - Herramientas y prevención de HTTP2 Downgrading|16 · qué scans y en qué orden]] · [[17 - Client-side desync y browser-powered desync|17 · la víctima la traes tú]] · [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|18 · Expect y doble desync]] · [[19 - Response queue poisoning y pause-based desync|19 · RQP y el reloj]] · [[20 - CRLF-Powered Desync - de header injection a desync|20 · sondas de estado y gadgets]] · [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|21 · dangling byte y CL duplicado]] · [[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset|22 · disponibilidad]] · [[23 - Evasión de WAF y filtros en ataques HTTP|23 · catálogo de ofuscaciones]] · [[24 - Impacto real de una response header injection|24 · una cabecera basta]] · [[25 - De la cabecera al middleware - cache compartida y bypass de service mesh|25 · caché e Istio]].
