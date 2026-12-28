---
tags:
  - Web/Red-Team
  - XPath
  - Pentesting/Explotacion
Descripción: "Extraer con un oráculo booleano cuando la respuesta no refleja el dato, y la trampa de comparación de XPath 1.0 que rompe la búsqueda binaria ingenua"
Fecha de actualización: 2026-12-27
Nota previa: "[[04 - Exfiltración avanzada (schema walking)]]"
Nota siguiente: "[[06 - Evasión de filtros y WAF en XPath]]"
Area: "[[XPath Injection.base|XPath Injection]]"
---

Cuando la aplicación **no refleja** el resultado de la consulta —solo responde distinto según devuelva algo o nada— estamos en **blind XPath injection**. Se extrae el documento carácter a carácter usando un oráculo booleano, exactamente como en la [[01 - Introducción a Blind SQL Injection|blind SQLi]]. Y si ni siquiera hay diferencia visible en la respuesta, queda el tiempo — con todas sus reservas.

# El oráculo booleano

El patrón: una acción responde distinto según la consulta tenga éxito. En un tablón de mensajes, un usuario válido devuelve `Message sent!` y uno inválido `User not found`. <mark style="background: #ADCCFFA6;">Esa diferencia observable es el oráculo</mark>. Se confirma la inyección forzando `true`:

```xpath
invalid' or '1'='1   →   /users/user[username='invalid' or '1'='1']
```

El usuario no existe, pero el `or '1'='1'` hace que la consulta devuelva datos → `Message sent!` → vulnerable.

> [!important]+ Valida el oráculo con dos controles antes de automatizar
> ```text
> Control positivo:  invalid' or '1'='1   → debe dar el lado "hay resultado"
> Control negativo:  invalid' or '1'='2   → debe dar el lado "no hay resultado"
> ```
> <mark style="background: #FF5582A6;">Si ambos dan lo mismo, no hay oráculo</mark> y cualquier bucle que lances después medirá ruido. Es el mismo rigor del [[03 - Diseño del oráculo booleano|diseño del oráculo en blind SQLi]], y la causa número uno de extracciones que "no encuentran nada".

# La trampa de XPath 1.0 que invalida la búsqueda binaria ingenua

Aquí hay un error que arrastran casi todos los cheatsheets, y que conviene entender antes de escribir una línea de script. La optimización obvia para pasar de ~70 peticiones por carácter a ~7 es comparar en vez de igualar:

```xpath
invalid' or substring(/users/user[1]/username,1,1)>'m' and '1'='1     ← ❌ NO FUNCIONA
```

<mark style="background: #FF5582A6;">En XPath 1.0 esto es **siempre falso**, y no por culpa de ningún filtro</mark>. La especificación es explícita: cuando ninguno de los dos operandos de `<`, `<=`, `>` o `>=` es un node-set, se comparan *"by converting both objects to numbers and comparing the numbers according to IEEE 754"*. Y `number()` sobre una cadena no numérica produce <mark style="background: #8000E1A6;">*"any other string is converted to NaN"*</mark>. Resultado: `NaN > NaN` es falso, siempre. Tu búsqueda binaria responde "no" a todo y concluyes que el valor no existe.

> [!warning]+ La asimetría que hay que memorizar
> | Operador | Cómo compara en XPath 1.0 | ¿Sirve con cadenas? |
> | - | - | - |
> | `=` / `!=` | Si ninguno es booleano ni número, convierte **ambos a cadena**: *"Two strings are equal if and only if they consist of the same sequence of UCS characters"* | <mark style="background: #FFB86CA6;">✅ Sí</mark> |
> | `<` `<=` `>` `>=` | Convierte **ambos a número**, siempre | <mark style="background: #FF5582A6;">❌ No: NaN</mark> |
>
> Y un detalle de precedencia que muerde: `=` y `!=` ligan **más flojo** que los relacionales, y los operadores son asociativos por la izquierda — por eso `3 > 2 > 1` es `(3 > 2) > 1`, es decir `true > 1`, es decir `1 > 1`, es decir **falso**.

## El primitivo correcto: convertir el carácter a número

La solución se construye con funciones que sí existen en 1.0. `substring-before()` devuelve la parte de la cadena anterior a la primera aparición del separador, y `string-length()` cuenta caracteres: <mark style="background: #ADCCFFA6;">juntas convierten un carácter en su **índice dentro de un charset**, que ya es un número comparable</mark>.

```xpath
string-length(substring-before('_abcdefghijklmnopqrstuvwxyz0123456789',
                               substring(/users/user[1]/username,1,1)))
```

Para `'a'` devuelve `1`, para `'b'` devuelve `2`, para `'0'` devuelve `27`. Y ahora la comparación numérica **sí** funciona:

```xpath
invalid' or string-length(substring-before('_abcdefghijklmnopqrstuvwxyz0123456789',
    substring(/users/user[1]/username,1,1))) > 13 and '1'='1
```

> [!important]+ Por qué el charset empieza por `_`
> Es un centinela, no un capricho. Si el carácter buscado **no está** en el charset, `substring-before` devuelve la cadena vacía y `string-length` da **0** — indistinguible del primer carácter del charset. <mark style="background: #FF5582A6;">Poniendo un carácter de relleno en la posición 0, "índice 0" pasa a significar inequívocamente "no está en mi charset"</mark>, que es información útil: te dice que amplíes el alfabeto en vez de dar el valor por terminado.

