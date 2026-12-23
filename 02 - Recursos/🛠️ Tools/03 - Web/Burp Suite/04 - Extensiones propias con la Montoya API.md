---
tags:
  - Web/Red-Team
  - Proxies
  - Herramientas
Descripción: "Esqueleto compilable de una extensión de Burp con la Montoya API, el HttpHandler que toca cada petición del flujo, y cuándo compensa escribir una en vez de una Bambda"
Fecha de actualización: 2026-12-21
Nota previa: "[[03 - Session handling y macros en Burp]]"
Nota siguiente: "[[05 - DOM Invader v3]]"
Area: "[[Burp Suite.base|Burp Suite]]"
---

Una [[02 - Bambdas - filtrar y clasificar tráfico con código|Bambda]] filtra y clasifica lo que ya ha pasado. Una **extensión** participa en el flujo: ve cada petición antes de que salga, cada respuesta antes de que llegue, y puede modificarlas, añadir pestañas, registrar incidencias y automatizar lo que tú harías a mano.

<mark style="background: #FFB8EBA6;">El umbral para escribir una es más bajo de lo que parece</mark> —una extensión útil son 30 líneas— y la razón habitual para cruzarlo es siempre la misma: el objetivo tiene una peculiaridad que ninguna extensión pública contempla. Una firma HMAC en una cabecera que hay que recalcular en cada petición, un *nonce* que el servidor rota, un cuerpo cifrado con una clave que sacaste del bundle. Sin extensión, Repeater e Intruder no te sirven de nada contra ese objetivo.

# El esqueleto mínimo

Dos requisitos, del javadoc de `BurpExtension` (versión **2026.7**), citados verbatim:

> *"All extensions must implement this interface."*
>
> *"Implementations must be declared public, and must provide a default (public, no-argument) constructor."*

Y el punto de entrada es exactamente uno:

```java
void initialize(MontoyaApi api)
```

con esta semántica, también verbatim: *"Invoked when the extension is loaded. Any registered handlers will only be enabled once this method has completed."* <mark style="background: #ADCCFFA6;">Traducido: todo lo que registres dentro de `initialize` está inactivo hasta que el método termina</mark>, así que no esperes ver tráfico mientras sigues dentro de él.

El `helloworld` oficial de PortSwigger, reducido a lo esencial:

```java
package example.minimo;

import burp.api.montoya.BurpExtension;
import burp.api.montoya.MontoyaApi;

// Burp auto-detecta y carga cualquier clase que implemente BurpExtension.
public class Minimo implements BurpExtension {
    @Override
    public void initialize(MontoyaApi api) {
        api.extension().setName("Mi extensión");
        api.logging().logToOutput("Cargada.");
    }
}
```

`api.logging()` da acceso a seis destinos distintos, y saber cuál usar ahorra tiempo de depuración:

| Llamada | Dónde aparece |
| - | - |
| `logToOutput(String)` | La pestaña `Output` de la extensión |
| `logToError(String)` · `logToError(String, Throwable)` | La pestaña `Errors`, con *stack trace* si pasas la excepción |
| `raiseInfoEvent` · `raiseDebugEvent` · `raiseErrorEvent` · `raiseCriticalEvent` | La pestaña **`Dashboard → Event log`** de Burp |

> [!warning]+ Las excepciones se tragan en silencio
> Una excepción no capturada dentro de un handler no detiene Burp ni te avisa: la extensión simplemente deja de hacer lo que esperabas. <mark style="background: #FF5582A6;">Envuelve el cuerpo de cada handler en `try/catch` y manda el `Throwable` a `logToError`</mark> desde la primera versión, no cuando ya estés desesperado. El `helloworld` oficial lo demuestra justamente con un `throw` capturado.

# Compilar

Dependencia, con el *scope* que importa:

```groovy
dependencies {
    compileOnly 'net.portswigger.burp.extensions:montoya-api:2026.2'
}
```

