---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "La categoría paraguas: SQLi en el path, CORS reflejado, parsers discrepantes en la cadena HTTP y el backend-as-a-service que no necesita explotación"
Fecha de actualización: 2026-12-29
Nota previa: "[[07 - Server-Side Request Forgery (API7)]]"
Nota siguiente: "[[09 - Improper Inventory Management (API9)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Las APIs sufren las **mismas** malas configuraciones que las apps web clásicas. `Security Misconfiguration` es la categoría paraguas: <mark style="background: #ADCCFFA6;">desde inyecciones por falta de validación hasta cabeceras de seguridad ausentes</mark>. En el lab se materializa como una `SQL Injection` (`CWE-89`), que es un caso particular y **no** uno de los CWE que OWASP asocia a la categoría (ver abajo).

# SQL Injection en la API

Como supplier con rol `Products_GetProductsTotalCountByNameSubstring`, el endpoint `/api/v1/products/{Name}/count` devuelve cuántos productos contienen un substring en su nombre. Con `laptop` → 18. Probamos con una comilla:

```http
GET /api/v1/products/laptop'/count
```

La respuesta es un **error** → posible [[00 - Introducción a SQL Injection|SQLi]]. Confirmamos con un `OR 1=1` que ignora el filtro de nombre y cuenta toda la tabla:

```text
GET /api/v1/products/laptop' OR 1=1 -- /count   (los espacios van URL-encodeados al enviar)
→ 720 productos (todos los de la tabla Products)
```

<mark style="background: #FF5582A6;">El substring se concatena sin sanear en la consulta SQL</mark>. A partir de aquí aplica todo el módulo de [[01 - Detección de SQL Injection|SQL Injection]]: [[05 - Inyección UNION|UNION]] para extraer datos, [[01 - Introducción a Blind SQL Injection|blind]] si no hay salida, etc. Que el punto de inyección esté en el **path** (`{Name}`) y no en un parámetro clásico no cambia nada de fondo.

> [!warning]+ Los WAF/ORM no siempre están donde crees
> En APIs modernas es común que el front esté protegido por un ORM pero un endpoint suelto construya SQL a mano. La inyección se cuela por **paths, cabeceras, y campos JSON anidados** que el WAF inspecciona peor que un `?param=`. Prueba la comilla en **todos** los puntos de entrada, no solo en la query string.

Dos matices que importan cuando el punto de inyección está en el **path**, como aquí:

- **La codificación juega en tu contra y a tu favor.** El espacio y la comilla hay que URL-encodearlos (`%20`, `%27`), y la barra (`/`) rompe la ruta: `%2f` a veces la reconstruye y a veces el framework la rechaza antes de llegar al código. Si el payload necesita una barra (`UNION SELECT ... FROM`, comentarios `/* */`), prueba alternativas: `--` en vez de `/* */`, y `%0a` como separador.
- **El WAF ve menos.** Las reglas gestionadas de un WAF inspeccionan la query string y el cuerpo con mucha más profundidad que los segmentos de ruta, donde el riesgo de falso positivo es alto. Por eso un payload idéntico pasa en `/products/{Name}/count` y se bloquea en `/products?name=`.

# Cabeceras de seguridad y CORS

Otra faceta de la misma categoría: la API omite o configura mal las **cabeceras de seguridad HTTP**. El caso más crítico es una política `CORS` permisiva:

```http
Access-Control-Allow-Origin: https://atacante.com
Access-Control-Allow-Credentials: true
```

El fallo explotable es <mark style="background: #FFB86CA6;">**reflejar** el `Origin` de la petición junto a `Allow-Credentials: true`</mark>: cualquier web del atacante lee respuestas autenticadas de la API → robo de datos entre orígenes, y facilita [[01 - Fundamentos y defensas de CSRF|CSRF]].

> [!warning]+ `*` + credenciales NO es explotable
> `Access-Control-Allow-Origin: *` junto a `Allow-Credentials: true` es **inerte**: los navegadores **rechazan** el wildcard cuando la petición lleva credenciales (bloquean la lectura de la respuesta). El caso peligroso es que la API **refleje** el `Origin` recibido (validación laxa tipo `endsWith`/`startsWith`) en vez de usar un allowlist estricto. Revisa siempre si el `Origin` se refleja.

# El resto de la categoría (más allá del lab)

`API8:2023` es amplia. En un pentest, revisa también:

- **Errores verbosos**: stack traces, versiones, rutas del servidor (útiles para [[19 - Detección, evasión y prevención de XXE|error-based]] y para fingerprint).
- **Endpoints de debug/actuator** expuestos (`/actuator`, `/debug`, `/swagger` en producción, `/graphql` con introspección).
- **Métodos HTTP innecesarios** habilitados ([[04 - Detección, evasión y prevención de Verb Tampering|verb tampering]]).
- **Credenciales/tokens por defecto**, CORS mal configurado, TLS débil, ausencia de `HSTS`/`CSP`/`X-Content-Type-Options`.

Las sondas concretas, por orden de rentabilidad en un test real:

| Sonda | Qué revela |
| - | - |
| `OPTIONS` sobre cada ruta | Cabecera `Allow` con los métodos reales, a menudo más de los documentados |
| `GET /actuator/env`, `/actuator/heapdump`, `/metrics`, `/debug/pprof` | <mark style="background: #FF5582A6;">Variables de entorno con secretos y volcados de memoria</mark>. En Spring Boot, `heapdump` es un compromiso completo. El desarrollo de `/metrics` y `/debug/pprof` está en [[07 - Telemetría expuesta - Prometheus, exporters y pprof\|telemetría expuesta]] |
| Cambiar `Accept` a `application/xml` o `text/xml` | Si el framework negocia el formato, abre la superficie de [[14 - Introducción a XXE\|XXE]] en una API "solo JSON" |
| Cambiar `Content-Type` a `application/x-www-form-urlencoded` en un endpoint JSON | Si lo acepta, se vuelve alcanzable por [[01 - Fundamentos y defensas de CSRF\|CSRF]] sin preflight |
| Un cuerpo con campos duplicados (`{"a":1,"a":2}`) | Parsers distintos eligen valores distintos: base de los bypasses de validación en cadenas gateway→servicio |
| `/swagger`, `/openapi.json`, `/api-docs`, `/graphql`, `/.well-known/` | La documentación en producción es el mapa completo |
| Sin TLS en el puerto interno | El gateway habla `https` y el servicio `http` en claro (`CWE-319`) |

Un apartado propio merece la **consola de gestión** del propio API gateway o del BaaS: Kong Admin API en el `:8001`, el panel de Hasura, el dashboard de Apigee. Están pensados para red interna, y cuando se exponen, no hace falta explotar nada ([[12 - API gateways, BFF y el perímetro de la API]]).

Y el criterio oficial de OWASP para marcar la categoría, que no coincide con lo que el lab enseña — <mark style="background: #FFB8EBA6;">`CWE-89` (SQL Injection) **no** está entre los CWE de API8</mark>; es solo cómo se materializa en el laboratorio de HTB:

| CWE de `API8:2023` | Qué cubre |
| - | - |
| `CWE-2` | Environmental Security Flaws |
| `CWE-16` | Configuration |
| `CWE-209` | Mensaje de error con información sensible |
| `CWE-319` | Transmisión en claro de datos sensibles |
| `CWE-388` | Error Handling |
| <mark style="background: #FF5582A6;">`CWE-444`</mark> | Interpretación inconsistente de peticiones HTTP (**request smuggling**) |
| `CWE-942` | Política cross-domain permisiva con dominios no confiables |

`CWE-444` es el que más se escapa en un test de API: OWASP incluye explícitamente las **discrepancias en cómo procesan las peticiones los servidores de la cadena HTTP** dentro de esta categoría. Si la API está detrás de un balanceador, un CDN y un gateway, hay tres parsers distintos — [[06 - Introducción a HTTP Request Smuggling|smuggling]].

# Backend-as-a-Service: la misconfiguración que no necesita explotación

El caso extremo de API8 es el *backend-as-a-service*, donde **no hay backend propio**: el cliente habla directamente con la base de datos y toda la autorización vive en un fichero de reglas. Una regla mal escrita no es un bug explotable, es la base entera expuesta a internet con un `curl`.

```shell-session
$ curl -s 'https://mi-app-prod-default-rtdb.firebaseio.com/.json?shallow=true'
```

<mark style="background: #FF5582A6;">Y la regla "segura" que más se repite, `if request.auth != null`, no protege nada</mark> si el proyecto permite registro anónimo: el atacante se fabrica su propio token con la clave de API pública. El procedimiento completo —localizar la configuración en el bundle, auditar las reglas, abusar del registro y la escalada por escritura sin validación de campos— en [[12 - Firebase y Firestore]]. El equivalente con GraphQL delante, en [[10 - Hasura y el GraphQL gestionado]].

# Prevención

- **Consultas parametrizadas** u `ORM` para toda entrada en SQL, incluidos los segmentos de ruta; la validación es refuerzo, nunca la única defensa.
- **Cabeceras seguras** siguiendo [OWASP Secure Headers](https://owasp.org/www-project-secure-headers/); `CORS` con **allowlist estricta** de orígenes, nunca reflejando el `Origin` recibido.
- **Deshabilitar en producción** debug, introspección, documentación interactiva, `/actuator` y errores verbosos. Un `heapdump` accesible invalida cualquier otro control.
- **Un solo parser en la cadena**: alinear las versiones de HTTP y la normalización entre CDN, balanceador, gateway y servicio, o aceptar que hay que probar el smuggling en cada despliegue.
- **TLS también en el tramo interno** entre gateway y servicio.
- **Plano de gestión en red privada** (consolas de gateway, BaaS y bases de datos), con autenticación propia y nunca con las credenciales por defecto.
- **Endurecimiento como código**: la configuración segura se verifica en CI, no se revisa a mano tras cada despliegue.

Siguiente: [[09 - Improper Inventory Management (API9)|Improper Inventory Management]].

## Fuentes

- OWASP — [API8:2023 Security Misconfiguration](https://owasp.org/API-Security/editions/2023/en/0xa8-security-misconfiguration/)
- OWASP — [Secure Headers Project](https://owasp.org/www-project-secure-headers/)
- MITRE — [CWE-89](https://cwe.mitre.org/data/definitions/89.html) (la manifestación del lab) · CWEs de la categoría: [CWE-16](https://cwe.mitre.org/data/definitions/16.html), [CWE-209](https://cwe.mitre.org/data/definitions/209.html), [CWE-319](https://cwe.mitre.org/data/definitions/319.html), [CWE-388](https://cwe.mitre.org/data/definitions/388.html), [CWE-444](https://cwe.mitre.org/data/definitions/444.html), [CWE-942](https://cwe.mitre.org/data/definitions/942.html) — verificados contra el [fichero fuente de OWASP](https://github.com/OWASP/API-Security/blob/master/editions/2023/en/0xa8-security-misconfiguration.md) el 2026-12-17
- HTB Academy — *API Attacks* (base, 2024)
