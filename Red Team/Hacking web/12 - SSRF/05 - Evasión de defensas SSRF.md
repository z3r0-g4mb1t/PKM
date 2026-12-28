---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSRF
  - Tipo/Defensa
Descripción: "En producción, una SSRF choca con defensas: *allowlists* de dominios, *denylists* de IPs internas y protecciones del endpoint de metadatos"
Fecha de actualización: 2026-12-28
Nota previa: "[[04 - Blind SSRF]]"
Nota siguiente: "[[06 - De la SSRF al compromiso de la cuenta cloud]]"
Area: "[[SSRF.base|SSRF]]"
---
En producción, una SSRF choca con defensas: *allowlists* de dominios, *denylists* de IPs internas y protecciones del endpoint de metadatos. <mark style="background: #ADCCFFA6;">Casi todas validan **un string** (la URL o el host) y no la **IP final** a la que se conecta</mark> — y esa brecha entre lo que se valida y lo que se pide es la que explotamos. Esta nota recoge la evasión moderna.

# Representaciones alternativas de la IP

Un filtro que bloquea `127.0.0.1` o `169.254.169.254` por *string* cae ante las muchas formas de escribir la misma IP:

| Forma | `127.0.0.1` | `169.254.169.254` |
| - | - | - |
| Decimal entero | `2130706433` | `2852039166` |
| Hexadecimal | `0x7f000001` | `0xa9fea9fe` |
| Octal | `0177.0.0.1` | `0251.0376.0251.0376` |
| Formato corto | `127.1` | — |
| IPv6 mapeada | `[::ffff:127.0.0.1]` | `[::ffff:a9fe:a9fe]` |
| IPv6 loopback | `[::1]` | — |
| "Todo-cero" | `0.0.0.0` | — |

<mark style="background: #FFB86CA6;">`0.0.0.0` resuelve a localhost en muchos stacks</mark>, y todo el rango `127.0.0.0/8` (`127.0.0.2`, `127.1.1.1`…) apunta al *loopback*. Combina formatos (decimal con octal, etc.) contra parsers que normalizan de forma inconsistente.

# Trucos de DNS

- **Dominios que resuelven a IP interna**: servicios como `nip.io` y `sslip.io` mapean `<ip>.nip.io` → esa IP. `169.254.169.254.nip.io` pasa un filtro que solo veta IPs literales pero resuelve a la metadata.
- **DNS rebinding**: <mark style="background: #FF5582A6;">la defensa valida el host, resuelve una IP benigna, y al hacer la petición real **re-resuelve** a la IP interna</mark>. Con un dominio propio de TTL bajo (o `0`), el primer lookup (validación) devuelve una IP pública y el segundo (petición) la interna. Es el bypass que rompe los allowlists que no fijan la IP resuelta. Tiene sub-tema propio: [[00 - Introducción a DNS Rebinding|DNS Rebinding]] desarrolla el TOCTOU del DNS, el [[02 - DNS Rebinding para bypass de filtros SSRF|montaje contra un filtro SSRF]] y el [[04 - Herramientas, detección y prevención de DNS Rebinding|estado real de las herramientas]] —incluido por qué Singularity ya no funciona contra Chrome ni Firefox actuales.
- **Resolver propio**: un servidor DNS que controlamos para servir la respuesta que convenga en cada momento.

# Confusión de parser de URL

