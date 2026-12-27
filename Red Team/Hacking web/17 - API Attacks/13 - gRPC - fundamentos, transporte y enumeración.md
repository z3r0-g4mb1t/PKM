---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - API
  - gRPC
Descripción: "Cómo viaja una llamada gRPC por HTTP/2, por qué el estado real va en los trailers y cómo reconstruir el contrato con reflexión o sin ella"
Fecha de actualización: 2026-12-23
Nota previa: "[[12 - API gateways, BFF y el perímetro de la API]]"
Nota siguiente: "[[14 - Ataques a gRPC, grpc-web y el puente HTTP]]"
Area: "[[API Attacks.base|API Attacks]]"
---

<mark style="background: #ADCCFFA6;">`gRPC` es un framework de llamada a procedimiento remoto que serializa con **Protocol Buffers** y transporta sobre **HTTP/2**</mark>. El contrato se escribe en un fichero `.proto` y de él se genera el código de cliente y servidor. Es el estándar de facto de la comunicación entre microservicios y aparece también en backends de apps móviles y, vía `grpc-web`, en el navegador.

Para el pentester, la diferencia con REST no es cosmética: el cuerpo es **binario**, el estado real **no está en el código HTTP**, y el contrato existe formalmente — lo que convierte el reconocimiento en un trabajo de recuperar ese contrato.

# Cómo viaja una llamada

Los detalles verificados contra la especificación (`PROTOCOL-HTTP2.md`):

| Elemento | Valor |
| - | - |
| Método | `:method POST`, siempre |
| Ruta | `:path /{paquete}.{Servicio}/{Metodo}` — <mark style="background: #FFB8EBA6;">sensible a mayúsculas</mark> |
| Content-Type | `application/grpc`, opcionalmente `+proto`, `+json` o un formato propio. Si no empieza por `application/grpc`, el servidor **debería** responder `415` |
| `te: trailers` | Obligatoria; sirve para detectar proxies incompatibles |
| `grpc-timeout` | Entero de hasta 8 dígitos + unidad (`H`, `M`, `S`, `m`, `u`, `n`). **Si falta, el servidor asume timeout infinito** |
| `grpc-encoding` | `identity`, `gzip`, `deflate`, `snappy` o propio |
| Metadatos binarios | Cabeceras acabadas en `-bin`, en base64 |

El cuerpo se divide en mensajes con prefijo de longitud:

```text
+------------------+----------------------------+---------------------+
| Compressed-Flag  |      Message-Length        |      Message        |
|     1 byte       |  4 bytes, big endian       |     N bytes         |
|   0 = plano      |  longitud del mensaje      |   protobuf          |
|   1 = comprimido |                            |                     |
+------------------+----------------------------+---------------------+
```

El flag solo puede valer `1` si se declaró `grpc-encoding`, y los límites de los frames `DATA` de HTTP/2 **no** coinciden con los de los mensajes: un mensaje puede partirse entre varios frames y varios mensajes caber en uno.

## El estado va en los trailers

Esta es la propiedad con más consecuencias de seguridad. La respuesta es siempre `:status 200` —incluso cuando la llamada falla— y el resultado real viaja en los **trailers** HTTP:

```text
:status 200
content-type: application/grpc
<DATA frames>
grpc-status: 7              ← en un HEADERS final con END_STREAM
grpc-message: Permission%20denied
```

La spec exige enviar `grpc-status` en los trailers **incluso cuando es `OK`**, y permite una respuesta *Trailers-Only* (cabeceras y trailers sin cuerpo) para errores inmediatos. `grpc-message` va en UTF-8 con *percent-encoding*, y los detalles estructurados en `grpc-status-details-bin` (base64), solo si el estado no es OK.

> [!warning]+ Por qué esto ciega a la defensa
> <mark style="background: #FF5582A6;">Todo intento fallido de autenticación o autorización se registra como un `200`</mark>. Un WAF que decide por código de estado, un panel que grafica tasas de error 4xx y un SIEM alimentado por logs de acceso del balanceador ven éxito constante mientras alguien enumera métodos. Para detectar un ataque a gRPC hay que instrumentar los **interceptores** del servidor o leer los trailers, y eso exige una configuración que casi nunca está puesta. Es la asimetría de telemetría más grande de todo el catálogo de esta área.

