---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - SQLi
  - Tipo/Playbook
Descripción: "El procedimiento completo: el set canónico de sondas, distinguir las tres fuentes de un cambio de respuesta, fingerprint ciego del motor y la ruta a RCE"
Fecha de actualización: 2026-12-29
Nota previa: "[[09 - Mitigación de SQL Injection]]"
Nota siguiente:
Area: "[[SQL Injection.base|SQL Injection]]"
---

Esta nota encadena los cuatro bloques del área —introducción, avanzado, blind y evasión— en el orden en que se usan contra un objetivo real. Tres reglas que deciden el resultado:

1. <mark style="background: #ADCCFFA6;">**El contexto de inyección antes que el payload.**</mark> Numérico, comilla simple, doble, dentro de `LIKE`, entre paréntesis o identificador: cada uno se rompe con algo distinto, y `ORDER BY` ni siquiera necesita comillas.
2. **Un cambio de respuesta tiene tres orígenes posibles**, y confundirlos cuesta horas: error del motor, error de la aplicación o bloqueo del WAF. <mark style="background: #FF5582A6;">Un `403` no es ausencia de bug</mark>.
3. **El motor decide toda la explotación.** Antes de intentar extraer nada, fingerprint — y si no hay salida visible, se deduce por lo que el motor **acepta sin romperse**.

# El flujo

```mermaid
flowchart TD
    A["1 · Localizar el sink<br/>y fijar el contexto"] --> B["2 · Set canónico de sondas<br/>' → '' → AND 1=1 → AND 1=2"]
    B --> C{"¿Cambia la respuesta?"}
    C -->|"No, idéntica"| D["Escapado, o el dato<br/>no llega al SQL"]
    C -->|"403 / 406 / 429"| W["WAF → evasión,<br/>no 'no vulnerable'"]
    C -->|"Sí"| E["3 · ¿De dónde viene el cambio?<br/>motor · app · WAF"]
    E --> F["4 · Fingerprint del DBMS<br/>directo, o ciego por lo que acepta"]
    F --> G{"¿Hay salida visible?"}
    G -->|"Sí"| H["UNION: contar columnas<br/>→ localizar visibles → extraer"]
    G -->|"No, pero hay diferencia"| I["Oráculo booleano"]
    G -->|"No, ni diferencia"| J["Oráculo temporal → OOB por DNS"]
    H --> K["5 · Enumerar catálogo<br/>y volcar lo que importa"]
    I --> K
    J --> K
    K --> L["6 · Escalar: leer · escribir · RCE"]
    L --> R["7 · Reporte"]
    style E fill:#ffb86c
    style L fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

## El set canónico de sondas

| Sonda | Qué esperas si hay SQLi | Qué significa otra respuesta |
| - | - | - |
| `'` | error, `500` o respuesta distinta | `403` → WAF · respuesta **idéntica** → escapado o no vulnerable |
| `''` | vuelve a la respuesta **normal** | si sigue roto, el `'` no entró en la consulta |
| `' AND '1'='1` | respuesta normal | — |
| `' AND '1'='2` | respuesta **distinta** (sin filas) | idéntica a la anterior → sin oráculo booleano por este canal |

<mark style="background: #8000E1A6;">El paso que casi nadie da es el segundo</mark>: un error ante una comilla puede ser cualquier cosa; un error que **desaparece** con dos comillas es una inyección.

## De dónde viene el cambio de respuesta

| Origen | Firma típica | Qué hacer |
| - | - | - |
| **Error del motor** | `500`, o `200` con `SQLSTATE`, `ORA-`, `syntax error near` | explotar; posible [[06 - SQL Injection basada en errores\|error-based]] |
| **Error de la aplicación** | `200` con mensaje genérico, o `400` de validación | comprobar si el dato llega al SQL; puede ser *dead end* |
| **Bloqueo del WAF** | `403`/`406`/`429`, cuerpo del CDN, latencia distinta, `Server` cambiado | <mark style="background: #FF5582A6;">no es ausencia de bug</mark>: es [[02 - Evasión de filtros y WAF a fondo\|evasión]] |

## Fingerprint ciego: lo que el motor acepta sin romperse

