---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
  - Pentesting/Post-Explotacion
Descripción: "Los tres modos de ataque con sus comandos del modo scripting, cómo calibrar el baseline para que el oráculo no mienta y qué hace cada opción del menú de base de datos"
Fecha de actualización: 2026-12-17
Nota previa: "[[00 - Introducción a NoSQLMap]]"
Nota siguiente: "[[02 - NoSQLMap frente al trabajo manual - criterio de elección]]"
Area: "[[NoSQLMap.base|NoSQLMap]]"
---

NoSQLMap tiene tres modos y cada uno sirve para una fase distinta del test. Confundirlos es el error de uso más común: el modo web busca inyección en la aplicación, el modo de base de datos asume que **ya** tienes acceso al puerto 27017, y el escáner solo busca instancias abiertas en un rango.

| `--attack` | Modo | Fase | Requiere |
| - | - | - | - |
| `1` | NoSQL DB Access Attacks | Post-explotación | Acceso al puerto de la BD |
| `2` | NoSQL Web App attacks | Detección de inyección | URL con parámetros |
| `3` | Scan for Anonymous Access | Reconocimiento | Un rango o lista de IPs |

# Modo 2 · Ataques web

El flujo interactivo arranca comprobando que la aplicación responde y **midiendo la línea base**:

```text
Checking to see if site at target:8080/acct.php?acctid=test is up...
App is up! Got response length of 312 and response time of 0.21 seconds.  Starting injection test.
Baseline test-Enter random string size: 4
Using k3Jx for injection testing.
Checking random injected parameter HTTP response size using /acct.php?acctid=k3Jx...
Got response length of 287.
Random value variance: 25
```

<mark style="background: #FF5582A6;">Esa calibración es la parte más importante de toda la herramienta</mark> y es exactamente el mismo procedimiento que se hace a mano en la [[02 - Detección de NoSQL injection|fase de detección]]: medir la respuesta de un valor válido, medir la de un valor aleatorio que no existe, y quedarse con la diferencia como oráculo. Si NoSQLMap dice `No change in response size injecting a random parameter`, el endpoint **no sirve como oráculo de tamaño** y todos los resultados posteriores son ruido.

La cadena aleatoria se controla con dos parámetros, y elegirlos mal rompe la detección:

| Opción | Valores | Cuándo |
| - | - | - |
| `--injectSize` | Longitud de la cadena aleatoria | 4–8 basta; más largo si el parámetro valida longitud mínima |
| `--injectFormat` | `1` alfanumérico · `2` solo letras · `3` solo números · `4` email | <mark style="background: #FFB86CA6;">**`3` si el parámetro es un ID numérico** y **`4` si es un email**</mark> |

Usar `--injectFormat 1` contra un parámetro que la aplicación valida como entero produce un `400` en la línea base y la herramienta concluye que el sitio está caído. Es la causa número uno de "NoSQLMap no detecta nada".

## El modo scripting

Desde los commits de mantenimiento, todo el menú se puede saltar con flags — es la forma en que la herramienta resulta usable en un test real:

```shell-session
$ docker-compose run --remove-orphans nosqlmap \
    --attack 2 \
    --victim host.docker.internal \
    --webPort 8080 \
    --uri "/acct.php?acctid=test" \
    --httpMethod GET \
    --params 1 \
    --injectSize 4 \
    --injectFormat 2 \
    --doTimeAttack n
```

```shell-session
# POST, con datos y cabeceras (listas separadas por comas: nombre,valor,nombre,valor)
$ docker-compose run nosqlmap \
    --attack 2 --victim target.htb --webPort 443 --https ON \
    --uri "/api/login" --httpMethod POST \
    --postData "email,victima@x.com,password,test" \
    --requestHeaders "Cookie,session=abc123,X-Requested-With,XMLHttpRequest" \
    --params 1 --injectSize 6 --injectFormat 4 --doTimeAttack n --verb ON
```

Detalles que no están documentados y que hay que saber:

- <mark style="background: #ADCCFFA6;">`--params` es el **índice** del parámetro a inyectar</mark> (lista separada por comas para varios), no su nombre. Se cuenta en el orden en que aparecen en la URI o en `--postData`.
- `--postData` y `--requestHeaders` usan listas `nombre,valor,nombre,valor` con comas, **no** `clave=valor&`. Un `&` ahí no funciona.
- `--https ON` es lo que cambia el esquema; el `--webPort` hay que ponerlo igualmente a 443.
- `--verb ON` imprime cada petición y respuesta — imprescindible para entender por qué un test falla.
- <mark style="background: #FFB8EBA6;">`--doTimeAttack y` inyecta bucles de espera en `$where`</mark>. Es un **DoS** contra la CPU del servidor de base de datos: no lanzarlo contra producción sin autorización explícita, y nunca en bug bounty. Déjalo en `n` salvo que la inyección sea completamente ciega.

