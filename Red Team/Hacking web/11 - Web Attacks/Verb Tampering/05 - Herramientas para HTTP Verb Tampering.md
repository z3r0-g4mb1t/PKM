---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Verb-Tampering
  - Tipo/Arsenal
Descripción: "Automatizar la prueba de todos los métodos y cabeceras de override contra muchos endpoints, con los flags que de verdad funcionan"
Fecha de actualización: 2026-12-11
Nota previa: "[[04 - Detección, evasión y prevención de Verb Tampering]]"
Nota siguiente: "[[06 - Introducción a IDOR]]"
Area: "[[Verb Tampering.base|Verb Tampering]]"
---
El vector es conceptualmente simple, así que el valor de las herramientas no está en la sofisticación sino en la **escala**: probar nueve métodos y cuatro cabeceras de override contra cien endpoints es 1300 peticiones que nadie hace a mano, y <mark style="background: #ADCCFFA6;">el hallazgo suele estar en el endpoint que no se te habría ocurrido probar</mark>.

# curl: las pruebas puntuales

```shell-session
# Enumerar métodos aceptados en un recurso
$ curl -i -s -X OPTIONS http://target/admin/ | grep -i '^allow:'

# Disparar la acción con HEAD  (ojo: -I, no -X HEAD)
$ curl -I -s -o /dev/null -w "%{http_code}\n" http://target/admin/reset.php

# Mover el payload a la query string manteniendo el método
$ curl -i -s -G "http://target/index.php" --data-urlencode "filename=x; id"

# Probar una cabecera de override
$ curl -i -s -X POST -H "X-HTTP-Method-Override: DELETE" http://target/api/user/42
```

> [!warning]+ `-X HEAD` es la errata que más tiempo cuesta
> <mark style="background: #FF5582A6;">`curl -X HEAD` se queda colgado hasta el timeout</mark>. El motivo: `curl` envía el método pero sigue esperando un cuerpo del tamaño que anuncia `Content-Length`, y en un `HEAD` ese cuerpo nunca llega. La forma correcta es `-I` / `--head`, que le dice a `curl` que no espere cuerpo. El mismo problema no aparece con `-X PUT` o `-X DELETE`, solo con `HEAD`.
>
> Y el detalle complementario: `-G` convierte los `--data` en query string **sin** cambiar a `GET` si ya forzaste otro método con `-X`, lo que permite probar "payload en la query con método `PUT`".

El `-w "%{http_code}"` con `-o /dev/null` es el patrón que conviene memorizar: devuelve una sola línea por petición, lo que hace que un bucle sea legible.

```shell-session
$ for M in GET POST HEAD PUT DELETE PATCH OPTIONS TRACE FOOBAR; do
    printf "%-8s %s\n" "$M" "$(curl -s -o /dev/null -w '%{http_code} %{size_download}' -X "$M" http://target/admin/reset.php)"
  done
```

Comparar **código y tamaño** a la vez evita el falso positivo clásico: un `200` con el mismo tamaño que el `401` suele ser la misma página de error servida con otro estado.

# Burp Suite y Caido

- <mark style="background: #ADCCFFA6;">**Change Request Method**</mark> (clic derecho en Proxy o Repeater): convierte `GET`↔`POST` **reubicando los parámetros** entre query string y cuerpo. Es el primer movimiento manual, y lo que lo hace valioso es justo esa reubicación: ejecuta el bypass de la [[03 - Bypass de filtros de seguridad|nota 03]] en un clic.
- **Intruder con el marcador en el verbo**: `§GET§ /admin/reset.php HTTP/1.1`. Carga una lista de métodos como payload y ordena los resultados por estado y longitud. Es la forma más rápida de barrer un endpoint.
- **Intruder sobre la cabecera de override**: `X-HTTP-Method-Override: §PUT§`, con *Cluster bomb* si quieres cruzar nombre de cabecera × verbo.
- **Match and replace** en el Proxy: añade `X-HTTP-Method-Override: GET` a todo el tráfico y navega la aplicación normalmente. <mark style="background: #FFB86CA6;">Si algo se rompe o cambia de comportamiento, el back-end respeta la cabecera</mark> — un descubrimiento pasivo, sin lanzar una sola petición extra.

Ese último truco es el que más rinde y el que menos se usa: convierte el navegado normal en una prueba de la primitiva.

# ffuf: el método como posición de fuzzing

`ffuf` acepta la keyword `FUZZ` **también en el método**, algo que la mayoría desconoce:

```shell-session
# Barrer métodos contra un endpoint protegido
$ ffuf -w methods.txt -X FUZZ -u http://target/admin/reset.php -mc all -fc 401,403

# Barrer endpoints con un método fijo que ya sabes que funciona
$ ffuf -w rutas.txt -X HEAD -u http://target/FUZZ -mc 200 -ac
```

