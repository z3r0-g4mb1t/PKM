---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
  - gRPC
Descripción: "Autorización por método, inyección a través de protobuf que ningún WAF inspecciona, grpc-web en Burp y el puente REST que duplica la superficie"
Fecha de actualización: 2026-12-23
Nota previa: "[[13 - gRPC - fundamentos, transporte y enumeración]]"
Nota siguiente: "[[15 - Detección y evasión en APIs]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Con el contrato recuperado ([[13 - gRPC - fundamentos, transporte y enumeración]]), los ataques a gRPC son los mismos de siempre con dos agravantes propios: <mark style="background: #FFB86CA6;">ningún producto de seguridad perimetral entiende protobuf</mark>, y el estado real viaja en los trailers, así que nadie ve los fallos.

# Autorización: el terreno donde gRPC está peor

gRPC no tiene un modelo de autorización. Lo habitual es un **interceptor** que valida el token y, a partir de ahí, comprobaciones escritas método a método. Eso reproduce exactamente el patrón de "atributo por endpoint" de REST, con su fallo característico: el método al que se le olvidó la comprobación.

La diferencia es que aquí <mark style="background: #8000E1A6;">tienes la lista completa de métodos</mark>. Donde en REST hay que adivinar la superficie, la reflexión te la entrega entera, así que la matriz de [[11 - Autorización a escala - la matriz rol x endpoint|autorización a escala]] se puede construir **exhaustiva**:

```shell-session
$ grpcurl -plaintext target:50051 list \
  | grep -v '^grpc\.' \
  | while read svc; do grpcurl -plaintext target:50051 list "$svc"; done > methods.txt
```

Y después, cada método con cada identidad, leyendo el oráculo de códigos: `12` no existe, `16` existe y falta credencial, `7` existe y no te toca, `0` <mark style="background: #FF5582A6;">hallazgo</mark>.

Para el **BOLA** no cambia nada conceptual: los identificadores van en campos del mensaje (`order_id`, `user_id`), y la pregunta sigue siendo si el servidor comprueba la propiedad. Lo que cambia es que esos campos están **dentro del binario**, y ahí es donde se complica.

# Inyección a través de protobuf

Este es el argumento que hay que llevar al informe. Una API REST pasa por un WAF que inspecciona JSON y query strings con reglas gestionadas. Una API gRPC pasa por el mismo WAF, que ve <mark style="background: #FF5582A6;">un cuerpo `application/grpc` binario que no sabe decodificar</mark>. El resultado: un `' OR 1=1--` dentro de un campo `string` de protobuf llega íntegro al backend.

```shell-session
$ grpcurl -plaintext -H 'authorization: Bearer <jwt>' \
    -d '{"nameFilter": "laptop'\'' OR 1=1 -- "}' \
    target:50051 inlanefreight.products.ProductService/CountByName
```

El payload es idéntico al de [[08 - Security Misconfiguration (API8)|la SQLi del laboratorio]]; lo que cambia es que nada lo filtra por el camino. Lo mismo vale para [[00 - Introducción a Command Injection|command injection]], [[01 - Introducción a la NoSQL injection|NoSQLi]] y [[00 - Motores de plantillas e introducción a SSTI|SSTI]]. El tipado fuerte de protobuf protege del *type juggling*, **no** de la concatenación en el backend.

> [!tip]+ El campo que el cliente nunca manda
> El equivalente al [[03 - Broken Object Property Level Authorization (API3)|mass assignment]]: compara el mensaje de petición del `.proto` con lo que el cliente legítimo envía. <mark style="background: #FFB8EBA6;">Todo campo declarado que el cliente no usa es un candidato</mark> — `role`, `is_admin`, `tenant_id`, `price_override`. Los campos **desconocidos** se ignoran en silencio y no sirven de sonda, pero los conocidos y no usados sí se aplican. La reflexión te da el `.proto` del servidor, así que la comparación es directa.

# grpc-web: donde gRPC entra en Burp

