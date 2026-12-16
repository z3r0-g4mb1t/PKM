---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Construir la petición correctamente: -r, autenticación Bearer/NTLM, cuerpos JSON y GraphQL, OpenAPI, parámetros Base64 y cookies vivas"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Interpretación de la salida de SQLMap]]"
Nota siguiente: "[[03 - Tuning del ataque]]"
Area: "[[SQLMap.base|SQLMap]]"
---

<mark style="background: #FF5582A6;">La causa más frecuente de "sqlmap no encuentra nada" no es el WAF: es una petición mal construida</mark> — falta la cookie de sesión, falta el `Authorization`, el cuerpo JSON se aplanó mal, o el parámetro vulnerable va dentro de un valor Base64 que sqlmap está tratando como opaco. Antes de tocar `--level`, `--risk` o tampers, hay que garantizar que sqlmap reproduce **exactamente** la petición que tú ya viste funcionar a mano.

# El flujo profesional: `-r`

```shell-session
$ sqlmap -r req.txt --batch
```

El fichero contiene la petición HTTP cruda —línea de petición, cabeceras, cookies, cuerpo— tal como se copió del proxy (`Copy to file` en Burp, exportar la request en caido). <mark style="background: #ADCCFFA6;">Con `-r`, sqlmap testea automáticamente **todos** los sitios inyectables: query string, cuerpo, cookies y, según el `--level`, cabeceras</mark>.

El asterisco (`*`) no sirve para "marcar el parámetro" en el sentido habitual: sirve para **forzar un punto de inyección donde sqlmap no buscaría solo**, típicamente un segmento de la ruta o el interior de un valor estructurado:

```http
GET /api/v2/products/1*/reviews HTTP/1.1
Host: shop.example.com
Cookie: session=eyJhbGciOi...
```

Aquí el `1*` dice "inyecta en el segmento de la ruta". Es el caso clásico de las APIs REST con rutas tipo `/resource/{id}`, donde no hay query string que tocar.

> [!info]+
> Atajo diario: en las DevTools del navegador, botón derecho sobre la petición → `Copy as cURL`, y en la terminal se sustituye `curl` por `sqlmap`. sqlmap acepta `-H` igual que cURL y reconoce `--data-raw` como alias de `--data` precisamente para que ese copia-pega funcione (`lib/parse/cmdline.py` lo reescribe antes de parsear).

# Autenticación: más allá de la cookie

La tabla que falta en casi todo el material formativo. `--auth-type` admite seis valores, declarados en `AUTH_TYPE` (`lib/core/enums.py`):

| Tipo | Uso real |
| - | - |
| `basic` | Paneles internos, Tomcat Manager, routers |
| `digest` | Dispositivos embebidos, appliances antiguos |
| `bearer` | <mark style="background: #FFB86CA6;">APIs modernas: el caso más común en 2026</mark> |
| `ntlm` | Intranets Windows, SharePoint, IIS con autenticación integrada |
| `negotiate` | Kerberos/SPNEGO en entorno de dominio |
| `pki` | mTLS con certificado cliente, vía `--auth-file` (PEM) |

```shell-session
$ sqlmap -u "https://api.example.com/v1/orders?id=1" \
    --auth-type=bearer --auth-cred="eyJhbGciOiJIUzI1NiIs..." --batch
$ sqlmap -r req.txt --auth-type=ntlm --auth-cred='CORP\jsmith:Primavera2026!'
$ sqlmap -r req.txt --auth-type=pki --auth-file=cliente.pem
```

<mark style="background: #8000E1A6;">Un token Bearer caducado produce exactamente el mismo síntoma que una aplicación no vulnerable</mark>: respuestas idénticas, "parameter does not appear to be dynamic", cero hallazgos. Comprobar la sesión con una petición de control antes de empezar es obligatorio — y `--safe-url` (ver [[08 - Segundo orden y flujos multi-paso|flujos multi-paso]]) existe para refrescarla durante el escaneo.

# Cookies que se mueven

- `--cookie='PHPSESSID=ab45...'` fija cookies estáticas.
- `--cookie-del=';'` cambia el separador cuando el formato no es el estándar.
- `--drop-set-cookie` ignora los `Set-Cookie` de la respuesta: útil cuando la app rota la sesión en cada petición y eso rompe la comparación.
- <mark style="background: #ADCCFFA6;">`--live-cookies fichero.txt` relee las cookies de un fichero en cada petición</mark>, pensado para que un navegador real (o una extensión) vaya actualizándolo. Es la solución limpia a las sesiones de corta vida sin escribir código.

# Cuerpos estructurados: JSON, XML y GraphQL

sqlmap parsea cuerpos `JSON` y `XML` de forma "relajada" y ofrece testear cada valor hoja:

```http
POST /api/articles HTTP/1.1
Host: www.example.com
Content-Type: application/json

{"filter":{"title":"x","tags":["a","b"]},"page":1}
```

```shell-session
$ sqlmap -r req.txt --batch
[INFO] JSON data found in HTTP body. Do you want to process it? [Y/n/q] Y
```

<mark style="background: #FFB8EBA6;">Procesa el JSON anidado y los elementos de array sin que haya que aplanarlo</mark>. Para GraphQL existe además `--graphql`, que entiende la estructura `query`/`variables` en lugar de tratar el cuerpo como texto plano ([[11 - Módulos non-SQL de SQLMap]]).

# Parámetros codificados y acotados

Dos opciones que resuelven casos que a mano cuestan mucho:

| Opción | Problema que resuelve |
| - | - |
| `--base64="data,state"` | El parámetro lleva el valor **Base64**. sqlmap lo decodifica, inyecta dentro y lo vuelve a codificar en cada petición. `--base64-safe` usa el alfabeto URL-safe (`-_`) |
| `--param-filter=POST` | Testear solo los parámetros de un sitio concreto (`GET`, `POST`, `COOKIE`, `HEADER`) |
| `-p id` / `--skip=token` | Incluir o excluir parámetros por nombre |
| `--param-del=';'` | El separador de parámetros no es `&` |
| `--skip-urlencode` | El backend no espera el payload URL-encoded (frecuente en APIs que leen el cuerpo crudo) |
| `--skip-static` | No perder peticiones en parámetros que no parecen dinámicos |

> [!example]+ Parámetro firmado: `--eval`
> Muchas APIs envían un `sig=md5(id+secreto)` que invalida cualquier payload. `--eval` ejecuta Python **antes de cada petición**, con los parámetros disponibles como variables:
> ```shell-session
> $ sqlmap -u "http://host/api?id=1&sig=c4ca..." \
>     --eval="import hashlib; sig=hashlib.md5(id.encode()+b'SECRETO').hexdigest()" -p id
> ```
> Es la vía para atacar endpoints con firma, nonce o contador incremental sin escribir un cliente propio. Lo mismo vale para HMAC, timestamps y checksums.

# OpenAPI: de la especificación al escaneo

Novedad poco conocida de la rama 1.10: sqlmap deriva objetivos de una especificación **OpenAPI/Swagger**.

```shell-session
$ sqlmap --openapi=https://api.example.com/openapi.json \
    --openapi-tags=orders,users --auth-type=bearer --auth-cred="$TOKEN" --batch
```

<mark style="background: #FF5582A6;">Esto convierte el fichero que el propio equipo de desarrollo publica en el mapa de ataque</mark>: cada operación documentada se traduce en una petición con sus parámetros, y `--openapi-tags` acota a los grupos interesantes. En un assessment de API con documentación disponible, ahorra toda la fase de inventario manual. `--openapi-base` cubre el caso de una spec sin `servers` declarado.

# Método, protocolo y depuración

```shell-session
$ sqlmap -r req.txt --method=PUT --http2
$ sqlmap -r req.txt --proxy=http://127.0.0.1:8080 -v 3
$ sqlmap -r req.txt --har=traffic.har
```

- `--method` fuerza el verbo (hay APIs que solo aceptan `PUT`/`PATCH` en el endpoint vulnerable, y a veces un verbo distinto esquiva reglas de WAF escritas solo para `POST`).
- `--http2` habilita HTTP/2 (experimental), requisito de la técnica `--timeless` ([[03 - Tuning del ataque]]).
- `--random-agent` es prácticamente obligatorio: por defecto el `User-Agent` incluye la cadena `sqlmap/<versión>`, que cualquier WAF bloquea de inmediato.

> [!important]+
> La combinación de depuración que resuelve el 90 % de los atascos: <mark style="background: #FFB86CA6;">`--proxy` hacia Burp + `-v 3`</mark>. Ves el payload exacto en consola y la petición completa en el proxy, puedes repetirla a mano en Repeater y comparar con lo que tú enviabas cuando sí funcionaba. Casi siempre la diferencia es una cabecera, un encoding o un token.

Con la petición correcta, el control siguiente es **cuánto** prueba sqlmap y **dónde**: [[03 - Tuning del ataque]].

> [!info]+ Fuentes
> - Tipos de autenticación: `class AUTH_TYPE` en `lib/core/enums.py`; opciones de petición y sus textos de ayuda: `lib/parse/cmdline.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
> - Alias de compatibilidad con cURL (`--data-raw`, `--auth-creds`, `--drop-cookie`): reescritura en `lib/parse/cmdline.py`.