Con eso, el coste por carácter baja de ~37 peticiones (charset lineal) a **6** (`log₂ 37`). En un valor de 32 caracteres, de 1.184 peticiones a 192.

# Exfiltrar el esquema

A diferencia del caso in-band, en ciego no vemos el XML: primero reconstruimos su **estructura** con funciones XPath.

```xpath
# Longitud del nombre del nodo raíz (comparación NUMÉRICA: aquí '>' sí vale)
invalid' or string-length(name(/*[1]))>4 and '1'='1

# Nombre carácter a carácter (igualdad de cadenas: aquí '=' sí vale)
invalid' or substring(name(/*[1]),1,1)='u' and '1'='1     → root = "users"

# Nº de hijos de un nodo
invalid' or count(/users/*)=3 and '1'='1
```

<mark style="background: #8000E1A6;">Regla mnemotécnica: `string-length()` y `count()` devuelven números, así que con ellos usa `>`; `substring()` y `name()` devuelven cadenas, así que con ellos usa `=` (o el truco de `substring-before`)</mark>.

Direccionando cada hijo (`/users/*[1]`, `/users/*[2]`…) y repitiendo, se reconstruye todo el árbol (`users` → `user` → `username`, `password`, `desc`).

# Exfiltrar los datos

Conocido el esquema, se apunta al dato concreto:

```xpath
# Longitud del valor  (numérico → binaria directa)
invalid' or string-length(/users/user[1]/password)>30 and '1'='1

# Valor carácter a carácter (igualdad)
invalid' or substring(/users/user[1]/password,1,1)='2' and '1'='1
```

Optimización gratuita cuando el dato es un **hash**: su alfabeto es solo `0-9a-f` (16 caracteres, 4 peticiones por carácter con binaria) y su longitud es conocida de antemano (32 para MD5, 40 para SHA-1, 64 para SHA-256). <mark style="background: #FFB86CA6;">No gastes peticiones averiguando la longitud de un MD5</mark>; y la propia longitud te identifica el algoritmo para el ataque posterior con [[00 - Introducción a Hashcat|Hashcat]].

# Basada en tiempo: el último recurso

Si la respuesta es **idéntica** devuelva o no datos, no hay oráculo... salvo el tiempo. <mark style="background: #FFB86CA6;">XPath no tiene función `sleep()`</mark>, así que se fuerza cómputo pesado:

```xpath
invalid' or substring(/users/user[1]/username,1,1)='a' and count((//.)[count((//.))]) and '1'='1
```

La expresión `(//.)[count((//.))]` obliga al motor a evaluar `count(//.)` —todos los nodos del documento— **por cada** nodo del documento. Coste teórico **cuadrático**, `O(N²)`.

> [!warning]+ El time-based de XPath es el oráculo más frágil del vault
> Tres razones para desconfiar, y un protocolo:
> - <mark style="background: #FFB8EBA6;">La subexpresión `count(//.)` es invariante dentro del predicado</mark>, así que un motor que haga *loop hoisting* la evalúa **una vez** y el coste colapsa a `O(N)`. Si no notas retardo, puede ser optimización, no ausencia de inyección.
> - El efecto escala con el tamaño del documento. En un `users.xml` de 20 nodos no hay retardo medible por mucho que la expresión sea cuadrática.
> - Latencia de red, *rate limiting* y carga del servidor meten más varianza que la propia señal.
>
> **Protocolo mínimo**: mide la línea base 10 veces, mide el `payload` 10 veces, y exige que la mediana difiera en más de 3 desviaciones típicas. Y antes de nada, comprueba con un `count((//.)[count((//.))])` **sin** condición que el retardo existe siquiera contra ese objetivo. Mismas cautelas que en la [[06 - Identificar SQLi basada en tiempo|SQLi temporal]].

> [!important]+ Automatiza, con el charset correcto
> Iterar longitudes y caracteres a mano es inviable en un objetivo real. Un script (bucle sobre posición + búsqueda binaria vía `substring-before`) es obligatorio; y [`XCat`](https://github.com/orf/xcat) hace todo esto —esquema, datos, e incluso *out-of-band* vía `doc()` si el motor es 2.0+— automáticamente, con la advertencia de mantenimiento de [[07 - Arsenal de herramientas XPath|la nota de arsenal]]. <mark style="background: #8000E1A6;">Lo que ninguna herramienta adivina es tu charset</mark>: ajústalo al tipo de dato (hex para hashes, `a-z0-9._@-` para emails, ASCII imprimible para contraseñas) y recorta el 60 % de las peticiones.

Con la explotación cubierta, queda lo que de verdad diferencia a un profesional en 2026: explotar **a pesar de los filtros**, y exprimir las capacidades del motor concreto → [[06 - Evasión de filtros y WAF en XPath]].

> [!info]+ Fuentes
> Semántica de comparación y conversión a número: [XPath 1.0 §3.4 y §4.4 (W3C Recommendation)](https://www.w3.org/TR/1999/REC-xpath-19991116/#booleans) · funciones de cadena: [§4.2](https://www.w3.org/TR/1999/REC-xpath-19991116/#section-String-Functions) · [PortSwigger — Blind XPath injection](https://portswigger.net/web-security/xpath-injection) · técnica OOB y cuadrática: [*"Hacking XPath 2.0"* (Forbes & Siddharth, Black Hat EU 2012)](https://media.blackhat.com/bh-eu-12/Siddharth/bh-eu-12-Siddharth-Xpath-WP.pdf).