El navegador no habla gRPC nativo, así que existe `grpc-web`, pensado para que **un proxy traduzca** entre ambos (Envoy o `grpcwebproxy` en el despliegue típico). Lo relevante, verificado contra `PROTOCOL-WEB.md`:

| Propiedad | Detalle |
| - | - |
| Content-Type | `application/grpc-web`, `application/grpc-web+proto`, `+json`, `+thrift`. Si falta el formato, el receptor asume `+proto` |
| Variante de texto | `application/grpc-web-text` (`+proto`, `+thrift`): el stream en **base64**. El cliente la pide con `Accept: application/grpc-web-text` |
| Trailers | Van **dentro del cuerpo**: el bit más significativo del primer byte del frame marca el tipo — `10000000b` (`0x80`) trailer sin comprimir, `10000001b` (`0x81`) comprimido |
| Formato del trailer | Pares clave-valor como un bloque de cabeceras HTTP/1 sin el salto final, y <mark style="background: #FFB8EBA6;">siempre en minúsculas</mark> |
| Versión HTTP | Cualquiera: *"no dependency on HTTP/2 specific framing"*. Funciona sobre HTTP/1.1 |
| User-Agent | El protocolo prohíbe usar `User-Agent` (lo pone el navegador) y define `X-User-Agent` |

Para el pentest, esas propiedades lo cambian todo: <mark style="background: #8000E1A6;">sobre HTTP/1.1 y con el cuerpo en base64, la petición es manipulable en Repeater como cualquier otra</mark>. El puente es, de hecho, la vía más cómoda de atacar un backend gRPC desde una web.

## El arsenal de grpc-web

**`gRPC-Web Coder`** (el antiguo `grpc-pentest-suite`, reescrito sobre la Montoya API y publicado en el BApp Store; último push 2026-10-24) es la herramienta de referencia: decodifica y vuelve a codificar payloads de grpc-web **sin el `.proto`**, soporta los cuatro content-types y extrae el mapa de servicios del JavaScript del objetivo.

Su pestaña *Payload* muestra los mensajes como JSON editable, con los **números de campo como claves** (o nombres, si se los das en la definición de tipos). Y la pestaña *Type Definition* es la clave del trabajo sin esquema:

```json
{
  "1": { "type": "string", "name": "username" },
  "2": { "type": "int" },
  "3": { "type": "message", "message_typedef": { "1": { "type": "string" } } }
}
```

El campo `alt_types` que acompaña a la detección lista las **otras lecturas posibles** de los mismos bytes, que es honesto respecto a la ambigüedad del formato: el cable no registra si un varint era `int32`, `uint64`, `sint32` o `bool`, ni si un campo con longitud era un mensaje anidado, una cadena, bytes o un array empaquetado. Cuando la decodificación "no cuadra", lo primero es probar la lectura alternativa.

La alternativa veterana es **`blackboxprotobuf`** (NCC Group), que hace lo mismo para protobuf genérico en Burp y tiene biblioteca de Python para automatizar.

# El puente a REST: transcodificación

Muchos despliegues exponen el mismo servicio como REST mediante **`grpc-gateway`** o el transcodificador JSON de Envoy, guiados por anotaciones `google.api.http` en el `.proto`. Dos hallazgos salen de ahí:

**1. El mapeo publica la superficie.** La anotación dice qué ruta REST corresponde a qué método gRPC, así que encontrar el `.proto` (o el `swagger.json` generado por el gateway) te da ambos inventarios de golpe.

**2. `body: "*"` es mass assignment por construcción.** Las reglas de mapeo, verificadas en `http.proto`, dicen que cuando `body` vale `"*"` <mark style="background: #FF5582A6;">no hay parámetros de query: **todos** los campos se pasan por la ruta y el cuerpo</mark>. Es decir, el cuerpo JSON se vincula al mensaje completo, incluidos los campos que el cliente nunca manda. Y si `body` se omite, todos los campos viajan por la query string — lo que los deja en los logs del proxy, del CDN y del navegador.

