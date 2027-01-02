---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Las opciones de SQLMap que de verdad cambian una extracción ciega, qué aporta ghauri exactamente, y el umbral a partir del cual conviene el script propio"
Fecha de actualización: 2026-12-14
Nota previa: "[[12 - MSSQL lectura de archivos]]"
Nota siguiente: "[[14 - Defensa contra Blind SQL Injection]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---

Escribir el [[03 - Diseño del oráculo booleano|oráculo]] y los [[05 - Optimización de la extracción|algoritmos de extracción]] a mano es imprescindible para entender la blind SQLi y para los casos raros. En el día a día se automatiza: las herramientas implementan exactamente lo que hemos construido —oráculo, bisección, paralelización— añadiendo reintentos, sesión reanudable y evasión.

# SQLMap contra blind

El flujo base sobre el endpoint vulnerable:

```shell-session
$ sqlmap -u "http://host/api/check-username.php?u=maria" -p u --batch --technique=B
$ sqlmap -u "..." -p u --batch --dbs
$ sqlmap -u "..." -p u -D amdonuts -T users -C username,password --dump
```

Las opciones que cambian el resultado en un caso ciego, no las que simplemente existen:

| Opción | Qué hace | Cuándo usarla |
| - | - | - |
| `--technique=B` / `T` | Restringe a boolean o a time | <mark style="background: #FFB8EBA6;">Siempre que sepas cuál es</mark>: recorta la detección a una fracción |
| `--prefix` / `--suffix` | Fija el contexto de cierre | **La de mayor impacto**: con el contexto resuelto a mano, encuentra lo que antes no veía |
| `--string` / `--not-string` | Fija el discriminante booleano | La página varía sola y la autocalibración falla |
| `--code=200` | El discriminante es el código HTTP | No hay texto estable que comparar |
| `--text-only` | Compara solo el texto, sin etiquetas | Mucho `<script>`/`<style>` ensuciando |
| `--time-sec 5` | El retardo del time-based | Subirlo con *jitter* alto; bajarlo acelera |
| `--threads 10` | Paraleliza la extracción | **Solo boolean**; en time, con mucho cuidado |
| `--no-cast` / `--hex` | Extracción sin `CAST` / en hexadecimal | Datos corruptos o con caracteres especiales |
| `--repair` | Reextrae las entradas corruptas | Hay celdas con caracteres desconocidos |
| `--proof` | Reverifica el hallazgo y escribe `proof.txt` | <mark style="background: #FF5582A6;">Antes de dar por buena cualquier blind</mark> |
| `--multi-bit` | Lee varios bits por petición | Reducir peticiones donde el canal lo permite |

> [!warning]+
> SQLMap advierte de algo que hay que tomarse en serio en time-based: <mark style="background: #FF5582A6;">*"do not stress the network connection during usage of time-based payloads"*</mark>. Demasiada concurrencia o una red inestable corrompen las mediciones y, con ellas, los datos extraídos — sin que nada avise: los datos simplemente salen mal. En time-based, `--threads 1` salvo que hayas comprobado que el servidor no encola las peticiones ([[07 - Diseño del oráculo temporal|el test de paralelización]]).

> [!important]+
> Dos cosas que ahorran más tiempo que cualquier ajuste de velocidad:
>
> **El fichero de sesión.** SQLMap guarda lo extraído en una base SQLite dentro de su directorio de salida; si el volcado se corta, al relanzar **reanuda** en lugar de empezar de cero. En una extracción ciega de una hora es la diferencia entre perder el trabajo o no. No uses `--flush-session` por costumbre.
>
> **`--proof`.** Reverifica el hallazgo con varias repeticiones por técnica y escribe un `proof.txt` con el veredicto, que puede decirte explícitamente que lo trates como falso positivo. <mark style="background: #8000E1A6;">Una blind reportada sin verificar es la forma más rápida de que un informe pierda credibilidad</mark>, porque es también la más fácil de que sea un falso positivo.

El detalle completo de cada fase está en las notas de la herramienta: [[03 - Tuning del ataque]], [[04 - El motor de detección de SQLMap]] y [[12 - OPSEC, verificación y falsos positivos]].

# `ghauri`: qué aporta exactamente

