---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "El catálogo XML que decide qué prueba sqlmap: anatomía de test y boundary, los marcadores de payload, y cómo acotar la detección con --test-filter"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Tuning del ataque]]"
Nota siguiente: "[[05 - Enumeración de bases de datos con SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

<mark style="background: #ADCCFFA6;">sqlmap no lleva los payloads en el código: los lee de un catálogo XML en cada arranque</mark>. Esa decisión de diseño es lo que permite auditarlos, filtrarlos quirúrgicamente y añadir los tuyos sin tocar una línea de Python. Es también el conocimiento que separa al que "pone `--level 5` a ver si suena la flauta" del que sabe exactamente qué peticiones va a enviar y por qué.

Esta nota es poco conocida incluso entre usuarios veteranos, y es la que más rendimiento da en objetivos con WAF o con alerting.

# El catálogo

```text
data/xml/
├── payloads/
│   ├── boolean_blind.xml      75 tests
│   ├── error_based.xml        92 tests
│   ├── inline_query.xml        8 tests
│   ├── stacked_queries.xml    38 tests
│   ├── time_blind.xml        118 tests
│   └── union_query.xml        36 tests
├── boundaries.xml             54 boundaries
├── errors.xml                 firmas de mensajes de error por motor
└── queries.xml                traducción "quiero las tablas" → SQL de cada DBMS
```

Un escaneo es, en esencia, un producto cartesiano filtrado: **cada `<test>` compatible × cada `<boundary>` compatible**, enviado y comparado.

# Anatomía de un `<test>`

Este es el primer test de `boolean_blind.xml`, el que detecta la inmensa mayoría de las inyecciones booleanas del mundo:

```xml
<test>
    <title>AND boolean-based blind - WHERE or HAVING clause</title>
    <stype>1</stype>
    <level>1</level>
    <risk>1</risk>
    <clause>1,8,9</clause>
    <where>1</where>
    <vector>AND [INFERENCE]</vector>
    <request>
        <payload>AND [RANDNUM]=[RANDNUM]</payload>
    </request>
    <response>
        <comparison>AND [RANDNUM]=[RANDNUM1]</comparison>
    </response>
</test>
```

Campo por campo, con la semántica que documenta el propio XML:

| Campo | Significado |
| - | - |
| `<stype>` | Familia de técnica: `1` boolean, `2` error, `3` inline, `4` stacked, `5` time, `6` UNION |
| `<level>` / `<risk>` | Los filtros de [[03 - Tuning del ataque\|`--level`/`--risk`]] |
| `<clause>` | En qué cláusula funciona: `1` WHERE/HAVING, `2` GROUP BY, `3` ORDER BY, `4` LIMIT, `5` OFFSET, `6` TOP, `7` nombre de tabla, `8` nombre de columna, `9` pre-WHERE |
| `<where>` | Cómo se coloca: `1` añadir al valor original, `2` sustituir por un entero negativo aleatorio y añadir, `3` sustituir el valor entero |
| `<vector>` | El payload **de explotación** (el que se usará después para extraer datos) |
| `<request><payload>` | El payload **de detección** (el que se envía para probar) |
| `<response><comparison>` | El payload de **control**: la versión falsa con la que se compara |

> [!important]+
> La pareja `<payload>`/`<comparison>` es el oráculo diferencial completo: <mark style="background: #8000E1A6;">`AND 8814=8814` (verdadero) frente a `AND 8814=8815` (falso)</mark>. Si las dos respuestas son iguales, no hay inyección; si difieren de forma estable, la hay. Es exactamente el [[03 - Diseño del oráculo booleano|oráculo booleano]] que se construye a mano, declarado en XML.
>
> El campo `<clause>` explica un comportamiento que desconcierta: por qué sqlmap deja de probar ciertos payloads en cuanto identifica el contexto. Si ya sabe que la inyección está en un `ORDER BY`, no tiene sentido gastar peticiones en vectores que solo funcionan en un `WHERE`.

# Los marcadores

Los corchetes del XML son plantillas que `lib/core/agent.py` expande en el momento de enviar:

| Marcador | Expansión |
| - | - |
| `[RANDNUM]`, `[RANDNUM1]`… | Enteros aleatorios distintos por sufijo. Se eligen para **no coincidir** con el marcador de `--string`/`--not-string` |
| `[RANDSTR]` | Cadena aleatoria |
| `[SLEEPTIME]` | El valor de `--time-sec` |
| `[INFERENCE]` | <mark style="background: #FFB86CA6;">El hueco donde se sustituye la consulta real</mark> durante la extracción (`ORD(MID((SELECT...),1,1))>64`) |
| `[GENERIC_SQL_COMMENT]` | `-- -` (el comentario con guion y espacio que funciona en todos los motores) |
| `[SINGLE_QUOTE]`, `[DOLLAR]` | Comilla y `$` literales, para sortear el escapado interno |

