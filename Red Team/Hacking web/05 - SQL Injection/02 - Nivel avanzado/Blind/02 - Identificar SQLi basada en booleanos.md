---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "Encontrar el punto de inyección en un endpoint de API y confirmar que la respuesta cambia de forma binaria según la lógica inyectada"
Fecha de actualización: 2026-12-29
Nota previa: "[[01 - Introducción a Blind SQL Injection]]"
Nota siguiente: "[[03 - Diseño del oráculo booleano]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
La SQLi `boolean-based` se identifica en dos pasos: encontrar el punto de inyección y confirmar que la respuesta cambia de forma binaria según la lógica inyectada. El escenario que sigue —una tienda con un registro de usuarios— ilustra dónde aparece hoy la SQLi: <mark style="background: #FF5582A6;">no en un formulario que muestra resultados, sino en un endpoint de API JSON consumido por JavaScript</mark>.

# El punto de inyección moderno: validación asíncrona

La página de registro comprueba en tiempo real si un nombre de usuario está disponible. Al perder el foco del campo, un script lanza:

```javascript
xhr.open("GET", "/api/check-username.php?u=" + usernameInput.value, true);
// respuesta: {"status":"available"}  ó  {"status":"taken"}
```

<mark style="background: #ADCCFFA6;">Este patrón —validación de username/email vía API que consulta la base de datos— es ubicuo en aplicaciones modernas y un punto de inyección que se pasa por alto</mark>: no es el campo de login obvio, sino un endpoint auxiliar que igualmente concatena la entrada en una consulta.

Hay una razón estructural por la que estos endpoints son más vulnerables que el login, y merece la pena interiorizarla: <mark style="background: #8000E1A6;">son código escrito aparte, por otra persona o en otro momento, para una consulta "trivial" que no pasó por la misma revisión</mark>. El login lo audita todo el mundo; un `check-username.php` de doce líneas, nadie. La lista de candidatos con esa misma firma:

- Validación de disponibilidad (`/api/check-username`, `/check-email`, `/validate-coupon`).
- Autocompletado y *typeahead* (`/api/suggest?q=`), que además suele usar `LIKE`.
- Contadores y badges (`/api/unread?folder=`).
- Endpoints de exportación e informes, con filtros y `ORDER BY` dinámicos.
- Webhooks y *callbacks* de pasarelas de pago, que nadie fuzzea porque no están en la UI.

Revisar el JavaScript del frontend para descubrir estos endpoints es parte de la [[01 - Detección de SQL Injection|metodología de detección]]: el *bundle* de la SPA contiene la lista completa de rutas de la API, incluidas las que la interfaz no usa.

# Paso 1: provocar el error

Probando nombres reales (`admin`, `maria`) la API responde `status: taken`. La señal de inyección aparece al enviar una comilla simple como nombre:

```http
GET /api/check-username.php?u=' HTTP/1.1
```

```text
HTTP/1.1 500 Internal Server Error
```

<mark style="background: #FFB86CA6;">El error 500 ante una sola comilla es el indicio clásico</mark>: la comilla rompe la consulta, que probablemente es:

```sql
SELECT Username FROM Users WHERE Username = '<u>'
```

Confirmación obligatoria antes de seguir: **dos** comillas (`u=''`) deben devolver `200` con `available`. Si `''` sigue dando 500, el error no venía del SQL **en este contexto** y estás persiguiendo un fantasma.

