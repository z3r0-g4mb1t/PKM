---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento white-box y las técnicas que sobreviven en 2026 - del binario al sink, filtro, error-based, segundo orden y escalada en PostgreSQL"
Fecha de actualización: 2027-01-02
Nota previa: "[[14 - Truncation y type juggling en autenticación]]"
Nota siguiente: ""
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

Este sub-tema se distingue de los otros dos por el punto de partida: <mark style="background: #ADCCFFA6;">aquí no empiezas por una petición, empiezas por el **código**</mark>. Y por el reparto de técnicas: las que quedan vivas cuando la aplicación ya parametriza casi todo — un filtro que hay que burlar, un error que hay que reactivar, un sink desacoplado del source, y los huecos donde parametrizar no es posible.

Tres reglas gobiernan el procedimiento. <mark style="background: #FF5582A6;">**Se busca por el literal SQL, nunca por la sintaxis del lenguaje**</mark>: el compilador destruye la forma del código y conserva las cadenas. <mark style="background: #8000E1A6;">**El log del motor es la única prueba que no se puede engañar**</mark>: ni el código decompilado ni el análisis estático distinguen un `PreparedStatement` de verdad de uno cuya cadena ya venía concatenada. Y **el privilegio se comprueba antes de elegir la vía de escalada**, porque entre la más barata y la más cara hay dos órdenes de magnitud.

# El flujo

```mermaid
flowchart TD
    A["Binario o fuente en mano"] --> B["0 · Recuperar el código"]
    B --> C["1 · Inventario de sinks<br>por literal SQL"]
    C --> D["2 · Del sink al source<br>¿llega la entrada?"]
    D -->|"Misma petición"| E["3 · Confirmar en ejecución<br>debugger o log del motor"]
    D -->|"Otra petición / otro endpoint"| F["Rama C · Segundo orden"]
    D -->|"No llega: está parametrizado"| G{"¿Queda algún hueco?"}
    G -->|"ORDER BY, columna dinámica"| H["Rama D · Identificadores"]
    G -->|"Método raw del ORM"| H
    G -->|"Clave de un JSON"| H
    G -->|"Nada"| I["Truncation / type juggling:<br>no es inyección y sobrevive"]
    E --> J{"¿Qué bloquea<br>la explotación?"}
    J -->|"Un filtro de caracteres"| K["Rama A · Burlar el filtro"]
    J -->|"Nada: los errores se ven"| L["Rama B · Error-based"]
    J -->|"Nada visible"| M["Blind → playbook de ciega"]
    K --> N["4 · Escalar: fichero y RCE<br>según privilegio"]
    L --> N
    F --> N
    H --> N
    N --> O["5 · Reporte"]
    I --> O
    M --> O
```

# Señales

