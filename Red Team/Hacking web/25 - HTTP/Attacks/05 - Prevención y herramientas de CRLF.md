---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/CRLF
  - Tipo/Defensa
Descripción: "El arsenal CRLF con el estado real de cada herramienta (una está abandonada) y la prevención por contexto a nivel de código"
Fecha de actualización: 2026-12-18
Nota previa: "[[04 - SMTP Header Injection]]"
Nota siguiente: "[[06 - Introducción a HTTP Request Smuggling]]"
Area: "[[HTTP Attacks.base|HTTP Attacks]]"
---

Cierre del bloque CRLF: cómo **automatizar la detección** y cómo **prevenir** cada variante a nivel de código.

# Arsenal

| Herramienta | Estado | Para qué |
| - | - | - |
| [`crlfuzz`](https://github.com/dwisiswant0/crlfuzz) | Activo (v1.4.0) | <mark style="background: #ADCCFFA6;">El fuzzer de referencia hoy</mark>. Go, rápido, encaja en pipeline |
| [`CRLFsuite`](https://github.com/Nefcore/CRLFsuite) | <mark style="background: #FF5582A6;">**Abandonado**</mark> | El de HTB. Ver aviso abajo |
| [`crlf-powered-desync-scanner`](https://github.com/t0xodile/crlf-powered-desync-scanner) | Activo (2026) | Extensión de Burp para el **desync** por CRLF, no el CRLF clásico |
| [`crlf-desyncs`](https://github.com/turtlesec-software/crlf-desyncs) | Activo (2026) | Plantillas `nuclei` del mismo trabajo |
| **Burp Scanner** | — | Comprobación *HTTP Request Header Injection* (añadida en 2026) |
| **Hackvertor** | Activo | Codifica la región inyectada (`<@urlencode_all>`) sin errores manuales |
| `gau` / `waybackurls` + `gf` | Activo | Recolectar URLs con parámetros candidatos |

> [!danger]+ CRLFsuite ya no se mantiene
> Su propio README lo dice: <mark style="background: #FF5582A6;">*"The project is no more managed by developers."*</mark> Sigue instalándose (`pip3 install crlfsuite`) y sigue funcionando, pero no recibe payloads nuevos ni arreglos. Dos consecuencias prácticas: no conoce ninguna de las técnicas de 2026, y su detección de WAF está congelada en el estado del arte de hace años.
>
> Además, su README **no documenta ni un solo flag** — las funciones que enumera (URL única, lista, stdin, concurrencia, WAF detection, salida JSON, cabeceras múltiples, reanudación con `CTRL^C`, escáner heurístico) existen pero sin referencia de CLI publicada; hay que sacar los nombres de `crlfsuite --help` o de su wiki. <mark style="background: #FFB8EBA6;">Si ves un comando de CRLFsuite con flags en una guía, verifícalo contra tu instalación antes de confiar en él</mark>.
>
> Y un detalle de procedencia a tener en cuenta: la URL `Nefcore/CRLFsuite` sirve un repositorio cuyo propietario aparece como `Raghavd3v/CRLFsuite`. Confirma el repo canónico antes de citarlo en un informe.

## `crlfuzz`, que sí está documentado

```shell-session
# Instalación
$ GO111MODULE=on go install github.com/dwisiswant0/crlfuzz/cmd/crlfuzz@latest

# Una URL
$ crlfuzz -u "http://target/?redirect=test"

# Una lista, salida a fichero
$ crlfuzz -l urls.txt -o results.txt

# Pipeline completo de bug bounty (stdin: ni -u ni -l)
$ subfinder -d target.com -silent | httpx -silent | crlfuzz

# POST con cuerpo, cabeceras propias y proxy a Burp
$ crlfuzz -u "http://target/" -X POST -d "data=body" \
      -H "Cookie: sess=abc" -H "User-Agent: Mozilla/5.0" \
      -x http://127.0.0.1:8080

# Concurrencia alta sobre una lista grande, modo silencioso
$ crlfuzz -l urls.txt -c 50 -s | tee vuln-urls.txt
```

| Flag | Qué hace |
| - | - |
| `-u, --url` | Una sola URL |
| `-l, --list` | Fuzzear las URLs de un fichero |
| `-X, --method` | Verbo (por defecto `GET`) |
| `-d, --data` | Cuerpo de la petición (para `POST`, `DELETE`, `PATCH`…) |
| `-H, --header` | Cabecera propia. **Repetible** |
| `-x, --proxy` | Proxy. Admite prefijo `protocol://` para otros protocolos |
| `-c, --concurrent` | Nivel de concurrencia (**por defecto 25**) |
| `-o, --output` | Fichero de resultados |
| `-s, --silent` / `-v, --verbose` | Modo silencioso / verboso |

<mark style="background: #FFB8EBA6;">Sin `-u` ni `-l`, lee de **stdin**</mark> — que es como se usa en la práctica, encadenado detrás de `httpx` o `gau`. También se puede importar como librería Go (`pkg/crlfuzz`, con `GenerateURL()` y `Scan()`) si quieres montar algo a medida.

> [!warning]+ Un error que se propaga por las guías
> El README de crlfuzz dice que para actualizar *"you can use `-u` flag with go get command"*. <mark style="background: #FF5582A6;">Ese `-u` es de `go get`, no de crlfuzz</mark>. Varias guías lo han copiado como si fuera un flag de actualización de la herramienta. No lo es.

## Para el desync, no estas herramientas

Un matiz que decide dónde inviertes el tiempo: `crlfuzz` y `CRLFsuite` buscan **reflejo** del CRLF en la respuesta que tú recibes. <mark style="background: #FF5582A6;">El vector de alto impacto de 2026 no se refleja</mark>: la inyección ocurre en la petición que el proxy manda upstream, y se detecta por **código de estado**, no por reflejo. Para eso están el `crlf-powered-desync-scanner`, las plantillas `crlf-desyncs` y las skills de Burp AT — ver [[20 - CRLF-Powered Desync - de header injection a desync]].

```shell-session
# Triage masivo con las plantillas de la investigación de 2026
$ nuclei -t crlf-desyncs/ -l urls.txt

# Y el CRLF clásico, en el mismo barrido
$ nuclei -tags crlf -l urls.txt
```

> [!info]+ Los payloads que generan las herramientas, y por qué
> El patrón típico: `...%0d%0aX-XSS-Protection%3a0%0d%0aContent-Type:text/html%0d%0a%0d%0a<script>...`. <mark style="background: #ADCCFFA6;">Inyecta `X-XSS-Protection: 0` y un `Content-Type: text/html`</mark> para asegurar que la respuesta partida se interpreta como HTML y no la bloquea ningún filtro heredado. Es la plantilla estándar de CRLF→XSS: forzar el `Content-Type`, desactivar protecciones y meter el cuerpo tras el `%0d%0a%0d%0a`.

# Prevención por contexto

**Log Injection** — usar el logging del servidor; si es custom, **codificar** el input antes de escribirlo. Mejor aún, **logging estructurado** (JSON), donde el input es un valor y no sintaxis:

```php
// VULNERABLE
$log = "Request from $ip ($ua): " . $_POST['msg'];
// SEGURO
$log = "Request from $ip (" . urlencode($ua) . "): " . urlencode($_POST['msg']);
// MEJOR: estructurado — el CRLF deja de tener significado sintáctico
error_log(json_encode(['ip' => $ip, 'ua' => $ua, 'msg' => $_POST['msg']]));
```

**Response Splitting** — usar funciones de alto nivel para cabeceras y cookies. En PHP, `header()` <mark style="background: #FFB8EBA6;">rechaza CRLF desde la 5.1.2</mark>. Solo versiones anteriores son vulnerables por esa vía — si te topas con una en un engagement, <mark style="background: #FF5582A6;">merece la pena probar response splitting</mark>.

**SMTP Header Injection** — no meter input del usuario en cabeceras SMTP salvo necesidad; si hace falta, usar librerías (**PHPMailer**, **Symfony Mailer**) que separan cabeceras de valores en vez de concatenar, y validar el formato del email rechazando cualquier `\r` o `\n`.

```php
// VULNERABLE: $_POST['email'] va crudo al header From
$headers = "From: " . $_POST['email'] . "\r\n";
// SEGURO: la librería construye la cabecera y rechaza los caracteres de control
$mail->setFrom($_POST['email']);   // PHPMailer lanza excepción si hay CRLF
```

**El vector de 2026, que es de infraestructura, no de código** — y por eso ninguna de las medidas anteriores lo cubre:

```nginx
# VULNERABLE: nginx decodifica $uri al interpolarlo
location / { proxy_pass http://backend$uri; }
# TAMBIÉN vulnerable
location / { return 302 https://example.com$uri; }
```

<mark style="background: #FF5582A6;">La corrección es no usar `$uri` ni `$document_uri` dentro de `proxy_pass` ni de `return`</mark> (y no crear variables de regex cuyo patrón no excluya el espacio en blanco). Aplica igual a **OpenResty** y **Tengine**.

> [!success]+ La regla transversal
> <mark style="background: #FF5582A6;">Todo dato controlable por el usuario que acabe donde `\r\n` tiene significado (cabecera HTTP/SMTP, log, protocolo, **plantilla de configuración**) debe codificarse o rechazarse.</mark> Siempre preferir APIs de alto nivel que traten el input como **valor**, no como sintaxis. Es la misma filosofía que en [[00 - Introducción a XSS|XSS]] (separar datos de código) aplicada al nivel de protocolo.

Con esto cierra el bloque CRLF. El siguiente, [[06 - Introducción a HTTP Request Smuggling|HTTP Request Smuggling]], lleva la inyección de `\r\n` a su forma más peligrosa: desincronizar dos servidores enteros.

> [!important]+ El bloque CRLF no termina aquí
> La investigación de 2026 **reclasificó** la inyección de cabeceras de severidad baja a crítica: un `%0d%0a` en el path de un Nginx con `proxy_pass http://backend$uri;` es un desync completo, entregable desde un navegador, con recompensas de hasta **$20.000**. <mark style="background: #FF5582A6;">Si lees este bloque buscando impacto real, ve directo a [[20 - CRLF-Powered Desync - de header injection a desync]]</mark>. Las ofuscaciones para saltarse los filtros que aquí se recomiendan están catalogadas en [[23 - Evasión de WAF y filtros en ataques HTTP]].

## Referencias

- [crlfuzz](https://github.com/dwisiswant0/crlfuzz) — flags y ejemplos de su README (v1.4.0)
- [CRLFsuite](https://github.com/Nefcore/CRLFsuite) — el aviso de abandono es de su propio README
- [crlf-powered-desync-scanner](https://github.com/t0xodile/crlf-powered-desync-scanner) · [crlf-desyncs](https://github.com/turtlesec-software/crlf-desyncs)
- [PHP `header()` — HTTP response splitting fix (5.1.2)](https://www.php.net/manual/en/function.header.php)
