---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "Una ruta descubierta que devuelve 403 o 401 existe: las técnicas de bypass intentan alcanzar su contenido explotando que proxy y backend no coinciden al normalizar"
Fecha de actualización: 2026-12-17
Nota previa: "[[30 - Wordlists a medida]]"
Nota siguiente: "[[32 - Recon visual a escala]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

El [[17 - Fuzzing de directorios y archivos|content discovery]] devuelve, además de `200`, un montón de `403 Forbidden` y `401 Unauthorized`. <mark style="background: #FF5582A6;">Un `403`/`401` confirma que la ruta **existe**</mark> —el servidor la conoce y decide no servírtela—. El bypass intenta alcanzar su contenido de todos modos. No es relleno de recon: un panel de administración al que llegas por un `403` saltado es un hallazgo de **broken access control** reportable por sí mismo.

# Por qué funciona (el modelo mental)

Casi ningún bypass es "magia": explota que <mark style="background: #ADCCFFA6;">en la petición intervienen **varias capas** —CDN, reverse proxy, WAF, servidor de aplicación— que **no coinciden** al interpretar la ruta o al confiar en ciertas cabeceras</mark>. El proxy aplica la regla "deniega `/admin`" sobre la cadena literal `/admin`, pero el backend normaliza `/admin/.`, `/admin%2f` o `/ADMIN` a `/admin` **después** de que el proxy ya decidió dejar pasar. <mark style="background: #8000E1A6;">Entender el porqué te dice si el bypass es un bug real</mark> (una *path confusion* entre proxy y backend lo es) o solo un artefacto.

# Técnicas de `403` por familia

## Normalización y variantes de ruta

El servidor que deniega `/admin` puede servir una variante que normaliza a lo mismo:

```http
GET /admin/        HTTP/1.1      # barra final
GET /admin/.       HTTP/1.1      # /./
GET /admin//       HTTP/1.1      # doble barra
GET /./admin       HTTP/1.1
GET /admin%2f      HTTP/1.1      # barra codificada
GET /admin..;/     HTTP/1.1      # ;-trick (Tomcat/Java)
GET /%2e/admin     HTTP/1.1      # %2e = .
GET /ADMIN         HTTP/1.1      # mayúsculas
GET /%61dmin       HTTP/1.1      # URL-encode de un carácter
GET /admin%00      HTTP/1.1      # null byte / %20 / %09 / #
GET /admin.json    HTTP/1.1      # extensión que cambia el handler
```

También **doble codificación** (`%252e` → `%2e` → `.`) y caracteres `unicode`/*overlong* para burlar filtros que solo casan ASCII exacto.

## Cabeceras de sobrescritura de ruta

Algunos servidores de aplicación respetan cabeceras que **reescriben** la ruta efectiva. Pides una ruta permitida y nombras la prohibida en la cabecera:

```http
GET /anything HTTP/1.1
Host: target.com
X-Original-URL: /admin
X-Rewrite-URL: /admin
```

<mark style="background: #FFB8EBA6;">Clásico en IIS y en Symfony/apps antiguas</mark>: el proxy ve `/anything` (permitido) y la app sirve `/admin`.

## Cabeceras de IP/confianza

Cuando la restricción es "solo desde la red interna", el ACL confía en cabeceras de IP de cliente que tú controlas:

```http
X-Forwarded-For: 127.0.0.1
X-Forwarded-Host: localhost
X-Real-IP: 127.0.0.1
X-Client-IP: 127.0.0.1
X-Originating-IP: 127.0.0.1
```

<mark style="background: #FFB86CA6;">Un ACL que permite `localhost`/rangos internos y confía en `X-Forwarded-For` cae con un `127.0.0.1` inyectado</mark>.

## Verbo HTTP y versión

- **Verbo**: si la regla solo bloquea `GET`, prueba `POST`, `HEAD`, `OPTIONS`, `PUT` o un verbo arbitrario; y `X-HTTP-Method-Override: GET`. Esto se solapa con el *verb tampering* de [[00 - Introducción a los Web Attacks|Web Attacks]].
- **Versión/Host**: `HTTP/1.0` sin cabecera `Host`, o manipular `Host`, a veces esquiva reglas atadas a una versión o a un vhost.

# `401 Unauthorized`: otra cosa

El `401` no es un "prohibido" a saltar por normalización, sino un "falta autenticación". Las vías son distintas: credenciales por defecto (`admin:admin`), `basic-auth` débil (fuerza bruta controlada), o reutilizar un token/JWT/cookie que ya tengas ([[00 - Introducción a la autenticación|mecanismos de autenticación]]). Ojo: a veces un servidor devuelve `401` donde debería `403` y alguna variante de ruta lo convierte en `200` igualmente — pruébalo.

# Automatización

No pruebes las decenas de variantes a mano:

- <mark style="background: #ADCCFFA6;">`nomore403`</mark> (devploit, `v2.0.1` de oct-2026): lanza en paralelo una treintena de técnicas seleccionables con `-k` —`path-normalization`, `headers`, `forwarded-trust`, `method-override`, `hop-by-hop`, `double-encoding`, `unicode`, `absolute-uri`, `raw-desync`, `http-parser`…— y **puntúa** los resultados. <mark style="background: #FFB86CA6;">Antes de atacar auto-calibra contra rutas inexistentes</mark> para aprender el error por defecto del objetivo, que es lo que evita el falso positivo del "`200` que era la página de login" del aviso de abajo. Se endurece con `--strict-calibrate` y se desactiva con `--no-calibrate`.
- `byp4xx`, `bypass-403`, `4-ZERO-3`: alternativas con el mismo enfoque.
- En Burp, la extensión **`403 Bypasser`**.

```shell-session
$ nomore403 -u https://target.com/admin
```

> [!warning]+ Un `200` no siempre es un bypass
> <mark style="background: #FF5582A6;">Verifica que el `200` devuelve el **contenido real** de la ruta protegida</mark>, no una página genérica, un *redirect* al login o la página de bloqueo del WAF con código `200`. Compara tamaño, palabras y contenido contra una ruta que sepas válida ([[22 - Validación de hallazgos]]). Muchos "bypasses" cantados son falsos positivos de este tipo.

> [!danger]+ OPSEC: el patrón 403→200 es ruidoso
> Barrer todas las variantes genera una ráfaga de `403` seguida de un `200` sobre una ruta sensible — un patrón trivial de alertar para un SOC. Hazlo **dirigido** sobre las rutas que de verdad importan, no como barrido masivo sobre cada `403` del content discovery.

> [!info]+ Fuentes
> - [HTTP 401/403 Authorization Bypasses — HackTricks](https://hacktricks.wiki/en/pentesting-web/403-and-401-bypasses.html) (catálogo de referencia)
> - [nomore403](https://github.com/devploit/nomore403) · [PortSwigger — Access control](https://portswigger.net/web-security/access-control)

Reaccionar a cada `403` a mano no escala cuando tienes cientos de hosts. Antes de eso conviene triar visualmente qué hosts merecen atención: [[32 - Recon visual a escala]].

> [!info]+ La misma clase, vista desde la autenticación
> Esta nota cataloga las **técnicas**. El *porqué* —que proxy y backend interpretan distinto la misma petición— y los CVE recientes que lo demuestran con su causa raíz (`CVE-2025-29927` de Next.js, `CVE-2026-76835` de OAuth2 Proxy, `CVE-2026-104099` de Fabio) están en [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta]]. Cuando el `403` que saltas protegía un recurso **autenticado**, el hallazgo se reporta como bypass de autenticación, no como broken access control de recon.
