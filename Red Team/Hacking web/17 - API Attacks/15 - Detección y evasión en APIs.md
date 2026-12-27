---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - API
  - Tipo/Deteccion
Descripción: "Qué telemetría deja un ataque a una API, por qué la cardinalidad de IDs por token es la única detección que caza un BOLA, y cómo se evade cada capa"
Fecha de actualización: 2026-12-23
Nota previa: "[[14 - Ataques a gRPC, grpc-web y el puente HTTP]]"
Nota siguiente: "[[16 - Arsenal de herramientas para pentesting de APIs]]"
Area: "[[API Attacks.base|API Attacks]]"
---

El reconocimiento de la superficie está tratado en [[23 - APIs web e identificación de endpoints]] y [[24 - Fuzzing de APIs]], y la metodología de autorización en [[11 - Autorización a escala - la matriz rol x endpoint]]. Esta nota cubre lo otro: <mark style="background: #ADCCFFA6;">qué ve el defensor mientras atacas una API y qué se puede hacer al respecto</mark>.

Importa por dos motivos distintos. En un red team, porque determina si la operación sobrevive. En bug bounty, porque un barrido ruidoso **bloquea tu cuenta y quema el programa** antes de encontrar nada.

# Qué telemetría existe

| Capa | Qué registra | Punto ciego |
| - | - | - |
| **Log de acceso** (CDN, balanceador, gateway) | IP, método, ruta, estado, bytes, latencia, `User-Agent` | No ve el cuerpo; en [[13 - gRPC - fundamentos, transporte y enumeración\|gRPC]] ve `200` siempre |
| **WAF** | Firmas sobre query y cuerpo | <mark style="background: #FFB86CA6;">Ciego a protobuf, a binario y, en la práctica, a los segmentos de ruta</mark> |
| **Analítica del gateway** | Peticiones por consumidor, por ruta, cuotas | Solo lo que pasa por el gateway |
| **Logs de autenticación** | Login, fallos, emisión de tokens | No correlaciona con lo que se hizo después con el token |
| **Validadores de esquema** | Campos desconocidos rechazados | Solo si rechaza en vez de ignorar |
| **Productos de *API discovery*** | Catálogo observado vs declarado, series por endpoint | Caros, y con semanas de aprendizaje |
| **Instrumentación de aplicación** (OpenTelemetry, interceptores) | Identidad, objeto accedido, decisión de autorización | <mark style="background: #FFB8EBA6;">La única capa que puede detectar un BOLA, y la que casi nunca está</mark> |

# Los siete indicadores, y lo que los dispara

| Indicador | Qué ataque delata | Qué lo evade |
| - | - | - |
| Ráfaga de `401`/`404` desde un mismo token | Enumeración de endpoints y versiones | Ritmo bajo, distribuir entre cuentas |
| Ráfaga de `403` | [[05 - Broken Function Level Authorization (API5)\|BFLA]]: probar funciones ajenas | Probar solo los métodos que la matriz marca como probables |
| <mark style="background: #FF5582A6;">**Alta cardinalidad de IDs de objeto por token**</mark> | [[01 - Broken Object Level Authorization (API1)\|BOLA]] | Poco: solo bajar el volumen |
| Fallos de autenticación por cuenta | Fuerza bruta, *credential stuffing* | Rotar objetivo y origen, *password spraying* |
| Campos desconocidos en el cuerpo | [[03 - Broken Object Property Level Authorization (API3)\|Mass assignment]] | Mandar el objeto completo con **un** campo cambiado, no un diccionario de campos |
| Latencia y coste anómalos | [[04 - Unrestricted Resource Consumption (API4)\|Consumo de recursos]] | Medir la curva con pocas peticiones, no saturar |
| Secuencia de llamadas no-humana | Automatización de [[06 - Unrestricted Access to Sensitive Business Flows (API6)\|flujos de negocio]] | Reproducir la secuencia del cliente legítimo, con sus llamadas accesorias |

> [!important]+ La detección que de verdad funciona (y casi nadie despliega)
> Cuenta **cuántos identificadores distintos de objeto toca cada token por unidad de tiempo**, y compáralo con la línea base de ese rol. Un usuario normal consulta sus pedidos: cinco, diez IDs al día. Un atacante con un BOLA toca cientos. <mark style="background: #8000E1A6;">Es la señal que distingue un BOLA del uso legítimo, y no depende de códigos de error ni de firmas</mark> — porque todas las peticiones del atacante son válidas y devuelven `200`.
>
> Es también la razón por la que un BOLA pasa inadvertido en la mayoría de las organizaciones: el log de acceso tiene la ruta `/api/v1/orders/7`, pero nadie agrega por *(token, cardinalidad de ID)*. Como recomendación de informe vale más que cualquier WAF.

# Evasión, por capas

## Ritmo e identidad

Lo primero no es técnico: **el volumen**. Un barrido de 300 celdas de la matriz de autorización se ejecuta en treinta segundos o en dos horas, y solo la segunda opción se parece a tráfico real. En `ffuf`, `-rate` y `-p 0.1-2.0`; en un script, un *jitter* aleatorio y lotes pequeños.

Lo segundo sí cambia el resultado: **repartir entre identidades**. La mayoría de los controles cuentan por IP o por cuenta; si crear cuentas es barato ([[06 - Unrestricted Access to Sensitive Business Flows (API6)|OAT-019]]), cada cuenta aporta su propio presupuesto de peticiones y su propia línea base.

## Bypass de rate-limit

Encontrar un `429` no cierra el caso. El repertorio, por orden de éxito:

| Técnica | Detalle |
| - | - |
| **Cabeceras de IP** | `X-Forwarded-For`, `X-Real-IP`, `X-Originating-IP`, `X-Client-IP`, `True-Client-IP`, `CF-Connecting-IP`. Muchos limitadores cuentan por su valor, no por la IP de la conexión |
| **Endpoints `/batch`** | Si el límite es por petición y no por operación, un array mete N acciones en una. Lo mismo que el [[07 - Abuso de coste - aliasing, batching y DoS\|batching de GraphQL]] |
| **Otra versión o ruta** | `v1` sin límite donde `v2` lo tiene; `/Api/`, `//api/`, `/api/./` |
| **Otro canal** | El mismo login desde el endpoint móvil, el de OAuth o el `/token` |
| **La ventana** | Si `X-RateLimit-Reset` revela cuándo reinicia, una ráfaga completa antes y otra después duplica el presupuesto |
| **IPv6** | Los limitadores que cuentan por IP exacta en vez de por `/64` regalan 2⁶⁴ identidades |

## Huellas del cliente

Es la parte que distingue 2026 de 2020. Aunque el ritmo y las cabeceras estén bien, el cliente se delata **por debajo** de HTTP:

- **Huella TLS**: el `ClientHello` (versión, cifrados, extensiones y su orden) identifica la librería. `JA3` es el estándar veterano; **`JA4+`** es la suite actual de FoxIO, con `JA4` (cliente TLS), `JA4S` (servidor), `JA4H` (cliente HTTP), `JA4X` (certificados), `JA4T` (TCP) y más. Un CDN que bloquea bots lo hace por aquí, no por el `User-Agent`.
- **Huella HTTP/2**: el orden de los *settings*, el tamaño de ventana y el orden de los pseudo-headers difieren entre un navegador y una librería.
- **Huella de herramienta**: `User-Agent` de `ffuf`, de `grpcurl`, el orden de cabeceras que pone Burp, la ausencia de `Accept-Language`.

Para parecerse a un cliente legítimo hay dos vías: usar un **navegador real** automatizado, o una librería que imite la huella — **`curl_cffi`** en Python (binding de `curl-impersonate`, que suplanta la huella TLS/JA3/HTTP2 de navegadores reales) o **`tls-client`** en Go. Y una tercera, a menudo la más eficaz en bug bounty: <mark style="background: #FFB8EBA6;">copiar literalmente las cabeceras del **cliente móvil** del objetivo</mark>, que suele estar exento de las reglas anti-bot.

## Otras evasiones de control

- **Versión sin control**: `v1` sin la autorización que `v2` sí tiene ([[09 - Improper Inventory Management (API9)|inventario]]).
- **Verb tampering** y `X-HTTP-Method-Override` ([[04 - Detección, evasión y prevención de Verb Tampering|verb tampering]]).
- **Confusión de ruta** para esquivar reglas por prefijo ([[12 - API gateways, BFF y el perímetro de la API|perímetro]]).
- **Forjar el token** en vez de pedirlo ([[01 - Introducción a JWT|JWT]]), que además no deja rastro en los logs de autenticación.

> [!danger]+ Lo que no se evade en bug bounty: la ética
> La evasión de detección es legítima en un red team **con alcance que la incluya**. En un programa de bug bounty, esconderse del equipo de seguridad del cliente suele violar las reglas del programa y, peor, le hace quemar horas investigando un incidente que eres tú. La práctica correcta es la contraria: identificarse. Muchos programas piden una cabecera del tipo `X-Bug-Bounty: <tu-handle>` o un `User-Agent` reconocible, y <mark style="background: #FF5582A6;">respetarlo es lo que evita que te bloqueen a mitad de una cadena</mark>. Léete las reglas antes de mandar la primera petición.

# Qué recomendar al defensor

| Medida | Qué caza |
| - | - |
| **Cardinalidad de objetos por token** y alerta sobre desviación de la línea base | BOLA y scraping — lo que nada más detecta |
| **Validación estricta de esquema** que **rechaza** campos desconocidos y registra el intento | Mass assignment |
| **Telemetría desde la aplicación** (identidad, objeto, decisión de autorización), no solo desde el log de acceso | Todo lo que devuelve `200` |
| **Cuotas por cuenta y por tenant**, no solo por IP | Rotación de origen |
| **Rate-limit contando la IP de la conexión**, con `/64` en IPv6 | Cabeceras falsificadas |
| **Un solo catálogo** de endpoints, comparado periódicamente con el tráfico observado | Shadow y zombie APIs |
| **Alertas sobre ráfagas de `403` y de `grpc-status 12/16`** | Enumeración de funciones |

Siguiente, el cierre del área: [[16 - Arsenal de herramientas para pentesting de APIs|el arsenal]].

## Fuentes

- FoxIO — [JA4+ Network Fingerprinting](https://github.com/FoxIO-LLC/ja4) (suite verificada el 2026-12-23: JA4, JA4S, JA4H, JA4X, JA4T, JA4SSH y demás)
- [curl_cffi](https://github.com/lexiforest/curl_cffi) (suplanta huella TLS/JA3/HTTP2 de navegadores; push 2026-12-23) · [tls-client](https://github.com/bogdanfinn/tls-client) (push 2026-12-18)
- HackTricks — [Rate Limit Bypass](https://book.hacktricks.xyz/pentesting-web/rate-limit-bypass) · [Web API Pentesting](https://hacktricks.wiki/en/network-services-pentesting/pentesting-web/web-api-pentesting.html)
- OWASP — [API Security Top 10 (2023)](https://owasp.org/API-Security/editions/2023/en/0x11-t10/), secciones de *Detection* de cada riesgo
- Inon Shkedy — [31 Days of API Security Tips](https://github.com/inonshk/31-days-of-API-Security-Tips)
