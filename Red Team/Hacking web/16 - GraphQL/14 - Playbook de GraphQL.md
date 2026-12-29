---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
  - Tipo/Playbook
Descripción: "El procedimiento completo: el oráculo de códigos de estado que dirige el fuzzing, reconstruir el esquema con la introspección cerrada, y por qué un 200 no es éxito"
Fecha de actualización: 2026-12-29
Nota previa: "[[13 - Arsenal de herramientas para GraphQL]]"
Nota siguiente:
Area: "[[GraphQL.base|GraphQL]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres reglas que cambian el resultado:

1. <mark style="background: #FF5582A6;">**Un `200` no significa éxito.**</mark> Es el error de lectura más caro del sub-tema: la spec dice que si la operación se ejecutó y no hubo *request error*, el código es `200` **aunque `errors[]` venga lleno**. Un `200` con errores te confirma que el campo existe y que el resolver falló — eso es información, no fracaso.
2. **El esquema es el objetivo intermedio, no el final.** Con introspección abierta es gratis; cerrada, hay siete vías para reconstruirlo. Sin esquema, todo lo demás es a ciegas.
3. **La autorización casi nunca está donde crees.** En Federation la aplica el router y no los subgrafos; en Hasura son metadatos; y en los caminos anidados la comprobación por campo <mark style="background: #8000E1A6;">se salta sola</mark>.

# El flujo

