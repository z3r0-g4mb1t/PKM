---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "Cómo se identifica un flujo de negocio sensible, los 21 tipos de abuso automatizado que cataloga OWASP y por qué las defensas anti-bot se evaden casi siempre"
Fecha de actualización: 2026-12-23
Nota previa: "[[05 - Broken Function Level Authorization (API5)]]"
Nota siguiente: "[[07 - Server-Side Request Forgery (API7)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Si una API <mark style="background: #ADCCFFA6;">expone un flujo de negocio sensible sin restringir su acceso o su automatización</mark>, es vulnerable a `Unrestricted Access to Sensitive Business Flows`. No hay un `CWE` de inyección detrás porque no hay bug técnico: <mark style="background: #FFB86CA6;">cada petición es válida</mark>, y el daño viene de la **escala** o del **momento** en que se ejecutan. Por eso ningún escáner las encuentra y por eso se pagan bien.

# El caso base: encadenado con el BFLA

En [[05 - Broken Function Level Authorization (API5)|BFLA]] accedimos a `/api/v1/products/discounts` sin permiso. Esa fuga no es solo información: <mark style="background: #FFB86CA6;">revela **cuándo** rebajará cada supplier y **cuánto**</mark> — por ejemplo, el producto `a923b706-…` al 70 % entre `2023-03-15` y `2023-09-15`.

Si además el endpoint de compra no tiene rate-limiting ([[04 - Unrestricted Resource Consumption (API4)]]):

1. El día que empieza el descuento, <mark style="background: #FF5582A6;">comprar todo el stock al 70 %</mark>.
2. Revenderlo al precio original cuando el descuento acaba.

<mark style="background: #8000E1A6;">Un flujo legítimo se convierte en acaparamiento y reventa</mark>, gracias a la combinación de fuga + ausencia de límites. La cadena es el hallazgo: por separado, cada pieza se triagearía como media.

# Cómo se identifica un flujo sensible

OWASP lo plantea como un ejercicio de negocio, no técnico: identificar los flujos cuyo uso automatizado excesivo daña a la empresa. En la práctica, tres preguntas por cada flujo que encuentres:

1. **¿Qué pasa si lo ejecuto 10.000 veces?** Si la respuesta implica inventario, dinero, cuotas o reputación, es sensible.
2. **¿Qué pasa si lo ejecuto en un orden distinto, o salto un paso?** Reservar sin pagar, confirmar sin verificar, enviar sin cobrar.
3. **¿Qué pasa si lo ejecuto en el momento exacto?** El segundo en que abre una venta, el instante antes de que cierre una puja.

Y una cuarta, operativa: **¿cuánto cuesta crear una identidad nueva?** Si el registro es gratis y automatizable, cualquier límite "por cuenta" es decorativo.

# El catálogo de OWASP: los 21 abusos automatizados

El proyecto *Automated Threats to Web Applications* nombra y numera cada abuso. Citarlos por su identificador es lo que convierte un hallazgo de "lógica de negocio" en algo que el cliente reconoce y puede buscar en la literatura:

| OAT | Nombre | Qué es |
| - | - | - |
| OAT-001 | Carding | Validar tarjetas robadas contra el flujo de pago |
| OAT-002 | Token Cracking | Adivinar códigos de cupón, descuento o tarjeta regalo |
| OAT-003 | Ad Fraud / Cost-Inflation Fraud | Inflar el coste publicitario o de servicio del objetivo |
| OAT-004 | Fingerprinting | Identificar versiones y componentes |
| <mark style="background: #FF5582A6;">OAT-005</mark> | **Scalping** | Acaparar bienes limitados para revender |
| OAT-006 | Expediting | Completar un flujo más rápido de lo previsto (saltarse pasos) |
| OAT-007 | Credential Cracking | Fuerza bruta de credenciales |
| OAT-008 | Credential Stuffing | Reutilizar credenciales filtradas |
| OAT-009 | CAPTCHA Defeat | Resolver el CAPTCHA de forma automatizada |
| OAT-010 | Card Cracking | Adivinar los datos que faltan de una tarjeta (CVV, caducidad) |
| OAT-011 | Scraping | Extracción masiva de datos |
| <mark style="background: #FF5582A6;">OAT-012</mark> | **Cashing Out** | Convertir saldo o puntos robados en bienes o dinero |
| OAT-013 | Sniping | Actuar en el último instante (pujas, reservas) |
| OAT-014 | Vulnerability Scanning | Escaneo automatizado |
| OAT-015 | Denial of Service | Agotar recursos |
| OAT-016 | Skewing | Falsear métricas, votos o rankings |
| OAT-017 | Spamming | Inyectar contenido no deseado |
| OAT-018 | Footprinting | Enumerar la superficie de la aplicación |
| <mark style="background: #FF5582A6;">OAT-019</mark> | **Account Creation** | Crear cuentas en masa (base de casi todo lo demás) |
| OAT-020 | Account Aggregation | Agrupar cuentas de terceros con sus credenciales |
| <mark style="background: #FF5582A6;">OAT-021</mark> | **Denial of Inventory** | Bloquear inventario sin comprarlo |

