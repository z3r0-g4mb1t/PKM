---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/H3
Descripción: "Cómo descubrir qué parte de la superficie habla HTTP/3, incluidos los hosts h3-only que ningún escáner TCP ve, y cómo fingerprintear la pila QUIC"
Fecha de actualización: 2026-12-18
Nota previa: "[[00 - Introducción al hacking de HTTP-3]]"
Nota siguiente: "[[02 - Downgrade de HTTP-3 y smuggling en la conversión]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

El recon de HTTP/3 responde a tres preguntas, en este orden: **¿lo anuncia?**, **¿lo habla de verdad?** y **¿qué librería hay detrás?**. Las tres son distintas, y confundirlas es el error típico: <mark style="background: #FFB8EBA6;">un host puede anunciar `h3` y no responder, o responder sin anunciarlo</mark>. Solo la segunda pregunta importa de cara a atacar; la tercera decide **qué** CVE probar.

# Paso 1 — ¿Lo anuncia? Las dos señales pasivas

## Alt-Svc: la señal con más cobertura

El servidor anuncia HTTP/3 en una respuesta normal por HTTP/1.1 o HTTP/2. Es la señal **más barata** de recolectar porque ya la tienes en cualquier respuesta que hayas capturado:

```shell-session
$ curl -sS -o /dev/null -D- https://cloudflare.com/ | grep -i '^alt-svc'
alt-svc: h3=":443"; ma=86400
```

Se lee así: `h3` es el token `ALPN`, `":443"` el puerto (host vacío = el mismo host), y `ma=86400` los segundos que el cliente debe recordar el anuncio. Variantes que verás y que conviene saber interpretar:

| Valor | Lectura |
| - | - |
| `h3=":443"; ma=86400` | HTTP/3 en el mismo host, puerto 443 |
| `h3=":443"; ma=2592000, h3-29=":443"` | <mark style="background: #FF5582A6;">Anuncia también un **draft antiguo** (`h3-29`)</mark> → pila sin actualizar, candidata a CVEs viejas |
| `h3="alt.target.com:8443"` | <mark style="background: #FF5582A6;">**Otro host y otro puerto**</mark> — superficie nueva que no sale en el DNS del dominio principal |
| `clear` | El servidor revoca anuncios previos |

Ese tercer caso es el premio del recon pasivo: `Alt-Svc` puede apuntar a **infraestructura distinta** de la que resuelve el dominio.

## El registro DNS HTTPS (SVCB)

