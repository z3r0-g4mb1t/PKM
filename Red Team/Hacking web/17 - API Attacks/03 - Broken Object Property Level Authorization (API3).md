---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "Las dos caras del binding automático: la respuesta que devuelve el modelo entero y el PATCH que lo acepta entero, con las técnicas para descubrir propiedades ocultas"
Fecha de actualización: 2026-12-23
Nota previa: "[[02 - Broken Authentication (API2)]]"
Nota siguiente: "[[04 - Unrestricted Resource Consumption (API4)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

`BOPLA` (Broken Object Property Level Authorization) ataca las **propiedades** de un objeto, no el objeto entero. Agrupa dos subclases que son la misma causa vista desde los dos lados:

- <mark style="background: #ADCCFFA6;">**Excessive Data Exposure**</mark> (`CWE-213`): la respuesta devuelve propiedades que el usuario no debería ver.
- <mark style="background: #ADCCFFA6;">**Mass Assignment**</mark> (`CWE-915`): la petición permite **modificar** propiedades fuera del alcance autorizado.

La causa común: <mark style="background: #FFB86CA6;">exponer el modelo de dominio completo en vez de un DTO acotado</mark>, en la serialización (salida) y en el *binding* (entrada).

# Por qué pasa: el binding automático

Ningún desarrollador escribe `usuario.rol = peticion.rol`. Lo que escribe es una línea que el framework expande:

| Framework | La línea que lo causa | Lo correcto |
| - | - | - |
| ASP.NET Core | `[FromBody] SupplierCompany model` sobre la entidad de dominio | Un DTO con solo los campos editables |
| Rails | `User.update(params[:user])` | `params.require(:user).permit(:name, :email)` |
| Django REST | `fields = '__all__'` | Lista explícita de `fields` |
| Spring | `@ModelAttribute User user` | `@JsonIgnore` / DTO dedicado |
| Mongoose / Express | `Object.assign(doc, req.body)` | *Pick* explícito de claves |

En todos los casos, <mark style="background: #8000E1A6;">el framework hace lo razonable: mapear el JSON al objeto</mark>. El fallo es usar la entidad de dominio como contrato de la API.

# Excessive Data Exposure

Como customer con los roles `Suppliers_Get`/`Suppliers_GetAll`, es normal poder ver datos de suppliers. Pero `GET /api/v1/suppliers` devuelve, además de `id`, `companyID` y `name`, los campos `email` y `phoneNumber`:

```json
{ "id": "...", "companyID": "...", "name": "ACME Corp",
  "email": "sales@acme.htb", "phoneNumber": "+34..." }
```

<mark style="background: #FF5582A6;">Esos campos no deberían llegar al customer</mark>: con ellos contacta al supplier directamente y compra fuera del marketplace, saltándose la comisión. El impacto no es "fuga de datos": es **pérdida de ingresos**, y así es como hay que escribirlo en el informe.

## Dónde mirar

El patrón general es que **el front filtra y la API no**. Qué revisar en cada respuesta:

- Campos que la UI **no pinta en ninguna parte**: compara la respuesta con la pantalla.
- Nombres sospechosos: `email`, `phone`, `passwordHash`, `salt`, `ssn`, `dob`, `internalNotes`, `createdBy`, `ipAddress`, `stripeCustomerId`, `*Token`, `*Secret`.
- **Flags booleanos** (`isVerified`, `isInternal`, `hasPaid`): además de filtrar, te dicen qué campos existen para el mass assignment.
- **Clientes distintos devuelven cosas distintas**: la app móvil y el panel de administración suelen llamar a los mismos endpoints con más privilegio y <mark style="background: #FFB8EBA6;">reciben más campos</mark>. Compara las tres respuestas.
- **Parámetros de expansión**: `?include=owner`, `$expand=` (OData), `?fields=*`. Pedir más de lo que la UI pide es gratis.

# Mass Assignment

Como supplier con rol `SupplierCompanies_Update`, `GET /api/v1/supplier-companies/current-user` muestra el campo `isExemptedFromMarketplaceFee: 0`. Y el `PATCH` lo acepta:

```http
PATCH /api/v1/supplier-companies HTTP/1.1
Authorization: Bearer <JWT>
Content-Type: application/json

{ "isExemptedFromMarketplaceFee": 1 }
```

Al reconsultar, vale `1`: <mark style="background: #8000E1A6;">la empresa deja de pagar la comisión de cada venta</mark>. Impacto económico directo y cuantificable — otra vez, eso es lo que hay que escribir, no "se puede modificar un campo".

## Las técnicas para encontrar las propiedades aceptadas

