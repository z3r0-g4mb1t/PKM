---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Inclusion
  - Tipo/Playbook
Descripción: "El procedimiento completo: confirmar por diferencial en vez de por error, el oráculo de filter chains para la LFI ciega, y por qué fuera de PHP incluir no es ejecutar"
Fecha de actualización: 2026-12-29
Nota previa: "[[15 - Arsenal de herramientas para File Inclusion]]"
Nota siguiente:
Area: "[[File Inclusion.base|File Inclusion]]"
---

Esta nota encadena el sub-tema en el orden en que se usa contra un objetivo real. Tres cosas deciden el techo antes de escribir un payload:

1. <mark style="background: #ADCCFFA6;">**El lenguaje decide si incluir es ejecutar.**</mark> En PHP, incluir ejecuta. Fuera de PHP el bug se parte en dos: lectura arbitraria por un lado y ejecución por otro, y casi siempre solo tienes la primera.
2. **Confirma por diferencial, no por error.** Los mensajes verbosos ayudan, pero <mark style="background: #FFB86CA6;">todos los ataques funcionan a ciegas</mark>: un `wc -c` contra la baseline confirma la inclusión sin depender de que el servidor hable.
3. **Qué capa decodifica y qué capa normaliza** determina qué bypass funciona. El mismo `%252f` que atraviesa un proxy puede morir en el framework, y al revés.

# El flujo

```mermaid
flowchart TD
    A["1 · Descubrir el parámetro<br/>de ruta o de plantilla"] --> B["2 · Baseline + diferencial<br/>wc -c antes y después"]
    B --> C{"¿Cambia el tamaño?"}
    C -->|"No, idéntico"| D{"¿Hay filtro,<br/>o no hay sink?"}
    D -->|"filtro"| E["Bypass: traversal,<br/>encoding, normalización"]
    D -->|"sin sink"| Z["No hay inclusión aquí"]
    C -->|"Sí"| F["3 · ¿Qué stack?"]
    E --> F
    F -->|"PHP"| G["php://filter → código fuente<br/>→ filter chains → RCE"]
    F -->|"Java/Node/Python/.NET"| H["Lectura arbitraria.<br/>Ejecución solo por plantilla"]
    G --> I{"¿Se refleja<br/>el contenido?"}
    H --> I
    I -->|"No"| J["Oráculo de filter chains<br/>o /proc/self/*"]
    I -->|"Sí"| K["4 · Leer en orden:<br/>config → credenciales → claves"]
    J --> K
    K --> L["5 · A RCE: logs · upload<br/>· session · wrappers"]
    L --> R["6 · Reporte"]
    style F fill:#ffb86c
    style L fill:#ff5582,color:#fff
    style R fill:#8000e1,color:#fff
```

# Señales

| Lo que ves | Qué significa | A dónde va |
| - | - | - |
| `include(...): failed to open stream` o `Failed opening '...' for inclusion` | tu entrada **llega al sink**, y a menudo te da la ruta exacta | confirmado; usa la ruta para calibrar el traversal |
| La respuesta pesa varios KB **más** que la baseline | se leyó un fichero real | <mark style="background: #FFB86CA6;">confirmación sin depender de mensajes</mark> |
| Aparece `root:x:0:0:` | `/etc/passwd` leído, objetivo Linux | sigue por el stack |
| Aparece `[extensions]` o `[fonts]` | `C:\Windows\win.ini` leído, objetivo Windows | ídem, con rutas de Windows |
| Respuesta **idéntica** a la baseline con `../` | filtro, o el dato no llega al sink | el control de abajo lo distingue |
| `Allowed memory size exhausted` ante una cadena de `convert.iconv` | <mark style="background: #FF5582A6;">tienes el oráculo de filter chains</mark> | se lee cualquier fichero aunque no se refleje → [[11 - Detección y fuzzing automatizado\|11]] |
| El `include` ocurre pero el contenido **no** sale en la respuesta | LFI ciega | filter chains, o `/proc/self/fd/N` y `/proc/self/environ` |
| Llega una petición a tu Collaborator | RFI o SSRF confirmada | aunque no veas respuesta |
| `%2e%2e%2f` pasa pero `../` no | filtra la cadena literal, no la ruta normalizada | encoding simple basta |
| `..%252f` pasa pero `%2e%2e%2f` no | **doble decodificación**: hay dos capas | la de delante decodifica una vez → [[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies\|04]] |
| Añade siempre una extensión al final | el sink concatena | wrapper, truncamiento o un fichero que acabe así → [[01 - Local File Inclusion (LFI)\|01]] |
| Solo acepta rutas que empiecen por un directorio fijo | el sink lleva prefijo | hay que salir desde dentro: `dir/../../..` |
| Una ruta **absoluta** ignora el prefijo del servidor | `os.path.join` / `Path.Combine` / `path.resolve` descartan los segmentos anteriores al rooted path | documentado por Python, .NET y Node → [[03 - File Inclusion fuera de PHP - Java, Node, Python y .NET\|03]] |

> [!danger]+ Sin control, no hay oráculo
> <mark style="background: #FF5582A6;">Mide la baseline antes de nada</mark>: `curl -s "...?language=en" \| wc -c`. Sin ese número, una respuesta de 3 KB no te dice nada. Y para distinguir «hay filtro» de «no hay sink», pide un fichero que **sí** existe por la vía legítima (`?language=es`) y uno inventado (`?language=zzz`): si los dos responden igual, el parámetro no se usa para abrir nada y estás perdiendo el tiempo con bypasses.

# 1 · Dónde vive, y los sinks por lenguaje

Parámetros que nombran una vista, un idioma, una plantilla, un informe, un adjunto o un tema: `?page=`, `?lang=`, `?template=`, `?file=`, `?view=`, `?download=`, `?doc=`. En caja blanca:

