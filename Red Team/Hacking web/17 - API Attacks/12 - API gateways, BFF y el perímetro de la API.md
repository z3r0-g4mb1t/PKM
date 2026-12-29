---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "Qué se rompe cuando la autorización vive en el gateway y no en el servicio: cabeceras de confianza inyectables, acceso directo al origen y el patrón BFF"
Fecha de actualización: 2026-12-29
Nota previa: "[[11 - Autorización a escala - la matriz rol x endpoint]]"
Nota siguiente: "[[13 - gRPC - fundamentos, transporte y enumeración]]"
Area: "[[API Attacks.base|API Attacks]]"
---

En cualquier API de tamaño real, la petición atraviesa varios componentes antes de llegar al código de negocio. <mark style="background: #ADCCFFA6;">Un `API gateway` centraliza autenticación, rate-limiting, enrutado y observabilidad</mark> para que cada microservicio no tenga que implementarlos. El problema de seguridad es inmediato: **si el gateway hace el control, el servicio asume que ya está hecho**.

```mermaid
flowchart LR
    C["Cliente"] --> E["CDN / WAF"]
    E --> L["Balanceador"]
    L --> G["API Gateway<br>authn · rate-limit · routing"]
    G --> B["BFF / agregador"]
    B --> S1["Servicio A"]
    B --> S2["Servicio B"]
    S1 -.->|"este tramo<br>suele ser http en claro<br>y sin autorización"| S2
```

Cuatro parsers distintos, cuatro sitios donde la autorización *podría* estar y uno solo donde de verdad está. Ahí es donde se trabaja.

# Ataque 1: llegar al servicio sin pasar por el gateway

Es el fallo de mayor impacto, porque <mark style="background: #FF5582A6;">anula todos los controles de golpe</mark>: si el servicio solo escucha a su gateway por convención y no por configuración, alcanzarlo directamente deja la API entera sin autenticación.

Cómo se encuentra el origen:

- **Histórico de DNS y *certificate transparency***: el `A` que apuntaba a la IP real antes de meter el CDN sigue en los archivos. `crt.sh` lista certificados emitidos para `origin.target.com`, `api-direct.target.com`, `internal-api.target.com`.
- **Buscadores de dispositivos**: una consulta en Shodan o Censys por el certificado o por un cuerpo de respuesta característico localiza el host que lo sirve sin el CDN delante.
- **El propio servicio se delata**: una cabecera `X-Kong-Upstream-Status`, un `Server:` distinto o una IP en un mensaje de error.
- **Otro puerto en el mismo host**: el gateway en el `443` y el servicio en el `8080`.
- **Desde dentro**: una [[07 - Server-Side Request Forgery (API7)|SSRF]] habla con los servicios por su nombre interno de Kubernetes (`http://orders.default.svc.cluster.local:8080`), donde no hay gateway ni TLS.

La comprobación es trivial una vez tienes el candidato: la misma petición, con `Host:` del dominio público, enviada a la IP del origen. Si responde sin token, está.

# Ataque 2: inyectar las cabeceras de confianza

El gateway autentica y le cuenta al servicio **quién es el usuario** usando cabeceras. Las de Kong, verificadas en su código fuente:

| Cabecera | Contenido |
| - | - |
| `X-Consumer-ID`, `X-Consumer-Custom-ID` | Identificador del consumidor autenticado |
| <mark style="background: #FFB86CA6;">`X-Consumer-Username`</mark> | Su nombre — lo que muchos servicios usan **como identidad** |
| `X-Credential-Identifier` | La credencial usada |
| `X-Consumer-Groups`, `X-Authenticated-Groups` | <mark style="background: #FF5582A6;">Los grupos: el vector de escalada directa</mark> |
| `X-Anonymous-Consumer` | Marca que la petición entró por el consumidor anónimo |
| `X-Forwarded-Host`, `X-Forwarded-Path`, `X-Forwarded-Prefix` | Reconstrucción de la URL original |
| `X-Host-Override` | Sobrescribe el `Host` hacia el upstream. Prueba de [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta\|routing]] y de *host header injection* en una cabecera que casi nadie filtra |
| `X-Kong-Request-Id` | Correlador. No es un vector, pero **su presencia en la respuesta confirma Kong** en una sola petición |