**1. Devolver el objeto entero.** La más efectiva y la menos usada: coge la respuesta completa del `GET`, cámbiale **un** campo sospechoso y mándala como `PATCH`/`PUT`. El binding acepta lo que reconoce e ignora el resto. Una petición y pruebas todo el modelo a la vez; si el campo cambia, ya sabes cuál era.

```shell-session
$ curl -s -H "Authorization: Bearer $JWT" https://target/api/v1/supplier-companies/current-user \
  | jq '.supplierCompany | .isExemptedFromMarketplaceFee = 1' > body.json
$ curl -s -X PATCH -H "Authorization: Bearer $JWT" -H 'Content-Type: application/json' \
    --data @body.json https://target/api/v1/supplier-companies
```

**2. El error locuaz.** Muchos frameworks responden `422` o `400` **enumerando** los campos que no reconocen, o quejándose del tipo de uno que sí: ambas respuestas confirman qué acepta. Mándale un campo basura y lee la queja.

**3. El esquema, si existe.** El OpenAPI del endpoint de escritura lista las propiedades; compáralo con el del endpoint de lectura. <mark style="background: #FF5582A6;">La diferencia entre lo documentado y lo aceptado es el hallazgo</mark>: los frameworks aceptan lo que el modelo tenga, lo documente el esquema o no.

**4. Descubrimiento de parámetros**: *Param Miner* (Burp) y `Arjun` prueban miles de nombres y detectan cuáles alteran la respuesta.

**5. Los nombres de siempre**, cuando no hay nada mejor: `role`, `roles`, `isAdmin`, `is_staff`, `admin`, `permissions`, `verified`, `emailVerified`, `balance`, `credit`, `price`, `discount`, `quantity`, `status`, `tenantId`, `organizationId`, `ownerId`, `userId`, `createdAt`.

## Mass assignment anidado y por tipo

Dos variantes que el control del primer nivel no cubre:

```json
{ "name": "ACME", "owner": { "id": 1, "role": "admin" } }
```

Si el ORM persiste la relación en cascada (`include`, `nested attributes`, `save(cascade)`), el campo privilegiado entra por el objeto hijo aunque el padre esté filtrado.

Y el **type juggling** sobre la propiedad: `"isAdmin": "false"` (una cadena no vacía es *truthy* en JS y PHP), `"isAdmin": 1`, `"role": ["user","admin"]`, `"price": -10`, `"price": 0.001`. Si el campo no está filtrado pero sí validado, el tipo es el siguiente vector.

> [!important]+ Cómo distinguirlo de un BOLA
> Si modificas **tu** objeto pero un campo que no te corresponde → BOPLA/mass assignment. Si modificas el objeto de **otro** → [[01 - Broken Object Level Authorization (API1)|BOLA]]. Y si las dos cosas a la vez, se reporta como **cadena**, porque la severidad es mucho mayor: cambiar el `role` de otra cuenta no es lo mismo que cambiar el tuyo. En GraphQL este bug es especialmente visible porque la introspección publica los `inputFields` aceptados ([[08 - Mutations y escalada de privilegios]]).

# Prevención

- **DTO de entrada y de salida**, distintos y explícitos. Nunca el modelo de dominio como contrato.
- **Allowlist en el binding** (`permit`, lista de `fields`, `[Bind]`), jamás denylist: un campo nuevo en el modelo entra solo en la denylist que nadie actualizó.
- **Los campos de privilegio se fijan en el servidor**: `role`, `balance`, `verified`, `price` se calculan o se leen de la sesión, no del cuerpo.
- **Tests de serialización** en CI: por cada endpoint, un test que afirme el conjunto **exacto** de campos devueltos. Es lo que impide que un campo nuevo del modelo se filtre en el siguiente despliegue.
- **Rechazar propiedades desconocidas** (`additionalProperties: false` en el esquema) en vez de ignorarlas en silencio: convierte el mass assignment en un `400`.

Siguiente: [[04 - Unrestricted Resource Consumption (API4)|Unrestricted Resource Consumption]].

## Fuentes

- OWASP — [API3:2023 BOPLA](https://owasp.org/API-Security/editions/2023/en/0xa3-broken-object-property-level-authorization/) · [Mass Assignment Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Mass_Assignment_Cheat_Sheet.html)
- MITRE — [CWE-213](https://cwe.mitre.org/data/definitions/213.html) · [CWE-915](https://cwe.mitre.org/data/definitions/915.html)
- [Arjun](https://github.com/s0md3v/Arjun) · Burp — *Param Miner*
- HTB Academy — *API Attacks* (borrador de partida, 2024)
