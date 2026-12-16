---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Exfiltrar datos dentro de los mensajes de error del motor: el CAST a INT de PostgreSQL, el truncado de extractvalue en MySQL y el error como oráculo ciego"
Fecha de actualización: 2026-12-10
Nota previa: "[[05 - Bypass de caracteres comunes]]"
Nota siguiente: "[[07 - SQL Injection de segundo orden]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---
La SQLi `error-based` es una técnica **in-band** que exfiltra datos dentro de los **mensajes de error** de la base de datos. Es rápida (saca un fragmento por petición, sin la lentitud del [[01 - Introducción a Blind SQL Injection|blind]]) pero requiere que los errores lleguen al cliente. La segunda vulnerabilidad de `BlueBird` (`/forgot`) lo permite gracias a un fallo de configuración revelador.

# Por qué funciona: el error carga el dato

La idea común a todas las variantes: <mark style="background: #ADCCFFA6;">forzar una operación que el motor no puede completar **y cuyo mensaje de error incluye un valor que tú eliges**</mark>. El canal no es el resultado de la consulta —que no ves—, es el texto de la excepción. Dos familias:

- **Conversión de tipo imposible** (`CAST`/`CONVERT`): el motor imprime el valor que no pudo convertir.
- **Error con el dato concatenado** (`extractvalue`, `exp`, `GTID_SUBSET`): el valor se embute en el mensaje a propósito.

<mark style="background: #8000E1A6;">PostgreSQL y MSSQL son los motores donde es más cómoda</mark>, porque sus errores de conversión muestran el valor íntegro; MySQL exige trucos y tiene un límite de longitud molesto.

# Llegar al error: bypass del filtro y del control de IP

La consulta vulnerable de `/forgot` concatena `email` directamente, pero hay dos obstáculos:

1. **Filtro RegEx de email** (`^.*@[A-Za-z]*\.[A-Za-z]*$`): es laxo; se satisface añadiendo `--@bluebird.htb` al final, que además **comenta** el resto. Payload: `' or 1=1--@bluebird.htb`.
2. **Control de IP**: el *stacktrace* completo solo se devuelve si la IP del cliente es `127.0.1.1`; el resto recibe un `500` genérico.

> [!important]+
> El control de IP tiene un fallo clásico: <mark style="background: #FF5582A6;">la aplicación confía en la cabecera `X-Forwarded-For` para determinar la IP del cliente</mark>. Como esa cabecera la controla el cliente, basta añadir `X-Forwarded-For: 127.0.1.1` para hacerse pasar por local y desbloquear los errores detallados. No es un *Host header attack*, sino **IP spoofing vía cabecera de proxy**: la app jamás debe confiar en `X-Forwarded-For` para decisiones de seguridad —ver [[00 - Introducción a las HTTP Misconfigurations|Abusing HTTP Misconfigurations]]—.

Con la cabecera puesta y el payload `' or 1=1--@bluebird.htb`, el servidor devuelve el stacktrace (`Incorrect result size: expected 1, actual 362`, porque devolvió todas las filas). <mark style="background: #FFB86CA6;">Los errores ahora son visibles: el canal está abierto</mark>.

# Exfiltrar con `CAST` a INT (PostgreSQL)

La técnica error-based clásica en PostgreSQL: <mark style="background: #ADCCFFA6;">forzar la conversión de un string a INT</mark>; el motor falla e **incluye el valor en el mensaje**:

```sql
' and 0=CAST((SELECT VERSION()) AS INT)--@bluebird.htb
```

Error: `invalid input syntax for integer: "PostgreSQL 13.9 ..."`. La misma idea saca cualquier dato:

```sql
-- todas las tablas de golpe con STRING_AGG
' and 1=CAST((SELECT STRING_AGG(table_name,',') FROM information_schema.tables) AS INT)--@bluebird.htb
```

Si se pueden [[09 - PostgreSQL ejecución de comandos|apilar consultas]], `QUERY_TO_XML` vuelca tablas enteras en un solo error:

```sql
';SELECT CAST(CAST(QUERY_TO_XML('SELECT * FROM posts LIMIT 2',TRUE,TRUE,'') AS TEXT) AS INT)--@bluebird.htb
```

# Funciones error-based por motor