> [!warning]+ La prueba de las dos comillas solo decide en contexto de string
> <mark style="background: #FFB8EBA6;">Esta confirmación vale porque aquí la inyección va **dentro de comillas simples**</mark>. En un parámetro **numérico** (`WHERE id = 1`) no hay comilla que cerrar: `''` seguirá dando 500 y no habrá refutado absolutamente nada. <mark style="background: #FF5582A6;">Un 500 que persiste con `''` no es «no hay SQLi»: es «la comilla no era la prueba correcta»</mark>.
>
> Antes de abandonar, resuelve el contexto con aritmética: si `id=3-2` devuelve lo mismo que `id=1`, el parámetro es numérico y hay que atacar sin comillas (`1 AND 1=1`). El procedimiento está en [[01 - Detección de SQL Injection#Distinguir numérico de string sin provocar un error|distinguir numérico de string sin provocar un error]], con la tabla de los seis contextos de inyección.

# Paso 2: confirmar el comportamiento binario

El error confirma que hay inyección, pero para explotarla a ciegas necesitamos un **oráculo**. Inyectando una condición siempre verdadera:

```text
u=' or '1'='1
→ {"status":"taken"}
```

La consulta devuelve filas, así que el servidor cree que el nombre está "taken". <mark style="background: #8000E1A6;">Aquí está la clave de la blind boolean: solo obtenemos dos respuestas posibles (`taken`/`available`), así que toda la extracción se hará mediante preguntas de SÍ/NO</mark>.

# Elegir la diferencia que vas a medir

"La respuesta cambia" es demasiado vago para automatizar. Hay que fijar **un discriminante concreto**, y no todos valen igual:

| Discriminante | Fiabilidad | Problema típico |
| - | - | - |
| Una cadena exacta (`"status":"taken"`) | **Alta** | Ninguno, si es estable |
| Código HTTP (200 vs 500) | Alta | Un WAF también devuelve 500 |
| Número de filas / elementos del JSON | Alta | — |
| **Longitud** en bytes de la respuesta | Media | <mark style="background: #FF5582A6;">Tokens CSRF, timestamps, IDs y anuncios la hacen variar sola</mark> |
| Presencia de un elemento del DOM | Media | Plantillas condicionales por otros motivos |
| Tiempo de respuesta | Baja aquí | Para eso está [[06 - Identificar SQLi basada en tiempo\|time-based]] |

<mark style="background: #ADCCFFA6;">La regla práctica: elige una cadena literal que aparezca en un caso y no en el otro</mark>. La longitud es el discriminante que más falsos resultados produce, porque basta un contador de visitas en el HTML para que cada respuesta mida distinto. Si solo tienes la longitud, mide la **misma petición tres veces** sin payload para comprobar que es estable antes de fiarte.

> [!warning]+
> Peligro simétrico: un discriminante que distingue bien **pero al revés de lo que crees**. Si anclas el oráculo a un usuario que no existe, `TRUE` y `FALSE` producen la misma respuesta (`available`), y el script devolverá un dato plausible pero falso: todo ceros, o todo el primer carácter del charset. <mark style="background: #FF5582A6;">Siempre valida el oráculo con dos condiciones de resultado conocido antes de extraer nada</mark> — ver [[03 - Diseño del oráculo booleano]].

> [!warning]+
> En MSSQL el comentario es `--` (no `#`). Y ojo con el contexto: aquí la inyección va en un parámetro `GET` dentro de comillas simples, así que el cierre es `'`. Si fuera numérico o con paréntesis, habría que ajustar el [[01 - Detección de SQL Injection|contexto]] como en cualquier SQLi.

> [!info]+
> **Detección sin error visible**: muchas apps modernas ocultan el 500 y devuelven una respuesta genérica. En ese caso, se confirma directamente con el diferencial booleano: `' AND '1'='1` (debe dar `taken`) frente a `' AND '1'='2` (debe dar `available`). Si ambas difieren de forma consistente, hay inyección aunque no haya error. Cuando ni eso funciona, se pasa a [[06 - Identificar SQLi basada en tiempo|time-based]].

# El oráculo, conceptualmente

Para preguntar cualquier cosa a la base de datos, se ancla la inyección a un usuario que **existe** (`maria`) y se añade la condición a evaluar:

```sql
SELECT Username FROM Users WHERE Username = 'maria' AND <condición>-- -
```

Si la condición es verdadera, sigue devolviendo la fila de `maria` (`taken`); si es falsa, no devuelve nada (`available`). <mark style="background: #FFB8EBA6;">Es imprescindible usar un usuario existente</mark>: con uno inexistente, la respuesta sería siempre `available` y el oráculo no distinguiría nada.

El ancla no tiene que ser un usuario. Cuando no conoces ninguno, cualquier condición trivialmente cierta sirve igual:

```sql
' OR 1=1 AND <condición>-- -        -- ancla universal, devuelve toda la tabla
' OR ('a'='a' AND <condición>)-- -  -- sin números, si están filtrados
```

<mark style="background: #FFB86CA6;">La versión con `OR 1=1` es más robusta porque no depende de que exista ningún dato concreto</mark>, a cambio de ser mucho más visible en los logs (devuelve la tabla entera en cada petición). En un endpoint que solo mira si hay filas o no, da igual; en uno que las procesa, puede ser lento y ruidoso.

El siguiente paso es convertir este oráculo manual en un script reutilizable: [[03 - Diseño del oráculo booleano]].

> [!info]+ Fuentes
> - [PortSwigger — Blind SQLi with conditional responses](https://portswigger.net/web-security/sql-injection/blind#exploiting-blind-sql-injection-by-triggering-conditional-responses) (técnica del discriminante y anclaje de la condición)
