---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
  - IA
Descripción: "Jupyter, Airflow, n8n y Ollama: aplicaciones cuyo propósito declarado es ejecutar código arbitrario, y qué significa eso para el alcance"
Fecha de actualización: 2026-12-14
Nota previa: "[[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos]]"
Nota siguiente: "[[06 - Identidad federada - Keycloak y los IdP autoalojados]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Esta familia rompe la lógica de todas las anteriores. <mark style="background: #FFB86CA6;">No hay que abusar de nada ni encadenar nada: ejecutar código arbitrario **es** la funcionalidad</mark>. Un Jupyter accesible es una shell con interfaz web; un Airflow accesible es un planificador de tareas con permisos de todo el pipeline de datos.

La consecuencia práctica es que el hallazgo no se describe como "ejecución remota de código" sino como **"servicio de ejecución de código expuesto sin autenticación"**, que es una categoría distinta y que los equipos de desarrollo entienden peor, porque para ellos el comportamiento es el correcto.

# Jupyter Notebook y JupyterLab

```shell-session
# El 8888 es el puerto canónico; responde con la interfaz o pide token
$ curl -s http://jupyter.inlanefreight.local:8888/api | jq
{"version":"2.14.2"}

# Sesiones y núcleos activos: revela si hay alguien trabajando
$ curl -s http://jupyter.inlanefreight.local:8888/api/sessions | jq
$ curl -s http://jupyter.inlanefreight.local:8888/api/kernels | jq

# El árbol de ficheros del directorio de trabajo
$ curl -s "http://jupyter.inlanefreight.local:8888/api/contents/" | jq -r '.content[].name'
```

| Estado | Qué significa |
| - | - |
| `/api` responde, `/api/sessions` da 403 | Hay token o contraseña: hace falta credencial |
| `/api/sessions` responde | <mark style="background: #FF5582A6;">Sin autenticación: ejecución de código inmediata</mark> |
| `/api/contents/` lista ficheros | Lectura del directorio de trabajo, con los *notebooks* |

> [!important]+
> Antes de ejecutar nada, los `.ipynb` del `/api/contents/` valen más que la shell. <mark style="background: #8000E1A6;">Un *notebook* guarda **la salida de cada celda** junto al código</mark>, así que contiene tanto las credenciales que el científico de datos pegó en una celda de conexión como los resultados de las consultas que ejecutó — filas reales de la base de datos de producción, incrustadas en el fichero.
>
> Es lectura pura, no modifica el estado del *kernel* y no aparece como actividad de ejecución. En relación hallazgo/riesgo es claramente lo primero que hay que hacer.

El token de Jupyter es la defensa de serie: desde la versión 4.3 genera uno aleatorio al arrancar y lo imprime en la consola. <mark style="background: #FFB8EBA6;">Lo que lo rompe es el despliegue</mark>: para montarlo en un servidor compartido, la receta que circula es `--NotebookApp.token='' --NotebookApp.password='' --ip=0.0.0.0`, y así es como acaban en Internet.

# Apache Airflow

<mark style="background: #ADCCFFA6;">Orquestador de flujos de datos: ejecuta *DAGs* definidos en Python según una planificación</mark>. Cada tarea de cada DAG corre con las credenciales que Airflow guarda en su almacén de conexiones.

```shell-session
$ curl -s http://airflow.inlanefreight.local:8080/api/v1/version | jq
$ curl -s -u "$U:$P" http://airflow:8080/api/v1/dags | jq -r '.dags[].dag_id'
$ curl -s -u "$U:$P" http://airflow:8080/api/v1/connections | jq -r '.connections[] | [.conn_id,.conn_type,.host] | @tsv'
$ curl -s -u "$U:$P" http://airflow:8080/api/v1/variables | jq
```

| Superficie | Qué da |
| - | - |
| `/api/v1/connections` | <mark style="background: #FF5582A6;">Todas las conexiones: bases de datos, nubes, APIs, con host y usuario</mark> |
| `/api/v1/variables` | Variables del entorno, donde acaban tokens y claves |
| `/api/v1/dags/.../dagRuns` | Disparar un DAG: ejecución con los permisos de la tarea |
| Credenciales por defecto | `airflow:airflow` en las imágenes de ejemplo y los `docker-compose` de la documentación |
| **CVE-2020-17526** | Bypass de sesión por clave secreta por defecto en versiones < 1.10.14 |

La API **oculta las contraseñas** de las conexiones en la respuesta, pero no el resto: el tipo, el host, el puerto, el usuario y el `extra` en claro. <mark style="background: #8000E1A6;">Eso basta para el movimiento lateral si la contraseña se reutiliza, y basta siempre para el mapa de infraestructura</mark>: `/api/v1/connections` de un Airflow corporativo es el inventario de cada sistema de datos de la organización, con sus nombres de host internos.

Y si hay permiso para editar o disparar un DAG, la ejecución de código es directa: un DAG es un fichero Python que el *scheduler* importa.

