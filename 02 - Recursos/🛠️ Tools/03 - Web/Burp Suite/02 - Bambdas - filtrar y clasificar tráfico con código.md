---
tags:
  - Web/Red-Team
  - Proxies
  - Herramientas
Descripción: "El filtro de Burp deja de ser una caja de texto y pasa a ser Java: cómo escribir Bambdas que compilen, dónde funcionan y las que de verdad encuentran cosas"
Fecha de actualización: 2026-12-21
Nota previa: "[[01 - Burp Suite aplicado a SQL injection]]"
Nota siguiente: "[[03 - Session handling y macros en Burp]]"
Area: "[[Burp Suite.base|Burp Suite]]"
---

El historial de un objetivo mediano son 40.000 peticiones. El filtro clásico de Burp —casillas de tipo MIME y un campo de búsqueda— sirve para encontrar *algo que ya sabes que está*. <mark style="background: #ADCCFFA6;">Una **Bambda** es un fragmento de Java que Burp compila y ejecuta sobre cada entrada de la tabla</mark>, y eso cambia la pregunta: en vez de buscar, describes la propiedad que te interesa y Burp te deja solo lo que la cumple.

Es la diferencia entre "buscar `amount`" y "enseñame todas las peticiones que modifican dinero y cuya respuesta tiene un tamaño distinto al de la anterior".

# Las reglas del lenguaje

Lo mínimo para que algo compile:

- **No es un método completo.** Escribes el **cuerpo**: sentencias sueltas, con `return` explícito. Puedes declarar variables locales, usar `if`, `for` y `var`.
- **Un filtro devuelve `boolean`.** `true` = la fila se muestra.
- **Hay dos objetos en el ámbito**, según la documentación de PortSwigger: `requestResponse` (la entrada de la tabla) y `Utilities` (ayudas de codificación/decodificación).
- **Los imports están resueltos.** Los ejemplos oficiales usan `Pattern`, `Matcher`, `Set.of` y `HighlightColor` sin declarar un solo `import`.

El ejemplo oficial más simple que existe, verbatim del repositorio de PortSwigger:

```java
return !requestResponse.request().method().equals("OPTIONS");
```

Y uno con respuesta, también verbatim (`Detect403Forbidden.bambda`):

```java
return requestResponse.hasResponse() && requestResponse.response().statusCode() == 403;
```

> [!warning]+ Los tres gotchas que hacen que no compile
> 1. **`hasResponse()` primero, siempre.** Una entrada en vuelo no tiene respuesta: llamar a `response()` sobre ella revienta la Bambda entera y Burp te deja la tabla vacía sin explicarte por qué. Todo filtro que mire la respuesta empieza comprobándolo.
> 2. **`statusCode()` devuelve `short`, no `int`.** Comparar con un literal funciona (`== 403`), pero asignarlo a un `Integer` o pasarlo donde se espera `int` sin convertir, no.
> 3. <mark style="background: #FF5582A6;">**`path()` incluye el query string.**</mark> El javadoc lo dice: *"Request path including the query parameters"*. Si quieres la ruta a secas es **`pathWithoutQuery()`**. Este es el que más tiempo hace perder, porque un `path().equals("/api/user")` no casa nunca cuando hay parámetros.

# Dónde funcionan

No solo en el historial del proxy, y aquí está la parte que casi nadie usa:

| Contexto | Edición |
| - | - |
| Filtro de tabla: HTTP history, WebSockets history, site map, Logger | **Community** y Pro |
| **Columnas personalizadas** en HTTP history, WebSockets history y Logger | Pro |
| Acciones personalizadas de **Repeater** | Pro |
| Reglas de **Match and Replace** (HTTP y WebSocket) | Pro |
| **Custom scan checks** | Pro |

Las columnas personalizadas son la función infravalorada: en lugar de filtrar, **añades un dato calculado a la tabla y ordenas por él**. Eso convierte el historial en una hoja de cálculo del objetivo.

# Bambdas que encuentran cosas

## 1 · Dinero, identidad y privilegio

El inventario de la superficie de [[00 - Introducción a la lógica de negocio|lógica de negocio]] en un filtro. Usa `contains(String, boolean)` —el `boolean` es *case sensitive*— que mira el mensaje completo, con lo que pilla el parámetro esté en la URL, en el cuerpo o en un JSON anidado:

```java
if (!requestResponse.request().method().equals("POST")
    && !requestResponse.request().method().equals("PUT")
    && !requestResponse.request().method().equals("PATCH")) {
    return false;
}
var req = requestResponse.request();
for (String needle : java.util.List.of(
        "amount", "price", "total", "currency", "quantity", "discount", "coupon",
        "role", "is_admin", "isAdmin", "permission", "scope",
        "user_id", "userId", "account_id", "tenant_id", "organization_id")) {
    if (req.contains(needle, false)) {
        return true;
    }
}
return false;
```

<mark style="background: #FFB86CA6;">Filtra 40.000 peticiones a las treinta que tocan algo que importa.</mark> Esas treinta son tu lista de trabajo para la sesión.

## 2 · Reflexión de un parámetro en la respuesta

El detector de candidatos a [[00 - Introducción a XSS|XSS]] y a [[00 - Motores de plantillas e introducción a SSTI|SSTI]] sin mandar un solo payload: busca valores que el objetivo ya devuelve tal cual.

```java
if (!requestResponse.hasResponse()) { return false; }
String query = requestResponse.request().query();
if (query.isEmpty()) { return false; }
String body = requestResponse.response().bodyToString();
for (String pair : query.split("&")) {
    int eq = pair.indexOf(61);
    if (eq < 0) { continue; }
    String v = java.net.URLDecoder.decode(
        pair.substring(eq + 1), java.nio.charset.StandardCharsets.UTF_8);
    if (v.length() >= 4 && body.contains(v)) {
        return true;
    }
}
return false;
```

> [!tip]+ Dos decisiones de esta Bambda
> **`length() >= 4`**: sin umbral, un parámetro con valor `1`, `en` o `id` casa con media respuesta y el filtro devuelve todo. Cuatro caracteres es donde la coincidencia deja de ser casual; si el objetivo usa valores cortos de verdad, bájalo y asume ruido.
> **Por qué parseo `query()` a mano** en vez de recorrer `parameters()`: la API expone `parameters()` y devuelve objetos `ParsedHttpParameter`, pero no he verificado los métodos de ese tipo contra el javadoc, y una Bambda con un nombre de método inventado no compila y deja la tabla vacía. Esta versión usa solo métodos confirmados. <mark style="background: #FFB8EBA6;">Coste: mira únicamente parámetros de la URL, no del cuerpo</mark> — para cubrir el cuerpo, confirma los métodos de `ParsedHttpParameter` en el índice del javadoc y cambia el bucle.

## 3 · Respuestas que no deberían existir

Las anomalías que delatan endpoints internos, errores y fugas:

```java
if (!requestResponse.hasResponse()) { return false; }
var res = requestResponse.response();
// Códigos que indican algo roto o algo protegido a medias
boolean raro = res.statusCode() >= 500
            || res.statusCode() == 403
            || res.statusCode() == 401
            || res.statusCode() == 405;
// O un tipo MIME que no cuadra con lo que la extensión promete
boolean mimeRaro = res.statedMimeType() != res.inferredMimeType();
return raro || mimeRaro;
```

El `statedMimeType() != inferredMimeType()` es el truco fino: <mark style="background: #FF5582A6;">Burp compara lo que la cabecera *dice* con lo que el contenido *es*</mark>. Un `text/html` que en realidad es JSON, o un `image/png` que en realidad es HTML, señalan un endpoint mal configurado — y en subidas de fichero, una [[00 - Introducción a los File Upload Attacks|subida que no valida el contenido]].

## 4 · Columna personalizada: tamaño del cuerpo

En `Settings → User interface → HTTP message display`… no: esta se añade con el botón de columnas de la propia tabla. Devuelve un valor, no un booleano:

```java
if (!requestResponse.hasResponse()) { return 0; }
return requestResponse.response().bodyToString().length();
```

No existe un método de longitud en la respuesta — se calcula sobre `bodyToString()`. Con la columna puesta, **ordenas por tamaño** y las diferencias de un mismo endpoint saltan a la vista: es la detección de [[01 - Introducción a Blind SQL Injection|blind SQLi]], de enumeración de usuarios y de [[06 - Introducción a IDOR|IDOR]] hecha visualmente en vez de con un diff manual.

