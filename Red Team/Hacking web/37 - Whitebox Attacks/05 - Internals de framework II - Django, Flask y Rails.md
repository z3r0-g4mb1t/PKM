---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
Descripción: "Los sinks propios de Django, Flask y Rails: raw ORM, SECRET_KEY como llave maestra, render_template_string y el Blade/ERB sin escapar"
Fecha de actualización: 2026-12-03
Nota previa: "[[04 - Internals de framework I - Spring (Java)]]"
Nota siguiente: "[[06 - Internals de framework III - Node, Laravel y .NET]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

Django, Flask y Rails son "seguros por defecto" en muchas cosas (ORM parametrizado, autoescape de plantillas), lo que engaña: <mark style="background: #ADCCFFA6;">sus bugs viven justo en los puntos donde el desarrollador **sale** del camino seguro</mark>, y en el valor único de su `SECRET_KEY`. Saber esos puntos es la diferencia entre auditar a ciegas y ir directo al grano.

# Django

- **ORM — las puertas traseras de SQLi**: el ORM parametriza, pero `.raw()`, `.extra()`, `RawSQL()` y `.annotate()` con `RawSQL` dejan concatenar. Grep: `\.raw\(`, `\.extra\(`, `RawSQL`.
- **Plantillas**: Django autoescapa, pero `mark_safe()`, el filtro `|safe` y `{% autoescape off %}` reintroducen [[01 - XSS Almacenado|XSS]]. El SSTI es raro (el motor es restringido), **salvo** que se use Jinja2.
- **`SECRET_KEY` = llave maestra**: firma cookies de sesión, tokens de reset de contraseña y CSRF. Si se filtra ([[05 - PHP wrappers I - php filter y disclosure de código|disclosure]], `/actuator`-equivalente, repo público, `DEBUG=True`), puedes **forjar** sesiones y tokens — el orden en que se persiguen esos ficheros desde una lectura arbitraria está en [[10 - De lectura arbitraria a compromiso total]]. Y si `SESSION_SERIALIZER = PickleSerializer`, una sesión forjada es <mark style="background: #FFB86CA6;">deserialización pickle → RCE</mark>.
- **`DEBUG=True`**: página de error con settings, trazas y, a veces, el `SECRET_KEY`. Bandera roja en producción.
- **Mass assignment**: `ModelForm` con `fields = '__all__'` enlaza todos los campos → [[01 - Parameter tampering y mass assignment|overposting]].

# Flask

Flask es minimalista, así que el riesgo suele venir del código que el dev añade:

- **SSTI**: <mark style="background: #FFB86CA6;">`render_template_string(user_input)` o `Template(user_input).render()`</mark> es RCE vía Jinja2:

```python
from flask import render_template_string
render_template_string("Hola " + request.args['name'])   # SINK → SSTI
# payload: {{ ''.__class__.__mro__[1].__subclasses__() ... }}  o  {{ config }}
```

- **`SECRET_KEY`**: la sesión de Flask es una cookie **firmada, no cifrada** (la lees con `flask-unsign` o decodificando base64). Con el `SECRET_KEY` la **forjas** → suplantas a cualquiera. Búscalo hardcodeado o filtrado.
- **Werkzeug debug (`debug=True`)**: la consola interactiva permite ejecutar Python; su PIN es derivable si tienes info del host → **RCE directo**.

# Rails

- **Mass assignment**: controlado con *strong params* (`params.require(:x).permit(:a,:b)`); si ves `permit!` o `Model.new(params[:x])` sin permit → overposting (el [[01 - Parameter tampering y mass assignment|bug de GitHub 2012]]).
- **SQLi**: el ORM es seguro salvo `where("name = '#{x}'")`, `find_by_sql`, `.order(params)`, `.pluck(params)` con interpolación.
- **SSTI/RCE por metaprogramación**: `render inline:` (ERB), y sobre todo `constantize`, `safe_constantize`, `send`/`public_send` con nombres de método/clase controlados → invocas métodos arbitrarios.
- **`secret_key_base` = RCE**: las cookies de Rails están firmadas (y en versiones modernas cifradas) con esta clave. Si se filtra, forjas una cookie de sesión; <mark style="background: #FFB86CA6;">en versiones que serializan la sesión con Marshal, la cookie forjada es deserialización → RCE</mark> (la cadena clásica de Rails). 
- **Plantillas**: `raw`, `html_safe`, `<%== %>` sin escapar → XSS.
- **YAML**: `YAML.load` (no `safe_load`) sobre entrada → instanciación de objetos → RCE.

# El patrón transversal: SECRET como llave maestra

<mark style="background: #8000E1A6;">En los tres frameworks, una clave secreta firma material de confianza (sesión, tokens), y filtrarla escala de "leer un fichero" a "suplantar a cualquiera" y a menudo a "RCE por deserialización"</mark>. Por eso, en whitebox, localizar **dónde vive y cómo se gestiona el secreto** (hardcodeado, en `.env`, en el repo, expuesto por `DEBUG`) es una de las primeras cosas que haces. Enlaza con la [[08 - Réplica del entorno y auditoría de dependencias|auditoría de configuración]] del sub-tema 35.

> [!warning]+ "Seguro por defecto" engaña al escáner y al junior
> Un SAST ve el ORM de Django/Rails y asume "no hay SQLi"; tú buscas las salidas (`.raw`, `#{}`). Ve el autoescape y asume "no hay XSS"; tú buscas `|safe`/`html_safe`. El valor del whitebox humano está exactamente en los puntos donde el framework fue **deliberadamente** evitado por el desarrollador.

> [!info]+ Fuentes
> - [Django — Security in Django](https://docs.djangoproject.com/en/stable/topics/security/) · [Flask — Security considerations](https://flask.palletsprojects.com/en/stable/web-security/)
> - [Rails — Securing Rails Applications (Guide)](https://guides.rubyonrails.org/security.html) · [PortSwigger — SSTI](https://portswigger.net/web-security/server-side-template-injection)
