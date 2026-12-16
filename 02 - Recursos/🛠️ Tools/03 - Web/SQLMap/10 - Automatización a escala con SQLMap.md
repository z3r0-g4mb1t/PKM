---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Operar sqlmap sobre cientos de objetivos: modo bulk, parseo de logs HAR y Burp, ficheros de configuración, la API REST y la integración en pipelines"
Fecha de actualización: 2026-12-14
Nota previa: "[[09 - Explotación del sistema operativo con SQLMap]]"
Nota siguiente: "[[11 - Módulos non-SQL de SQLMap]]"
Area: "[[SQLMap.base|SQLMap]]"
---

Un objetivo se ataca con `-r` y paciencia. Un programa de bug bounty con 400 subdominios, o un assessment con un inventario de 2.000 endpoints, necesita otra cosa. <mark style="background: #ADCCFFA6;">sqlmap tiene un modo multi-objetivo, un servidor REST y un formato de configuración declarativa</mark> que casi nadie usa y que convierten la herramienta en un componente de pipeline en lugar de un comando interactivo.

# Alimentar sqlmap con muchos objetivos

| Opción | Entrada |
| - | - |
| `-m lista.txt` | Fichero de texto con una URL por línea |
| `-l fichero` | **Log de Burp, WebScarab o HAR** — extrae todas las peticiones y las testea |
| `-g "dork"` | Resultados de un dork de buscador como lista de objetivos |
| `--crawl=2` | Rastrea el sitio desde la URL inicial hasta profundidad 2 |
| `--forms` | Parsea los formularios de la página y testea sus campos |
| `--openapi=spec.json` | Deriva objetivos de una especificación OpenAPI ([[02 - SQLMap sobre peticiones HTTP\|peticiones HTTP]]) |

<mark style="background: #FFB86CA6;">`-l` con un HAR es el flujo más limpio de todos</mark> y casi nadie lo conoce: navegas la aplicación con sesión real en el navegador, exportas el HAR desde el panel Network de las DevTools, y sqlmap testea cada petición que has generado — con sus cookies, cabeceras y cuerpos exactos. Es el equivalente a un crawl autenticado sin configurar autenticación en la herramienta.

```shell-session
$ sqlmap -l navegacion.har --batch --smart --threads 4
$ sqlmap -m objetivos.txt --batch --smart --results-file=resultados.csv
$ sqlmap -u "https://app.example.com/" --crawl=3 --crawl-exclude="logout|delete" --forms --batch
```

Dos acompañantes obligatorios en modo masivo:

- **`--smart`**: solo lanza las pruebas completas en los parámetros donde la heurística dio positivo. En 2.000 endpoints es la diferencia entre horas y días.
- **`--results-file=salida.csv`**: en modo multi-objetivo, consolida los hallazgos en un CSV. Sin él, los resultados quedan dispersos por los directorios de salida de cada host.

- **`--scope="(?i)\.example\.com"`**: filtra por expresión regular qué objetivos del lote se atacan. <mark style="background: #FF5582A6;">Imprescindible en bug bounty</mark>: un HAR o un crawl arrastra peticiones a CDNs, analítica y terceros que están **fuera de alcance**, y atacarlos es una infracción con consecuencias legales. `--scope` es el control técnico que implementa el alcance del programa.

> [!warning]+
> `--crawl` y `-g` son las dos opciones más peligrosas del repertorio en un contexto real. <mark style="background: #FFB86CA6;">Un crawl autenticado puede pulsar enlaces de borrado, cerrar sesión, vaciar un carrito o enviar formularios</mark>. `--crawl-exclude` con un patrón generoso (`logout|signout|delete|remove|cancel|unsubscribe`) no es opcional. Y `-g` ataca objetivos que no has verificado que estén en alcance: en la práctica, no se usa en trabajo profesional.

# Ficheros de configuración: reproducibilidad

```shell-session
$ sqlmap -r req.txt --level=3 --risk=2 --tamper=between --random-agent --save=engagement.conf
$ sqlmap -c engagement.conf
```

`--save` escribe un INI con **todas** las opciones activas; `-c` lo carga. Tiene tres usos que importan:

1. **Reproducibilidad en el informe**: adjuntar el `.conf` documenta exactamente qué se lanzó, sin depender de un comando copiado de un histórico de shell.
2. **Consistencia de equipo**: un perfil por tipo de objetivo (API autenticada, formulario legacy, objetivo con WAF) que todo el equipo usa igual.
3. **Comandos ilegibles**: una invocación con quince opciones es imposible de revisar; un INI versionado en git sí.

El fichero `sqlmap.conf` del repositorio es la plantilla comentada de referencia, con cada opción y su valor por defecto.

> [!info]+
> `-z` abrevia opciones con mnemónicos para la línea de comandos (`-z "flu,bat,ban,tec=EU"` equivale a `--flush-session --batch --banner --technique=EU`). Es cómodo en la terminal y **pésimo** en documentación o scripts: nadie que lea el comando dentro de seis meses va a descifrarlo. Úsalo en vivo, nunca en un `.conf` ni en un pipeline.

# La API REST: `sqlmapapi.py`

El componente más desconocido de todo el proyecto. sqlmap incluye un servidor HTTP que expone la herramienta como servicio, pensado precisamente para orquestación.

```shell-session
$ python sqlmapapi.py -s --username operador --password 'S3cr3t0'
[INFO] Running REST-JSON API server at '127.0.0.1:8775'
```

