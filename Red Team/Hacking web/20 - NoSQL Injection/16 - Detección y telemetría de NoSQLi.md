---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Enumeracion
  - Tipo/Deteccion
Descripción: "Qué huella deja cada técnica de NoSQLi y en qué log concreto aparece, y cómo se reduce esa huella sin renunciar a la explotación"
Fecha de actualización: 2026-12-17
Nota previa: "[[15 - Arsenal de herramientas para NoSQL]]"
Nota siguiente: "[[17 - Prevención de NoSQL injection]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Saber qué huella deja un ataque es saber qué ruido evitar. Esta nota recorre la telemetría de la NoSQLi desde los dos lados: <mark style="background: #ADCCFFA6;">dónde mira exactamente un defensor y qué coste tiene cada técnica en términos de detección</mark>. No sirve "genera muchos errores"; sirve saber en qué fichero, en qué campo y con qué aspecto.

# Dónde se ve: los cuatro puntos de observación

## 1 · El log de `mongod`

El registro del propio motor. Por defecto solo anota las operaciones que superan `slowms` (**100 ms**), y ahí es donde cae casi toda la explotación:

```json
{"t":{"$date":"2026-12-17T10:14:22.118+00:00"},"s":"I","c":"COMMAND","id":51803,
 "attr":{"type":"command","ns":"app.users",
   "command":{"find":"users","filter":{"email":{"$regex":"^adm"}}},
   "planSummary":"COLLSCAN","keysExamined":0,"docsExamined":184293,
   "nreturned":1,"durationMillis":412}}
```

<mark style="background: #FF5582A6;">Los tres campos que delatan la inyección son `planSummary: COLLSCAN`, `docsExamined` muy alto con `nreturned` bajo, y el `filter` completo, que queda escrito en claro</mark>. Un `$regex` sin anclar, un `$ne` o un `$where` producen siempre `COLLSCAN`, y la relación "184.293 documentos examinados para devolver 1" es la firma estadística de un oráculo booleano.

El `filter` registrado es, además, la prueba forense perfecta: el defensor ve literalmente el payload. Buscar `$where`, `$regex` o `$function` en los logs de `mongod` es una regla de detección de una línea.

## 2 · El *profiler* de base de datos

Más granular y más caro. Escribe en la colección `system.profile` de cada base:

```javascript
db.setProfilingLevel(1, { slowms: 50 })   // solo lentas
db.setProfilingLevel(2)                   // TODAS las operaciones

db.system.profile.find({ "command.filter": { $exists: true } })
                 .sort({ ts: -1 }).limit(20).pretty()

// Caza directa de operadores sospechosos
db.system.profile.find({ $or: [
  { "command.filter.$where": { $exists: true } },
  { "command.pipeline.$merge": { $exists: true } },
  { "command.pipeline.$out":   { $exists: true } }
]})
```

En **Atlas**, el equivalente es el *Query Profiler* y el *Real-Time Performance Panel*; la auditoría completa (`auditLog`) solo existe en Enterprise y en Atlas a partir de ciertos planes. <mark style="background: #FFB8EBA6;">En un despliegue Community sin profiler activo, el log de lentas es **toda** la visibilidad que hay</mark> — y por eso mantenerse por debajo de `slowms` es la evasión más eficaz a este nivel.

## 3 · La capa de aplicación

Donde más fácil se detecta, porque el payload viaja en la petición HTTP:

| Señal | Dónde aparece |
| - | - |
| `[$ne]`, `[$gt]`, `[$regex]` en la query string | Log de acceso del servidor web (`access.log`, ALB/CloudFront logs) |
| `$ne`/`$where` en el cuerpo | Solo si se registran cuerpos (APM, WAF, mTLS gateway) |
| Picos de `CastError` / `MongoError` | Log de errores de la aplicación, Sentry, CloudWatch |
| Ráfaga de `401` sobre el mismo usuario con tamaños de respuesta alternando | Log de acceso: la firma del oráculo booleano |
| Un `Content-Type: text/plain` con cuerpo JSON | Log del WAF o del proxy |

<mark style="background: #FF5582A6;">El pico de errores no controlados es la señal número uno</mark>, y es la más fácil de evitar: cada `500` con un `MongoError` es una alerta en Sentry con el payload adjunto. Un atacante que calibra sus sondas antes de automatizar genera cero errores; uno que lanza una wordlist entera genera cientos.

## 4 · Métricas de infraestructura

- **CPU del nodo de base de datos**: un `$where` con bucle ocupado o un `$regex` catastrófico dispara la CPU de forma inmediata y visible en cualquier dashboard.
- **Latencia p99 de la API**: la extracción ciega a volumen la degrada aunque cada petición individual parezca normal.
- **Conexiones concurrentes**: diez hilos contra un endpoint de login salen en la gráfica.

# Firma de detección por técnica