# n8n y los automatizadores

n8n, Node-RED y similares: automatización de flujos con nodos, y <mark style="background: #FFB8EBA6;">un nodo de "ejecutar código" o "petición HTTP" en prácticamente todos ellos</mark>. Guardan las credenciales de cada servicio conectado (Slack, correo, nube, bases de datos) para poder operar sin intervención.

El patrón es idéntico al de Airflow con otra interfaz: las credenciales son el objetivo, la ejecución es la funcionalidad. n8n expone su versión en `/rest/settings` sin autenticar, y en despliegues autoalojados la autenticación básica es opcional y está desactivada por defecto en el modo de desarrollo.

# Modelos autoalojados: Ollama y los servidores de inferencia

La incorporación más reciente a esta familia y la que menos se busca.

```shell-session
# Ollama: el 11434 es su puerto
$ curl -s http://host:11434/api/tags | jq -r '.models[].name'
$ curl -s http://host:11434/api/version
```

<mark style="background: #FF5582A6;">Ollama no trae autenticación</mark>: su modelo de seguridad asume que escucha en `127.0.0.1`. Un `OLLAMA_HOST=0.0.0.0` —necesario para usarlo desde otra máquina, y lo primero que se pone al montarlo en un servidor— lo expone entero. Lo que da:

- **Uso gratuito de la GPU ajena**, que es la motivación de las campañas automatizadas que lo buscan.
- `/api/pull` descarga modelos arbitrarios: <mark style="background: #8000E1A6;">escritura en disco y consumo ilimitado</mark>.
- Los modelos cargados revelan para qué se usa el sistema, y el historial de peticiones si hay un *frontend* delante.

Para el eje de IA del vault, el vector relevante es que un servidor de inferencia expuesto es a la vez un objetivo y una **plataforma**: desde él se pueden probar ataques de prompt contra el modelo que la organización usa en producción, con sus mismos pesos y su mismo *system prompt* si el *frontend* lo filtra.

# Telemetría

Desigual y en general pobre. Jupyter registra las peticiones a su API en su log, pero el log va a la consola y rara vez se recoge; la ejecución de una celda no genera evento distinguible. Airflow es el mejor de la familia: cada ejecución de DAG queda con su autor, su hora y su log completo, y la interfaz lo muestra — <mark style="background: #ADCCFFA6;">disparar un DAG es una acción muy visible</mark>. Ollama no registra prácticamente nada más allá de las peticiones en stdout.

> [!important]+ Para el informe
> 1. **Ninguno de estos servicios debería escuchar en `0.0.0.0`.** El fallo de configuración es siempre el mismo y la medida también: *bind* a localhost y acceso por túnel o por proxy autenticado.
> 2. **Token o contraseña en Jupyter**, nunca `--token=''`. Y `JupyterHub` en lugar de notebooks sueltos cuando hay varios usuarios.
> 3. **Rotar las credenciales de las conexiones de Airflow** tras cualquier incidente, y usar un gestor de secretos externo en lugar de su almacén interno.
> 4. **Revisar los `.ipynb` del repositorio**: las salidas de celda con datos de producción son una filtración que sobrevive al *commit*. `nbstripout` como *hook* resuelve el 90 %.
> 5. **No dar a Airflow credenciales de administración**: cada conexión con el mínimo privilegio que su tarea necesita.
>
> La 4 es la que nadie aplica y la que más datos ha filtrado de esta familia, normalmente en repositorios públicos.

Siguiente, el que vale más que todos: [[06 - Identidad federada - Keycloak y los IdP autoalojados|la identidad]].

> [!info]+ Fuentes
> - [Jupyter — Security in notebook documents](https://jupyter-notebook.readthedocs.io/en/stable/security.html) y [Running a notebook server](https://jupyter-notebook.readthedocs.io/en/stable/public_server.html) (token generado al arrancar desde 4.3) · [REST API](https://jupyter-server.readthedocs.io/en/latest/developers/rest-api.html).
> - [Apache Airflow — REST API](https://airflow.apache.org/docs/apache-airflow/stable/stable-rest-api-ref.html) (las contraseñas de `connections` se ocultan en la respuesta; el resto no) · [Security model](https://airflow.apache.org/docs/apache-airflow/stable/security/security_model.html), que documenta explícitamente que quien puede escribir DAGs puede ejecutar código · [CVE-2020-17526](https://lists.apache.org/thread/5n3yk6kgl3n7gpw0tgnq9bjtmdbcvw4c).
> - [Ollama — FAQ, `OLLAMA_HOST`](https://github.com/ollama/ollama/blob/main/docs/faq.md) y su [API](https://github.com/ollama/ollama/blob/main/docs/api.md); el proyecto no implementa autenticación.
> - [n8n — Self-hosting y autenticación](https://docs.n8n.io/hosting/securing/set-up-ssl/).
> - [nbstripout](https://github.com/kynan/nbstripout).
> - Consultado 2026-12-14.