# Los 17 códigos de estado, y cómo se usan de oráculo

Verificados contra `statuscodes.md`:

| Nº | Nombre | Nº | Nombre |
| - | - | - | - |
| 0 | `OK` | 9 | `FAILED_PRECONDITION` |
| 1 | `CANCELLED` | 10 | `ABORTED` |
| 2 | `UNKNOWN` | 11 | `OUT_OF_RANGE` |
| 3 | `INVALID_ARGUMENT` | <mark style="background: #FFB86CA6;">12</mark> | <mark style="background: #FFB86CA6;">`UNIMPLEMENTED`</mark> |
| 4 | `DEADLINE_EXCEEDED` | 13 | `INTERNAL` |
| <mark style="background: #FFB86CA6;">5</mark> | <mark style="background: #FFB86CA6;">`NOT_FOUND`</mark> | 14 | `UNAVAILABLE` |
| 6 | `ALREADY_EXISTS` | 15 | `DATA_LOSS` |
| <mark style="background: #FFB86CA6;">7</mark> | <mark style="background: #FFB86CA6;">`PERMISSION_DENIED`</mark> | <mark style="background: #FFB86CA6;">16</mark> | <mark style="background: #FFB86CA6;">`UNAUTHENTICATED`</mark> |
| 8 | `RESOURCE_EXHAUSTED` | | |

Los cuatro marcados son el oráculo de enumeración, equivalente al `401`/`403`/`404` de REST:

- **`12 UNIMPLEMENTED`**: el método no existe en este servidor → el nombre está mal o el servicio no está registrado aquí.
- **`16 UNAUTHENTICATED`**: el método **existe** y falta credencial. <mark style="background: #8000E1A6;">Distinguirlo del 12 confirma la existencia de un método sin tener acceso</mark>.
- **`7 PERMISSION_DENIED`**: existe, estás autenticado, y no te corresponde → candidato a BFLA.
- **`5 NOT_FOUND`**: el método existe y el **objeto** no → candidato a BOLA por diferencia con un ID válido.

Un detalle útil de la documentación: siete códigos (`INVALID_ARGUMENT`, `NOT_FOUND`, `ALREADY_EXISTS`, `FAILED_PRECONDITION`, `ABORTED`, `OUT_OF_RANGE`, `DATA_LOSS`) **nunca los genera la librería**: si los ves, los ha escrito la aplicación. Son, literalmente, la lógica de negocio hablándote.

# Protocol Buffers: lo que el pentester necesita

En el cable, un mensaje protobuf es una secuencia de pares *(número de campo, tipo de cable)* seguidos del valor. **No viajan los nombres de los campos.** Consecuencias directas:

- Sin el `.proto`, un volcado binario no dice qué es cada cosa; hay que **inferir los tipos**, y el formato es ambiguo por diseño (un varint puede ser `int32`, `uint64`, `sint32` o `bool`; un campo con longitud puede ser `string`, `bytes`, un mensaje anidado o un array empaquetado).
- Los **campos desconocidos se ignoran en silencio** por defecto: añadir un campo inventado no da error, simplemente no hace nada. No sirve como sonda.
- Pero **los campos que el servidor sí conoce y el cliente no envía** son el equivalente al mass assignment: si el `.proto` del servidor tiene un campo `role` y el cliente nunca lo manda, mandarlo tú puede funcionar.

Los tipos de cable: `0` varint (`int32`, `bool`, `enum`), `1` 64 bits, `2` con longitud (`string`, `bytes`, mensajes), `5` 32 bits.

# Enumeración: recuperar el contrato

## Con reflexión activada

El servidor puede exponer un servicio que describe su propio esquema. Los nombres completos, verificados en el código:

- `grpc.reflection.v1.ServerReflection`, método `/grpc.reflection.v1.ServerReflection/ServerReflectionInfo`
- `grpc.reflection.v1alpha.ServerReflection` (la versión antigua, aún muy desplegada)

Permite listar los servicios y los métodos, y pedir los `FileDescriptorProto` por nombre de fichero, por símbolo o por extensión — es decir, **el `.proto` entero**. Con `grpcurl` (v1.9.4, 2026-08-31):