| Lo que ves | Qué significa | Paso |
| - | - | - |
| `grep '" +'` devuelve **cero** en un JAR | <mark style="background: #FF5582A6;">Falso negativo total del JEP 280</mark>: desde Java 9 la concatenación es un `invokedynamic`, no un `StringBuilder`. No concluyas que la app parametriza | 1 |
| `StringConcatFactory.makeConcatWithConstants` con `\u0001` en la salida | El decompilador no reconstruyó el `indy`. Cambia a CFR o Vineflower | 0 |
| `invalid source release: 17` al compilar Fernflower | El JDK del sistema no es el que espera. Usa CFR, que es un JAR suelto | 0 |
| `LOG: execute <unnamed>: … = $1` + `DETAIL: parameters: $1 = 'x'` | <mark style="background: #8000E1A6;">**Parametrizado**</mark>: la entrada no toca la estructura. No hay inyección por ahí |3 |
| El valor **incrustado** en la sentencia del log (`WHERE email = 'maria'`) | Concatenada, y por tanto vulnerable. El log no se puede engañar | 3 |
| El breakpoint para en `PgStatement`, no en `PgPreparedStatement` | La consulta **no** está parametrizada, sea cual sea el aspecto del código | 3 |
| `JDWP-Handshake` al hacer `nc` contra 8000 / 5005 / 8787 | <mark style="background: #FF5582A6;">RCE sin autenticación</mark>, independiente de la SQLi. Hallazgo crítico por sí solo | 3 |
| `address=*:8000` en la línea de comandos de la JVM | Desde JDK 9 el `*` es explícito: alguien decidió exponerlo | 3 |
| `ERROR: syntax error at or near "…"` + la línea `STATEMENT:` | <mark style="background: #FFB86CA6;">El exploit a medio escribir</mark>: ves tu payload ya incrustado y dónde quedó mal colocado | 3 |
| `UNION types integer and text cannot be matched` | PostgreSQL es estricto con los tipos: iguala con `NULL` o `::text`, no solo el número de columnas | 4 |
| `invalid input syntax for integer: "PostgreSQL 13.9 …"` | El canal error-based está abierto y es cómodo | B |
| `Incorrect result size: expected 1, actual 362` | El `or 1=1` entró: la consulta devolvió toda la tabla | B |
| Un `500` genérico que se vuelve stacktrace con `X-Forwarded-For: 127.0.1.1` | <mark style="background: #FF5582A6;">IP spoofing vía cabecera de proxy</mark>: la app decide con un dato del cliente | B |
| Un hash que sale cortado a 32 caracteres en MySQL | `extractvalue`/`updatexml` truncan el mensaje XPATH. Itera con `SUBSTRING(dato,N,30)`; sqlmap trocea a 26 | B |
| `ORA-00923: FROM keyword not found` | Oracle: todo `SELECT` necesita `FROM dual` | 4 |
| `extra data after last expected column` al usar `COPY` | El fichero lleva tabulaciones. `DELIMITER E'\x07'`, o usa `pg_read_file` | 4 |
| `uid=119(postgres) gid=124(postgres)` | `COPY FROM PROGRAM` funcionó: tienes RCE como `postgres` | 4 |
| `current_setting('is_superuser')` = `off` en un entorno cloud | <mark style="background: #8000E1A6;">No hay superusuario en RDS/Cloud SQL/Azure</mark>: las cuatro vías a RCE están cerradas. No pierdas media hora | 4 |
| `${` en un mapper XML de MyBatis | La SQLi de Java más común en producción, y la que ningún grep de concatenación encuentra | 1 |
| `nativeQuery = true` o `?#{` en un repositorio de Spring Data | La consulta vive en una anotación: no parece concatenación a primera vista | 1 |
| `$queryRawUnsafe`, `.extra(`, `sequelize.query`, `text(` en el bundle | Las escotillas del ORM. Lo que decide es si el argumento se formateó antes de entrar | D |
| `?username[Op.ne]=` devuelve la cuenta | **Operator injection**: `req.query` pasado directo a `where` | D |
| Un `--+` que no abre el comentario en un cuerpo JSON | <mark style="background: #FF5582A6;">En JSON no hay URL-decoding</mark>: el `+` es literal. Usa `-- -` | D |
| Registrar un nombre larguísimo devuelve **error** | `STRICT_TRANS_TABLES` está activo (el defecto desde MySQL 5.7): el truncation attack está cerrado | I |

> [!danger]+ Sin control, no hay oráculo
> Lo que hay que tener montado antes de tocar el objetivo:
> - <mark style="background: #FF5582A6;">**Réplica local del backend.**</mark> Se desarrolla y se depura contra tu copia; idealmente, cambiar IP y puerto debería ser el único ajuste al pasar a producción. Un payload que se itera contra el objetivo real llena el log del cliente de errores de sintaxis.
> - **Un script que codifique el payload automáticamente** (sustituir espacios por `/**/`, comillas por `$$`). Tener la herramienta lista evita el error manual en cada intento, que es de donde sale la mitad de los «no funciona».
> - **El IDE, no el `grep`.** Abrir el JAR en IntelliJ da *Find Usages* y navegación por el grafo de llamadas, que es lo que permite recorrer del sink al source. El `grep` encuentra candidatos; el IDE dice cuáles están conectados.
> - **El contrato de la API** antes de fuzzear: `/swagger.json`, `/openapi.json`, `/api-docs`, la introspección de GraphQL, el `.proto`. Te regala los nombres y tipos exactos de **todos** los parámetros, incluidos los que la UI no usa.
> - **Si activas el logging del motor**, documenta el cambio y límpialo al terminar: `log_statement = 'all'` captura credenciales en claro y PII. Dejar un log con contraseñas de usuarios reales en el disco del cliente es un incidente que has creado tú.

# 0 · Recuperar el código

Para un JAR, el atajo que decide si merece la pena decompilar son treinta segundos:

```shell-session
$ strings app.jar | grep -i 'select .* from'
```

Si hay SQL escrito a mano, aparece ahí, porque los literales viven en el *pool* de constantes. Si no aparece nada, la app probablemente usa el ORM en exclusiva y el trabajo está en la rama D, no en la decompilación.

Decompiladores: **CFR** (un solo JAR, la vía rápida) o **Vineflower** (mejor salida), ambos reconstruyen el `invokedynamic`. **jadx** acepta `.jar` y trae una búsqueda global excelente. <mark style="background: #FFB8EBA6;">Fernflower por CLI es el que más tiempo hace perder</mark>, porque es sensible a la versión del JDK; su valor real es que viene integrado en IntelliJ.

Lo primero que se lee, en este orden: `BOOT-INF/classes/application.properties` (cadena de conexión con **contraseña**, claves JWT), luego `controller/`, luego `repository/`. Y `BOOT-INF/lib/` es un SBOM aproximado: <mark style="background: #8000E1A6;">una dependencia vieja es a menudo un hallazgo mayor que la SQLi que fuiste a buscar</mark> (`syft app.jar -o cyclonedx-json | grype`).

