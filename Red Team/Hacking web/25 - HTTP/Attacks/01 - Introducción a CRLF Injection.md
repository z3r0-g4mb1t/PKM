---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/CRLF
  - Tipo/Introduccion
Descripción: "La CRLF Injection consiste en inyectar saltos de línea en un contexto donde el inicio de una nueva línea tiene significado semántico y la aplicación no sanea la entrada"
Fecha de actualización: 2026-12-18
Nota previa: "[[00 - Introducción a los HTTP Attacks]]"
Nota siguiente: "[[02 - Log Injection]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

La **CRLF Injection** consiste en inyectar **saltos de línea** en un contexto donde el inicio de una nueva línea tiene <mark style="background: #FFB8EBA6;">significado semántico</mark> y la aplicación no sanea la entrada. Muchos protocolos y formatos (HTTP, SMTP, logs) separan sus elementos con una nueva línea, así que colar un salto de línea permite **inyectar elementos nuevos** — cabeceras, entradas de log, líneas de protocolo.

# Los dos caracteres

`CRLF` combina dos caracteres de control:

| Carácter | Símbolo | ASCII | Hex | URL-encoded |
| - | - | - | - | - |
| **CR** (Carriage Return) | `\r` | 13 | `0x0D` | `%0D` |
| **LF** (Line Feed) | `\n` | 10 | `0x0A` | `%0A` |

`CR` devuelve el cursor al inicio de la línea; `LF` lo baja a la siguiente. Juntos (`\r\n` / `%0d%0a`) <mark style="background: #ADCCFFA6;">denotan el inicio de una nueva línea</mark>. En HTTP, las cabeceras se separan **exactamente** con `\r\n`, y una línea en blanco (`\r\n\r\n`) separa cabeceras de cuerpo.

# Dónde aparece

Surge donde una entrada del usuario **mal saneada** acaba en un contexto sensible a los saltos de línea:

- **Cabeceras HTTP**: input reflejado en una cabecera de respuesta (`Location`, `Set-Cookie`, cabeceras custom).
- **Ficheros de log**: input escrito a un log.
- **Cabeceras SMTP**: input que fija el remitente/asunto de un email.

La entrada suele venir de barras de búsqueda, formularios de comentarios o **parámetros GET**.

# Impacto según el contexto

Los caracteres en sí son inofensivos; el daño viene de <mark style="background: #8000E1A6;">alterar la **semántica** del mensaje</mark>:

- **Inyección de cabeceras HTTP → XSS**: si la app refleja tu input en una cabecera sin sanear `CR`/`LF`, inyectas cabeceras arbitrarias en la respuesta y, escribiendo `\r\n\r\n` seguido de HTML, **partes la respuesta** y controlas el cuerpo → [[03 - HTTP Response Splitting|HTTP Response Splitting]] y XSS reflejado. Combinado con [[01 - Introducción a Web Cache Poisoning|cache poisoning]], se sirve a muchos usuarios.
- **[[02 - Log Injection|Log forging]]**: inyectar saltos de línea permite **falsificar entradas de log**, invalidando la trazabilidad (el admin no sabe qué es real). Por sí solo es de severidad baja.
- **[[04 - SMTP Header Injection|Inyección de cabeceras SMTP]]**: colar cabeceras SMTP arbitrarias (añadir `Bcc`, cambiar remitente) en formularios que generan emails.

<mark style="background: #FFB86CA6;">El impacto va de un problema menor (log forging) a uno serio (XSS masivo vía response splitting)</mark>, según la app y el contexto.

# Detección

La técnica base: inyectar la secuencia CRLF URL-encodeada en **cada** parámetro reflejado y observar si aparece una línea/cabecera nueva en la respuesta:

```http
GET /page?param=value%0d%0aInjected-Header:%20true HTTP/1.1
```

Si la respuesta incluye `Injected-Header: true` como cabecera real, hay CRLF injection. Variantes a probar cuando el filtro bloquea `%0d%0a`:

| Variante | Por qué funciona |
| - | - |
| `%0d%0a` | El estándar. Siempre la primera |
| `%0a` a secas | <mark style="background: #FFB8EBA6;">El [RFC 9112 §2.2](https://www.rfc-editor.org/rfc/rfc9112#section-2.2) permite reconocer un **LF solo** como terminador</mark>; muchos filtros solo buscan la pareja |
| `%0d` a secas | Simétrico, en parsers que aceptan CR |
| `%250d%250a` | **Doble decodificación**: el filtro ve `%0d%0a` (inofensivo para él) y un componente posterior lo decodifica otra vez |
| `%E5%98%8D%E5%98%8A` | **Truncamiento `char`→`byte`**: son U+560D (嘍) y U+560A (嘊), cuyos bytes bajos son `0x0D` y `0x0A`. Un cast `(byte)` en Java y stacks similares los convierte en un CRLF real. <mark style="background: #FF5582A6;">El orden importa: CR antes que LF</mark> |
| `%23%0d%0a` | Un `#` delante, por si el filtro corta en el fragmento |

El catálogo completo, con el mecanismo de cada ofuscación, está en [[23 - Evasión de WAF y filtros en ataques HTTP]].

## La técnica que vale más que buscar reflejos

Buscar que `Injected-Header: true` aparezca en la respuesta exige que la app te devuelva algo. Hay un método mejor y aplicable a ciegas: <mark style="background: #ADCCFFA6;">inyectar algo cuyo efecto en el parser sea un **código de estado predecible**</mark>.

| Lo que inyectas | Respuesta esperada si el CRLF llegó |
| - | - |
| Una request line con `HTTP/13.37` | `505 Version Not Supported` |
| `Transfer-Encoding: x` | `501 Not Implemented` |
| `Expect: 100-continue` | `100 Continue` |
| Un `Content-Length: X` inválido | `400 Bad Request` |

Es la técnica central de la investigación de 2026 y está desarrollada en [[20 - CRLF-Powered Desync - de header injection a desync]].

> [!warning]+ Errata de encuadre: el CRLF **no** es de severidad baja
> El material de HTB (y la mayoría de guías anteriores a 2026) cierra este bloque diciendo que el CRLF "clásico" está mitigado y que en bug bounty <mark style="background: #FFB8EBA6;">"suele encadenarse más que explotarse solo"</mark>. En agosto de 2026 eso dejó de ser cierto.
>
> Lo que cambió: no se trata de inyectar en la respuesta que **tú** recibes, sino en la petición que el proxy reenvía **upstream**. Un `%0d%0a` en la URL contra un Nginx con `proxy_pass http://backend$uri;` es un <mark style="background: #FFB86CA6;">desync completo</mark> — porque Nginx **decodifica** `$uri` al interpolarlo. Recompensas publicadas: hasta **$20.000**. <mark style="background: #FF5582A6;">Si buscas impacto real, el destino de este bloque es [[20 - CRLF-Powered Desync - de header injection a desync]]</mark>.
>
> Dónde sigue vivo el CRLF "clásico", además: cabeceras `Location` de redirects, `Set-Cookie` (→ **cookie tossing**), cabeceras generadas por proxies inversos mal configurados, y como pieza del [[06 - Introducción a HTTP Request Smuggling|request smuggling]].

Las siguientes notas desarrollan cada contexto: [[02 - Log Injection|logs]], [[03 - HTTP Response Splitting|response splitting]] y [[04 - SMTP Header Injection|SMTP]].

## Referencias

- [OWASP — CRLF Injection](https://owasp.org/www-community/vulnerabilities/CRLF_Injection)
- [PortSwigger — HTTP response header injection](https://portswigger.net/kb/issues/00200200_http-response-header-injection)
