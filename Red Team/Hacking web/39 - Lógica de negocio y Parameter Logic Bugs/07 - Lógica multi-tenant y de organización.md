---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Multi-Tenant
Descripción: "El terreno nativo del logic bug en SaaS B2B: invitaciones, roles, transferencia de propiedad, límites de plan y el tenant_id que nunca debió ser escribible"
Fecha de actualización: 2026-12-21
Nota previa: "[[06 - Idempotencia, reintentos y webhooks]]"
Nota siguiente: "[[08 - Detección y metodología de la lógica de negocio]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

En una aplicación de consumo la unidad de aislamiento es el **usuario**. En SaaS B2B —que es la mayoría del bug bounty bien pagado— la unidad es la **organización** (*tenant*, *workspace*, *team*, *account*), y los usuarios pertenecen a ella con un **rol**. <mark style="background: #ADCCFFA6;">Eso añade una dimensión entera de reglas de negocio que no existe en el modelo de un solo usuario</mark>: quién puede invitar, quién puede cambiar el rol de quién, qué ve un invitado externo, qué pasa cuando el único dueño se va, y qué recursos son del usuario frente a cuáles son de la organización.

Es la familia con más superficie y menos cobertura en el material de formación, porque los cursos enseñan aplicaciones de un solo usuario. Y es donde el impacto es <mark style="background: #FFB86CA6;">cruce de datos entre clientes distintos</mark>, que para una empresa SaaS es el peor titular posible.

# El `tenant_id` como propiedad escribible

Lo primero y más barato, y conecta directamente con el [[01 - Parameter tampering y mass assignment|mass assignment]]: en un modelo multi-tenant, **la clave foránea del tenant es el perímetro de seguridad entero**. Si el binding del framework es abierto y el objeto tiene `organization_id`, `tenant_id`, `workspace_id` o `account_id`, puedes:

```http
POST /api/v1/documents HTTP/1.1
Content-Type: application/json

{"title":"nota","body":"x","organization_id":"<org de otra empresa>"}
```

...crear un objeto **dentro del tenant ajeno**, o moverle el tuyo. Las dos direcciones son interesantes: escribir en el tenant de otro es impacto directo; mover tu objeto a su tenant puede ser el primer paso para que su gente lo abra y dispare un [[01 - XSS Almacenado|XSS almacenado]] o una [[03 - Second-Order LFI|inyección de segundo orden]] en su contexto.

Pruébalo en el `POST` de creación tanto como en el `PATCH` de edición: <mark style="background: #FFB8EBA6;">es habitual que el `PATCH` filtre los campos y el `POST` no</mark>, o al revés, porque los escribió gente distinta en momentos distintos.

# Invitaciones: el flujo más roto del SaaS

El flujo de invitación toca identidad, autorización y estado a la vez, y casi nunca está bien. La batería de pruebas, de más a menos frecuente:

**Escalada en la propia invitación.** El formulario ofrece roles `member`/`viewer`, pero la petición manda el rol como parámetro. Cámbialo a `owner`/`admin`. Si el servidor no comprueba que *tu* rol te autoriza a conceder *ese* rol, te invitas a ti mismo como dueño desde una cuenta de miembro:

```http
POST /api/orgs/42/invitations HTTP/1.1
Content-Type: application/json

{"email":"yo+2@mail.tld","role":"owner"}
```

**Invitar a una organización que no es tuya.** Cambia el identificador de organización en la ruta o en el cuerpo por uno ajeno. Es un [[06 - Introducción a IDOR|IDOR]] sobre un endpoint de escritura con consecuencia de acceso: si cuela, te invitas tú al tenant de otra empresa.

**Confusión de destinatario al aceptar.** La invitación se emite para `victima@empresa.tld` y el token viaja por correo. Al aceptarla desde una sesión tuya, ¿comprueba el servidor que **tu** email coincide con el de la invitación? Muchas implementaciones solo validan que el token existe y vinculan la invitación a **quien esté logueado**. Si consigues un token de invitación ajeno (o es predecible, o se filtra en una respuesta de API), entras como esa persona.

**Invitación pendiente a un email que luego reclamas.** Secuencia: la organización invita a `exempleado@empresa.tld`, la invitación queda pendiente, la cuenta de correo se libera o el dominio caduca. Quien controle después ese buzón acepta la invitación. Variante más fina: la app normaliza los emails de forma distinta al emitir y al aceptar (mayúsculas, puntos en Gmail, sufijos `+alias`, caracteres Unicode equivalentes), de modo que `Victima@…` y `victima@…` se tratan como la misma al aceptar pero como distintas al validar quién puede.

**Reutilización del token.** ¿Se invalida la invitación al usarla? Si no, un token sirve para meter varias cuentas (→ [[06 - Idempotencia, reintentos y webhooks|idempotencia]]).

# Roles, propiedad y el invariante del último dueño

Las reglas de rol tienen invariantes que el código casi nunca comprueba todas:

| Invariante | Ataque si falta |
| - | - |
| Nadie se sube el rol a sí mismo | `PATCH /members/me {"role":"owner"}` |
| Nadie concede un rol superior al suyo | Un `admin` crea un `owner` |
| Nadie degrada ni expulsa a alguien de rol superior | Un `member` expulsa al dueño → organización secuestrada |
| Siempre queda al menos un dueño | Dejar la organización **sin** dueño: según la app, queda huérfana, se autoasigna al siguiente, o la toma quien pida |
| La transferencia de propiedad la inicia el dueño y la acepta el destino | Autotransferirte la propiedad, o transferírsela a alguien sin que acepte |

