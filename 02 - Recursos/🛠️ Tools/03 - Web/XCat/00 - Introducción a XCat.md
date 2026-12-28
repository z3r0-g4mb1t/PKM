---
tags:
  - Web/Red-Team
  - XPath
  - Pentesting/Explotacion
  - Tipo/Introduccion
Descripción: "El único explotador de XPath injection que existe, dormido desde 2023: qué resuelve, qué significan sus 'features' y cómo instalarlo hoy"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Explotación con XCat y el relevo manual]]"
Area: "[[XCat.base|XCat]]"
---

<mark style="background: #ADCCFFA6;">[`XCat`](https://github.com/orf/xcat) es una CLI en Python, de Tom Forbes, que automatiza la detección y la explotación de [[05 - XPath ciega y basada en tiempo|blind XPath injection]]</mark>. Es, literalmente, **la única herramienta que hace eso**: no hay alternativa viva, y esa escasez es el primer dato operativo de esta nota.

# Estado real (verificado 2026-12-27)

| Dato | Valor |
| - | - |
| Último commit | **2023-01-11** |
| Último tag | **v1.2.0 · 2021-03-31** |
| Versión publicada en PyPI | <mark style="background: #FF5582A6;">**1.1.0**</mark>, `requires_python >=3.7` |
| Archivada | No — dormida, no cerrada |

> [!warning]+ Tres discrepancias en cuatro líneas, y las tres importan
> El repositorio tiene un tag `v1.2.0` que **nunca se publicó en PyPI**, donde sigue la `1.1.0`. Así que `pip install xcat` y `pip install git+https://github.com/orf/xcat` te dan **versiones distintas**. Y el último commit es de enero de 2023: <mark style="background: #FF5582A6;">cuatro años sin una sola corrección</mark>.
>
> La conclusión no es "no la uses" —sigue funcionando y su diseño es bueno—, sino: **instala desde git, no desde PyPI**, y asume que vas a terminar a mano. La alternativa clásica que citan los cheatsheets, [`xxxpwn`](https://github.com/feakk/xxxpwn), está **archivada** (solo lectura), así que tampoco hay plan B.

# Qué problema resuelve

Extraer un documento XML por un oráculo booleano son seis peticiones por carácter con búsqueda binaria, y decenas sin ella. Para un fichero de usuarios son miles. <mark style="background: #FFB86CA6;">XCat automatiza ese bucle</mark>, y además hace tres cosas que a mano cuestan tiempo:

1. **Detecta el contexto de inyección** y te lo dice con precisión (`function call - last string parameter - single quote`).
2. **Perfila las capacidades del motor** — y eso vale más que la extracción.
3. **Degrada con elegancia**: si hay canal out-of-band lo usa; si no, cae a la extracción booleana.

# La salida de `detect` es el verdadero producto

```shell-session
$ xcat detect http://target/index.php q q=BAR f=fullstreetname --true-string='!No Result'

function call - last string parameter - single quote
Detected features:
  substring-search: True
  doc-function: False
  oob-http: False
  xpath-2: False
  ...
```

> [!important]+ Esos `False` no son un fallo: son el diagnóstico correcto
> `doc-function: False`, `oob-http: False`, `xpath-2: False` significan que el objetivo es un motor **XPath 1.0** — PHP, lxml, Java o .NET— donde las funciones out-of-band sencillamente **no existen**. <mark style="background: #8000E1A6;">Mucha gente ve esos `False`, los interpreta como "la herramienta no pudo" y sigue probando `payloads` con `doc()` durante una hora</mark>.
>
> Dado el panorama de motores que recoge la [[00 - Introducción a XPath Injection|nota de introducción]], ese resultado es **el caso normal**: Saxon es minoría. Léelo como lo que es —el techo del ataque— y ajusta la expectativa: vas a extraer por oráculo, lentamente.

Y la primera línea, `function call - last string parameter - single quote`, te da <mark style="background: #FFB86CA6;">el contexto de inyección exacto sin haberlo tanteado tú</mark>: que la entrada cae dentro de una llamada a función, como último parámetro de cadena, delimitado por comilla simple. Eso te ahorra la mitad de la [[01 - Detección de XPath Injection|fase de detección manual]].

# Instalación en 2026

```shell-session
$ pipx install git+https://github.com/orf/xcat      # el tag v1.2.0
$ xcat --version
```

```shell-session
$ docker run --rm -it --network host python:3.11-slim \
    bash -c "pip install -q git+https://github.com/orf/xcat && xcat --help"
```

> [!warning]+ Por qué falla `pip3 install cython && pip3 install xcat`
> Son las instrucciones clásicas y chocan con tres cosas de los Python modernos: entornos gestionados externamente (**PEP 668**, que rechaza instalar en el Python del sistema), dependencias ancladas a versiones que ya no resuelven, y compilación de Cython contra APIs cambiadas. <mark style="background: #FFB86CA6;">`pipx` resuelve lo primero; un contenedor con Python 3.9-3.11 resuelve los tres</mark>.
>
> Y el criterio de parada: si pierdes más de diez minutos peleando con el entorno, pasa al [[01 - Explotación con XCat y el relevo manual|procedimiento manual]]. La herramienta no te va a ahorrar esos diez minutos.

# Los comandos

| Comando | Qué hace |
| - | - |
| `detect` | Detecta la inyección, el contexto y <mark style="background: #FFB86CA6;">perfila el motor</mark> |
| `run` | Vuelca el documento XML completo |
| `shell` | Consola interactiva: lanza expresiones XPath contra el objetivo |
| `injections` | Lista los tipos de inyección que conoce |
| `ip` | Muestra la IP que el objetivo ve — para el modo OOB |

<mark style="background: #8000E1A6;">`shell` es el comando infravalorado</mark>: te deja ejecutar `count(//user)` o `name(/*[1])` contra el objetivo sin construir el `payload` a mano, usando el contexto que `detect` ya resolvió. Es la forma más rápida de mapear el esquema antes de decidir qué extraer.

# Lo que no hace

| Expectativa | Realidad |
| - | - |
| Encontrar la inyección por ti | Necesita que le digas el parámetro vulnerable y el oráculo (`--true-string`) |
| Funcionar con un encoding a medida | No: su *feature-detection* es rígida |
| Entender una API con JSON anidado | No, y lleva cuatro años sin recibir soporte para eso |
| Ser discreto | `--concurrency` por defecto satura; bájalo a 1-2 |
| Tener alternativa si falla | <mark style="background: #FF5582A6;">No la hay</mark> |

Los flags, el modo out-of-band y el procedimiento manual que lo releva: [[01 - Explotación con XCat y el relevo manual]].

> [!info]+ Fuentes
> Estado del repositorio verificado contra la [API de GitHub](https://api.github.com/repos/orf/xcat) y la versión publicada contra la [API de PyPI](https://pypi.org/pypi/xcat/json), ambas el 2026-12-27 · [documentación de XCat](https://xcat.readthedocs.io/) · [writeup del autor sobre el modo OOB](https://tomforb.es/blog/exploiting-xpath-injection-vulnerabilities-with-xcat-1/) · estado de `xxxpwn` verificado en [su repositorio](https://github.com/feakk/xxxpwn).
