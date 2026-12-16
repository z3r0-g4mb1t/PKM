---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Deteccion
Descripción: "El bypass automático de WAF de la rama 1.10, los 85 tamper scripts, la neutralización de huella de navegador y el control de rate limiting adaptativo"
Fecha de actualización: 2026-12-14
Nota previa: "[[05 - Enumeración de bases de datos con SQLMap]]"
Nota siguiente: "[[07 - Tamper scripts a medida]]"
Area: "[[SQLMap.base|SQLMap]]"
---

En 2026 lo raro es un objetivo **sin** protección. Aquí es donde más se separa el operador del script-kiddie, y donde sqlmap ha cambiado más en los últimos años: ya no es solo "una lista de tampers", sino un subsistema que **identifica el WAF, neutraliza la huella del cliente y prueba contramedidas midiendo si la inyección sobrevive**.

# Cómo detecta sqlmap el WAF

Al arrancar envía un payload deliberadamente malicioso a un parámetro **inexistente** (`?<aleatorio> <vector de prueba>`). Si la respuesta cambia drásticamente —un `406`, un `403`, una página de bloqueo—, hay algo filtrando. Para identificar *cuál*, usa la base de firmas de [`identYwaf`](https://github.com/stamparm/identYwaf), incluida en `thirdparty/identywaf/`.

> [!warning]+
> Gotcha no documentado y con consecuencias: <mark style="background: #FF5582A6;">la comprobación de WAF se salta por completo si usas `--string`, `--not-string`, `--regexp`, `--offline`, `--dummy` o `--skip-waf`</mark> (`checkWaf()` en `lib/controller/checks.py` sale antes). Es decir: si anclas el oráculo a mano —que es lo recomendable para evitar falsos positivos— pierdes la identificación del WAF y el bypass automático. Son decisiones que hay que tomar a la vez, no por separado.

# El bypass automático (rama 1.10)

Detectado el WAF, sqlmap pregunta:

```text
[CRITICAL] heuristics detected that the target is protected by some kind of WAF/IPS
are you sure that you want to continue with further target testing? [Y/n] Y
do you want sqlmap to try to automatically bypass the WAF/IPS during the run
(e.g. by using a non-scanner User-Agent and tamper script(s))? [Y/n] Y
[INFO] using a random (non-scanner) User-Agent and browser-like headers to bypass the WAF/IPS
```

<mark style="background: #ADCCFFA6;">Solo se ofrece si **no** has pasado `--tamper`</mark> (si ya has elegido tú, sqlmap no interfiere), y la respuesta queda cacheada en la sesión para las siguientes ejecuciones. Con `--batch` se acepta por defecto.

El mecanismo tiene dos mitades, y la primera es la más interesante:

## 1. Neutralización de huella

No basta con cambiar el `User-Agent`. Los valores por defecto de sqlmap (`Accept: */*`, **sin** `Accept-Language`) son por sí mismos una firma de scanner en la que los WAF conductuales se apoyan. `neutralizeFingerprint()` aplica un UA real del repertorio interno **más** cabeceras de navegador:

```http
User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ...
Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8
Accept-Language: en-US,en;q=0.5
```

<mark style="background: #8000E1A6;">La lección general trasciende a sqlmap: lo que te delata no es un campo, es la *coherencia* del conjunto</mark>. Un UA de Chrome sin `Accept-Language` es más sospechoso que un UA honesto.

## 2. Prueba empírica de tampers

sqlmap decodifica las firmas de identYwaf —que están empaquetadas como palabras de 16 bits donde el bit bajo marca si ese vector de provocación fue bloqueado— para saber **qué construcciones bloquea de verdad el WAF identificado**, y con eso ordena los candidatos. La lista, declarada en `WAF_BYPASS_TAMPERS` (`lib/core/settings.py`), va de la sustitución estructural al camuflaje:

```text
castprefix · mid2leftright · odbcbrace · equaltolike · between · greatest
charencode · randomcase · space2comment · versionedkeywords · space2hash
```

Para cada candidato, sqlmap **relanza la detección booleana completa** y adopta el primero que restaura una inyección confirmada. <mark style="background: #FFB86CA6;">Esa re-ejecución *es* la validación</mark>: un tamper incompatible con el motor produce SQL inválido y simplemente falla la prueba, así que no hace falta filtrar por DBMS de antemano. Si el objetivo empieza a tirar peticiones, abandona tras el tercer intento.

```text
[INFO] trying to bypass the WAF/IPS with tamper script 'between'
[INFO] bypassed the WAF/IPS by using tamper script 'between' (with a non-scanner User-Agent)
[INFO] the same result can be reproduced manually with switch '--random-agent' and tamper script 'between'
```

Esa última línea es oro para el informe: te da la reproducción mínima.

# Los 85 tamper scripts

`--list-tampers` los enumera con su descripción. Son **85** ficheros en `tamper/`. Los que de verdad se usan, agrupados por lo que atacan:

| Ataca | Tampers |
| - | - |
| **Espacios** | `space2comment` (`/**/`), `space2hash`, `space2randomblank`, `space2plus`, `space2dash` |
| **Operadores** | `between` (`>` → `NOT BETWEEN 0 AND #`), `equaltolike`, `greatest`, `symboliclogical` (`AND`→`&&`) |
| **Firmas por mayúsculas** | `randomcase`, `lowercase`, `uppercase` |
| **Comentarios versionados MySQL** | `versionedkeywords`, `versionedmorekeywords`, `halfversionedmorekeywords`, `modsecurityversioned`, `modsecurityzeroversioned` |
| **Codificación** | `charencode`, `charunicodeencode`, `base64encode`, `hex2char`, `chardoubleencode` |
| **Funciones alternativas** | `mid2leftright`, `substring2leftright`, `concat2concatws`, `commalesslimit`, `commalessmid` |
| **Específicos de WAF/stack** | `luanginx`, `luanginxmore` (nginx+Lua), `odbcbrace` (ODBC `{fn ...}`), `castprefix`, `dollarquote` (PostgreSQL), `xforwardedfor` |

```shell-session
$ sqlmap -r req.txt --tamper=between,randomcase,space2comment --random-agent
```

## Orden y prioridad: el detalle que rompe combos

Cada tamper declara `__priority__` (de `LOWEST=-100` a `HIGHEST=100`). <mark style="background: #FFB8EBA6;">El orden de aplicación importa porque las transformaciones se encadenan sobre el mismo payload</mark>: codificar antes de sustituir espacios no produce lo mismo que al revés. Si los listas en orden ascendente de prioridad, sqlmap lo detecta y pregunta:

```text
it appears that you might have mixed the order of tamper scripts.
Do you want to auto resolve this? [Y/n/q]
```

Aceptar los reordena de mayor a menor prioridad, que es casi siempre lo correcto. `between` es `HIGHEST`, `space2comment` es `LOW`: por eso el combo clásico se escribe en ese orden.

# Rate limiting: el control adaptativo

Otra incorporación reciente, invisible en la documentación clásica. sqlmap implementa un control **AIMD** (incremento aditivo / decremento multiplicativo) sobre el ritmo de peticiones:

| Constante (`lib/core/settings.py`) | Valor | Papel |
| - | - | - |
| `TOO_MANY_REQUESTS_HTTP_CODE` | 429 | Código que dispara el control |
| `RATE_LIMIT_INITIAL_DELAY` | 0,1 s | Retardo inicial autoimpuesto |
| `RATE_LIMIT_DELAY_DECAY` | 0,95 | Factor de relajación por respuesta normal |
| `RATE_LIMIT_MAX_DELAY` | 60 s | Techo del retardo y del backoff |
| `RATE_LIMIT_MAX_RETRIES` | 8 | Reintentos exponenciales de una petición limitada |

Honra la cabecera `Retry-After` cuando existe y, si no, duplica el backoff en cada reintento. Además reconoce **rate limiting "blando"** —páginas de "slow down" servidas con código 200, 403 o 503— mediante la expresión `RATE_LIMIT_PAGE_REGEX`, que casa variantes como `too many requests`, `unusual traffic` o `requests limit exceeded`.

<mark style="background: #FF5582A6;">Esto importa porque el rate limiting blando es la trampa clásica</mark>: el WAF devuelve 200 con una página de cortesía, sqlmap la compara como si fuera contenido legítimo y la detección se envenena. Reconocerla evita horas de datos basura.

Control manual cuando el automático no basta:

```shell-session
$ sqlmap -r req.txt --delay=2 --threads=1 --randomize=nonce
$ sqlmap -r req.txt --abort-code=403 --retry-on="blocked|captcha"
$ sqlmap -r req.txt --ignore-code=401
```

`--abort-code` corta la ejecución al recibir un código concreto (evita seguir machacando un objetivo que ya te baneó); `--retry-on` reintenta cuando el **contenido** casa una expresión, que es la forma de tratar bloqueos que devuelven 200.

# Tokens, nonces y valores calculados

| Mecanismo | Opciones |
| - | - |
| Token anti-CSRF | `--csrf-token=nombre`, `--csrf-url=<página de la que extraerlo>`, `--csrf-method`, `--csrf-data`, `--csrf-retries` |
| Valor que debe cambiar | `--randomize=param` |
| Valor calculado (firma, HMAC) | `--eval="import hashlib; sig=..."` |
| Cookies de vida corta | `--live-cookies=fichero.txt` |

<mark style="background: #FFB86CA6;">El conjunto `--csrf-*` completo es lo que permite atacar formularios modernos</mark>: `--csrf-url` visita otra página para obtener el token fresco, `--csrf-method`/`--csrf-data` controlan cómo se pide, y `--csrf-retries` cuántas veces se reintenta si la extracción falla. Si un parámetro se llama `csrf`, `xsrf` o `token`, sqlmap ofrece gestionarlo solo.

# Otros vectores de evasión

- **`--chunked`**: envía el cuerpo `POST` con `Transfer-Encoding: chunked`, partiendo las keywords entre trozos para que la firma no las vea completas. Muy eficaz contra WAF que no reensamblan.
- **`--hpp`**: *HTTP Parameter Pollution* — reparte el payload entre varios valores del mismo parámetro (`?id=1&id=UNION&id=SELECT`), que plataformas como ASP/ASP.NET reconcatenan. Ver [[00 - Introducción a HTTP Parameter Pollution|HPP]].
- **`--skip-urlencode`**, `--base64`: cambian la representación del payload en el transporte.
- **`--proxy-file=lista.txt`** + `--proxy-freq=N`: rota proxies cada N peticiones; `--tor` + `--tor-type` + `--check-tor` para Tor (SOCKS5 por defecto).

> [!danger]+
> Rotar IPs ayuda contra el *blacklisting*, pero en bug bounty **puede violar las reglas del programa**: muchos exigen un `User-Agent` identificable o testear desde una IP declarada, precisamente para distinguirte de un atacante real. Lee el *scope* antes de usar `--tor` o `--proxy-file`. Lo mismo vale para el UA de navegador del bypass automático: es evasión legítima en un red team, y potencialmente una infracción en un programa de recompensas.

> [!important]+
> **Realidad 2026**: contra un WAF cloud bien configurado (Cloudflare, AWS WAF, Akamai, ModSecurity + OWASP CRS en paranoia alta), <mark style="background: #FF5582A6;">ningún combo genérico de tampers pasa de forma fiable</mark>. Lo que funciona es: (1) encontrar el bypass **a mano** en Repeater, entendiendo qué regla salta; (2) escribir un [[07 - Tamper scripts a medida|tamper a medida]] que implemente exactamente esa transformación; (3) bajar el ritmo (`--delay`, `--threads=1`) para no caer por volumen. La metodología manual de evasión está en [[02 - Evasión de filtros y WAF a fondo]] y [[05 - Bypass de caracteres comunes]].

Cuando ningún tamper del catálogo sirve, se escribe uno: [[07 - Tamper scripts a medida]].

> [!info]+ Fuentes
> - Bypass automático: `lib/utils/wafbypass.py` (`neutralizeFingerprint()`, `candidateTampers()`, `identYwafBlockedVectors()`), `_autoWafBypass()` en `lib/controller/controller.py` y el diálogo en `lib/controller/checks.py`. Constantes `WAF_BYPASS_TAMPERS`, `WAF_BYPASS_HTTP_HEADERS` y las de rate limiting en `lib/core/settings.py`. Carga y prioridad de tampers en `lib/core/option.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
> - Firmas de WAF: [identYwaf](https://github.com/stamparm/identYwaf) (incluido en `thirdparty/`).
