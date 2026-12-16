---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
Descripción: "En una API el código de respuesta dice más que en la web: 405, 401, 422 y 500 son cuatro oráculos distintos y cada uno marca un camino diferente"
Fecha de actualización: 2026-12-15
Nota previa: "[[23 - APIs web e identificación de endpoints]]"
Nota siguiente: "[[25 - Cloud asset recon]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Fuzzear una API no es fuzzear rutas con otra lista. <mark style="background: #ADCCFFA6;">La diferencia está en el oráculo: una API devuelve códigos de estado con significado semántico</mark>, mientras que una web devuelve `200` para casi todo. Eso convierte el código de respuesta en la señal más barata y más informativa del descubrimiento.

Y añade una dimensión que la web no tiene: el **método**. Un mismo endpoint se comporta distinto según el verbo, y ahí es donde aparecen los fallos de autorización.

# El oráculo de códigos

Esta tabla es el 80 % del trabajo. Cada código es una instrucción sobre qué hacer a continuación:

| Código | Qué significa | Qué hacer |
| - | - | - |
| `404` | No existe (normalmente) | Descartar |
| **`405`** | <mark style="background: #FFB86CA6;">El endpoint **existe**, el método es el equivocado</mark> | Fuzzear el **método** sobre esa ruta |
| **`401`** | Existe y exige autenticación | Hallazgo: anotar la ruta. Luego probar bypass de auth |
| **`403`** | Existe, autenticado pero sin permiso | <mark style="background: #FF5582A6;">El candidato más valioso: hay algo que no deberías ver</mark> |
| `415` | Existe, pero el `Content-Type` es el equivocado | Reenviar con `application/json` |
| **`422`** | <mark style="background: #FFB86CA6;">Existe y **validó tu entrada**</mark> (típico de FastAPI, Spring, Rails) | Mina de oro: el cuerpo del error suele enumerar los campos esperados |
| `400` | Petición malformada | Igual que `422` pero menos locuaz |
| `429` | Rate limit | Bajar el ritmo; ver [[27 - Evasión en recon y fuzzing]] |
| **`500`** | Existe y **rompió** procesando tu entrada | Prioridad máxima: un `500` es una excepción no controlada |

<mark style="background: #8000E1A6;">El `422` es el que convierte el descubrimiento en explotación sin esfuerzo</mark>: validadores como Pydantic devuelven la estructura esperada en el propio error.

```json
{"detail":[{"type":"missing","loc":["body","user_id"],
            "msg":"Field required"},
           {"type":"missing","loc":["body","role"],
            "msg":"Field required"}]}
```

Esa respuesta acaba de decirte que el endpoint acepta `user_id` y `role` en el cuerpo. Un parámetro `role` sin documentar en un endpoint de creación es exactamente el patrón de **mass assignment**: intenta `{"user_id": 1, "role": "admin"}`.

# Descubrir rutas, de verdad

```shell-session
$ ffuf -u https://api.target.com/FUZZ \
    -w /usr/share/seclists/Discovery/Web-Content/api/api-endpoints.txt \
    -H "Content-Type: application/json" \
    -mc 200,201,204,400,401,403,405,415,422,500 \
    -ac -acs advanced
```

Lo que importa de ese comando:

- **El `-mc` explícito**, porque el valor por defecto de `ffuf` deja fuera `415` y `422`, que son dos de los cuatro oráculos buenos.
- **El `Content-Type`**, porque sin él muchos frameworks responden `415` a todo y pierdes la discriminación.
- **La autocalibración**, porque una API con un *catch-all* devuelve el mismo JSON de error para cualquier ruta.

La jerarquía también se fuzzea: `/api/FUZZ`, `/api/v1/FUZZ`, `/api/v2/FUZZ`. <mark style="background: #FF5582A6;">Probar siempre las versiones anteriores a la actual</mark> — si la app usa `/v3/`, pide `/v1/` y `/v2/`: una versión vieja mantenida por compatibilidad suele conservar menos controles que la nueva, y es un hallazgo recurrente del OWASP API Top 10 bajo *Improper Inventory Management*.

# Fuzzear el método

Cuando un `405` te diga que la ruta existe, el método pasa a ser la variable:

```shell-session
$ ffuf -u https://api.target.com/admin/users -X FUZZ \
    -w <(printf 'GET\nPOST\nPUT\nPATCH\nDELETE\nHEAD\nOPTIONS\n') \
    -mc all
```

Antes de eso, pregunta: `OPTIONS` suele responder con la cabecera `Allow`, que lista los métodos permitidos sin adivinar nada.

```shell-session
$ curl -sI -X OPTIONS https://api.target.com/admin/users | grep -i '^allow'
allow: GET, POST, DELETE
```

> [!warning]+ El *method override* no es un estándar, y por eso funciona
> Muchos frameworks aceptan que el método real venga en una cabecera (`X-HTTP-Method-Override`, `X-Method-Override`, `X-HTTP-Method`) o en un campo del cuerpo (`_method`), pensado para clientes que solo saben hacer `GET` y `POST`. <mark style="background: #FF5582A6;">No está en ninguna RFC: es una convención de implementación</mark>, y ahí está la gracia — si un proxy, un WAF o una regla de autorización filtran por el verbo de la línea de petición, el override pasa por debajo.
> ```http
> POST /admin/users/42 HTTP/1.1
> Host: api.target.com
> X-HTTP-Method-Override: DELETE
> Content-Length: 0
> ```
> Si eso borra el usuario y un `DELETE` directo daba `403`, has encontrado un fallo de autorización completo. Compruébalo también con `_method=DELETE` en el cuerpo (Rails y Laravel lo usan por diseño). Dado que es convención y no estándar, **varía por framework**: que no funcione no prueba que no esté soportado en otra forma.