<mark style="background: #FF5582A6;">El de "siempre queda un dueño" es el que más sorpresas da</mark>: es un invariante de negocio puro, sin ninguna pinta de control de seguridad, y romperlo deja la organización en un estado que el código no contempla. A partir de ahí el comportamiento es indefinido, y lo indefinido es donde vive el bug.

Prueba también la **auto-expulsión del único dueño** y el borrado de la organización con recursos activos: muchos flujos de borrado dejan atrás objetos cuyo tenant ya no existe, y esos objetos a veces se vuelven accesibles globalmente.

# Límites de plan: donde el logic bug paga suscripciones

El plan es una regla de negocio pura y, por tanto, terreno de esta familia. Lo que se prueba:

- **Asientos (*seats*).** Si el plan da 5 usuarios, invita al sexto. ¿Lo bloquea el servidor o solo la interfaz? ¿Y si invitas 5 a la vez en paralelo ([[04 - Abuso de límites, descuentos y concurrencia de negocio|race]])? ¿Cuentan las invitaciones pendientes, los invitados externos, las cuentas de servicio?
- **Bajada de plan.** Baja de *enterprise* a *free* y comprueba qué sigue funcionando. Los recursos creados bajo el plan caro —proyectos extra, integraciones, SSO, retención de logs— a menudo **se quedan activos** porque el *downgrade* solo cambia una fila y no reconcilia el estado.
- **Funciones por *feature flag* en el cliente.** Si el front-end decide qué enseñar según un objeto de permisos que llega en la respuesta de `/api/me`, manipúlalo y mira si el **endpoint correspondiente** también comprueba el plan. Frecuentemente no: la comprobación está en la UI.
- **Trials.** Un *trial* por organización se renueva creando otra organización; uno por tarjeta, cambiando de tarjeta; uno por dominio, con un subdominio. Otra vez: <mark style="background: #FFB86CA6;">¿cuál es la **clave** del límite y puedo variarla?</mark>

# La joya: reclamación de dominio y auto-alta

Muchos SaaS ofrecen *"verifica tu dominio y cualquiera con un correo `@tudominio.com` se une automáticamente"*. Es una funcionalidad de comodidad con consecuencias de autorización enormes, y los dos extremos fallan:

- **Verificación débil del dominio.** Si la prueba de propiedad es un registro `TXT`, ¿se vuelve a comprobar con el tiempo o basta con haberla pasado una vez? ¿Vale un subdominio? ¿Se acepta un dominio de correo público (`gmail.com`, `outlook.com`) que te daría auto-alta sobre miles de cuentas?
- **Auto-alta sin consentimiento.** Si reclamas un dominio y los usuarios existentes con ese correo pasan a tu organización, puedes **absorber cuentas ajenas**. Y en el sentido inverso: un usuario que se registra con el correo corporativo acaba dentro de una organización que ve sus datos.

Esto se solapa con el [[00 - Fundamentos de Subdomain Takeover|subdomain takeover]] y con la identidad federada: si el SaaS confía en el dominio para el [[15 - OpenID Connect (OIDC) - de OAuth a la identidad federada|SSO]], controlar el dominio (o un subdominio abandonado que sirva para la verificación) es controlar la organización.

# Metodología: dos organizaciones, siempre

No se audita multi-tenancy con una sola cuenta. El montaje mínimo:

- **Dos organizaciones** tuyas (`A` y `B`), sin relación entre ellas.
- **Dentro de `A`, un usuario de cada rol**: dueño, admin, miembro, invitado externo.
- Un **recurso identificable** en cada una (un documento con un título único, para reconocerlo si aparece donde no debe).

Y luego, para **cada** endpoint: ejecutarlo con la sesión de `A` contra identificadores de `B`, y con la sesión del rol bajo de `A` contra los del rol alto. Eso es exactamente lo que automatiza **Autorize** en Burp (ver [[09 - Arsenal para lógica de negocio|el arsenal]]), y es la única forma realista de cubrir una API grande.

> [!important]+ Dónde mirar los sitios que todo el mundo olvida
> El aislamiento se implementa endpoint a endpoint, así que basta con que **uno** se olvide del `WHERE tenant_id = ?`. Los sospechosos habituales, por orden de acierto: <mark style="background: #FF5582A6;">búsqueda global, exportaciones (CSV/PDF), logs de auditoría, webhooks salientes, adjuntos y sus URLs prefirmadas, endpoints de *analytics*, la API pública, los endpoints de la app móvil</mark> y cualquier cosa bajo `/admin` o `/internal`. Son los que se añaden después, a menudo por otro equipo, y los que menos tests tienen. En whitebox, el patrón es buscar las consultas que **no** pasan por el *scope* o el repositorio con filtro de tenant — un `Model.find(id)` desnudo frente al `Model.where(tenant: current_tenant).find(id)` que usa el resto del código ([[02 - Variant analysis - de un bug a toda su familia|variant analysis]] encuentra la familia entera en cuanto tienes el primero).

> [!info]+ Fuentes
> - [OWASP API Security Top 10 — API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/) y [API5:2023 BFLA](https://owasp.org/API-Security/editions/2023/en/0xa5-broken-function-level-authorization/) — el vocabulario con el que se reportan estos hallazgos en APIs
> - [OWASP WSTG — Business Logic Testing (4.10)](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/)
> - [PortSwigger — Access control vulnerabilities](https://portswigger.net/web-security/access-control) para la parte de roles y escalada horizontal/vertical
