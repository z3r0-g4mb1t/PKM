---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Request-Smuggling
  - HTTP/CRLF
  - Tipo/Deteccion
Descripción: "Catálogo razonado de ofuscaciones para CRLF, smuggling, caché y Host header - qué laxitud del parser explota cada una y cómo probarlas en orden"
Fecha de actualización: 2026-12-18
Nota previa: "[[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset]]"
Nota siguiente: "[[24 - Impacto real de una response header injection]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

Las listas de ofuscaciones circulan por todas partes; lo que casi nunca se explica es **qué laxitud concreta del parser explota cada una**. Sin eso, probar una lista es tirar payloads a ciegas y, cuando uno funciona, no saber por qué. Esta nota invierte el orden: cada variante va con el mecanismo que la hace funcionar, porque <mark style="background: #ADCCFFA6;">entender el mecanismo es lo que te permite inventar la variante nº 40 cuando las 39 publicadas fallen</mark>.

El principio que las unifica es el de siempre en este módulo: <mark style="background: #FFB86CA6;">el WAF y el servidor **no parsean igual**</mark>. El WAF es un parser más, suele ser más estricto o más perezoso que el servidor real, y toda evasión vive en ese hueco.

# Eje 1 · Codificación del CRLF

Para [[01 - Introducción a CRLF Injection|CRLF injection]], la entrada tiene que **sobrevivir al filtro** y **llegar decodificada** al parser. Las variantes y su razón de ser:

| Variante | Mecanismo que explota |
| - | - |
| `%0d%0a` | La base: el filtro busca `\r\n` literal, no su forma codificada |
| `%0D%0A` | Filtros con comparación **sensible a mayúsculas** sobre el hex |
| `%250d%250a` | **Doble decodificación**: el WAF decodifica una vez y ve `%0d%0a` (inofensivo para él); un componente posterior decodifica **otra vez** y obtiene el CRLF real |
| `%0a` a secas | <mark style="background: #FFB8EBA6;">El [RFC 9112 §2.2](https://www.rfc-editor.org/rfc/rfc9112#section-2.2) permite que un receptor reconozca un **LF solo** como terminador de línea</mark>. Muchos filtros buscan la pareja `\r\n` y se pierden el LF suelto |
| `%0d` a secas | Simétrico del anterior, en servidores que aceptan CR como terminador |
| `%E5%98%8D%E5%98%8A` | **Truncamiento `char`→`byte`**. Son U+560D (嘍) y U+560A (嘊), **en ese orden** (CR antes que LF). Un cast `(byte)` se queda con el byte bajo: `0x560D` → `0x0D`, `0x560A` → `0x0A`. El WAF ve dos ideogramas chinos; el servidor escribe un CRLF. <mark style="background: #FF5582A6;">Invertir el orden (`%8A` antes que `%8D`) produce LF-CR y falla donde se exige la pareja</mark> |
| `\r\n` literal (texto) | Contextos JSON/JS donde la cadena se interpola y el `\n` se expande al escribir |
| `%0d%0a` tras `%00` | Filtros que truncan en el null byte y dejan de inspeccionar el resto |

> [!example]+ La escalera de normalización
> El procedimiento que convierte esto en método en vez de en lotería. Para **cada** variante, sube un peldaño cada vez:
>
> 1. ¿**Pasa** el filtro? → mira si recibes `403`/`400` o si la petición llega.
> 2. ¿**Se refleja** en algún sitio? → busca el valor en la respuesta.
> 3. ¿Se refleja **decodificado**? → si ves `%0d%0a` literal, el CRLF no se materializó.
> 4. ¿El parser **reaccionó**? → aquí es donde entran las [[20 - CRLF-Powered Desync - de header injection a desync|sondas de código de estado]]: `505`, `501`, `400`.
>
> Cambia **una** cosa por intento. Si cambias la codificación y el payload a la vez y funciona, no sabes cuál era la llave.

# Eje 2 · Ofuscación de `Transfer-Encoding`

El clásico del [[08 - TE.TE|TE.TE]]: conseguir que un parser vea el `Transfer-Encoding` y el otro no. Cada variante ataca un punto distinto del parseo:

```http
Transfer-Encoding: xchunked          ← el valor no es exactamente "chunked"
Transfer-Encoding : chunked          ← espacio ANTES de los dos puntos (ilegal por RFC)
Transfer-Encoding:chunked            ← sin espacio después (legal, pero rompe comparaciones ingenuas)
Transfer-Encoding: chunked           ← tab en vez de espacio tras los dos puntos
Transfer-Encoding: "chunked"         ← valor entrecomillado
Transfer-Encoding: chunked, identity ← lista: ¿se queda con el primero o el último?
Transfer-Encoding: CHUNKED           ← mayúsculas en el valor
transfer-encoding: chunked           ← minúsculas en el nombre
X-Foo: bar
 Transfer-Encoding: chunked          ← obs-fold (ver abajo)
```

Qué explota cada familia:

- **Valor no exacto** (`xchunked`, `chunked, identity`, comillas): el [RFC 9112 §6.1](https://www.rfc-editor.org/rfc/rfc9112#section-6.1) manda **rechazar** una codificación desconocida, pero las implementaciones difieren entre rechazar, ignorar la cabecera, o hacer un `contains("chunked")`. <mark style="background: #FF5582A6;">Un `contains` es exactamente lo que convierte `xchunked` en un bypass</mark>.
- **Espacio antes de los dos puntos**: el RFC exige que el nombre vaya pegado al `:`. Un servidor estricto devuelve `400`; uno laxo lo tolera y lee la cabecera. Si el WAF es el estricto y el back-end el laxo, tienes el desync — y al revés también sirve.
- **Tab tras los dos puntos**: `OWS` (*optional whitespace*) admite SP y HTAB, así que esto es **legal**; es el WAF el que suele comparar contra `": "` literal.
- **Mayúsculas**: los nombres de campo son *case-insensitive* por RFC. Una regla escrita contra `Transfer-Encoding` tal cual y aplicada antes de normalizar, no casa.

## El guion bajo y Nginx

`Transfer_Encoding: chunked` aparece en todas las listas y casi nunca se explica. El dato real: <mark style="background: #ADCCFFA6;">Nginx **descarta** por defecto las cabeceras cuyo nombre contiene guiones bajos</mark> (directiva `underscores_in_headers`, por defecto `off`). Las consecuencias operativas son dos, y opuestas:

- Si Nginx está **delante**, la cabecera nunca llega al back-end → no sirve como vector de TE.
- Pero si el objetivo tiene una **ruta que esquiva a Nginx** (acceso directo a la IP del origen, otro vhost, un balanceador distinto), la misma cabecera sí llega. Es una herramienta de **mapeo de la cadena**: una cabecera con guion bajo que produce efectos distintos por dos caminos te dice que hay dos caminos.

> [!warning]+ `obs-fold`: la ofuscación que casi nadie implementa igual
> El plegado de líneas obsoleto —continuar el valor de una cabecera en la línea siguiente, empezando por espacio o tab— está **deprecado** por el [RFC 9112 §5.2](https://www.rfc-editor.org/rfc/rfc9112#section-5.2), que indica que un servidor debe rechazarlo (o un proxy sustituirlo por espacios) fuera del tipo `message/http`.
>
> ```http
> X-Foo: bar
>  Transfer-Encoding: chunked
> ```
>
> Un parser que **implementa** obs-fold ve **una** cabecera `X-Foo: bar Transfer-Encoding: chunked`. Uno que **no** lo implementa ve **dos** cabeceras, la segunda siendo un `Transfer-Encoding: chunked` perfectamente válido. <mark style="background: #8000E1A6;">Esa discrepancia es un desync completo, construido solo con espacios en blanco</mark>. Está deprecado precisamente porque nadie se puso de acuerdo en cómo tratarlo.

# Eje 3 · Ofuscación del cuerpo chunked

Cuando el `Transfer-Encoding` pasa pero el cuerpo se inspecciona:

| Variante | Mecanismo |
| - | - |
| `0000000C` | Ceros a la izquierda en el tamaño de chunk. Hex válido, pero rompe comparaciones por cadena |
| `C` vs `c` | Hex en mayúscula o minúscula: ambos legales |
| `5;foo=bar` | **Chunk extensions** ([RFC 9112 §7.1.1](https://www.rfc-editor.org/rfc/rfc9112#section-7.1.1)): legales y casi siempre ignoradas. Sitio ideal para esconder bytes del inspector |
| `0\r\n\r\n` incompleto | Omitir el CRLF final. El back-end espera; el front-end ya cerró. Base del [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync\|0.CL]] |
| Trailers tras el chunk `0` | Cabeceras **después** del cuerpo. Muchos inspectores ni las miran |

# Eje 4 · El bypass que no es ofuscación

Conviene decirlo explícitamente porque es el techo de toda esta nota: <mark style="background: #FF5582A6;">si consigues un desync, **no necesitas ofuscar nada**</mark>. La petición contrabandeada viaja dentro de lo que el front-end cree que es un cuerpo inocuo. El WAF no la ve como petición, así que ninguna regla se le aplica:

```http
POST /inocuo HTTP/1.1
Content-Length: 4
Transfer-Encoding: chunked

5b
POST /admin/delete-everything?confirm=1 HTTP/1.1
Content-Type: application/x-www-form-urlencoded
...
0

```

El WAF inspecciona un `POST /inocuo` con un cuerpo de texto. El back-end ejecuta un `POST /admin/...`. Por eso [[11 - Explotación de Request Smuggling|smuggling]] y [[20 - CRLF-Powered Desync - de header injection a desync|CRLF-powered desync]] se reportan con severidad crítica incluso cuando la "acción final" por sí sola estaría bloqueada.

# Eje 5 · Evasión en caché y Host header

## Caché

- **Cache busters**: un parámetro único (`?cb=<random>`) en **cada** prueba. No es solo higiene: sin él, un `HIT` ajeno te hace creer que has envenenado algo, o un `MISS` te oculta que lo lograste. <mark style="background: #FF5582A6;">Es el error nº 1 al probar [[01 - Introducción a Web Cache Poisoning|cache poisoning]]</mark>.
- **Parameter cloaking**: separadores que la caché y el origen interpretan distinto — `;` (algunos frameworks lo tratan como `&`), `&&`, `%26`, el mismo parámetro repetido. Lo cubre [[04 - Técnicas avanzadas de Cache Poisoning|técnicas avanzadas]]; el enlace con la [[01 - Parsing por stack, WAF bypass y defensa de HPP|pollution de parámetros]] es directo.
- **Normalización de la clave**: diferencias de mayúsculas, barra final, `%2f` vs `/`, y segmentos `..` entre lo que la caché usa como clave y lo que el origen resuelve.
- **Fat GET**: un `GET` **con cuerpo**. Si la caché clavija solo por URL y el origen lee el cuerpo, el cuerpo es entrada no clavijada.

## Host header

Para los [[06 - Introducción a los Host Header Attacks|Host header attacks]], cuando el `Host` está validado:

| Variante | Mecanismo |
| - | - |
| URL absoluta en la request line (`GET http://evil/ HTTP/1.1`) | Algunos servidores dan **precedencia a la URL absoluta** sobre el `Host`. El WAF suele mirar solo el `Host` |
| `Host` duplicado | ¿Primero o último? Front-end y back-end pueden discrepar |
| `Host: target.htb:@evil.htb` / `target.htb#@evil.htb` | Parseo de autoridad al estilo URL: *userinfo* frente a *host* |
| `Host` plegado con `obs-fold` | Mismo mecanismo que arriba, aplicado al `Host` |
| `X-Forwarded-Host`, `X-Host`, `X-Original-URL`, `Forwarded` | Cabeceras de **override**: cuando el `Host` está blindado, la app puede seguir confiando en estas ([RFC 7239](https://www.rfc-editor.org/rfc/rfc7239) para `Forwarded`) |
| Mayúsculas en el nombre (`HOST:`, `x-forwarded-HOST:`) | Reglas sin normalizar |

# Eje 6 · La versión del protocolo como ofuscación

El eje más moderno y el menos probado. Está desarrollado en [[06 - Evasión de WAF y CDN vía HTTP-3|evasión vía HTTP/3]], pero aplica a los tres protocolos, y vale la pena enunciarlo aquí porque pertenece a este catálogo: <mark style="background: #FFB86CA6;">el mismo payload por HTTP/1.1, HTTP/2 y HTTP/3 atraviesa tres parsers distintos</mark>. Y dentro de HTTP/1.1, `HTTP/1.0` frente a `HTTP/1.1` también cambia el camino de código — es lo que hizo funcionar los vectores de `Transfer-Encoding: gzip` del [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]].

# Cómo probar esto de forma productiva

1. **Automatiza la matriz, no los payloads.** HTTP Request Smuggler prueba decenas de variantes de TE por ti y, desde 2026, detecta **contaminación de peticiones**. Empieza por ahí; lo manual es para afinar lo que el escáner marque.
2. **Una variable por intento.** Repetido porque es donde más tiempo se pierde.
3. **Confirma con timing, no con el cuerpo.** Un `200` puede ser caché, suerte o un balanceador distinto. Un timeout reproducible es señal de parser.
4. **Descarta el ruido de infraestructura.** Compara siempre con una petición benigna por el mismo camino.
5. **Anota qué funcionó y contra qué versión.** Una ofuscación que funciona es un *fingerprint*: te dice cómo parsea ese producto, y eso vale para el resto del engagement.

> [!danger]+ El riesgo de probar desyncs en producción
> Cada prueba de desync que funcione **afecta a la siguiente petición de la conexión**, que puede ser de un usuario real. En [[19 - Response queue poisoning y pause-based desync|RQP]] el daño es inmediato y cruzado. Las reglas mínimas: usa `Connection: close` mientras exploras, prueba en horas de bajo tráfico, <mark style="background: #FF5582A6;">y para en cuanto veas datos de otra persona</mark>. Los propios autores de la investigación de 2026 dedican una sección a un incidente propio por no respetar esto.

# La otra cara: detectar estas evasiones

Lo que un defensor debería tener instrumentado — y lo que preguntas en una auditoría:

- **Alertar sobre la ofuscación, no solo sobre el payload.** Un `Transfer-Encoding` con espacio antes de los dos puntos, un `obs-fold`, un `Content-Length` duplicado o un chunk extension <mark style="background: #8000E1A6;">no tienen uso legítimo en tráfico moderno</mark>. Son señal de alta fidelidad y casi cero falsos positivos.
- **Rechazar, no normalizar.** Ante una petición ambigua, el `400` es la respuesta correcta. Normalizar y reenviar **crea** la discrepancia que el atacante busca.
- **Normalizar antes de evaluar reglas**: mayúsculas, codificaciones, duplicados y pseudo-headers, una sola vez y en un solo sitio, para los tres protocolos.
- **Registrar la petición cruda** de lo que se bloquea. Un log que guarda la URL ya decodificada pierde justo el `%250d%250a` que importaba.
- Y el recordatorio del [[22 - DoS de HTTP-2 - Rapid Reset, CONTINUATION Flood y MadeYouReset|CONTINUATION Flood]]: hay ataques que **no aparecen en el log de acceso**. Si la única telemetría es ese log, hay clases enteras de ataque que son invisibles.

## Fuentes

- [RFC 9112 §2.2, §5.2, §6.1 y §7.1.1](https://www.rfc-editor.org/rfc/rfc9112) — terminadores de línea, `obs-fold`, `Transfer-Encoding` y chunk extensions
- [PortSwigger Web Security Academy — Obfuscating TE headers](https://portswigger.net/web-security/request-smuggling/advanced) — base del catálogo del eje 2
- [Nginx — `underscores_in_headers`](https://nginx.org/en/docs/http/ngx_core_module.html#underscores_in_headers) — comportamiento por defecto con guiones bajos
- [RFC 7239 — Forwarded HTTP Extension](https://www.rfc-editor.org/rfc/rfc7239) — la alternativa estándar a las cabeceras `X-Forwarded-*`
- [CRLF-Powered Desync Attacks](https://portswigger.net/research/crlf-powered-desync-attacks) (2026) — las sondas de código de estado y la advertencia sobre producción
