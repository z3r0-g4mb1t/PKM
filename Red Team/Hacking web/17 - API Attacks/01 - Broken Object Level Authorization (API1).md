---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
  - IDOR
Descripción: "Dónde se esconde el identificador de objeto más allá de la URL, qué tipos de ID son realmente impredecibles y por dónde se filtran los que no puedes adivinar"
Fecha de actualización: 2026-12-23
Nota previa: "[[00 - Introducción a las API Attacks]]"
Nota siguiente: "[[02 - Broken Authentication (API2)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

`BOLA` (Broken Object Level Authorization) es el <mark style="background: #ADCCFFA6;">[[06 - Introducción a IDOR|IDOR]] de las APIs</mark> y el riesgo **nº1** del OWASP API Top 10. Un endpoint es vulnerable cuando comprueba que puedes usar **la función** pero no que el **objeto concreto** sea tuyo. Se materializa como `CWE-639: Authorization Bypass Through User-Controlled Key`.

Es el nº1 porque la comprobación que falta no se puede delegar: un middleware sabe si estás autenticado y qué rol tienes, pero <mark style="background: #FFB86CA6;">solo el código que carga el objeto sabe de quién es</mark>. Esa comprobación hay que escribirla endpoint por endpoint, y por eso se olvida.

# El caso base

Autenticados como supplier (`htbpentester1@pentestercompany.com`) en `/api/v1/authentication/suppliers/sign-in`, lo primero es situarse: quién soy y qué puedo hacer.

```text
GET /api/v1/suppliers/current-user   → companyID: b75a7c76-e149-4ca7-9c55-d9fc4ffa87be (Guid)
GET /api/v1/roles/current-user       → role: SupplierCompanies_GetYearlyReportByID
```

El rol autoriza `/api/v1/supplier-companies/yearly-reports/{ID}`, y ahí está el detalle: <mark style="background: #FFB8EBA6;">acepta `ID` como **entero**, no como el `Guid` que identifica a las compañías</mark>. Dos espacios de identificadores distintos en el mismo sistema es la señal más fiable que existe.

```json
{
  "supplierCompanyYearlyReport": {
    "id": 1,
    "companyID": "f9e58492-b594-4d82-a4de-16e4f230fce1",
    "year": 2020,
    "revenue": 794425112,
    "commentsFromCLevel": "Superb work! The Board is over the moon!..."
  }
}
```

El `companyID` devuelto no es el nuestro: <mark style="background: #FF5582A6;">estamos leyendo el informe financiero de otra compañía</mark>. **Así se confirma un BOLA**: no por recibir un `200`, sino porque el objeto devuelto declara un propietario que no eres tú. Si la respuesta no trae campo de propietario, hay que establecerlo de otra forma (crear un objeto propio y comparar).

El caso general del aislamiento entre clientes de un SaaS está en [[11b - Aislamiento multi-tenant e IDOR en SaaS]].

# Dónde se esconde el identificador

Buscar solo en la URL deja fuera la mayoría de los hallazgos. Por orden de **probabilidad de ser vulnerable**, que es casi el inverso de la visibilidad:

| Ubicación | Ejemplo | Por qué |
| - | - | - |
| **Cabecera** | `X-Account-Id: 42`, `X-Tenant: acme` | <mark style="background: #FF5582A6;">Nadie piensa en las cabeceras como entrada de usuario</mark>. Si existe, pruébala |
| **Cuerpo JSON anidado** | `{"order":{"customer":{"id":42}}}` | El validador mira el primer nivel; el ORM usa el anidado |
| **Array de operaciones** | `{"ids":[1,2,3]}`, endpoints `/batch` | El control se escribió para el caso singular |
| **Sub-recurso** | `/orders/7/items`, `/orders/7/invoice` | `/orders/7` está protegido y la ruta hija no |
| **Cuerpo de formulario o query** | `?userId=42` | Visible, pero a veces el servidor lo prefiere sobre el de la sesión |
| **Claim del JWT** | `{"tenant":"acme"}` | Si el token no está bien firmado, el ID lo pones tú ([[02 - Ataques a la verificación de firma JWT]]) |
| **Nombre de fichero** | `/files/invoice-00042.pdf` | El almacenamiento rara vez comprueba propiedad |
| **Mensaje WebSocket** | `{"subscribe":"account:42"}` | Fuera del alcance de casi todas las herramientas |
| **Ruta** | `/users/42` | El sitio obvio; normalmente el único protegido |

> [!tip]+ El patrón que más veces funciona
> **Añade el parámetro que la API no te pidió.** Si `/api/v1/orders` devuelve *tus* pedidos, prueba `/api/v1/orders?userId=42`, `?customerId=42`, `?companyId=<guid ajeno>` y las mismas claves en el cuerpo. Muchos backends construyen el filtro con lo que reciben y solo aplican el de la sesión **si el parámetro viene vacío**. Descubre los nombres aceptados con *Param Miner* o `Arjun` ([[16 - Arsenal de herramientas para pentesting de APIs]]).

# Qué identificadores son realmente impredecibles

"Usamos UUID, así que no hay IDOR" es el argumento habitual, y es falso dos veces: porque no todos los UUID son impredecibles y porque un ID no adivinable sigue siendo **filtrable**.

| Tipo | ¿Enumerable? |
| - | - |
| Entero secuencial | Trivial |
| `ULID` / Snowflake / `ObjectId` de Mongo | <mark style="background: #FFB86CA6;">Sí: llevan **timestamp** y contador</mark>. Un `ObjectId` es 4 bytes de tiempo + 5 de aleatorio + 3 de contador: acotando el tiempo, el espacio se reduce muchísimo |
| `UUIDv1` | **Sí**: es timestamp + MAC del host. Con un UUIDv1 conocido se predicen los vecinos |
| `UUIDv7` | Parcialmente: ordenable por tiempo por diseño |
| `UUIDv4` | No, si el generador es un CSPRNG. **Pero se filtra** |
| Hash del ID (`md5(42)`) | Sí: precalcula los primeros 100.000 |
| Email, slug, nombre | Sí: son adivinables u OSINT |