```mermaid
flowchart TD
    A["1 · Localizar el endpoint<br/>y fijar el transporte"] --> B{"¿Introspección<br/>abierta?"}
    B -->|"Sí"| C["Esquema completo, por fases"]
    B -->|"No"| D["2 · Reconstruir:<br/>field suggestions · 422 · errores"]
    C --> E["3 · Mapear la superficie<br/>queries · mutations · inputFields"]
    D --> E
    E --> F{"¿Qué buscas?"}
    F -->|"lectura ajena"| G["BOLA por camino anidado<br/>y global IDs"]
    F -->|"escritura"| H["Mutations: mass assignment<br/>desde inputFields"]
    F -->|"inyección"| I["Literal vs variable:<br/>el tipo como filtro accidental"]
    F -->|"coste"| J["Aliasing · batching<br/>· profundidad"]
    G --> R["4 · Reporte"]
    H --> R
    I --> R
    J --> R
    style B fill:#ffb86c
    style H fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## El oráculo de códigos de estado

Cada código mapea a una **fase del pipeline**, y es lo que convierte el fuzzing en algo dirigido:

| Código | Causa (§5.4 de la spec) | Qué te dice |
| - | - | - |
| `200` | operación ejecutada sin *request error* | <mark style="background: #FFB8EBA6;">incluso con `errors[]`</mark>: el campo **existe** y el resolver falló |
| `294` | hay `data` (aunque sea `null`) **y** `errors` | *Partial Success* |
| `400` | documento **no parseable** | fallo sintáctico: ni miró el esquema |
| `422` | fallo de **validación** o variables no coercionables | sintaxis válida, esquema lo rechaza → <mark style="background: #FFB86CA6;">aquí viven las *field suggestions*</mark> |
| `405` | mutation por `GET` | servidor conforme a la spec |
| `415` | `Content-Type` no soportado | marca qué tipos acepta → superficie de CSRF |
| `406` | `Accept` no satisfacible | negociación estricta |
| `413` | cuerpo demasiado grande | hay límite de tamaño: ajusta los ataques de coste |
| `503` | fallo del lado servidor | posible señal de que el ataque de coste **está funcionando** |

## El transporte

| Lo que ves | Qué significa |
| - | - |
| `Content-Type: application/graphql-response+json` | servidor conforme a la spec moderna |
| `Content-Type: application/json` ante un `Accept` moderno | modo **legacy** |
| Ignora el `Accept` y responde JSON | implementación propia o antigua |
| Acepta un **array** de operaciones | batching, que no está en la spec → amplificación |
| `extensions` con tracing o *persisted queries* | <mark style="background: #FFB8EBA6;">campo reservado a implementadores</mark>: superficie propia |
| Un `294` atraviesa la caché intermedia | no está registrado en IANA, así que la infraestructura no lo trata como cacheable ni lo reconoce |

> [!danger]+ Sin control, no hay oráculo
> Manda una operación que **sabes válida** y una con un campo **que sabes inexistente**, y guarda las dos respuestas. Esa pareja calibra todo: distingue `400` de `422`, te enseña si hay *field suggestions*, y revela si el servidor devuelve `200` con `errors[]` o cambia de código. <mark style="background: #FF5582A6;">Sin ese par, el fuzzing de campos produce ruido</mark>.

# 1-2 · Esquema: abierto o reconstruido

Con introspección abierta, se interroga **por fases** en vez de volcarla entera: el dump completo suele estar capado o ser ilegible → [[02 - Introspección y fuga de esquema|02]]. Cerrada, hay siete vías —*field suggestions* en el `422`, mensajes de error, nombres de operación filtrados por el cliente, el bundle JS, documentación olvidada— en [[03 - Reconstruir el esquema sin introspección|03]].

# 3 · Las cuatro superficies

| Superficie | Dónde está el bug | Nota |
| - | - | - |
| **Autorización** | la comprobación por campo falla en los **caminos anidados**, y los global ID son IDs disfrazados | [[05 - BOLA e IDOR en GraphQL\|05]] |
| **Escritura** | el catálogo de `inputFields` convierte el *mass assignment* en un ejercicio de lectura del esquema | [[08 - Mutations y escalada de privilegios\|08]] |
| **Inyección** | el sistema de tipos actúa de filtro accidental: <mark style="background: #8000E1A6;">literal y variable no se tratan igual</mark>, y los escalares personalizados no validan nada | [[06 - Inyecciones a través de GraphQL\|06]] |
| **Coste** | siete primitivas de amplificación, cada una cobrando en una fase distinta del pipeline | [[07 - Abuso de coste - aliasing, batching y DoS\|07]] |

Y dos arquitecturas que cambian dónde vive el control: **Apollo Federation** —el router autoriza, los subgrafos no, así que alcanzar un subgrafo directamente salta la autorización → [[04 - Apollo Federation y subgrafos|04]]— y **Hasura**, donde el esquema lo genera el motor y los permisos son metadatos → [[10 - Hasura y el GraphQL gestionado|10]].

# 4 · Reporte

La operación exacta (documento, `operationName` y `variables`), **el código y el cuerpo** que lo demuestran, qué dato ajeno o qué escritura se consiguió, y si fue por coste: la medida, no la anécdota. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ El ataque de coste es un DoS
> <mark style="background: #FF5582A6;">No lo lances contra producción sin autorización explícita y por escrito</mark>, y mídelo con una sola operación controlada en vez de con un barrido. Un `503` es un cliente caído, no una PoC elegante. Y en la telemetría: el endpoint responde `200` a casi todo, así que lo que delata el ataque son los **códigos de error dentro del cuerpo** y la cardinalidad de operaciones por token → [[11 - Defensas de GraphQL y cómo se evaden|11]].

# Criterio de abandono

- Introspección cerrada **y** sin *field suggestions* en el `422` **y** errores genéricos → la reconstrucción por error está cerrada. Quedan las vías del cliente: el bundle JS, las operaciones persistidas y la documentación pública. <mark style="background: #FFB8EBA6;">El esquema casi siempre está en el frontend</mark>.
- Esquema completo en la mano, matriz de queries y mutations recorrida con dos cuentas y sin un solo acceso cruzado → la autorización es coherente. Antes de cerrar, prueba los **caminos anidados**: un campo bien protegido en la raíz puede estar desprotegido dos niveles dentro.
- Hay límite de profundidad, de complejidad y de batching, y el `413` salta pronto → las siete primitivas de coste están contenidas. Documéntalo como control efectivo.
- Todo responde `200` con `errors[]` y ninguna operación cambia nada → estás leyendo mal el oráculo, no agotando la superficie. Vuelve a la pareja de calibración.
- Es Federation y no alcanzas ningún subgrafo directamente → el router es el único punto de entrada y la autorización vive donde debe. Cierra esa vía.
- `415` a todos los tipos salvo `application/json` con cabecera propia → no hay superficie de CSRF. Es la configuración correcta → [[09 - CSRF y confusión de content-type en GraphQL|09]].

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a GraphQL|00 · el pipeline]] · [[01 - GraphQL sobre HTTP - transporte y oráculo de respuestas|01 · transporte y oráculo]] · [[02 - Introspección y fuga de esquema|02]] · [[03 - Reconstruir el esquema sin introspección|03]] · [[04 - Apollo Federation y subgrafos|04]] · [[05 - BOLA e IDOR en GraphQL|05]] · [[06 - Inyecciones a través de GraphQL|06]] · [[07 - Abuso de coste - aliasing, batching y DoS|07]] · [[08 - Mutations y escalada de privilegios|08]] · [[09 - CSRF y confusión de content-type en GraphQL|09]] · [[10 - Hasura y el GraphQL gestionado|10]] · [[11 - Defensas de GraphQL y cómo se evaden|11]] · [[13 - Arsenal de herramientas para GraphQL|13 · arsenal]].
