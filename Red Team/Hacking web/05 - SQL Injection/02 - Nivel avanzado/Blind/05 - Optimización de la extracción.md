---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Bisección, extracción bit a bit y paralelización: el límite teórico de un bit por petición y las tres formas de esquivarlo"
Fecha de actualización: 2026-12-10
Nota previa: "[[04 - Extracción de datos boolean-based]]"
Nota siguiente: "[[06 - Identificar SQLi basada en tiempo]]"
Area: "[[SQLi Blind.base|SQLi Blind]]"
---
El [[04 - Extracción de datos boolean-based|volcado lineal]] funciona pero es inviable: ~95 peticiones por carácter, miles en total. Dos algoritmos reducen eso a **~7 peticiones por carácter**, y el *multithreading* lo acelera aún más. <mark style="background: #FFB86CA6;">No es solo velocidad: menos peticiones significan menos ruido y más posibilidades de no disparar un WAF o un rate limit</mark>.

# El límite que marca el techo

Antes de optimizar conviene saber contra qué se compite. <mark style="background: #ADCCFFA6;">Un oráculo binario transmite exactamente **un bit** por petición</mark>. Para identificar un símbolo de un alfabeto de tamaño `A` hacen falta, como mínimo, `log₂(A)` peticiones:

| Alfabeto | `log₂(A)` | Peticiones/carácter, mínimo |
| - | - | - |
| 2 (un bit) | 1 | 1 |
| 10 (dígitos) | 3,32 | **4** |
| 16 (hex) | 4 | **4** |
| 95 (imprimible) | 6,57 | **7** |
| 128 (ASCII) | 7 | **7** |

La bisección y el bit a bit **alcanzan ese mínimo**: no hay un algoritmo que lo mejore. <mark style="background: #8000E1A6;">Por eso, una vez que bisecas, las tres únicas palancas que quedan son reducir el alfabeto, encontrar un canal con más de dos estados, y paralelizar</mark>. Lo demás es afinar márgenes.

# Bisección (búsqueda binaria)

En lugar de probar cada valor, se pregunta por **rangos**. La forma más corta y más difícil de filtrar usa una sola comparación:

```python
import sys

print("[*] Password = ", end='')
for i in range(1, length + 1):
    lo, hi = 32, 127                    # solo imprimibles
    while lo < hi:
        mid = (lo + hi) // 2
        if oracle(f"ASCII(SUBSTRING(password,{i},1)) > {mid}"):
            lo = mid + 1
        else:
            hi = mid
    print(chr(lo), end='')
    sys.stdout.flush()
print()
```

<mark style="background: #ADCCFFA6;">Cada pregunta descarta la mitad del espacio restante</mark>, así que localizar un carácter entre 96 valores cuesta 7 peticiones en lugar de hasta 95. La variante con `BETWEEN lo AND mid` es equivalente, pero introduce una palabra clave más que algunos WAF marcan; `>` es un operador y pasa más limpio.

La aritmética concreta, para una contraseña de 32 caracteres:

| Enfoque | Peticiones | Con 150 ms de latencia |
| - | - | - |
| Lineal, alfabeto 95 (media 48) | ~1.540 | ~3,9 min |
| Bisección, alfabeto 95 | **224** | **~34 s** |
| Bisección, alfabeto hex | **128** | **~19 s** |

# SQL-Anding (extracción bit a bit)

Otra vía igual de eficiente: como un carácter ASCII cabe en 7 bits, se extrae **bit a bit** con un AND a nivel de bits. La pregunta `(ASCII(...) & 2^p) > 0` revela si el bit `p` es 1:

```python
print("[*] Password = ", end='')
for i in range(1, length + 1):
    c = 0
    for p in range(7):          # 7 bits
        if oracle(f"ASCII(SUBSTRING(password,{i},1))&{2**p}>0"):
            c |= 2**p           # activa ese bit
    print(chr(c), end='')
    sys.stdout.flush()
print()
```

Para el carácter `9` (57 = `0111001`), siete preguntas reconstruyen el valor. <mark style="background: #FFB8EBA6;">También son ~7 peticiones por carácter</mark>. Su ventaja no es la velocidad por petición, sino la **independencia** de las preguntas.

| | Bisección | SQL-Anding |
| - | - | - |
| Peticiones por carácter | 7 (alfabeto 96) | 7 fijas, siempre |
| Aprovecha un alfabeto reducido | **Sí** (hex → 4) | No: siempre 7 bits |
| Preguntas de un carácter | **Dependientes** → secuenciales | **Independientes** → paralelizables |
| Tolerancia a un bit erróneo | Catastrófica (desvía el rango) | Local (un carácter mal) |