Y para el `UUIDv4`, la pregunta correcta no es "¿puedo adivinarlo?" sino **"¿dónde me lo dan?"**:

- **Endpoints de listado sin filtro** y buscadores: `/search?q=a` suele devolver objetos de todos.
- **Perfiles o contenido público**: un comentario, una reseña o un fichero compartido que incluye el `authorId`.
- **Flujos de invitación y de compartir**: aceptan un email y devuelven el ID del invitado.
- **Exportaciones e informes**, que vuelcan el modelo completo.
- **Notificaciones y webhooks**, que mandan el ID del objeto afectado.
- **Mensajes de error**: *"User 8a3f… already belongs to this organization"*.
- **Parámetros de expansión**: `?include=owner,members` (JSON:API, OData `$expand`) devuelven los objetos relacionados completos.

<mark style="background: #8000E1A6;">Un BOLA con UUID se reporta igual de alto</mark> si demuestras la cadena fuga → acceso. Lo que baja la severidad no es el tipo de ID: es que no exista ninguna forma de obtenerlo.

# Abuso masivo, y cómo demostrarlo sin pasarte

Con un ID entero, un bucle recorre el espacio entero:

```shell-session
$ for i in $(seq 1 20); do
    curl -s -X GET "http://TARGET/api/v1/supplier-companies/yearly-reports/$i" \
      -H 'accept: application/json' -H "Authorization: Bearer $JWT" \
    | jq -c '{id, companyID, revenue}'
  done
```

Copiar el `curl` que **Swagger genera** y añadirle el bucle, `-s` y `jq` es el atajo: te ahorra reconstruir cabeceras a mano.

> [!danger]+ Cuántos objetos extraer
> La tentación es volcar los 50.000 registros para "demostrar el impacto". No lo hagas: <mark style="background: #FF5582A6;">acabas con datos personales de terceros en tu disco</mark>, y eso es un problema legal tuyo, no del cliente. Lo correcto: **tres o cuatro objetos** que prueben que pertenecen a cuentas distintas, más una medición del espacio (el `id` más alto que responde, o el `X-Total-Count` de un listado). Eso demuestra "N objetos accesibles" sin tener N objetos. Captura la evidencia **redactando** los campos sensibles y dilo en el informe.

# Metodología

1. **Inventario de endpoints con identificador.** Del OpenAPI, del tráfico o del bundle. Cada uno es un candidato.
2. **Dos identidades del mismo tipo** (dos suppliers) y, si es SaaS, **dos tenants**. Crea objetos con cada una y anota sus IDs.
3. **Cruce sistemático**: cada petición de A, repetida con el token de B. Automatizado con [[13 - Herramientas para IDOR|Autorize o Auth Analyzer]], que es el primer barrido obligatorio.
4. **Sin token**, también: un endpoint que responde sin `Authorization` es un fallo mayor.
5. **Confirmar por el propietario** del objeto devuelto, no por el código de estado.
6. **Variar el método**: `GET /orders/7` puede estar protegido y `PATCH /orders/7` no ([[05 - Broken Function Level Authorization (API5)|BFLA]]).

La industrialización de este barrido —y por qué la matriz hay que construirla antes de probar nada— está en [[11 - Autorización a escala - la matriz rol x endpoint]].

# Prevención

El endpoint debe comparar, **en código**, el propietario del objeto con la identidad de la sesión (extraída del token validado, **nunca** de la petición). Pero la recomendación que de verdad arregla el problema es estructural:

- **Centralizar la autorización en la capa de acceso a datos**, no en cada controlador: un repositorio que recibe siempre el contexto del usuario y filtra por propietario por defecto. Lo que no filtra, no sale.
- **Row Level Security** en la base de datos como segunda capa: aunque el código se equivoque, el motor no devuelve la fila.
- **Identificadores aleatorios** (`UUIDv4`) como medida de *defensa en profundidad*, nunca como control: reducen la enumeración, no la autorización.
- **Tests automáticos de autorización** en CI: por cada endpoint, un test que lo invoque con una identidad ajena y espere `403`/`404`.

> [!warning]+ BOLA vs BFLA, la distinción que decide el CWE
> **BOLA** (API1): tienes el permiso de función y lo aplicas a objetos ajenos. **[[05 - Broken Function Level Authorization (API5)|BFLA]]** (API5): no tienes el permiso de función en absoluto. Si tenías el rol correcto y accediste a un objeto ajeno → BOLA, `CWE-639`. Si invocaste algo que tu rol no autoriza → BFLA, `CWE-285`/`CWE-862`. Importa porque el triage y la remediación son distintos: uno se arregla en la consulta, el otro en el control de acceso del endpoint.

Siguiente: [[02 - Broken Authentication (API2)|Broken Authentication]].

## Fuentes

- OWASP — [API1:2023 Broken Object Level Authorization](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/)
- MITRE — [CWE-639](https://cwe.mitre.org/data/definitions/639.html) · [CWE-285](https://cwe.mitre.org/data/definitions/285.html)
- [RFC 9562 — UUID](https://www.rfc-editor.org/rfc/rfc9562.html) (v1 con timestamp y MAC, v7 ordenable por tiempo) · [MongoDB ObjectId](https://www.mongodb.com/docs/manual/reference/bson-types/#objectid) (4 bytes de timestamp)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
