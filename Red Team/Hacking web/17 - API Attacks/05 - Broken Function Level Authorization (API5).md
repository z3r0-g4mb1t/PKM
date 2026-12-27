---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "Dónde se esconden las funciones administrativas y por qué cada patrón de implementación de RBAC falla de una forma distinta y predecible"
Fecha de actualización: 2026-12-23
Nota previa: "[[04 - Unrestricted Resource Consumption (API4)]]"
Nota siguiente: "[[06 - Unrestricted Access to Sensitive Business Flows (API6)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Una API es vulnerable a `BFLA` (Broken Function Level Authorization) si <mark style="background: #ADCCFFA6;">permite a usuarios sin privilegios invocar endpoints privilegiados</mark>. La diferencia con [[01 - Broken Object Level Authorization (API1)|BOLA]] es sutil y decide el CWE:

- <mark style="background: #FFB8EBA6;">**BOLA**</mark>: estás autorizado a usar el endpoint, pero accedes a **objetos** de otros.
- <mark style="background: #FFB8EBA6;">**BFLA**</mark>: **no** estás autorizado a usar el endpoint en absoluto, y puedes igualmente.

HTB asigna al ejercicio `CWE-200: Exposure of Sensitive Information to an Unauthorized Actor`. Matiz que conviene corregir: `CWE-200` describe la **consecuencia** (fuga de información), no la clase de vulnerabilidad. Un fallo de autorización a nivel de función es propiamente `CWE-285 (Improper Authorization)` o `CWE-862 (Missing Authorization)`. En un informe se cita la clase, no el síntoma.

# El caso base

Como customer (`htbpentester9@hackthebox.com`), buscamos endpoints que **declaren** requerir autorización. Bajo *Products*, `/api/v1/products/discounts` documenta que exige el rol `ProductDiscounts_GetAll`. Consultamos los nuestros:

```json
GET /api/v1/roles/current-user
[]
```

<mark style="background: #FFB86CA6;">Ningún rol asignado</mark>. Aun así:

```http
GET /api/v1/products/discounts HTTP/1.1
Authorization: Bearer <JWT_sin_roles>
```

Devuelve **todos** los descuentos. <mark style="background: #FF5582A6;">La autorización existía en Swagger y no en el código</mark>. Esa fuga, además, habilita el abuso de negocio de [[06 - Unrestricted Access to Sensitive Business Flows (API6)]].

> [!important]+ La documentación no es un control
> Es el antipatrón que define esta categoría: el equipo documentó el rol requerido y nadie implementó la comprobación. Por eso, en un pentest de API, <mark style="background: #8000E1A6;">el OpenAPI no es solo el mapa: es la **lista de aserciones a falsar**</mark>. Cada `security:` o cada descripción que menciona un rol es una hipótesis que hay que probar con un token que no lo tenga.

# Dónde se esconden las funciones privilegiadas

| Dónde | Ejemplo |
| - | - |
| Prefijo de ruta | `/admin`, `/api/v1/admin`, `/internal`, `/manage`, `/private`, `/_internal` |
| **Verbo distinto sobre la misma ruta** | `GET /users/7` permitido, `DELETE /users/7` no comprobado |
| Sufijo de acción | `/users/7/promote`, `/users/7/impersonate`, `/orders/7/refund` |
| Host o puerto aparte | `admin-api.target.com`, el mismo servicio en `:8080` |
| **Endpoints de plataforma** | `/actuator/*` (Spring), `/metrics`, `/health/detail`, `/swagger`, `/graphql` |
| Versión antigua | `/api/v0/`, `/api/v1/` cuando la actual es `v3` ([[09 - Improper Inventory Management (API9)]]) |
| Parámetro que elige el rol | `?role=admin`, `{"asUser": 7}`, `X-Impersonate-User` |
| Mutations GraphQL | `impersonate`, `setRole`, `deleteOrganization` ([[08 - Mutations y escalada de privilegios]]) |

# Los cinco patrones de RBAC, y cómo falla cada uno

Saber **cómo** está implementado el control dice exactamente qué probar. Esto es lo que diferencia buscar a ciegas de buscar dirigido:

| Patrón | Implementación | Fallo característico |
| - | - | - |
| **Atributo por endpoint** | `[Authorize(Roles="Admin")]`, `@PreAuthorize`, decoradores | <mark style="background: #FF5582A6;">El endpoint al que se le olvidó el atributo</mark>. En una API de 60 endpoints, siempre hay uno |
| **Middleware por prefijo** | "todo lo que empiece por `/admin` requiere rol" | La ruta administrativa que **no** cuelga de ese prefijo; y la [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|confusión de ruta]] (`/Admin`, `//admin`, `/api/./admin`) |
| **En el gateway** | Políticas en Kong/APIGW/Apigee por ruta y método | Alcanzar el servicio **por detrás** del gateway ([[12 - API gateways, BFF y el perímetro de la API]]) |
| **Basado en claims** | El rol viene del JWT y se lee sin más | Forjar el token ([[04 - Confusión de algoritmos JWT]]); y el rol **obsoleto** que sigue siendo válido hasta que expire |
| **Política centralizada** | OPA, Cedar, un motor de políticas | El más robusto. Falla en la regla con el comodín de más, o en el recurso que nadie dio de alta |

El patrón se identifica mirando el **comportamiento del rechazo**: un `403` con cuerpo JSON del framework apunta a atributo o middleware; un `403` con cuerpo HTML o cabeceras de otro producto apunta al gateway; un `401` cuando mandas un token válido pero de otro rol apunta a claims.

# Metodología

1. **Dos identidades y la documentación.** Enumera todos los endpoints (del OpenAPI, del tráfico del admin o del bundle) e invoca **cada uno** con el token sin privilegios. Es el barrido base y se automatiza con Autorize/Auth Analyzer.
2. **Fuzzea el método.** El control se escribe casi siempre para el verbo que la UI usa. `OPTIONS` suele revelar la cabecera `Allow`; después, `GET`/`POST`/`PUT`/`PATCH`/`DELETE` sobre la misma ruta. El procedimiento y los diccionarios, en [[24 - Fuzzing de APIs]].
3. **Prueba el *method override*** (desarrollado abajo): si el control filtra por el verbo de la línea de petición y el framework enruta por otro, pasas por debajo del control sin tocarlo.
4. **Adivina por convención.** Si existe `/api/v1/users/{id}`, prueba `/api/v1/users`, `/api/v1/users/{id}/roles`, `/api/v1/admin/users`, `/api/v1/users/export`. Las APIs son regulares: el endpoint administrativo se llama como esperas.
5. **Sin token.** Repite el barrido anónimo. Encontrar un endpoint privilegiado sin autenticación es un hallazgo mayor que encontrarlo sin autorización.
6. **Compara versiones.** El mismo endpoint en `v1` y `v2` rara vez tiene el mismo control.

# El *method override*, explicado

Es la técnica más rentable del barrido de métodos y casi siempre se menciona de pasada, así que merece el detalle: <mark style="background: #ADCCFFA6;">el *HTTP method override* es la convención por la que un cliente que solo puede mandar `GET`/`POST` declara en una cabecera o en un parámetro cuál era el verbo que *pretendía* usar</mark>. Nació para los formularios HTML, que no saben hacer `PUT` ni `DELETE`, y sobrevive en casi todos los frameworks web.

El bug de autorización nace de que, a partir de ese momento, <mark style="background: #FF5582A6;">la petición tiene **dos** métodos: el real y el pretendido</mark>. Si el control de acceso consulta uno y el enrutador el otro, el control protege algo distinto de lo que se ejecuta.

```http
POST /api/v1/users/7 HTTP/1.1
Authorization: Bearer <token_sin_privilegios>
X-HTTP-Method-Override: DELETE
Content-Type: application/json
Content-Length: 2

{}
```

El WAF, el gateway y el middleware ven un `POST` a un recurso de lectura; el framework ejecuta un `DELETE`.

## Qué respeta cada stack, verificado en el código

| Stack | Mecanismo | Detalle que decide si funciona |
| - | - | - |
| **Symfony** (y lo que corre sobre su `HttpFoundation`) | Cabecera `X-HTTP-Method-Override` | <mark style="background: #FFB86CA6;">Activa **por defecto**</mark>: `getMethod()` la consulta sin que nadie la habilite. El parámetro `_method`, en cambio, exige llamar a `enableHttpMethodParameterOverride()` |
| **Spring** | Parámetro `_method` vía `HiddenHttpMethodFilter` | Solo convierte a `PUT`, `DELETE`, `PATCH` y `QUERY` — la lista `ALLOWED_METHODS` del filtro. No hay cabecera |
| **ASP.NET Core** | `X-HTTP-Method-Override` | Requiere el middleware `UseHttpMethodOverride()` |
| **Express** | Paquete `method-override` | Configurable: cabecera o parámetro, a elección de quien lo montó |
| **Rails** | Parámetro `_method` | En el cuerpo del formulario |