## Interpretar la salida

La herramienta clasifica cada uno de los [[00 - Introducción a NoSQLMap#Qué prueba de verdad: los ocho tests|ocho tests]] y, al final, ofrece guardar los resultados:

```text
Test 1: PHP/ExpressJS != associative array injection
Injecting /acct.php?acctid[$ne]=k3Jx
Response length: 1842 (variance 1530) -- Possible injection!

Test 3: $where injection (string escape)
No change in response length -- Not injectable
```

> [!important]+ Confirma siempre a mano
> <mark style="background: #8000E1A6;">"Possible injection" de NoSQLMap es una **hipótesis**, no un hallazgo</mark>. Una variación de tamaño puede venir de paginación, de un mensaje de error distinto o de un timestamp en la respuesta. Antes de escribir una línea del informe: reproducir en Burp Repeater, enviar el par booleano (una condición verdadera y una falsa) y comprobar que la diferencia es consistente. Es la misma disciplina que con [[02 - Ghauri frente a SQLMap - criterio de elección|cualquier escáner de inyección]].

# Modo 1 · Ataques a la base de datos

Este modo **no busca inyección**: asume que ya alcanzas el puerto de MongoDB (27017) o CouchDB (5984), con o sin credenciales. Es post-explotación, y el menú que abre es sorprendentemente útil:

```text
1-Get Server Version and Platform
2-Enumerate Databases/Collections/Users
3-Check for GridFS
4-Clone a Database
5-Launch Metasploit Exploit for Mongo < 2.2.4
6-Return to Main Menu
```

| Opción | Qué hace realmente | Valor en 2026 |
| - | - | - |
| 1 · Version/Platform | `buildInfo` del servidor | Útil; equivale a `db.version()` |
| 2 · Enumerate | Bases, colecciones y **usuarios con sus hashes** | <mark style="background: #FFB86CA6;">El más valioso</mark>: vuelca `system.users` |
| 3 · GridFS | Busca el almacén de ficheros de Mongo | Muy útil: GridFS suele guardar adjuntos y documentos |
| 4 · Clone a Database | Copia la base de la víctima **a tu Mongo local** (opción 5 del menú de configuración) | Potente y peligroso: considera el volumen y el alcance autorizado |
| 5 · Metasploit | Exploit para Mongo < 2.2.4 (año 2013) | Prácticamente inútil hoy |

<mark style="background: #FF5582A6;">La opción 2 encadena con un crackeador integrado</mark>: tras volcar los usuarios ofrece ataque de diccionario o fuerza bruta sobre los hashes de MongoDB (`MONGODB-CR`/`SCRAM`). Para un hash moderno, `hashcat` es órdenes de magnitud más rápido; el valor de la opción es que ya tienes el hash en formato listo.

> [!warning]+ "Clone a Database" en un engagement
> Clonar una base de producción a tu máquina es **exfiltración de datos** y casi nunca está dentro del alcance autorizado. Para demostrar el impacto basta con la enumeración (opción 2) y un conteo de documentos: `db.users.countDocuments()`. Un volcado completo convierte un hallazgo técnico en un incidente de protección de datos, tuyo y del cliente.

# Modo 3 · Escaneo de acceso anónimo

El más simple y, en superficies grandes, el más rentable: recorre un rango o una lista de IPs intentando una conexión **sin autenticar** al 27017 (Mongo) o al 5984 (CouchDB).

```shell-session
$ docker-compose run nosqlmap --attack 3 --platform MongoDB --victim 10.10.10.0/24
```

Permite cargar las IPs desde fichero y activar o desactivar el ping previo (desactivarlo es más lento pero no se pierde un host que filtre ICMP). La salida indica la versión del servidor en cada acierto:

```text
Successful default access on 10.10.10.42 (MongoDB Version: 4.4.6).
```

<mark style="background: #8000E1A6;">En la práctica, `nuclei` cubre esto mejor y sobre más motores</mark> (`-tags mongodb,couchdb,elasticsearch,redis`), así que el modo 3 solo tiene sentido si ya tienes NoSQLMap levantado. Lo que no le quita valor al concepto: comprobar si el motor está directamente expuesto antes de fuzzear la aplicación es el paso que más tiempo ahorra de todo el test.

El criterio para decidir cuándo merece la pena lanzarla y cuándo ir directo al trabajo manual: [[02 - NoSQLMap frente al trabajo manual - criterio de elección]].

> [!info]+ Fuentes
> - Código de `nsmweb.py` (calibración, `--injectSize`/`--injectFormat`/`--params`/`--doTimeAttack`), `nsmmongo.py` (menú de BD, `stealDBs`, `passCrack`) y `nsmscan.py` (puertos 27017/5984, carga desde fichero, ping), consultados el 2026-12-17.
> - [README del repositorio](https://github.com/codingo/NoSQLMap) (ejemplos de scripting y descripción de las opciones).