Otros productos usan nombres equivalentes: `X-Authenticated-User`, `X-User-Id`, `X-Remote-User`, `X-Auth-Request-Email` (oauth2-proxy), `X-MS-CLIENT-PRINCIPAL` (Azure).

<mark style="background: #FFB8EBA6;">El fingerprint sale de la respuesta, no de la petición</mark>: Kong devuelve `X-Kong-Proxy-Latency`, `X-Kong-Upstream-Latency` y `X-Kong-Request-Id`, y añade `Via` y `Server`. Dos de esas cabeceras de latencia juntas identifican el producto antes de probar nada, y de paso separan el tiempo del gateway del tiempo del servicio — útil para distinguir un rechazo del gateway de uno de la aplicación.

El fallo aparece cuando el gateway **no elimina** las cabeceras que manda el cliente antes de poner las suyas. Entonces:

```http
GET /api/v1/orders HTTP/1.1
Host: api.target.com
Authorization: Bearer <token_de_usuario_normal>
X-Consumer-Username: admin
X-Authenticated-Groups: admins
```

Si llega al servicio y este confía en la cabecera, <mark style="background: #8000E1A6;">la autorización la escribe el atacante</mark>. Y combinado con el ataque 1 es todavía más simple: hablando directamente con el servicio, basta con inventarse la cabecera, sin token ninguno.

> [!tip]+ Cómo se prueba sin saber qué gateway hay
> Manda cada candidata con un valor que puedas reconocer y observa **cualquier** cambio: un campo distinto en la respuesta, otro idioma, otro conjunto de resultados, un error nuevo. No esperes un `200` donde había un `403`: muchas veces el síntoma es que el servicio registra o devuelve el valor que inyectaste, y eso ya confirma que lo lee. Merece la pena probar también `X-Original-URL` y `X-Rewrite-URL`, que en algunos despliegues **reescriben la ruta después** de que el control de acceso haya mirado la original.

# Ataque 3: discrepancias de ruta y de parsing

El gateway enruta por la ruta; el servicio la interpreta. Si normalizan distinto, la regla "todo `/admin/*` requiere rol" se evade:

| Variante | Por qué funciona |
| - | - |
| `/api/v1/./admin`, `/api/v1/foo/../admin` | El gateway no resuelve `.`/`..`; el servidor de aplicación sí |
| `/api/v1%2fadmin` | La barra codificada no casa con el patrón de la regla, pero el framework la decodifica |
| `/Api/V1/Admin` | Regla sensible a mayúsculas, framework insensible (típico en .NET) |
| `/api/v1/admin;foo=bar` | Parámetros de ruta: Tomcat ignora el `;…`, la regla no |
| `//api/v1/admin` | Doble barra que no casa con el patrón |
| `/api/v1/admin.` o `/api/v1/admin/` | Punto o barra final que el backend normaliza |

El tratamiento completo, con el porqué de cada parser, está en [[11 - Bypass en el perímetro - proxies, middleware y confusión de ruta]]. Y cuando la discrepancia es en el **framing** de la petición y no en la ruta, estamos en [[06 - Introducción a HTTP Request Smuggling|request smuggling]] — explícitamente dentro de `CWE-444` y de la categoría [[08 - Security Misconfiguration (API8)|API8]].

# Ataque 4: el plano de gestión

Los gateways separan el tráfico (*data plane*) de su propia configuración (*control plane*), y el segundo rara vez tiene autenticación de fábrica porque se presupone en red privada. La **Admin API de Kong** escucha en el `:8001` (y `:8444` con TLS): quien la alcanza puede crear rutas, desactivar plugins de autenticación y enrutar tráfico a donde quiera. El equivalente existe en todos: consolas de Apigee, de Tyk, el dashboard de Hasura, el endpoint de administración de Envoy. <mark style="background: #FF5582A6;">Un plano de gestión expuesto no se explota: se usa</mark>.


