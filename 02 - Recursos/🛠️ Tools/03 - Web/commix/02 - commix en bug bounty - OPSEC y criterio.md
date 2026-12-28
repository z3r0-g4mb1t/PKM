---
tags:
  - Web/Red-Team
  - Command-Injection
  - Pentesting/Explotacion
  - OPSEC
Descripción: "Cuándo lanzarlo y cuándo no: las cuatro opciones que violan alcance por defecto y el coste en telemetría de cada modo"
Fecha de actualización: 2026-12-27
Nota previa: "[[01 - Detección y explotación con commix]]"
Nota siguiente: ""
Area: "[[commix.base|commix]]"
---

La [[01 - Detección y explotación con commix|nota anterior]] cubre qué hace cada flag. Esta cubre la decisión previa: <mark style="background: #ADCCFFA6;">si lanzarlo, con qué recorte, y qué queda escrito en el log del cliente</mark>. Es la parte que ninguna documentación de herramienta trae, porque depende del contrato, no del software.

# Las cuatro opciones que violan alcance por defecto

Son legítimas en un pentest con autorización amplia y problemáticas en casi cualquier programa de bug bounty. Conviene tenerlas identificadas **antes** de escribir el comando:

| Opción | Qué hace realmente | Por qué es un problema |
| - | - | - |
| `--passwords` | Vuelca los **hashes de contraseña** del sistema | <mark style="background: #FF5582A6;">Exfiltración masiva de credenciales</mark>; cierra el reporte en la mayoría de programas |
| `--all` | *"Retrieve everything"* | Lo anterior y más, de golpe y sin que lo hayas decidido |
| `--file-write` | Escribe un fichero en el servidor | <mark style="background: #FF5582A6;">Artefacto permanente</mark> con `mtime`, dueño y hash |
| `--oob` sin `--oob-server` | Usa el **interactsh público de `oast.fun`** | Los metadatos del objetivo del cliente salen a un tercero |

> [!danger]+ La de `--oob` es la que se escapa a casi todo el mundo
> El resto se reconocen como peligrosas por el nombre. `--oob` no: parece una opción de conectividad. Pero el propio proyecto advierte que, con el servidor por defecto, <mark style="background: #FF5582A6;">los metadatos de interacción de tu objetivo **salen de tu red**</mark> — y eso incluye nombres de host internos resueltos por el DNS del cliente.
>
> Bajo un acuerdo de confidencialidad, eso es una fuga del cliente a una infraestructura de terceros que tú no controlas. La solución es de una línea: levanta tu `interactsh-server` en un VPS propio y pásalo con `--oob-server`. Si no puedes, no uses `--oob` y acepta trabajar con el oráculo temporal.

# El coste en telemetría, modo por modo

Lo que cada modo deja en el lado del cliente ([[13 - Telemetría y caza en Linux|telemetría de Linux]] y [[12 - Command injection en Windows|de Windows]]):

| Modo | Peticiones | Procesos creados | Ficheros |
| - | - | - | - |
| `--os-cmd="id"` acotado con `-p` | <mark style="background: #FFB86CA6;">Decenas</mark> | 1-2 | 0 |
| `--technique=T` ciego, 32 caracteres | Cientos | <mark style="background: #FF5582A6;">Uno por carácter</mark> | 0 |
| `--os-shell` | Variable | Uno por comando | 0 |
| `--os-shell --pty` | Variable | Varios + shell persistente | 0 |
| `reverse_tcp` / `bind_tcp` | — | <mark style="background: #FF5582A6;">Proceso + conexión saliente</mark> | 0 |
| `--file-write` | Pocas | 1-2 | <mark style="background: #FF5582A6;">1 permanente</mark> |
| `--level=3` sin `-p` | Miles | Muchos | 0 |

> [!important]+ La extracción ciega es un `execve` por carácter
> Es la observación que cambia cómo se usa la herramienta. Cada petición del oráculo temporal ejecuta un comando en el objetivo: extraer un hash de 32 caracteres con `--technique=T` significa <mark style="background: #8000E1A6;">varios cientos de procesos hijos de `php-fpm` en la telemetría del cliente, en pocos minutos</mark>.
>
> Ninguna cantidad de `--tamper` cambia eso: el tamper evade el **WAF**, no el EDR. Si el objetivo tiene auditoría de `execve` o un agente de EDR, la extracción ciega automatizada es la actividad más visible que vas a generar en todo el engagement. Declárala por adelantado o hazla a mano, en serie y con los datos mínimos.

