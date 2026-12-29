---
tags:
  - IA/Red-Team
  - Pentesting/Explotacion
  - Web/Red-Team
Descripción: "Motores de inferencia y editores de workflows escuchan en localhost sin autenticación, y el navegador de la víctima es un cliente válido para esa API"
Fecha de actualización: 2026-12-29
Nota previa: "[[08 - MLflow, del path traversal al RCE]]"
Nota siguiente: "[[10 - Canales laterales contra la inferencia]]"
Area: "[[Aplicación y sistema.base|Aplicación y sistema]]"
---
[[08 - MLflow, del path traversal al RCE|MLflow]] es un servidor que alguien decidió exponer. Esta nota trata el caso contrario y más extendido: <mark style="background: #ADCCFFA6;">herramientas que escuchan en `127.0.0.1` y que, **por diseño**, no implementan autenticación porque «son locales»</mark>.

El razonamiento de sus autores es coherente hasta que se recuerda quién más puede hablar con `localhost`: el navegador de la víctima. Una página web cualquiera puede emitir peticiones contra un puerto local, y para muchos ataques no necesita leer la respuesta — solo que la petición se procese.

> [!important]+ Las dos condiciones de esta familia
> 1. El servicio **no autentica ni comprueba el `Origin`**, porque asume que solo lo alcanza su propia interfaz.
> 2. El atacante consigue que la víctima **visite una página** mientras el servicio corre.
>
> Ninguna requiere acceso previo a la máquina. Es la misma clase que [[08 - El puesto del desarrollador - servidores locales de las extensiones|los servidores locales de las extensiones del IDE]], y la conclusión que mejor la resume es de la propia investigación sobre Cortex: **localhost es un origen más**.

# Cortex.cpp: «es local» como modelo de seguridad

