---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "Cuando no ves el resultado de la consulta: el concepto de oráculo binario, los cuatro canales que lo implementan y el coste real de extraer a ciegas"
Fecha de actualización: 2026-12-10
Nota previa: "[[00 - Introducción a MSSQL]]"
Nota siguiente: "[[02 - Identificar SQLi basada en booleanos]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
La SQLi clásica que hemos visto es *non-blind*: la salida de la consulta aparece en la respuesta, y se explota con [[05 - Inyección UNION|UNION]] o leyendo errores. <mark style="background: #ADCCFFA6;">La `blind SQL injection` es aquella en la que el atacante **no recibe el resultado** de la consulta y debe inferirlo a partir de diferencias en el comportamiento de la página</mark>. Es más lenta y laboriosa, pero —y esto es clave— es **la forma más común de SQLi que queda en aplicaciones modernas**.

> [!example]+ Caso real — Uber Blind SQLi · $4.000 · [H1 #150156](https://hackerone.com/reports/150156)
> Orange Tsai vio que el enlace de baja de un email de Uber llevaba un parámetro **base64 con JSON** (`{"user_id":"5755",...}`). Añadió `and sleep(12)=1` a `user_id`, lo re-codificó, y la respuesta tardó 12s+ → **blind time-based** confirmada. Extrajo el `user()` carácter a carácter con `mid(user(),N,1)='X'#` en un script Python (`requests`+`base64`). **Lección**: vigila los parámetros codificados —decodifica, inyecta, re-codifica— y un `sleep()` diferencial basta como PoC, sin volcar datos reales.

> [!important]+
> <mark style="background: #8000E1A6;">Por qué blind domina en 2026</mark>: las buenas prácticas actuales —desactivar mensajes de error detallados, no reflejar datos crudos del usuario, devolver respuestas genéricas— eliminan justo los canales que usa la SQLi *in-band*. Lo que sobrevive es la inyección que solo altera el comportamiento (un login que dice "ok"/"error", un filtro que devuelve más o menos resultados). Detectar y explotar a ciegas es, por tanto, la habilidad que de verdad se usa hoy.

# El concepto central: el oráculo binario

Toda blind SQLi se reduce a una sola abstracción. <mark style="background: #ADCCFFA6;">Un **oráculo** es una función que toma una condición SQL y devuelve `TRUE` o `FALSE`</mark>, implementada enviando una petición HTTP y observando algo medible de la respuesta.

```text
oraculo(condicion) → bool
   ↑                   ↑
   payload SQL      diferencia observable en la respuesta
```

Si tienes un oráculo fiable, **ya tienes todos los datos**: no importa si el canal es el contenido, el tiempo o un error, porque cualquier dato se puede expresar como una secuencia de preguntas de sí/no.

```sql
' AND (SELECT SUBSTRING(password,1,1) FROM users WHERE id=1)='a' --
```

<mark style="background: #FFB86CA6;">Repitiendo la pregunta carácter a carácter y bit a bit, se reconstruye cualquier dato</mark> —lento, pero completo—. Ese es el único concepto nuevo de todo el módulo; el resto es cómo construir el oráculo y cómo hacer menos preguntas.

# Los cuatro canales que implementan un oráculo

HTB presenta dos (boolean y tiempo). En la práctica hay cuatro, y conviene probarlos en este orden porque cada uno es un orden de magnitud más lento y más ruidoso que el anterior:

| # | Canal | Qué se observa | Velocidad | Cuándo es el único que queda |
| - | - | - | - | - |
| 1 | **Contenido** (*boolean*) | Texto, longitud, nº de filas, código HTTP | Rápido (ms) | — |
| 2 | **Error condicional** | Hay excepción o no | Rápido | Respuesta idéntica, pero el 500 se distingue |
| 3 | **Tiempo** | Latencia de la respuesta | Lento (segundos por bit) | La consulta no afecta a nada visible |
| 4 | **Out-of-band** | Llega una petición DNS/HTTP a tu servidor | Rápido pero asíncrono | Respuesta y tiempo constantes (p. ej. cola asíncrona) |

<mark style="background: #FFB8EBA6;">Toda técnica time-based sirve también en un contexto boolean, pero no al revés</mark>. Si la página tiene una diferencia de contenido observable, boolean es preferible; el tiempo es el recurso cuando no hay **ninguna** diferencia visible —por ejemplo, cuando la consulta vulnerable es un `INSERT`/`UPDATE` auxiliar que no afecta a lo que se renderiza—.

El canal del **error condicional** es el que HTB omite y el que más veces salva un engagement, porque funciona cuando la respuesta es byte a byte idéntica:

```sql
-- MSSQL: si la condición es verdadera, divide por cero → 500
' AND 1=(SELECT CASE WHEN (<condicion>) THEN 1/0 ELSE 1 END)--
-- MySQL
' AND (SELECT IF(<condicion>, (SELECT 1 UNION SELECT 2), 1))--
-- PostgreSQL
' AND 1=(SELECT CASE WHEN (<condicion>) THEN CAST(1/0 AS INT) ELSE 1 END)--
```

El detalle de cada uno, incluidos los canales más exóticos (diferencia de longitud, redirección, caché, WebSocket), está en [[01 - Oráculos no convencionales]].

# El coste: por qué la aritmética decide la técnica

Esto es lo que separa una extracción de 10 minutos de una de 10 horas, y es puro cálculo. Para extraer un valor de **n caracteres** del charset imprimible ASCII (~95 símbolos):

| Estrategia | Peticiones por carácter | Peticiones para 32 caracteres |
| - | - | - |
| Comparar con cada símbolo (`='a'`, `='b'`…) | hasta 95, ~48 de media | ~1.500 |
| **Bisección** sobre el valor ASCII (`>` / `<`) | **7** (log₂128) | **224** |
| Bit a bit (`& 1`, `& 2`, `& 4`…) | 7–8 | ~240 |
| *SQL-anding*: varios bits por petición | 1–2 | ~40 |

<mark style="background: #FF5582A6;">La bisección es una mejora de 7×, y es gratis: mismo oráculo, distinta pregunta</mark>. Encima hay que sumar una petición por carácter para saber la longitud total (`LEN(x) > n`), que también se biseca.

Con un time-based de 2 segundos por petición, esos mismos 32 caracteres son 7,5 minutos con bisección y casi una hora comparando símbolo por símbolo. Y en un time-based no puedes paralelizar sin arruinar la medición. El desarrollo completo está en [[05 - Optimización de la extracción]].

> [!warning]+
> Multiplica ese coste por el número de valores que quieres y entenderás por qué <mark style="background: #8000E1A6;">en blind SQLi el objetivo no es volcar la base de datos, es extraer **lo justo** para demostrar el impacto</mark>: la versión del motor, el nombre del usuario de BD, un hash. Volcar 10.000 filas a ciegas son millones de peticiones, es inviable y en bug bounty te saca del programa por abuso.

# Ejemplo: boolean-based en MSSQL

Código PHP vulnerable que no devuelve el resultado, solo "Email found" / "Email not found":

```php
$sql = "SELECT * FROM accounts WHERE email = '" . $_POST['email'] . "'";
$stmt = sqlsrv_query($conn, $sql);
$row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC);
if ($row === null) { echo "Email not found"; } else { echo "Email found"; }
```

No hay errores ni datos reflejados, pero el cambio entre los dos mensajes es exactamente el oráculo que necesitamos. <mark style="background: #FF5582A6;">El origen es el mismo de siempre: entrada de usuario concatenada sin sanear</mark>.

# La consecuencia práctica: automatización

Cientos o miles de peticiones no se envían a mano. La blind SQLi **se automatiza**: scripts a medida (Python con `requests`) o herramientas como [[SQLMap.base|SQLMap]] y `ghauri`. Aun así, escribir el *oráculo* a mano —saber qué consulta condicional enviar y cómo medir la respuesta— es imprescindible para los casos que las herramientas no resuelven y para evadir defensas.

> [!danger]+ Huella y alcance
> Una extracción a ciegas es, por construcción, **cientos de peticiones casi idénticas al mismo endpoint**. Es el patrón más fácil de detectar que existe: cualquier WAF con detección de anomalías, cualquier `rate limit` y cualquier revisión de logs lo caza. Antes de lanzar una extracción completa, confirma que el alcance del engagement lo permite y acuerda una ventana; en bug bounty, demuéstralo con un solo valor y repórtalo. Ver [[03 - Detección y telemetría de SQL injection]].

El orden en que se decide todo esto durante un engagement —qué canal probar, cómo calibrar el oráculo, qué presupuesto aceptar y cuándo parar— está en [[15 - Playbook de Blind SQL Injection]].

Empezamos por el caso más rápido: detectar y confirmar una [[02 - Identificar SQLi basada en booleanos|inyección boolean-based]].

> [!info]+ Fuentes
> - [PortSwigger — Blind SQL injection](https://portswigger.net/web-security/sql-injection/blind) (taxonomía por canal, incluido el error condicional y el OOB)
> - [HackerOne #150156](https://hackerone.com/reports/150156) (caso de Uber, parámetro base64/JSON)
