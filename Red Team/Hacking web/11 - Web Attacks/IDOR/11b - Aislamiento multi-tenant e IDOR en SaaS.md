---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - IDOR
Descripción: "Casi todo el mundo comprobó que el objeto pertenece al usuario; mucha menos gente comprobó que pertenece a su organización, y ese fallo cruza clientes"
Fecha de actualización: 2026-12-11
Nota previa: "[[11 - Encadenamiento de IDOR]]"
Nota siguiente: "[[12 - Detección, evasión y prevención de IDOR]]"
Area: "[[IDOR.base|IDOR]]"
---
En una aplicación SaaS hay **dos** comprobaciones de propiedad, no una: que el objeto pertenece al usuario, y que pertenece a la organización del usuario. <mark style="background: #FF5582A6;">La primera se implementa casi siempre; la segunda, mucho menos</mark>, porque se añadió cuando el producto ya existía y había que retro-encajarla en cada consulta.

El resultado es el fallo de control de acceso con peor impacto que existe en un producto comercial: <mark style="background: #FFB86CA6;">un cliente leyendo o modificando los datos de otro cliente</mark>. No es una fuga de datos personales de un usuario, es el incumplimiento del contrato con todos.

# Por qué el fallo aparece ahí

```mermaid
flowchart TD
    A["Petición: GET /api/documents/4815"] --> B["¿El documento 4815<br/>pertenece al usuario?"]
    B -->|"Comprobado"| C["¿Pertenece a la<br/>organización del usuario?"]
    C -->|"Comprobado"| D["Devolver"]
    C -->|"Olvidado"| E[("Fuga entre clientes")]
    B -->|"Olvidado"| F[("IDOR clásico")]
    style E fill:#ffcccc
    style F fill:#ffe8cc
```

La asimetría tiene una explicación de ingeniería que conviene entender porque te dice **dónde** mirar:

| Causa | Qué produce |
| - | - |
| El producto nació mono-tenant y el multi-tenant llegó después | Los endpoints antiguos filtran por usuario; los nuevos, por organización |
| El `tenant_id` se deriva de la sesión en el 95 % de las consultas | <mark style="background: #FFB8EBA6;">El 5 % restante lo acepta del cliente</mark>, y ahí está el bug |
| Hay funciones administrativas de organización | Un administrador de *tu* organización no debería poder actuar sobre otra, y la comprobación suele ser solo "¿eres admin?" |
| Los informes y las exportaciones agregan datos | El agregador consulta por rango y el filtro de organización se aplica al final, o no se aplica |
| Las migraciones y los *jobs* en lote corren sin sesión | Si un endpoint los dispara con parámetros, no hay sesión de la que derivar el `tenant_id` |

<mark style="background: #8000E1A6;">La tercera y la cuarta filas son donde apuntaría primero</mark>, porque el código administrativo y el de informes recibe mucho menos escrutinio que los flujos principales y suele tener permisos más amplios.

# Cómo se prueba

El requisito previo es distinto al del IDOR normal: hacen falta **dos organizaciones**, no dos usuarios. En la mayoría de SaaS se consigue registrando dos cuentas con correos distintos, porque el alta crea una organización nueva por defecto. Si el programa de bug bounty no lo permite explícitamente, hay que preguntar — <mark style="background: #FF5582A6;">y merece la pena preguntar, porque sin la segunda organización esta clase entera queda sin probar</mark>.

El procedimiento:

1. **Inventariar dónde aparece el identificador de organización**: `org_id`, `tenant_id`, `workspace_id`, `account_id`, `company`, un subdominio (`acme.app.com`), una cabecera (`X-Org-Id`, `X-Tenant`) o un claim del JWT.
2. **Sustituir el de B en la petición de A**, igual que con un IDOR normal.
3. **Y la variante que casi nadie prueba: dejar el identificador de A y cambiar solo el del objeto.** Si el endpoint resuelve el objeto por su ID sin cruzarlo con la organización, la comprobación de organización existe pero es decorativa.
4. **Quitar el identificador de organización.** A veces el valor por defecto es "todas".
5. **Probar el subdominio ajeno con la sesión propia.** Si la autorización se deriva del host y no del token, se cruza con solo cambiar la URL.

