---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSTI
  - Tipo/Introduccion
Descripción: "La frontera que lo explica todo - el input como valor es dato, como plantilla es código - y dónde vive de verdad la superficie en 2026"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Identificación de SSTI]]"
Area: "[[SSTI.base|SSTI]]"
---

Un **motor de plantillas** (*template engine*) combina una plantilla con datos dinámicos para producir una respuesta, normalmente HTML. Es lo que permite compartir cabecera y pie en toda una web cambiando solo el contenido central. <mark style="background: #ADCCFFA6;">Cuando un atacante consigue que el servidor interprete su entrada como **código de plantilla** en vez de como dato, ocurre una `Server-Side Template Injection` (SSTI)</mark> — y eso suele acabar en RCE.

# El modelo: plantilla + valores → render

El motor toma **dos entradas**: una **plantilla** (texto con huecos marcados) y un conjunto de **valores**. Combinarlos se llama **`rendering`**:

```jinja2
Hello {{ name }}!
```

Con `name="vautia"` produce `Hello vautia!`. Los motores modernos añaden lógica —condiciones, bucles—:

```jinja2
{% for name in names %}Hello {{ name }}!
{% endfor %}
```

La sintaxis cambia de un motor a otro; el modelo es universal.

# La frontera: los valores son datos, la plantilla es código

Toda la clase de vulnerabilidad cabe en una frase: <mark style="background: #FF5582A6;">los **valores** se insertan sin ejecutarse; la **plantilla** se ejecuta</mark>. Pasar input de usuario como valor es seguro por diseño, no por suerte. El bug nace cuando el input acaba formando parte del *string de plantilla*, porque entonces el motor lo interpreta como lo que es para él: código.

Es la misma frontera que separa una consulta parametrizada de una concatenada en [[00 - Introducción a SQL Injection|SQLi]], y por el mismo motivo: el intérprete no puede distinguir tu código del código legítimo una vez están en la misma cadena.

```python
# SEGURO — el input va como valor
render_template("page.html", name=request.args.get('name'))

# VULNERABLE — el input entra en el string de plantilla
render_template_string("<h1>Hello " + request.args.get('name') + "</h1>")
```

# Los tres patrones que la provocan

**1 · Concatenar input en la plantilla antes de renderizar.** El error de libro, el del bloque de arriba. Es el que encuentra cualquier `grep` por `render_template_string`, `Twig\Environment::createTemplate` o `new Function`.

**2 · Doble render.** La salida de un primer render se usa como plantilla de un segundo. Es el patrón traicionero porque <mark style="background: #8000E1A6;">cada línea por separado es correcta</mark>:

```python
# Paso 1: el input entra como VALOR. Correcto.
asunto = render_template("email_subject.txt", user=request.form['nombre'])
# Paso 2: el resultado del paso 1 se usa como PLANTILLA. Aquí nace el bug.
cuerpo = render_template_string(asunto)
```

Si el usuario puso `{{7*7}}` en `nombre`, en el paso 1 se inserta literal (bien) y en el paso 2 se evalúa (mal). Ningún análisis estático de una sola línea lo ve: hay que seguir la variable entre los dos renders.

**3 · Plantillas editables por el usuario.** Temas, plantillas de email, de factura, de informe. Si la app deja subir o editar plantillas, la SSTI es inmediata — aunque aquí la pregunta previa es si eso es un bug o una *feature* documentada, que es justo lo que decide [[05 - SSTI en motores de JavaScript y .NET|la nota 05]].

> [!success]+ La forma segura, dicha al revés
> No es "escapar el input": es **no dejar que el input toque el string de plantilla**. Escapar `{{` y `__` es una lista negra y se evade (ver [[04 - Evasión de filtros y sandbox en SSTI|evasión]]); pasar el dato como valor es una propiedad estructural y no se evade. El detalle, en [[07 - Prevención de SSTI|prevención]].

# Dónde está la superficie en 2026

SSTI se enseña con Jinja2 y Twig, pero conviene mirar el parque instalado real (cifras consultadas el 2026-12-27):

| Motor | Lenguaje | Descargas | Postura del proyecto |
| - | - | - | - |
| **Jinja2** | Python | 702,9 M/mes (PyPI) | Sandbox **opcional**, no por defecto |
| **EJS** | Node | 59,9 M/semana (npm) | <mark style="background: #FFB86CA6;">Ejecución = *feature* declarada</mark> |
| **Handlebars** | Node | 51,5 M/semana | Es un bug: emite CVE |
| **Mustache** | Node | 22,6 M/semana | *Logic-less* de verdad |
| **Twig** | PHP | 15,9 M/mes (Packagist) | Sandbox opcional + CVEs de escape |
| **Pug** | Node | 5,2 M/semana | JS inline por diseño |
| **Nunjucks** | Node | 3,9 M/semana | Riesgo documentado, sin sandbox |

<mark style="background: #FFB8EBA6;">La lectura operativa es que el objetivo medio de un programa de bug bounty corre Node, no Flask</mark>. Si solo te sabes la cadena de `__globals__`, llegas preparado para el motor equivocado. Y ahí la postura del proyecto decide si cobras: un reporte de "SSTI en EJS" se cierra citando la documentación del propio EJS.

