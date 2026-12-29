---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-negocio
  - Tipo/Playbook
Descripción: "El procedimiento completo: enumerar las invariantes del dominio antes de tocar nada, la matriz de manipulación de ocho ejes y por qué se observa el estado y no la respuesta"
Fecha de actualización: 2026-12-29
Nota previa: "[[09 - Arsenal para lógica de negocio]]"
Nota siguiente:
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

Esta nota encadena el sub-tema en el orden en que se caza lógica contra un objetivo real. Tres cosas la distinguen de cualquier otra clase de bug:

1. <mark style="background: #ADCCFFA6;">**No hay patrón que escanear.**</mark> Un escáner no sabe que un pedido no debería poder tener cantidad negativa, porque eso no es una firma: es una **regla del negocio**. Por eso el primer paso no es probar, es entender el dominio.
2. **Se cazan invariantes, no payloads.** Una invariante es algo que siempre debe ser cierto («el saldo nunca es negativo», «un cupón se usa una vez», «nadie ve datos de otra organización»). <mark style="background: #FF5582A6;">El bug es la petición que rompe una invariante</mark>, y para encontrarla hay que haberla escrito antes.
3. **Se observa el estado, no la respuesta.** Un `200` no dice nada; un saldo que cambió de forma imposible, sí. Esto es lo que más se falla.

# El flujo

```mermaid
flowchart TD
    A["1 · Entender el dominio<br/>¿qué vende, qué cobra, qué promete?"] --> B["2 · Enumerar invariantes<br/>escríbelas, una por línea"]
    B --> C["3 · Mapear los flujos<br/>como máquinas de estado"]
    C --> D["4 · Matriz de manipulación<br/>8 ejes × cada parámetro"]
    D --> E["5 · Diferencial con dos cuentas"]
    E --> F["6 · Mirar el ESTADO,<br/>no la respuesta"]
    F --> G{"¿Se rompió<br/>una invariante?"}
    G -->|"No"| D
    G -->|"Sí"| H["7 · Traducir a impacto<br/>de negocio y reportar"]
    style B fill:#ffb86c
    style F fill:#8000e1,color:#fff
    style H fill:#ff5582,color:#fff
```

# Señales

## La matriz de manipulación: ocho ejes por cada parámetro

| Eje | Qué envías | A dónde va |
| - | - | - |
| **Signo / rango** | negativo, cero, enorme, límites del tipo | [[03 - Bugs numéricos, de moneda y de cantidad\|numéricos]] |
| **Tipo** | string donde va número, array donde va escalar, objeto donde va string | confusión de tipo |
| **Presencia** | eliminar el parámetro, duplicarlo, enviarlo vacío | validación que solo mira lo presente |
| **Identidad** | el valor de otro usuario u objeto | [[06 - Introducción a IDOR\|IDOR]] |
| **Campos extra** | `is_admin`, `role`, `price`… | [[01 - Parameter tampering y mass assignment\|mass assignment]] |
| **Flujo** | saltar, repetir o reordenar pasos; concurrencia | [[02 - Fallos de flujo y máquina de estados\|máquina de estados]] · [[04 - Playbook de Race Conditions\|race]] |
| **Repetición** | reenviar la petición tal cual; cambiar la clave de idempotencia | [[06 - Idempotencia, reintentos y webhooks\|idempotencia]] |
| **Dinero** | importe, divisa y unidad mínima desalineados; webhook fabricado | [[05 - Lógica de pagos y pasarelas\|pagos]] |
| **Tenant** | `organization_id` ajeno, en creación **y** en edición | [[07 - Lógica multi-tenant y de organización\|multi-tenant]] |

## Lo que delata un logic bug

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| El estado final es **imposible** por la vía legítima | invariante rota | es el hallazgo; documenta antes/después |
| La UI no deja enviar un valor pero la API lo acepta | la validación vive **solo en el cliente** | parameter tampering |
| Un campo que no está en el formulario **se persiste** | binding automático | mass assignment |
| Un paso del flujo se puede saltar y el siguiente lo acepta | la máquina de estados no valida de dónde vienes | fallo de flujo |
| El mismo webhook entregado dos veces produce dos efectos | <mark style="background: #FF5582A6;">no hay idempotencia</mark> | y los webhooks se reentregan **por diseño** |
| El importe viaja en el cliente y la pasarela lo acepta | la confianza está en el sitio equivocado | lógica de pagos |
| Un `organization_id` ajeno funciona al **crear** aunque falle al leer | nadie valida el tenant en escritura | el hueco multi-tenant más común |
| Un descuento se apila consigo mismo | el límite se comprueba antes de aplicar | abuso de límites |
| Un redondeo deja una fracción a tu favor, repetible | error de unidad mínima | bug numérico con impacto acumulativo |
| Un importe negativo invierte el sentido de la operación | sin validación de signo | el clásico, y sigue vivo |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Haz el flujo completo **bien**, primero, y anota el estado en cada paso</mark>. Ése es el control, y en lógica de negocio es más importante que en ninguna otra clase: sin saber cómo queda el sistema cuando todo va bien, no puedes reconocer un estado anómalo. Y el segundo control son **dos cuentas**: sin la segunda, no distingues «esto me está permitido» de «no hay comprobación».