El error-based depende de funciones específicas del DBMS —parte del [[01 - Detección de SQL Injection|fingerprinting]]—:

| Motor | Técnica error-based | Límite de longitud |
| ----- | ------------------- | - |
| PostgreSQL | `CAST((SELECT ...) AS INT)`, `query_to_xml(...)` | Sin límite práctico |
| MSSQL | `CONVERT(int,(SELECT ...))`, `CAST(... AS INT)` | Sin límite práctico |
| MySQL/MariaDB | `extractvalue(1,concat(0x7e,(SELECT ...)))`, `updatexml(...)`, `exp(~(SELECT ...))` | **~32 caracteres** |
| Oracle | `CTXSYS.DRITHSX.SN(1,(SELECT ...))`, `XMLType((SELECT ...))`, `utl_inaddr.get_host_name` | Varía |

> [!warning]+ MySQL: `extractvalue`/`updatexml` truncan a ~32 caracteres
> El mensaje de error XPATH que generan tiene un límite de **~32 caracteres**, así que un hash o una versión larga sale **cortado** sin avisar. Para datos más largos, itera con `SUBSTRING(dato, N, 30)` sobre el valor antes de concatenarlo. <mark style="background: #FF5582A6;">Por seguridad, [[SQLMap.base|sqlmap]] trocea a **26** caracteres por petición</mark> cuando usa esta técnica, no a 32. El bug de MySQL #62429 (que a veces devuelve 127 chars) se refiere al argumento XPath, no al valor que recuperas. `exp(~(SELECT ...))` provoca un overflow que tampoco trunca, pero solo sirve como confirmación booleana.

# El error como oráculo ciego (lo que HTB no cuenta)

El error-based tiene una segunda vida que no depende de **ver** el error: usarlo como un canal **booleano** cuando el contenido y el tiempo fallan pero el motor **sí** cambia de comportamiento ante una excepción (un 500 frente a un 200). Haces que el error ocurra **solo si** la condición es verdadera:

```sql
-- PostgreSQL: divide por cero solo si la condición se cumple
' AND 1=(SELECT CASE WHEN (SUBSTRING(password,1,1)='a') THEN CAST(1/0 AS INT) ELSE 1 END FROM users WHERE id=1)--
-- MySQL
' AND (SELECT IF((SUBSTRING(password,1,1)='a'), (SELECT 1 UNION SELECT 2), 1))--
-- MSSQL
' AND 1=(SELECT CASE WHEN (...) THEN 1/0 ELSE 1 END)--
```

<mark style="background: #8000E1A6;">Esto convierte el error en el tercer canal de un oráculo ciego</mark>, más rápido que el tiempo y viable cuando la respuesta es byte a byte idéntica salvo por el código de estado. Es el canal del "error condicional" de [[01 - Oráculos no convencionales]], y el que salva una inyección donde boolean por contenido no distingue nada.

> [!warning]+
> **Realidad 2026**: el error-based con datos visibles <mark style="background: #8000E1A6;">depende de que los errores lleguen al cliente</mark>, algo que las apps bien configuradas desactivan en producción. Por eso es cada vez más raro... salvo que un fallo como el del `X-Forwarded-For` reactive los errores, o que un endpoint de debug los filtre. Pero el error como **oráculo booleano** sobrevive aunque el texto del error esté oculto: basta con que el código de estado cambie. Cuando ni eso, se cae al [[01 - Introducción a Blind SQL Injection|blind por tiempo]].

La tercera vulnerabilidad de BlueBird es más sutil: el dato malicioso se almacena y detona después, en otra petición. Es la inyección de [[07 - SQL Injection de segundo orden|segundo orden]].

> [!info]+ Fuentes
> - [PortSwigger — Error-based SQL injection](https://portswigger.net/web-security/sql-injection/blind#exploiting-blind-sql-injection-by-triggering-conditional-errors) (error condicional como oráculo)
> - [PostgreSQL — `query_to_xml`](https://www.postgresql.org/docs/current/functions-xml.html) · [MySQL bug #62429](https://bugs.mysql.com/bug.php?id=62429) (longitud del argumento XPath)
> - [HackTricks — Error-based (MySQL `extractvalue`/`updatexml`)](https://book.hacktricks.xyz/pentesting-web/sql-injection/mysql-injection) (truncado del mensaje XPATH)
