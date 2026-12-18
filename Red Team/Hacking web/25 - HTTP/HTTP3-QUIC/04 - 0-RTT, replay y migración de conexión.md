---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/H3
Descripción: "Los tres vectores que QUIC trae de fábrica y no tienen análogo en TCP: replay de early data, abuso de la migración de conexión y amplificación del handshake"
Fecha de actualización: 2026-12-18
Nota previa: "[[03 - QPACK - Header Accordions y agotamiento de recursos]]"
Nota siguiente: "[[05 - Race conditions sobre HTTP-3]]"
Area: "[[HTTP3-QUIC.base|HTTP3/QUIC]]"
---

Las tres propiedades que hacen a QUIC rápido y resistente son, cada una, una superficie. <mark style="background: #ADCCFFA6;">El 0-RTT hace replayable la primera petición **por diseño**; la migración de conexión rompe la equivalencia "sesión = IP"; y el handshake sobre UDP es amplificable salvo que el servidor se defienda activamente</mark>. Ninguna es un bug: las tres son comportamientos documentados en los RFC cuyo riesgo se delega **a la capa de aplicación**. Es decir: a la app que estás auditando.

# 1 · 0-RTT: replay por diseño

## Qué es el early data

Cuando un cliente ya ha hablado antes con un servidor, guarda un `PSK` (clave precompartida) de aquella sesión. En la siguiente conexión puede enviar **datos de aplicación en el primer vuelo**, sin esperar a que termine el handshake: eso es **0-RTT** o *early data*. El ahorro de un viaje completo es enorme en móvil.

