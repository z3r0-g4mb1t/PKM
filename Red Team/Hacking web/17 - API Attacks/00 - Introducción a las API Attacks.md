---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
  - Tipo/Introduccion
Descripción: "Por qué una API se rompe de forma distinta a una web, qué modelo de identidad trae cada estilo y por qué las tres vulnerabilidades de autorización dominan el catálogo"
Fecha de actualización: 2026-12-29
Nota previa: ""
Nota siguiente: "[[01 - Broken Object Level Authorization (API1)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Una <mark style="background: #ADCCFFA6;">`API` es el contrato por el que dos sistemas intercambian datos y funciones</mark>. En una arquitectura de 2026 eso no es un componente más: **es la aplicación**. El front web, la app móvil, el panel de administración y las integraciones B2B son clientes distintos de la misma API, y <mark style="background: #FFB86CA6;">todos ellos están bajo control del atacante</mark>.

Esa es la diferencia estructural con el pentest web clásico, y la que explica el catálogo entero de vulnerabilidades:

| Web clásica | API |
| - | - |
| La UI acota lo que el usuario puede pedir | No hay UI: el cliente construye la petición que quiera |
| El servidor renderiza y decide qué mostrar | El servidor devuelve objetos; **el cliente decide qué pinta** |
| La superficie se descubre navegando | La superficie se descubre leyendo el contrato o adivinando |
| Una sesión con estado en el servidor | *Stateless*: <mark style="background: #8000E1A6;">cada petición lleva su identidad y debe autorizarse por sí sola</mark> |

La tercera fila es de donde sale el *excessive data exposure* (el front filtra, la API no). La cuarta es de donde sale todo lo demás: si cada petición tiene que autorizarse por separado, basta con que a una se le olvide.

# Los estilos de API, y qué cambia en cada uno

No es taxonomía: cada estilo trae su propio modelo de identidad y su propia superficie.

**REST** es el dominante. Recursos identificados por URL, operaciones por verbo HTTP, respuestas JSON. Para el atacante, tres consecuencias: el **identificador del objeto está en la URL** (lo que hace el BOLA trivial de probar), el **verbo es parte del control de acceso** (y por tanto del bypass: [[04 - Detección, evasión y prevención de Verb Tampering|verb tampering]]), y <mark style="background: #FFB8EBA6;">no existe una especificación que obligue a nada</mark> — "REST" describe un estilo, así que cada API inventa sus convenciones y sus fallos.

**GraphQL** mueve todo a un endpoint y un verbo: el control por URL deja de discriminar y la autorización baja a nivel de campo. Tiene área propia ([[00 - Introducción a GraphQL]]).

**gRPC** usa Protocol Buffers sobre HTTP/2. El cuerpo es binario, así que la mitad de las herramientas web no lo entienden, y la autorización es por **método** (`/paquete.Servicio/Metodo`). Dos notas propias: [[13 - gRPC - fundamentos, transporte y enumeración]] y [[14 - Ataques a gRPC, grpc-web y el puente HTTP]].

**SOAP** es XML con contrato formal (`WSDL`). *Legacy* no significa muerto: significa poco auditado, y arrastra toda la superficie de parsers XML ([[00 - Introducción a Web Services y APIs]]).

**WebSocket y SSE** son el transporte de lo que se actualiza en vivo. Lo relevante: <mark style="background: #FF5582A6;">el handshake WebSocket no está sujeto a la Same-Origin Policy</mark> y los controles del canal HTTP no se aplican ahí ([[00 - Introducción a los WebSockets]]).

**Webhooks** invierten la dirección: es la API del cliente la que recibe. Eso cambia el modelo de confianza entero y es lo que trata [[10 - Unsafe Consumption of APIs (API10)]].

# Cómo viaja la identidad (y qué implica para el test)

Antes de buscar fallos de autorización hay que saber **qué** autoriza cada petición. Esto decide qué clases de bug son siquiera posibles:

| Mecanismo | Implicación para el test |
| - | - |
| **Cookie de sesión** | Única combinación que habilita [[01 - Fundamentos y defensas de CSRF\|CSRF]]. El navegador la adjunta sola |
| **`Authorization: Bearer <JWT>`** | Sin CSRF. Pero el token es **autocontenido**: hay que atacarlo ([[01 - Introducción a JWT\|JWT]]) y comprobar qué *claims* usa el backend para autorizar |
| **API key** en cabecera | Estática, de larga vida y a menudo **en el bundle del cliente**. Comprueba su *scope*: muchas no tienen ninguno |
| **OAuth 2.0 / OIDC** | La superficie es el flujo, no el token ([[16 - Ataques a OpenID Connect y OAuth moderno]]). Revisa `scope`: `read:own` vs `read:all` |
| **mTLS** | Poco común de cara a internet; habitual entre servicios. Si llegas al canal interno, suele no haber nada más |

El trabajo de reconocimiento más rentable de todos es **decodificar el token y mapear sus claims contra el comportamiento**: si el backend autoriza por `role` del JWT, el ataque es forjar el token; si autoriza consultando la base de datos por `sub`, el ataque es el BOLA. <mark style="background: #8000E1A6;">Son dos pentests distintos y la pista está en el token</mark>.

# OWASP API Security Top 10