# 1-3 · Las tres fases que casi nadie hace

**Entender el dominio.** Qué vende, qué cobra, qué promete, qué roles existen y qué puede hacer cada uno. Media hora leyendo la documentación del producto rinde más que un día de fuzzing.

**Enumerar invariantes.** Escríbelas, literalmente, una por línea. «El saldo nunca es negativo.» «Un cupón se aplica una vez por pedido.» «Un usuario invitado no puede cambiar el rol de quien le invitó.» <mark style="background: #8000E1A6;">Cada invariante escrita es una hipótesis comprobable; sin la lista, estás improvisando</mark>.

**Mapear los flujos** como máquinas de estado: qué estados hay, qué transiciones están permitidas, y qué pasa si llegas a un estado por una transición que no existe → [[02 - Fallos de flujo y máquina de estados|02]].

# 4-6 · El barrido, y dónde se mira

La matriz de § Señales se recorre **por parámetro**, no por endpoint: ocho ejes contra cada campo que el flujo acepta. Y después de cada envío, la pregunta no es qué respondió, sino **qué quedó**: el saldo, el estado del pedido, el contador de usos, la pertenencia del objeto. El método completo y las pruebas diferenciales están en [[08 - Detección y metodología de la lógica de negocio|08]], y la configuración real del instrumental en [[09 - Arsenal para lógica de negocio|09]].

# 7 · Reporte

<mark style="background: #FFB86CA6;">Un logic bug se reporta en el idioma del negocio, no en el de la técnica</mark>: no «el parámetro `qty` acepta negativos», sino «un cliente puede generar saldo a su favor pidiendo cantidad negativa, por importe ilimitado». Hace falta: la invariante rota, el estado antes y después, la petición exacta, y el impacto cuantificado. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Aquí se tocan datos reales de verdad
> <mark style="background: #FF5582A6;">Explotar lógica de negocio mueve dinero, pedidos y permisos en producción</mark>. Usa los importes más pequeños posibles, una sola vez, y deja escrito en el informe qué quedó inconsistente para que lo reviertan. Un pedido de 10.000 € a céntimo no es mejor PoC que uno de 0,01 €, y sí es un problema contable del cliente.

# Criterio de abandono

- Las invariantes escritas, recorridas con los ocho ejes y con dos cuentas, y ninguna se rompe → la lógica es sólida. <mark style="background: #FFB8EBA6;">Eso se reporta</mark>, con la lista de invariantes verificadas: es de lo más valioso que puede llevarse un cliente.
- No consigues entender el dominio lo suficiente para escribir invariantes → **ese es el bloqueo real**. Pide documentación, una demo o una cuenta con datos; seguir probando sin saber qué debería pasar no produce hallazgos, produce ruido.
- La validación está duplicada en cliente y servidor y el servidor gana siempre → cierra el eje de parameter tampering y pasa a **flujo** y **concurrencia**, que son los que sobreviven a la validación por campo.
- Hay idempotencia real con clave por operación y los webhooks van firmados → el eje de repetición está cerrado. Documéntalo como control efectivo.
- Encuentras un estado anómalo pero no tiene consecuencia de negocio → es un hallazgo menor, y así se reporta. Inflarlo quema credibilidad más rápido en esta clase que en ninguna otra, porque el cliente **sí** entiende su propio negocio.
- El flujo crítico (pagos, facturación) está fuera de alcance → párate ahí. Tocar la pasarela de un cliente sin autorización explícita para esa fase no es una zona gris.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a la lógica de negocio|00 · por qué los escáneres no lo ven]] · [[01 - Parameter tampering y mass assignment|01]] · [[02 - Fallos de flujo y máquina de estados|02 · flujo]] · [[03 - Bugs numéricos, de moneda y de cantidad|03 · numéricos]] · [[04 - Abuso de límites, descuentos y concurrencia de negocio|04 · límites]] · [[05 - Lógica de pagos y pasarelas|05 · pagos]] · [[06 - Idempotencia, reintentos y webhooks|06 · idempotencia]] · [[07 - Lógica multi-tenant y de organización|07 · multi-tenant]] · [[08 - Detección y metodología de la lógica de negocio|08 · metodología]] · [[09 - Arsenal para lógica de negocio|09 · arsenal]].