## Los sitios donde aparece de verdad

La SSTI rara vez está en la plantilla de la página que estás mirando. Está donde alguien necesitó que **el contenido fuera configurable**:

- **Plantillas de email y notificaciones** — el caso del reporte de Uber ([[02 - Explotación de SSTI - Jinja2|nota 02]]): el input entra en un servicio y se renderiza en otro.
- **Generadores de PDF, facturas e informes** — el canal de salida es el PDF, no la respuesta HTTP, así que el oráculo es el documento. Cruza con [[00 - Introducción a HTML injection en generadores de PDF|PDF Injection]].
- **Personalización de marca** (*white-label*): footers, asuntos, mensajes de bienvenida.
- **Plataformas *low-code* y motores de reglas**, donde renderizar cadenas del usuario *es* el producto.

> [!important]+ El input y la respuesta no tienen por qué ser el mismo canal
> Es el error de método más caro del sub-tema. Si pruebas `{{7*7}}` en un campo y miras solo el HTTP `200`, te pierdes la SSTI que se evalúa en el email que llega tres segundos después. <mark style="background: #FF5582A6;">Pon el payload y luego mira **todas** las salidas</mark>: emails, PDFs, exportaciones, logs que puedas leer, webhooks. Ahí es donde están las que nadie ha reportado.

# SSTI, XSS y CSTI: tres cosas distintas

Las tres nacen de reflejar input, y se confunden constantemente:

| Qué pasa con `{{7*7}}` | Qué es | Dónde se ejecuta |
| - | - | - |
| Devuelve `49` | **SSTI** | Servidor |
| Devuelve el literal `{{7*7}}` en el HTML | [[00 - Introducción a XSS\|XSS]] u otra cosa | Nada se ejecutó |
| Devuelve el literal, pero un framework del navegador (Angular, Vue) lo evalúa después | **CSTI** (*client-side*) | Navegador |

<mark style="background: #8000E1A6;">El `49` es la firma</mark>: es la prueba de que hay un motor evaluando en el servidor. La CSTI es la trampa, porque el literal reflejado se *parece* a un fallo: el impacto ahí es equivalente a un XSS (sesión del usuario), no a un RCE (servidor entero). Comprobar **dónde** se evaluó decide si el hallazgo es *Critical* o *Medium*.

# Impacto: por qué es clase RCE

<mark style="background: #FFB86CA6;">La SSTI es una vulnerabilidad de clase RCE</mark>. Según el motor y el endurecimiento, escala desde fuga de información (configuración, claves, código fuente) y [[01 - Local File Inclusion (LFI)|lectura de ficheros]] hasta **ejecución remota de código** y el compromiso del servidor, porque el atacante acaba ejecutando en el lenguaje del back-end.

Un matiz que cambia la prioridad: en Flask, volcar la `SECRET_KEY` con `{{ config.items() }}` ya es un *account takeover* completo —las sesiones van firmadas, no cifradas— **sin crear un solo proceso**. Vale la pena probarlo antes que el RCE: mismo impacto crítico, cero telemetría.

# Cómo se organiza el sub-tema

1. [[01 - Identificación de SSTI|Identificación]] — confirmar e identificar el motor, con los dos agujeros del árbol de `7*7`.
2. Explotación por motor: [[02 - Explotación de SSTI - Jinja2|Jinja2]] (Python) y [[03 - Explotación de SSTI - Twig|Twig]] (PHP).
3. [[04 - Evasión de filtros y sandbox en SSTI|Evasión]] — filtros de caracteres y los CVE que han roto los dos sandboxes.
4. Node y .NET: [[05 - SSTI en motores de JavaScript y .NET|identificación y postura de cada proyecto]] y [[06 - Explotación de SSTI en motores de Node|explotación]].
5. [[07 - Prevención de SSTI|Prevención]] y [[08 - Arsenal de herramientas SSTI|arsenal]].
6. [[09 - Detección y telemetría de SSTI|Telemetría defensiva]] — qué ve el defensor y cuándo dejas de ser invisible.
7. [[10 - Playbook de SSTI|Playbook]] — el procedimiento completo, para cuando estás delante del objetivo.

> [!info]+ Fuentes
> - [OWASP WSTG — Testing for SSTI](https://owasp.org/www-project-web-security-testing-guide/v42/4-Web_Application_Security_Testing/07-Input_Validation_Testing/18-Testing_for_Server_Side_Template_Injection) · [PortSwigger — SSTI](https://portswigger.net/web-security/server-side-template-injection)
> - [Jinja](https://jinja.palletsprojects.com/) · [Twig](https://twig.symfony.com/) · [PayloadsAllTheThings — SSTI](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/Server%20Side%20Template%20Injection)
> - Descargas consultadas el 2026-12-27 en [npm registry API](https://api.npmjs.org/downloads/point/last-week/ejs), [PyPIStats](https://pypistats.org/packages/jinja2) y [Packagist](https://packagist.org/packages/twig/twig)

Lo primero en un objetivo real es confirmar la SSTI e identificar el motor: [[01 - Identificación de SSTI]].
