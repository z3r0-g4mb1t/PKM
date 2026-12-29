---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Race-Conditions
  - Tipo/Playbook
Descripción: "El procedimiento completo: encontrar la ventana TOCTOU, ganar la carrera con el single-packet attack y los dos obstáculos que arruinan intentos en silencio"
Fecha de actualización: 2026-12-29
Nota previa: "[[03 - Detección, prevención y arsenal de Race Conditions]]"
Nota siguiente:
Area: "[[Race Conditions.base|Race Conditions]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres ideas, y la tercera es la que separa un intento fallido de uno concluyente:

1. <mark style="background: #ADCCFFA6;">**La carrera es un problema de sincronización, no de volumen.**</mark> Mandar 500 peticiones en paralelo con un script no gana nada: el jitter de red las reparte. El *single-packet attack* convierte una carrera remota en una local.
2. **`limit-overrun` no es el único patrón.** El encuadre clásico (gastar un cupón dos veces) es solo el caso visible. Las ventanas TOCTOU viven también en validaciones multi-paso, en comprobaciones de estado y en cualquier «lee, decide, escribe».
3. <mark style="background: #FF5582A6;">**Dos cosas matan la carrera en silencio**</mark>: el *session-based locking* —que serializa todas las peticiones de la misma cookie— y la latencia de la primera petición de una conexión nueva. Si no las controlas, concluyes «no es vulnerable» sin haber competido.

# El flujo

```mermaid
flowchart TD
    A["1 · Localizar la ventana<br/>lee → decide → escribe"] --> B["2 · Medir el estado<br/>antes y después, en serie"]
    B --> C["3 · Preparar el disparo<br/>una conexión HTTP/2"]
    C --> D["Connection warming<br/>petición inocua primero"]
    D --> E["Encolar 20-30 peticiones<br/>reteniendo el fragmento final"]
    E --> F["Soltar todo junto<br/>→ un paquete TCP"]
    F --> G{"¿El estado final<br/>es imposible?"}
    G -->|"No, secuencial"| H{"¿Session locking?"}
    H -->|"Sí"| I["Cookie distinta por petición"]
    H -->|"No"| J["La ventana no existe<br/>o es demasiado estrecha"]
    I --> F
    G -->|"Sí"| K["4 · Medir el impacto<br/>y reportar"]
    style F fill:#ffb86c
    style K fill:#ff5582,color:#fff
```

# Señales

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| El estado final es **aritméticamente imposible** (dos usos de un cupón de uno, saldo negativo, dos objetos con el mismo número) | ganaste la carrera | es la confirmación: nada más la demuestra mejor |
| Todas las peticiones responden, pero el resultado es **perfectamente secuencial** | no competiste | mira los dos obstáculos antes de descartar |
| Las respuestas llegan espaciadas en el tiempo pese al disparo simultáneo | <mark style="background: #FF5582A6;">*session-based locking*</mark>: el framework serializa por cookie | una sesión distinta por petición → [[02 - El single-packet attack (modernización 2023)\|02]] |
| La primera petición del lote tarda mucho más que el resto | latencia de conexión nueva (setup TLS) | *connection warming*: manda una inocua antes |
| Unas pocas ganan y la mayoría no | la ventana existe pero es estrecha | sube el número de peticiones hasta el techo de MTU, no más |
| El servidor responde `429` al lote | hay rate limit en el camino | el single-packet suele pasar por debajo; si no, reduce el lote |
| El payload no cabe en ~1.500 bytes | <mark style="background: #FFB8EBA6;">techo práctico: 1 MTU de Ethernet</mark> | 20-30 peticiones típicas, no más |
| Hay `Idempotency-Key` o un token de un solo uso por operación | la defensa correcta está puesta | la carrera está cerrada en ese endpoint |
| El endpoint es `HTTP/1.1` y no negocia `HTTP/2` | no hay multiplexado | queda *last-byte sync*, más frágil |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Haz la operación **en serie** primero</mark>, dos veces, y mira el estado resultante. Ése es tu control: te dice qué pasa cuando la aplicación funciona bien, y es lo único contra lo que puedes comparar el resultado del disparo simultáneo. Sin él no sabes si el estado final es anómalo. Y si el lote entero responde pero el estado es exactamente el de dos operaciones secuenciales, **no has competido**: no es un resultado negativo, es un intento no concluyente.

