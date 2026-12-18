---
tags:
  - Web/Red-Team
  - NoSQLi
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Matriz de decisión por tipo de objetivo: los cuatro escenarios donde NoSQLMap aporta y los seis donde hay que ir directo a ffuf, Burp y script propio"
Fecha de actualización: 2026-12-17
Nota previa: "[[01 - Ataques web y a la base de datos con NoSQLMap]]"
Nota siguiente:
Area: "[[NoSQLMap.base|NoSQLMap]]"
---

"Para NoSQLi usa NoSQLMap" es un consejo que cuesta tiempo, porque la herramienta cubre un subconjunto estrecho del tema y la mayoría de objetivos de 2026 caen fuera. Esta nota da el criterio por **síntoma observable del objetivo**, no por intuición.

# La matriz de decisión

| Objetivo | Herramienta | Por qué |
| - | - | - |
| App PHP/Express con parámetros en **query string** | ✅ **NoSQLMap** | Es exactamente su caso de diseño: notación `param[$ne]` en GET |
| Formulario clásico `x-www-form-urlencoded` | ✅ **NoSQLMap** (`--postData`) | Cubierto por los mismos ocho tests |
| Puerto 27017/5984 accesible, credenciales o anónimo | ✅ **NoSQLMap** (`--attack 1`) | El único con enumeración + GridFS + clonado en un sitio |
| Barrido de un rango buscando Mongo abierto | ⚖️ NoSQLMap `--attack 3` o **`nuclei`** | `nuclei` cubre más motores; NoSQLMap vale si ya está levantado |
| **API JSON** (`Content-Type: application/json`) | ❌ → **ffuf + Burp** | <mark style="background: #FF5582A6;">NoSQLMap solo prueba la notación de corchetes; no inyecta operadores en un cuerpo JSON</mark> |
| Endpoint de **informes/agregación** | ❌ → **manual** | Cero cobertura de [[06 - Inyección en el aggregation pipeline\|pipeline]], la clase de mayor severidad |
| Backend **Mongoose** | ❌ → **manual** | Ni `populate({match})` ni los CVE de 2024/2025 |
| **Extracción** de datos carácter a carácter | ❌ → **script propio** | No implementa `$regex` ni búsqueda binaria; no hay equivalente al volcado de `sqlmap` |
| Hay **WAF** o sanitizador de por medio | ❌ → **manual** | Ninguna [[14 - Evasión de filtros y WAF en NoSQL\|evasión]]: ni formato, ni `\u0024`, ni anidamiento |
| Motor que **no** es Mongo ni CouchDB | ❌ → **manual / nuclei** | Redis, Elasticsearch, Firebase, Cypher: sin soporte |

<mark style="background: #8000E1A6;">Resumido: NoSQLMap es una herramienta de **2013 para aplicaciones de 2013**</mark>. Contra una app PHP con `?id=` funciona bien; contra una SPA que habla JSON con un backend Mongoose, no detecta nada aunque la inyección exista.

# Los síntomas que dicen "cambia de herramienta"

| Síntoma | Lectura |
| - | - |
| `App is up!` pero sin longitud ni tiempo de respuesta | No consiguió línea base → el oráculo de tamaño no existe; pasa a Burp |
| `No change in response size injecting a random parameter` | El endpoint devuelve lo mismo con un valor inexistente → <mark style="background: #FFB86CA6;">no sirve como oráculo</mark>; busca otro endpoint o usa el oráculo de código/tiempo |
| `Looks like the server didn't respond` | Casi siempre `--injectFormat` equivocado (alfanumérico contra un ID numérico), no un servidor caído |
| Todos los tests dan "possible injection" | Variación por paginación o timestamp en la respuesta; falso positivo masivo — confirma a mano |
| El objetivo responde solo a `application/json` | Fuera del alcance de la herramienta; `ffuf` con `FUZZ` sin comillas |

# Lo que no sustituye: el flujo real

```text
1. nuclei / httpx       → ¿el motor está expuesto?     (atajo: a veces cierra el test)
2. ffuf campo × operador → detección, JSON y form       ← nota 15 del sub-tema
3. Burp Repeater         → ¿qué sink? find / $where / aggregate
4. NoSQLMap              → segunda opinión sobre lo que sí cubre
5. Script propio         → extracción                   ← notas 05 y 07
```

<mark style="background: #ADCCFFA6;">El puesto de NoSQLMap en el flujo es el cuarto, no el primero</mark>. Lanzarlo al principio da una sensación falsa de cobertura: si no encuentra nada, lo único que has descartado son ocho payloads contra form-encoded.

# Dónde sí es claramente la mejor opción

Dos escenarios donde ninguna alternativa lo hace mejor:

1. **Post-explotación de un MongoDB accesible.** `--attack 1` opción 2 vuelca bases, colecciones, usuarios y hashes en una sola pasada, y detecta GridFS. A mano son seis comandos de `mongosh` y hay que acordarse de GridFS, que casi siempre se olvida y casi siempre tiene adjuntos interesantes.
2. **Un CTF o una máquina de laboratorio con una app PHP clásica.** Es su hábitat natural; resuelve en treinta segundos lo que a mano cuesta diez minutos de sondas.

En ambos, el valor es el mismo: <mark style="background: #FFB8EBA6;">automatizar lo rutinario para reservar el tiempo a lo que requiere criterio</mark>.

# El laboratorio como uso principal

Para quien está aprendiendo el tema, el mejor uso de NoSQLMap no es atacar con ella: es [[00 - Introducción a NoSQLMap#El laboratorio incluido|su aplicación vulnerable incluida]]. Tienes tres endpoints con sinks conocidos, y puedes contrastar tu script contra el resultado de la herramienta.

```shell-session
$ cd vuln_apps && docker-compose build && docker-compose up
# Lanza la herramienta contra /acct.php y luego reprodúcelo a mano en Burp.
# Si tu oráculo no coincide con el suyo, uno de los dos está mal calibrado.
```

Ese ejercicio —comparar tu detección manual con la automatizada sobre un objetivo cuyo código puedes leer— enseña más del tema que cualquier payload memorizado.

> [!info]+ Fuentes
> - Cobertura y mensajes de salida verificados contra el código de `nsmweb.py` y `nsmmongo.py` del repositorio, consultados el 2026-12-17.
> - Las clases no cubiertas se contrastan con [[01 - Introducción a la NoSQL injection|la taxonomía del sub-tema]], [la investigación de Soroush Dalili sobre aggregation pipelines](https://soroush.me/blog/mongodb-nosql-injection-with-aggregation-pipelines) y los advisories de Mongoose (GHSA-m7xq-9374-9rvx, GHSA-vg7j-7cwx-8wgw).