[`ghauri`](https://github.com/r0oth3x49/ghauri) está especializado en blind boolean y time. Dicho con precisión —y no como "la alternativa que a veces va mejor"—, tiene **tres opciones** que SQLMap no tiene y que resuelven tres problemas concretos:

| Opción | El problema que resuelve |
| - | - |
| `--fetch-using=between` | <mark style="background: #FFB86CA6;">El filtro bloquea `>` y `<`</mark>: cambia el algoritmo de extracción a `BETWEEN` de forma nativa, sin reescribir el payload |
| `--safe-chars="[]"` | El URL-encoding rompe la petición (parámetros con notación de corchetes) |
| `--confirm` | Revalida cada payload antes de extraer: reduce los falsos positivos de página inestable |

A cambio **no tiene** UNION, ni tamper scripts, ni lectura de ficheros, ni `--os-shell`, y cubre cuatro motores frente a los treinta y uno de SQLMap. <mark style="background: #ADCCFFA6;">No es una segunda opinión genérica: es la herramienta de tres casos concretos</mark>. El criterio detallado, con los síntomas que delatan cuándo cambiar, está en [[02 - Ghauri frente a SQLMap - criterio de elección]].

```shell-session
$ ghauri -u "http://host/api/check-username.php?u=maria" -p u --dbms=MSSQL --confirm --dbs --batch
```

# Burp y el trabajo acotado

Cuando ya sabes el contexto y solo quieres **un dato**, Intruder con *Grep - Extract* lo saca en N peticiones sin fichero de sesión ni huella de sqlmap; y para extracción ciega a volumen, **Turbo Intruder** despacha miles de peticiones en segundos con un `handleResponse` en Python que expresa oráculos que sqlmap no sabe formular. Desarrollado en [[01 - Burp Suite aplicado a SQL injection]].

# El criterio de elección

```mermaid
flowchart TD
    A[Blind confirmada a mano] --> B{¿El oráculo es<br/>contenido o tiempo?}
    B -- No: un campo JSON,<br/>un correo, una métrica --> H["Script propio<br/>oráculo + bisección"]
    B -- Sí --> C{¿Petición reproducible<br/>sin lógica?}
    C -- No: HMAC, nonce,<br/>más de 2 pasos --> H
    C -- Sí --> D["sqlmap acotado<br/>-p + --technique + --prefix"]
    D --> E{¿Extrae bien?}
    E -- Sí --> F["Volcar lo mínimo<br/>+ --proof"]
    E -- Falsos positivos --> G["ghauri --confirm"]
    E -- Filtro de operadores --> I["ghauri --fetch-using=between"]
    E -- Un solo dato --> J["Burp Intruder<br/>+ Grep-Extract"]
```

> [!important]+
> La regla que recorre el módulo: <mark style="background: #8000E1A6;">la herramienta es el acelerador, no el sustituto del conocimiento</mark>. SQLMap y ghauri fallan ante cuerpos de API complejos, oráculos no estándar y flujos multi-paso ([[07 - SQL Injection de segundo orden|segundo orden]], CSRF rotativo). Saber construir el oráculo a mano es lo que permite explotar cuando la herramienta no puede — y cuando no puede, lo más probable es que el problema sea **el contexto o el oráculo**, no el binario: eso se arregla con `--prefix`/`--suffix` y confirmación manual, no cambiando de herramienta.
>
> El arsenal transversal completo, incluyendo descubrimiento de parámetros y SAST: [[04 - Arsenal de herramientas para SQL injection]].

Para los ataques MSSQL-específicos ([[10 - MSSQL ejecución de comandos con xp_cmdshell|xp_cmdshell]], [[11 - MSSQL robo de hashes NetNTLM|NetNTLM]]), una vez confirmada la inyección suele ser más limpio pasar a `--sql-shell` de SQLMap o a `impacket-mssqlclient` y lanzar las consultas a mano, en lugar de depender de la automatización completa para cada paso.

El criterio de este diagrama, encadenado con el resto del procedimiento —canal, calibración, presupuesto y rama MSSQL— está en [[15 - Playbook de Blind SQL Injection]].

Para cerrar, la perspectiva defensiva: [[14 - Defensa contra Blind SQL Injection]].

> [!info]+ Fuentes
> - Opciones de SQLMap verificadas contra `lib/parse/cmdline.py`, `lib/core/defaults.py` y `lib/utils/prove.py` del repositorio [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28`.
> - Opciones propias de ghauri (`--fetch-using`, `--safe-chars`, `--confirm`) y sus límites (sin UNION, sin tamper, cuatro motores) verificados contra `ghauri/scripts/ghauri.py` y `ghauri/core/extract.py` de [r0oth3x49/ghauri](https://github.com/r0oth3x49/ghauri) `1.4.3`.
> - [Turbo Intruder](https://github.com/PortSwigger/turbo-intruder) (PortSwigger).
> - Consultado 2026-12-14.
