---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
Descripción: "Tratar un flujo multi-paso (checkout, registro, MFA, reset) como la máquina de estados que es, y romperlo saltando, repitiendo o reordenando pasos"
Fecha de actualización: 2026-12-03
Nota previa: "[[01 - Parameter tampering y mass assignment]]"
Nota siguiente: "[[03 - Bugs numéricos, de moneda y de cantidad]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---
---

Casi toda funcionalidad sensible es un **flujo de varios pasos**: añadir al carrito → dirección → pago → confirmación; o registro → verificar email → activar; o login → introducir 2FA → sesión completa. El desarrollador implementa ese flujo como una **máquina de estados implícita** y asume que <mark style="background: #ADCCFFA6;">sólo se llega a un estado pasando por el anterior</mark>. Casi nunca lo comprueba en cada endpoint: confía en que la interfaz te lleva de la mano. Romper esa secuencia es una de las vetas más rentables de la lógica de negocio.

# Los cuatro movimientos

**1. Saltar pasos (force browsing del estado final).** Si el paso de confirmación es `POST /checkout/complete`, llámalo **directamente** sin haber pasado por `/checkout/pay`. Si el servidor marca el pedido como pagado sin verificar que el pago ocurrió, compras gratis. El caso canónico de **bypass de 2FA**: tras el login con contraseña, la app te lleva a `/2fa`, pero el endpoint que entrega la sesión completa (`/dashboard`, `/account`) <mark style="background: #FFB86CA6;">no re-verifica que superaste el segundo factor</mark> — vas directo y entras.

**2. Repetir un paso.** Un paso diseñado para ocurrir una vez (aplicar un crédito de bienvenida, canjear un bono, generar un reembolso) que se puede **reenviar**. Si no hay idempotencia, cada repetición vuelve a ejecutar el efecto. Combinado con concurrencia es [[04 - Abuso de límites, descuentos y concurrencia de negocio|race de negocio]].

**3. Reordenar pasos.** Aplicar un descuento en el paso 2, **cambiar el carrito** en el paso 4 y pagar: si el precio con descuento se "congeló" en sesión y no se recalcula tras el cambio, <mark style="background: #FFB86CA6;">pagas el carrito nuevo al precio viejo</mark> (el clásico *archived-price* / TOCTOU de negocio). O meter productos tras la validación de stock.

**4. Reutilizar material de un solo uso fuera de su paso.** Un token de reset, un código de invitación o un `state` que vale en un paso y sigue válido en otro contexto; o un token emitido para el usuario A aceptado en el flujo de B.

```mermaid
stateDiagram-v2
    [*] --> Carrito
    Carrito --> Pago
    Pago --> Confirmado
    Carrito --> Confirmado: ⚡ salto directo<br/>(sin pasar por Pago)
    Confirmado --> Confirmado: ⚡ repetición<br/>(sin idempotencia)
```

# Metodología: mapear antes de romper

No se puede atacar una máquina de estados que no has dibujado. <mark style="background: #FF5582A6;">Recorre el flujo entero una vez con el proxy grabando</mark> ([[05 - Repeater - repetir y modificar peticiones|Burp]]), y anota **cada** petición, su orden y qué estado cambia. Luego:

- Reproduce **subconjuntos**: ¿funciona el paso N sin el N-1?
- Reproduce en **otro orden**.
- **Repite** pasos con efecto (crédito, canje, reembolso).
- Cambia el estado **entre** la validación y la acción (TOCTOU).

<mark style="background: #8000E1A6;">Cada vez que un estado "final" se alcanza sin haber cumplido sus precondiciones, es un bug.</mark>

# Dónde falla el código (whitebox)

El antipatrón es **validar el permiso/precondición en el controlador del paso que renderiza el formulario, no en el que ejecuta la acción**. El servidor comprueba "¿puede ver la página de pago?" pero no "¿pagó realmente?" al confirmar. En revisión de código, busca endpoints de acción (`complete`, `confirm`, `activate`, `grant`) y verifica que **re-comprueban el estado** en servidor (no un flag de sesión que el paso anterior puso), idealmente con una transacción que exige el estado previo en la propia consulta (`UPDATE ... WHERE status='paid'`).

> [!warning]+ Señales en caja negra
> Flujos que usan un parámetro `step=3` o `stage=confirm` controlable; redirecciones del tipo `?next=/complete`; respuestas que incluyen el "siguiente paso" como URL (manipúlala); y sesiones que guardan el progreso en una cookie o en un campo del cliente (`stage` en el JWT/cookie) — todo eso grita "máquina de estados sin servidor". Los bypass de 2FA por salto de endpoint son de los hallazgos de mayor severidad y menor esfuerzo.

> [!info]+ Fuentes
> - [PortSwigger — Flawed enforcement of business rules / Low-level logic flaws](https://portswigger.net/web-security/logic-flaws/examples)
> - [OWASP WSTG — Test for Process Timing / Circumvention of Work Flows](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/)