Los tres límites que cancelan esta fase: **ofuscación** (los literales SQL y las llamadas a JDBC no se pueden ofuscar, pero se pierde la semántica de los nombres), **`.war`/`.ear`** (el código vive en `WEB-INF/classes/`), y sobre todo <mark style="background: #FF5582A6;">**imágenes nativas de GraalVM**</mark>: si el objetivo no trae un `.jar` sino un ELF, no hay bytecode y el flujo entero no aplica — se pasa a Ghidra y a `strings`.

# 1 · Inventario de sinks

**La regla**: busca por el literal SQL (`SELECT`, `FROM`, `WHERE`, `INSERT INTO`), que sobrevive a cualquier transformación del compilador y a la ofuscación, y por la **llamada que ejecuta** la cadena. No por el `+`, ni por los nombres de variables, ni por la forma del bucle.

| API | Forma vulnerable | Qué buscar |
| - | - | - |
| JDBC puro | `Statement.executeQuery(sql)` | `createStatement`, `.executeQuery(`, `.execute(` |
| Spring JdbcTemplate | Cadena ya formada | `queryForObject`, `query(`, `update(` |
| JPA / Hibernate | `createNativeQuery(sql)` | `createNativeQuery`, `createSQLQuery` |
| Spring Data | `@Query(nativeQuery = true)` con SpEL | `nativeQuery\s*=\s*true`, `?#\{` |
| **MyBatis** | <mark style="background: #FFB86CA6;">`${param}`</mark> | `\$\{` en XML y anotaciones |
| jOOQ | `DSL.condition(String)`, plain SQL | `DSL.condition(`, `.plainSQL` |

<mark style="background: #FF5582A6;">MyBatis merece el primer intento en cualquier aplicación Java empresarial</mark>: es la SQLi más común en producción y **no hay concatenación que buscar**, porque la interpolación la hace el framework. La propia documentación dice de `${}` que *"MyBatis won't modify or escape the string"* y la recomienda para `ORDER BY ${columnName}` — es decir, el framework empuja al desarrollador hacia el hueco.

Y el consejo que más tiempo ahorra: **lee un controlador entero antes de buscar**. Identificas la librería, la convención de nombres y dónde vive la capa de datos. En `BlueBird`, el autor guarda siempre la consulta en una variable `sql`, así que `grep 'String sql'` la localiza entera; cinco minutos de lectura ahorran una hora de resultados irrelevantes.

El `grep` encuentra candidatos; el **taint analysis** dice cuáles están conectados a entrada del usuario. Las reglas públicas de Semgrep (`java.lang.security.audit.sqli`) cubren lo obvio; <mark style="background: #8000E1A6;">una regla propia en modo `taint`, con `@RequestParam`/`@PathVariable` como *source* y los sinks de **este** código, cubre las convenciones donde están los hallazgos que nadie ha visto</mark>.

# 2 · Del sink al source

Encontrar la consulta es la mitad. Lo que decide si es explotable son tres preguntas:

1. **¿De dónde sale la variable?** `@RequestParam`, `@PathVariable`, `@RequestBody`, una cabecera, una cookie — o **de otra consulta**, y entonces es segundo orden (rama C).
2. **¿Qué hay por el camino?** Un `replaceAll`, un regex de validación, una allow-list. Cada uno hay que leerlo entero.
3. **¿El `PreparedStatement` lo es de verdad?** El antipatrón que pasa todas las revisiones superficiales:

```java
// Parece parametrizado. No lo está: la cadena ya venía concatenada.
String sql = "SELECT * FROM users WHERE email = '" + email + "'";
PreparedStatement ps = conn.prepareStatement(sql);
```

<mark style="background: #FF5582A6;">En un `grep` por `prepareStatement` esto aparece como seguro</mark>. Solo lo delata leer de dónde sale `sql`, o verlo en el log del motor con el valor incrustado. El mismo razonamiento desmonta el mito de los procedimientos almacenados: un `CREATE PROCEDURE` que construye SQL dinámico dentro es tan inyectable como el código de la app. No es la ubicación lo que protege, es la parametrización.

# 3 · Confirmar en ejecución

Tres fuentes de verdad, y conviene saber qué responde cada una.

**El debugger (JDWP)** dice qué cadena llega de verdad tras los filtros. La técnica que funciona no es el breakpoint por línea —la tabla de números de línea del bytecode se refiere al fuente original, no al que acaba de generar el decompilador, así que paras donde no es— sino <mark style="background: #ADCCFFA6;">**poner el breakpoint dentro del driver JDBC**</mark>, en `org.postgresql.jdbc.PgStatement.executeQuery` (o el equivalente de MySQL/MSSQL). Ese punto no depende del decompilador, y **un solo breakpoint ahí captura todas las consultas de la aplicación**, vengan de JdbcTemplate, Hibernate, MyBatis o JDBC a pelo: con `where` obtienes la pila y descubres el mapa de consultas sin haber leído el código.