| Sonda | MySQL/MariaDB | PostgreSQL | MSSQL | Oracle | SQLite |
| - | - | - | - | - | - |
| Concatenar | `CONCAT(a,b)` | `a\|\|b` | `a+b` | `a\|\|b` | `a\|\|b` |
| Comentario `#` | Sí | No | No | No | No |
| `SELECT` sin `FROM` | Sí | Sí | Sí | **No** (`FROM dual`) | Sí |
| Retardo | `SLEEP()` | `pg_sleep()` | `WAITFOR DELAY` | `DBMS_PIPE.RECEIVE_MESSAGE` | `randomblob()` |
| Catálogo | `information_schema` | `information_schema` / `pg_catalog` | `information_schema` / `sys.` | `all_tables` | `sqlite_master` |

## El contexto, por la forma de la consulta

| Contexto | Consulta típica | Cómo romperlo |
| - | - | - |
| Numérico | `... WHERE id = 1` | sin comillas: `1 AND 1=1` |
| String simple / doble | `... WHERE user = '$x'` | `'` · `"` |
| Dentro de `LIKE` | `... LIKE '%$x%'` | `%'` |
| Entre paréntesis | `... WHERE (id = $x)` | `)` o `')` |
| Identificador (`ORDER BY`) | `... ORDER BY $x` | número de columna; <mark style="background: #FFB8EBA6;">no necesita comillas</mark> |

> [!danger]+ Sin control, no hay oráculo
> La sonda `''` **es** el control: distingue «rompí la consulta» de «el servidor estaba roto igualmente». Y para el canal temporal, mide la latencia base **antes** de inyectar retardo: sin esa referencia, una red lenta se parece exactamente a un `SLEEP()` que funcionó. Lo mismo con el booleano — necesitas la respuesta de un valor que sabes verdadero y la de uno que sabes falso, o no tienes con qué comparar.

# 1-2 · Localizar el sink y sondar

Antes de sondar nada, mira si el sink es alcanzable por una vía que nadie prueba: [[07 - SQL Injection de segundo orden|segundo orden]] (el valor se guarda limpio y se usa sucio después), [[11 - Inyección en ORMs|ORM]] (el ORM no te protege si concatenas), y [[12 - SQLi en APIs, JSON y GraphQL|API/JSON/GraphQL]], donde el parámetro va anidado y el fuzzer plano no llega. También los **logs**: [[04 - Búsqueda de errores SQL en los logs|los errores SQL en los logs]] del propio despliegue son el mapa de sinks regalado.

# 3-4 · Fingerprint y elección de canal

Con el motor fijado, el canal se elige por lo que hay, de más barato a más caro:

1. **UNION**, si hay salida visible — mismo número de columnas y tipos compatibles, con `NULL` de relleno → [[05 - Inyección UNION\|inyección UNION]].
2. **Error-based**, si el motor vomita mensajes → [[06 - SQL Injection basada en errores\|error-based]].
3. **Booleano**, si hay dos respuestas distinguibles → [[03 - Diseño del oráculo booleano\|diseño del oráculo]] y [[05 - Optimización de la extracción\|optimización]].
4. **Temporal**, si no hay ninguna diferencia salvo el tiempo → [[07 - Diseño del oráculo temporal\|oráculo temporal]].
5. **OOB por DNS**, cuando el temporal es demasiado lento o inestable → [[09 - Exfiltración Out-of-Band por DNS\|OOB]]. <mark style="background: #FFB86CA6;">Es el que sobrevive al filtrado de egreso</mark>.

# 5-6 · Del dato al sistema

El orden que rinde, porque la severidad sube de golpe en el paso 2:

| Paso | Qué consigues | Nota |
| - | - | - |
| Enumerar el catálogo | el mapa antes de volcar | [[06 - Enumeración de la base de datos\|06]] |
| **Leer ficheros** | <mark style="background: #FFB86CA6;">el código fuente es el verdadero premio</mark>, no la tabla de usuarios | [[07 - Lectura de archivos\|07]] · [[08 - PostgreSQL lectura y escritura de archivos\|PostgreSQL]] |
| **Escribir ficheros** | web shell en el webroot, UDF en el plugin dir | [[08 - Escritura de archivos\|08]] |
| **Ejecución de comandos** | `xp_cmdshell` en MSSQL, `COPY FROM PROGRAM` en PostgreSQL | [[10 - MSSQL ejecución de comandos con xp_cmdshell\|MSSQL]] · [[09 - PostgreSQL ejecución de comandos\|PostgreSQL]] |
| Bypass de autenticación | a veces ni hace falta extraer nada | [[14 - Truncation y type juggling en autenticación\|truncation y type juggling]] |