Que los `[RANDNUM]` sean aleatorios **en cada ejecución** es también una propiedad defensiva interesante desde el lado azul: una firma de WAF que busque `AND 1=1` no ve nada, porque sqlmap nunca envía `1=1` ([[03 - Detección y telemetría de SQL injection|detección]] usa la *forma*, no el literal).

# Anatomía de un `<boundary>`

```xml
<boundary>
    <level>3</level>
    <clause>1,2,3</clause>
    <where>1,2</where>
    <ptype>2</ptype>
    <prefix>'</prefix>
    <suffix>[GENERIC_SQL_COMMENT]</suffix>
</boundary>
```

El campo nuevo es `<ptype>`, el **tipo de valor del parámetro**: `1` numérico sin escapar, `2` cadena entre comillas simples, `3` `LIKE` con comillas simples, `4` cadena entre comillas dobles, `5` `LIKE` con dobles, `6` identificador (nombre de columna), `7` comentario de bloque, `8` cadena con comillas alternativas (`$$...$$` de PostgreSQL, `q'[...]'` de Oracle).

<mark style="background: #FF5582A6;">`ptype 6` y `ptype 8` son la razón por la que sqlmap a veces encuentra inyecciones en sitios "imposibles"</mark>: identificadores no parametrizables (`ORDER BY <columna>`) y literales con delimitador alternativo. Cuando una inyección vive en un identificador, el enfoque está desarrollado en [[00 - Inyección en identificadores y cláusulas no parametrizables]].

# `--test-filter`: la opción más infravalorada

```shell-session
$ sqlmap -r req.txt --test-filter="boolean-based blind - WHERE or HAVING clause" -v 3
$ sqlmap -r req.txt --test-filter="MySQL >= 5.0 AND error-based"
$ sqlmap -r req.txt --test-skip="BENCHMARK|SLEEP"
```

El filtro se compara contra el **título**, el **vector** y el **DBMS** de cada test. Se interpreta como expresión regular si compila, y como literal si no (`lib/core/option.py`). Tres usos profesionales:

1. **Mínima huella**: sabes a mano qué payload funciona; filtras a ese test y sqlmap envía un puñado de peticiones en lugar de cientos. <mark style="background: #FFB8EBA6;">Es la diferencia entre 12 peticiones y 900 en los logs del cliente</mark>.
2. **Evitar DoS accidental**: `--test-skip="BENCHMARK"` descarta los vectores basados en `BENCHMARK()`, que consumen CPU del servidor de forma salvaje. En producción es obligatorio; `SLEEP` es mucho más benigno.
3. **Diagnóstico**: si sospechas que el WAF bloquea una familia concreta, aíslala y observa.

> [!warning]+
> Efecto lateral documentado en `lib/controller/checks.py`: <mark style="background: #FF5582A6;">usar `--test-filter` desactiva las dos preguntas interactivas de reducción y extensión por DBMS</mark> ("do you want to skip test payloads specific for other DBMSes?" y "do you want to include all tests for X extending provided level?"). Tiene sentido —tú ya has acotado—, pero significa que no se amplía automáticamente la cobertura del motor detectado. Si filtras, filtra con criterio.

# Extender el catálogo

Añadir un test propio es editar el XML y respetar el esquema. El caso típico: un motor con una función de retardo que sqlmap no cubre, o un vector de error-based específico de una versión.

```shell-session
$ python sqlmap.py --payload-lint
```

`--payload-lint` es una opción oculta (no aparece en `-hh`) que valida la coherencia de los ficheros de payloads: la usan los desarrolladores y es la comprobación obligatoria tras editar el XML. Si rompes el esquema sin validarlo, sqlmap arranca y falla de formas confusas.

> [!example]+ Flujo real contra un WAF
> 1. Confirmas a mano en Repeater que `' AND 1=1-- -` pasa y `' AND 1=2-- -` también, pero `' UNION SELECT` se bloquea.
> 2. `--test-filter="AND boolean-based blind - WHERE or HAVING clause" --technique=B -v 3` → sqlmap confirma con ~15 peticiones en vez de 900.
> 3. Con la inyección registrada en `session.sqlite`, enumeras normalmente: el catálogo ya no se vuelve a recorrer.
>
> <mark style="background: #8000E1A6;">El resultado es el mismo volcado con dos órdenes de magnitud menos de ruido</mark>, que es lo que distingue una prueba profesional de un escaneo.

La traducción de "dame las tablas" al dialecto de cada motor vive en `queries.xml`, y es lo que gobierna la fase siguiente: [[05 - Enumeración de bases de datos con SQLMap]].

> [!info]+ Fuentes
> - Esquema de `<test>` y `<boundary>`: comentarios normativos en `data/xml/payloads/boolean_blind.xml` y `data/xml/boundaries.xml`. Marcadores: `lib/core/settings.py` (`RANDOM_INTEGER_MARKER`, `SLEEP_TIME_MARKER`, `INFERENCE_MARKER`, `GENERIC_SQL_COMMENT_MARKER`) y expansión en `lib/core/agent.py`.
> - Semántica de `--test-filter`: normalización en `lib/core/option.py` y comparación en `lib/controller/checks.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