Lo que lo hace insustituible en la rama A: **Evaluate expression** permite probar payloads contra el `Matcher` del filtro **en vivo**, sin recompilar ni reenviar peticiones. Es la forma más rápida que existe de construir un bypass de filtro. Y los *watchpoints* (parar cuando cambia un campo) son el camino natural de las inyecciones de segundo orden.

Si no controlas el arranque de la JVM —que es el caso en un engagement real—, las tres alternativas son: buscar un **JDWP ya abierto** (`nmap -p 8000,5005,8787 --script=+java-jdwp-info`, frecuente en preproducción), activar el **logging desde la configuración de la aplicación**, o un `-javaagent` propio.

**El log del motor** es la prueba definitiva, y la única que distingue el `PreparedStatement` falso. Desde el lado del cliente, sin tocar el motor, hacen falta **las dos** categorías de Hibernate: `org.hibernate.SQL` a `DEBUG` (la sentencia) y `org.hibernate.orm.jdbc.bind` a `TRACE` (los valores ligados), porque cuando Hibernate imprime la sentencia los valores todavía no están ligados. Ver solo una da media verdad. Para JdbcTemplate o JDBC directo, un proxy de `DataSource` (**P6Spy**).

Lo que se busca en el log durante la auditoría: el `ERROR: syntax error` con su línea `STATEMENT:`, que es el exploit a medio escribir; un **valor único sembrado** (`zzq3x`) para descubrir en cuántas consultas acaba tu parámetro, incluidas las que se disparan en una petición posterior; las **consultas inesperadas**, porque la vulnerable suele ser la secundaria que nadie revisó; y la **duración**, que confirma desde el servidor que tu `pg_sleep` se ejecutó de verdad en lugar de inferirlo del tiempo HTTP.

# 4 · Rama A: burlar el filtro

**Primero lee el filtro, no lo adivines.** En white-box eso es gratis, y es donde aparecen los bugs de validación que ningún fuzzing encuentra:

```java
Pattern p = Pattern.compile("'|(.*'.*'.*)");
if (!u.contains(" ") && !p.matcher(u).matches()) { /* ejecuta */ }
```

<mark style="background: #FF5582A6;">`Matcher.matches()` exige que el patrón case con la cadena **entera**</mark>; eso sería `find()`. Así que ese patrón solo bloquea una cadena que sea *exactamente* una comilla, o que tenga *dos*. Una entrada con **una sola** comilla en medio (`a'--`) pasa limpia. Es uno de los bugs de validación más frecuentes en Java, y su simétrico en PHP es `preg_match` sin anclas, que hace *find* y no *match*.

**Después sustituye cada elemento prohibido por su equivalente**, no ofusques el payload entero:

| Bloquea | Sustituto |
| - | - |
| Espacios | `/**/`, `%09`, `%0a`, `%0d`, `%0c`, paréntesis (`OR(1)=(1)`) |
| Comillas | <mark style="background: #8000E1A6;">`$$texto$$`</mark> o `$x$texto$x$` (PostgreSQL) · `CHAR(97,100,…)` · `CHR(97)\|\|CHR(100)` · `0x61646d696e` (MySQL) · contexto numérico |
| Keywords | Case mixto, `UN/**/ION`, `/*!50000UNION*/` |
| `=` | `LIKE`, `BETWEEN`, `IN`, `<>` negado |
| Coma | `JOIN` en el `UNION`, `OFFSET … FETCH`, `LIMIT N OFFSET M` |

El primer diagnóstico, antes de probar nada: <mark style="background: #FFB8EBA6;">distinguir si **el filtro borra** o **el filtro rechaza**</mark>. El truco de la doble palabra (`UNIUNIONON`) solo funciona contra un filtro que elimina la keyword una vez y no vuelve a pasar; es inútil contra uno que repite el reemplazo o que rechaza la petición.

**Contra un WAF comercial**, la regla cambia de naturaleza: no sirve ofuscar un payload conocido, hace falta una sintaxis que su parser no contemple. El ejemplo canónico es el **JSON-en-SQL** de Team82 (`JSON_EXTRACT('{"a":1}','$.a')=1`), que rompía el parser de los WAF mientras los motores modernos sí soportan operadores JSON — <mark style="background: #FFB86CA6;">parcheado por el CRS en febrero de 2023</mark>, así que hoy sirve contra WAF desactualizados, reglas a medida y motores menos comunes, no como primera opción.

Y la optimización que ninguna herramienta genérica encuentra: **aprovechar la estructura de la app**. Si el endpoint busca por `id` y muestra qué usuario aparece, hacer que el `id` buscado sea el valor ASCII del carácter objetivo convierte las 7 peticiones por carácter en **una**:

