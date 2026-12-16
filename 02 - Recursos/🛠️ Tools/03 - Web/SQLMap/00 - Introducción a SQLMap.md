---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "Qué es sqlmap por dentro: motor de detección dirigido por XML, capa de plugins por DBMS y las seis técnicas; más instalación y primer escaneo en 2026"
Fecha de actualización: 2026-12-14
Nota previa:
Nota siguiente: "[[01 - Interpretación de la salida de SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

<mark style="background: #ADCCFFA6;">`sqlmap` es un **motor de inferencia** para bases de datos accesibles a través de una inyección</mark>, no un escáner de vulnerabilidades. La diferencia importa: un escáner te dice *que hay* algo; sqlmap convierte un punto de inyección en un canal de lectura/escritura contra el DBMS, y después monta encima una capa de enumeración, sistema de ficheros y ejecución de comandos. Software libre (GPLv2), escrito en Python, en desarrollo continuo desde 2006 — es la herramienta ofensiva web con el ciclo de vida más largo del sector.

Dominarla *después* de la [[00 - Introducción a SQL Injection|SQLi manual]] no es purismo: su salida, sus preguntas y sus decisiones solo se interpretan si sabes qué está intentando. Y cuando falla —que falla— la única salida es entender qué le falta.

# El modelo mental: tres capas

Casi todo el comportamiento de sqlmap se explica con esta arquitectura, y conocerla convierte las opciones de "trucos sueltos" en palancas sobre una máquina concreta:

```mermaid
flowchart TD
    A["Capa de petición<br/>lib/request/ — construye y envía HTTP,<br/>aplica tamper, compara respuestas"] --> B
    B["Motor de detección<br/>data/xml/payloads/*.xml + boundaries.xml<br/>declarativo, no hardcoded"] --> C
    C["Capa de DBMS<br/>plugins/dbms/ (31 motores) + queries.xml<br/>traduce 'dame las tablas' al dialecto"]
```

- <mark style="background: #ADCCFFA6;">La **detección es declarativa**</mark>: los payloads que prueba viven en seis ficheros XML (`data/xml/payloads/`), no en el código. Por eso se pueden filtrar, auditar y extender sin tocar Python — el detalle está en [[04 - El motor de detección de SQLMap]].
- La **traducción por motor** vive en `data/xml/queries.xml` y en `plugins/dbms/<motor>/`. Cuando pides `--tables`, sqlmap no sabe SQL: busca en ese mapa la consulta correspondiente al DBMS identificado y decide si puede traerla *inband* (en la respuesta) o si tiene que inferirla bit a bit.
- La **capa de petición** es la que aplica `--tamper`, mide tiempos, filtra ruido y decide si una respuesta es `TRUE` o `FALSE`.

> [!important]+
> <mark style="background: #8000E1A6;">Esto explica el reparto de velocidades</mark>: con UNION o error-based el dato llega entero en una respuesta; con boolean o time-based, sqlmap ejecuta el mismo algoritmo de bisección que escribirías a mano ([[05 - Optimización de la extracción|optimización de la extracción]]), una petición por bit. No es que sqlmap sea "lento en blind": es que el canal lo es.

# Las seis técnicas y su peso real

`--technique` acepta las letras `BEUSTQ` (ese es el valor por defecto, las seis). Los recuentos salen de contar las definiciones `<test>` del repositorio en la versión `1.10.12.28`:

| Letra | Técnica | `<test>` definidos | Payload representativo |
| - | - | - | - |
| `B` | Boolean-based blind | 75 | `AND [RANDNUM]=[RANDNUM]` |
| `E` | Error-based | 92 | `AND GTID_SUBSET(@@version,0)` |
| `U` | UNION query | 36 | `UNION ALL SELECT NULL,@@version,NULL` |
| `S` | Stacked queries | 38 | `;SELECT SLEEP(5)--` |
| `T` | Time-based blind | 118 | `AND SLEEP(5)` |
| `Q` | Inline query | 8 | `(SELECT @@version)` |

<mark style="background: #FFB8EBA6;">367 tests en total</mark>, de los cuales el grueso está en time-based y error-based: son las técnicas que más variantes por motor necesitan. La `Q` (inline) es la gran desconocida — inserta la subconsulta *dentro* de la consulta original en lugar de encadenar condiciones, y es la que salva inyecciones en contextos donde no cabe un `AND`.

> [!info]+ Fuente
> Recuentos obtenidos contando `</test>` en `data/xml/payloads/*.xml` del repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) en `VERSION = "1.10.12.28"` (`lib/core/settings.py`), consultado el 2026-12-14. Las técnicas y sus letras se declaran en `lib/core/enums.py` (`PAYLOAD.TECHNIQUE`).

A esto se suma la exfiltración **out-of-band** por DNS (`--dns-domain`), que no es una letra de `--technique` sino un canal alternativo de recuperación — ver [[09 - Exfiltración Out-of-Band por DNS]].

# Cobertura de motores: más de lo que parece

