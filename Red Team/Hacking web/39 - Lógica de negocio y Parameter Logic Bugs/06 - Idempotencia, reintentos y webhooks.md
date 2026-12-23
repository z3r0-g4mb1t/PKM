---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Pagos
Descripción: "Qué es de verdad la idempotencia, por qué un webhook se entrega más de una vez por diseño, y cómo se ataca a un receptor que no lo tuvo en cuenta"
Fecha de actualización: 2026-12-21
Nota previa: "[[05 - Lógica de pagos y pasarelas]]"
Nota siguiente: "[[07 - Lógica multi-tenant y de organización]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

<mark style="background: #ADCCFFA6;">Una operación es **idempotente** cuando ejecutarla N veces deja el sistema en el mismo estado que ejecutarla una vez</mark>. No significa "no se puede repetir": significa que repetirla **no suma efecto**. Es la diferencia entre `saldo = 100` (idempotente) y `saldo += 100` (no lo es), y es la propiedad que decide si media docena de ataques de este sub-tema funcionan o no.

Importa aquí por un motivo muy concreto: los sistemas distribuidos modernos **reintentan por diseño**. Una pasarela de pago que no recibe tu `200` reenvía el evento. Un cliente móvil con mala cobertura reenvía el `POST`. Una cola de trabajos reencola el mensaje. <mark style="background: #8000E1A6;">La repetición no es el ataque: es el funcionamiento normal del sistema, y el ataque consiste en que el receptor nunca se preparó para ella.</mark>

# La garantía que nadie lee: *at-least-once*

Casi toda entrega de eventos en producción —webhooks, colas (SQS, RabbitMQ, Kafka), reintentos de HTTP— ofrece semántica **"al menos una vez"**, no "exactamente una vez". Entregar exactamente una vez a través de una red poco fiable es, en el caso general, imposible: si el emisor no recibe confirmación no puede distinguir *"no llegó"* de *"llegó y se perdió la confirmación"*, así que reenvía.

La consecuencia práctica es que <mark style="background: #FFB86CA6;">**el receptor es el responsable de la deduplicación**</mark>. Las pasarelas lo dicen en su documentación y aun así el handler típico que te encuentras es:

```python
@app.post("/webhooks/stripe")
def webhook():
    event = construct_event(request.data, request.headers["Stripe-Signature"], SECRET)
    if event.type == "payment_intent.succeeded":
        order = Order.get(event.data.object.metadata["order_id"])
        credit_wallet(order.user, order.amount)   # ← += , no =
    return "", 200
```

Ese `credit_wallet` se ejecuta una vez por entrega. Y las entregas, por diseño, pueden ser varias.

# Vector 1: replay del webhook firmado

Captura una entrega de webhook legítima —en tu propio pedido de prueba, con el `PSP` en modo test— y **reenvíala**. La firma sigue siendo válida: es la misma firma del mismo cuerpo. Si el receptor no deduplica por el `id` del evento, cada reenvío vuelve a acreditar.

El único freno estructural es la **ventana temporal de la firma**: la cabecera `Stripe-Signature` incluye una marca de tiempo (`t`) cubierta por la firma, y las librerías oficiales de Stripe aplican por defecto una tolerancia de **cinco minutos** entre esa marca y la hora actual. Fuera de la ventana, la verificación falla aunque la firma sea criptográficamente correcta.

Eso deja el vector así:

- <mark style="background: #FFB8EBA6;">Tienes cinco minutos</mark> para reproducir el evento tantas veces como quieras. Suficiente para cientos de reenvíos.
- Si el implementador puso `tolerance=0` —y la propia doc de Stripe advierte explícitamente de no hacerlo, porque desactiva la comprobación de recencia por completo— la ventana es **infinita** y el replay sirve para siempre.
- Si la verificación se hizo a mano en vez de con la librería, comprueba si se validó la marca de tiempo **en absoluto**. Reimplementar HMAC es fácil; acordarse del `t` lo es menos.