| Técnica | Firma observable | Dónde |
| - | - | - |
| Sondas de operador | `[$ne]`/`[$gt]` en URL, o pico de `CastError` | access.log / Sentry |
| [[03 - Bypass de autenticación\|Bypass de login]] | Un `200`/`302` de login **sin** el patrón previo de intentos fallidos del usuario | Log de autenticación de la app |
| [[04 - Extracción de datos in-band\|Volcado in-band]] | Una respuesta con `nreturned` órdenes de magnitud por encima de la media, `COLLSCAN` | mongod |
| [[05 - Extracción de datos ciega y automatización\|Extracción ciega]] | Cientos de peticiones al mismo endpoint, tamaños alternando entre dos valores, `docsExamined` alto y `nreturned` 0/1 | access.log + mongod |
| [[07 - Server-Side JavaScript Injection\|SSJI]] | `$where` en el `filter` registrado; CPU alta | mongod + métricas |
| [[06 - Inyección en el aggregation pipeline\|Pipeline]] | `$lookup`/`$unionWith` hacia una colección que ese endpoint nunca consulta; `$merge`/`$out` | mongod |
| Escritura con `$merge` | Documento nuevo en `users` sin el flujo de registro asociado, `_id` fuera de la secuencia temporal | Datos + logs de la app |

<mark style="background: #8000E1A6;">La más valiosa para un defensor es la penúltima</mark>: un `$lookup` desde el endpoint de informes hacia la colección `users` es inequívoco. Ninguna funcionalidad legítima cruza colecciones que no estaban en su diseño, así que no hay falsos positivos. Es la regla que hay que escribir primero.

# Reducir la huella

Por orden de rentabilidad para un operador que trabaja contra un objetivo con detección activa:

1. **Calibrar antes de automatizar.** Los dos `assert` del [[05 - Extracción de datos ciega y automatización#El script|script]] no son higiene de programador: evitan la ráfaga de errores que dispara la alerta.
2. **Búsqueda binaria siempre.** Pasar de 48 a 7 peticiones por carácter no es solo velocidad: son <mark style="background: #FFB86CA6;">siete veces menos líneas en el log de acceso</mark>. Es la medida de sigilo más efectiva y además la más rápida.
3. **`$gt: ""` o `$exists: true` en lugar de `$regex: ".*"`.** Mismo resultado, y el comodín regex fuerza un `COLLSCAN` carísimo que aparece en el log de lentas. Un `$regex` **anclado** (`^abc`) sí usa índice y pasa desapercibido; uno sin anclar, nunca.
4. **Nunca `$where` con bucle ocupado** salvo que no quede alternativa: es el único payload que genera una alerta de CPU, y además es un DoS.
5. **Un hilo y jitter** contra endpoints de autenticación. El paralelismo que [[05 - Extracción de datos ciega y automatización#Paralelizar con cabeza|acelera el volcado]] es exactamente la firma que busca el SOC.
6. **Extraer solo lo necesario.** Un informe no mejora por volcar 10.000 usuarios en vez de 3. Y el impacto legal y contractual de hacerlo sí cambia.
7. **Sesión HTTP reutilizada** y cabeceras consistentes con el navegador real: una ráfaga de conexiones nuevas con un `User-Agent` de `python-requests` es un filtro trivial para el defensor.

> [!warning]+ La tensión entre las dos capas
> <mark style="background: #FF5582A6;">El [[06 - Inyección en el aggregation pipeline|pipeline]] es el camino **más silencioso para el WAF** y el **más ruidoso para la base de datos**</mark>. Un `$lookup` no dispara ninguna firma de WAF —son operadores legítimos de agregación— pero un join sin índice contra una colección grande sale inmediatamente en el log de lentas y puede degradar el servicio. Si el objetivo tiene WAF pero no monitoriza la base, el pipeline es la vía; si monitoriza la base, hay que acotarlo con `$limit` y `$match` en el sub-pipeline para que el coste sea pequeño.

# Para el lado defensor

Las reglas que de verdad detectan, por orden de señal/ruido:

```text
# 1 · Alta señal, cero falsos positivos
mongod.log  ~ "$where" | "$function" | "$accumulator"
mongod.log  ~ "$merge" | "$out"  en endpoints de solo lectura
mongod.log  ~ "$lookup"/"$unionWith" hacia una colección fuera del par esperado para ese ns

# 2 · Alta señal, requiere línea base
planSummary = COLLSCAN  AND  docsExamined/nreturned > 1000
Ratio de CastError por endpoint > N desviaciones de su media

# 3 · Correlación
> 50 peticiones al mismo endpoint desde una IP con Content-Length constante
   y tamaño de respuesta alternando entre exactamente dos valores
```

La regla 1 es la que hay que implementar primero porque no necesita línea base: <mark style="background: #ADCCFFA6;">si la aplicación nunca usa `$where`, cualquier `$where` en el log es un ataque</mark>. Lo mismo con un `$lookup` que cruza un par de colecciones que el diseño no contempla.

Y la mitigación que convierte todo lo anterior en innecesario sigue siendo la misma: un usuario de base de datos con permisos mínimos corta `$merge` y `$out` en el motor, sin depender de que nadie lea un log. [[17 - Prevención de NoSQL injection]].

> [!info]+ Fuentes
> - [MongoDB — Log Messages y `slowms`](https://www.mongodb.com/docs/manual/reference/log-messages/) · [Database Profiler](https://www.mongodb.com/docs/manual/tutorial/manage-the-database-profiler/) · [`system.profile`](https://www.mongodb.com/docs/manual/reference/database-profiler/)
> - [MongoDB — Explain results y `planSummary`](https://www.mongodb.com/docs/manual/reference/explain-results/) · [Auditing (Enterprise)](https://www.mongodb.com/docs/manual/core/auditing/)
> - [MongoDB Atlas — Query Profiler](https://www.mongodb.com/docs/atlas/performance-advisor/query-profiler/)