## 5 · Sesión a punto de caducar

Pequeña pero ahorra sesiones enteras de depuración a ciegas: resalta las respuestas en las que el servidor te está devolviendo una cookie de sesión nueva, que casi siempre significa que la anterior ya no valía.

```java
if (!requestResponse.hasResponse()) { return false; }
return requestResponse.response().hasCookie("session")
    || requestResponse.response().hasCookie("JSESSIONID")
    || requestResponse.response().hasCookie("PHPSESSID");
```

Cuando esto se enciende en medio de un Intruder, lo que estás midiendo ya no es lo que crees — y es el momento de montar una [[03 - Session handling y macros en Burp|macro de session handling]].

# Cómo encontrar cualquier método

Esto vale más que diez Bambdas de ejemplo, porque es lo que te hace autónomo. Todo lo que `requestResponse.request()` y `.response()` ofrecen está en el **javadoc de la Montoya API**, y la página que de verdad se usa es el índice alfabético:

- [`HttpRequest`](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/burp/api/montoya/http/message/requests/HttpRequest.html) — `method()`, `url()`, `path()`, `pathWithoutQuery()`, `query()`, `fileExtension()`, `httpVersion()`, `headers()`, `header(String)`, `headerValue(String)`, `hasHeader(String)`, `parameters()`, `parameterValue(String)`, `hasParameters()`, `body()`, `bodyToString()`, `contains(String, boolean)`, `contains(Pattern)`, `isInScope()`
- [`HttpResponse`](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/burp/api/montoya/http/message/responses/HttpResponse.html) — `statusCode()` (`short`), `reasonPhrase()`, `isStatusCodeClass(...)`, `cookies()`, `cookie(String)`, `cookieValue(String)`, `hasCookie(String)`, `mimeType()`, `statedMimeType()`, `inferredMimeType()`, `keywordCounts(String...)`, `bodyToString()`, `contains(...)`
- [`index-all.html`](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/index-all.html) — el índice completo. Cuando dudes de un nombre, se busca aquí, no se adivina.

> [!important]+ El tipo de `requestResponse`
> La documentación de PortSwigger nombra `ProxyHttpRequestResponse` como el objeto del historial del proxy, pero <mark style="background: #FFB8EBA6;">su página de javadoc devuelve `404` en la versión actual de la API</mark> (comprobado el 2026-12-21), así que no doy por verificado ni el nombre ni su lista de métodos. Lo que sí está demostrado por todos los ejemplos oficiales es que `request()`, `response()` y `hasResponse()` funcionan. Para cualquier otro método del objeto contenedor, confírmalo en `index-all.html` antes de usarlo.

# Operativa

- **El repositorio oficial** es [`PortSwigger/bambdas`](https://github.com/PortSwigger/bambdas), con unos 60 filtros solo en `Filter/Proxy/HTTP/`, más `CustomAction/`, `CustomColumn/`, `CustomScanChecks/` y `MatchAndReplace/`. Es la mejor fuente de patrones idiomáticos.
- Trae un **`BambdaChecker-1.5.jar`** para validar fuera de Burp — útil si te montas una colección propia.
- **Guarda las tuyas en un fichero**, no solo en la UI: el filtro vive en el proyecto, y cambiar de proyecto te las deja atrás. Un `.bambda` por patrón en una carpeta propia, versionada, es el equivalente a tu colección de wordlists.

> [!info]+ Fuentes
> - [PortSwigger — Bambdas](https://portswigger.net/burp/documentation/desktop/extend-burp/bambdas) (contextos soportados, Community vs Pro) y [HTTP history scripts](https://portswigger.net/burp/documentation/desktop/tools/proxy/http-history/scripts) (los objetos `ProxyHttpRequestResponse` y `Utilities` en el ámbito)
> - [`PortSwigger/bambdas`](https://github.com/PortSwigger/bambdas) — los dos ejemplos citados verbatim son `FilterOutOptionsRequests.bambda` y `Detect403Forbidden.bambda`
> - Javadoc de la Montoya API (versión **2026.7**) — todas las firmas y tipos de retorno, incluido el `short` de `statusCode()` y el *"including the query parameters"* de `path()`
> - Los filtros 1-5 son propios, escritos solo con métodos verificados contra ese javadoc. Consultado todo el 2026-12-21
