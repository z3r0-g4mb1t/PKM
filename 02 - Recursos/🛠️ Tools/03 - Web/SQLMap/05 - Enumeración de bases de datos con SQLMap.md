---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Enumeracion
Descripción: "Enumeración dirigida: queries.xml, --audit, búsqueda de columnas jugosas, brute force de tablas cuando INFORMATION_SCHEMA está cerrado y volcado con criterio legal"
Fecha de actualización: 2026-12-14
Nota previa: "[[04 - El motor de detección de SQLMap]]"
Nota siguiente: "[[06 - Bypass de protecciones web con SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

Confirmada la inyección, sqlmap automatiza la parte que [[06 - Enumeración de la base de datos|a mano es tediosa]]. El mecanismo es el mismo de siempre: <mark style="background: #ADCCFFA6;">`data/xml/queries.xml` mapea cada operación lógica ("dame las tablas") a la consulta concreta de cada uno de los 31 motores soportados</mark>, y sqlmap elige la variante *inband* (resultado en la respuesta) si hay UNION o error-based disponible, o la *inferencial* (bit a bit) si solo hay canal ciego.

Eso explica la diferencia de coste que se nota en la práctica: listar 40 tablas es instantáneo por UNION y puede llevar media hora a ciegas.

# Reconocimiento del contexto

```shell-session
$ sqlmap -r req.txt --banner --current-user --current-db --is-dba --hostname --batch
current user:    'app_ro@10.0.%'
current database:    'shopdb'
current user is DBA:    False
```

| Switch | Obtiene |
| - | - |
| `--banner` | Versión exacta del DBMS |
| `--current-user` / `--current-db` | Usuario y base en uso |
| `--is-dba` | Si el usuario es administrador del motor |
| `--hostname` | Hostname del servidor de BD (útil para saber si está en otra máquina) |
| `--users` / `--privileges` / `--roles` | Cuentas del motor y sus permisos |
| `--statements` | Consultas que se están ejecutando ahora mismo en el DBMS |

> [!warning]+
> <mark style="background: #FFB8EBA6;">El `root` de la base de datos **no** es el `root` del sistema</mark>: significa privilegio máximo *dentro* del motor y nada más. En despliegues modernos (contenedor, RDS, Cloud SQL) ese usuario suele no tener ni sistema de ficheros ni ejecución de comandos, lo que tumba toda la [[09 - Explotación del sistema operativo con SQLMap|fase de SO]]. Y al revés: `--is-dba: False` no cierra la puerta — un usuario sin DBA puede tener `FILE` o pertenecer a un rol con permisos sorprendentes, que es justo lo que destapa `--privileges`.

## `--audit`: la foto de seguridad del motor

Opción reciente y poco conocida. En lugar de enumerar datos, <mark style="background: #FF5582A6;">audita la **configuración de seguridad y las capacidades de la sesión**</mark>: qué flags peligrosos están activos, qué rutas de ejecución existen, qué puede hacer realmente el usuario actual.

```shell-session
$ sqlmap -r req.txt --audit --batch
[INFO] fetching security configuration and session capabilities
```

Su valor es doble: en ofensiva te dice de un vistazo si merece la pena intentar lectura de ficheros o RCE (en vez de probar a ciegas y generar ruido); en el informe, convierte "hay una SQLi" en "hay una SQLi sobre un motor con `secure_file_priv` vacío y un usuario con `FILE`", que es lo que justifica una severidad alta. Internamente no sondea *gadgets* de toma de control, solo rutas de ejecución ya conocidas (`_auditCanExecute()` en `plugins/generic/audit.py`), así que es una comprobación relativamente limpia.

# Estructura y búsqueda dirigida

```shell-session
$ sqlmap -r req.txt --dbs                      # bases de datos
$ sqlmap -r req.txt -D shopdb --tables         # tablas de una base
$ sqlmap -r req.txt -D shopdb -T users --columns
$ sqlmap -r req.txt --schema --exclude-sysdbs  # estructura completa, sin bases del sistema
```

Pero el movimiento profesional no es recorrer el esquema: es **buscar**.

```shell-session
$ sqlmap -r req.txt --search -C pass,passwd,password,hash,token,secret,api_key
$ sqlmap -r req.txt --search -T user,admin,account,credential,session
$ sqlmap -r req.txt --search -D '%prod%'
```

<mark style="background: #8000E1A6;">`--search -C` es el atajo que convierte una enumeración de horas en minutos</mark>: localiza las columnas interesantes en cualquier base y tabla sin volcar nada. Combinado con `--count`, decides qué tabla merece el volcado antes de gastar una sola petición en datos:

```shell-session
$ sqlmap -r req.txt -D shopdb --count -T users,orders,payment_tokens
```

# Cuando `INFORMATION_SCHEMA` está cerrado

Caso real y frecuente: MySQL < 5.0, cuentas sin permiso sobre el catálogo, o un motor donde la vista de metadatos está restringida. sqlmap tiene un plan B **por fuerza bruta de nombres**:

| Opción | Diccionario | Entradas |
| - | - | - |
| `--common-tables` | `data/txt/common-tables.txt` | 3.431 nombres de tabla |
| `--common-columns` | `data/txt/common-columns.txt` | 2.890 nombres de columna |
| `--common-files` | `data/txt/common-files.txt` | rutas de ficheros frecuentes |

No enumera: **comprueba existencia** nombre a nombre (`SELECT 1 FROM users` → ¿error o no?). Es ruidoso y lento, pero es la única salida cuando no hay catálogo, y resuelve cajas donde el escaneo "normal" se queda en blanco.