```sql
'/**/AND/**/id=(SELECT/**/ASCII(SUBSTRING(password,1,1))/**/FROM/**/users/**/WHERE/**/username=$$itsmaria$$)--
```

# 5 · Rama B: error-based

Dos usos distintos, y el segundo sobrevive al primero.

**Con el texto del error visible**, el canal lleva el dato entero. Lo que hay que saber por motor:

| Motor | Técnica | Límite |
| - | - | - |
| PostgreSQL | `CAST((SELECT …) AS INT)`, `query_to_xml(…)` | Sin límite práctico |
| MSSQL | `CONVERT(int,(SELECT …))` | Sin límite práctico |
| MySQL/MariaDB | `extractvalue(1,concat(0x7e,(SELECT …)))`, `updatexml`, `exp(~…)` | <mark style="background: #FF5582A6;">**~32 caracteres**, y trunca sin avisar</mark> |
| Oracle | `CTXSYS.DRITHSX.SN`, `XMLType` | Varía |

PostgreSQL es el motor donde es más cómoda, precisamente por su rigor de tipos: un `texto::int` imprime el valor que no pudo convertir. Y con stacked queries, `QUERY_TO_XML` vuelca tablas enteras en un solo error.

**Llegar al error** es a menudo el trabajo real, porque las apps bien configuradas los desactivan en producción. Lo que los reactiva: un endpoint de debug, un filtro de email laxo (`^.*@[A-Za-z]*\.[A-Za-z]*$` se satisface con `--@bluebird.htb`, que además comenta el resto), y sobre todo <mark style="background: #8000E1A6;">una app que decide si eres local leyendo `X-Forwarded-For`</mark> — una cabecera que controla el cliente. No es un Host header attack: es IP spoofing vía cabecera de proxy, y la regla es que una app jamás debe decidir seguridad con ella.

**Con el texto oculto**, el error sigue sirviendo como **oráculo booleano**, que es el tercer canal de una ciega y el que falta en casi todo el material: haces que la excepción ocurra solo si la condición es verdadera, y basta con que cambie el código de estado. Es rápido como el boolean y viable donde el contenido no distingue nada.

# 6 · Rama C: segundo orden

El modelo mental: <mark style="background: #ADCCFFA6;">el `source` (un `INSERT`/`UPDATE`) y el `sink` (un `SELECT` posterior) están en peticiones distintas, a endpoints distintos, quizá separados por horas</mark>. Eso rompe el supuesto sobre el que se construyen todos los escáneres —«envío payload, miro la respuesta»—, porque la respuesta al `UPDATE` es `200 OK, perfil guardado`.

Y el detalle que lo hace contraintuitivo: **el `UPDATE` que almacena suele estar parametrizado**. No hay inyección al escribir; la hay al **leer** ese valor y concatenarlo. Dos funcionalidades distintas, una almacena y otra detona.

**En white-box** se caza con `grep -irnE 'UPDATE.*<campo>'` para encontrar dónde se fija el dato, y con *Find Usages* para recorrer el camino. **En caja negra**, el procedimiento es sembrar marcadores:

1. En **cada** campo de texto persistente (nombre, email, descripción, dirección, empresa), guarda un valor único con un identificador distinto por campo, para saber cuál detonó: `zqx1'||(SELECT '')||'`, `zqx2'-- -`.
2. **Navega toda la app después**: cada panel, informe, export, página de admin, email generado. El payload puede detonar en un sitio que ni usas.
3. Incluye un **marcador OOB** dentro del payload almacenado (`…||(SELECT …)||'.zqx1.oast.fun`). <mark style="background: #FFB86CA6;">Si el callback llega días después desde un `cron` nocturno, acabas de encontrar un second-order que ningún escaneo síncrono vería</mark>.

El acelerador: **el error-based es tu mejor amigo aquí**. Un payload almacenado que fuerza un error de conversión (`'||CAST((SELECT version()) AS INT)||'`) hace que el segundo orden se manifieste como un `500` visible en el panel de admin, en lugar de como un efecto silencioso.

La defensa, que es la parte conceptualmente difícil: <mark style="background: #8000E1A6;">hay que parametrizar **también al releer** de la propia base de datos</mark>. El error más común es tratar lo que viene del usuario como sucio y lo que viene de la BD como limpio, cuando el segundo lo puso el primero.

# 7 · Rama D: donde vive la SQLi en 2026

Cuando todo lo directo está parametrizado, quedan cuatro huecos, y son los rentables:

**1 · Identificadores.** Un `?` liga un **valor**, no un nombre de columna. Por eso hay concatenación en código de gente que sabe lo que hace, y por eso la documentación de MyBatis recomienda `${columnName}` para ese caso. Qué buscar: `ORDER BY`, `GROUP BY`, `Sort.by(`, `PageRequest.of(`, y cualquier `${` cerca. <mark style="background: #FF5582A6;">En Spring Data, el `Sort` y el `Pageable` que vienen de la petición acaban en el `ORDER BY` sin validación si nadie puso una allow-list</mark>. El arreglo correcto es un mapa cerrado, no un regex: un `^[a-z_]+$` sobre un nombre de columna no impide `password`.

