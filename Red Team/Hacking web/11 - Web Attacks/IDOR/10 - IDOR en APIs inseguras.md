---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
Descripción: "El salto de leer a ejecutar: parámetros ocultos en el objeto serializado, mass assignment y por qué un control de acceso parcial no protege nada"
Fecha de actualización: 2026-12-11
Nota previa: "[[09 - Bypass de referencias codificadas]]"
Nota siguiente: "[[11 - Encadenamiento de IDOR]]"
Area: "[[IDOR.base|IDOR]]"
---
Hasta aquí el IDOR daba **lectura**. En APIs da también **escritura**, y eso cambia el impacto de "fuga de datos" a <mark style="background: #FFB86CA6;">ejecutar acciones como otro usuario</mark>: cambiarle el correo, resetear su contraseña, asignarse un rol. Es el salto de *object-level* a *function-level* de la taxonomía.

# La técnica central: leer el objeto, luego devolverlo

En *Edit Profile*, guardar lanza un `PUT` a `/profile/api.php/profile/1`:

```json
{
  "uid": 1,
  "uuid": "40f5888b67c748df7efba008e7c2f9d2",
  "role": "employee",
  "full_name": "Amy Lindon",
  "email": "a_lindon@employees.htb",
  "about": "A Release is like a boat..."
}
```

El formulario solo permite editar tres campos, pero la petición lleva seis. <mark style="background: #ADCCFFA6;">Esa diferencia es el hallazgo</mark>: `uid`, `uuid` y sobre todo `role` viajan en el cuerpo bajo control del cliente.

Y el método que lo revela generaliza a cualquier API, incluso cuando el front-end no envía el objeto completo:

1. **`GET` del objeto.** La API devuelve su representación serializada, normalmente con **más** campos de los que la interfaz muestra.
2. **Reenviar esa representación en el `PUT`/`PATCH`**, modificando uno.
3. Si el campo cambia, la API **acepta escritura sobre un campo que ningún formulario expone**.

<mark style="background: #FF5582A6;">El paso 1 es el que la gente se salta</mark>, y es gratis: el `GET` te dice exactamente qué propiedades existen en el modelo. Es la forma sistemática de encontrar el parámetro oculto, en vez de adivinar nombres (`is_admin`, `isAdmin`, `admin`, `role`, `permissions`…).

> [!important]+ El antipatrón: el privilegio bajo control del cliente
> <mark style="background: #FF5582A6;">Enviar el `role` en el cuerpo o en una cookie deja el nivel de acceso en manos del cliente</mark>. Si el back-end no reautoriza el cambio del lado servidor, un usuario puede asignarse cualquier rol.
>
> La clase tiene nombre propio en el mundo de las APIs: escribir en una propiedad que no te corresponde es [[03 - Broken Object Property Level Authorization (API3)\|BOPLA / Mass Assignment (API3:2023)]], e invocar una función que no te corresponde es [[05 - Broken Function Level Authorization (API5)\|BFLA (API5:2023)]]. El object-level puro es [[01 - Broken Object Level Authorization (API1)\|BOLA (API1:2023)]]. Los tres aparecen juntos tan a menudo que conviene probar los tres en cada endpoint.

# La batería de ataques, y qué enseña cada fallo

Aquí el back-end **sí** tiene controles parciales, y leer con atención qué bloquea cada uno es lo que da el mapa:

| Intento | Petición | Respuesta | Qué revela |
| - | - | - | - |
| Suplantar `uid` | `PUT /profile/1` con `"uid": 2` | `uid mismatch` | Compara el `uid` del cuerpo con el de la ruta |
| Editar a otro | `PUT /profile/2` con `"uid": 2` | `uuid mismatch` | Exige el `uuid` correcto de la víctima |
| Crear usuario | `POST /profile/N` | `Creating new employees is for admins only` | Autoriza por el `role` que viaja en la cookie |
| Borrar usuario | `DELETE /profile/N` | `Deleting employees is for admins only` | Igual |
| Escalar rol | `PUT` con `"role": "admin"` | `Invalid role` | Valida el **nombre** del rol contra una lista |