# 1 · Dónde está la ventana

El patrón es siempre «**lee → decide → escribe**» sin transacción ni bloqueo:

- Canjear, aplicar o consumir algo con un límite: cupones, créditos, invitaciones, plazas, cantidades de stock.
- Transferencias y retiradas, donde el saldo se lee antes de restarse.
- Validaciones multi-paso donde un paso comprueba y otro ejecuta.
- Cambios de estado que asumen un orden: confirmar, cancelar, aprobar.
- Registro y unicidad: dos cuentas con el mismo identificador «único».
- Subidas de fichero, entre que se escribe y se valida → [[09 - Nombre de fichero y race conditions|nombre de fichero y race conditions]].

El encuadre completo, y por qué el material clásico se queda corto, en [[00 - Fundamentos de Race Conditions (TOCTOU)|fundamentos]] y [[01 - Explotación clásica de Race Conditions|explotación clásica]].

# 2-3 · Ganar la carrera

El procedimiento del *single-packet attack*, que aprovecha el multiplexado de HTTP/2:

1. Abrir **una sola** conexión HTTP/2.
2. Encolar 20-30 peticiones, cada una reteniendo un **fragmento final** — sin cuerpo: cabeceras sin el flag `END_STREAM` y retener el frame `DATA` vacío; con cuerpo: retener el último byte.
3. Esperar ~100 ms a que todo lo demás llegue y se bufferice en el servidor sin procesar.
4. Soltar todos los fragmentos retenidos juntos, con Nagle agrupándolos → **un único paquete TCP**.

<mark style="background: #8000E1A6;">Como todas se completan en ese paquete, el orden deja de depender del jitter de red</mark>. La técnica sigue viva y ampliada: *First Sequence Sync* extiende el límite más allá de una MTU → [[02 - El single-packet attack (modernización 2023)|02]].

# 4 · Reporte

El endpoint y **la ventana concreta** (qué se lee, qué se decide, qué se escribe), el estado antes y después, y la prueba de que el resultado es imposible por la vía legítima. La técnica usada y el número de peticiones. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Esto deja el sistema del cliente en un estado inconsistente
> <mark style="background: #FF5582A6;">Una race condition ganada **cambia datos de producción**</mark>: un saldo mal, un cupón gastado de más, dos registros duplicados. Dispara el lote **una vez**, con los valores más pequeños posibles, y deja escrito en el informe qué quedó inconsistente para que lo corrijan. Repetirlo «para estar seguro» multiplica el daño sin añadir evidencia.

# Criterio de abandono

- El control en serie y el disparo simultáneo dan **el mismo** estado final, con session locking descartado y *connection warming* hecho → la operación es transaccional. Documéntalo como control efectivo.
- Las respuestas llegan espaciadas y no consigues sortear el locking ni con sesiones distintas → el framework serializa por diseño en ese endpoint. Prueba otro que no comparta sesión.
- Sólo `HTTP/1.1` y el *last-byte sync* no sincroniza lo suficiente → la ventana puede existir y no ser alcanzable desde tu posición de red. <mark style="background: #FFB8EBA6;">Dilo así</mark>: no es «no vulnerable», es «no explotable remotamente con esta latencia».
- El payload no cabe en una MTU y *First Sequence Sync* tampoco llega → el ataque no entra por tamaño. Busca una variante de la operación con menos cuerpo.
- Hay `Idempotency-Key`, token de un solo uso o bloqueo a nivel de base de datos → la corrección está puesta → [[06 - Idempotencia, reintentos y webhooks|idempotencia]]. Cierra.
- Ganas la carrera pero el estado anómalo no tiene consecuencia de negocio → reporta el fallo técnico con su techo real. Una inconsistencia sin impacto es un hallazgo menor, y presentarla como crítica quema credibilidad.

> [!info]+ Notas que sostienen cada paso
> [[00 - Fundamentos de Race Conditions (TOCTOU)|00 · TOCTOU]] · [[01 - Explotación clásica de Race Conditions|01 · limit-overrun]] · [[02 - El single-packet attack (modernización 2023)|02 · single-packet]] · [[03 - Detección, prevención y arsenal de Race Conditions|03 · arsenal y prevención]]. La pata de negocio: [[04 - Abuso de límites, descuentos y concurrencia de negocio|concurrencia de negocio]] · [[06 - Idempotencia, reintentos y webhooks|idempotencia]].