| Lenguaje | Sinks a auditar |
| - | - |
| **PHP** | `include` · `require` · `include_once` · `require_once` · `file_get_contents` · `fopen` · `readfile` · `file` · `show_source` · `highlight_file` |
| **Node.js** | `fs.readFile` · `fs.readFileSync` · `res.sendFile` · `res.render` · `require()` |
| **Java** | `new FileInputStream` · `getResourceAsStream` · `RequestDispatcher.include` |
| **Python** | `open` · `flask.send_file` (sin `safe_join`) · `render_template` |
| **.NET** | `Response.WriteFile` · `Server.Execute` · `@Html.Partial` · `File.ReadAllText` |

# 3 · El stack decide el techo

| Stack | Lo que tienes | Ejecución |
| - | - | - |
| **PHP** | inclusión que **ejecuta** | directa; y `php://filter` convierte la ejecución en lectura de código fuente → [[05 - PHP wrappers I - php filter y disclosure de código\|05]] |
| **Java / Node / Python / .NET** | <mark style="background: #FFB8EBA6;">lectura arbitraria</mark>, no ejecución | solo si el sink es un **motor de plantillas** que renderiza lo incluido |
| **EJS** | `include()` devuelve HTML ya renderizado, resuelto relativo a la plantilla que llama | según cómo se interpole |
| **Pug** | incluir un fichero no-Pug **inserta su texto crudo** | lectura, no ejecución |

# 4 · Qué leer, y en qué orden

Con lectura arbitraria pero sin ejecución, el orden que convierte lectura en compromiso está en [[10 - De lectura arbitraria a compromiso total|10]]: fingerprint del despliegue → fichero de configuración → credenciales de base de datos → claves privadas y tokens → código fuente para encontrar el siguiente bug. <mark style="background: #8000E1A6;">El código fuente suele valer más que cualquier credencial</mark>, porque te da todos los demás sinks.

# 5 · A RCE

Por orden de fiabilidad: **wrappers de PHP** (`data://`, `expect://`, y las *filter chains* que escriben payload sin fichero intermedio) → [[06 - PHP wrappers II - RCE y filter chains|06]]; **LFI + subida** de un fichero benigno con payload dentro → [[08 - LFI + File Upload a RCE|08]]; **envenenamiento de logs** y `/proc/self/environ`; y **RFI**, que hoy es rara pero sigue existiendo → [[07 - Remote File Inclusion (RFI)|07]].

# 6 · Reporte

El parámetro, **la forma en que el código construye la ruta** (directa, con directorio, con prefijo o con extensión), el fichero leído como prueba mínima —`/etc/passwd` o `win.ini`, nunca un volcado de credenciales—, si es ciega y qué oráculo usaste, y el techo real: lectura o ejecución. Formato y severidad: `Red Team/Pentesting/11 - Documentación y reporting/06 - Cómo redactar un hallazgo.md`.

> [!warning]+ Lo que el defensor ve
> <mark style="background: #FF5582A6;">El error log de PHP es la señal más delatora de todo el sub-tema</mark>, y el oráculo de filter chains cuesta **cientos de peticiones por fichero**: es ruidoso por diseño. Si el engagement exige sigilo, declara ese coste antes de lanzarlo → [[13 - Telemetría y detección defensiva de File Inclusion|13]].

# Criterio de abandono

- La baseline y el fichero inventado responden **igual** → el parámetro no abre nada. No hay nada que sortear.
- Hay filtro y han caído las tres familias —traversal literal, encoding simple, doble decodificación— contra un `realpath` con verificación de prefijo → la corrección es la buena → [[14 - Prevención de File Inclusion|14]]. Documéntalo como control efectivo.
- Es ciega, el oráculo de filter chains no arranca (no es PHP, o la memoria no revienta) y `/proc/self/*` no es accesible → sin oráculo no hay lectura. Reporta lo que confirmaste por diferencial y cierra.
- Stack no-PHP, lectura confirmada y el sink **no** es un motor de plantillas → <mark style="background: #FFB8EBA6;">el techo es lectura arbitraria, y así se reporta</mark>. Buscar RCE ahí es perder horas; el valor está en qué se puede leer.
- Lectura funcionando pero sin configuración, credenciales ni código a mano → cambia de objetivo de lectura antes de abandonar: `/proc/self/environ`, los ficheros de sesión, el historial de shell y los logs de servicio.
- RFI descartada porque `allow_url_include` está apagado → es lo normal desde hace años. No insistas: la vía es wrapper local o subida.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a File Inclusion|00]] · [[01 - Local File Inclusion (LFI)|01 · las cuatro formas]] · [[02 - Bypasses de filtros - traversal, encoding y normalización|02 · bypasses]] · [[03 - File Inclusion fuera de PHP - Java, Node, Python y .NET|03 · fuera de PHP]] · [[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies|04 · capa de servidor]] · [[05 - PHP wrappers I - php filter y disclosure de código|05 · wrappers I]] · [[06 - PHP wrappers II - RCE y filter chains|06 · wrappers II]] · [[07 - Remote File Inclusion (RFI)|07 · RFI]] · [[08 - LFI + File Upload a RCE|08 · + upload]] · [[10 - De lectura arbitraria a compromiso total|10 · qué leer]] · [[11 - Detección y fuzzing automatizado|11 · detección]] · [[12 - Evasión de WAF y restricciones del servidor|12 · evasión]] · [[13 - Telemetría y detección defensiva de File Inclusion|13 · telemetría]] · [[14 - Prevención de File Inclusion|14 · prevención]] · [[15 - Arsenal de herramientas para File Inclusion|15 · arsenal]].
