---
tags:
  - Web/Red-Team
  - Server-Side/SSTI
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El sucesor vivo de tplmap: 30+ motores, y un bloque de Capabilities que te da el techo del ataque en una sola petición"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Explotación con SSTImap]]"
Area: "[[SSTImap.base|SSTImap]]"
---

<mark style="background: #ADCCFFA6;">[`SSTImap`](https://github.com/vladko312/SSTImap) es el explotador de [[00 - Motores de plantillas e introducción a SSTI|Server-Side Template Injection]] de referencia</mark>: detecta la inyección, identifica el motor entre más de treinta, y —lo que de verdad lo hace valioso— **perfila qué puede hacer en él**. Escrito en Python 3 por vladko312, es el sucesor funcional de `tplmap`.

# Estado (verificado 2026-12-27)

| Dato | Valor |
| - | - |
| Última release | **v1.4 · 2026-08-25** |
| Estrellas | ~1.780 |
| Estado | ✅ Activo, incluido en Kali |
| Predecesor | [`epinna/tplmap`](https://github.com/epinna/tplmap) — <mark style="background: #FF5582A6;">Python 2, último push 2024-04-21</mark> |

> [!warning]+ `tplmap` aparece en writeups y ya no sirve
> Fue la herramienta original y sigue citada en cursos y guías. Está en **Python 2** y sin mantenimiento. <mark style="background: #FFB8EBA6;">Si una guía te dice `python tplmap.py`, está desactualizada</mark>: SSTImap la reemplaza con el mismo enfoque y soporte moderno. Y ojo con la ruta del repositorio — el correcto es `epinna/tplmap`; `epsylon/tplmap`, que circula en algunas listas, no existe.

# Por qué merece la pena aunque explotes a mano

La respuesta está en un bloque de su salida:

```text
[+] SSTImap identified the following injection point:
  Query parameter: name
  Engine: Twig
  Capabilities:
    Shell command execution: ok
    Bind and reverse shell: ok
    File write: ok
    File read: ok
    Code evaluation: ok, php code
```

> [!success]+ `Capabilities` es el techo del ataque, calculado por ti
> No es decoración: cada línea es el resultado de una sonda real contra el objetivo. Te dice <mark style="background: #FFB86CA6;">si puedes ejecutar comandos del SO o solo evaluar código del lenguaje, si puedes leer y escribir ficheros, y en qué lenguaje acabas</mark>.
>
> Esa información a mano cuesta una veintena de peticiones de tanteo, y cada una con el riesgo de una excepción en el log del cliente ([[09 - Detección y telemetría de SSTI|telemetría]]). <mark style="background: #8000E1A6;">Aunque pienses construir el `payload` a mano, pasa SSTImap primero solo por este bloque</mark>: te dice si merece la pena seguir y por dónde.
>
> El matiz de severidad que de aquí sale: *"Code evaluation: ok, php code"* sin *"Shell command execution"* significa que tienes ejecución en el lenguaje pero no comandos del SO — dos impactos distintos que un informe debe distinguir.

# Y por qué no basta

| Expectativa | Realidad |
| - | - |
| Identificar el motor con un filtro de por medio | <mark style="background: #FF5582A6;">No</mark>: sus sondas usan los `payloads` canónicos, que el filtro bloquea |
| Esquivar un `SandboxedEnvironment` | No: no conoce los CVE de escape |
| Mover tokens a `request.args` | No: esa técnica no está implementada |
| Encadenar `\|attr` y notación `[]` | No |
| Entender un JSON anidado sin ayuda | Solo si le pasas la petición cruda con `-r` |

<mark style="background: #FFB86CA6;">La frontera es nítida: SSTImap cubre el caso limpio</mark>. En cuanto hay filtro de caracteres o sandbox, el `payload` se construye a mano con las técnicas de la [[04 - Evasión de filtros y sandbox en SSTI|nota de evasión]]. Lo que sí hace es dejarte el trabajo previo hecho —motor identificado y gadget de partida— para que esa construcción manual no empiece de cero.

# Instalación

```shell-session
$ pipx install git+https://github.com/vladko312/SSTImap
$ sstimap --version
```

```shell-session
$ git clone --depth 1 https://github.com/vladko312/SSTImap && cd SSTImap
$ pip3 install -r requirements.txt
$ python3 sstimap.py --help
```

Está en Kali. <mark style="background: #FFB8EBA6;">La versión empaquetada puede ir por detrás de la v1.4</mark>; con un proyecto que añade motores en cada release, clonar compensa.

# Los motores que cubre

Más de treinta, incluyendo los que importan: Jinja2, Twig, Mako, Freemarker, Velocity, Smarty, Nunjucks, Handlebars, EJS, Pug, ERB, Slim, Thymeleaf, Razor, Dot, Dust y Marko, entre otros.

> [!important]+ Dónde encaja en el flujo
> El orden que rinde es: **`{{7*7}}` a mano** para confirmar que hay motor → **SSTImap** para identificarlo y perfilar capacidades → **a mano** para el `payload` final si hay filtro. <mark style="background: #8000E1A6;">Saltarse el primer paso significa lanzar decenas de sondas contra un endpoint que quizá no tenga motor ninguno</mark>; saltarse el segundo significa tantear capacidades que la herramienta te habría dado en una petición.

Los flags, la salida y cómo encadenarlo con el trabajo manual: [[01 - Explotación con SSTImap]].

> [!info]+ Fuentes
> Release y estado verificados contra la [API de GitHub](https://api.github.com/repos/vladko312/SSTImap) el 2026-12-27 · [repositorio y README de SSTImap](https://github.com/vladko312/SSTImap) · estado de [`epinna/tplmap`](https://github.com/epinna/tplmap).