sqlmap trae **31 plugins de DBMS** en `plugins/dbms/`. Los cuatro de siempre (MySQL/MariaDB, PostgreSQL, Microsoft SQL Server, Oracle) cubren la mayoría del pentest web clásico, pero la lista actual delata dónde está el mercado hoy:

- **Analítica y cloud**: `clickhouse`, `snowflake`, `spanner`, `cratedb`, `presto`, `vertica`.
- **Embebidas y Java**: `sqlite`, `h2`, `hsqldb`, `derby`.
- **Legacy empresarial**: `db2`, `informix`, `sybase`, `hana`, `maxdb`, `access`.

<mark style="background: #FF5582A6;">Que exista un plugin de Snowflake o ClickHouse es la señal de que la SQLi moderna ya no vive solo en el `WHERE` de un PHP</mark>, sino en pipelines de datos y backends analíticos donde el dato comprometido vale mucho más.

# Instalación en 2026

> [!warning]+
> La versión de los repos del sistema (`apt install sqlmap`) va **meses por detrás**. Las técnicas nuevas, los tamper nuevos y los módulos non-SQL no están ahí.
>
> ```shell-session
> $ git clone --depth 1 https://github.com/sqlmapproject/sqlmap.git   # recomendado
> $ pipx install sqlmap                                               # aislado, versión publicada
> $ python sqlmap.py --version
> 1.10.12.28#dev
> ```
>
> El sufijo `#dev` o `#stable` lo calcula `lib/core/settings.py`: una versión con cuatro componentes y el último distinto de `0` es `dev`. Clonar `master` significa ir en `dev`, que es lo normal y lo deseable en esta herramienta.

Viene preinstalado en Kali, Parrot y Pwnbox, pero conviene tener el clon propio: es el único modo de leer los XML de payloads, escribir [[07 - Tamper scripts a medida|tampers propios]] y seguir el `master`.

# El primer escaneo

```shell-session
$ sqlmap -u "http://target/vuln.php?id=1" --batch
```

`--batch` responde cada pregunta con el valor por defecto. Sin él, sqlmap es interactivo y se queda esperando — es el motivo nº 1 de "sqlmap se ha colgado" en una automatización.

La secuencia que ejecuta es siempre la misma, y conviene reconocerla porque cada fase tiene su interruptor:

1. **Conectividad y estabilidad** de la respuesta (dos peticiones idénticas → ¿misma salida?).
2. **¿El parámetro es dinámico?** Si cambiar el valor no cambia nada, probablemente no llega al DBMS.
3. **Heurística** (`--skip-heuristics` la desactiva): un valor deliberadamente roto para provocar un error y adivinar el motor.
4. **Detección de WAF** (`--skip-waf` la omite), enviando un payload a un parámetro inexistente.
5. **Detección por técnica**, recorriendo los `<test>` filtrados por `--level`/`--risk`.

```text
[INFO] testing connection to the target URL
[INFO] target URL content is stable
[INFO] GET parameter 'id' appears to be dynamic
[INFO] heuristic (basic) test shows that GET parameter 'id' might be injectable (possible DBMS: 'MySQL')
[INFO] GET parameter 'id' is 'AND boolean-based blind - WHERE or HAVING clause' injectable
[INFO] the back-end DBMS is MySQL
```

<mark style="background: #8000E1A6;">Encontrar varias técnicas a la vez es lo normal y es una ventaja</mark>: sqlmap las guarda todas y luego elige la más barata para cada operación (UNION para volcar, boolean para confirmar, time como último recurso). Leer esa salida con criterio es el tema de [[01 - Interpretación de la salida de SQLMap]].

# Lo que sqlmap ya no es solo

Desde la rama 1.10 el binario incorpora un grupo de opciones **Non-SQL injection** (`--graphql`, `--nosql`, `--ssti`, `--xxe`, `--ldap`, `--xpath`, `--xslt`, `--jwt`, `--odata`, `--sparql`, `--hql`). <mark style="background: #FFB86CA6;">Deja de ser "la herramienta de SQLi" para ser un motor de inyección genérico</mark> con el mismo tratamiento de peticiones, sesión y evasión. Ningún material formativo de los últimos años lo cubre; está en [[11 - Módulos non-SQL de SQLMap]].

> [!danger]+
> El disclaimer legal no es decorativo. <mark style="background: #FFB86CA6;">Lanzar sqlmap contra un objetivo sin autorización escrita es delito</mark>, y en bug bounty, un `--level 5 --risk 3 --crawl` a ciegas puede violar las reglas del programa por volumen, por riesgo de modificar datos (`--risk 3` incluye vectores `OR` que sobre un `UPDATE` afectan a todas las filas) y por tumbar el servicio. La regla de oro: **confirma a mano, acota con `-p`, y sube parámetros solo con motivo**.

> [!info]+ Fuentes
> - Código fuente: [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) — `lib/core/settings.py` (versión), `plugins/dbms/` (motores), `data/xml/payloads/` (tests), `lib/parse/cmdline.py` (grupo *Non-SQL injection*). Consultado 2026-12-14.
> - [Wiki de uso oficial](https://github.com/sqlmapproject/sqlmap/wiki/Usage) para la referencia de opciones.