```shell-session
$ grpcurl -plaintext target:50051 list
grpc.reflection.v1alpha.ServerReflection
inlanefreight.orders.OrderService

$ grpcurl -plaintext target:50051 list inlanefreight.orders.OrderService
inlanefreight.orders.OrderService.GetOrder
inlanefreight.orders.OrderService.ListOrders
inlanefreight.orders.OrderService.DeleteOrder

$ grpcurl -plaintext target:50051 describe inlanefreight.orders.GetOrderRequest
$ grpcurl -plaintext -protoset-out out.protoset target:50051 describe inlanefreight.orders.OrderService
$ grpcurl -plaintext -proto-out-dir ./protos target:50051 describe inlanefreight.orders.OrderService
```

Guardar el descriptor (`-protoset-out`) o los `.proto` (`-proto-out-dir`) es el primer paso real: con ellos se trabaja aunque luego apaguen la reflexión, y alimentan al resto del arsenal.

Y una llamada, con `-d` para el cuerpo JSON y `-H` para los metadatos:

```shell-session
$ grpcurl -plaintext -H 'authorization: Bearer <jwt>' \
    -d '{"orderId": "7"}' target:50051 inlanefreight.orders.OrderService/GetOrder
```

Para exploración interactiva, **`grpcui`** (v1.5.4, 2026-09-02) levanta un formulario web con el esquema cargado: el equivalente de Swagger UI para gRPC.

> [!info]+ La reflexión no garantiza la lista completa
> La documentación es explícita: *un servidor no tiene obligación de devolver una lista completa de todos los métodos que soporta*. Un `list` vacío o corto no significa que no haya más superficie — significa que hay que buscarla por otro lado. Y, al contrario que en GraphQL, los documentos de gRPC **no dicen nada** sobre desactivar la reflexión en producción: que esté activa es lo normal, no una negligencia documentada.

## Sin reflexión

Cuando `list` devuelve `UNIMPLEMENTED` (código 12), el contrato está en otra parte:

| Fuente | Qué buscar |
| - | - |
| **APK de la app móvil** | Los `.proto` se compilan en clases generadas, con los nombres completos en claro. `jadx` + `grep` por `/paquete.Servicio/` |
| **Ficheros de descriptor** | `.pb`, `.protoset`, `descriptor.bin` desplegados junto al servicio o servidos por el gateway |
| **Bundle JS** (grpc-web) | Los clientes generados llevan las rutas de método literales |
| **El repositorio** | `.proto` públicos en GitHub, registros de esquemas (`buf.build`) |
| **La documentación del gateway** | Si hay transcodificación a REST, el mapeo revela los métodos ([[14 - Ataques a gRPC, grpc-web y el puente HTTP]]) |
| **Fuerza bruta** | Nombres por convención (`Get*`, `List*`, `Create*`, `Delete*`, `Admin*`) usando el oráculo 12 vs 16 |

Con el contrato en la mano, el siguiente paso son los ataques: [[14 - Ataques a gRPC, grpc-web y el puente HTTP]].

## Fuentes

- gRPC — [PROTOCOL-HTTP2.md](https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md) (forma de la petición, framing con prefijo de longitud, estado en trailers) · [statuscodes.md](https://github.com/grpc/grpc/blob/master/doc/statuscodes.md) (los 17 códigos y los que la librería nunca genera) · [server-reflection.md](https://github.com/grpc/grpc/blob/master/doc/server-reflection.md); todo verificado el 2026-12-23
- Nombres de servicio verificados en el código: [`reflection_grpc.pb.go`](https://github.com/grpc/grpc-go/blob/master/reflection/grpc_reflection_v1/reflection_grpc.pb.go) (`grpc.reflection.v1.ServerReflection`) y el [proto v1alpha](https://github.com/grpc/grpc/blob/master/src/python/grpcio_reflection/grpc_reflection/v1alpha/reflection.proto)
- Protocol Buffers — [Encoding](https://protobuf.dev/programming-guides/encoding/) (tipos de cable, ausencia de nombres)
- Versiones verificadas vía API de GitHub el 2026-12-23: [grpcurl](https://github.com/fullstorydev/grpcurl) v1.9.4 (2026-08-31) · [grpcui](https://github.com/fullstorydev/grpcui) v1.5.4 (2026-09-02)
