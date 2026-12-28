---
tags:
  - Web/Red-Team
  - Seguridad/Prevencion-Vulnerabilidad
  - Server-Side/SSTI
  - Tipo/Defensa
Descripción: "La regla que previene la SSTI —el input nunca al parámetro de plantilla, solo al contexto de datos— y por qué el sandbox del motor es contención, no arreglo"
Fecha de actualización: 2026-12-27
Nota previa: "[[06 - Explotación de SSTI en motores de Node]]"
Nota siguiente: "[[08 - Arsenal de herramientas SSTI]]"
Area: "[[SSTI.base|SSTI]]"
---

La prevención parte de una regla derivada de la causa raíz: <mark style="background: #ADCCFFA6;">la entrada del usuario **nunca** debe llegar al parámetro de **plantilla** de la función de render —solo a los **valores**—</mark>. Todo lo demás es contención para cuando el negocio no permite cumplirla del todo.

# La regla de oro: input como valor, nunca como plantilla

```python
# MAL: el input forma parte de la plantilla
render_template_string("<h1>Hola " + name + "</h1>")

# BIEN: el input va como valor a una plantilla fija
render_template("hello.html", name=name)
```

<mark style="background: #FF5582A6;">El motor inserta los valores sin ejecutarlos</mark>; el problema solo existe cuando el input toca la plantilla.

## Los sinks que hay que buscar en una auditoría de código

Revisar «cada llamada» es vago. Esto es concreto, y es el `grep` que encuentra el bug:

| Lenguaje / motor | Sink peligroso | Equivalente seguro |
| - | - | - |
| Flask / Jinja2 | `render_template_string()`, `Template(...)` | `render_template()` |
| Django | `Template(string)`, `engines['django'].from_string()` | plantilla en fichero |
| Symfony / Twig | `createTemplate()`, `$twig->render($userInput)` | `render('fichero.twig', [...])` |
| Express / EJS | `ejs.render(str)` con `str` variable | `res.render('vista', {...})` |
| Handlebars | `Handlebars.compile(userInput)` | `compile` sobre fichero fijo |
| Pug | `pug.render(str)`, `pug.compile(str)` | `pug.renderFile()` |
| Velocity / Freemarker | `evaluate()`, `new Template(..., new StringReader(s), ...)` | plantilla precompilada |

```shell-session
$ grep -rnE 'render_template_string|from_string|createTemplate|Handlebars\.compile\(|pug\.(render|compile)\(' .
```

> [!important]+ El patrón que el grep no encuentra: el doble render
> <mark style="background: #FFB86CA6;">El sink puede estar limpio y la aplicación seguir siendo vulnerable</mark> si la salida de un render se usa como plantilla de un segundo. Es el patrón típico de las plantillas de email y de factura: el primer render inserta el nombre del usuario como *valor* (seguro), y el resultado —que ya contiene `{{7*7}}`— se pasa como *plantilla* al segundo. Buscar `render` dos veces sobre el mismo dato es una revisión manual que ningún `grep` sustituye, y es exactamente el caso del [[02 - Explotación de SSTI - Jinja2|reporte de Uber]], donde el `payload` entró por un servicio Node y se renderizó en otro en Flask.

# Cuando el negocio exige plantillas editables

Temas, plantillas de email, facturas, *newsletters*: ahí la SSTI es casi inevitable si no se contiene. Dos enfoques, en orden de fiabilidad **inversa** al de popularidad:

- **Aislar el entorno de ejecución** — lo robusto. Renderizar las plantillas no confiables en un proceso separado del servidor web: contenedor dedicado, sin red interna, usuario sin privilegios, FS de solo lectura, límite de CPU y memoria. <mark style="background: #8000E1A6;">Aunque haya RCE, queda confinada</mark>. Es la única medida que sigue valiendo frente al próximo escape de sandbox.
- **Endurecer el motor** quitando funciones peligrosas — reduce la superficie, pero <mark style="background: #FFB86CA6;">es propenso a bypasses</mark>: los escapes de sandbox de [[04 - Evasión de filtros y sandbox en SSTI|Jinja2 y Twig]] demuestran que las listas negras de funciones se sortean. Capa, no parche.

```yaml
services:
  template-renderer:
    network_mode: none
    read_only: true
    user: "10001:10001"
    cap_drop: [ALL]
    security_opt: [ "no-new-privileges:true" ]
    mem_limit: 256m
    pids_limit: 32
```

