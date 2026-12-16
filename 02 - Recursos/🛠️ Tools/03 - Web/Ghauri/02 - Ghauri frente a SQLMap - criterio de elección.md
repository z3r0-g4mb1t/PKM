---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "Cuándo cada una: matriz de decisión por tipo de objetivo, los síntomas que delatan que hay que cambiar de herramienta y cuándo ninguna de las dos sirve"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Detección y extracción con Ghauri]]"
Nota siguiente:
Area: "[[Ghauri.base|Ghauri]]"
---

"Usa sqlmap y si falla prueba ghauri" es un consejo inútil porque no dice **qué significa fallar** ni **qué mirar**. Esta nota da el criterio concreto: por síntoma observable, no por intuición.

# La matriz de decisión

| Situación | Herramienta | Por qué |
| - | - | - |
| Primera aproximación a una inyección confirmada | <mark style="background: #ADCCFFA6;">sqlmap</mark> | Más contextos (54 boundaries), más motores (31), más técnicas |
| Hay UNION disponible | **sqlmap, obligatorio** | ghauri no implementa UNION: perderías el canal más rápido |
| Hay WAF que hay que evadir | **sqlmap, obligatorio** | ghauri no tiene tampers ni bypass automático |
| Lectura de ficheros, `--os-shell`, UDF | **sqlmap, obligatorio** | ghauri no toca el sistema de ficheros |
| Motor raro (SQLite, DB2, ClickHouse, Snowflake…) | **sqlmap, obligatorio** | ghauri solo cubre MySQL, MSSQL, PostgreSQL y Oracle |
| Blind con respuesta **ruidosa** (CSRF, timestamps, contadores) | <mark style="background: #FFB86CA6;">ghauri</mark> | Recalibra la referencia sobre la marcha |
| sqlmap reporta inyección pero extrae datos corruptos | <mark style="background: #FFB86CA6;">ghauri `--confirm`</mark> | Revalida cada payload antes de extraer |
| El filtro bloquea `>` y `<` | <mark style="background: #FFB86CA6;">ghauri `--fetch-using=between`</mark> | Algoritmo nativo con `BETWEEN`, sin reescritura |
| Parámetros con notación de corchetes (`f[campo]=v`) | <mark style="background: #FFB86CA6;">ghauri `--safe-chars="[]"`</mark> | Encoding selectivo, no todo o nada |
| *Rate limiting* muy agresivo | <mark style="background: #FFB86CA6;">ghauri</mark> | `--level` 1-3 frente a 1-5: mucho menos volumen de detección |
| API con firma HMAC, flujo multi-paso, oráculo no estándar | **Ninguna** | Script propio ([[01 - Oráculos no convencionales\|oráculos no convencionales]]) |

# Los síntomas, uno a uno

## "sqlmap dice que es vulnerable pero no saca nada"

```text
[INFO] the back-end DBMS is MySQL
[WARNING] in case of continuous data retrieval problems you are advised to try a switch '--no-cast'
[WARNING] unable to retrieve the banner
```

Tres causas por orden de probabilidad, y su prueba:

1. **Falso positivo por página inestable.** Prueba: lanza `--proof`. Si el veredicto dice que reproduce un diferencial pero no puede ejecutar SQL, es falso positivo y ghauri tampoco va a servir. <mark style="background: #FF5582A6;">Cambiar de herramienta no arregla un falso positivo</mark>.
2. **El canal está bloqueado.** Prueba: `-v 3` y mira si los payloads de extracción (los que llevan `MID`, `ORD`, `CAST`) reciben un código distinto al de los de detección. Si sí, hay un filtro que deja pasar la condición pero no la consulta: ahí la respuesta es tamper o `--fetch-using=between` de ghauri.
3. **Problema de casteo o codificación.** Prueba: `--no-cast` y `--hex` en sqlmap. Si eso lo arregla, no hace falta ghauri.

## "la extracción devuelve caracteres corruptos"

Síntoma: datos con el marcador de carácter desconocido, o cadenas con huecos. En sqlmap, `--repair` reextrae esas entradas y `--binary-fields` trata una columna como binaria. Si tras eso sigue corrupto, es que el oráculo no es fiable: ahí <mark style="background: #8000E1A6;">ghauri con `--confirm` suele ser la solución</mark>, porque revalida cada decisión en vez de confiar en una calibración inicial.

