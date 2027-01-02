---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Enumeracion
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "El estado real del tooling de NoSQLi en 2026 (ninguna herramienta dedicada viva) y el flujo que sí funciona: ffuf para detectar, Burp para confirmar, script propio para explotar"
Fecha de actualización: 2026-12-17
Nota previa: "[[14 - Evasión de filtros y WAF en NoSQL]]"
Nota siguiente: "[[16 - Detección y telemetría de NoSQLi]]"
Area: "[[NoSQL Injection.base|NoSQL Injection]]"
---

Antes del catálogo, el dato que cambia cómo se trabaja: <mark style="background: #FF5582A6;">en 2026 **no existe una herramienta dedicada de NoSQLi mantenida**</mark>. No hay un `sqlmap` para MongoDB. Todo lo que aparece en las guías está abandonado, y presentarlo como opción viva es el error más repetido del material formativo.

| Herramienta | Último cambio real | Estado |
| - | - | - |
| [`NoSQLMap`](https://github.com/codingo/NoSQLMap) | Commits en feb-2026, release 0.5 de **2016** | Vivo pero **Python 2.7** a propósito; solo usable vía Docker |
| [`nosqli`](https://github.com/Charlie-belmer/nosqli) (Go) | Último push **oct-2021**, v0.5.4 | <mark style="background: #FF5582A6;">Abandonado</mark> — se cita como "el reemplazo moderno" y no lo es |
| BApp **NoSQLi Scanner** | Actualizada **feb-2021** | Abandonada, y además **solo Burp Professional** |
| `nosqlmap-ng`, forks varios | — | Sin tracción ni mantenimiento |

<mark style="background: #8000E1A6;">Conclusión operativa: la detección se hace con fuzzers genéricos y la explotación con script propio</mark>. No es una carencia del PKM, es el estado del arte — y por eso las notas [[05 - Extracción de datos ciega y automatización|05]], [[06 - Inyección en el aggregation pipeline|06]] y [[07 - Server-Side JavaScript Injection|07]] traen el código en vez de un comando.

# 1 · Detección: `ffuf` sobre cuerpos JSON

`ffuf` es el caballo de batalla porque permite poner el marcador **donde va el valor**, incluido el caso en que el payload es un objeto y no una cadena.

```shell-session
$ ffuf -u https://target.htb/api/login -X POST \
    -H 'Content-Type: application/json' \
    -d '{"email":FUZZ,"password":"x"}' \
    -w /usr/share/seclists/Fuzzing/Databases/NoSQL.txt \
    -mc all -fs 312 -t 10
```

Tres detalles que hacen que funcione:

- <mark style="background: #ADCCFFA6;">`FUZZ` va **sin comillas**</mark> en el cuerpo. Así el payload puede ser `{"$ne":null}` (un objeto) y no la cadena `"{\"$ne\":null}"`. Con comillas, todos los payloads se envían como texto literal y no inyectas nada — es el fallo más común al fuzzear NoSQLi.
- `-mc all -fs 312` invierte la lógica: en vez de filtrar por código, se aceptan todos y se **descarta el tamaño de la respuesta de fallo** (los 312 bytes que medimos en la [[02 - Detección de NoSQL injection#Medir bien la diferencia|fase de detección]]). Lo que sobrevive al filtro es el payload que cambió algo.
- `-t 10` en vez del valor por defecto (40): un login con 40 hilos dispara cualquier *rate limit* y te saca de la ventana de prueba.

## Barrer campo × operador

Cuando no sabes qué campo es inyectable, `clusterbomb` prueba todas las combinaciones de parámetro y operador:

```shell-session
$ printf 'email\nusername\nuser\nlogin\nid\ntoken\n' > params.txt
$ printf '$ne\n$gt\n$gte\n$lt\n$regex\n$exists\n$type\n$nin\n$not\n' > ops.txt

$ ffuf -u https://target.htb/api/login -X POST \
    -H 'Content-Type: application/json' \
    -d '{"W1":{"W2":""},"password":{"$gt":""}}' \
    -w params.txt:W1 -w ops.txt:W2 -mode clusterbomb \
    -mc all -fs 312 -t 10 -o nosqli.json -of json
```

Y la variante form-encoded, que hay que lanzar **siempre** en paralelo porque [[01 - Introducción a la NoSQL injection#Qué framework te regala el objeto: el dato que casi nadie explica|el framework puede aceptar un formato y no el otro]]:

```shell-session
$ ffuf -u https://target.htb/login -X POST \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    -d 'email[W2]=&password[$gt]=' \
    -w ops.txt:W2 -mc all -fs 312
```

## Wordlists

| Lista | Para qué |
| - | - |
| `seclists/Fuzzing/Databases/NoSQL.txt` | Payloads de operadores, el punto de partida |
| `seclists/Discovery/Web-Content/api/api-endpoints.txt` | Encontrar el endpoint de agregación/informes |
| `seclists/Discovery/DNS/...` + nombres de colección propios (`users`, `sessions`, `tokens`, `orders`) | El [[06 - Inyección en el aggregation pipeline#Enumerar colecciones\|oráculo de `$unionWith`]] |

# 2 · Confirmación: Burp

El escáner no sustituye a Repeater aquí, porque la decisión importante —qué sink alcanza tu entrada— la toma una persona mirando la respuesta.

| Pieza | Uso concreto |
| - | - |
| **Repeater** | La matriz de sondas de la [[02 - Detección de NoSQL injection\|nota 02]]: enviar el par booleano, cambiar `Content-Type`, probar el escape `\u0024`. Insustituible |
| **Intruder** (*sniper*) | Recorrer el charset posición a posición en una extracción ciega corta, sin escribir código. Para volcados largos, el script gana |
| **Param Miner** | Descubrir parámetros ocultos que acaban en el filtro (`sort`, `select`, `filter`, `populate`) — justo los que [[08 - NoSQLi en Mongoose y el stack Node\|Mongoose]] expone |
| **Logger++** | Filtrar todo el tráfico por `$` para ver qué operadores usa el propio front-end: te dice si hay un `aggregate()` detrás |
| **BApp NoSQLi Scanner** | Barrido automático. Pro-only y sin mantenimiento desde 2021: úsala como red de seguridad, nunca como fuente de verdad |

<mark style="background: #FFB86CA6;">El truco con Logger++ es el más infravalorado</mark>: filtrar el tráfico legítimo de la aplicación por `$match`, `$group` o `$lookup` identifica en segundos los endpoints que pasan pipelines, que son los de mayor severidad.

# 3 · Barrido a escala: `nuclei`

Para superficies grandes, `nuclei` cubre lo que es configuración más que inyección — y ahí sí tiene plantillas mantenidas:

```shell-session
# MongoDB/Elasticsearch/CouchDB/Redis expuestos y sin autenticación
$ nuclei -l hosts.txt -tags mongodb,elasticsearch,couchdb,redis -silent

# Configuraciones de Firebase y RTDB abierta
$ nuclei -l hosts.txt -t http/exposures/configs/ -tags firebase -silent

# Comprobar el atajo .json de Firebase sobre una lista
$ cat rtdb.txt | httpx -path '/.json' -mc 200 -silent
```

Esto no detecta una inyección de operadores, pero encuentra el Elasticsearch abierto y el Firebase con reglas laxas — que en bug bounty pagan más y cuestan menos.

# 4 · Explotación: el script

La exfiltración real casi siempre termina en código propio. El esqueleto está en [[05 - Extracción de datos ciega y automatización#El script|la nota 05]] (búsqueda binaria con `$regex` y clases de carácter) y su variante SSJI en [[07 - Server-Side JavaScript Injection#Búsqueda binaria con `charCodeAt()`|la 07]].

> [!important]+ La herramienta detecta; el script explota
> Un escáner confirma que hay inyección y a veces qué operador cuela, pero <mark style="background: #8000E1A6;">no sabe calibrar tu oráculo, no sabe que el charset es hexadecimal y no implementa búsqueda binaria</mark>. Esa diferencia es de dos órdenes de magnitud en peticiones. Como en el resto del PKM: la automatización acelera la detección, el conocimiento manual cierra la explotación.

# 5 · Post-explotación: acceso directo al motor

Si la cadena llega hasta credenciales de la base o un puerto accesible:

```shell-session
# MongoDB
$ mongosh "mongodb://user:pass@target:27017/?authSource=admin"
> db.getMongo().getDBNames().forEach(d => print(d))
> db.users.findOne()                 // el esquema real
> db.adminCommand({getParameter: '*'})

# Elasticsearch
$ curl -s 'http://target:9200/_cat/indices?v'
$ curl -s 'http://target:9200/_mapping?pretty'

# Redis — nunca KEYS *
$ redis-cli -h target --scan --pattern 'session:*' | head
$ redis-cli -h target ACL WHOAMI

# CouchDB
$ curl -s http://target:5984/_all_dbs
```

Y para una revisión visual de una base MongoDB, `mongo-express` o MongoDB Compass apuntando a la URI son más rápidos que recorrer colecciones a mano — útil sobre todo al documentar el alcance de la exposición para el informe.

# El flujo de referencia

```text
Fingerprint del motor (errores, puertos, stack)      → nota 02
   ↓
nuclei / httpx (¿el motor está expuesto y abierto?)  → atajo: fin del test
   ↓
ffuf campo × operador, JSON y form-encoded           → detección
   ↓
Burp Repeater: ¿qué sink? ¿find / $where / aggregate?
   ├── find()      → operadores, extracción ciega (script)
   ├── $where      → SSJI, charCodeAt + binaria (script)
   └── aggregate() → $lookup / $unionWith / $merge   ← máxima severidad
   ↓
¿Bloqueado? → nota 14: formato, \u0024, anidamiento, cambiar de sink
   ↓
Post-explotación: mongosh / redis-cli / curl a la API
```

<mark style="background: #FF5582A6;">El segundo paso es el que más tiempo ahorra</mark>: comprobar si el motor está directamente expuesto antes de empezar a fuzzear la aplicación. Es un `nuclei` de dos minutos que a veces cierra el test entero con un hallazgo mejor que cualquier inyección.

El flujo de referencia de arriba es la versión corta; el procedimiento completo, con los criterios de decisión de cada rama y el criterio de abandono, está en [[18 - Playbook de NoSQL injection]].

El tutorial a fondo de la única herramienta dedicada que queda, con su instalación por Docker y qué detecta de verdad, está en [[00 - Introducción a NoSQLMap|NoSQLMap]] (`02 - Recursos/🛠️ Tools`).

> [!info]+ Fuentes
> - Estado de mantenimiento verificado contra la API de GitHub (`pushed_at` y `releases/latest`) el 2026-12-17.
> - [ffuf — wiki de uso](https://github.com/ffuf/ffuf/wiki) · [SecLists](https://github.com/danielmiessler/SecLists) · [nuclei](https://github.com/projectdiscovery/nuclei)
> - [BApp Store — NoSQLi Scanner](https://portswigger.net/bappstore) · [Param Miner](https://github.com/PortSwigger/param-miner) · [Logger++](https://github.com/nccgroup/LoggerPlusPlus)
