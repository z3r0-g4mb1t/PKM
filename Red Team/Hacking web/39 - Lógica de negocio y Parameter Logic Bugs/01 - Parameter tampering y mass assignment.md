---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Mass-Assignment
Descripción: "Manipular parámetros que la interfaz no deja tocar, y el mass assignment (autobinding) que deja escribir campos internos como is_admin enviándolos sin más"
Fecha de actualización: 2026-12-03
Nota previa: "[[00 - Introducción a la lógica de negocio]]"
Nota siguiente: "[[02 - Fallos de flujo y máquina de estados]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---
---

El **parameter tampering** es el logic bug más directo: cambiar en la petición un valor que la interfaz presenta como fijo (un precio en un campo oculto, un `role` deshabilitado, un `userId` prerelleno) y comprobar si el servidor lo re-valida. Su forma más peligrosa y sistemática es el **mass assignment** (también *autobinding* o *object injection* en algunos frameworks): <mark style="background: #ADCCFFA6;">cuando el framework mapea **automáticamente** todos los campos del cuerpo de la petición a los atributos de un objeto del modelo, incluidos los que no estaban en el formulario</mark>.

# Parameter tampering clásico

El patrón: la app confía en un valor que viajó al cliente y vuelve. Casos típicos:

- **Precio en el cliente**: un carrito que manda `price=19.99` en la petición de compra. Cámbialo a `price=0.01`. Si el back-end no recalcula el precio desde su propia base de datos, pagas lo que digas. (Fue un clásico de las integraciones de pago que confiaban en el importe devuelto por el redirect de PayPal.)
- **Identificador de propietario**: `POST /profile` con `user_id=123` oculto. Cámbialo al de otra persona → se solapa con [[06 - Introducción a IDOR|IDOR]].
- **Campo deshabilitado**: un `<select>` de plan `disabled` que no se envía; añádelo tú con el plan premium.

<mark style="background: #FFB86CA6;">Regla de oro: cualquier dato que decide precio, cantidad, identidad o privilegio y que **viaja por el cliente** debe re-derivarse en el servidor</mark>. Si no, es tampering.

# Mass assignment — el autobinding que escribe de más

Los frameworks modernos, por comodidad, convierten el cuerpo JSON/form en un objeto del modelo de una sola llamada:

```ruby
# Rails — el patrón vulnerable
@user = User.new(params[:user])   # mapea TODO lo que venga en params[:user]
```

Si el modelo `User` tiene un atributo `is_admin`, `balance` o `verified`, y tú mandas:

```http
POST /api/users HTTP/1.1
Content-Type: application/json

{"username":"z3r0","password":"x","is_admin":true,"balance":99999}
```

...el framework los asigna **todos**, porque no hay una lista de campos permitidos. <mark style="background: #FFB86CA6;">Enviar un campo que no existe en el formulario pero sí en el modelo</mark> te da escritura sobre el estado interno. El caso histórico es <mark style="background: #FFB86CA6;">Egor Homakov contra GitHub (2012)</mark>: añadió su clave pública a un repo ajeno vía mass assignment de la relación de `public_keys`.

# Cómo lo expresa cada framework (saber dónde mirar en whitebox)

| Stack | Sink vulnerable | Mitigación (lo que buscas que FALTE) |
| - | - | - |
| **Rails** | `Model.new(params[:x])` sin `permit` | `params.require(:x).permit(:a,:b)` (strong params) |
| **Spring (Java)** | binding directo del request al bean/entidad | `@InitBinder` + `setAllowedFields(...)` / DTO dedicado |
| **Django** | `ModelForm` con `fields = '__all__'` | `fields = ['a','b']` explícito |
| **Node / Express** | `Object.assign(user, req.body)`, `new Model(req.body)` | lista blanca de campos / `pick()` |
| **Laravel** | `Model::create($request->all())` con `$guarded = []` | `$fillable = [...]` |
| **.NET** | model binding a la entidad EF directa | *bind include/exclude* o ViewModel/DTO |

<mark style="background: #8000E1A6;">El antipatrón común es siempre el mismo: enlazar la petición directamente contra la entidad de persistencia en lugar de contra un DTO con campos acotados.</mark> En [[02 - Variant analysis - de un bug a toda su familia|variant analysis]] y en el whitebox, `grep` por estos sinks encuentra la familia entera.

# Descubrimiento en blackbox

- **Compara** la respuesta de `GET /api/me` (qué campos devuelve el objeto: `role`, `credit`, `emailVerified`) y pruébalos como **entrada** en el `PUT`/`POST` correspondiente. Lo que el objeto expone suele ser escribible.
- Prueba nombres canónicos: `is_admin`, `admin`, `role`, `isActive`, `verified`, `balance`, `discount`, `price`, `status`, `approved`.
- Observa sufijos de ORM: enviar relaciones anidadas (`"roles":[{"id":1}]`) a veces reasigna asociaciones.

> [!warning]+ El cliente nunca es el control
> Campos `hidden`, `disabled`, `readonly` y validación JavaScript son **UX, no seguridad**. Burp los ignora por completo. Un parámetro que "no se puede cambiar" en el navegador se cambia en Repeater en un segundo. Confiar en el cliente es, él solo, la causa raíz de casi todo este bloque. Cross-link: esto se investiga también desde el código en [[02 - Variant analysis - de un bug a toda su familia|variant analysis]] y es pariente de la [[01 - Deserialización insegura - de dato a ejecución de código|object injection]] cuando el binding alcanza objetos ejecutables.

> [!info]+ Fuentes
> - [OWASP — Mass Assignment Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Mass_Assignment_Cheat_Sheet.html)
> - [OWASP API Security Top 10 — API6:2023 (ties a mass assignment)](https://owasp.org/API-Security/editions/2023/en/0xa6-unrestricted-access-to-sensitive-business-flows/)
> - Egor Homakov — *How I hacked GitHub* (2012)
