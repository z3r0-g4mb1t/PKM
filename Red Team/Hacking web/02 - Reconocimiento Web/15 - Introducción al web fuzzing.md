---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Fuzzing
  - Tipo/Introduccion
Descripción: "El problema del fuzzing web no es enviar peticiones sino el oráculo: decidir qué respuesta significa que algo existe cuando el servidor miente"
Fecha de actualización: 2026-12-15
Nota previa: "[[14 - Automatización del recon]]"
Nota siguiente: "[[16 - Herramientas de fuzzing]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

<mark style="background: #ADCCFFA6;">El fuzzing web fuerza al servidor a confirmar la existencia de recursos que no enlaza</mark>: directorios, ficheros, parámetros, *vhosts* y endpoints. Donde el [[10 - Crawling web|crawling]] sigue lo que ya está publicado, el fuzzing pregunta por lo que no.

Lanzar las peticiones es la parte trivial —cualquier herramienta moderna hace miles por segundo—. <mark style="background: #FF5582A6;">El problema real es el **oráculo**: decidir qué respuesta significa "esto existe"</mark>. Todo lo demás en este bloque del tema es consecuencia de eso.

# El problema del oráculo

El modelo ingenuo es "`404` no existe, `200` sí existe". No funciona, y por cinco razones distintas que conviene saber distinguir porque cada una se trata diferente:

| Patología | Qué hace el servidor | Cómo se ve |
| - | - | - |
| **Soft-404** | Devuelve `200` con una página de "no encontrado" | Todo da `200`; miles de falsos positivos |
| **Wildcard / catch-all** | Cualquier ruta cae en el mismo handler (SPA, router de framework) | Todas las respuestas son idénticas en tamaño |
| **Respuesta variable** | La página de error lleva un timestamp, un CSRF token o un ID de petición | El tamaño cambia en cada respuesta: los filtros por tamaño fallan |
| **Rate limiting / WAF** | A partir de N peticiones, `429` o `403` para todo | Los resultados se cortan en seco a mitad de la lista |
| **Redirección condicional** | `302` a login para lo que existe **y** para lo que no | El código de estado no discrimina |

<mark style="background: #8000E1A6;">Las cinco se resuelven con el mismo método: establecer una **línea base** pidiendo algo que con certeza no existe, y filtrar todo lo que se le parezca</mark>. Eso es exactamente lo que automatiza la autocalibración, y conviene entenderla antes de usarla.

## Cómo calibra `ffuf`, por dentro

La documentación de `ffuf` describe el mecanismo con precisión, y saberlo explica cuándo falla:

1. Envía **sondas** a rutas que casi con seguridad no existen: cadenas aleatorias, un directorio `admin` inventado, un `.htaccess` falso.
2. Compara las respuestas en este orden: **tamaño → número de palabras → número de líneas**.
3. *"The first attribute that is identical across the probes becomes an automatic filter"*. Si las tres sondas devuelven 4242 bytes, añade el equivalente de `-fs 4242`.
4. Si ningún atributo coincide entre las sondas, avisa de que **no pudo calibrar** y continúa **sin filtro**.

> [!warning]+ Dos límites de la autocalibración que hacen perder hallazgos
> **Primero**: la calibración *"only applies to responses your matchers would have accepted anyway"*. <mark style="background: #FFB86CA6;">Si tu `-mc` no incluye el código con el que el servidor responde a lo inexistente, la calibración no se aplica a esas respuestas</mark>.
>
> **Segundo**: con una página de error de tamaño **variable** (timestamp, token, ID de petición), las sondas no coinciden en ningún atributo, `ffuf` dice que no pudo calibrar, y te quedas con la lista entera sin filtrar. Ahí la salida es `-fr` sobre una cadena fija del cuerpo de error (`-fr 'Page not found'`), o el filtro por similitud de `feroxbuster`.
>
> `ffuf` trae dos estrategias (`-acs`), guardadas como JSON en `$XDG_CONFIG_HOME/ffuf/autocalibration/`: `basic` (por defecto: cadenas aleatorias, `admin` falso, `.htaccess` falso) y `advanced`, que añade **rutas de directorio** falsas. La segunda importa cuando el servidor trata distinto un fichero inexistente y un directorio inexistente — que es lo normal en Apache y en IIS.

# La disciplina: línea base antes de lista

El orden correcto de trabajo, y el que distingue una sesión productiva de 40.000 falsos positivos:

