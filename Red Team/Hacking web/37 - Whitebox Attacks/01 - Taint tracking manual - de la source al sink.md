---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
Descripción: "La habilidad central del whitebox: seguir un dato del usuario desde su entrada hasta una función peligrosa y decidir si el saneamiento intermedio basta para ese sink"
Fecha de actualización: 2026-12-03
Nota previa: "[[00 - De whitebox pentesting a whitebox attacks]]"
Nota siguiente: "[[02 - Variant analysis - de un bug a toda su familia]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

El **taint tracking** (análisis de contaminación) es el corazón del whitebox attack: <mark style="background: #ADCCFFA6;">seguir un dato "contaminado" (controlado por el usuario) desde donde entra hasta donde se usa peligrosamente, y determinar si en el camino se neutralizó **de forma adecuada para ese uso**</mark>. Todo bug de inyección —SQLi, XSS, RCE, LFI, SSRF, SSTI, deserialización— es, en el fondo, el mismo patrón: *source → (¿sanitizer?) → sink*. Dominar este modelo te permite encontrarlos todos con una sola disciplina mental.

# Los tres elementos

- **Source** — por donde entra lo que controla el atacante: `$_GET`/`$_POST`/`$_REQUEST`, `request.args`/`request.body`, `req.query`/`req.params`, cabeceras, cookies, ficheros subidos, y —clave— **datos almacenados** que luego se reusan (*second-order*: lo que guardaste en la BD ayer y se renderiza hoy).
- **Sink** — la operación peligrosa: ejecución (`eval`, `exec`, `system`), consulta (`query`, `execute`), fichero (`include`, `open`, `readFile`), plantilla (`render_template_string`), salida HTML (`echo`, `innerHTML`), deserialización (`unserialize`, `pickle.loads`), petición de red (`requests.get`, `fetch`).
- **Sanitizer** — lo que debería neutralizar el dato **para ese sink**: parametrización en SQL, `htmlspecialchars`/escape contextual en HTML, allowlist en rutas, etc.

<mark style="background: #FFB86CA6;">El bug existe cuando una source alcanza un sink y el sanitizer del medio es inadecuado, ausente o eludible.</mark>

# Sink-first vs source-first (y por qué empezar por el sink)

Hay dos direcciones para recorrer el flujo:

- **Source → sink** (hacia delante): parto de la entrada y sigo a dónde va. Problema: hay **muchas** entradas y el grafo se ramifica enseguida.
- **Sink → source** (hacia atrás): parto de la función peligrosa y retrocedo a ver quién la alimenta. <mark style="background: #8000E1A6;">Casi siempre gana</mark>: hay **menos** sinks que sources, y un sink sin source contaminable se descarta en segundos.

El método sink-first en la práctica:

```shell-session
# 1) localizar los sinks de la clase que persigo (ejemplo: RCE en PHP)
$ grep -rniE "\b(eval|assert|system|exec|shell_exec|passthru|popen|proc_open)\s*\(" src/
# 2) por cada hit, retroceder: ¿qué variable entra? ¿de dónde viene? ¿se sanea?
```

# El trabajo real: propagación

Lo difícil no es encontrar el sink, es **seguir la variable** mientras cambia de nombre y cruza funciones y ficheros:

```php
$name = $_GET['name'];          // SOURCE
$slug = normalize($name);       // ¿normalize sanea? hay que leerla
$path = "/data/" . $slug;       // concatenación: taint se propaga
readfile($path);                // SINK (LFI/path traversal)
```

Para resolverlo hay que **leer `normalize()`**: si hace `preg_replace('/[^a-z]/','',$x)` corta el traversal; si hace `trim()` no sanea nada. <mark style="background: #FFB86CA6;">La taint se propaga por asignaciones, concatenaciones, parámetros de función, valores de retorno, propiedades de objeto y claves de array</mark>. Hay que cruzar las fronteras de función y de fichero manteniendo el rastro.

# La trampa del sanitizer equivocado

El error más fino y el que más separa al senior: <mark style="background: #FF5582A6;">un saneamiento **real** pero **para otro contexto**</mark>.

- `htmlspecialchars($x)` antes de meter `$x` en una **consulta SQL** → no protege nada (escapa `<>&"`, no `'`); sigue habiendo SQLi.
- `intval()` sí mata la SQLi si el valor debía ser entero — pero si luego se usa como texto en otro sink, puede no bastar.
- `addslashes()` contra SQL con `GBK`/multibyte → eludible por [[05 - Bypass de caracteres comunes|encoding]].
- Validar la **extensión** de un fichero no protege contra el **contenido** (ver [[05 - Validación de tipo - Content-Type y magic bytes|file upload]]).

Cada sink tiene su defensa correcta; un sanitizer de otra clase es *seguridad teatral* que un escáner marca como "ya saneado" y tú identificas como explotable.

# Checklist de taint para un candidato

Donde encaja este checklist dentro del recorrido completo —y qué cierra una candidata sin gastar más tiempo— está en [[09 - Playbook del whitebox attacks]].

1. ¿La variable del sink nace de una **source**? (si no, descartar)
2. ¿Hay **ruta alcanzable** desde fuera? (auth, routing, feature flag, código muerto)
3. ¿Qué transformaciones sufre? (leer **cada** función intermedia)
4. ¿El saneamiento es **el correcto para este sink**? (no "¿sanea algo?", sino "¿sanea *esto*?")
5. ¿Es eludible? (encoding, multibyte, doble decode, [[02 - Bypasses de filtros - traversal, encoding y normalización|normalización]])

> [!warning]+ Second-order: el taint que duerme
> El flujo no siempre es una petición: a veces guardas el dato en un sitio (BD, fichero, caché) y el sink está en **otra** petición que lo lee. El [[07 - SQL Injection de segundo orden|SQLi de segundo orden]] y el [[09 - Log Poisoning y envenenamiento de sesiones|log/session poisoning]] son esto. En código, trata también la **lectura de la BD** como una source si lo que hay almacenado pudo escribirlo un usuario.

> [!info]+ Fuentes
> - [OWASP — Source & Sink / Data Flow Analysis (Code Review Guide)](https://owasp.org/www-project-code-review-guide/)
> - [PortSwigger — Finding vulnerabilities in source code](https://portswigger.net/web-security)