Es la taxonomía de referencia, y conviene fijar su estado con fecha porque se confunde constantemente con la lista web: <mark style="background: #FFB8EBA6;">la edición vigente del **API** Security Top 10 es la de **2023**</mark> — verificado el 2026-12-23 contra el proyecto de OWASP, que no ha publicado edición 2025 ni 2026. Lo que sí se publicó en noviembre de 2025 es el **OWASP Top 10 (web) 2025**, que es otra lista y no sustituye a esta.

| Riesgo | Qué es |
| - | - |
| [[01 - Broken Object Level Authorization (API1)\|API1 · BOLA]] | Acceder a objetos de otros usuarios (el [[06 - Introducción a IDOR\|IDOR]] de las APIs) |
| [[02 - Broken Authentication (API2)\|API2 · Broken Authentication]] | Bypass o debilidad de la autenticación |
| [[03 - Broken Object Property Level Authorization (API3)\|API3 · BOPLA]] | Leer o modificar propiedades que no te corresponden |
| [[04 - Unrestricted Resource Consumption (API4)\|API4 · Resource Consumption]] | Sin límites → DoS y coste económico |
| [[05 - Broken Function Level Authorization (API5)\|API5 · BFLA]] | Invocar funciones que no te corresponden |
| [[06 - Unrestricted Access to Sensitive Business Flows (API6)\|API6 · Business Flows]] | Automatizar un flujo legítimo hasta dañar el negocio |
| [[07 - Server-Side Request Forgery (API7)\|API7 · SSRF]] | La API pide URLs sin validar |
| [[08 - Security Misconfiguration (API8)\|API8 · Misconfiguration]] | Configuración, cabeceras, CORS, *request smuggling* |
| [[09 - Improper Inventory Management (API9)\|API9 · Inventory]] | Versiones y entornos viejos expuestos |
| [[10 - Unsafe Consumption of APIs (API10)\|API10 · Unsafe Consumption]] | Confiar en las APIs que consumes |

> [!important]+ Tres de las diez son el 80 % de los hallazgos
> **API1 (BOLA)**, **API5 (BFLA)** y **API3 (BOPLA)** son fallos de autorización, y son los que de verdad pagan en bug bounty. La razón es estructural, no estadística: <mark style="background: #FF5582A6;">la autorización es lo único que ningún escáner puede comprobar por ti</mark>, porque requiere saber **quién debería** poder hacer qué, y eso no está en ninguna especificación. El resto del catálogo —inyección, misconfiguración, límites— lo detecta una herramienta. La autorización no.
>
> La forma sistemática de atacarlas no es endpoint por endpoint: es construir la **matriz rol × endpoint × objeto** y buscar las desviaciones. Eso es [[11 - Autorización a escala - la matriz rol x endpoint]].

# El laboratorio de referencia

Las notas de explotación usan el *Inlanefreight E-Commerce Marketplace* de HTB: una API REST multi-tenant con `RBAC`. Cuatro detalles que se repiten en todas:

- **`JWT`** obtenido en el endpoint de sign-in y enviado como `Authorization: Bearer <JWT>`.
- **Swagger UI** en `/swagger`: documenta más de 60 endpoints y los invoca. Es el mapa de la superficie.
- **Roles con el nombre del endpoint**: el rol `Suppliers_GetAll` autoriza `/api/v1/suppliers`. Esa convención hace trivial razonar sobre qué *debería* poder hacer cada usuario — y detectar cuándo puede más.
- **Dos tenants**: `@pentestercompany.com` (suppliers) y `@hackthebox.com` (customers). Romper esa segregación es el objetivo.

# El flujo de un pentest de API

```mermaid
flowchart LR
    A["1 · Superficie<br>docs, tráfico, bundle,<br>fuerza bruta, histórico"] --> B["2 · Identidad<br>claims, roles, tenants,<br>scopes"]
    B --> C["3 · Autorización<br>BOLA · BFLA · BOPLA<br>(el grueso)"]
    C --> D["4 · Inyección y<br>misconfiguración"]
    D --> E["5 · Límites y<br>lógica de negocio"]
    E --> F["6 · Informe:<br>riesgo OWASP + CWE"]
```

Las dos primeras fases están tratadas a fondo en el área de reconocimiento, y no las repito aquí: el **descubrimiento de endpoints** en [[23 - APIs web e identificación de endpoints]] y el **fuzzing con el oráculo de códigos de estado y el *method override*** en [[24 - Fuzzing de APIs]]. Lo que esta área cubre es de la fase 3 en adelante, más el perímetro que las envuelve ([[12 - API gateways, BFF y el perímetro de la API]]) y lo que el defensor ve mientras tanto ([[15 - Detección y evasión en APIs]]).

Empezamos por la reina: [[01 - Broken Object Level Authorization (API1)|BOLA]].

## Fuentes

- OWASP — [API Security Top 10 (2023)](https://owasp.org/API-Security/editions/2023/en/0x11-t10/) y [API Security Project](https://owasp.org/www-project-api-security/): edición vigente verificada el 2026-12-23 · [OWASP Top 10 (web) 2025](https://owasp.org/Top10/) como lista distinta
- OWASP — [WSTG — API Testing](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/12-API_Testing/)
- Corey Ball — *Hacking APIs* (No Starch Press)
- HTB Academy — *API Attacks* (borrador de partida, 2024)

> [!info]+ El procedimiento completo
> El procedimiento completo, con el orden de ataque y el criterio de abandono, está en [[17 - Playbook de pentesting de APIs]].