El precio es estructural. Un atacante que **capture** ese primer vuelo puede **reenviarlo** tal cual: no hay nada en el handshake 0-RTT que ate la petición a un momento concreto, porque todavía no se ha negociado nada fresco. El [RFC 9001 §2.1](https://www.rfc-editor.org/rfc/rfc9001#section-2.1) lo dice sin rodeos: *"0-RTT is not suitable for carrying instructions that might initiate any action that could cause unwanted effects if replayed"*.

```text
Atacante en la ruta captura el primer vuelo 0-RTT:
   [Initial + 0-RTT]  POST /api/transfer  {"to":"X","amount":100}
Lo reenvía N veces  →  N transferencias, si el back-end no deduplica
```

<mark style="background: #FFB86CA6;">No hace falta descifrar nada</mark>. El atacante no sabe qué contiene el paquete; solo lo repite. Y el servidor lo descifra y lo procesa como legítimo.

## Lo que el RFC obliga y lo que las apps incumplen

[RFC 8470](https://www.rfc-editor.org/rfc/rfc8470) define el contrato para HTTP:

| Mecanismo | Definición exacta |
| - | - |
| Cabecera `Early-Data` | Un intermediario marca que la petición llegó en early data. <mark style="background: #FFB8EBA6;">Tiene **un solo valor válido: `1`**</mark> |
| Estado `425 (Too Early)` | *"the server is unwilling to risk processing a request that might be replayed"* |
| Regla del cliente | **MAY** mandar métodos **seguros** en early data; **MUST NOT** mandar métodos inseguros, ni aquellos cuya seguridad se desconozca |
| Reintento | El cliente **MUST** reintentar ante un `425`, y <mark style="background: #FFB8EBA6;">ese reintento **MUST NOT** ir en early data</mark> |

El propio RFC 8470 §3 añade el matiz que lo hace explotable en la práctica: *"some resources produce side effects with safe methods, so this cannot be universally relied upon"*. Traducido: <mark style="background: #FF5582A6;">un `GET` que consume un token de un solo uso, incrementa un contador, dispara un envío de email o gasta cuota **es** un objetivo de replay</mark>, aunque formalmente sea un método "seguro".

## Cómo se prueba

1. **¿Acepta 0-RTT?** Reanudar sesión y enviar early data. `curl` no expone un flag directo de 0-RTT, así que esto se hace con el cliente de ejemplo de `ngtcp2`/`quiche` o con un script sobre `aioquic`.
2. **¿Marca el servidor las peticiones de early data?** Buscar si el back-end recibe la cabecera `Early-Data: 1`. Si **no** la propaga, la app no puede ni saber que la petición es replayable → hallazgo de diseño.
3. **¿Devuelve `425` en endpoints sensibles?** Si un `POST /api/*` autenticado se procesa en early data sin devolver `425`, el camino está abierto.
4. **Busca efectos secundarios en métodos seguros.** Endpoints `GET` que consumen tokens, confirman acciones (`/confirm?token=`), cuentan, o mandan correo. Son el blanco real.

> [!important]+ Cómo se reporta esto
> El hallazgo es **"el servidor acepta 0-RTT y el back-end no diferencia las peticiones de early data"**, con un PoC de replay contra un endpoint idempotente (no uno que mueva dinero). La mitigación que recomienda el propio [RFC 9001 §9.2](https://www.rfc-editor.org/rfc/rfc9001#section-9.2) es la más tajante: *disabling 0-RTT entirely is the most effective defense*. El RFC también deja claro que la responsabilidad de gestionar el riesgo <mark style="background: #8000E1A6;">*"lies with an application protocol"*</mark> — es decir, es de la app, no de la librería QUIC. Eso convierte esto en un hallazgo **de aplicación**, defendible en un informe.

El paralelo exacto en TLS clásico es el 0-RTT de TLS 1.3, ya señalado en [[02 - Handshake TLS 1.2 y 1.3]]. La diferencia es que en HTTP/3 el 0-RTT viene activado por defecto en muchos más despliegues.

> [!info]+ El giro inesperado: `Early-Data` como trigger de desync
> La cabecera no solo marca replay. La investigación **HTTP Terminator** encontró que un `Early-Data: experimental` —un valor que **no** es el `1` del RFC— provocaba un **desync** en un objetivo real (aparentemente Azure Application Gateway tras Akamai). <mark style="background: #FF5582A6;">Una cabecera "de metadatos" que rompe el framing</mark>. Detalle en [[21 - Shared-Parser Confusion y los vectores de HTTP Terminator]].

# 2 · Migración de conexión: la sesión deja de ser una IP

## El mecanismo

TCP identifica una conexión por la 4-tupla. QUIC usa un **Connection ID** opaco, así que la conexión <mark style="background: #ADCCFFA6;">sobrevive a cambiar de IP, de puerto o de interfaz</mark> ([RFC 9000 §9](https://www.rfc-editor.org/rfc/rfc9000#section-9)). Para que eso no se convierta en un primitivo de spoofing, QUIC obliga a **validar la ruta nueva** antes de confiar en ella: el endpoint envía un `PATH_CHALLENGE` con datos aleatorios y el otro extremo debe devolverlos en un `PATH_RESPONSE` ([§8.2](https://www.rfc-editor.org/rfc/rfc9000#section-8.2)).

Dos reglas del §9.5 conviene tener exactas, porque marcan qué es violación y qué no:

- **Obligatoria**: *"An endpoint MUST NOT reuse a connection ID when sending from more than one local address"*. Reutilizar el mismo Connection ID desde dos direcciones es, literalmente, incumplir el estándar — y es lo que permite **correlacionar** al cliente entre redes.
- **Recomendada** (solo `SHOULD`): proveer Connection IDs nuevos **antes** de que el par migre. Que sea `SHOULD` y no `MUST` es la grieta: una implementación conforme puede dejar al cliente sin IDs frescos.

## Qué rompe en la defensa

| Control que asume "sesión = IP" | Qué le pasa con migración |
| - | - |
| Rate limiting por IP | <mark style="background: #FFB86CA6;">Se evade cambiando de ruta sin perder la sesión</mark> |
| Listas de bloqueo / geofencing | La conexión sigue viva tras el cambio de IP |
| Atar la sesión de aplicación a la IP | Rompe legítimamente a usuarios móviles → o se desactiva, o genera falsos positivos |
| Correlación de logs y forense | Una sesión aparece desde N IPs sin que haya habido robo de sesión |

Lo relevante para un informe no es "QUIC permite migrar" —eso es la especificación— sino <mark style="background: #FF5582A6;">que los controles de seguridad de la app o del WAF siguen asumiendo lo contrario</mark>. Un rate limit por IP delante de un endpoint de login, sobre HTTP/3, es un control roto.

## Los bugs de implementación de la migración

Validar rutas correctamente es difícil, y las implementaciones fallan. El trabajo *SpecDrill: Conformance Testing for QUIC Migration and Path Validation* ([arXiv 2612.15937](https://arxiv.org/pdf/2612.15937), preprint dic-2026) construye un banco de pruebas de conformidad específicamente para esto, lo que da la medida del problema: hizo falta una herramienta dedicada porque las pilas **no** implementan la validación de ruta de forma uniforme. Qué probar:

- ¿Acepta el servidor tráfico por una ruta nueva **antes** de completar el `PATH_CHALLENGE`?
- ¿Aplica el límite de anti-amplificación a la ruta nueva? ([§9.3.1](https://www.rfc-editor.org/rfc/rfc9000#section-9.3.1) remite al §8 para eso.)
- ¿Valida la ruta **anterior** al volver a ella? El §9.3.3 es explícito: *"endpoints MUST validate the previously active path using a PATH_CHALLENGE frame"*.
- ¿Permite reutilizar el Connection ID desde dos direcciones, violando el `MUST NOT` del §9.5?

Un "sí" a la primera o un "no" a la segunda convierten la migración en un **primitivo de amplificación reflejada**: el atacante falsea la dirección de la víctima y el servidor le envía datos.

# 3 · Amplificación del handshake

QUIC va sobre **UDP**, que no tiene handshake de tres vías: un servidor puede recibir un datagrama con dirección de origen falsificada y responder a la víctima. Es la receta clásica del ataque de amplificación reflejada (como en DNS o NTP).

QUIC se defiende con dos piezas:

**El límite de anti-amplificación.** Antes de validar la dirección del cliente, <mark style="background: #ADCCFFA6;">el servidor **MUST NOT** enviar más de **tres veces** los bytes que ha recibido</mark> ([RFC 9000 §8.1](https://www.rfc-editor.org/rfc/rfc9000#section-8.1)). De ahí viene la regla de que el `Initial` del cliente debe rellenarse hasta al menos 1200 bytes: para que el servidor tenga "presupuesto" suficiente para responder con su certificado.

**El paquete `Retry`.** El servidor puede negarse a seguir hasta demostrar que el cliente recibe en la dirección que dice: envía un `Retry` con un **token** que el cliente *"MUST be repeated ... in all Initial packets it sends for that connection"* ([§8.1.2](https://www.rfc-editor.org/rfc/rfc9000#section-8.1.2)). El viaje de ida y vuelta del token **es** la validación. Una vez llega un `Initial` con token, el servidor ya no puede mandar otro `Retry`: solo aceptar o rechazar.

<mark style="background: #FFB86CA6;">El problema no es el diseño, es el coste</mark>: cada handshake obliga al servidor a hacer criptografía asimétrica. Un **flood de handshakes** desde direcciones falsificadas consume CPU aunque el límite 3× impida la amplificación de ancho de banda. Es por eso que existen trabajos como *TurboRetry: Mitigating Large-Scale QUIC Handshake Floods with Off-the-Shelf DPU Offloading* ([arXiv 2608.02264](https://arxiv.org/pdf/2608.02264), 2026), que descarga la validación `Retry` en hardware — la señal de que el problema es real a escala de producción.

Qué comprobar en una auditoría:

1. ¿Emite el servidor paquetes `Retry` bajo carga, o acepta todo handshake a ciegas?
2. ¿Respeta el límite 3× con clientes que mandan `Initial` mínimos?
3. ¿Hay rate limiting de handshakes por prefijo de red en el borde?

# Resumen de los tres vectores

| Vector | Causa | Hallazgo reportable | Mitigación de fondo |
| - | - | - | - |
| **Replay de 0-RTT** | Early data es replayable por diseño | El back-end procesa early data sin distinguirla ni devolver `425` | Desactivar 0-RTT, o `425` + `Early-Data` propagada |
| **Migración** | La sesión no está atada a la IP | Controles (rate limit, bloqueo) que asumen IP fija | Controles por identidad/sesión, no por IP |
| **Amplificación** | UDP sin handshake de 3 vías | Ausencia de `Retry` o del límite 3× | `Retry` bajo carga + rate limit por prefijo |

## Fuentes

- [RFC 8470 — Using Early Data in HTTP](https://www.rfc-editor.org/rfc/rfc8470) §4, §5.1 y §5.2 — `Early-Data: 1`, `425 (Too Early)` y las reglas de método seguro
- [RFC 9001 §2.1 y §9.2 — Replay Attacks with 0-RTT](https://www.rfc-editor.org/rfc/rfc9001#section-9.2) — el riesgo y su delegación a la capa de aplicación
- [RFC 9000 §8.1 — Address Validation](https://www.rfc-editor.org/rfc/rfc9000#section-8.1), §8.1.2 (Retry), [§8.2](https://www.rfc-editor.org/rfc/rfc9000#section-8.2) (PATH_CHALLENGE/RESPONSE) y [§9 — Connection Migration](https://www.rfc-editor.org/rfc/rfc9000#section-9) (§9.3.3 y §9.5)
- [SpecDrill: Conformance Testing for QUIC Migration and Path Validation](https://arxiv.org/pdf/2612.15937) — preprint dic-2026
- [TurboRetry: Mitigating Large-Scale QUIC Handshake Floods](https://arxiv.org/pdf/2608.02264) — preprint 2026
