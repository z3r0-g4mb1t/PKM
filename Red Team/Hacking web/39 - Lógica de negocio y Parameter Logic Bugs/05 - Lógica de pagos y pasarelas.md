---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Pagos
Descripción: "Dónde se rompe la confianza entre navegador, back-end y pasarela de pago, y por qué el webhook sin verificar es el bug mejor pagado del comercio electrónico"
Fecha de actualización: 2026-12-21
Nota previa: "[[04 - Abuso de límites, descuentos y concurrencia de negocio]]"
Nota siguiente: "[[06 - Idempotencia, reintentos y webhooks]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

Un pago moderno no es una transacción: es una **conversación a tres bandas** entre el navegador, tu back-end y la pasarela (`PSP`: Stripe, Adyen, PayPal, Braintree, Mollie). <mark style="background: #ADCCFFA6;">El bug no vive en la criptografía de la pasarela —que es sólida— sino en el **límite de confianza** entre esas tres partes</mark>: qué se cree el back-end sobre lo que ha pasado, y quién se lo ha contado. Casi siempre se lo ha contado alguien que no debería.

Esta es la familia de logic bugs con el impacto más directo y menos discutible que existe: no hay que argumentar la severidad ante un triager, porque el PoC es *"he comprado esto sin pagarlo"*.

# El flujo correcto, para saber de qué desviarse

Con una pasarela moderna el flujo honesto es:

```mermaid
sequenceDiagram
    participant N as Navegador
    participant B as Back-end
    participant P as PSP (Stripe/Adyen…)
    B->>P: 1) Crear intento de pago (importe, divisa) ← servidor
    P-->>B: client_secret
    B-->>N: client_secret (no el importe)
    N->>P: 2) Confirmar pago (datos de tarjeta, 3DS) ← nunca pasa por tu back-end
    P-->>N: redirect de vuelta a la tienda
    P->>B: 3) Webhook firmado: payment_intent.succeeded
    B->>B: 4) Verifica firma + importe + divisa + pedido → cumple el pedido
```

Lo esencial: <mark style="background: #8000E1A6;">el importe lo fija el servidor en el paso 1, y la confirmación de que el dinero llegó entra por el paso 3, no por el redirect del paso 2</mark>. Stripe es explícito al respecto en su documentación de verificación de estado: no gestiones el cumplimiento del pedido del lado del cliente, porque *"el cliente puede salir de la página después de efectuar el pago, pero antes de que se inicie el proceso de ejecución de pedidos"*. La razón que la doc da es de fiabilidad; la consecuencia de seguridad —que el cliente puede **mentir** sobre el resultado— es la que nos interesa aquí.

