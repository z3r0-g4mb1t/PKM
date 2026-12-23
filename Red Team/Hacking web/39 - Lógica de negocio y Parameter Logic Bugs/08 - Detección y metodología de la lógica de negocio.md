---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Tipo/Deteccion
Descripción: "El método para cazar lógica cuando no hay patrón que escanear: enumerar invariantes, mapear flujos y aplicar una matriz de manipulación sistemática"
Fecha de actualización: 2026-12-21
Nota previa: "[[07 - Lógica multi-tenant y de organización]]"
Nota siguiente: "[[09 - Arsenal para lógica de negocio]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

La lógica de negocio no tiene firma, así que la "detección" no es escanear sino **razonar y experimentar con método**. Este es el proceso que convierte la intuición en una caza sistemática y repetible, y lo que separa encontrar un logic bug por suerte de encontrarlos a propósito.

# Paso 1 — Entender el dominio

Antes de tocar nada, responde: ¿qué **valor** mueve esta aplicación (dinero, créditos, puntos, acceso, reputación)? ¿Qué acciones lo crean, lo transfieren o lo destruyen? <mark style="background: #ADCCFFA6;">Un logic bug casi siempre toca el flujo de valor</mark>. Un e-commerce → precios, cantidades, cupones, pagos, reembolsos. Un SaaS → planes, cuotas, invitaciones, roles. Lee la documentación, los términos de uso y la ayuda: describen las reglas que el código **debería** imponer.

# Paso 2 — Enumerar invariantes

Escribe la lista de "cosas que el sistema cree siempre ciertas" (ver [[00 - Introducción a la lógica de negocio|la intro]]). Cada invariante es una hipótesis de ataque: *"se supone que X; ¿qué pasa si fuerzo ¬X?"*. Ejemplos: el precio pagado = precio de catálogo; la cantidad ≥ 1; un cupón se usa una vez; sólo se edita el propio perfil; para confirmar hay que haber pagado.

# Paso 3 — Mapear los flujos

Recorre cada funcionalidad sensible con el proxy grabando y documenta la **secuencia de peticiones**, el orden y qué estado cambia cada una (ver [[02 - Fallos de flujo y máquina de estados|máquina de estados]]). Sin el mapa no puedes saltar, repetir ni reordenar pasos de forma dirigida.

# Paso 4 — Matriz de manipulación

Para **cada parámetro** de cada petición del flujo, aplica sistemáticamente:

| Eje | Qué envías |
| - | - |
| Signo / rango | negativo, cero, enorme, límites de tipo (ver [[03 - Bugs numéricos, de moneda y de cantidad\|numéricos]]) |
| Tipo | string donde va número, array donde va escalar, objeto donde va string |
| Presencia | eliminar el parámetro, duplicarlo, enviarlo vacío |
| Identidad | el valor de otro usuario/objeto (→ [[06 - Introducción a IDOR\|IDOR]]) |
| Campos extra | `is_admin`, `role`, `price`… (→ [[01 - Parameter tampering y mass assignment\|mass assignment]]) |
| Flujo | saltar/repetir/reordenar pasos; concurrencia (→ [[04 - Abuso de límites, descuentos y concurrencia de negocio\|race]]) |
| Repetición | reenviar la petición tal cual; cambiar la clave de idempotencia (→ [[06 - Idempotencia, reintentos y webhooks\|idempotencia]]) |
| Dinero | importe, divisa y unidad mínima desalineados; webhook fabricado (→ [[05 - Lógica de pagos y pasarelas\|pagos]]) |
| Tenant | `organization_id`/`tenant_id` ajeno, en creación y en edición (→ [[07 - Lógica multi-tenant y de organización\|multi-tenant]]) |

<mark style="background: #FF5582A6;">La clave no es creatividad infinita sino cobertura sistemática</mark>: la mayoría de logic bugs cae en una de esas celdas.

# Paso 5 — Pruebas diferenciales con dos cuentas

Ten **dos cuentas tuyas** (y si hay roles, una de cada rol). Compara qué devuelve cada una y prueba si la acción de una afecta a la otra. Esto revela control de acceso roto y permite demostrar impacto sin tocar usuarios reales — imprescindible para el reporte.

En SaaS B2B el montaje mínimo no son dos cuentas sino **dos organizaciones**, con un usuario de cada rol dentro de una y un recurso identificable en cada una; el detalle está en [[07 - Lógica multi-tenant y de organización|la nota de multi-tenant]]. <mark style="background: #FFB8EBA6;">Nombra los recursos de prueba de forma reconocible</mark> (`canario-org-A-20261221`) — cuando uno aparezca donde no debe, lo sabrás al instante y tendrás la evidencia ya etiquetada para el reporte.

# Paso 6 — Observa el estado, no sólo la respuesta

Un `200 OK` no confirma el bug; el **cambio de estado** sí. Tras cada intento, mira el saldo, el carrito, el pedido, el rol: ¿se aplicó algo que no debería? A veces el servidor responde con error pero **igualmente** ejecutó el efecto (especialmente en race conditions).

> [!important]+ Prevención (lo que recomiendas en el reporte)
> La causa raíz es siempre la misma: <mark style="background: #8000E1A6;">confiar en el cliente y no re-imponer la invariante en servidor</mark>. Las defensas: validar cada regla de negocio en el back-end sobre el valor ya parseado; re-derivar precio/identidad/privilegio desde la base de datos, nunca del cliente; usar DTOs/listas blancas contra el [[01 - Parameter tampering y mass assignment|mass assignment]]; claves de idempotencia y transacciones atómicas contra repetición y [[04 - Abuso de límites, descuentos y concurrencia de negocio|race]]; y re-verificar precondiciones en los endpoints de acción, no sólo en los de visualización. Un escáner nunca sustituye esta revisión: por eso es una habilidad de alto valor.

> [!info]+ Fuentes
> - [PortSwigger — How to prevent business logic vulnerabilities](https://portswigger.net/web-security/logic-flaws)
> - [OWASP WSTG — Business Logic Testing (4.10)](https://owasp.org/www-project-web-security-testing-guide/stable/4-Web_Application_Security_Testing/10-Business_Logic_Testing/)