```shell-session
# 1. Línea base manual: ¿qué devuelve el servidor para algo que NO existe?
$ curl -s -o /dev/null -w "%{http_code} %{size_download}\n" "https://target/zzz-no-existe-zzz"
200 4242

# 2. ¿Es estable? Repite dos veces más. Si el tamaño baila, no filtres por tamaño.
$ curl -s -o /dev/null -w "%{http_code} %{size_download}\n" "https://target/aaa-tampoco-aaa"
200 4242

# 3. ¿Trata igual fichero y directorio?
$ curl -s -o /dev/null -w "%{http_code} %{size_download}\n" "https://target/zzz-no-existe-zzz/"
404 196

# 4. Ahora sí, y con el filtro que la línea base te ha dicho
$ ffuf -u "https://target/FUZZ" -w raft-medium-directories.txt -ac -acs advanced
```

<mark style="background: #FFB8EBA6;">El paso 3 es el que casi nadie hace y el que más tiempo ahorra</mark>: si fichero y directorio se tratan distinto, hacen falta **dos pasadas** con filtros distintos, y una sola pasada mezclada va a enterrar los hallazgos de una de las dos clases.

# Fuzzing, *content discovery* y *brute force*

Los tres términos se mezclan y conviene fijarlos, porque determinan qué herramienta sirve:

- **Fuzzing de mutación** (estilo AFL, libFuzzer): envía entradas malformadas o aleatorias a un programa para provocar estados inesperados o *crashes*. Es lo que significa "fuzzing" en seguridad de binarios.
- **Content discovery**: prueba candidatos de una lista en una posición de la petición y analiza la **respuesta HTTP**. <mark style="background: #ADCCFFA6;">Es lo que hacen `ffuf`, `feroxbuster` y `gobuster`, y es lo que este bloque del tema llama "fuzzing"</mark>.
- **Brute force**: prueba muchos valores para **un** campo concreto cuyo formato ya conoces (una contraseña, un PIN, un ID).

Tenerlo claro evita dos errores caros: esperar de `ffuf` que encuentre un *buffer overflow*, y usar una *wordlist* de *content discovery* para adivinar un identificador numérico.

# Qué se fuzzea, y en qué orden

Cada posición de la petición es una superficie distinta, con su propia nota:

| Posición | Qué descubre | Nota |
| - | - | - |
| Ruta | Directorios y ficheros no enlazados | [[17 - Fuzzing de directorios y archivos\|17]] · [[18 - Fuzzing recursivo\|18]] |
| Cabecera `Host` | *Vhosts* que el DNS no publica | [[20 - Fuzzing de vhosts y subdominios\|20]] |
| Nombre de parámetro | Funcionalidad oculta, *debug*, *feature flags* | [[19 - Fuzzing de parámetros y valores\|19]] |
| Valor de parámetro | IDs válidos, valores de estado | [[19 - Fuzzing de parámetros y valores\|19]] |
| Ruta de API | Endpoints sin documentar | [[23 - APIs web e identificación de endpoints\|23]] · [[24 - Fuzzing de APIs\|24]] |
| Método HTTP | Verbos que saltan la autorización | [[31 - Bypass de 403 y 401\|31]] |

El orden no es arbitrario: <mark style="background: #FF5582A6;">cada hallazgo alimenta la lista del siguiente nivel</mark>. Un directorio encontrado da nombres propios del proyecto; un fichero JS da nombres de parámetro; un endpoint de API da la convención de nombres del resto. Esa realimentación es lo que convierte el recon en algo acumulativo y no en una pasada ciega, y se sistematiza en [[30 - Wordlists a medida]].

# Lo que el fuzzing no resuelve

Conviene decirlo para no perder tiempo: el *content discovery* encuentra lo que **existe con un nombre adivinable**. No encuentra lógica de negocio rota, ni IDOR, ni fallos de autorización, ni nada cuyo nombre no esté en una lista ni se deduzca del objetivo. Un hallazgo de fuzzing es un **punto de partida**, y lo que decide su valor es la [[22 - Validación de hallazgos|validación]] posterior.

> [!info]+ Fuentes
> - [ffuf — Autocalibration](https://github.com/ffuf/ffuf/wiki/Autocalibration) (orden de comparación, estrategias `basic`/`advanced`, límite de los matchers) y [README](https://github.com/ffuf/ffuf)
> - [OWASP WSTG — Review Webserver Metafiles / Enumerate Applications](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/01-Information_Gathering/)
> - [PortSwigger — Content discovery](https://portswigger.net/burp/documentation/desktop/tools/engagement-tools/discover-content)

Con el oráculo entendido, la elección de herramienta deja de ser cuestión de gusto: [[16 - Herramientas de fuzzing]].