Los cinco fallan. Y cada mensaje de error <mark style="background: #8000E1A6;">no es un muro, es una especificación de lo que te falta</mark>:

```text
"uuid mismatch"  → necesito el uuid de la víctima
"Invalid role"   → necesito el nombre exacto de un rol privilegiado
```

<mark style="background: #FFB8EBA6;">Un mensaje de error que distingue "dato incorrecto" de "no autorizado" es una fuga de información en sí mismo</mark>: te dice que el control existe y qué espera. Un back-end bien hecho devuelve `404` indistinguible para un objeto que no te pertenece, sin pistas sobre por qué.

# Por qué la aplicación no es segura

Probamos las escrituras y no probamos el `GET`. <mark style="background: #FFB86CA6;">Si el `GET` de la API no tiene control de acceso, devuelve el `uuid` de cualquier usuario y los nombres de rol reales</mark> — exactamente las dos piezas que los cinco intentos reclamaban.

```mermaid
flowchart LR
    A["Escrituras<br/>PUT · POST · DELETE"] -->|"controladas"| B["Bloqueadas"]
    C["Lectura<br/>GET"] -->|"sin control"| D["uuid + roles válidos"]
    D --> E["Las escrituras<br/>ya tienen lo que faltaba"]
    E --> F[("Account takeover")]
    style B fill:#e0ffe0
    style D fill:#ffe0e0
```

> [!info]+ La lección de arquitectura
> Un control de acceso **parcial** da una falsa sensación de seguridad y en la práctica no aporta nada. Validar `uid` y `uuid` en las escrituras es trabajo serio de ingeniería, y <mark style="background: #FF5582A6;">un único `GET` sin proteger lo anula entero</mark>, porque entrega los secretos en los que se apoyaba la validación.
>
> La invariante que hay que exigir en un informe: la autorización se comprueba **por objeto y por verbo**, en todos los endpoints. Si la comprobación de un verbo depende de que el atacante no conozca un valor, ese valor es un secreto — y los secretos no viajan en respuestas de API.

# Qué probar en cada endpoint de API

| Prueba | Qué busca |
| - | - |
| `GET` del objeto ajeno | BOLA puro |
| `PUT`/`PATCH` sobre el objeto ajeno | Escritura cruzada |
| Devolver el objeto completo con un campo extra (`role`, `is_admin`, `balance`, `verified`) | Mass assignment / BOPLA |
| El mismo endpoint sin el campo de identidad | A veces aplica un valor por defecto, y a veces el del administrador |
| `PUT` donde el front usa `PATCH` (y al revés) | Un verbo puede tener menos validación que el otro |
| El endpoint con un rol inferior | BFLA |
| La versión anterior de la API (`/v1/`) | La validación se añadió solo en la nueva |

<mark style="background: #FFB8EBA6;">La quinta fila sorprende a menudo</mark>: `PATCH` y `PUT` suelen estar implementados por funciones distintas, escritas en momentos distintos, y solo una recibió la comprobación.

El encadenamiento que convierte estos cinco fallos en un takeover completo está en [[11 - Encadenamiento de IDOR]], y el tratamiento de estos mismos fallos desde el lado API —dónde se esconde el identificador más allá de la URL, qué IDs son realmente impredecibles y por dónde se filtran los que no puedes adivinar— en [[01 - Broken Object Level Authorization (API1)]].

Cuando el objetivo no es una API REST sino una gRPC, el identificador viaja dentro de un mensaje binario que ningún WAF inspecciona: [[14 - Ataques a gRPC, grpc-web y el puente HTTP]].

> [!info]+ Fuentes de referencia
> - [OWASP API Security Top 10 — API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/) · [API3:2023 BOPLA](https://owasp.org/API-Security/editions/2023/en/0xa3-broken-object-property-level-authorization/) · [API5:2023 BFLA](https://owasp.org/API-Security/editions/2023/en/0xa5-broken-function-level-authorization/)
> - [PortSwigger — Access control vulnerabilities](https://portswigger.net/web-security/access-control)
> - [OWASP — Mass Assignment Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Mass_Assignment_Cheat_Sheet.html)
> - HTB Academy — *Web Attacks* (módulo base, 2021)
