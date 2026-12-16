---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "Ghauri es el segundo explotador de SQLi del arsenal: especializado en blind, sin catálogo de payloads XML y con validación de cada inyección antes de extraer"
Fecha de actualización: 2026-12-14
Nota previa:
Nota siguiente: "[[01 - Detección y extracción con Ghauri]]"
Area: "[[Ghauri.base|Ghauri]]"
---

<mark style="background: #ADCCFFA6;">[`ghauri`](https://github.com/r0oth3x49/ghauri) es un explotador de SQL injection escrito desde cero en Python, sin heredar nada del diseño de [[00 - Introducción a SQLMap|sqlmap]]</mark>. No es un fork ni un wrapper: implementa su propia detección, su propio oráculo y su propio algoritmo de extracción. Versión actual **1.4.3**.

Importa tenerlo porque <mark style="background: #FFB86CA6;">cuando sqlmap falla contra una inyección a ciegas, no suele servir de nada insistir con más opciones: hace falta otra implementación</mark>. Ghauri es esa segunda implementación, y falla en sitios distintos.

# Qué cubre y qué no

Este es el dato que decide cuándo usarlo. Según el propio README del proyecto y el código:

| Capacidad | Ghauri | sqlmap |
| - | - | - |
| Boolean-based blind | Sí | Sí |
| Error-based | Sí | Sí |
| Time-based blind | Sí | Sí |
| Stacked queries | Sí | Sí |
| **UNION query** | <mark style="background: #FF5582A6;">No</mark> | Sí |
| **Inline query** | No | Sí |
| Out-of-band (DNS) | No | Sí |
| Motores soportados | 4 + MS Access (solo huella) | 31 |
| **Tamper scripts** | <mark style="background: #FF5582A6;">No</mark> | 85 + propios |
| Lectura/escritura de ficheros, `--os-shell` | No | Sí |
| Módulos non-SQL (NoSQL, SSTI, JWT…) | No | Sí |

El valor por defecto de `--technique` es `"BEST"`, que son precisamente las cuatro iniciales: **B**oolean, **E**rror, **S**tacked, **T**ime. No hay `U` porque no implementa UNION.

Motores: MySQL, Microsoft SQL Server, PostgreSQL, Oracle y Microsoft Access (este último solo para *fingerprint* en boolean-based).

> [!important]+
> La conclusión operativa es clara y conviene interiorizarla: <mark style="background: #8000E1A6;">ghauri **no sustituye** a sqlmap, lo complementa en una franja concreta</mark> — inyecciones ciegas sobre los cuatro motores grandes donde sqlmap da falsos positivos, se atasca o extrae datos corruptos. Para volcar por UNION, atacar el sistema de ficheros o evadir un WAF con tampers, sqlmap es la única opción de las dos.

# La diferencia de diseño

sqlmap prueba un [[04 - El motor de detección de SQLMap|catálogo de 367 payloads declarados en XML]] filtrado por `--level`/`--risk`. Ghauri no tiene catálogo: genera los payloads y, sobre todo, **recalibra la decisión sobre la marcha**.

Tres consecuencias prácticas:

1. **Menos peticiones en la fase de detección.** `--level` va de 1 a 3 (no de 1 a 5) y el espacio de prueba es mucho más pequeño. En un objetivo con *rate limiting* agresivo, esto importa más que la cobertura.
2. **Mejor comportamiento ante respuestas ruidosas.** <mark style="background: #FFB8EBA6;">Es su ventaja real</mark>: en aplicaciones cuya respuesta varía sola —tokens CSRF rotativos, timestamps, contadores, bloques de anuncios— la comparación estadística de sqlmap se degrada, mientras que ghauri reajusta su referencia conforme avanza.
3. **Menos cobertura.** Un contexto exótico que un `<boundary>` de sqlmap cubre, ghauri puede no encontrarlo nunca. Es el precio del diseño.

# Instalación

```shell-session
$ git clone --depth 1 https://github.com/r0oth3x49/ghauri.git
$ cd ghauri
$ python3 -m pip install --upgrade -r requirements.txt
$ python3 -m pip install -e .
$ ghauri --version
```

No está en los repositorios de las distros, así que el clon es la vía. `pipx install ghauri` funciona si prefieres aislarlo, y `--update` actualiza desde la propia herramienta.

# Primer uso

La superficie de opciones es deliberadamente parecida a la de sqlmap, lo que hace la transición trivial:

```shell-session
$ ghauri -u "http://host/vuln.php?id=1" --batch
$ ghauri -r req.txt --batch --dbs
$ ghauri -u "http://host/api?u=maria" --technique=T --time-sec=3 --batch
```

Comparten `-u`, `-r`, `-p`, `--data`, `--cookie`, `-H`, `--level`, `--technique`, `--threads`, `--time-sec`, `--string`, `--not-string`, `--code`, `--text-only`, `--prefix`, `--suffix`, `--dbms`, `--batch`, `--proxy`, `--random-agent`, `--delay`, `--retries`, `--flush-session`, `--fresh-queries`, y la familia de enumeración (`--dbs`, `-D`, `--tables`, `-T`, `--columns`, `-C`, `--dump`, `--count`, `--start`, `--stop`, `--banner`, `--current-db`, `--current-user`, `--hostname`, `--sql-shell`).

Y tiene tres opciones propias que no existen en sqlmap, que son la razón para tenerlo instalado:

| Opción | Qué hace |
| - | - |
| `--fetch-using=between` | Cambia el **operador de comparación** del algoritmo de extracción |
| `--safe-chars="[]"` | Excluye caracteres concretos del URL-encoding |
| `--confirm` | Revalida cada payload inyectado antes de darlo por bueno |

Están desarrolladas en [[01 - Detección y extracción con Ghauri]], porque son exactamente las que resuelven los casos donde sqlmap no llega.

> [!warning]+
> Es un proyecto de **un solo mantenedor**, con un ritmo de publicación irregular. No des por hecho que una ausencia de hallazgo significa que no hay inyección: <mark style="background: #FF5582A6;">ghauri es un segundo intento, no una segunda opinión autorizada</mark>. El orden correcto es siempre confirmar a mano primero, y usar las herramientas para extraer, no para decidir si hay vulnerabilidad.

Siguiente: cómo detecta y extrae, y las tres opciones que lo diferencian ([[01 - Detección y extracción con Ghauri]]).

> [!info]+ Fuentes
> - Versión `1.4.3` en `setup.py`; técnicas y motores soportados en el `README.md`; opciones y textos de ayuda en `ghauri/scripts/ghauri.py`. Repositorio [r0oth3x49/ghauri](https://github.com/r0oth3x49/ghauri), consultado 2026-12-14.

# Sesión y artefactos

Ghauri mantiene su propia caché reanudable, con la misma lógica que sqlmap pero en otra ruta:

```text
~/.ghauri/<host>/
├── session.sqlite    # puntos de inyección, huella y datos ya extraídos
├── log               # log de la ejecución
└── target.txt        # el objetivo
```

En modo multi-objetivo (`-m`) escribe en su lugar `~/.ghauri/output/results-<fecha>.csv` con los hallazgos consolidados. `--flush-session` **borra el directorio entero del objetivo** (`shutil.rmtree`), no solo invalida la caché: si quieres conservar el log de una ejecución anterior, cópialo antes.

<mark style="background: #FFB8EBA6;">Las dos herramientas usan ficheros de sesión independientes</mark>, así que alternar entre ellas no contamina resultados — pero tampoco comparte lo aprendido. Si sqlmap ya identificó el motor y el contexto, pásaselo a ghauri explícitamente con `--dbms` y `--prefix`/`--suffix` para ahorrarle la fase de descubrimiento.