[RFC 9460](https://www.rfc-editor.org/rfc/rfc9460) permite publicar el soporte en el propio DNS, de modo que el cliente vaya a h3 desde la primera conexión:

```shell-session
$ dig +short HTTPS cloudflare.com
1 . alpn="h3,h2" ipv4hint=104.16.132.229,104.16.133.229 ech=AEX+DQBB...

# A escala, sobre una lista de subdominios ya enumerada
$ cat subs.txt | xargs -P 20 -I{} sh -c 'dig +short HTTPS {} | sed "s|^|{} |"' 2>/dev/null | grep alpn
```

Fíjate en los otros campos, que son inteligencia por sí mismos: `ipv4hint`/`ipv6hint` revelan IPs de origen que a veces **no** coinciden con el registro `A`, y la presencia de `ech=` indica <mark style="background: #ADCCFFA6;">**Encrypted Client Hello** activo</mark>, lo que significa que el `SNI` va cifrado y tu correlación por SNI deja de funcionar.

> [!warning]+ No empieces por el DNS
> El estudio *It's Over 9000: Analyzing Early QUIC Deployments* ([ACM IMC 2021](https://dl.acm.org/doi/pdf/10.1145/3487552.3487826)) midió ambas señales a escala de Internet: **`Alt-Svc` cubre muchos más hosts** que el barrido de registros `HTTPS`, cuyo ratio de acierto era bajo. Mucha infraestructura sirve h3 sin publicarlo nunca en DNS. Orden correcto: `Alt-Svc` primero, DNS como complemento, **sonda activa** como veredicto.

# Paso 2 — ¿Lo habla? La sonda activa, que es la que vale

Anunciar y servir son cosas distintas. El veredicto se obtiene forzando la conexión y **prohibiendo el fallback**:

```shell-session
# --http3-only: si el handshake QUIC falla, curl falla. No negocia h1/h2 por su cuenta.
$ curl -sS -o /dev/null -w '%{http_version} %{http_code}\n' --http3-only https://target.htb/
3 200

# Contraste: --http3 intenta h3 PERO cae a h1/h2 si falla o va lento → inútil como sonda
$ curl -sS -o /dev/null -w '%{http_version}\n' --http3 https://target.htb/
2
```

<mark style="background: #FF5582A6;">Para sondear, **siempre `--http3-only`**</mark>. Con `--http3` no distingues "habla h3" de "cayó a h2 en silencio", porque curl aplica *HTTPS eyeballing*: lanza QUIC y TLS+TCP en paralelo con un timeout duro de **200 ms** y uno blando de **100 ms** (ajustables con `--happy-eyeballs-timeout-ms`), y se queda con el que gane. El transfer solo falla si fallan **los dos**.

> [!important]+ Tu `curl` probablemente no habla HTTP/3
> El soporte de HTTP/3 **no viene en los binarios de distribución** por defecto: exige compilar libcurl contra una librería QUIC. Los backends son **ngtcp2** (con `nghttp3`) —el único **no** experimental— y **quiche**, que la propia documentación de curl marca como `EXPERIMENTAL`. Comprueba antes de concluir nada:
> ```shell-session
> $ curl --version | grep -o 'HTTP3'
> HTTP3
> ```
> `HTTP3` es el nombre exacto de la *feature* en la cuarta línea de `curl --version`, y significa literalmente "HTTP/3 support has been built-in" (bit `CURL_VERSION_HTTP3`, añadido en 7.66.0). Si no aparece, tus `--http3-only` fallarán **siempre** y creerás que ningún objetivo habla h3 — es el falso negativo más común del recon de h3. Sin compilar, la alternativa es el cliente de ejemplo de `nghttp3`/`ngtcp2` o la extensión de Burp (abajo).
> Fuente: [curl — HTTP/3 (docs oficiales)](https://curl.se/docs/http3.html), [curl manpage 8.24.1 §-V](https://curl.se/docs/manpage.html) y [`curl_version_info`](https://curl.se/libcurl/c/curl_version_info.html).

## Barrido de UDP 443

`nmap` no sirve aquí — <mark style="background: #FF5582A6;">no tiene ningún script NSE de QUIC ni sonda de servicio para UDP 443</mark> (verificado contra su índice de 619 scripts). Un `-sU -p443` te dirá `open|filtered` y nada más, porque un puerto QUIC no responde a un datagrama vacío: exige un `Initial` bien formado con el token ALPN correcto.

La sonda real es un intento de handshake. Sobre una lista de hosts:

```bash
# Barrido de h3 real sobre hosts ya enumerados (requiere curl con HTTP3)
while read -r h; do
  v=$(curl -sS -o /dev/null -m 5 -w '%{http_version}' --http3-only "https://$h/" 2>/dev/null)
  [ "$v" = "3" ] && echo "[h3] $h"
done < live-hosts.txt
```

# Paso 3 — Los endpoints h3-only, el premio real

Un host **h3-only** no responde por TCP 443. Para todo tu arsenal habitual —`httpx`, `nuclei`, Burp sin extensión, el escáner del cliente— <mark style="background: #FFB86CA6;">ese host simplemente **no existe**</mark>. Nunca ha sido escaneado. De ahí sale la superficie virgen.

Cómo aparecen en la práctica:

1. Un `Alt-Svc` que apunta a **otro host/puerto** (`h3="h3-edge.target.com:8443"`) cuyo TCP 443 está cerrado.
2. Un registro `HTTPS` con `alpn="h3"` **sin** `h2` en la lista.
3. Una entrada de `crt.sh` o de los [[01 - Infraestructura de Clave Pública (PKI)|CT logs]] para un hostname que no responde por TCP — comprobar siempre por h3 antes de descartarlo como muerto.

Para **testearlos con tu flujo normal**, el puente es el **HTTP/3 Adapter** de Burp: traduce el tráfico HTTP/1.1 o HTTP/2 de cualquier herramienta de Burp a HTTP/3 y revierte las respuestas. Tiene dos modos:

| Modo | Comportamiento |
| - | - |
| *Explicit HTTP/3 only* | Solo las peticiones con la cabecera `X-Http3: 1` salen por h3 |
| *Always HTTP/3 where possible* | Toda petición intenta h3 primero y cae a su protocolo original si falla |

```http
GET /admin HTTP/1.1
Host: h3-edge.target.com
X-Http3: 1
```

La opción *Show unsupported origins tab* lista los dominios cuyo handshake h3 falla — útil justamente en el modo "always", para saber qué quedó fuera. Y *Log exchange to output* muestra la petición original junto a la convertida, que es como verificas que no estás engañándote sobre lo que salió por el cable.

> [!info]+ Fuente
> [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey (PortSwigger), 23-sep-2026. Extensión en [github.com/t0xodile-swig/HTTP3-Adapter](https://github.com/t0xodile-swig/HTTP3-Adapter) y en el BApp Store.

# Paso 4 — Fingerprinting de la pila QUIC

Saber **qué** librería hay detrás decide qué pruebas tienen sentido: las vulnerabilidades de HTTP/3 son casi todas de **implementación**, no de especificación ([[03 - QPACK - Header Accordions y agotamiento de recursos|QPACK accordions]] afecta a unas pilas y no a otras).

- **`JA4Scan-QUIC`** (FoxIO) genera un fingerprint a partir de la respuesta QUIC del servidor y <mark style="background: #ADCCFFA6;">**distingue builds concretos**</mark>, no solo el producto. Es la familia `JA4+` aplicada a QUIC, hermana del `JARM` que ya usas para TLS.
- Señales más bastas pero gratis: la cabecera `Server` en la respuesta h3, las versiones de QUIC aceptadas (**v1** = `0x00000001` por RFC 9000, **v2** = `0x6b3343cf` por [RFC 9369 §3.1](https://www.rfc-editor.org/rfc/rfc9369#section-3.1)), los tokens de draft en `Alt-Svc` y los valores de `SETTINGS` que el servidor anuncia (`SETTINGS_QPACK_MAX_TABLE_CAPACITY` a 0 delata una pila con la tabla dinámica desactivada).
- Captura con **Wireshark** (filtro `quic` / `http3`) para leer `SETTINGS` y versiones. <mark style="background: #FFB8EBA6;">Para descifrar necesitas las claves</mark>: exporta `SSLKEYLOGFILE` desde el cliente igual que con TLS clásico.

```shell-session
$ SSLKEYLOGFILE=/tmp/quic.keys curl --http3-only https://target.htb/ -o /dev/null
# Wireshark → Preferences → Protocols → TLS → (Pre)-Master-Secret log filename → /tmp/quic.keys
```

# Checklist operativa

1. `grep -i alt-svc` sobre **todas** las respuestas que ya tienes de la fase de recon.
2. `dig HTTPS` sobre la lista de subdominios; apuntar `ipv4hint` y `ech`.
3. `curl --http3-only` (con un `curl` que **de verdad** tenga `HTTP3`) sobre los hosts vivos **y** sobre los que diste por muertos por TCP.
4. Marcar los h3-only y cargarlos en Burp con el HTTP/3 Adapter.
5. Fingerprintear la pila antes de elegir ataque.

<mark style="background: #FF5582A6;">El paso 3 sobre los hosts "muertos" es el que más devuelve</mark>: es donde aparecen los endpoints que nadie ha mirado.

## Fuentes

- [curl — HTTP/3](https://curl.se/docs/http3.html) y [manpage 8.24.1](https://curl.se/docs/manpage.html) — semántica exacta de `--http3`, `--http3-only`, `--alt-svc` y el eyeballing
- [HTTP/3 in Burp Suite](https://portswigger.net/research/http3-in-burp-suite) — Tom Stacey, PortSwigger (2026) — HTTP/3 Adapter y sus modos
- [It's Over 9000: Analyzing Early QUIC Deployments](https://dl.acm.org/doi/pdf/10.1145/3487552.3487826) — ACM IMC 2021 — cobertura comparada de `Alt-Svc` frente a registros `HTTPS`
- [RFC 7838 — Alt-Svc](https://www.rfc-editor.org/rfc/rfc7838) · [RFC 9460 — SVCB/HTTPS RR](https://www.rfc-editor.org/rfc/rfc9460)
