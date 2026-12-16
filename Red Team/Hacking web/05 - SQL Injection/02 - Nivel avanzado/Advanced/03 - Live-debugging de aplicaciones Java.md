---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "JDWP para ver la consulta real antes de ejecutarse: breakpoints sobre el driver JDBC en lugar de sobre código decompilado, y JDWP expuesto como RCE"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Búsqueda de strings en el código]]"
Nota siguiente: "[[04 - Búsqueda de errores SQL en los logs]]"
Area: "[[SQLi Avanzado.base|SQLi Avanzado]]"
---

La [[02 - Búsqueda de strings en el código|búsqueda estática]] localiza candidatos; el depurador dice **qué cadena llega de verdad al motor** tras los filtros, la normalización y las concatenaciones. Es la fase de [[03 - Local testing - réplica del backend y depuración|local testing]] del whitebox aplicada a Java: con JDWP en lugar del inspector de Node.

# JDWP y el cambio de JDK 9

La JVM soporta depuración remota mediante **JDWP** (*Java Debug Wire Protocol*). Se arranca la aplicación con el agente:

```shell-session
$ java -agentlib:jdwp=transport=dt_socket,server=y,suspend=y,address=*:8000 -jar BlueBird-0.0.1-SNAPSHOT.jar
Listening for transport dt_socket at address: 8000
```

| Parámetro | Efecto |
| - | - |
| `transport=dt_socket` | Transporte por socket TCP (el otro es memoria compartida, solo Windows) |
| `server=y` | La JVM escucha; con `n`, se conecta ella al depurador |
| `suspend=y` | <mark style="background: #FFB8EBA6;">La app espera al depurador antes de arrancar</mark>; con `n` arranca y acepta conexiones luego |
| `address=*:8000` | Escucha en **todas** las interfaces |

> [!important]+
> El `*` no es decorativo. Hasta JDK 8, `address=8000` escuchaba en todas las interfaces; <mark style="background: #FF5582A6;">desde JDK 9, un puerto a secas equivale a `address=localhost:8000` y solo acepta conexiones locales</mark>. Fue un cambio deliberado de seguridad. Para exponerlo hay que escribir `*` explícitamente.
>
> Consecuencia operativa doble: en un objetivo moderno, un `address=8000` en la línea de comandos **no** es un puerto alcanzable desde fuera (hay que tunelizarlo); y un `address=*:8000` en una aplicación de producción es una decisión consciente de alguien, y un hallazgo crítico.

Como el puerto suele estar en `localhost`, se reenvía por SSH ([[02 - Local y dynamic port forwarding con SSH|local port forwarding]]):

```shell-session
$ ssh -L 8000:127.0.0.1:8000 student@10.10.10.x
```

# Conectar

```json
{
  "type": "java",
  "name": "Remote Debugging",
  "request": "attach",
  "hostName": "127.0.0.1",
  "port": 8000
}
```

- **VS Code**: *Extension Pack for Java*, abrir `BOOT-INF/classes`, añadir los JAR de `BOOT-INF/lib` como *Referenced Libraries* (resuelve los imports) y un `launch.json` de tipo `attach`.
- **IntelliJ / Eclipse**: *Remote JVM Debug* / *Remote Java Application*, Socket Attach a `localhost:8000`.
- **Sin IDE**: `jdb` viene con el JDK y basta para lo esencial.

```shell-session
$ jdb -attach 127.0.0.1:8000
> stop in org.postgresql.jdbc.PgStatement.executeQuery
> cont
> where          # pila de llamadas: te dice qué controlador generó esta query
> print sql      # el valor de la variable en el frame actual
> locals
```

# La técnica que de verdad funciona: breakpoints sobre el driver

> [!warning]+
> El breakpoint por línea sobre **código decompilado** es poco fiable: la tabla de números de línea del bytecode se refiere al fuente original, no al que acaba de generar el decompilador, así que el punto de parada cae en un sitio parecido pero no igual. En un método con varias consultas, eso significa parar donde no es.

La solución no es afinar la línea sino **cambiar de objetivo**: en lugar de poner el breakpoint donde crees que se construye la consulta, ponlo donde se **ejecuta**, dentro del driver JDBC. <mark style="background: #8000E1A6;">Ese punto no depende del decompilador en absoluto, porque es un método de una librería con nombres estables</mark>.

Qué clase exactamente depende del driver, que está en `BOOT-INF/lib`:

| Motor | Clase del driver sobre la que poner el breakpoint |
| - | - |
| PostgreSQL | `org.postgresql.jdbc.PgStatement.executeQuery` / `PgPreparedStatement` |
| MySQL | `com.mysql.cj.jdbc.StatementImpl.executeQuery` / `ClientPreparedStatement` |
| MSSQL | `com.microsoft.sqlserver.jdbc.SQLServerStatement.executeQuery` |

