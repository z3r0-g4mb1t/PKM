---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - TLS
Descripción: "CRIME y BREACH explotan una verdad incómoda: comprimir antes de cifrar filtra información por el tamaño del texto cifrado"
Fecha de actualización: 2026-12-18
Nota previa: "[[05 - Bleichenbacher y DROWN]]"
Nota siguiente: "[[07 - Heartbleed]]"
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

**CRIME** y **BREACH** explotan una verdad incómoda: <mark style="background: #ADCCFFA6;">comprimir **antes** de cifrar filtra información por el **tamaño** del texto cifrado</mark>. El cifrado oculta el contenido pero no la longitud, y la longitud tras comprimir depende de cuánta redundancia haya con datos que el atacante controla. Con eso se recuperan secretos —cookies de sesión, tokens `CSRF`— byte a byte.

# Dónde se aplica la compresión

La compresión reduce el tamaño de los datos para acelerar la transmisión. En web hay dos niveles:

- **Compresión HTTP** (capa de aplicación): comprime **solo el cuerpo** HTTP. Se anuncia con `Content-Encoding: gzip|deflate|compress`. Las cabeceras viajan sin comprimir. <mark style="background: #FFB8EBA6;">Burp descomprime la respuesta por defecto</mark> — para ver el cifrado real hay que desactivar esa opción.
- **Compresión TLS** (capa TLS): comprime **todo** el dato de aplicación, **incluidas las cabeceras**. Es transparente al servidor y a cualquier proxy (no la ves en Burp). Se negocia en el handshake (campo *Compression Methods* del `ClientHello`).

Ambas usan algoritmos tipo **`LZ77`**: mantienen un diccionario de cadenas recientes y sustituyen repeticiones por una **back-reference** `<puntero, longitud>`. Ejemplo: `I like HackTheBox's HackTheBox Academy` → `I like HackTheBox's <13,10> Academy`. La clave para los ataques es que LZ77 usa una <mark style="background: #ADCCFFA6;">**ventana deslizante**</mark>: si dos cadenas iguales están cerca, se comprimen juntas y el resultado es más pequeño.

# CRIME (2012): contra la compresión TLS

Como la compresión TLS abarca las cabeceras, CRIME puede robar la **cookie de sesión**. Requisitos: `man-in-the-middle` para medir el tamaño del cifrado, capacidad de **forzar peticiones** desde la víctima (JavaScript malicioso), y conocer el **nombre y longitud** de la cookie.

El truco: el atacante añade a la URL un parámetro con el **mismo nombre** que la cookie y va adivinando su valor carácter a carácter. Supongamos cookie `sess=abcdef`:

```http
GET /crime.html?sess=aXXXXX HTTP/1.1
Host: crime.local
Cookie: sess=abcdef
```

Si el primer carácter adivinado (`a`) **coincide** con el de la cookie, la cadena `sess=a` aparece dos veces cerca → LZ77 la comprime con una back-reference → <mark style="background: #8000E1A6;">el cifrado resulta **más pequeño**</mark>. El atacante lo nota y fija ese carácter. Repite:

```http
GET /crime.html?sess=aXXXXX  → cifrado más corto → 'a' correcto
GET /crime.html?sess=abXXXX  → cifrado más corto → 'b' correcto
GET /crime.html?sess=abcXXX  → ...
```

De izquierda a derecha, con muchas peticiones, filtra la cookie entera.

# BREACH (2013): contra la compresión HTTP

**BREACH** es la variante contra la compresión **HTTP**. Como esta solo comprime el **cuerpo**, no puede tocar cookies (van en cabeceras), pero sí <mark style="background: #FFB86CA6;">secretos reflejados en el cuerpo, típicamente [[01 - Fundamentos y defensas de CSRF|**tokens `CSRF`**]]</mark>. El mecanismo es idéntico al de CRIME, con una condición: la respuesta del servidor debe **reflejar** un valor controlado por el atacante en el cuerpo, ya que no puede usar la query string (no forma parte del body comprimido).