Dos condiciones acotan el ataque y conviene saberlas para no perder el tiempo:

- **El método real tiene que ser `POST`.** Symfony lo comprueba explícitamente (`if ('POST' !== $this->method ...) return $this->method;`) y el Javadoc de Spring lo advierte en negrita: *"the filter needs to run after multipart post requests ... due to its inherent need for checking a POST body parameter"*. Un `GET` con la cabecera no override nada.
- **El nombre de la cabecera varía.** Prueba `X-HTTP-Method-Override`, `X-Method-Override` y `X-HTTP-Method`, más el parámetro `_method` tanto en el cuerpo como en la query string — Symfony lo busca en los dos sitios, en ese orden.

> [!important]+ El `getRealMethod()` es donde está el bug
> Symfony expone **dos** métodos distintos a propósito: `getMethod()`, que devuelve el verbo pretendido, y `getRealMethod()`, que devuelve el de la línea de petición. Esa dualidad es la trampa: <mark style="background: #8000E1A6;">un *voter* o un filtro de seguridad escrito con `getRealMethod()` autoriza un `POST` mientras el enrutador despacha un `DELETE`</mark>, y el código parece correcto en revisión porque ambos métodos existen y ambos nombres suenan razonables.
>
> En una auditoría de código fuente, buscar `getRealMethod` en las reglas de autorización es una comprobación de treinta segundos con alto rendimiento. En caja negra, el síntoma es que la misma ruta responde distinto a `DELETE` directo (bloqueado) y a `POST` + override (ejecutado).

> [!tip]+ Automatización, con su límite
> Autorize y Auth Analyzer reproducen cada petición con otra identidad y marcan las que **no** fueron bloqueadas. Es el primer barrido obligatorio, pero tiene un punto ciego: <mark style="background: #FF5582A6;">solo reproduce lo que has navegado</mark>. Si la cuenta de bajo privilegio nunca ve la UI de administración, nunca generarás esas peticiones. Por eso el inventario de endpoints (OpenAPI, bundle, fuerza bruta) tiene que ir **antes**. La construcción completa de la matriz, en [[11 - Autorización a escala - la matriz rol x endpoint]].

# Prevención

- **Denegar por defecto**: la ausencia de una anotación de autorización debe significar "prohibido", no "permitido". Es el cambio que elimina la clase entera de fallos del primer patrón.
- **Política centralizada** y declarativa, no un `if` por controlador; y aplicada **en el servicio**, no solo en el gateway.
- **Autorización en cada capa** por la que la petición pase, sin asumir que la anterior ya filtró.
- **Tests de autorización en CI** generados desde el propio OpenAPI: por cada operación con `security`, un test que la invoque sin ese permiso y espere `403`.
- **Mismo control para todos los métodos y versiones**, y retirada efectiva de las versiones viejas.

Siguiente: [[06 - Unrestricted Access to Sensitive Business Flows (API6)|abuso de flujos de negocio]].

## Fuentes

- OWASP — [API5:2023 Broken Function Level Authorization](https://owasp.org/API-Security/editions/2023/en/0xa5-broken-function-level-authorization/)
- MITRE — [CWE-285](https://cwe.mitre.org/data/definitions/285.html) · [CWE-862](https://cwe.mitre.org/data/definitions/862.html) · [CWE-200](https://cwe.mitre.org/data/definitions/200.html) (el que asigna el laboratorio, y que describe la consecuencia)
- OWASP — [Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html)
- *Method override* verificado en el código fuente el 2026-12-23: [`Request::getMethod()` de Symfony HttpFoundation](https://github.com/symfony/http-foundation/blob/7.4/Request.php) (la cabecera `X-HTTP-Method-Override` se consulta por defecto, el parámetro `_method` solo tras `enableHttpMethodParameterOverride()`, ambos únicamente si el método real es `POST`, y la coexistencia con `getRealMethod()`) · [`HiddenHttpMethodFilter` de Spring](https://github.com/spring-projects/spring-framework/blob/main/spring-web/src/main/java/org/springframework/web/filter/HiddenHttpMethodFilter.java) (`DEFAULT_METHOD_PARAM = "_method"` y `ALLOWED_METHODS` = `PUT`, `DELETE`, `PATCH`, `QUERY`)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
