---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "El canal del tiempo cuando no hay ninguna diferencia observable: inyección en cabeceras, protocolo de medición y qué hacer si SLEEP está bloqueado"
Fecha de actualización: 2026-12-10
Nota previa: "[[05 - Optimización de la extracción]]"
Nota siguiente: "[[07 - Diseño del oráculo temporal]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
La SQLi `time-based` es el recurso cuando **no hay ninguna diferencia observable** en la respuesta: ni datos, ni errores, ni cambios de contenido. El oráculo se construye sobre el **tiempo de respuesta**: se fuerza al servidor a esperar si una condición es verdadera. Es más lenta que la [[02 - Identificar SQLi basada en booleanos|boolean]], pero funciona donde aquella no.

# El punto de inyección olvidado: las cabeceras

En el escenario, la web no tiene campos de entrada visibles. <mark style="background: #FF5582A6;">El error de novato es rendirse ahí; el profesional prueba las cabeceras HTTP</mark>. Cabeceras como `User-Agent`, `Referer`, `X-Forwarded-For` o `Host` se registran a menudo en la base de datos mediante consultas vulnerables. Las cabeceras personalizadas son aún mejores candidatas, porque están ahí por algo.

Conviene entender **por qué** estos puntos son casi siempre time-based y no boolean, porque explica cuándo buscarlos:

```sql
INSERT INTO userAgents (ua, ip, ts) VALUES ('<User-Agent>', '1.2.3.4', GETDATE());
```

<mark style="background: #8000E1A6;">Es un `INSERT` de telemetría: su resultado no influye en nada de lo que se renderiza</mark>. No hay contenido que cambie, no hay filas que contar, y el error se tragará un `try/catch` para que la analítica no rompa la página. Lo único que esa consulta puede alterar es **cuánto tarda la petición**. De ahí que el canal temporal sea el primero —y a menudo el único— que hay que probar en logging, auditoría, *rate limiting*, detección de fraude y fingerprinting de dispositivo.

El payload de prueba en MSSQL:

```sql
';WAITFOR DELAY '0:0:10'--
```

<mark style="background: #ADCCFFA6;">`WAITFOR DELAY` bloquea la consulta el tiempo indicado</mark>. Inyectándolo en cada cabecera y midiendo el tiempo de respuesta, se descubre que el `User-Agent` tarda 10 segundos: ahí está la inyección.

> [!important]+
> Detalle de MSSQL que descoloca a mucha gente: <mark style="background: #FF5582A6;">`WAITFOR DELAY` es una **sentencia**, no una función</mark>. No puedes escribir `AND WAITFOR DELAY '0:0:5'`; hace falta un `;` que abra una sentencia nueva —es decir, *stacked queries*—. MSSQL las permite por defecto, así que normalmente no es problema; pero si el punto de inyección está dentro de un paréntesis o de una subconsulta donde no cabe una sentencia, **no hay primitiva de espera limpia** y hay que recurrir a una consulta pesada (más abajo). MySQL y PostgreSQL no tienen este problema: `SLEEP()` y `pg_sleep()` son funciones y se usan dentro de una expresión.

# Confirmar que el retardo es nuestro: el protocolo

Un único retardo no basta —el servidor pudo ir lento por casualidad—. El procedimiento mínimo para no engañarte:

1. **Línea base**: 10 peticiones sin payload. Guarda la **mediana** y el percentil 95, no la media.
2. **Control a cero**: el mismo payload con `'0:0:0'`. Debe medir como la línea base. Si ya tarda, el retardo no viene de tu `WAITFOR`.
3. **Escalado**: prueba 2, 5 y 10 segundos. <mark style="background: #ADCCFFA6;">La firma inequívoca es que el tiempo medido crece **proporcionalmente** a tu número</mark>. Ni la red ni un `rate limit` obedecen a tu parámetro.
4. **Repetición**: 3 medidas por payload. Si la dispersión es del orden del retardo, el canal no sirve y hay que subir el `DELAY`.

Solo cuando los cuatro pasos cuadran el retardo es atribuible a la inyección.

# Payloads time-based por motor

La función de espera cambia según el DBMS —de nuevo, el [[01 - Detección de SQL Injection|fingerprinting]] decide cuál usar—:

| Motor | Payload | Tipo |
| ----- | ------- | - |
| MSSQL | `;WAITFOR DELAY '0:0:10'--` | Sentencia (exige `;`) |
| MySQL/MariaDB | `AND (SELECT SLEEP(10) FROM dual WHERE database() LIKE '%')` | Función |
| PostgreSQL | `\|\| (SELECT 1 FROM PG_SLEEP(10))` | Función |
| Oracle | `AND 1234=DBMS_PIPE.RECEIVE_MESSAGE('RaNdStR',10)` | Función |
| SQLite | `AND 1=randomblob(500000000)` | Carga de trabajo |