<mark style="background: #FFB86CA6;">El paso 3 es el hallazgo elegante</mark>: la petición parece legítima —tu organización es la tuya— y aun así devuelve un objeto ajeno. Un revisor que solo probó a cambiar el `org_id` concluyó que estaba protegido.

> [!important]+ El JWT con el `tenant_id` dentro
> Un patrón muy extendido: el identificador de organización va como *claim* del token, así que "no es manipulable". Tres cosas que comprobar antes de aceptarlo:
> - **¿Se valida la firma?** Prueba `alg: none` y la confusión de algoritmo ([[02 - Ataques a la verificación de firma JWT\|ataques a JWT]]).
> - **¿El backend lee el claim o el parámetro?** Si ambos viajan, envíalos **contradictorios**: el claim con tu organización y el parámetro con la ajena. <mark style="background: #FF5582A6;">Que exista el claim no significa que el código lo use</mark>.
> - **¿Caduca al cambiar de organización?** En productos con varias organizaciones por usuario, un token emitido para la organización A puede seguir siendo válido tras salir de ella.

# Tres superficies concretas

**URLs pre-firmadas de almacenamiento.** Un endpoint que te devuelve una URL firmada de S3 para descargar tu fichero. Si el endpoint genera la firma a partir de un identificador que tú envías, <mark style="background: #8000E1A6;">firma el objeto ajeno y te lo entrega</mark>: la firma autoriza *la petición a S3*, no a ti ante la aplicación. Y el fichero resultante es accesible sin sesión mientras la firma viva.

**WebSocket.** La autorización se hace en el *handshake* y los mensajes posteriores llevan identificadores de objeto. Si el servidor no reevalúa el permiso por mensaje —y a menudo no lo hace, por rendimiento— cualquier ID vale. El indicio: tras conectar, los mensajes no llevan token.

```json
{"action":"subscribe","channel":"org:OTRA_ORG:notifications"}
```

Suscribirse al canal de otra organización convierte el IDOR en una fuga **continua**, no puntual: recibes sus eventos en tiempo real mientras la conexión siga abierta.

**Endpoints de lote y GraphQL.** Validar el primer elemento del array y procesar todos es un error frecuente. Mezcla IDs de las dos organizaciones en la misma petición: si el primero es tuyo y pasa la validación, el resto puede colarse.

```json
{ "ids": ["TU_ID", "ID_AJENO_1", "ID_AJENO_2"] }
```

> [!warning]+ Cómo reportarlo para que no lo bajen de severidad
> Un IDOR entre organizaciones es `Critical` en casi cualquier escala, pero el informe tiene que dejar claro que **son dos clientes distintos** y no dos usuarios de la misma cuenta. Lo que lo sostiene:
> - Las **dos organizaciones identificadas** por nombre e ID, y que las creaste tú.
> - El dato concreto de la organización B leído desde la sesión de A, recortado.
> - Si el objeto es de negocio (una factura, un contrato, una conversación), **decirlo**: el triador no conoce el modelo de datos.
> - <mark style="background: #FF5582A6;">El alcance por conteo, no por volcado</mark>: "el patrón se reproduce en los endpoints X, Y y Z" vale más que mil registros descargados, y no genera un incidente.
>
> En CVSS, el argumento para `S:C` (*Scope: Changed*) es sólido aquí: la organización es una autoridad de seguridad distinta de la del atacante, y eso sube el vector un tramo entero — ver el cálculo en [[11 - Encadenamiento de IDOR|la nota anterior]].

La metodología de detección automatizada y la telemetría que delata esto están en [[12 - Detección, evasión y prevención de IDOR]].

> [!info]+ Fuentes de referencia
> - [OWASP API Security Top 10 — API1:2023 BOLA](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/) — la comprobación por objeto, que incluye el nivel de tenant.
> - [OWASP Top 10:2025 — A01 Broken Access Control](https://owasp.org/Top10/2025/A01_2025-Broken_Access_Control/)
> - [AWS — Presigned URLs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) — qué autoriza exactamente una firma y qué no.
> - [PortSwigger — Cross-site WebSocket hijacking y autorización en WebSocket](https://portswigger.net/web-security/websockets)