Fuente: [In Localhost We Trust](https://labs.snyk.io/resources/in-localhost-we-trust-exploring-vulnerabilities-in-cortex-cpp-jans-ai-engine/) (Snyk Labs, 2-abr-2025). El motor de inferencia de Jan escucha por defecto en el puerto **39281** como servidor independiente, y en el **39291** cuando corre dentro de Jan. La postura de seguridad del proyecto se resume en dos frases suyas: *"Both Jan and Cortex.cpp are meant to be used locally and not deployed as a hosted solution"* y, en consecuencia, <mark style="background: #FF5582A6;">*"no authentication whatsoever is implemented"*</mark>.

El razonamiento parece sólido hasta que recuerdas quién más puede hablar con `127.0.0.1`: el navegador de la víctima. La propia investigación lo enuncia así: *"to access them remotely, the user needs to visit a webpage that hosts the exploit code"*.

> [!danger]+ Por qué el `POST` llega sin que CORS lo impida
> Este es el detalle técnico que hay que entender, porque es el que convierte «sin autenticación en local» en «escritura de ficheros desde una web cualquiera»:
>
> > *"Since a `POST` request with a `multipart/form-data` content type is considered a simple request, it can be sent cross-origin without triggering a CORS preflight."*
>
> <mark style="background: #FFB86CA6;">CORS no bloquea el envío, solo la lectura de la respuesta</mark> — y para escribir un fichero el atacante no necesita leer nada. El endpoint `POST /v1/files` concatena el `filename` de la petición multipart con el directorio de salida (normalmente `~/cortexcpp/files`) y lo escribe con `std::ofstream`, sin sanear el traversal. Una página con un `fetch` en modo `no-cors` y `filename: "../../../../../evil.txt"` escribe fuera del directorio al cargarse.
>
> Un límite honesto que la fuente señala: **no se puede sobrescribir** un fichero existente, porque Cortex añade un contador al nombre si ya existe. Así que el vector es *plantar* ficheros nuevos (cron, `init.d`, un nodo que se autocargue), no pisar los de nadie.

Es el mismo razonamiento que [[08 - El puesto del desarrollador - servidores locales de las extensiones|los servidores locales de las extensiones del IDE]], con la misma conclusión que la propia fuente formula mejor que nadie: **localhost es un origen más**. Al auditar una máquina con tooling de IA, los puertos locales van en el inventario.

El resto de la superficie, por orden de utilidad:

| Fallo | Mecanismo | Impacto real |
| - | - | - |
| Escritura arbitraria | Traversal en el `filename` de `POST /v1/files` | Plantar ficheros; no sobrescribir |
| Inyección de comandos | El campo `command` de la configuración de un modelo del *engine* de Python se pasa al lanzador de procesos | <mark style="background: #8000E1A6;">Ejecución de código al arrancar el modelo</mark> |
| Lectura fuera de límites | `ReadString` y `ReadArray` del parser de GGUF no validan los campos de longitud | Fuga de trozos del modelo por los metadatos |
| Ausencia de CSRF | Ningún endpoint que cambie estado la implementa | Es lo que habilita todo lo anterior desde el navegador |

> [!warning]+ Qué no pude verificar de este caso
> Circulan cuatro identificadores (`CVE-2025-2439`, `-2445`, `-2446`, `-2447`) asociados a estos fallos. <mark style="background: #FF5582A6;">Consultados en NVD el 2026-12-29, los cuatro devuelven `totalResults: 0`</mark>: no hay registro. Puede que estén reservados, rechazados o nunca asignados — NVD responde igual en los tres casos. **No los cites**: describe el mecanismo, que sí está documentado, y acota la versión contra los avisos del propio proyecto. La fuente tampoco publica versiones corregidas, y su cronograma da fechas de 2024 para CVEs de 2025 (errata probable).
>
> Un detalle metodológico que merece imitarse: el *fuzzing* del parser produjo **312.421 crashes pero solo 24 únicos**, y la mayoría venían de un `throw()` ante tipos de metadatos no soportados. <mark style="background: #ADCCFFA6;">Un recuento de crashes no es evidencia de explotabilidad</mark>, y la fuente tiene el rigor de decirlo.

# ComfyUI: `./custom_nodes` es una carpeta de ejecución

Fuente: [Hacking ComfyUI Through Custom Nodes](https://labs.snyk.io/resources/hacking-comfyui-through-custom-nodes/) (Snyk Labs, 16-dic-2024). ComfyUI carga los nodos personalizados escaneando `./custom_nodes` al arrancar e importando cada fichero con `importlib`. Literalmente: *"once `exec_module()` is called, any Python file within `./custom_nodes` will get executed"*. Y, como Cortex, *"ComfyUI does not include built-in authentication or authorization features"*.

| CVE | Componente | Mecanismo |
| - | - | - |
| CVE-2024-21574 | ComfyUI-Manager | `POST /api/customnode/install` valida la entrada `files` contra la lista aprobada pero <mark style="background: #FF5582A6;">*"no validation is performed on the `pip` field"*</mark>; `pip` acepta URLs, así que se instala un paquete del atacante y corre su `setup.py` |
| CVE-2024-21575 | ComfyUI-Impact-Pack | `/upload/temp` mete `image.filename` sin sanear en un `os.path.join`: con `../` se escribe **dentro de `custom_nodes`**, y el fichero se autocarga en el siguiente arranque |
| CVE-2024-21576 | ComfyUI-Bmad-Nodes | `eval()` con lista negra débil |
| CVE-2024-21577 | ComfyUI_AceNodes | `eval(value, {'a':a,'b':b})` sin saneado; explotado contra el servicio alojado ComfyDeploy, con credenciales de AWS en las variables de entorno del contenedor |

La distinción que decide el modelo de amenaza, y que la fuente deja clara:

- Los dos primeros **no requieren que la víctima instale nada**: basta acceso HTTP a la API. El de Impact-Pack necesita además un reinicio para que el fichero plantado se cargue.
- Los dos de `eval` requieren que el nodo vulnerable **ya esté instalado** y que se ejecute un workflow que lo use. A cambio, el workflow viaja como un simple JSON: *"Maliciously crafted workflows uploaded to these repositories could exploit vulnerable nodes on remote servers"*. Y, mejor aún para el atacante, *"the workflow doesn't even need to complete successfully for exploitation to succeed"*.

<mark style="background: #FFB8EBA6;">Dos de los cuatro no se arreglaron con código</mark>: ante la falta de respuesta de los mantenedores, los nodos se movieron al canal *dev* y se marcaron como inseguros. Es la mitigación de un ecosistema de plugins sin dueño, y es lo que hay que reportarle al cliente: el riesgo no es el bug, es que nadie lo va a parchear.


# Lo que se reporta, y cómo

El hallazgo **no** es «la herramienta no tiene login»: eso es una decisión de diseño documentada y el cliente te dirá que es intencionada. El hallazgo es la **cadena**:

1. El servicio escucha en un puerto local **conocido y fijo** (39281/39291 para Cortex, 8188 para ComfyUI), así que no hay que descubrirlo.
2. Un endpoint que cambia estado es alcanzable **cross-origin** sin preflight, o con un preflight que pasa.
3. Ese endpoint lleva a escritura de ficheros o a ejecución.

<mark style="background: #FF5582A6;">Demuestra los tres pasos con una página servida desde un origen distinto</mark>, no con `curl` desde la propia máquina: `curl` prueba el bug, pero solo el navegador prueba el modelo de amenaza, y es la diferencia entre un hallazgo informativo y uno accionable.

Para el inventario defensivo, las preguntas en orden:

| Pregunta | Por qué importa |
| - | - |
| ¿Qué puertos locales abre el tooling de IA instalado? | `lsof -i -P -n \| grep LISTEN` o `netstat -ano`. Casi siempre sorprende a quien administra la máquina |
| ¿Valida `Origin` en los endpoints que cambian estado? | Es la defensa de mayor retorno y suele faltar entera |
| ¿Hay token de sesión, aunque sea generado al arrancar? | Convierte el puerto conocido en insuficiente |
| ¿Escucha en `127.0.0.1` o en `0.0.0.0`? | Lo segundo convierte el problema local en remoto de verdad |

La mitigación que de verdad cierra la clase es la misma que en un [[04 - Cross-Site WebSocket Hijacking (CSWH)|CSWH]] clásico: **validar el origen en el servidor**. Todo lo demás —CORS, listas de orígenes permitidos, confiar en que «es local»— se apoya en que el navegador coopere, y en las peticiones simples no coopera.