> [!info]+ Fuente
> [Stripe — Verifying PaymentIntent status](https://docs.stripe.com/payments/payment-intents/verifying-status) · consultado 2026-12-21. La misma página califica el *polling* del estado como alternativa a los webhooks *"mucho menos fiable"* y que puede disparar límites de frecuencia.

# Vector 1: el back-end cree al navegador

El más común y el más barato de probar. Tras pagar, el `PSP` devuelve al usuario a una URL de la tienda con parámetros del tipo `?payment_intent=pi_3Nx…&redirect_status=succeeded`. Si el back-end **lee esos parámetros y marca el pedido como pagado**, has terminado:

```http
GET /checkout/return?payment_intent=pi_3Nx1ABC&redirect_status=succeeded HTTP/1.1
Host: shop.target.tld
Cookie: session=…
```

Las pruebas, en orden de coste:

1. Cambiar `redirect_status=failed` → `succeeded` en un pago que **has cancelado**.
2. Reutilizar un `payment_intent` **ya consumido** en un pedido nuevo (ver vector 4).
3. Llamar a la URL de retorno **sin haber iniciado pago alguno**, con un identificador inventado o con el de otro pedido tuyo.

<mark style="background: #FF5582A6;">Si el pedido cambia de estado a partir de un parámetro de la URL, el bug está confirmado</mark> — y es trivial de demostrar. El back-end correcto ignora por completo esos parámetros para decidir, y como mucho los usa para **enseñar** una pantalla optimista mientras espera el webhook.

# Vector 2: el webhook sin verificar — el bug caro

Si el back-end sí espera al webhook pero **no verifica la firma**, el agujero es peor que el anterior: el endpoint del webhook es público por diseño (el `PSP` tiene que poder alcanzarlo), así que <mark style="background: #FFB86CA6;">cualquiera en Internet puede fabricar un `payment_intent.succeeded` y cobrarse pedidos ajenos</mark>.

Stripe firma cada entrega en la cabecera `Stripe-Signature` y las librerías oficiales la validan en una sola llamada:

```python
# El patrón correcto (Python, SDK de Stripe)
event = client.parse_event_notification(webhook_body, sig_header, webhook_secret)
```

```ruby
# Equivalente en Ruby
event = Stripe::Webhook.construct_event(payload, request.env['HTTP_STRIPE_SIGNATURE'], endpoint_secret)
```

El detalle que delata al implementador descuidado: <mark style="background: #FFB8EBA6;">la verificación necesita el **cuerpo sin procesar**</mark>. Cualquier middleware que parsee el JSON antes (un `body-parser` global en Express, por ejemplo) reserializa el cuerpo y rompe la firma — y el camino de menor resistencia para el dev que ve fallar la verificación es **desactivarla**. Por eso en whitebox el hallazgo no es solo la ausencia de `construct_event`: es también el `try/except` que la rodea y sigue adelante, o la ruta de webhook registrada *después* del parser JSON global.

> [!example]+ Qué probar en caja negra
> Localiza el endpoint del webhook (`/webhook`, `/webhooks/stripe`, `/payments/callback`, `/ipn`, `/notify`) — aparece en los JS, en la documentación pública de la tienda, en los `robots.txt`, o se adivina. Luego manda un evento fabricado con la forma exacta que la doc del `PSP` documenta, **sin cabecera de firma** y con una firma basura:
>
> ```http
> POST /webhooks/stripe HTTP/1.1
> Host: shop.target.tld
> Content-Type: application/json
>
> {"type":"payment_intent.succeeded","data":{"object":{"id":"pi_3Nx1ABC","amount":1,"currency":"eur","metadata":{"order_id":"<tu pedido>"}}}}
> ```
>
> Tres respuestas y lo que significan: `400`/`401` con mensaje de firma → verifica, sigue por el vector 3. `200` y el pedido **cambia de estado** → crítico, documenta y reporta. `200` sin efecto → puede que encole y descarte; comprueba el estado del pedido, no el código de respuesta.

# Vector 3: firma válida, importe no comprobado

Aquí está el hallazgo que separa a un auditor senior del que se queda en el checklist. La firma del webhook demuestra **que el evento viene del `PSP`**. No demuestra nada sobre *qué* evento es ni sobre *a qué pedido* corresponde. Un back-end que hace esto:

```python
event = construct_event(...)              # firma OK
if event.type == "payment_intent.succeeded":
    order = Order.get(event.data.object.metadata["order_id"])
    order.mark_paid()                     # ← sin mirar el importe
```

...es explotable por cualquiera que pueda **crear un pago legítimo pequeño** en la misma cuenta de comercio. Pagas 1 € por un pedido de prueba, obtienes un `payment_intent.succeeded` auténtico y firmado, y lo asocias a tu pedido de 2.000 €. El servidor valida la firma, pasa, y marca pagado.

<mark style="background: #FF5582A6;">La comprobación que falta es siempre la misma tripleta: importe, divisa y pedido.</mark> El back-end tiene que recalcular el total desde su propia base de datos y exigir que `amount` **y** `currency` **y** la referencia al pedido coincidan, además de que el pedido no estuviera ya pagado. Cualquiera de los cuatro que falte es un bug distinto:

| Falta comprobar | Qué consigues |
| - | - |
| `amount` | Pagar 1 € un pedido de 2.000 € |
| `currency` | Pagar 100 en una divisa débil por un precio en una fuerte (→ [[03 - Bugs numéricos, de moneda y de cantidad\|confusión de divisa]]) |
| La referencia al pedido | Asociar tu pago a un pedido ajeno, o un pago a varios pedidos |
| Que no estuviera pagado ya | Reproducir el evento N veces (→ [[06 - Idempotencia, reintentos y webhooks\|idempotencia]]) |

# Vector 4: la unidad mínima y la reutilización del intento

Dos trampas específicas que casi nadie prueba:

**Unidades menores.** Las pasarelas trabajan en la **unidad mínima** de la divisa: `amount: 1000` son 10,00 € en Stripe, no 1.000 €. Si el back-end compara el `amount` del webhook contra su total en euros sin convertir, acepta un pago 100 veces menor. Y al revés: hay divisas **sin decimales** (`JPY`, `KRW`) donde `amount: 1000` sí son 1.000 unidades. <mark style="background: #FFB8EBA6;">Un conversor que asume "divide siempre entre 100" se equivoca por un factor de 100 en yenes</mark> — y ese error, en la dirección favorable, es dinero.

**Reutilización del `payment_intent`.** Un intento pagado es un objeto con identidad. Prueba a mandar el mismo identificador en dos pedidos distintos, o a cambiar el `order_id` de los `metadata` del intento **antes** de confirmarlo (en muchas integraciones los `metadata` se fijan en el cliente, no en el servidor — compruébalo). Si la relación pago↔pedido no es uno a uno y está impuesta en la base de datos con una restricción `UNIQUE`, un pago compra varias cosas.

# Vector 5: reembolsos y el flujo inverso

El dinero también sale, y el camino de salida se audita la mitad de veces que el de entrada. Las preguntas productivas: ¿se puede pedir un reembolso **mayor** que lo pagado? ¿Varios reembolsos parciales que sumen más que el total? ¿Un reembolso de un pedido **cancelado antes de pagarse**? ¿Devolver el artículo y quedarse el crédito y el artículo porque el flujo de devolución no espera a la recepción física? Esa última es lógica pura de negocio y en comercios grandes es donde está el dinero de verdad.

> [!warning]+ El límite ético y de scope: esto se prueba con dinero real
> A diferencia de un XSS, probar pagos **mueve fondos**. Antes de tocar nada: usa el **modo test/sandbox** del `PSP` si el programa lo expone, y las tarjetas de prueba documentadas (`4242…` en Stripe). Si solo hay producción, usa importes mínimos, tus propias tarjetas, tus propios pedidos y **revierte lo que puedas**; nunca uses el pago de otro usuario como parte del PoC. Muchos programas de bug bounty excluyen explícitamente las pruebas de pago en producción o exigen avisar antes — <mark style="background: #FF5582A6;">léelo en el scope antes, no después</mark> (ver [[00 - Programas de bug bounty y scope|scope]] y [[01 - Reglas, legalidad y conducta|reglas y legalidad]]). Un pedido fraudulento no revertido es daño económico real, no una PoC.

# Dónde mirar en whitebox

El mapa de `grep` que encuentra la familia entera en una revisión de código:

| Busca | Qué estás comprobando |
| - | - |
| `construct_event`, `parse_event_notification`, `verifyWebhook`, `Webhook.constructEvent` | Que la verificación de firma **exista** |
| La ruta del webhook vs. el middleware de parseo JSON | Que llegue el cuerpo crudo y no se haya desactivado la firma por comodidad |
| `redirect_status`, `payment_status`, `?success=` leídos en un controlador | Que el estado del pedido no dependa del cliente |
| `amount`, `currency` en el handler del webhook | Que se comparen contra el pedido, no solo se registren |
| `UNIQUE` sobre (pago, pedido) en el esquema | Que un pago no pueda cubrir dos pedidos |
| `mark_paid`, `fulfill`, `grant_access` | Los sinks: qué precondiciones exigen |

Esto es [[01 - Taint tracking manual - de la source al sink|taint tracking]] aplicado al dinero: la *source* es el webhook o el redirect, el *sink* es el cambio de estado del pedido, y lo que buscas es un camino sin la validación de la tripleta importe/divisa/pedido por el medio.

> [!info]+ Fuentes
> - [Stripe — Verifying PaymentIntent status](https://docs.stripe.com/payments/payment-intents/verifying-status) · [Webhooks y verificación de firma](https://docs.stripe.com/webhooks) (cabecera `Stripe-Signature`, requisito del cuerpo crudo, métodos de los SDK) — consultados 2026-12-21
> - [OWASP WSTG — Business Logic Data Validation (4.10.1)](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/01-Test_Business_Logic_Data_Validation)
> - [PortSwigger — Excessive trust in client-side controls](https://portswigger.net/web-security/logic-flaws/examples#excessive-trust-in-client-side-controls)