Los cuatro marcados son los que aparecen una y otra vez en los informes de bug bounty sobre APIs de comercio y fintech, y casi siempre en cadena: **OAT-019** habilita **OAT-005** y **OAT-002** (cuentas en masa → acaparar y farmear cupones), y **OAT-021** es el que más duele sin robar nada.

# Los casos que más se repiten

- **Scalping / hoarding**: comprar todo el stock de un producto limitado. El indicador técnico es que no hay límite de unidades por cuenta, o que el límite se aplica por **pedido** y no por **cuenta**.
- **Abuso de cupones y referidos**: crear cuentas para acumular créditos de bienvenida o bonos de referido. Prueba si el referido se valida contra el mismo dispositivo, la misma tarjeta o el mismo dominio de email (incluidos los *plus addressing*: `yo+1@gmail.com`).
- **Reservas fantasma** (OAT-021): bloquear asientos, citas o habitaciones sin pagar. <mark style="background: #FFB8EBA6;">El tell es cuánto dura la reserva antes de liberarse</mark> y si se puede renovar: un carrito que retiene stock 20 minutos y se puede recrear indefinidamente es inventario bloqueado para siempre.
- **Expediting** (OAT-006): saltarse pasos de un flujo multi-etapa. Llama directamente al endpoint de la etapa 4 sin pasar por la 2 y la 3. Es lo mismo que el *forced browsing*, pero sobre flujos de negocio.
- **Amplificación de coste**: disparar los envíos de SMS/email o las llamadas a servicios de pago del cliente ([[04 - Unrestricted Resource Consumption (API4)]]).

El tratamiento del lado "lógica" —validación de precios, cantidades negativas, condiciones de carrera en el pago— está en el sub-tema dedicado: [[00 - Introducción a la lógica de negocio]], con [[05 - Lógica de pagos y pasarelas|lógica de pagos]] y [[07 - Lógica multi-tenant y de organización|lógica multi-tenant]].

# Las defensas anti-automatización, y por qué se evaden

Conviene conocerlas para dos cosas: saber qué tienes delante y saber qué recomendar con honestidad.

| Defensa | Cómo se evade | Veredicto |
| - | - | - |
| **CAPTCHA** | Servicios de resolución humana (céntimos por mil), modelos de visión, reutilización del token resuelto, y el clásico: **el endpoint que no lo valida** | Ralentiza, no detiene |
| **Rate-limit por IP** | Proxies residenciales, cabeceras `X-Forwarded-For`, IPv6 por /64 | Débil solo |
| **Rate-limit por cuenta** | Crear cuentas (OAT-019) | Depende del coste de registro |
| **Device fingerprinting** | Navegador automatizado real, perfiles rotados, *antidetect browsers* | Eficaz contra el atacante casual |
| **Verificación de identidad** (tarjeta, teléfono, KYC) | Cuesta dinero real al atacante | <mark style="background: #8000E1A6;">La única que cambia la economía</mark> |
| **Límites de negocio** (N unidades por cuenta y ventana) | No se evade: es una regla de negocio | La que de verdad funciona |

<mark style="background: #FF5582A6;">La última fila es la recomendación principal de cualquier informe de esta categoría</mark>. Todas las demás elevan el coste del ataque; solo un límite de negocio lo hace imposible, y además no molesta al usuario legítimo.

> [!important]+ Cómo se reporta
> Un hallazgo de esta categoría se cae en triage si se escribe en términos técnicos. Lo que lo sostiene es la **cuantificación**: cuántas unidades se pueden acaparar, cuánto vale cada una, cuánto cuesta ejecutar el ataque y en cuánto tiempo. "Se pueden crear 10.000 cuentas por hora, cada una con 5 € de crédito de bienvenida, sin ninguna verificación" es un número que el negocio entiende. "No hay rate-limiting en el registro" no lo es.

# Prevención

- **Límites de negocio** explícitos: unidades por cuenta y ventana, cuotas, caducidad corta de reservas sin renovación indefinida.
- **Coste de identidad**: verificación de teléfono o tarjeta en los flujos que reparten valor, y detección de emails desechables y *plus addressing*.
- **Controles de acceso estrictos** sobre los datos que habilitan el abuso (el calendario de descuentos del caso base).
- **Validación del orden del flujo** en el servidor: cada etapa comprueba que las anteriores se completaron.
- **Detección de patrones no humanos** proporcional al riesgo, asumiendo que es ralentización y no bloqueo.

Siguiente: [[07 - Server-Side Request Forgery (API7)|SSRF]], donde encadenamos mass assignment con lectura de ficheros del servidor.

## Fuentes

- OWASP — [API6:2023 Unrestricted Access to Sensitive Business Flows](https://owasp.org/API-Security/editions/2023/en/0xa6-unrestricted-access-to-sensitive-business-flows/)
- OWASP — [Automated Threats to Web Applications](https://owasp.org/www-project-automated-threats-to-web-applications/); la tabla OAT-001…OAT-021 se verificó contra los ficheros del [repositorio del proyecto](https://github.com/OWASP/www-project-automated-threats-to-web-applications/tree/master/assets/oats/EN) el 2026-12-23. OAT-003 aparece con dos nombres (*Ad Fraud* en la edición antigua, *Cost-Inflation Fraud* en la actual)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