| | CRIME | BREACH |
| - | - | - |
| Comprime | TLS (todo, con cabeceras) | HTTP (solo cuerpo) |
| Objetivo | Cookie de sesión | Token CSRF / secretos en el body |
| Requisito | Nombre+longitud de la cookie | Un **reflejo** del input en la respuesta |
| Estado 2026 | El ataque, **muerto**; la **clase**, resucitada en HPACK/QPACK (abajo) | <mark style="background: #FF5582A6;">**Vivo**</mark> |

# Por qué CRIME murió y BREACH no

> [!success] CRIME: cerrado
> La compresión TLS se **desactivó en todos los navegadores** hacia 2012 y **TLS 1.3 la eliminó del protocolo**. Detección: `testssl.sh --crime`. En un pentest, verla activa es un hallazgo, pero es rarísimo.

> [!warning] BREACH: sigue siendo explotable
> La compresión HTTP (`gzip`) es **universal y no se puede apagar sin penalizar el rendimiento**, así que BREACH sigue vivo donde un secreto y un reflejo del atacante conviven en la misma respuesta comprimida. Variantes modernas que HTB no menciona:
> - **TIME (2013)**: BREACH por **timing**, sin necesidad de MitM.
> - **HEIST (2016, Black Hat)**: BREACH ejecutable **solo desde JavaScript** en el navegador (sin MitM), usando *Resource Timing* y el tamaño de la ventana TCP como oráculo de tamaño. Fue el que devolvió BREACH a la actualidad.


# La compresión de cabeceras volvió: HPACK y QPACK