**2 · Los métodos raw del ORM.** Lo que decide no es el método, es si el argumento se formateó antes de llegar:

```python
User.objects.raw("SELECT * FROM users WHERE id = %s" % request.GET['id'])   # vulnerable
User.objects.raw("SELECT * FROM users WHERE id = %s", [request.GET['id']])  # seguro
```

<mark style="background: #FFB86CA6;">La diferencia entre `% id` y `, [id]` es toda la vulnerabilidad</mark>. Lo mismo con `$queryRawUnsafe` frente a `$queryRaw`, `text("…"+x)` frente a `.bindparams()`, y `sequelize.query` con o sin `replacements`. Añade la **HQL/JPQL injection** (opera sobre entidades mapeadas, más restringida pero con el mismo síntoma) y la **operator injection** de los ORM de Node, donde pasar `req.query` directo a `where` permite `?username[Op.ne]=` y, de paso, mass assignment sobre columnas como `isAdmin`.

**3 · El transporte de API**, donde se pierden varios reflejos:

- <mark style="background: #FF5582A6;">**El comentario.**</mark> En JSON no hay URL-decoding, así que `--+` queda literal y MySQL lo lee como resta. Usa `-- -` con espacio literal, o `#`.
- **El escapado.** Una barra invertida del payload es un escape JSON. Y al revés, es una vía de evasión: `\u0027` pasa el WAF como texto y el parser JSON lo convierte en comilla ya dentro de la app.
- <mark style="background: #8000E1A6;">**La clave es inyectable, no solo el valor.**</mark> Un `{"filter": {"email)--": "x"}}` rompe la consulta desde el nombre del campo, porque los *object-to-filter mappers* convierten claves arbitrarias en SQL sin allow-list.
- **Un `id` numérico no está parametrizado por el hecho de ser un id.** Muchas APIs lo reciben como string (`"id":"5"`) y lo concatenan porque «es un id, no puede ser peligroso». Es el patrón de SQLi en API más visto en bug bounty.
- **GraphQL**: la inyección vive en los argumentos que un resolver concatena. Lo propio del transporte es la **introspección** (el esquema completo, equivalente a leer el OpenAPI), los **errores ricos** (`errors[].message` con el mensaje del motor íntegro), y sobre todo el **batching con alias**, que manda muchas consultas en una petición y <mark style="background: #FFB86CA6;">multiplica una extracción a ciegas esquivando el rate limiting por petición</mark> — un acelerador que no existe en REST.

**4 · Lo que no es inyección y sobrevive a la parametrización.** El **truncation attack** (la app valida el nombre tal cual y la columna es `VARCHAR(20)`, así que `admin` + espacios + sufijo se guarda como `admin`) y el **type juggling** del motor (`WHERE id = '1abc'` coacciona a `1`; un token alfanumérico comparado contra `0` casa con todos los que no empiezan por dígito). Se prueban en el mismo login, y la señal de que el primero está cerrado es que registrar un nombre larguísimo devuelva **error** en vez de guardarlo cortado.

# 8 · Escalar: fichero y RCE

**En PostgreSQL, la distinción que lo decide todo no es el privilegio sino la forma SQL**, y casi ninguna fuente la menciona:

| Vía | Forma | ¿Sirve en UNION o boolean blind? |
| - | - | - |
| `pg_read_file()` | Una **función** | <mark style="background: #FF5582A6;">**Sí**</mark>: cabe en una subconsulta y en una condición |
| `COPY … FROM/TO` | Una **sentencia** | No: exige stacked queries |
| Large objects | Varias sentencias | No: exige stacked queries |

En una inyección a ciegas dentro de un `WHERE`, la única viable de las tres es la primera. Y el privilegio que la habilita es más laxo de lo que parece: la documentación advierte que conceder `EXECUTE` sobre `pg_read_file()` *"allows them the ability to read any file on the server that the database server process can read; these functions **bypass all in-database privilege checks**"*. <mark style="background: #8000E1A6;">Si alguien lo concedió a la cuenta de la app, no hay nada más que comprobar</mark>. Y sin superusuario ni `pg_read_server_files` sigues leyendo **dentro del directorio del cluster** con rutas relativas, donde están `postgresql.conf` y `pg_hba.conf`.

**Las tres consultas de reconocimiento que ahorran una hora**, antes de elegir vía de RCE:

```sql
SELECT current_setting('is_superuser');
SELECT rolname FROM pg_roles WHERE pg_has_role(current_user, oid, 'member');
SELECT name, installed_version FROM pg_available_extensions
  WHERE name IN ('plpython3u','plperlu','dblink','postgres_fdw','file_fdw');
```