En Maven, `net.portswigger.burp.extensions` / `montoya-api`. **`compileOnly`** (o `provided`) y no `implementation`: la API la aporta Burp en tiempo de ejecución, y empaquetarla en tu JAR provoca conflictos de clases.

> [!important]+ La versión se mira, no se recuerda
> La documentación dice literalmente que actualices `LATEST-VERSION` con *"the latest Montoya API version number, available from the releases page on GitHub"* ([`PortSwigger/burp-extensions-montoya-api`](https://github.com/PortSwigger/burp-extensions-montoya-api)). El `2026.2` de arriba es lo que **fija el ejemplo oficial**, mientras que el javadoc publicado va por **2026.7** — o sea que el propio ejemplo está desfasado respecto a su documentación. Comprueba la release antes de empezar.

El JAR debe incluir sus dependencias de ejecución (un *fat jar*: el `build.gradle` del ejemplo mete `runtimeClasspath` en el bloque `jar`). Luego se carga en `Extensions → Installed → Add → Java`.

# El `HttpHandler`: tocar cada petición

Es la interfaz que convierte una extensión en algo útil. Del javadoc, verbatim: *"Extensions can implement this interface and then call `Http.registerHttpHandler(burp.api.montoya.http.handler.HttpHandler)` to register an HTTP handler."*

Dos métodos, con sus firmas exactas:

```java
RequestToBeSentAction handleHttpRequestToBeSent(HttpRequestToBeSent requestToBeSent)
ResponseReceivedAction handleHttpResponseReceived(HttpResponseReceived responseReceived)
```

Un handler que recalcula una cabecera de firma en cada petición saliente —el caso real que justifica escribir la extensión— queda así:

```java
package example.firma;

import burp.api.montoya.BurpExtension;
import burp.api.montoya.MontoyaApi;
import burp.api.montoya.http.handler.*;
import burp.api.montoya.http.message.requests.HttpRequest;

public class Firma implements BurpExtension, HttpHandler {
    private MontoyaApi api;

    @Override
    public void initialize(MontoyaApi api) {
        this.api = api;
        api.extension().setName("Firma HMAC del objetivo");
        api.http().registerHttpHandler(this);
    }

    @Override
    public RequestToBeSentAction handleHttpRequestToBeSent(HttpRequestToBeSent req) {
        try {
            if (!req.isInScope()) {
                return RequestToBeSentAction.continueWith(req);
            }
            String firma = calcular(req.bodyToString());
            HttpRequest firmada = req.withUpdatedHeader("X-Signature", firma);
            return RequestToBeSentAction.continueWith(firmada);
        } catch (Exception e) {
            api.logging().logToError("Fallo al firmar", e);
            return RequestToBeSentAction.continueWith(req);
        }
    }

    @Override
    public ResponseReceivedAction handleHttpResponseReceived(HttpResponseReceived res) {
        return ResponseReceivedAction.continueWith(res);
    }

    private String calcular(String cuerpo) { /* HMAC del objetivo */ return ""; }
}
```

Tres cosas que este esqueleto enseña y que son las que se olvidan:

1. <mark style="background: #FFB86CA6;">**`isInScope()` al principio.**</mark> Sin esa guarda, el handler se ejecuta sobre **todo** el tráfico del navegador —telemetría, CDNs, actualizaciones— y una extensión que firma peticiones ajenas al objetivo es ruido en el mejor caso y un problema de OPSEC en el peor ([[11 - OPSEC y evasión de detección|OPSEC del proxy]]).
2. **Devolver siempre una acción.** `continueWith(...)` deja pasar; devolver `null` rompe el flujo.
3. **Los mutadores devuelven un objeto nuevo.** `withBody`, `withMethod`, `withPath` y la familia `with…Header` no modifican la petición: construyen otra. Si no usas el valor devuelto, no has cambiado nada — el error silencioso más común de la API. <mark style="background: #FFB8EBA6;">Y ojo con cuál de la familia usas</mark>: hay variantes para **añadir** una cabecera y para **sustituirla** si ya existe, y confundirlas te deja dos `X-Signature` en la petición. Confirma el nombre exacto en el [índice del javadoc](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/index-all.html) — de la familia solo tengo verificado `withHeader(...)`.

> [!tip]+ El handler ve el tráfico de *todas* las herramientas
> El `README` del repositorio de ejemplos lo describe así: *"Demonstrates performing various actions on requests passing through any tool in Burp"*. <mark style="background: #8000E1A6;">Eso es lo que hace esta pieza decisiva</mark>: la firma se recalcula igual en Proxy, en Repeater, en Intruder y en el Scanner, con lo que recuperas **todo** el arsenal contra un objetivo que, sin la extensión, rechazaría cada petición que tocaras a mano.

# Cuándo escribir una, y cuándo no

| Necesidad | Herramienta |
| - | - |
| Filtrar, resaltar o calcular una columna sobre el historial | [[02 - Bambdas - filtrar y clasificar tráfico con código\|Bambda]] |
| Reescribir una cabecera con un valor **fijo** o una regex simple | Match & Replace ([[04 - Modificación automática (Match and Replace)\|cómo]]) |
| Renovar un token llamando a un endpoint de login | [[03 - Session handling y macros en Burp\|macro de session handling]], sin escribir código |
| Recalcular algo **derivado del contenido** de cada petición (HMAC, *nonce*, cifrado, checksum) | **Extensión** |
| Añadir una comprobación propia al scanner, o una pestaña con tu propia vista | **Extensión** |

La regla práctica: <mark style="background: #ADCCFFA6;">si el valor nuevo depende del cuerpo o de la ruta de *esa* petición, necesitas código; si es constante o viene de otra petición, no</mark>.

# Dónde copiar en vez de inventar

El repositorio [`PortSwigger/burp-extensions-montoya-api-examples`](https://github.com/PortSwigger/burp-extensions-montoya-api-examples) trae un directorio por patrón: `helloworld`, `httphandler`, `proxyhandler`, `eventlisteners`, `customlogger`, `contextmenu`, `persistence` y más. Cada uno es un proyecto Gradle completo que compila — <mark style="background: #FF5582A6;">partir de `httphandler` y cambiarle el cuerpo es más rápido y más seguro que empezar de cero</mark>.

Para la API legacy: `IBurpExtender` y el viejo *Extender* siguen cargando, pero no se escribe nada nuevo contra ellos. Si adaptas una extensión antigua, migra a Montoya.

> [!info]+ Fuentes
> - Javadoc de la Montoya API **2026.7** — [`BurpExtension`](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/burp/api/montoya/BurpExtension.html) (las dos citas de requisitos y la semántica de `initialize`) y [`HttpHandler`](https://portswigger.github.io/burp-extensions-montoya-api/javadoc/burp/api/montoya/http/handler/HttpHandler.html) (la cita del registro y las dos firmas)
> - [`PortSwigger/burp-extensions-montoya-api-examples`](https://github.com/PortSwigger/burp-extensions-montoya-api-examples) — `helloworld` (los destinos de `logging()`, el `try/catch` demostrativo) y su `build.gradle` (el `compileOnly` y la versión `2026.2`)
> - [PortSwigger — Creating extensions](https://portswigger.net/burp/documentation/desktop/extend-burp/extensions/creating) y [manual setup](https://portswigger.net/burp/documentation/desktop/extend-burp/extensions/creating/set-up/manual-setup) — coordenadas Maven/Gradle y la instrucción de mirar la *releases page*
> - El esqueleto de la firma HMAC es propio. `api.http().registerHttpHandler(...)` sigue el patrón de accesores que demuestra `helloworld` con `api.extension()` y `api.logging()`; el javadoc nombra el método sobre la interfaz `Http`. Consultado todo el 2026-12-21