# Volcado con control

```shell-session
$ sqlmap -r req.txt -D shopdb -T users -C id,email,password --where "role='admin'" --dump
$ sqlmap -r req.txt -D shopdb -T users --start=1 --stop=5 --dump
```

| Opción | Efecto |
| - | - |
| `-C col1,col2` | Solo esas columnas |
| `--start=N --stop=M` | Solo ese rango de filas |
| `--where="cond"` | Solo filas que cumplen la condición (se inyecta en el `WHERE` del volcado) |
| `--dump-format` | `CSV` (por defecto), `HTML`, `SQLITE` o **`JSONL`** |
| `--binary-fields="digest"` | Trata esos campos como binarios y los extrae en hex, evitando corrupción |
| `--no-truncate` | No recorta las entradas largas en consola |
| `--repair` | Re-extrae las entradas que quedaron con el marcador de carácter desconocido |

> [!danger]+
> <mark style="background: #FF5582A6;">`--dump-all` es casi siempre un error profesional</mark>, no una opción agresiva. Exfiltra datos personales de terceros (RGPD), tarda horas, llena el informe de ruido y en bug bounty suele violar el alcance explícitamente. La demostración de impacto se hace con **la fila mínima**: `--start=1 --stop=1` sobre la tabla sensible, o mejor aún `--count` + el nombre de las columnas. Un informe que dice "pude leer `users.password_hash`, muestro un registro con el email redactado" es más fuerte y más limpio que uno con 80.000 filas adjuntas.
>
> `--repair` y `--binary-fields` existen porque la extracción inferencial corrompe caracteres: si vas a reportar un dato, verifica que lo has leído entero.

# Hashes: identificación y cracking

Al volcar una columna que parece contener hashes, sqlmap ofrece crackearlos. Lo que de verdad aporta no es la velocidad —es malísima comparada con hashcat— sino la **identificación**: `lib/core/enums.py` declara **44 formatos** reconocidos por expresión regular, y la lista está sorprendentemente al día:

- Motores: MySQL (nativo, *old*, `caching_sha2`), MSSQL (2000/2005/2012+), Oracle (10g, 11g, 12c), PostgreSQL (`md5` y **SCRAM-SHA-256**).
- Aplicaciones: WordPress/phpBB (`$P$`), <mark style="background: #FFB86CA6;">WordPress bcrypt (`$wp$2y$`, el formato nuevo desde WP 6.8)</mark>, Drupal 7 (`$S$`), Joomla, vBulletin, Django (MD5/SHA1/PBKDF2), Werkzeug (PBKDF2 y **scrypt**), ASP.NET Identity.
- Modernos: **bcrypt**, **Argon2** (i/d/id), SHA-256/512 crypt, SSHA/SSHA256/SSHA512 (LDAP).

```shell-session
$ sqlmap -r req.txt -D shopdb -T users -C email,password --dump --batch
[INFO] recognized possible password hashes in column 'password'
do you want to store hashes to a temporary file for eventual further processing with other tools [y/N] y
```

> [!important]+
> <mark style="background: #ADCCFFA6;">Responde siempre `y` a guardar los hashes en fichero y crackea fuera</mark>. El diccionario interno es `data/txt/wordlist.tx_` (ZIP de 5,8 MiB, ~14,2 MiB sin comprimir) sin reglas ni GPU: sirve para contraseñas triviales y poco más. Con el fichero exportado, [[00 - Introducción a Hashcat|hashcat]] con reglas (`-r best64.rule`) o [[John the Ripper.base|John]] hacen en minutos lo que sqlmap no hará nunca. Y si el hash es Argon2 o bcrypt con coste alto, el dato relevante para el informe es precisamente ese: **el hashing es correcto** y el impacto se argumenta por otra vía.
>
> `--crack fichero` funciona además como **modo independiente**: crackea un fichero de hashes sin objetivo ni inyección, útil para reaprovechar el identificador de formatos.

# Consola SQL directa

```shell-session
$ sqlmap -r req.txt --sql-query="SELECT user,host FROM mysql.user"
$ sqlmap -r req.txt --sql-shell
sql-shell> SELECT @@secure_file_priv
$ sqlmap -r req.txt --sql-file=consultas.sql
```

<mark style="background: #FFB8EBA6;">`--sql-shell` es la forma más limpia de trabajar una vez confirmada la inyección</mark>: ejecutas la consulta que tú decides, con el coste exacto que decides, en lugar de dejar que la enumeración automática recorra cosas que no te interesan. Para los ataques específicos de un motor ([[10 - MSSQL ejecución de comandos con xp_cmdshell|`xp_cmdshell`]], `COPY FROM PROGRAM`) es casi siempre preferible a los switches de alto nivel.

> [!warning]+
> `--all --batch` existe y es una trampa. Lanza **toda** la enumeración: horas de peticiones, montañas de salida y el trabajo de encontrar lo relevante hecho a mano igualmente. La secuencia profesional es dirigida: `--banner --current-db --is-dba` → `--search -C pass` → `--count` → `--dump` acotado.

Cuando un WAF se interpone entre el payload y el motor, toca la fase de evasión: [[06 - Bypass de protecciones web con SQLMap]].

> [!info]+ Fuentes
> - Formatos de hash reconocidos: `class HASH` en `lib/core/enums.py` (44 entradas). Diccionarios de fuerza bruta: `data/txt/common-tables.txt` y `common-columns.txt`. Formatos de volcado: `class DUMP_FORMAT`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
> - Comportamiento de `--audit`: `plugins/generic/audit.py` (`getAudit()`, `_auditCanExecute()`).