# Motores logic-less: la elección de diseño que cierra la clase

<mark style="background: #ADCCFFA6;">Un motor sin lógica no puede ejecutar código, así que no hay SSTI que explotar</mark> — solo, como mucho, fuga de las variables del contexto. Si el input no confiable tiene que tocar una plantilla, el motor correcto es uno de estos:

| Motor | Tipo | Riesgo residual |
| - | - | - |
| **Mustache** | Logic-less por diseño | Fuga de variables del contexto |
| **Handlebars** | Logic-less + *helpers* | <mark style="background: #FFB8EBA6;">Depende de qué helpers registres</mark> |
| **Liquid** (Shopify) | Logic-less, pensado para plantillas de usuario | Fuga; diseñado para este caso de uso |
| Jinja2 · Twig · Freemarker · Velocity | Con lógica completa | <mark style="background: #FF5582A6;">RCE</mark> |

La precisión importa: Handlebars es logic-less **de base**, pero un *helper* personalizado que invoque un callable reintroduce la superficie, que es justo el patrón de los CVE de la [[06 - Explotación de SSTI en motores de Node|nota 06]]. Y lo mismo vale para el `CVE-2024-56326` de Jinja2, que **requiere** que la aplicación tenga un filtro propio que invoque el callable recibido. <mark style="background: #8000E1A6;">El patrón peligroso, transversal a todos los motores, es "extensión propia que ejecuta algo que le pasan"</mark>.

# Medidas complementarias

| Medida | Qué cierra |
| - | - |
| **Versión del motor al día** | Jinja2 ≥ **3.1.6** y Twig ≥ **3.27.0** cierran los escapes de sandbox conocidos |
| Least privilege del proceso que renderiza | Sin acceso a secretos ni a servicios internos |
| Rotar la `SECRET_KEY` de Flask tras un incidente | Una SSTI la filtra, y con ella se forjan sesiones |
| Límite de tiempo y memoria del render | Bucles infinitos y agotamiento de recursos |
| No pasar objetos ricos al contexto | <mark style="background: #FFB86CA6;">`request`, `config`, `self` son los puntos de partida de todo gadget</mark> |
| WAF | Capa secundaria; los `payloads` se ofuscan trivialmente |

> [!success]+ La medida más barata que casi nadie aplica
> **No meter objetos ricos en el contexto de la plantilla.** Los gadgets de Jinja2 —`cycler`, `lipsum`, `request.application.__globals__`, `self.__init__`— parten todos de un objeto que alguien puso ahí. <mark style="background: #8000E1A6;">Una plantilla que solo recibe cadenas y números no tiene por dónde empezar una cadena de atributos</mark>. No es una defensa completa (los globales del propio Jinja siguen ahí), pero recorta buena parte del catálogo y no cuesta nada.

> [!important]+ Lo que NO ayuda
> La SSTI es **server-side**: una `Content-Security-Policy` o el escape de HTML (defensas de [[00 - Introducción a XSS|XSS]]) **no** la frenan — el código se ejecuta en el servidor antes de llegar al navegador. Escapar la salida tampoco: el daño ya está hecho cuando el motor evalúa la plantilla. <mark style="background: #FF5582A6;">Y validar la entrada contra una blacklist de `{{`, `${` o `__` es la defensa más fácil de saltar de todas</mark> ([[04 - Evasión de filtros y sandbox en SSTI|evasión]]), porque el atacante trae los tokens desde `request.args` en tiempo de ejecución.

Lo que el defensor ve cuando esto falla está en [[09 - Detección y telemetría de SSTI]]; las herramientas, en [[08 - Arsenal de herramientas SSTI]].

> [!info]+ Fuentes
> [PortSwigger — Preventing SSTI](https://portswigger.net/web-security/server-side-template-injection#how-to-prevent-server-side-template-injection-vulnerabilities) · [OWASP WSTG — SSTI](https://owasp.org/www-project-web-security-testing-guide/v42/4-Web_Application_Security_Testing/07-Input_Validation_Testing/18-Testing_for_Server_Side_Template_Injection) · [Jinja2 — Sandbox](https://jinja.palletsprojects.com/en/stable/sandbox/) · [Twig — Sandbox extension](https://twig.symfony.com/doc/3.x/api.html#sandbox-extension) · [Mustache — manual](https://mustache.github.io/mustache.5.html) · [Liquid (Shopify)](https://shopify.github.io/liquid/).