<mark style="background: #FF5582A6;">La tercera es la que casi nadie lanza y la que más decide</mark>: lista lo que está instalado en disco y se puede activar con `CREATE EXTENSION`.

Las cuatro vías, por coste real:

1. **`COPY … FROM PROGRAM`** — la más barata, y la más realista porque basta el rol `pg_execute_server_program`, sin superusuario. (Se le asignó `CVE-2019-9193` y PostgreSQL la declaró funcionalidad intencionada; el fallo real es conceder ese rol a la cuenta de la app porque alguien necesitaba un `COPY` para un informe.)
2. **`plpython3u`** — <mark style="background: #FFB86CA6;">la vía infravalorada</mark>. Requiere superusuario igual que las extensiones C, pero son **tres sentencias** contra las ~40 peticiones de la vía 3: no hay que compilar nada, ni subir un binario en páginas de 2 kB, ni acertar la versión del servidor.
3. **Extensiones C** — compilar para la *major* exacta, subir el `.so` por large objects (`COPY` lo corrompería) y cargarlo. Automatización obligatoria: diez páginas de 2 kB son diez peticiones a través de la inyección.
4. **`dblink`** — lo que queda sin superusuario, y da dos cosas: **SSRF desde la base de datos** (el error distingue «conexión rechazada» de «protocolo inválido», así que PostgreSQL pasa a ser un escáner de puertos de la intranet) y, sobre todo, <mark style="background: #8000E1A6;">la cadena de escalada más limpia que existe</mark>: leer `pg_hba.conf` con `pg_read_file`, ver una línea `local all postgres trust`, y reconectar por `dblink` a `127.0.0.1` como `postgres` **sin contraseña**. Ya eres superusuario, y vuelves a la vía 1 o 2.

> [!warning]+ Antes de recorrer las cuatro vías, mira si estás en cloud
> En RDS, Cloud SQL o Azure Database <mark style="background: #FF5582A6;">**no existe el superusuario**</mark>: el rol más alto no puede crear funciones en C, no tiene `pg_execute_server_program`, y `plpython3u` no está disponible. Ahí la SQLi no escala a RCE por ninguna vía, y el impacto se queda en los datos — que suele ser impacto de sobra para un informe. El banner de `version()` suele delatar el entorno, y un `is_superuser` a `off` cierra el asunto.

Y en los motores menos comunes, lo que rompe los payloads copiados: **Oracle** exige `FROM dual` en todo `SELECT`, no tiene `information_schema` (son las vistas `ALL_*`) y sus nombres de objeto son **MAYÚSCULAS**; **SQLite** no tiene `information_schema` pero sí `sqlite_master`, cuya columna `sql` guarda el `CREATE TABLE` entero —una sola consulta da el esquema completo—, no tiene función de espera (se fuerza con `randomblob`), y `load_extension` está **deshabilitada por defecto**, así que su RCE es raro. El fingerprint rápido: si `||` concatena y `SELECT 1` falla pidiendo `FROM`, es Oracle; si `||` concatena y `sqlite_version()` responde, es SQLite.

# 9 · Reporte

| Pieza | Por qué |
| - | - |
| **El sink exacto**, con fichero y línea | En un white-box es lo que se paga: el equipo corrige en minutos |
| La **prueba del log** (`$1` + `parameters:` frente al valor incrustado) | Cierra la discusión sobre si el `PreparedStatement` protegía |
| Para el segundo orden, **las dos peticiones** y el endpoint que detona | Sin la conexión entre las dos, el triaje lo cierra como no reproducible |
| **Qué privilegios tiene la cuenta** | Separa «leo una tabla» de «ejecuto comandos como `postgres`» |
| Lo que **no** ejecutaste | «RCE alcanzable vía `COPY FROM PROGRAM`, no ejecutada» es honesto y se paga |
| El **rastro** | `pg_read_file('/etc/shadow')` queda textualmente en el log y en pgaudit · un proceso hijo de `postgres` ejecutando `bash` es de las detecciones más fiables que existen · `CREATE EXTENSION plpython3u` queda en `pg_proc` |
| Corrección, en orden | Parametrizar, **también al releer de la BD** → allow-list cerrada para identificadores → privilegio mínimo (`REVOKE ALL ON SCHEMA public FROM PUBLIC`) y <mark style="background: #FFB86CA6;">`statement_timeout = '5s'`, que elimina el canal temporal entero sin afectar a ninguna consulta legítima</mark> → `search_path` fijo (CVE-2018-1058) → errores desactivados en producción → SAST en el pipeline → WAF como última capa, nunca como primera |