## "funciona 40 peticiones y luego nada"

Casi nunca es la herramienta: es la **sesión** o el *rate limiting*. Antes de cambiar de herramienta:

- `--safe-req=login.txt --safe-freq=10` en sqlmap reautentica periódicamente ([[08 - Segundo orden y flujos multi-paso|flujos multi-paso]]).
- Comprueba a mano qué devuelve el servidor tras N peticiones: si es una página de cortesía con código 200, es *rate limiting* blando y ninguna de las dos herramientas lo va a resolver sola — toca `--delay`.

## "ninguna de las dos detecta nada, pero yo lo he confirmado a mano"

El caso más común, y casi siempre es el **contexto**. Las dos herramientas prueban boundaries; si el tuyo no está en la lista, no lo encuentran. La solución no es cambiar de herramienta sino **dárselo hecho**:

```shell-session
$ sqlmap -r req.txt -p q --prefix="%'))" --suffix="-- -" --dbms=MySQL --technique=B -v 3
$ ghauri  -r req.txt -p q --prefix="%'))" --suffix="-- -" --dbms=MySQL --technique=B
```

<mark style="background: #FFB8EBA6;">Con `--prefix`/`--suffix` correctos, las dos herramientas funcionan donde antes ninguna encontraba nada</mark>. Es, con diferencia, el ajuste de mayor rendimiento del arsenal, y es imposible de acertar sin haber confirmado la inyección a mano primero.

# Lo que ninguna de las dos hace

> [!important]+
> Hay una frontera que no se cruza con opciones, y reconocerla pronto ahorra horas:
> - **El oráculo no es contenido ni tiempo.** Un cambio en el número de elementos de un JSON, en una métrica, en un correo que llega o no llega. Son [[01 - Oráculos no convencionales|oráculos no convencionales]] y requieren `def oracle(q) -> bool` propio.
> - **La petición no es reproducible sin lógica.** Firma HMAC sobre el cuerpo completo, nonce encadenado, cifrado de extremo a extremo. `--eval` y `--preprocess` de sqlmap cubren casos simples; más allá, cliente propio.
> - **El flujo tiene más de dos pasos.** `--second-req` cubre A→B, no A→B→C.
> - **La inyección está en un identificador y el contexto cambia la semántica.** `ORDER BY`, nombres de tabla, cláusulas no parametrizables: ver [[00 - Inyección en identificadores y cláusulas no parametrizables]].
>
> En esos cuatro casos, el tiempo invertido en pelear con opciones es tiempo perdido. Un oráculo propio en Python con [[05 - Optimización de la extracción|bisección y paralelización]] son veinte minutos y funciona siempre.

# Resumen operativo

> [!success]+
> <mark style="background: #8000E1A6;">sqlmap es la herramienta; ghauri es el segundo intento con tres razones concretas</mark> (`--confirm` para falsos positivos, `--fetch-using=between` para filtros de operadores, `--safe-chars` para encoding), y el script propio es el recurso para cuando el objetivo no encaja en el modelo de ninguna de las dos. El error que hay que evitar es tratar a ghauri como una segunda opinión genérica: si sqlmap no encuentra nada, lo más probable es que el problema sea el contexto o el oráculo, y eso se arregla con `--prefix`/`--suffix` y confirmación manual, no cambiando de binario.

El criterio transversal de todo el arsenal de SQLi, incluyendo descubrimiento y SAST, está en [[04 - Arsenal de herramientas para SQL injection]].

> [!info]+ Fuentes
> - Capacidades y limitaciones de ghauri contrastadas contra su `README.md`, `setup.py` (`1.4.3`), `ghauri/scripts/ghauri.py` y `ghauri/core/extract.py`: [r0oth3x49/ghauri](https://github.com/r0oth3x49/ghauri), consultado 2026-12-14.
> - Capacidades de sqlmap contrastadas contra [sqlmapproject/sqlmap](https://github.com/sqlmapproject/sqlmap) `1.10.12.28` (`plugins/dbms/`, `data/xml/`, `tamper/`, `lib/parse/cmdline.py`), consultado 2026-12-14.