| Flag | Para qué |
| - | - |
| `-X FUZZ` | Pone la keyword en el verbo |
| `-mc all` | No filtra por código: los quieres ver todos antes de decidir |
| `-fc 401,403` | Filtra los "denegado": <mark style="background: #FF5582A6;">lo que quede es candidato</mark> |
| `-ac` | Calibración automática: descarta la respuesta genérica de error |
| `-H "X-HTTP-Method-Override: FUZZ"` | La keyword en la cabecera de override |
| `-mode clusterbomb -w m.txt:M -w h.txt:H` | Cruzar dos listas (verbo × cabecera) |

Contenido de `methods.txt`. <mark style="background: #FFB8EBA6;">Incluye verbos inventados (`FOOBAR`) y en minúscula a propósito</mark>: los primeros revelan servidores que tratan un método desconocido como `GET`, y los segundos, filtros que comparan la cadena sin normalizar la caja.

```text
GET
POST
HEAD
PUT
DELETE
PATCH
OPTIONS
TRACE
CONNECT
FOOBAR
get
head
```

<mark style="background: #FF5582A6;">`-ac` es el flag que marca la diferencia en un objetivo real</mark>: sin él, una aplicación que responde `200` con una página de error a todo te deja cien falsos positivos.

# Barridos masivos

```shell-session
# httpx: qué responde cada host a cada método, en masa
$ httpx -l urls.txt -x GET,POST,HEAD,PUT,DELETE,OPTIONS -status-code -content-length

# nuclei: plantillas de misconfiguración por método
$ nuclei -l urls.txt -tags http,misconfig,method -rl 50

# nmap: enumeración y prueba de métodos peligrosos
$ nmap -p 80,443 --script http-methods --script-args http-methods.url-path='/admin/' target
```

<mark style="background: #FFB8EBA6;">El `-rl 50` de `nuclei` no es decorativo</mark>: sin límite de tasa, un barrido de métodos contra un programa de bug bounty es la forma más rápida de ganarse un baneo de IP, y el vector no justifica el ruido.

| Herramienta | Qué aporta de verdad | Límite |
| - | - | - |
| `httpx` | `-x` prueba varios métodos por host en una pasada; ideal para triar miles de subdominios | No confirma el **efecto**, solo el código |
| `nuclei` | Plantillas mantenidas de misconfiguración, y puedes escribir la tuya comparando el código de `HEAD` contra el de `GET` | No encuentra la incoherencia de parámetros de la nota 03 |
| `nmap --script http-methods` | Reporta `Allow` y marca los métodos potencialmente peligrosos | Se fía de `Allow`, que puede mentir |
| `Nikto` | Rápido para un primer barrido de métodos habilitados | Muy ruidoso; firma conocida por cualquier WAF |
| OWASP ZAP | Alternativa libre con spider y reglas de método | Menos control que Intruder sobre el verbo |

> [!warning]+ Lo que ninguna herramienta encuentra
> <mark style="background: #FF5582A6;">Ninguna de estas detecta el vector de la [[03 - Bypass de filtros de seguridad|nota 03]]</mark> —filtro sobre una fuente, sink sobre otra—, porque requiere entender qué hace el endpoint y comparar el resultado de dos fuentes del mismo parámetro. Es trabajo manual, y es donde está el hallazgo que se paga. Las herramientas resuelven el bypass de autorización por verbo, que es la mitad fácil.

> [!important]+ Flujo de referencia
> 1. `httpx -x` para triar en masa qué hosts responden a métodos inusuales.
> 2. Identificar endpoints con `401`/`403` o con un filtro que bloquea.
> 3. `ffuf -X FUZZ -ac` sobre esos endpoints, más la batería de cabeceras de override.
> 4. **Match and replace** en el proxy con `X-HTTP-Method-Override` y navegar la aplicación a mano.
> 5. Confirmar el **efecto** con `curl`/Repeater y un oráculo observable, no el código de estado.
> 6. Documentar la petición exacta y su consecuencia — sin consecuencia, [[01 - Introducción a HTTP Verb Tampering|no hay informe]].

Con esto se cierra Verb Tampering. El siguiente sub-tema es [[06 - Introducción a IDOR|IDOR]], la clase más rentable de las tres.

> [!info]+ Fuentes de referencia
> - [ffuf wiki](https://github.com/ffuf/ffuf/wiki) — uso de `FUZZ` en método y cabeceras, y calibración con `-ac`.
> - [curl — `--head`](https://curl.se/docs/manpage.html#-I) y [`--get`](https://curl.se/docs/manpage.html#-G)
> - [Nuclei](https://github.com/projectdiscovery/nuclei) · [nuclei-templates](https://github.com/projectdiscovery/nuclei-templates) · [httpx](https://github.com/projectdiscovery/httpx)
> - [Nmap — `http-methods` NSE](https://nmap.org/nsedoc/scripts/http-methods.html)
> - [PortSwigger — Burp Intruder](https://portswigger.net/burp/documentation/desktop/tools/intruder)