> [!danger]+ Límites de alcance
> - **Activar el logging del motor captura datos en claro**: credenciales en sentencias de login, PII en los `INSERT`. Documéntalo, desactívalo y borra los ficheros que generaste.
> - **Limpia siempre lo que subes**: `DROP TABLE`, `DROP FUNCTION`, `DROP EXTENSION`, `lo_unlink`, y borra el `.so`. <mark style="background: #FF5582A6;">Un large object residual queda en `pg_largeobject` con el contenido íntegro de lo que subiste</mark>, firmado por ti.
> - **RCE es compromiso de host.** Demuéstralo con un comando inocuo (`id`, una petición OOB) y no establezcas shell sin autorización explícita y específica.
> - **Un JDWP accesible es RCE sin autenticación.** Repórtalo como hallazgo propio; explotarlo es otra autorización.
> - **Desarrolla contra tu réplica, no contra producción.** Iterar payloads contra el objetivo llena el log del cliente de errores de sintaxis y es exactamente la firma que dispara la detección.

# Criterio de abandono

- <mark style="background: #FF5582A6;">El `grep` de concatenación no devuelve nada en un JAR</mark> → no concluyas nada. Repite la búsqueda por el literal SQL, y comprueba si el decompilador reconstruyó el `invokedynamic`. Es un falso negativo, no una ausencia.
- <mark style="background: #FF5582A6;">El objetivo es un binario nativo de GraalVM, o está ofuscado sin literales legibles</mark> → el flujo white-box no aplica. Pasa a caja negra, o a ingeniería inversa si el alcance lo cubre.
- <mark style="background: #FF5582A6;">El log muestra `$1` con los valores en `parameters:` en **todas** las consultas del flujo</mark> → ese sink está cerrado. Antes de irte, mira los cuatro huecos de la rama D: `ORDER BY`, métodos raw, claves de JSON y truncation.
- <mark style="background: #FF5582A6;">El filtro **rechaza** en lugar de borrar, y has agotado los sustitutos de espacio y de comilla</mark> → deja de permutar. Vuelve a leerlo en el código o a iterarlo con *Evaluate expression* en el debugger, que es donde se resuelve en minutos.
- <mark style="background: #FF5582A6;">Los errores no se ven y `X-Forwarded-For` no los reactiva</mark> → el error-based con texto está cerrado, pero el error como **oráculo booleano** sigue vivo si el código de estado cambia. Solo si tampoco, baja al tiempo.
- <mark style="background: #FF5582A6;">`is_superuser` es `off` y no hay ningún rol `pg_*` ni extensión disponible</mark> → no hay RCE. Reporta el impacto sobre los datos, que es impacto de sobra, y no gastes media hora en las cuatro vías.
- <mark style="background: #FF5582A6;">La extracción necesita subir un binario por la inyección a mano</mark> → para y escríbete el script. Diez `INSERT` de 2 kB hechos a mano es una garantía de error, no una demostración.
- <mark style="background: #FF5582A6;">Sembraste marcadores y navegaste toda la app sin que detonara ninguno</mark> → antes de descartar el segundo orden, comprueba el callback OOB unos días: los `cron` nocturnos no responden en la ventana de una sesión.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a PostgreSQL|00 · dialecto, roles y el enfoque white-box]] · [[01 - Decompilación de archivos Java|01 · decompiladores y el falso negativo del JEP 280]] · [[02 - Búsqueda de strings en el código|02 · inventario de sinks y SAST]] · [[03 - Live-debugging de aplicaciones Java|03 · breakpoints sobre el driver y JDWP como RCE]] · [[04 - Búsqueda de errores SQL en los logs|04 · la prueba definitiva del log]] · [[05 - Bypass de caracteres comunes|05 · `matches()`, `/**/` y `$$`]] · [[06 - SQL Injection basada en errores|06 · error-based y el error como oráculo]] · [[07 - SQL Injection de segundo orden|07 · marcadores y source desacoplado]] · [[08 - PostgreSQL lectura y escritura de archivos|08 · función frente a sentencia]] · [[09 - PostgreSQL ejecución de comandos|09 · las cuatro vías a RCE]] · [[10 - Prevención de SQL Injection|10 · allow-list y `statement_timeout`]] · [[11 - Inyección en ORMs|11 · métodos raw y operator injection]] · [[12 - SQLi en APIs, JSON y GraphQL|12 · los tres gotchas de transporte]] · [[13 - Dialectos menos comunes - SQLite y Oracle|13 · `FROM dual` y `sqlite_master`]] · [[14 - Truncation y type juggling en autenticación|14 · lo que no es inyección]].
>
> Transversales: [[00 - Inyección en identificadores y cláusulas no parametrizables]] · [[02 - Evasión de filtros y WAF a fondo]] · [[03 - Detección y telemetría de SQL injection]] · [[04 - Arsenal de herramientas para SQL injection]].
>
> Los otros dos procedimientos del área: el descubrimiento y la explotación con salida visible, en [[10 - Playbook de SQL Injection]]; la extracción a ciegas completa, en [[15 - Playbook de Blind SQL Injection]].