El clásico de [Orange Tsai — *A New Era of SSRF* (Black Hat 2017)](https://www.blackhat.com/docs/us-17/thursday/us-17-Tsai-A-New-Era-Of-SSRF-Exploiting-URL-Parser-In-Trending-Programming-Languages.pdf): <mark style="background: #8000E1A6;">el parser que **valida** la URL y el de la **librería HTTP** que la pide interpretan distinto la misma cadena</mark>. Payloads que explotan esa discrepancia:

```
http://expected.com@attacker.com/        # userinfo: el validador ve expected.com, cURL va a attacker.com
http://attacker.com#expected.com/         # fragmento
http://attacker.com?expected.com/         # query
http://expected.com%2f@attacker.com/      # encoding ambiguo
http://attacker.com\@expected.com/        # backslash (algunos lo tratan como /)
http://169.254.169.254%00.expected.com/   # byte nulo / espacios
```

A esto se suman el **doble URL-encoding** y la **inyección CRLF** (`%0d%0a`) para partir cabeceras o inyectar peticiones. Encontrar la variante que cuela contra un parser concreto se fuzzea con [`recollapse`](https://github.com/0xacb/recollapse), que genera mutaciones sistemáticas de una URL base.

# Bypass por redirección

Si la app valida la URL inicial pero **sigue las redirecciones**, alojamos un endpoint propio que responde `302 Location: http://169.254.169.254/...`. La validación ve nuestro dominio benigno; la librería sigue el redirect hasta la IP interna. Defensa: re-validar tras cada salto o no seguir redirects ([[07 - Prevención de SSRF|prevención]]).

# Cloud metadata: el reto de `IMDSv2`

El endpoint `169.254.169.254` es el premio, pero AWS lo endureció:

- **IMDSv1** (legado, aún frecuente): un simple `GET` devuelve los datos. Ruta de oro: `/latest/meta-data/iam/security-credentials/` (lista los roles) → `/<rol>` (credenciales IAM temporales). También jugoso: `/latest/user-data` (suele llevar secrets y scripts de *bootstrap*).
- **IMDSv2**: exige obtener un token con un `PUT` y enviarlo en una cabecera:

```shell-session
$ TOKEN=$(curl -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
$ curl "http://169.254.169.254/latest/meta-data/iam/security-credentials/" -H "X-aws-ec2-metadata-token: $TOKEN"
```

<mark style="background: #FFB86CA6;">Una SSRF que solo emite `GET` sin cabeceras personalizadas **no puede** con IMDSv2</mark> —ahí está su valor defensivo—. Se sortea solo si: (a) la SSRF controla método y cabeceras (vía `gopher://` construyendo el `PUT`, o una **inyección de cabeceras** en el cliente HTTP —p. ej. cadenas *prototype pollution* + CRLF en Axios; condicionado al stack, no trivial en Node.js estándar—), o (b) **`IMDSv1` sigue habilitado** (ambos coexisten, y muchas instancias antiguas lo mantienen → un `GET` simple basta). <mark style="background: #FFB8EBA6;">En contenedores</mark>: AWS documenta que *"a hop limit of `1` can cause issues"* y que las AMI con `imds-support` en `v2.0` *"set `HttpPutResponseHopLimit: 2`"*; el salto extra del contenedor es lo que bloquea o habilita el acceso, así que un entorno con hop limit `2`+ **re-habilita** el ataque desde un contenedor comprometido. <mark style="background: #FFB8EBA6;">El valor por defecto no aparece en esa página de AWS</mark>: compruébalo en el objetivo con `aws ec2 describe-instances` en vez de asumirlo. Otros proveedores:

- **GCP**: la ruta es `/computeMetadata/v1/` y la cabecera `Metadata-Flavor: Google` es obligatoria — *"If you don't provide this header, the metadata server denies your request."* <mark style="background: #FFB8EBA6;">Verificado el 2026-12-22: la documentación actual **no menciona ningún endpoint `v1beta1` ni ninguna ruta alcanzable sin cabecera**</mark>, y la cabecera legacy `X-Google-Metadata-Request` está marcada como *"deprecated"*. Así que un `GET` simple no llega: hace falta inyección de cabecera (gopher/CRLF). **Pero** la propia documentación da tres hosts y no uno: `metadata.google.internal` (el recomendado), `169.254.169.254`, y <mark style="background: #FF5582A6;">`metadata.goog`</mark> — más la forma IPv6 `[fd20:ce::254]` en VMs IPv6-only. Un filtro que vete los dos primeros deja pasar los otros dos.
- **Azure**: `http://169.254.169.254/metadata/instance?api-version=...` con `Metadata: true`, y **la `api-version` es obligatoria** (*"specifying the API version in the HTTP request is mandatory"*).
- **Otros proveedores cambian la IP**: Alibaba Cloud usa `100.100.100.200` y Oracle Cloud *Classic* `192.0.0.192` (el OCI moderno usa `169.254.169.254/opc/v2/instance/` con `Authorization: Bearer Oracle`) —si el filtro solo veta la IP estándar, las alternativas pasan—.

> [!danger]+ La defensa que mata la SSRF a través de un proxy: `X-Forwarded-For`
> <mark style="background: #FF5582A6;">Azure **y** GCP rechazan cualquier petición que lleve la cabecera `X-Forwarded-For`.</mark> Azure lo dice en dos frases verbatim —*"Must **not** contain an `X-Forwarded-For` header"* y *"Any request that doesn't meet **both** of these requirements are rejected by the service"*— y añade que *"IMDS is **not** intended to be used behind a proxy and doing so is unsupported"*. La documentación de GCP recoge la misma regla: *"Any requests that contain the header `X-Forwarded-For` are automatically rejected."*
>
> Consecuencia operativa que casi nadie anota: <mark style="background: #8000E1A6;">si tu primitiva de SSRF pasa por un proxy, un balanceador o un CDN que añade `X-Forwarded-For`, el endpoint de metadatos de Azure y GCP es inalcanzable</mark> por mucho que resuelvas la IP y la cabecera de autenticación. No es que el payload esté mal: es que el salto intermedio lo invalida. Antes de dar por cerrada esa vía, comprueba si la petición sale con XFF (un Collaborator como destino te lo dice en una petición).
>
> AWS no documenta esta restricción; su equivalente de propósito es el *hop limit*.

# Bypass de WAF y esquema

Cuando un WAF filtra `http://` o palabras clave: cambiar a `https://`, alterar el *case*, URL-encoding, o caer a otros esquemas (`file://`, `gopher://`, `dict://`) si el cliente los soporta. La misma lógica de [[12 - Evasión de WAF y restricciones del servidor|evasión de WAF de File Inclusion]] aplica.

> [!warning]+ La evasión no crea la vulnerabilidad
> Estas técnicas sortean **filtros**; si el servidor no hace la petición o no hay destino interno alcanzable, no hay nada que evadir. Y el rate-limiting aplica: mide el ritmo.

> [!example]+ Proyecto del catálogo
> Elegir el bypass de una lista fija es lo que falla contra un filtro concreto: el [[10 - Cazador de SSRF moderno]] razona primero sobre la primitiva que controlas —método, cabeceras, esquema— y de ahí deriva tanto el bypass como el objetivo de metadata cloud.

> [!info]+ Fuentes
> - [Orange Tsai — A New Era of SSRF (BH 2017)](https://www.blackhat.com/docs/us-17/thursday/us-17-Tsai-A-New-Era-Of-SSRF-Exploiting-URL-Parser-In-Trending-Programming-Languages.pdf) · [PortSwigger — SSRF filter bypass](https://portswigger.net/web-security/ssrf)
> - [PayloadsAllTheThings — SSRF (bypass)](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/Server%20Side%20Request%20Forgery) · [HackTricks — SSRF URL formats](https://book.hacktricks.xyz/pentesting-web/ssrf-server-side-request-forgery/url-format-bypass)
> - [AWS — IMDSv2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-service.html) · [recollapse](https://github.com/0xacb/recollapse) · [Singularity of Origin](https://github.com/nccgroup/singularity)

Vista la evasión, el reverso defensivo —cómo se cierra de verdad una SSRF— es la [[07 - Prevención de SSRF]].