<mark style="background: #FFB86CA6;">Un solo breakpoint ahí captura **todas** las consultas de la aplicación, vengan de donde vengan</mark>: JdbcTemplate, Hibernate, MyBatis o JDBC a pelo. Con `where` obtienes la pila y sabes qué controlador la originó — es decir, descubres el mapa de consultas de la aplicación sin haber leído el código.

Y distingue lo que ningún análisis estático distingue bien: si el breakpoint para en `PgStatement` (no en `PgPreparedStatement`), la consulta **no está parametrizada**, sea cual sea el aspecto del código.

# Estrategia de breakpoints

- **Breakpoints condicionales**: solo cuando `u.contains("'")`. Imprescindible en una app con tráfico, o te detienes en cada visita.
- **Evaluate expression**: probar payloads contra el `Matcher` del filtro en vivo, sin recompilar ni reenviar peticiones. <mark style="background: #ADCCFFA6;">Es la forma más rápida de construir un bypass de filtro: iteras contra la validación real en segundos</mark>.
- **Panel de variables**: seguir la transformación paso a paso (`u` → `u2` → la condición del regex) y detectar saneamientos que el código decompilado no deja ver.
- **Watchpoints** (`watch` en jdb, *field breakpoint* en el IDE): parar cuando **cambia un campo**, útil cuando la entrada se guarda en un objeto antes de llegar a la consulta — el camino de las inyecciones de [[07 - SQL Injection de segundo orden|segundo orden]].

# Cuando no puedes relanzar la aplicación

El supuesto de esta nota —que controlas el arranque de la JVM— se cumple en un laboratorio y rara vez en un engagement. Alternativas por orden de intrusividad:

1. **Buscar un JDWP ya abierto.** Es más frecuente de lo que parece en entornos de preproducción. Se identifica por el saludo del protocolo:
   ```shell-session
   $ nmap -p 8000,5005,8787 --script=+java-jdwp-info 10.10.10.0/24
   $ printf 'JDWP-Handshake' | nc 10.10.10.5 8000 | head -c 14
   JDWP-Handshake
   ```
2. **Logging desde la configuración de la aplicación**, sin depurador y sin reiniciar con flags nuevos: ver [[04 - Búsqueda de errores SQL en los logs]].
3. **`-javaagent` propio** con Byte Buddy o ASM para instrumentar `java.sql.Statement` y volcar cada consulta a un fichero. Requiere reiniciar igualmente, pero es no interactivo y sirve para una sesión larga desatendida.

> [!danger]+
> <mark style="background: #FF5582A6;">Un puerto JDWP accesible es ejecución de código remota, sin autenticación de ningún tipo</mark>. El protocolo permite invocar métodos arbitrarios en la JVM por diseño — no es un fallo de implementación, es lo que hace un depurador. Metasploit lo automatiza (`exploit/multi/misc/java_jdwp_debugger`), pero basta el propio `jdb`:
> ```shell-session
> > stop in com.bmdyy.bluebird.controller.IndexController.index
> > cont
> > print java.lang.Runtime.getRuntime().exec("id")
> ```
> Encontrar `address=*:8000` alcanzable en un pentest es un hallazgo crítico por sí solo, e independiente de la SQLi que fuiste a buscar. Los puertos habituales por convención: **8000** (el ejemplo de Oracle), **5005** (IntelliJ y Maven), **8787** (WildFly/JBoss).

La tercera vía para ver las consultas reales, sin IDE y sin tocar el arranque, son los logs: [[04 - Búsqueda de errores SQL en los logs]].

> [!info]+ Fuentes
> - [Oracle — JPDA Connection and Invocation](https://docs.oracle.com/en/java/javase/17/docs/specs/jpda/conninv.html) para los parámetros `transport`, `server`, `suspend` y `address`.
> - Cambio de JDK 9 que restringe `address=<puerto>` a conexiones locales, y `*` para revertirlo: [JDK-8175050](https://bugs.openjdk.org/browse/JDK-8175050) y el hilo [*Remote debugging should print warning when binding to external address*](https://mail.openjdk.org/pipermail/discuss/2025-January/006502.html) (OpenJDK), que cita la exposición externa como *"big security risk because it allows remote code execution"*.
> - [Rapid7 — Java JDWP Remote Code Execution](https://www.rapid7.com/db/modules/exploit/multi/misc/java_jdwp_debugger/).
> - [Oracle — jdb](https://docs.oracle.com/en/java/javase/17/docs/specs/man/jdb.html) para `stop in`, `where`, `print` y `watch`.
> - Consultado 2026-12-14.
