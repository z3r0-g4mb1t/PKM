---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
Descripción: "Leer para obtener lo que falta y escribir con ello: el patrón leak → mass assignment → privesc → ATO, y cómo se puntúa una cadena en lugar de sus eslabones"
Fecha de actualización: 2026-12-11
Nota previa: "[[10 - IDOR en APIs inseguras]]"
Nota siguiente: "[[11b - Aislamiento multi-tenant e IDOR en SaaS]]"
Area: "[[IDOR.base|IDOR]]"
---
Los cinco ataques directos de la nota anterior fallaron por falta de **datos**, no por falta de permisos: hacía falta el `uuid` de la víctima y el nombre de un rol válido. <mark style="background: #FFB86CA6;">La solución es encadenar el IDOR de lectura con el de escritura</mark>: leer para obtener lo que falta, escribir con ello.

Es el patrón que convierte un informe `Medium` en uno `Critical`, y es como se encuentran la mayoría de los hallazgos altos en programas maduros.

# Paso 1: el `GET` sin control

La única "autorización" de la petición era la cookie `role=employee`; no hay ningún token ligado al objeto concreto. Con otro `uid`:

```json
{
  "uid": "2",
  "uuid": "4a9bd19b3b8676199592a346051f950c",
  "role": "employee",
  "full_name": "Iona Franklyn",
  "email": "i_franklyn@employees.htb",
  "about": "It takes 20 years to build a reputation..."
}
```

IDOR de *information disclosure* confirmado, y <mark style="background: #FF5582A6;">con él el `uuid` que las escrituras exigían</mark>.

# Paso 2: escribir sobre otro usuario

Con el `uuid` correcto, el `PUT` a `/profile/api.php/profile/2` ya no da error. Eso abre dos ataques de distinta naturaleza:

| Acción | Resultado |
| - | - |
| Cambiar el `email` de la víctima al propio y pedir recuperación de contraseña | <mark style="background: #8000E1A6;">Account takeover</mark> sin tocar su contraseña |
| Inyectar un payload en el campo `about` | [[01 - XSS Almacenado\|XSS almacenado]] dirigido, que se ejecuta cuando la víctima abre su perfil |

El segundo es el que más impacto añade en una cadena larga: un XSS almacenado en el perfil de un **administrador** ejecuta en su sesión, y eso ya no es escalada lateral sino vertical.

# Paso 3: enumerar roles y escalar

Con lectura sobre todos los usuarios, se barre buscando roles distintos. Aparece uno:

```json
{
  "uid": "X",
  "uuid": "a36fa9e66e85f2dd6f5e13cad45248ae",
  "role": "web_admin",
  "full_name": "administrator",
  "email": "webadmin@employees.htb"
}
```

Ya tenemos el nombre exacto: `web_admin`. Antes, `"role": "admin"` devolvía `Invalid role` simplemente porque el nombre no existía — <mark style="background: #FFB8EBA6;">el control nunca fue de autorización, solo de validación de formato</mark>. Se aplica a nuestro propio perfil:

```json
{ "uid": "1", "uuid": "40f5888b67c748df7efba008e7c2f9d2", "role": "web_admin" }
```

Sin error. <mark style="background: #FFB86CA6;">El back-end valida que el rol exista, no que tengamos derecho a asignárnoslo</mark>. Tras refrescar, ya se pueden crear y borrar usuarios.

```mermaid
flowchart LR
    A["GET /profile/2<br>IDOR de lectura"] --> B["Fuga: uuid y roles<br>de todos los usuarios"]
    B --> C["Descubre el rol real<br>web_admin"]
    C --> D["PUT /profile/1<br>role=web_admin<br>mass assignment"]
    D --> E[("Admin: crear y borrar<br>usuarios · takeover total")]
```

# El catálogo de cadenas

Esta no es la única forma. Las combinaciones que más aparecen, con el eslabón que las dispara:

| Punto de partida | Encadena con | Resultado |
| - | - | - |
| IDOR de lectura que filtra un `uuid` o un token | Escritura que lo exigía | Takeover del objeto ajeno |
| IDOR de escritura sobre el campo `email` | Flujo de recuperación de contraseña | ATO sin credenciales |
| IDOR de escritura sobre un campo que se renderiza | [[01 - XSS Almacenado\|XSS almacenado]] en la sesión de un administrador | Escalada vertical |
| IDOR que filtra una clave de API o un webhook secreto | Autenticación como el servicio | Acceso por una vía que no registra sesiones |
| IDOR sobre un objeto "invitación" o "compartición" | Añadirse a un recurso ajeno | Persistencia con permisos legítimos |
| IDOR sobre una plantilla o configuración | [[00 - Motores de plantillas e introducción a SSTI\|SSTI]] o [[00 - Introducción a Command Injection\|inyección]] en el procesador | RCE |
| IDOR sobre un objeto de fichero | [[00 - Introducción a los File Upload Attacks\|subida]] con ruta ajena | Sobrescritura de ficheros de otros |

<mark style="background: #8000E1A6;">El reflejo que entrena la tabla</mark>: ante un dato filtrado, la pregunta no es "¿esto es sensible?" sino "¿qué puerta abre este dato que estaba cerrada?".

# Cómo se puntúa y se reporta una cadena

El error habitual es reportar el eslabón más fácil de describir. La severidad es la del **final de la cadena**, y conviene sostenerla con un vector explícito.

Para esta cadena —usuario autenticado de rol bajo que acaba con privilegios de administración—:

```text
CVSS:3.1/AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:N  →  8.1 (High)
```

| Métrica | Valor | Razón |
| - | - | - |
| `PR:L` | Low | <mark style="background: #FFB8EBA6;">Hace falta una cuenta</mark>, aunque sea del rol más bajo y de registro libre |
| `UI:N` | None | La víctima no hace nada |
| `AC:L` | Low | Sin condiciones especiales: dos peticiones |
| `S:U` | Unchanged | Administrador y usuario están bajo la misma autoridad de seguridad |
| `C:H`/`I:H` | High | Lectura y escritura sobre los datos de todos |

Si el rol obtenido cruza una frontera de seguridad —administración de la plataforma sobre datos de **otros clientes** en un SaaS multi-tenant— el `S:C` está justificado y el vector sube a **9.6 (Critical)**. <mark style="background: #FF5582A6;">Esa es una discusión que conviene ganar en el informe</mark>, porque es la diferencia entre dos tramos de pago.

> [!important]+ La estructura del informe de una cadena
> 1. **Resumen en una frase** con el impacto final, no con el primer eslabón: *"cualquier usuario registrado puede obtener privilegios de administración en dos peticiones"*.
> 2. **La cadena numerada**, con la petición y la respuesta exactas de cada paso, y el dato concreto que cada paso aporta al siguiente.
> 3. **La causa raíz por eslabón**, que es lo que el equipo de desarrollo necesita: falta la comprobación de propiedad en el `GET`; falta reautorizar el cambio de `role` en el `PUT`.
> 4. **El impacto demostrado**, no el hipotético: lo que efectivamente hiciste con dos cuentas tuyas.
>
> Y el límite: <mark style="background: #FF5582A6;">paras cuando la cadena demuestra el impacto, no cuando se agota</mark>. Haberse hecho administrador ya es el informe; borrar usuarios reales desde esa cuenta no añade severidad y sí añade un incidente.

> [!warning]+ Buscar la cadena, no el bug suelto
> El dato que filtra un IDOR casi siempre alimenta otro ataque. La mayoría de hallazgos `High` y `Critical` en programas maduros son cadenas, porque <mark style="background: #FFB86CA6;">las vulnerabilidades individuales obvias ya las encontró alguien</mark>. Lo que queda son las combinaciones, que requieren entender la aplicación — y eso es justamente lo que ninguna herramienta hace.

Cierran el sub-tema la [[12 - Detección, evasión y prevención de IDOR|detección y prevención]] y las [[13 - Herramientas para IDOR|herramientas]].

> [!info]+ Fuentes de referencia
> - [PortSwigger — Access control vulnerabilities](https://portswigger.net/web-security/access-control)
> - [OWASP API Security — API5:2023 BFLA](https://owasp.org/API-Security/editions/2023/en/0xa5-broken-function-level-authorization/)
> - [CVSS v3.1 Specification Document](https://www.first.org/cvss/v3.1/specification-document) — definición de `Scope` y de `Privileges Required`; el vector de arriba está calculado con sus fórmulas.
> - HTB Academy — *Web Attacks* (módulo base, 2021)
