---
tags:
  - Web/Red-Team
  - Whitebox
  - Code-Injection
Descripción: "El catálogo de referencia del revisor: qué función grepear en cada lenguaje para cada clase de vulnerabilidad, porque cada sink habla su propio idioma"
Fecha de actualización: 2026-12-03
Nota previa: "[[02 - Variant analysis - de un bug a toda su familia]]"
Nota siguiente: "[[04 - Internals de framework I - Spring (Java)]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

El [[01 - Taint tracking manual - de la source al sink|taint tracking]] y el [[02 - Variant analysis - de un bug a toda su familia|variant analysis]] empiezan localizando el **sink**. Pero el sink habla un idioma distinto en cada lenguaje: el `eval` de PHP es el `pickle.loads` de Python es el `Runtime.exec` de Java. Esta nota es el **catálogo de referencia** que convierte "busco RCE" en un `grep` concreto. Tenerlo interiorizado es lo que permite auditar un repo nuevo en minutos en vez de horas.

# RCE — ejecución de código y comandos

| Lenguaje | Sinks de código | Sinks de comando |
| - | - | - |
| **PHP** | `eval`, `assert`, `create_function`, `preg_replace` con `/e`, `call_user_func` | `system`, `exec`, `shell_exec`, `passthru`, `popen`, `proc_open`, backticks |
| **Python** | `eval`, `exec`, `compile`, `__import__`, `pickle.loads`, `yaml.load` | `os.system`, `subprocess.*` con `shell=True`, `os.popen` |
| **Node/JS** | `eval`, `Function()`, `vm.runInContext`, `child_process.exec` | `child_process.exec/execSync` (sh), `spawn` con `shell:true` |
| **Java** | `ScriptEngine.eval`, `Runtime.exec`, `ProcessBuilder`, `ObjectInputStream.readObject` | `Runtime.getRuntime().exec`, `ProcessBuilder` |
| **.NET** | `Assembly.Load`, `CSharpCodeProvider`, `BinaryFormatter.Deserialize` | `Process.Start` |
| **Ruby** | `eval`, `instance_eval`, `send`, `Marshal.load`, `YAML.load` | `` `cmd` ``, `system`, `exec`, `%x()`, `open("|cmd")` |

<mark style="background: #FFB86CA6;">La deserialización insegura es un sink de RCE de pleno derecho</mark> (`readObject`, `pickle.loads`, `Marshal.load`, `BinaryFormatter`): tiene sub-tema propio en [[Deserialización.base|36]] / [[Deserialización avanzada.base|38]].

# SQLi — construcción de consultas

El sink no es "ejecutar SQL", es ejecutar SQL **construido por concatenación**:

- **Patrón vulnerable (todos los lenguajes)**: cadena SQL con `+`, `.`, interpolación (`f"... {x}"`, `"#{x}"`, `${x}`) de entrada.
- **PHP**: `mysqli_query`, `$pdo->query("..$x..")` (sin `prepare`). **Python**: `cursor.execute("..%s.." % x)` o f-string (lo seguro es `execute(sql, (params,))`). **Java**: `Statement.execute(concat)` (lo seguro es `PreparedStatement`). **Node**: `connection.query("..."+x)`. **ORMs**: `.raw()`, `.whereRaw()`, `extra()` → ver [[11 - Inyección en ORMs|inyección en ORMs]].

# Lectura/escritura de ficheros — LFI, path traversal

`include`/`require` (PHP → [[01 - Local File Inclusion (LFI)|LFI]]), `file_get_contents`, `fopen`, `readfile`; `open`, `pathlib`; `fs.readFile`, `fs.createReadStream`; `new File`, `FileInputStream`, `Files.read*`; `File.read`, `IO.read`. Sospechoso siempre que la ruta concatene entrada. Y antes de darlo por "solo lectura": fuera de PHP la semántica cambia por completo ([[03 - File Inclusion fuera de PHP - Java, Node, Python y .NET|inclusión fuera de PHP]]), empezando por el descarte de componentes previos ante una ruta absoluta en `os.path.join`, `Path.Combine` y `path.resolve`.

# SSRF — clientes de red

`curl_exec`, `file_get_contents(url)`; `requests.get`, `urllib.urlopen`, `httpx`; `fetch`, `axios`, `http.request`; `URL.openConnection`, `HttpClient`, `RestTemplate`; `Net::HTTP`, `open-uri`. Entrada controlando el host/URL = [[01 - Introducción a SSRF|SSRF]].

# Plantillas — SSTI

`render_template_string` (Jinja2), `Template(...).render` con entrada; Twig `createTemplate`; `Velocity`/`Freemarker` con input; `ejs.render`, `handlebars.compile` sobre datos de usuario. Entrada **en la plantilla** (no en el contexto) = [[00 - Motores de plantillas e introducción a SSTI|SSTI]].

# XSS — salida sin escapar

Servidor: `echo`/`print` de entrada en HTML, `|safe`/`{% autoescape false %}` (Jinja), `Html.Raw` (.NET), `raw`/`html_safe` (Rails). Cliente: `innerHTML`, `document.write`, `insertAdjacentHTML`, `eval`, `$(...).html()`, `dangerouslySetInnerHTML` → [[03 - XSS basado en DOM|DOM XSS]].

# Cómo usar este catálogo

El orden en que se consulta —qué se mira **antes** de grepear el primer `sink`— está en [[09 - Playbook del whitebox attacks]].

<mark style="background: #8000E1A6;">Elige la clase que persigues, grepea el sink de la columna del lenguaje objetivo, y a cada hit aplícale el [[01 - Taint tracking manual - de la source al sink|checklist de taint]]</mark>. Convertido en reglas Semgrep, este catálogo **es** tu [[08 - Arsenal del whitebox attacks|motor de variant analysis]].

> [!warning]+ El sink no basta: desactiva funciones y configuración
> Un sink presente no implica alcanzable: `disable_functions` de PHP puede capar `system`; un *sandbox* de plantilla puede bloquear el SSTI; `allow_url_include=Off` mata el [[07 - Remote File Inclusion (RFI)|RFI]]. Lee también la **configuración** (`php.ini`, flags de arranque), no sólo el código.

> [!info]+ Fuentes
> - [PayloadsAllTheThings — por clase de vulnerabilidad](https://github.com/swisskyrepo/PayloadsAllTheThings)
> - [OWASP — Code Review Guide (dangerous functions)](https://owasp.org/www-project-code-review-guide/)