<mark style="background: #FF5582A6;">Esa última fila es decisiva en un entorno ruidoso</mark>: en bisección, una respuesta errónea manda la búsqueda a la mitad equivocada y **todo lo posterior de ese carácter sale mal**; en bit a bit, un fallo corrompe un solo bit y el carácter se detecta fácilmente como basura. Con `Unknown` bien tratado (ver [[03 - Diseño del oráculo booleano]]) el problema desaparece, pero es la razón por la que el bit a bit se percibe como más robusto.

# Multithreading: la gran aceleración

El cuello de botella es la latencia de red por petición, no el cómputo. Paralelizar es el siguiente salto, respetando las dependencias:

```python
from concurrent.futures import ThreadPoolExecutor

def char_at(i):
    c = 0
    for p in range(7):
        if oracle(f"ASCII(SUBSTRING(password,{i},1))&{2**p}>0"):
            c |= 2**p
    return chr(c)

with ThreadPoolExecutor(max_workers=8) as ex:
    print("".join(ex.map(char_at, range(1, length + 1))))
```

<mark style="background: #8000E1A6;">SQL-Anding es idóneo para máxima paralelización</mark>: todas las preguntas de todos los caracteres son independientes. La bisección paraleliza por carácter pero no dentro de uno — que ya es la mejora grande, porque el paralelismo útil está en el eje de los caracteres.

> [!warning]+
> Más hilos = más rápido, pero también **más ruidoso y más fácil de detectar/bloquear**. <mark style="background: #FF5582A6;">Ajusta la concurrencia al objetivo</mark>: contra un WAF agresivo o con rate limiting, baja a 1-2 hilos y añade `delay`. Y una consideración que se olvida: con muchos hilos, un `rate limit` por ventana deslizante empieza a devolver 429 y **todos** los hilos reciben `Unknown` a la vez; si el oráculo no reintenta, el resultado es basura silenciosa a mitad de la cadena.

# La tercera palanca: canales de más de dos estados

Si el canal distingue más de dos respuestas, cada petición transmite más de un bit y el techo se mueve. Casos reales:

- **Tres o más códigos HTTP** distinguibles (`200` / `404` / `500`) → `log₂(3) ≈ 1,58` bits por petición, un 58 % más de información.
- **Una longitud de respuesta controlable**: si consigues que la respuesta mida `N` bytes donde `N` depende del dato (p. ej. repitiendo una cadena `N` veces), lees el número entero de un tiro.
- **El orden de las filas**: con una inyección en `ORDER BY`, el orden en que salen los registros codifica el resultado de la condición — y con varias columnas, varios bits a la vez. Ver [[00 - Inyección en identificadores y cláusulas no parametrizables]].
- **Retardo proporcional** en un time-based: `WAITFOR DELAY` con una duración calculada a partir del dato (`'0:0:' + CAST(valor AS VARCHAR)`) devuelve un número, no un bit. Es la técnica que convierte un time-based de 7 peticiones por carácter en 1 — a costa de esperar más y de una medición muy frágil.
- **Exfiltración out-of-band**, que no es un oráculo en absoluto: se envía el dato completo en una sola petición. Cuando está disponible es siempre la mejor opción → [[09 - Exfiltración Out-of-Band por DNS]].

> [!info]+
> Estos son exactamente los algoritmos que [[SQLMap.base|SQLMap]] y `ghauri` implementan internamente; `--threads` controla la concurrencia y `--no-cast`/`--hex` afectan a cómo se construye la pregunta. SQLMap además estrecha el alfabeto dinámicamente según lo que ya ha visto. Escribir el oráculo y el algoritmo a mano es lo que permite extraer cuando la herramienta falla —contexto raro, filtro a medida, respuesta que requiere lógica de comparación propia—.

La extracción boolean cubre el caso con diferencia de contenido. Cuando **no hay ninguna** diferencia observable en la respuesta, el único canal que queda es el tiempo: [[06 - Identificar SQLi basada en tiempo]].

> [!info]+ Fuentes
> - [PortSwigger — Blind SQL injection](https://portswigger.net/web-security/sql-injection/blind) (extracción carácter a carácter y bisección)
> - [sqlmap — opciones de optimización](https://github.com/sqlmapproject/sqlmap/wiki/Usage#optimization) (`--threads`, predicción del charset)