# 7 · Reporte

Lo que convierte esto en reportable: el **parámetro y el contexto** exactos, la sonda mínima que lo demuestra (la pareja `AND 1=1` / `AND 1=2` basta y no toca datos), el motor y su versión, **qué privilegios tiene la cuenta** —es lo que separa «leo una tabla» de «escribo en el webroot»— y el alcance del dato alcanzable, descrito sin volcarlo. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ No vuelques la base para demostrar que puedes
> Un `COUNT(*)` y dos filas anonimizadas demuestran lo mismo que 40.000 registros, y no convierten tu informe en una brecha de datos. Lo mismo con la escritura: <mark style="background: #FF5582A6;">una web shell en producción es un cambio en el sistema del cliente</mark>, no una PoC — pide autorización explícita y retírala verificando que se fue.

# Criterio de abandono

- Las cuatro sondas canónicas dan respuesta **idéntica** en todos los parámetros, incluidos los de orden y paginación → el sink está parametrizado o el dato no llega al SQL. Antes de irte, prueba el **segundo orden**: ese es el que sobrevive a los prepared statements del punto de entrada.
- Todo responde `403` → no es abandono, es [[02 - Evasión de filtros y WAF a fondo|evasión]]. Y si el `403` llega también a peticiones limpias, <mark style="background: #FF5582A6;">estás baneado</mark>: para.
- Hay inyección pero sin salida, sin diferencia booleana, sin retardo fiable y sin egreso para OOB → el canal está cerrado. Reporta la inyección confirmada por el diferencial de la consulta y deja la extracción como no demostrada: sigue siendo un hallazgo.
- El motor es Oracle o SQLite y buscas `xp_cmdshell` → no existe. Cada dialecto tiene su techo propio → [[13 - Dialectos menos comunes - SQLite y Oracle|dialectos menos comunes]].
- La cuenta no tiene privilegio `FILE` ni equivalente → la lectura y escritura de ficheros están cerradas. El techo es extracción, y así se reporta; forzarlo solo genera errores que llenan el log del cliente.
- Extracción funcionando pero a ritmo inviable → no abandones, **optimiza**: búsqueda binaria en vez de lineal, y `substring` por bloques → [[05 - Optimización de la extracción|optimización]].

> [!info]+ Notas que sostienen cada paso
> **Base**: [[00 - Introducción a SQL Injection|00]] · [[01 - Detección de SQL Injection|01 · detección]] · [[02 - Subvertir la lógica de consulta|02]] · [[03 - Uso de comentarios|03]] · [[04 - La cláusula UNION|04]] · [[05 - Inyección UNION|05]] · [[06 - Enumeración de la base de datos|06]] · [[07 - Lectura de archivos|07]] · [[08 - Escritura de archivos|08]] · [[09 - Mitigación de SQL Injection|09]].
> **Blind**: el procedimiento completo de la ciega —canal, oráculo, presupuesto y rama MSSQL— está en [[15 - Playbook de Blind SQL Injection]]; sus notas, en [[01 - Introducción a Blind SQL Injection|intro]] · [[02 - Identificar SQLi basada en booleanos|booleano]] · [[06 - Identificar SQLi basada en tiempo|temporal]] · [[09 - Exfiltración Out-of-Band por DNS|OOB]].
> **Avanzado**: el procedimiento white-box —del binario al sink, filtro, error-based, segundo orden y escalada— está en [[15 - Playbook de SQL Injection avanzada]]; sus notas, en [[05 - Bypass de caracteres comunes|bypass de caracteres]] · [[06 - SQL Injection basada en errores|error-based]] · [[07 - SQL Injection de segundo orden|segundo orden]] · [[11 - Inyección en ORMs|ORMs]] · [[12 - SQLi en APIs, JSON y GraphQL|API y JSON]].