> [!info]+ Fuente
> [Stripe — Webhooks](https://docs.stripe.com/webhooks), consultado 2026-12-21: cabecera `Stripe-Signature` con marca de tiempo firmada, tolerancia por defecto de cinco minutos en las librerías oficiales y advertencia expresa contra `0`. La verificación exige el **cuerpo sin procesar** (ver [[05 - Lógica de pagos y pasarelas|la nota anterior]]).

# Vector 2: ausencia de clave de idempotencia en la petición del cliente

El espejo del vector anterior, en la dirección cliente→servidor. Cualquier acción con efecto económico que se pueda **reenviar sin consecuencia distinta** es un candidato: canjear un bono, solicitar un reembolso, transferir saldo, aplicar un crédito de bienvenida, publicar una valoración.

Las pasarelas resuelven esto con una **clave de idempotencia** que el cliente genera y envía. En la API de Stripe:

```shell-session
$ curl https://api.stripe.com/v1/charges \
    -u "sk_test_…:" \
    -H "Idempotency-Key: 7f3c1e0a-5b2d-4e8f-9a1c-0d6b2e4f8a31" \
    -d amount=2000 -d currency=eur -d source=tok_visa
```

El comportamiento documentado, que conviene conocer con precisión porque define qué se puede atacar:

| Propiedad | Valor (API v1 de Stripe) |
| - | - |
| Cabecera | `Idempotency-Key` |
| Retención de la clave | se eliminan cuando tienen **al menos 24 horas** |
| Reintento con la misma clave | devuelve la **respuesta guardada**, incluidos los errores `500` |
| Misma clave, parámetros **distintos** | error: la capa de idempotencia compara los parámetros entrantes con los del original |
| Longitud | hasta 255 caracteres (recomendado: UUID v4) |
| Métodos | solo `POST` |

Dos matices operativos salen de esa tabla. Primero: <mark style="background: #FFB86CA6;">la respuesta se guarda **una vez empieza la ejecución** del endpoint</mark>, así que una petición que falla en validación o que choca con otra concurrente **sí se puede reintentar** — una ventana real. Segundo: la retención de 24 horas significa que la protección **caduca**; una clave reutilizada al día siguiente ya no deduplica nada.

# Vector 3: la clave de idempotencia mal derivada

Cuando la idempotencia *existe*, el bug se muda a cómo se construye la clave. Tres patrones explotables:

- **La elige el cliente sin más.** Si el servidor acepta cualquier clave que mandes, basta con **mandar una distinta** en cada reenvío para saltarte la deduplicación por completo. La idempotencia es entonces una comodidad para el cliente honesto, no un control.
- **Se deriva de datos mutables.** Una clave calculada como `hash(user_id + producto + importe)` deduplica dos compras idénticas... y también **bloquea** la segunda compra legítima del mismo artículo. El dev lo descubre, mete la marca de tiempo en el hash, y vuelve a no deduplicar nada.
- **El ámbito está mal.** Una clave global en vez de por usuario permite **colisión entre cuentas**: si predices la clave que va a usar otro usuario y la quemas antes, su operación devuelve *tu* respuesta guardada. Al revés, una clave por usuario donde el recurso es global no protege el recurso.

<mark style="background: #FF5582A6;">La pregunta de auditoría es la misma que en los límites de uso: ¿cuál es la **clave**, quién la controla y puedo variarla?</mark> Si la controlo yo, no hay idempotencia.

# Vector 4: idempotencia que no es atómica

El caso más sutil, y hermano directo de la [[04 - Abuso de límites, descuentos y concurrencia de negocio|condición de carrera de negocio]]. Una implementación así:

```python
if IdempotencyRecord.exists(key):      # 1) LEER
    return cached_response(key)
result = do_the_thing()                 # 2) EJECUTAR
IdempotencyRecord.create(key, result)   # 3) ESCRIBIR
```

...tiene la ventana `TOCTOU` de siempre entre el paso 1 y el 3. Dispara N peticiones **con la misma clave** en paralelo con el [[02 - El single-packet attack (modernización 2023)|single-packet attack]] y todas leen "no existe" antes de que ninguna escriba. <mark style="background: #8000E1A6;">Una capa de idempotencia no atómica no protege de nada: solo desplaza la carrera un nivel más abajo.</mark>

Lo que sí cierra el hueco es la misma receta de siempre: un `INSERT` con restricción `UNIQUE` sobre la clave **antes** de ejecutar (el segundo insert falla y ahí se corta), o un bloqueo de fila. Un `if` seguido de un `create()` no es atómico.

# Cómo se prueba, en orden

1. **Inventariar las acciones con efecto** en el flujo de valor: cualquier `POST`/`PATCH` que cree, transfiera o consuma algo.
2. Para cada una, **reenviar la petición tal cual** desde Repeater. ¿Se duplica el efecto? Mira el **estado** (saldo, pedido, inventario), no el código de respuesta — un `409` puede llegar después de que el efecto ya ocurriera.
3. Si hay cabecera de idempotencia, **cambiarla** y reenviar. Si eso basta, no hay control.
4. Si la misma clave deduplica, **dispararla en paralelo** (single-packet) para buscar la ventana no atómica.
5. En los webhooks: **reenviar la entrega firmada** dentro de la ventana de tolerancia, y comprobar si el `id` del evento se deduplica.

> [!warning]+ Lo que de verdad lo cierra (para la sección de remediación del reporte)
> No es "comprobar antes de actuar". Son tres cosas concretas: (1) **deduplicar por el identificador del evento o por la clave de idempotencia con una restricción `UNIQUE` en base de datos**, de modo que el duplicado falle en el `INSERT` y no en un `if`; (2) escribir los efectos de forma **declarativa y no acumulativa** donde se pueda (`estado = 'pagado'` en vez de `saldo += x`, y `UPDATE … WHERE estado = 'pendiente'` para que el segundo intento afecte a cero filas); (3) **no permitir que el cliente elija libremente la clave** cuando esta es el único control. Cross-link con la [[03 - Detección, prevención y arsenal de Race Conditions|prevención de race conditions]], porque la defensa correcta es exactamente la misma: atomicidad, no secuencia de comprobaciones.

> [!info]+ Fuentes
> - [Stripe — Idempotent requests](https://docs.stripe.com/api/idempotent_requests) (cabecera, retención de 24 h, replay de la respuesta guardada, error con parámetros distintos, límite de 255 caracteres, solo `POST`) · [Webhooks](https://docs.stripe.com/webhooks) — consultados 2026-12-21
> - [James Kettle — Smashing the state machine (2023)](https://portswigger.net/research/smashing-the-state-machine), para la parte de concurrencia
> - [OWASP WSTG — Test Integrity Checks / Process Timing (4.10)](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/)