# Lo que de verdad cambia el rendimiento: partir de la especificación

Fuzzear una API a ciegas cuando existe su `OpenAPI` es trabajo desperdiciado. Si encuentras `/openapi.json`, `/swagger.json`, `/v3/api-docs` o `/docs`, pasas de adivinar a tener el contrato: rutas, métodos, tipos, enumeraciones y qué campos son obligatorios.

**`schemathesis`** es la herramienta que explota eso, y es la más activa del espacio: *"Catch API bugs before your users do"*, versión **v4.36.1 publicada el 2026-12-14**. Genera casos a partir del esquema y comprueba que las respuestas lo respetan — su valor no es el volumen de peticiones, sino que <mark style="background: #FFB86CA6;">detecta la discrepancia entre lo que la API dice que hace y lo que hace</mark>: un `500` donde el esquema promete `200`, un campo que viola su propio tipo declarado, un `enum` que acepta valores fuera de la lista.

```shell-session
$ schemathesis run https://api.target.com/openapi.json \
    --header 'Authorization: Bearer <token>' --checks all
```

Esas discrepancias son casi siempre bugs reales, y en un informe se sostienen solas porque la especificación es del propio cliente.

> [!warning]+ Estado real del arsenal, con fechas
> El problema de las guías de API fuzzing es que recomiendan herramientas por reputación y no por mantenimiento. Verificado contra la API de GitHub el 2026-12-15:
>
> | Herramienta | Estado | Qué implica |
> | - | - | - |
> | `schemathesis` | **v4.36.1 — 2026-12-14** | Viva y mantenida. La apuesta por defecto cuando hay esquema |
> | `kiterunner` | Repo con actividad (`pushed_at` 2026-07-10), pero <mark style="background: #FF5582A6;">la **última release tagueada es la v1.0.2, de abril de 2021**</mark> | Sus *kitebuilder wordlists* (ruta + método + content-type) siguen siendo lo mejor de su clase, pero si instalas desde *releases* te llevas un binario de hace cinco años. Compila desde `main` |
> | `RESTler` | Sin ninguna release publicada (`/releases/latest` devuelve **404**); repo con actividad en junio de 2026 | Hay que compilarlo. Su *stateful fuzzing* —encadenar endpoints siguiendo dependencias— no lo hace nadie más, pero el coste de puesta en marcha es alto |
>
> Ninguno está archivado. La lección es la regla general: <mark style="background: #8000E1A6;">antes de confiar en una herramienta de recon, mira su última *release*, no su número de estrellas</mark>.

# Las tres clases de bug que busca el fuzzing de APIs

Con endpoints y parámetros en la mano, el fuzzing de **valores** ([[19 - Fuzzing de parámetros y valores]]) apunta a tres fallos del OWASP API Security Top 10 que no existen igual en la web clásica:

- **`BOLA`** (Broken Object Level Authorization): cambiar un identificador y acceder a objetos ajenos. Es el `IDOR` de las APIs y el fallo más reportado del catálogo.
- **`BFLA`** (Broken Function Level Authorization): llegar a funciones administrativas por el método, la ruta o un parámetro. Es exactamente lo que destapa el *method override*.
- **Mass assignment**: enviar campos que el cliente legítimo nunca manda (`role`, `is_admin`, `balance`, `verified`) y que el *binding* del framework acepta sin filtrar. El `422` locuaz de arriba es cómo se descubren.

> [!info]+ Fuentes
> - [OWASP API Security Top 10 (2023)](https://owasp.org/API-Security/editions/2023/en/0x11-t10/) — API1 BOLA, API3 BOPLA (mass assignment), API5 BFLA, API9 Improper Inventory Management
> - [schemathesis](https://github.com/schemathesis/schemathesis) · [kiterunner](https://github.com/assetnote/kiterunner) · [RESTler](https://github.com/microsoft/restler-fuzzer) — estado y fechas vía la API de GitHub, consultada el 2026-12-15
> - El tratamiento a fondo de la explotación: [[00 - Introducción a las API Attacks|API Attacks]]

---

Con esto se cierra el **recorrido clásico**: del reconocimiento pasivo ([[00 - Reconocimiento web|WHOIS, DNS, subdominios]]) al descubrimiento activo de directorios, parámetros, vhosts y APIs. <mark style="background: #8000E1A6;">El fuzzing no es un fin: es la fase que convierte un objetivo opaco en un mapa sobre el que aplicar la explotación</mark>.

Tres notas cubren lo que el material clásico no trata y la práctica actual exige: el [[25 - Cloud asset recon|recon de activos en la nube]], el [[26 - Escaneo dirigido con nuclei|escaneo dirigido con nuclei]] y la [[27 - Evasión en recon y fuzzing|evasión de WAF y rate limits]].