**3. Dos caminos, un control.** El mismo método alcanzable por `POST /v1/orders/7` y por `/inlanefreight.orders.OrderService/GetOrder`. Si el control de acceso está en el gateway REST, el puerto gRPC lo evita entero — el [[12 - API gateways, BFF y el perímetro de la API|ataque al perímetro]] aplicado aquí.

# Consumo de recursos y transporte

- **Límites de mensaje**: en `grpc-go`, el servidor acepta por defecto **4 MiB** de recepción (`1024 * 1024 * 4`) y no limita el envío (`math.MaxInt32`). El tope de recepción es razonable; el de envío significa que <mark style="background: #FFB86CA6;">una respuesta enorme no se corta</mark>, lo que convierte un listado sin paginar en un problema de memoria.
- **Timeout infinito**: si el cliente no manda `grpc-timeout`, el servidor asume infinito. Una llamada cara sin deadline es un recurso retenido indefinidamente.
- **Streams**: un cliente puede abrir muchos streams bidireccionales sobre una conexión HTTP/2 y mantenerlos vivos. Sin límite de streams por conexión ni de conexiones por cliente, es un agotamiento barato.
- **Descompresión**: `grpc-encoding: gzip` con un mensaje que se expande mucho, si el servidor descomprime antes de aplicar el límite.
- **Texto en claro**: que `grpcurl -plaintext` funcione contra el objetivo significa que **no hay TLS** en ese tramo. Entre servicios internos es lo normal y es un hallazgo (`CWE-319`), y en un pentest interno habilita la interceptación directa.

# Detección y defensa

| Medida | Por qué |
| - | - |
| **Autorización en interceptores**, con denegación por defecto | Es el único punto por el que pasan todos los métodos |
| **Desactivar la reflexión** en producción | No lo recomiendan los documentos de gRPC, pero publica el contrato entero |
| **mTLS** en el tramo este-oeste | Resuelve a la vez el texto en claro y la identidad del llamante |
| **Límites explícitos**: mensaje de envío, streams por conexión, deadline máximo | Los defaults no bastan |
| **Telemetría desde el interceptor**, no desde el log de acceso | <mark style="background: #FF5582A6;">El log HTTP registra `200` incluso en los fallos</mark>; solo el interceptor ve el `grpc-status` |
| **Validación de entrada en el servicio** | El WAF no inspecciona protobuf: la validación tiene que estar en el código |
| **Alertar sobre `UNIMPLEMENTED` y `UNAUTHENTICATED`** | Una ráfaga de código 12 es enumeración de métodos; una de 16, de credenciales |

Esa penúltima fila merece énfasis en el informe del cliente: pagar por un WAF y enrutar gRPC a través de él da una sensación de protección que no existe. La defensa real de una API gRPC está en su código y en sus interceptores.

Siguiente: [[15 - Detección y evasión en APIs|detección y evasión]], ya para APIs en general.

## Fuentes

- gRPC — [PROTOCOL-WEB.md](https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-WEB.md) (content-types, frame de trailers `0x80`/`0x81`, base64, independencia de HTTP/2, `X-User-Agent`), verificado el 2026-12-23
- Límites por defecto verificados en el código: [`grpc-go/server.go`](https://github.com/grpc/grpc-go/blob/master/server.go) — `defaultServerMaxReceiveMessageSize = 1024 * 1024 * 4`, `defaultServerMaxSendMessageSize = math.MaxInt32`
- Reglas de transcodificación verificadas en [`google/api/http.proto`](https://github.com/googleapis/googleapis/blob/master/google/api/http.proto) (comportamiento de `body: "*"` y de `body` omitido) · [grpc-gateway](https://github.com/grpc-ecosystem/grpc-gateway) v2.35.0 (2026-12-17)
- [gRPC-Web Coder](https://github.com/nxenon/grpc-pentest-suite) (BApp Store, push 2026-10-24) · [blackboxprotobuf](https://github.com/nccgroup/blackboxprotobuf) (NCC Group, push 2026-04-13)