# El criterio: commix o a mano

```text
¿Has confirmado el vector a mano?
├── No  → hazlo primero. Un "no encontrado" de commix no es un "no vulnerable".
└── Sí
    ├── ¿La salida se refleja?       → a mano. Dos peticiones y tienes la PoC.
    ├── ¿Es ciega y necesitas datos? → commix: aquí es donde gana de verdad.
    ├── ¿Hay WAF?                    → --tamper, acotado, con delay y jitter.
    └── ¿Contexto raro (JSON anidado,
        doble encoding, 2.º orden)?  → a mano; commix falla ahí.
```

<mark style="background: #FFB86CA6;">El punto dulce de commix es exactamente uno: inyección ciega confirmada de la que necesitas extraer datos</mark>. Para confirmar, el trabajo manual es más rápido y más silencioso; para contextos exóticos, es la única vía.

| Situación | Herramienta |
| - | - |
| Confirmar que hay inyección | A mano: `; sleep 5` y mide |
| PoC para el reporte | A mano, o `--os-cmd="id"` |
| Extraer datos de una inyección ciega | <mark style="background: #FFB86CA6;">commix con `--threads`</mark> |
| `execve` con array (sin shell) | Ninguna de las dos → [[11 - Argument injection\|argument injection]] |
| Filtro de caracteres a medida | A mano → [[05 - Bypass de caracteres en blacklist\|notas 04-07]] |

# Antes de pulsar enter

1. **Lee el alcance del programa.** Busca si menciona explícitamente herramientas automatizadas, límite de peticiones o prohibición de extraer datos.
2. **Acota con `-p`.** Siempre. Sin `-p` prueba todos los parámetros.
3. **Fija la técnica.** Si confirmaste con `sleep`, `--technique=T` y nada más.
4. **Pon `--delay` y `--jitter`.** Medio segundo y variación hacen la diferencia entre una ráfaga y tráfico.
5. **Pasa por Burp con `--proxy`.** <mark style="background: #8000E1A6;">Así ves el `payload` exacto que genera</mark> y puedes reproducirlo a mano en el reporte — un triador agradece una petición de Repeater mucho más que "lo hizo commix".
6. **Usa `--proof`.** Reportar un falso positivo cuesta reputación.
7. **Si escribiste algo, bórralo y decláralo** con ruta y hash.

> [!success]+ El comando por defecto, para copiar
> ```shell-session
> $ commix -r req.txt -p PARAM --technique=T --threads=5 \
>          --delay=0.5 --jitter --proxy=http://127.0.0.1:8080 \
>          --batch --proof --os-cmd="id"
> ```
> Acotado, con la técnica fijada, ritmo humano, visible en Burp, verificado y sin abrir shell. <mark style="background: #FFB86CA6;">Si este comando no encuentra nada, el siguiente paso es volver a la mano, no subir `--level`</mark>.

# Y lo que commix no arregla

| Síntoma | Causa real |
| - | - |
| "No detecta nada y yo sé que hay inyección" | El contexto: JSON anidado, segundo orden, o la entrada va a `execve` con array |
| "Detecta pero no extrae" | El oráculo no discrimina, o el *rate limit* está rompiendo la medición |
| "El `payload` funciona a mano pero no por commix" | Una de las transformaciones automáticas lo rompe → `--skip-urlencode`, `--skip-calc`, `--skip-subst` |
| "Funcionaba con la versión antigua" | <mark style="background: #FF5582A6;">v4.2 renombró o eliminó opciones</mark>; revisa `--help` |

> [!info]+ Fuentes
> Advertencias de alcance y comportamiento OOB: [README de commix](https://github.com/commixproject/commix/blob/master/README.md) y [notas de la release v4.2](https://api.github.com/repos/commixproject/commix/releases/latest) · opciones: [wiki de uso](https://github.com/commixproject/commix/wiki/Usage). Consultado 2026-12-27.