<mark style="background: #FFB8EBA6;">SQLite no tiene función de espera</mark>: el retardo se consigue obligando al motor a generar un blob gigantesco. El tiempo depende de la máquina, así que hay que calibrar el tamaño.

# Cuando `SLEEP` está bloqueado: la consulta pesada

Los WAF filtran `SLEEP`, `WAITFOR` y `pg_sleep` desde hace años, y algunos DBaaS los deshabilitan. La alternativa universal es **gastar CPU**: una consulta que tarda por volumen de trabajo, no por esperar.

```sql
-- MySQL: hash repetido
AND IF(<condicion>, BENCHMARK(5000000, SHA1('x')), 0)
-- MSSQL: producto cartesiano sobre una vista del sistema
AND 1=(SELECT CASE WHEN (<condicion>)
         THEN (SELECT COUNT(*) FROM sysusers a, sysusers b, sysusers c, sysusers d)
         ELSE 1 END)
-- PostgreSQL: generar millones de filas
AND (SELECT COUNT(*) FROM generate_series(1,20000000)) > 0
```

> [!danger]+
> Las consultas pesadas <mark style="background: #FF5582A6;">consumen CPU del servidor de base de datos y pueden degradar la aplicación para todos los usuarios</mark>. `BENCHMARK` y los productos cartesianos son, literalmente, un DoS a pequeña escala. En producción: calibra con un valor bajo, verifica que el retardo es de 1–2 s y no de 30, y **no las paralelices**. En bug bounty suelen estar fuera de alcance; usa `SLEEP` si está disponible y, si no, reporta el time-based con una única prueba.

# El límite superior: los timeouts del camino

Hay un techo al `DELAY` que puedes usar, y no es tu paciencia:

| Capa | Timeout típico | Qué verás |
| - | - | - |
| Cloudflare (planes Free/Pro) | **100 s** | Error `524` |
| AWS ALB | 60 s por defecto | `504` |
| Nginx `proxy_read_timeout` | 60 s | `504` |
| PHP `max_execution_time` | 30 s | 500 o página en blanco |
| Driver de BD | 30 s | Excepción en la app |

<mark style="background: #FFB86CA6;">Un `DELAY` de 30 s no te da un oráculo más fiable: te da un `504` indistinguible de un `504` por otra causa</mark>. El rango útil es 2–10 segundos. Y al revés: si al subir el `DELAY` empiezas a recibir `504`/`524`, eso *también* confirma la inyección — solo que el canal ha cambiado de "tiempo" a "código de estado".

# El caso en que el tiempo tampoco funciona

Si el `INSERT` de logging se encola (un *message broker*, un worker asíncrono, una cola de Lambda), el `SLEEP` se ejecuta en el worker **después** de que tu petición haya respondido. <mark style="background: #8000E1A6;">La inyección existe, es explotable, y el canal temporal no la ve</mark>. La única salida es out-of-band: forzar al servidor a hacer una petición DNS/HTTP a un dominio controlado, que llegará cuando el worker procese la cola, con tu marcador identificable → [[09 - Exfiltración Out-of-Band por DNS]].

> [!important]+
> Las cabeceras como vector recuerdan algo clave para 2026: <mark style="background: #8000E1A6;">la superficie de inyección no son solo los parámetros visibles</mark>. [[SQLMap.base|SQLMap]] requiere `--level=3` para probar `User-Agent` y `Referer`, y `--level=5` para `Host`; por debajo de eso simplemente **no los mira**. A mano, hay que marcarlas explícitamente como punto de inyección con `*`.

El concepto del oráculo es idéntico al boolean, solo cambia el indicador: en lugar de "¿cambió el contenido?", preguntamos "¿tardó más?". Lo formalizamos en [[07 - Diseño del oráculo temporal]].

> [!info]+ Fuentes
> - [Microsoft Learn — `WAITFOR`](https://learn.microsoft.com/en-us/sql/t-sql/language-elements/waitfor-transact-sql) (es una sentencia de control de flujo, no una función)
> - [Cloudflare — Error 524: a timeout occurred](https://developers.cloudflare.com/support/troubleshooting/cloudflare-errors/troubleshooting-cloudflare-5xx-errors/#error-524-a-timeout-occurred) (límite de 100 s)
> - [PortSwigger — SQL injection cheat sheet](https://portswigger.net/web-security/sql-injection/cheat-sheet) (payloads de retardo y de consulta pesada por motor)
> - [sqlmap — Usage](https://github.com/sqlmapproject/sqlmap/wiki/Usage) (cabeceras probadas según `--level`)
