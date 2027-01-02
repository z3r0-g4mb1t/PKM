---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - CSRF
  - Tipo/Deteccion
Descripción: "Un CSRF exitoso parece una petición legítima: qué señales quedan realmente, en qué campo de qué log, y qué huella deja cada fase del ataque"
Fecha de actualización: 2026-12-17
Nota previa: "[[09 - Fetch Metadata y el diseño anti-CSRF de 2026]]"
Nota siguiente: "[[11 - Herramientas para CSRF y CORS]]"
Area: "[[CSRF.base|CSRF]]"
---

> [!important]+ La asimetría que define este tema
> <mark style="background: #FF5582A6;">Un CSRF **exitoso** es, en el log del servidor, indistinguible de una acción legítima</mark>: viene del navegador de la víctima, con su IP, su `User-Agent`, su cookie de sesión y —si el ataque funcionó— un token válido. No hay payload que buscar ni carácter raro que alertar.
>
> La consecuencia práctica es doble. Para el defensor: la detección en el momento del ataque es casi imposible, así que la inversión va en **prevención** y en detectar la **fase de pruebas**. Para el operador: lo ruidoso no es el exploit, es todo lo que haces antes de lanzarlo.

Esa es la diferencia estructural con la [[16 - Detección y telemetría de NoSQLi|NoSQLi]] o la [[01 - Detección de SQL Injection|SQLi]], donde el payload viaja en la petición y basta una firma.

# Dónde se ve: los puntos de observación

## 1 · El `Referer` y el `Origin` del log de acceso

El rastro más directo, y el que casi nadie registra. Un CSRF que funciona deja una petición de cambio de estado cuyo `Referer` apunta a **un dominio que no es el tuyo**:

```text
10.0.0.5 - - [17/Dec/2026:10:14:22] "POST /account/email HTTP/1.1" 302 0
   "https://premios-gratis.htb/claim.html" "Mozilla/5.0 ..."
                ↑ Referer: ni es el sitio ni está vacío
```

<mark style="background: #ADCCFFA6;">La configuración por defecto de la mayoría de servidores web no registra `Origin` ni `Referer`</mark>. Añadirlos al formato de log es la medida de detección más barata que existe:

```nginx
# nginx
log_format csrf '$remote_addr "$request" $status '
                'ref="$http_referer" origin="$http_origin" sfs="$http_sec_fetch_site"';
```

```apache
# Apache
LogFormat "%h \"%r\" %>s ref=\"%{Referer}i\" origin=\"%{Origin}i\" sfs=\"%{Sec-Fetch-Site}i\"" csrf
```

Con eso, la regla de detección es una línea: **método no seguro + `Sec-Fetch-Site: cross-site`**. Cero falsos positivos en una aplicación que no tiene integraciones cross-site legítimas.

> [!warning]+ El `Referer` falta más de lo que crees
> <mark style="background: #FFB8EBA6;">`Referrer-Policy: no-referrer` o `strict-origin-when-cross-origin` recortan o eliminan la cabecera</mark>, y es la política que trae por defecto media web moderna. Un `Referer` ausente **no** es evidencia de nada; `Sec-Fetch-Site` sí, porque ninguna política de referrer lo afecta. De ahí que la telemetría útil en 2026 sea la de Fetch Metadata y no la del `Referer`.

## 2 · Los fallos de validación de token

Si la aplicación usa tokens, cada rechazo es una línea de log. <mark style="background: #FFB86CA6;">Lo valioso no es el rechazo aislado sino su **tasa**</mark>: un pico de `CSRF token mismatch` sobre un mismo endpoint y desde IPs distintas es el único indicador fiable de que alguien está probando.

| Framework | Qué registra | Dónde |
| - | - | - |
| Django | `Forbidden (CSRF token missing or incorrect)` | `django.security.csrf` |
| Rails | `ActionController::InvalidAuthenticityToken` | Log de excepciones |
| Laravel | `TokenMismatchException` → HTTP 419 | `laravel.log` |
| Spring Security | `InvalidCsrfTokenException` / `MissingCsrfTokenException` | Log de la aplicación |
| Express (`csurf` y sucesores) | `EBADCSRFTOKEN` | Handler de errores |

El `419` de Laravel es especialmente cómodo de alertar porque es un código exclusivo de este fallo.

## 3 · Los indicadores de la fase de pruebas

Es aquí donde el atacante sí hace ruido, porque probar un CSRF implica **enviar peticiones que no son las que envía la aplicación**:

| Señal | Qué la produce |
| - | - |
| `OPTIONS` preflight inesperados | Probar `fetch` con cabeceras no-simples o `Content-Type: application/json` |
| El mismo endpoint con `Content-Type` distintos (`json` → `text/plain` → `form-urlencoded`) | El [[06 - Tokens CSRF débiles y CSRF con JSON\|bypass de CSRF con JSON]] |
| `Origin` con dominios de prueba (`evil.com`, `attacker.htb`, `null`, el dominio con sufijo) | El [[03 - CORS Misconfigurations#Detección: el test base\|test base de CORS]] |
| Peticiones con el token omitido, vaciado, truncado o con un carácter cambiado | Prueba de validación del token |
| El mismo token reutilizado en varias sesiones | Prueba de si el token está atado a la sesión |
| `GET` sobre rutas que solo aceptan `POST` | Búsqueda de `GET` state-changing |
| `?_method=DELETE` en cualquier URL | [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Method override: revivir el `POST` desde un `GET`\|Method override]] |

<mark style="background: #FF5582A6;">El patrón más delator es el `Origin` de prueba</mark>: ninguna petición legítima lleva `Origin: https://evil.com`. Una sola línea de log con un `Origin` externo sobre un endpoint autenticado es, para un defensor, una alerta de alta confianza.

## 4 · Señales de CSPT2CSRF

Tienen su propia firma, distinta de todo lo anterior, porque la petición es same-origin:

```text
GET /api/v1/runs/..%2F..%2F..%2Fapi%2Fv1%2Faccount%2Fdelete/telemetry
GET /api/v1/runs/../../../api/v1/account/delete/telemetry
```

Lo buscable es <mark style="background: #8000E1A6;">**`..` o `%2e%2e` dentro de un segmento de ruta de la API**</mark>, incluso después de normalizar. Es la única familia de este sub-tema que deja un payload reconocible en el log, porque el traversal viaja en la URL.

## 5 · Lo que NO se ve en ningún log

- **El DoubleClickjacking**: la navegación y el clic son legítimos, en una ventana real, sobre el sitio real. La única traza es una autorización de OAuth hacia un `client_id` desconocido — y eso se ve en el log de **concesiones de OAuth**, no en el del servidor web.
- **El clickjacking clásico**: el `Referer` del iframe puede delatarlo, pero la acción en sí es idéntica a la legítima.
- **El bypass vía XSS en subdominio**: la petición es same-site y lleva el `Referer` de un subdominio propio.

En los tres casos la detección es *a posteriori* y por **consecuencia**, no por la petición: el usuario que denuncia un cambio que no hizo, la concesión de OAuth que nadie reconoce, el email de cuenta cambiado.

# Reducir la huella

Por orden de rentabilidad para un operador contra un objetivo con monitorización (el orden de pruebas que minimiza estas señales es la matriz de siete peticiones del [[12 - Playbook de CSRF y CORS|playbook]]):

1. **Probar en Repeater, no con un escáner.** `XSRFProbe` o un barrido de Intruder generan cientos de fallos de token; la matriz manual de 6 peticiones, ninguno significativo.
2. **No usar `evil.com` como `Origin` de prueba.** <mark style="background: #FFB86CA6;">Usa un subdominio del propio objetivo que no exista</mark> (`notexist.target.htb`) o un dominio neutro registrado: el test de reflejo funciona igual y no escribe un *canary* en el log del defensor.
3. **Validar el token antes de romperlo.** Una petición con el token correcto establece la línea base; cambiar **un carácter** en lugar de borrarlo entero distingue "lo valida" de "lo valida bien" con el mismo número de peticiones y menos excepciones no controladas.
4. **Evitar los preflight innecesarios.** Cada cabecera no-simple duplica las peticiones y añade un `OPTIONS` al log. Para probar un bypass de `Content-Type`, `text/plain` evita el preflight donde `application/json` lo dispara.
5. **No dispares el PoC contra una cuenta real sin necesidad.** Una cuenta de prueba propia demuestra lo mismo, y el cambio de estado no genera el ticket de soporte que abre la investigación.
6. **Encadena en la cuenta correcta.** En un login CSRF, demostrar el impacto con dos cuentas tuyas (una "víctima", una "atacante") es más limpio y más convincente en el informe que tocar nada ajeno.

## El PoC de CSRF es irreversible por definición

> [!warning]+ Antes de disparar
> <mark style="background: #FF5582A6;">Un CSRF que funciona **ejecuta la acción**</mark>: borra la cuenta, cambia el email, transfiere el saldo. No hay modo "solo detectar". Antes de lanzarlo contra cualquier objetivo que no sea tuyo, elige el endpoint de **menor impacto reversible** que demuestre la clase (cambiar el nombre visible antes que borrar la cuenta) y documéntalo. Es la diferencia entre un hallazgo y un incidente.

# Para el lado defensor

Por orden de señal/ruido:

```text
# 1 · Alta señal, cero falsos positivos (requiere registrar la cabecera)
método ∈ {POST, PUT, PATCH, DELETE}  AND  Sec-Fetch-Site == "cross-site"
Origin presente  AND  Origin.host != Host

# 2 · Alta señal
".." o "%2e%2e" en un segmento de ruta de /api/
Concesión de OAuth hacia un client_id fuera del catálogo aprobado
Parámetro _method en una query string

# 3 · Requiere línea base
Tasa de fallo de token CSRF por endpoint > N desviaciones de su media
Ráfaga de OPTIONS sobre un endpoint sin integración cross-origin conocida
```

<mark style="background: #8000E1A6;">La regla 1 es gratis y resuelve el problema entero</mark>: si estás en condiciones de detectarla, estás en condiciones de **bloquearla** con el middleware de [[09 - Fetch Metadata y el diseño anti-CSRF de 2026|Fetch Metadata]]. En CSRF, a diferencia de otras clases, detectar y prevenir usan exactamente la misma señal — así que la detección pura casi nunca es la respuesta correcta.

El instrumental para automatizar la detección y generar los PoC: [[11 - Herramientas para CSRF y CORS]].

> [!info]+ Fuentes
> - [MDN — `Referrer-Policy`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Referrer-Policy) (por qué el `Referer` falta) y [`Sec-Fetch-Site`](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-Fetch-Site)
> - [Django — protección CSRF y el logger `django.security.csrf`](https://docs.djangoproject.com/en/stable/ref/csrf/) · [Rails — `InvalidAuthenticityToken`](https://api.rubyonrails.org/classes/ActionController/InvalidAuthenticityToken.html) · [Laravel — CSRF y el estado 419](https://laravel.com/docs/csrf)
> - [nginx — `log_format`](https://nginx.org/en/docs/http/ngx_http_log_module.html#log_format) · [Apache — `LogFormat`](https://httpd.apache.org/docs/current/mod/mod_log_config.html)