> [!warning]+ Ataque 5: hacer que el gateway deje de inspeccionar
> Los cuatro anteriores engañan al gateway. El quinto hace que se aparte: un proxy que cree haber tunelizado la conexión **deja de aplicar políticas** y pasa a copiar bytes en crudo. En Envoy —y por tanto en Istio y en todo lo construido sobre él— bastaba con que la respuesta llevase `Upgrade: websocket` y `Connection: Upgrade`, sin exigir el `101` del estándar, así que <mark style="background: #FF5582A6;">una inyección de cabecera en la aplicación bastaba para anular el `AuthorizationPolicy` de la malla</mark> (`CVE-2024-23326`, corregido en Envoy 1.27.6 / 1.28.4 / 1.29.5 / 1.30.2). Desarrollo en [[25 - De la cabecera al middleware - cache compartida y bypass de service mesh]].

# El patrón BFF

Un `Backend for Frontend` es un servicio intermedio dedicado a **un** cliente (web, móvil), que agrega llamadas y adapta las respuestas. En seguridad se promueve por el *token handler pattern*: el navegador recibe solo una **cookie** `HttpOnly` y el token de acceso real vive en el BFF.

Qué mejora y qué empeora:

| Mejora | Empeora |
| - | - |
| El token no está en JavaScript: un [[00 - Introducción a XSS\|XSS]] ya no lo roba | <mark style="background: #FFB8EBA6;">Vuelve la cookie, y con ella el [[01 - Fundamentos y defensas de CSRF\|CSRF]]</mark>: hay que exigir `SameSite` y token anti-CSRF |
| Un solo punto para refrescar y revocar sesiones | El BFF **custodia tokens de todos los usuarios**: una SSRF o una lectura de ficheros ahí es un compromiso masivo |
| El cliente ve menos campos (menos *excessive data exposure*) | El BFF suele llamar a los servicios con **su propia credencial privilegiada**, así que la autorización por objeto depende de que la implemente él |

Esa última fila es donde está el bug: si el BFF recibe `GET /bff/orders/{id}`, pide el pedido al servicio con su credencial de servicio y lo devuelve sin comprobar de quién es, tienes un [[01 - Broken Object Level Authorization (API1)|BOLA]] **perfecto** — el servicio autorizó al BFF, no al usuario.

# Prevención

- **Autorizar en el servicio**, no solo en el perímetro. El gateway es defensa en profundidad, nunca el único control.
- **Eliminar en el gateway** todas las cabeceras de identidad que vengan del cliente, con una allowlist de lo que se propaga.
- **mTLS o un token firmado** en el tramo gateway↔servicio, para que el servicio verifique criptográficamente quién le habla en vez de confiar en una cabecera de texto.
- **Red cerrada al origen**: el servicio solo acepta conexiones del gateway, por grupo de seguridad o política de red, no por convención.
- **Una sola normalización de ruta**, idealmente en el componente que también autoriza; y pruebas de las variantes de la tabla en CI.
- **Plano de gestión en red privada**, autenticado, y con las credenciales por defecto cambiadas.
- En un **BFF**: autorización por objeto en el propio BFF, y tratarlo como el activo de mayor valor del despliegue.

Siguiente: [[13 - gRPC - fundamentos, transporte y enumeración|gRPC]], el estilo de API que casi ninguna herramienta web entiende.

## Fuentes

- Cabeceras de Kong verificadas el 2026-12-23 en el código fuente: [`kong/constants.lua`](https://github.com/Kong/kong/blob/master/kong/constants.lua) — las once de la tabla salen del bloque `HEADERS` de ese fichero: `X-Consumer-ID`, `X-Consumer-Custom-ID`, `X-Consumer-Username`, `X-Credential-Identifier`, `X-Consumer-Groups`, `X-Authenticated-Groups`, `X-Anonymous-Consumer`, `X-Forwarded-Host/Path/Prefix`, `X-Host-Override`, más las de respuesta `X-Kong-Proxy-Latency`, `X-Kong-Upstream-Latency`, `X-Kong-Upstream-Status` y `X-Kong-Request-Id`
- Kong — [Admin API](https://developer.konghq.com/gateway/admin-api/) (puertos 8001/8444)
- OWASP — [Microservices Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Microservices_Security_Cheat_Sheet.html) · [Microservices based Security Arch Doc](https://cheatsheetseries.owasp.org/cheatsheets/Microservices_based_Security_Arch_Doc_Cheat_Sheet.html)
- Curity — [The Token Handler Pattern](https://curity.io/resources/learn/the-token-handler-pattern/) (base del BFF moderno)
