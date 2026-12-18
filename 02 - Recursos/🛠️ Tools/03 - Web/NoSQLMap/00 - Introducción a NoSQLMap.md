---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "La única herramienta dedicada de NoSQLi que queda: qué cubre de verdad (8 tests contra MongoDB), qué no cubre y por qué Docker es la única instalación sensata"
Fecha de actualización: 2026-12-17
Nota previa:
Nota siguiente: "[[01 - Ataques web y a la base de datos con NoSQLMap]]"
Area: "[[NoSQLMap.base|NoSQLMap]]"
---

<mark style="background: #ADCCFFA6;">[`NoSQLMap`](https://github.com/codingo/NoSQLMap) es una herramienta en Python para auditar y explotar inyección NoSQL y configuraciones por defecto débiles en MongoDB y CouchDB</mark>. La creó [@tcstoolHax0r](https://twitter.com/tcstoolHax0r) y la mantiene [@codingo\_](https://github.com/codingo); el nombre es un homenaje a `sqlmap`, y sus conceptos vienen de la charla ["Abusing NoSQL Databases"](https://www.defcon.org/images/defcon-21/dc-21-presentations/Chow/DEFCON-21-Chow-Abusing-NoSQL-Databases.pdf) de Ming Chow en DEF CON 21.

Es la **única** herramienta dedicada de NoSQLi que sigue recibiendo commits. Eso no la convierte en moderna.

> [!warning]+ El estado real de la herramienta, sin adornos
> - <mark style="background: #FF5582A6;">Sigue siendo **Python 2.6/2.7** a propósito</mark>: los commits de 2026 mantienen explícitamente la compatibilidad con Python 2, que lleva sin soporte desde enero de 2020. No hay rama de Python 3.
> - La última **release etiquetada es la 0.5, de 2016**. Lo que hay en `master` desde entonces son arreglos y el modo scripting, no funcionalidad nueva.
> - El código referencia ataques a "Mongo < 2.4" — una versión de **2013**.
>
> La conclusión operativa: <mark style="background: #8000E1A6;">instálala por Docker y úsala como una **segunda opinión automatizada**, nunca como la herramienta principal de un test de NoSQLi</mark>. Lo que detecta, lo detecta bien; lo que no cubre es casi todo lo interesante de 2026.

# Instalación: Docker y punto

La instalación nativa exige un intérprete de Python 2 con `pymongo`, `httplib2` y Metasploit opcional. En un Kali de 2026 eso es una tarde de dependencias rotas. La imagen del repo resuelve todo:

```shell-session
$ git clone https://github.com/codingo/NoSQLMap.git && cd NoSQLMap
$ docker build -t nosqlmap .

# O con docker-compose, que es lo que usa el modo scripting del README
$ docker-compose build
$ docker-compose run nosqlmap
```

<mark style="background: #FFB8EBA6;">Dentro del contenedor, `host.docker.internal` apunta al host</mark> — es el `--victim` que hay que usar cuando el objetivo corre en tu propia máquina (un laboratorio, un `docker-compose` de la app vulnerable). Para un objetivo externo, la IP o el dominio normales.

La instalación nativa, si de verdad hace falta:

```shell-session
$ sudo ./setup.sh        # Debian/Red Hat: instala dependencias
$ python2 setup.py install
```

# La arquitectura: un menú, no una CLI

A diferencia de `sqlmap`, NoSQLMap se diseñó como un **asistente interactivo**. Al arrancar presenta el menú principal:

```text
1-Set options (do this first)
2-NoSQL DB Access Attacks
3-NoSQL Web App attacks
4-Scan for Anonymous MongoDB Access
x-Exit
```

El flujo obligatorio es **configurar primero** (opción 1) y atacar después. Las opciones que importan:

| Opción | Qué es | Cuándo la necesitas |
| - | - | - |
| 1 · Target host/IP | El servidor web o el servidor Mongo objetivo | Siempre |
| 2 · Web app port | Puerto TCP de la aplicación | Ataques web |
| 3 · URI Path | Ruta **con parámetros**, sin host: `/app/acct.php?acctid=102` | Ataques web |
| 4 · HTTP method | `GET` o `POST` | Ataques web |
| 5 · My local Mongo/Shell IP | Dónde clonar la base de la víctima o abrir Meterpreter | Ataques a la BD |
| 6 · Shell listener port | Puerto del listener de Meterpreter | Ataques a la BD |
| 8 · Load options from saved Burp request | **Parsear una petición guardada desde Burp** | Lo más útil del menú |

<mark style="background: #FFB86CA6;">La opción 8 es la que salva la herramienta en un test real</mark>: capturas la petición en Burp, la guardas a fichero, y NoSQLMap rellena host, puerto, URI, método y parámetros solo. Es la diferencia entre teclear una URI a mano con 12 parámetros y tener la configuración lista en dos segundos. Las opciones 7 y 9 guardan y recargan esa configuración entre sesiones.

# Qué prueba de verdad: los ocho tests

Leyendo `nsmweb.py` —y no la documentación, que no los enumera— los ataques web son exactamente estos ocho, idénticos en el flujo GET y en el POST salvo el orden:

| # | Test | Payload conceptual |
| - | - | - |
| 1 | PHP/Express `!=` associative array | `param[$ne]=<valor>` |
| 2 | PHP/Express `>` undefined | `param[$gt]=` |
| 3 | `$where` injection (string escape), todos los registros | `' \|\| 1==1//` |
| 4 | `$where` injection (integer escape), todos los registros | ` \|\| 1==1//` sin comilla |
| 5 | `$where` string escape, **un solo** registro | `' \|\| 1==1%00` acotado |
| 6 | `$where` integer escape, un solo registro | ídem sin comilla |
| 7 | `this !=` injection (string escape) | `'; return this.a != '` |
| 8 | `this !=` injection (integer escape) | ídem numérico |

Y, opcionalmente, una batería **time-based** (`--doTimeAttack y`) que inyecta bucles de espera en `$where`.

> [!important]+ Lo que NO cubre — y es la mitad del tema
> Comparando esa lista con el sub-tema de [[01 - Introducción a la NoSQL injection|NoSQLi]], falta:
> - <mark style="background: #FF5582A6;">**Inyección en el aggregation pipeline**</mark> (`$lookup`, `$unionWith`, `$merge`) — la clase de mayor severidad, descubierta mucho después de que la herramienta dejara de evolucionar.
> - **Cuerpos JSON con operadores**: solo prueba la notación `param[$ne]` de form-encoded. Una API que recibe `{"email":{"$ne":null}}` no la detecta.
> - **Mongoose** y los CVE de `populate({match})`.
> - **Extracción ciega con `$regex`** y búsqueda binaria — no hay un equivalente a la extracción de `sqlmap`.
> - **Cualquier motor que no sea MongoDB o CouchDB**: ni Redis, ni Elasticsearch, ni Firebase, ni Cypher.
> - **Evasión**: nada de cambio de formato, `\u0024` ni anidamiento.

El `--platform` admite `MongoDB` (por defecto) y `CouchDB`; el resto de motores que el README menciona como "planeados" siguen sin implementarse diez años después.

# El laboratorio incluido

Un detalle que casi nadie usa y que es lo mejor del repo: trae una **aplicación vulnerable** para practicar, con tres endpoints que cubren inyección de array asociativo y dos variantes de `$where`.

```shell-session
$ cd vuln_apps
$ docker-compose build && docker-compose up
# → https://127.0.0.1:8080/index.html
#   /acct.php?acctid=test        → array asociativo
#   /userdata.php?usersearch=…   → JavaScript injection
#   /orderdata.php?…             → JavaScript injection
```

<mark style="background: #8000E1A6;">Es el entorno ideal para calibrar un script propio</mark>: tienes la aplicación vulnerable, sabes exactamente qué sink tiene cada endpoint, y puedes contrastar tu oráculo contra el resultado de la herramienta.

El uso concreto de cada modo de ataque, con los comandos del modo scripting: [[01 - Ataques web y a la base de datos con NoSQLMap]].

> [!info]+ Fuentes
> - [README del repositorio](https://github.com/codingo/NoSQLMap) (menú, opciones, scripting, `vuln_apps`) y el código de `nsmweb.py` (los ocho tests y `--doTimeAttack`), consultados el 2026-12-17.
> - Estado de mantenimiento verificado contra la API de GitHub: `pushed_at` de 2026-10-13, `releases/latest` = 0.5 (2016).
> - [Ming Chow — *Abusing NoSQL Databases*, DEF CON 21](https://www.defcon.org/images/defcon-21/dc-21-presentations/Chow/DEFCON-21-Chow-Abusing-NoSQL-Databases.pdf)