Por defecto escucha en `127.0.0.1:8775` (`RESTAPI_DEFAULT_ADDRESS`/`PORT`), con el adaptador `wsgiref`, y admite autenticación HTTP Basic con `--username`/`--password`. El flujo completo es de cuatro llamadas:

```shell-session
$ curl -s http://127.0.0.1:8775/task/new
{"success": true, "taskid": "a1b2c3d4e5f6"}

$ curl -s -H "Content-Type: application/json" -X POST \
    -d '{"url":"http://host/vuln.php?id=1","batch":true,"level":2,"randomAgent":true}' \
    http://127.0.0.1:8775/scan/a1b2c3d4e5f6/start

$ curl -s http://127.0.0.1:8775/scan/a1b2c3d4e5f6/status
{"success": true, "status": "running", "returncode": null}

$ curl -s http://127.0.0.1:8775/scan/a1b2c3d4e5f6/data
```

Superficie completa de la API (declarada en `lib/utils/api.py`):

| Endpoint | Para qué |
| - | - |
| `GET /task/new` · `GET /task/<id>/delete` | Crear y destruir tareas |
| `POST /option/<id>/set` · `GET /option/<id>/list` | Fijar y consultar opciones (cualquier opción de sqlmap, por su nombre `dest`) |
| `POST /scan/<id>/start` · `GET /scan/<id>/stop` · `GET /scan/<id>/kill` | Control del escaneo |
| `GET /scan/<id>/status` · `/data` · `/log` · `/log/<ini>/<fin>` | Estado, resultados y log paginado |
| `GET /download/<id>/<target>/<fichero>` | Descargar artefactos (volcados, ficheros leídos) |
| `GET /admin/<token>/list` · `/flush` | Administración de todas las tareas |
| `GET /version` | Versión del servidor |

<mark style="background: #8000E1A6;">Las opciones se pasan como propiedades JSON usando el nombre interno (`dest`), no el de la línea de comandos</mark>: `randomAgent` en vez de `--random-agent`, `tamper` en vez de `--tamper`, `level`/`risk` igual. `GET /option/<id>/list` sobre una tarea recién creada devuelve el diccionario entero con los valores por defecto — es la forma de descubrir el nombre exacto de cualquier opción.

```shell-session
$ python sqlmapapi.py -c -H 127.0.0.1 -p 8775    # cliente de consola contra el servidor
```

> [!danger]+
> El servidor **no** debe exponerse. Permite fijar `osShell`, `fileWrite` y `evalCode`, es decir, <mark style="background: #FF5582A6;">ejecución de código arbitrario en la máquina que lo corre y contra cualquier objetivo</mark>. Mantenlo en `127.0.0.1`, con credenciales, y detrás de un túnel SSH si lo necesitas en remoto. La propia especificación OpenAPI del proyecto (`sqlmapapi.yaml`) advierte de que las instalaciones endurecidas deben exigir credenciales.

# Integración en pipeline

```shell-session
$ sqlmap -r req.txt --batch --smart --technique=BEU \
    --time-limit=600 --report-json=hallazgos.json \
    --output-dir=./artefactos --answers="quit=N,follow=N" \
    --alert="curl -s -X POST $WEBHOOK -d 'SQLi en staging'"
```

| Opción | Papel en CI |
| - | - |
| `--time-limit=600` | **Corta la ejecución a los N segundos**. Sin esto, un escaneo cuelga el pipeline indefinidamente |
| `--report-json=f.json` | Volca los resultados en JSON parseable: el artefacto que consume el *job* siguiente |
| `--output-dir=./ruta` | Lleva la salida al workspace en vez de al home del runner (clave en contenedores efímeros) |
| `--answers="quit=N,follow=N"` | Responde preguntas concretas sin aceptar todos los valores por defecto como hace `--batch` |
| `--alert="comando"` | Ejecuta un comando del SO cuando encuentra una inyección: webhook, notificación, ticket |
| `--eta` | Tiempo estimado por operación (incompatible con `-v`) |

<mark style="background: #FFB8EBA6;">`--answers` es más fino que `--batch`</mark>: permite aceptar el valor por defecto en todo salvo en las preguntas que te importan, en lugar de delegar ciegamente (incluido, por ejemplo, el bypass automático de WAF, que `--batch` acepta sin preguntarte).

> [!important]+
> Un escáner en CI tiene un modo de fallo propio: <mark style="background: #FF5582A6;">los resultados reanudados de la sesión</mark>. Si el runner conserva el directorio de salida entre ejecuciones, sqlmap reutiliza `session.sqlite` y reporta hallazgos antiguos como si fueran nuevos. El propio sqlmap avisa cuando el fichero de sesión tiene más de 7 días (`HASHDB_STALE_DAYS`), pero en un pipeline nadie lee los warnings. La regla: en CI, **siempre** `--flush-session`, o un `--output-dir` efímero por ejecución.

El motor que hemos recorrido ya no se limita al SQL: [[11 - Módulos non-SQL de SQLMap]].

> [!info]+ Fuentes
> - API REST: endpoints en `lib/utils/api.py`, opciones del servidor en `sqlmapapi.py`, especificación [`sqlmapapi.yaml`](https://github.com/sqlmapproject/sqlmap/blob/master/sqlmapapi.yaml), constantes `RESTAPI_DEFAULT_*` en `lib/core/settings.py`.
> - Opciones de lote y automatización, y `HASHDB_STALE_DAYS = 7`: `lib/parse/cmdline.py` y `lib/core/settings.py`. Repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`, consultado 2026-12-14.