El cierre de CRIME tiene una ironía que el material clásico no cuenta: <mark style="background: #ADCCFFA6;">se mató la compresión TLS en 2012 y en 2015 se reintrodujo la compresión de cabeceras **dentro** de HTTP/2</mark>. HPACK ([RFC 7541](https://www.rfc-editor.org/rfc/rfc7541), Peon y Ruellan, mayo de 2015) comprime exactamente lo que CRIME robaba: las cabeceras, cookies incluidas.

No fue un descuido. El RFC lo aborda de frente, y conviene leer su redacción literal porque es más matizada de lo que suele contarse. §7.1: *"Attacks like CRIME [CRIME] demonstrated the existence of these general attacker capabilities"*, y añade que el sondeo *"is possible even over the Transport Layer Security (TLS) protocol"*. Y §7.1.1:

> *"HPACK mitigates but does not completely prevent attacks modeled on CRIME [CRIME] by forcing a guess to match an entire header field value rather than individual characters."*

<mark style="background: #FF5582A6;">**Mitiga, no previene**</mark>. La diferencia de diseño es que DEFLATE casaba prefijos —permitía confirmar el secreto *"a character at a time"*, que es lo que hacía CRIME práctico— mientras HPACK solo indexa valores **completos**. Adivinar una cookie entera de golpe no es viable. Pero el propio RFC añade la grieta: *"values with low entropy remain vulnerable."*

## El mecanismo defensivo: *never-indexed literal*

HPACK ofrece una representación específica para valores que no deben comprimirse (§6.2.3, patrón de 4 bits `0001`): *"This representation is intended for protecting header field values that are not to be put at risk by compressing them."* La obligación es normativa y recae sobre quien reenvía:

- §6.2.3: *"Intermediaries MUST use the same representation for encoding this header field."*
- §7.1.3: *"An intermediary MUST NOT re-encode a value that uses the never-indexed literal representation with another representation that would index it."*

Y aquí está el detalle que importa para auditar una cadena de proxies — §7.1.3: refusar la indexación *"is only effective if compression is avoided on all hops."* <mark style="background: #8000E1A6;">Un solo intermediario que reindexe la cookie anula la protección de toda la cadena</mark>, y eso es exactamente lo que un `MUST NOT` de RFC suele significar en la práctica: que alguien lo hace.

> [!important] Lo que el RFC deliberadamente NO hace
> §2: *"This specification does not describe a specific algorithm for an encoder."* No hay obligación de usar never-indexed para `Cookie` o `Authorization`: §7.1.3 solo dice que un codificador *"might also choose not to index values for header fields that are considered to be highly valuable or sensitive to recovery, such as the Cookie or Authorization header fields."*
>
> Traducción operativa: <mark style="background: #FFB86CA6;">si un stack comprime tus cookies en el índice dinámico, está siendo conforme al RFC</mark>. La protección depende por completo de decisiones de implementación, y eso la hace verificable —y por tanto auditable— solo observando el tráfico real.

## Cómo se audita esto en la práctica

No es un `testssl.sh --breach`. Hay que mirar la codificación HPACK real:

```shell-session
# Wireshark con las claves de sesión: el disector HPACK muestra la representación
# de cada cabecera. Busca "Header: cookie" y mira si dice indexado o never-indexed.
$ SSLKEYLOGFILE=./keys.log google-chrome https://target.htb
$ wireshark -o tls.keylog_file:./keys.log captura.pcapng
```

La pregunta concreta a responder: **¿aparece la cookie de sesión en la tabla dinámica?** Si sí, el canal lateral de tamaño existe, aunque explotarlo requiera que el valor tenga poca entropía. En un informe eso es `informational` salvo que el valor sea adivinable; lo que sí es un hallazgo de verdad es **un intermediario que reindexe** un valor marcado como never-indexed, porque viola un `MUST NOT` explícito.

> [!danger]+ El eslabón de HTTP/3: QPACK y los *Header Accordions*
> QPACK, el equivalente de HPACK en HTTP/3, heredó el problema **y añadió uno nuevo y peor**. La tabla dinámica de QPACK permite construir una amplificación de descompresión que alcanza **4064:1**: unos pocos kilobytes de cabeceras comprimidas se expanden a megabytes en el decodificador.
>
> Eso ya no es un canal lateral de confidencialidad, es <mark style="background: #FF5582A6;">agotamiento de memoria</mark> — con CVE asignados en quic-go, quiche, lsquic, Bun y Wireshark. Todo el detalle, con versiones parcheadas, en [[03 - QPACK - Header Accordions y agotamiento de recursos]].
>
> <mark style="background: #8000E1A6;">La lección transversal de esta nota</mark>: cada vez que un protocolo reintroduce compresión para ganar rendimiento, reintroduce una familia de ataques. CRIME → HPACK → QPACK es la misma historia contada tres veces.
# Mitigación real y detección

La contramedida "de libro" (desactivar la compresión) es cara para HTTP. Lo que se hace hoy:

- **Enmascarar los secretos**: frameworks como Django y Rails aleatorizan el token CSRF en cada respuesta (XOR con un `pad` aleatorio), de modo que su forma comprimida varía y no hay señal de tamaño estable. Es la razón de que el token CSRF cambie en cada carga.
- **Separar** secretos del input reflejado, añadir **padding aleatorio** a las respuestas, y **rate limiting** para frenar los miles de peticiones que exige.

```shell-session
# ¿Compresión HTTP activa? (BREACH potencial, a confirmar con un reflejo)
$ testssl.sh --breach target.htb
# CRIME (compresión TLS)
$ testssl.sh --crime target.htb
```

En bug bounty, un candidato a BREACH es cualquier endpoint que **refleje** un parámetro y a la vez incluya un secreto en un cuerpo `gzip`-comprimido. Es un vector de nicho, pero real.

## Referencias

- [RFC 7541 — HPACK: Header Compression for HTTP/2](https://www.rfc-editor.org/rfc/rfc7541) (Peon y Ruellan, mayo 2015) — de aquí salen literalmente las citas de §6.2.3, §7.1, §7.1.1 y §7.1.3 sobre never-indexed y sobre por qué HPACK *mitiga pero no previene* CRIME
- [CRIME (Rizzo & Duong, 2012)](https://en.wikipedia.org/wiki/CRIME) — fuente secundaria: la presentación original de ekoparty no tiene URL canónica estable
- [BREACH Attack](https://www.breachattack.com/)
- [HEIST (Black Hat 2016)](https://tom.vg/papers/heist_blackhat2016.pdf)
