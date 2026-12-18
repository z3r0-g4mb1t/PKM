---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Request-Smuggling
  - Tipo/Defensa
Descripción: "El arsenal del smuggling explicado de verdad - incluido qué es h2c y cómo se usa h2csmuggler - y la prevención que de verdad funciona"
Fecha de actualización: 2026-12-18
Nota previa: "[[11 - Explotación de Request Smuggling]]"
Nota siguiente: "[[13 - Introducción a HTTP2]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

Cierre del bloque de smuggling clásico. El criterio de esta nota: **ninguna herramienta se menciona sin explicar qué hace y cómo se invoca**.

| Herramienta | Tipo | Qué resuelve de verdad |
| - | - | - |
| **HTTP Request Smuggler** | Extensión Burp | El escáner estándar + *convert to chunked*, que te ahorra la aritmética hex |
| [`smuggler.py`](https://github.com/defparam/smuggler) | CLI Python | Barrido masivo de mutaciones TE/CL sobre listas de hosts — flags en [[08 - TE.TE]] |
| **Turbo Intruder** | Extensión Burp | El bucle de ataque y el timing fino — script en [[11 - Explotación de Request Smuggling]] |
| [`h2csmuggler`](https://github.com/BishopFox/h2csmuggler) | CLI Python | Una clase **distinta** de smuggling: el túnel h2c. Ver abajo |
| **Burp Scanner** | — | Lo detecta de serie; útil como red de seguridad, no como método |

# HTTP Request Smuggler

Se instala desde el **BApp Store** (o cargando `http-request-smuggler-all.jar`). Sus tres funciones, y cuándo usar cada una:

**`Convert to chunked`** — convierte un cuerpo normal a chunked calculando los tamaños en hex por ti. <mark style="background: #FF5582A6;">Es la razón para tenerla instalada aunque nunca uses su escáner</mark>: elimina de golpe el error número uno del bloque (contar mal en hexadecimal).

```http
Content-Length: 28
Transfer-Encoding: chunked

11
param1=HelloWorld
0

```

**`Launch smuggle probe`** (clic derecho sobre una petición) — la detección. Es **por timing**, así que no contamina el socket de nadie, y es lo primero que se lanza. Según su documentación cubre:

- Detección por **discrepancia de parser** (basada en causa raíz, no en firmas).
- **CL.TE** y **TE.CL** de HTTP/1.1, con confirmación por timeout.
- **Smuggling de HTTP/2**, incluidos *tunnelling* e **inyección de cabeceras** en el downgrade.
- **Client-side desync**.
- **Header smuggling** y eliminación de cabeceras.
- **Manipulación del estado de conexión** y **pause-based desync**.
- <mark style="background: #ADCCFFA6;">**Reducción de falsos positivos** mediante varias técnicas de validación</mark> — la diferencia principal frente a `smuggler.py`.
- Desde 2026, detección de **contaminación de peticiones** ([[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]]).

El progreso aparece como *"Completed 1 of 1"* en **Extender → Extensions → HTTP Request Smuggler**. En Burp **Pro** los hallazgos se reportan como *scan issues* con la petición adjunta; en **Community** hay que copiar la petición de la pestaña de salida al Repeater a mano.

**`Launch smuggle attack`** (aparece en peticiones que ya usan chunked) — abre **Turbo Intruder** con un script donde editas la variable `prefix`. Para analizar el resultado, ver [[11 - Explotación de Request Smuggling]]: se mira la **longitud** de respuesta, no el código.

> [!info]+ Las mutaciones que prueba
> Su `DOCUMENT.md` las lista por nombre, y es útil conocerlas porque los informes de la herramienta las citan: `spacefix1`, `nbsp`, `tabwrap`, `unipace`, `CL-plus`, `CL-minus`, `CL-dec`, `CL-pad`, `CL-commaPrefix`, `CL-commaSuffix`, `CL-error`, `CL-expect`, `CL-expect:obs`, `accentTE`, `accentCH`, `qencode`, `quoted`, `connection`, `options`, `doublewrapped`, `bodysplit`, `multiCase`, `linewrapped1`, `badsetupCR`, `badsetupLF`, `0dspam`, más las familias `h2colon`/`h2scheme`/`h2space`/`h2path`/`h2method`/`h2prefix` y los prefijos `prefix1:*` / `suffix1:*`. Si un informe dice `CL-expect:obs`, está hablando del vector de [[18 - Desync a nivel de conexión - 0.CL, CL.0 y el doble desync|*HTTP/1.1 Must Die*]].
>
> La extensión es **solo GUI**: no tiene CLI. Para automatizar en pipeline, `smuggler.py` o plantillas de `nuclei`.

# h2c smuggling: qué es y por qué es otra cosa

`h2csmuggler` aparece en todas las listas de herramientas de smuggling y casi nunca se explica. <mark style="background: #FF5582A6;">No es una variante de CL.TE: es un ataque distinto, y confundirlos lleva a usarlo mal</mark>.

## El mecanismo

**h2c** es *HTTP/2 cleartext*: HTTP/2 **sin TLS**. HTTP/1.1 permite pedir un cambio de protocolo sobre una conexión existente con el mecanismo de `Upgrade`:

```http
GET / HTTP/1.1
Host: target.htb
Upgrade: h2c
Connection: Upgrade, HTTP2-Settings
HTTP2-Settings: <base64>
```

Si el servidor acepta, responde `101 Switching Protocols` y, a partir de ahí, <mark style="background: #ADCCFFA6;">la conexión deja de ser HTTP/1.1 y pasa a ser un flujo HTTP/2 multiplexado</mark>.

El problema aparece cuando hay un proxy en medio que **reenvía** las cabeceras `Upgrade` y `Connection` del usuario sin filtrarlas. Entonces:

1. El proxy aplica sus reglas de acceso a **la petición HTTP/1.1 inicial** (la del `Upgrade`), que es inocua.
2. El upgrade se negocia con el back-end **a través** del proxy.
3. A partir del `101`, el proxy se limita a **pasar bytes** por un túnel que ya no inspecciona.
4. Por ese túnel mandas las peticiones que quieras, multiplexadas, <mark style="background: #FFB86CA6;">y ninguna pasa por las reglas del borde</mark>.

La propia documentación de BishopFox lo resume como colar tráfico *"past insecure edge-server proxy_pass configurations"*, y avisa de un matiz importante: **un túnel h2c por sí solo no es una vulnerabilidad**. Su ejemplo es un balanceador que solo termina TLS y no tiene ningún control que saltarse. <mark style="background: #FF5582A6;">El hallazgo es el túnel **más** un control que se evade</mark>: una ruta bloqueada, una allow-list de IP, autenticación en el borde.

> [!info]+ Conexión con el RFC 9931
> Este mecanismo —datos enviados a través de una transición de protocolo— es justo el territorio que el IETF acabó normando en **marzo de 2026** con el [RFC 9931](https://www.rfc-editor.org/rfc/rfc9931) (ver [[06 - Introducción a HTTP Request Smuggling]]). Aquel RFC ataca la variante *optimista* (mandar datos antes de que el upgrade se confirme); h2c smuggling ataca la variante *aceptada*. La mitigación de ambas es la misma idea: <mark style="background: #8000E1A6;">no reenviar cabeceras `Upgrade`/`Connection` del usuario</mark>.

## Cómo se usa

Instalación: `pip3 install h2` (la única dependencia es `hyper-h2`).

```shell-session
# 1) ¿Es este proxy susceptible? Un único test
$ ./h2csmuggler.py -x https://www.example.com/api/ --test

# 2) Barrido sobre una lista de endpoints candidatos
$ ./h2csmuggler.py --scan-list urls.txt --threads 5 2>errors.txt 1>results.txt

# 3) Explotación: alcanzar el back-end saltándose el borde
$ ./h2csmuggler.py -x https://edgeserver -X POST \
    -d '{"user":128457 "role": "admin"}' \
    -H "Content-Type: application/json" \
    -H "X-SYSTEM-USER: true" \
    http://backend/api/internal/user/permissions

# 4) Fuerza bruta de rutas por el túnel (aprovecha la multiplexación de HTTP/2)
$ ./h2csmuggler.py -x https://edgeserver -i dirs.txt http://localhost/

# 5) El caso que más duele: SSRF al metadata de la nube
$ ./h2csmuggler.py -x https://edgeserver -X PUT \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" \
    http://169.254.169.254/latest/api/token
```

> [!warning]+ La sintaxis que todo el mundo escribe mal
> <mark style="background: #FF5582A6;">`-x` es el **borde que quieres saltarte**; la URL **posicional** es el destino al que quieres llegar **por detrás**</mark>. Son hosts distintos. Un `-x https://target.htb/ https://target.htb/admin` (mismo host en ambos) no tiene sentido: el objetivo del posicional es la vista *interna* (`http://backend/…`, `http://localhost/…`, `http://169.254.169.254/…`).

| Flag | Qué hace |
| - | - |
| `-x, --proxy` | El proxy/borde a evadir |
| *(posicional)* | La URL destino, tal como la ve el back-end |
| `--test` / `-t` | Probar un solo proxy |
| `--scan-list` | Fichero de URLs a barrer en busca de endpoints susceptibles |
| `--threads` | Hilos (solo con `--scan-list`). El README avisa de ir con cuidado contra un solo servidor |
| `-X, --request` | Verbo de la petición smuggled |
| `-d, --data` | Cuerpo de la petición smuggled |
| `-H, --header` | Cabecera de la petición smuggled (repetible) |
| `-i, --wordlist` | Lista de rutas a forzar por el túnel |
| `--upgrade-only` | Quita `HTTP2-Settings` de la cabecera `Connection` saliente |
| `-m, --max-time` | Timeout de socket en segundos (float, por defecto 10) |

> [!important]+ Interpretar la salida sin engañarte
> Tres avisos del propio README que evitan falsos positivos:
> - <mark style="background: #FFB8EBA6;">La **primera** respuesta es la del upgrade HTTP/1.1</mark>; las siguientes vienen del túnel. No confundas una con otra.
> - **Algunos servidores devuelven `101` sin soportar HTTP/2 de verdad**. Un `101` no es prueba de nada por sí solo.
> - Contra objetivos **HTTPS** los positivos suelen ser reales; contra **HTTP** plano hay falsos positivos cuando el proxy contesta el upgrade él mismo.
>
> Hay también una comprobación para Burp en `extensions/BurpExtension/h2cSmugglingCheck.py` dentro del propio repositorio.

**Remediación**, en una línea: *no reenviar cabeceras `Upgrade` ni `Connection` suministradas por el usuario*.

# Prevención

<mark style="background: #FF5582A6;">Prevenir smuggling es difícil porque el bug vive en el **software y la configuración**, no en la aplicación</mark>. El orden de eficacia real, de más a menos:

### 1 · HTTP/2 (o superior) extremo a extremo

> [!success]+ Por qué es la única defensa de fondo
> El smuggling nace de la **ambigüedad de longitud** de HTTP/1.1 (`CL` vs `TE`). [[13 - Introducción a HTTP2|HTTP/2]] <mark style="background: #ADCCFFA6;">lleva la longitud en su **framing binario**: no hay dos formas de declararla, así que no hay discrepancia posible</mark>. <mark style="background: #8000E1A6;">Si **toda** la cadena habla HTTP/2, esta familia entera desaparece</mark>.
>
> El matiz que mucha gente pasa por alto: **lo que importa es el tramo del borde al origen**, no el del cliente al borde. Un sitio que negocia HTTP/2 o incluso HTTP/3 contigo y luego reescribe a HTTP/1.1 hacia el back-end conserva **todos** los desyncs y además añade la superficie del downgrade ([[14 - HTTP2 Downgrading]]).

### 2 · Allow-list de métodos, en los dos escalones

La recomendación de [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator|HTTP Terminator]] cuando el HTTP/1.1 upstream es inevitable, y la que más vectores desactiva de golpe:

- Una allow-list de **métodos permitidos**, aplicada en el front-end **y** en el back-end. Las dos, no una: si solo la aplica el borde, el desync la salta.
- Una allow-list **separada** de métodos que pueden llevar **cuerpo**: `POST` y quizá `PUT`/`PATCH`. <mark style="background: #FF5582A6;">`GET`, `HEAD` y `OPTIONS` **nunca**</mark>.

### 3 · Cerrar la conexión ante cualquier ambigüedad

El [RFC 9112 §6.1](https://www.rfc-editor.org/rfc/rfc9112#section-6.1) ya lo exige: ante una petición con `CL` y `TE`, el servidor *"MUST close the connection after responding"*. Generalizado: **cualquier** error de parseo debe cerrar el socket, no solo devolver un `400`. Sin socket vivo no hay víctima que contaminar.

### 4 · Rechazar, no normalizar

Un front-end que recibe algo ambiguo y lo "arregla" antes de reenviarlo **crea** la discrepancia. Lo correcto es responder `400`. Y el [RFC 9112 §6.3](https://www.rfc-editor.org/rfc/rfc9112#section-6.3) es explícito para intermediarios: *"An intermediary that chooses to forward the message MUST first remove the received Content-Length field"*.

### 5 · Lo demás

- **Mantener actualizado todo el camino** (CDN, WAF, proxy, servidor). Necesario, pero cada vez menos suficiente: los vectores de 2026 son de **configuración**, no de versión.
- **No reenviar `Upgrade`/`Connection`** del usuario (cierra h2c smuggling).
- **Revisar el `nginx.conf`**: nada de `$uri` ni `$document_uri` dentro de `proxy_pass` o `return` ([[20 - CRLF-Powered Desync - de header injection a desync]]).
- **Parchear los bugs client-side** aunque parezcan inexplotables: el smuggling los weaponiza.

Con esto cierra el bloque de Request Smuggling clásico (HTTP/1.1). El siguiente lleva el ataque a [[13 - Introducción a HTTP2|HTTP/2]] y su downgrade.

## Referencias

- [HTTP Request Smuggler](https://github.com/PortSwigger/http-request-smuggler) — funciones y mutaciones de su README y `DOCUMENT.md`
- [BishopFox/h2csmuggler](https://github.com/BishopFox/h2csmuggler) — mecanismo, flags y ejemplos de su README
- [defparam/smuggler](https://github.com/defparam/smuggler) · [Turbo Intruder](https://github.com/portswigger/turbo-intruder)
- [RFC 9112 §6](https://www.rfc-editor.org/rfc/rfc9112#section-6) · [RFC 9931](https://www.rfc-editor.org/rfc/rfc9931)
- [PortSwigger — Preventing request smuggling](https://portswigger.net/web-security/request-smuggling#how-to-prevent-http-request-smuggling-vulnerabilities)
