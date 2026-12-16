---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Command-Injection
Descripción: "El contexto donde aterriza tu entrada decide qué operador funciona: sin comillas, entre dobles, entre simples o como argumento de un execve sin shell"
Fecha de actualización: 2026-12-11
Nota previa: "[[01 - Detección de Command Injection]]"
Nota siguiente: "[[03 - Identificación de filtros y defensas]]"
Area: "[[Command Injection.base|Command Injection]]"
---
<mark style="background: #ADCCFFA6;">Un operador de inyección es el metacarácter que la shell interpreta para separar o combinar comandos</mark>. Pero antes de elegir uno hay una pregunta previa que decide si alguno va a funcionar: **dónde aterriza tu entrada dentro del comando**.

Es el mismo razonamiento que el [[04 - Contextos de inyección y el parser HTML|modelo de contextos del XSS]], y omitirlo es la causa número uno de concluir "no es vulnerable" cuando sí lo es.

# El contexto de inyección

| Contexto | Comando que construye la app | Qué funciona ya | Qué hace falta |
| - | - | - | - |
| **Sin comillas** | `ping -c 1 $ip` | `;` `&` `&&` `\|` `\|\|` `\n` `$()` `` ` `` | Nada |
| **Entre dobles comillas** | `ping -c 1 "$ip"` | <mark style="background: #FFB86CA6;">`$()` y `` ` `` **sí** expanden dentro de dobles comillas</mark> | Para `;` y `\|`: cerrar con `"` |
| **Entre comillas simples** | `ping -c 1 '$ip'` | Nada: dentro de simples no hay expansión | Cerrar con `'` |
| **Array / `execve` sin shell** | `execve("ping",["ping","-c","1",ip])` | Nada: no hay shell que interprete | [[11 - Argument injection\|argument injection]] |

<mark style="background: #FF5582A6;">La segunda fila es la que más se desaprovecha</mark>: dentro de comillas dobles, la sustitución de comandos sigue activa. No necesitas cerrar nada:

```bash
# La app ejecuta: ping -c 1 "ENTRADA"
ENTRADA = 127.0.0.1$(whoami)            # ✅ expande
ENTRADA = 127.0.0.1`whoami`             # ✅ expande
ENTRADA = 127.0.0.1; whoami             # ❌ el ; es literal dentro de las comillas
```

Y para cerrar el contexto cuando hace falta, el patrón es el mismo que en SQLi: cerrar, inyectar, y dejar el resto consistente.

```bash
ENTRADA = 127.0.0.1"; whoami; echo "     # cierra, inyecta, reabre
ENTRADA = 127.0.0.1'; whoami; echo '     # la variante para comillas simples
```

> [!important]+ Cómo averiguar en qué contexto estás, en tres peticiones
> 1. Enviar `$(echo 1)`. Si la aplicación se comporta como si hubieras enviado `1`, estás sin comillas o entre **dobles** — y ya tienes ejecución.
> 2. Si no, enviar una `"` sola y mirar el error. Un error de sintaxis de shell (*unexpected EOF*, *unterminated quoted string*) confirma comillas dobles.
> 3. Si tampoco, probar `'`. Y si ningún metacarácter produce diferencia alguna, probablemente no hay shell: pasa a [[11 - Argument injection|argument injection]].
>
> <mark style="background: #8000E1A6;">Tres peticiones bien elegidas sustituyen cien payloads a ciegas</mark>, y no disparan el WAF.

# La tabla de operadores

La columna *URL-encoded* es la que importa en web: casi siempre hay que enviarlos codificados.

| Operador | Carácter | URL-encoded | Qué ejecuta | `cmd.exe` | PowerShell |
| - | - | - | - | - | - |
| Punto y coma | `;` | `%3b` | Ambos | <mark style="background: #FF5582A6;">No</mark> | Sí |
| Nueva línea | `\n` | `%0a` | Ambos | No | Sí |
| Background | `&` | `%26` | Ambos (suele mostrar primero la 2ª salida) | Sí | Sí (como operador de llamada) |
| Pipe | `\|` | `%7c` | Ambos (solo se ve la salida del 2º) | Sí | Sí |
| AND | `&&` | `%26%26` | El 2º solo si el 1º tuvo éxito | Sí | <mark style="background: #FFB8EBA6;">Solo PS 7+</mark> |
| OR | `\|\|` | `%7c%7c` | El 2º solo si el 1º falló | Sí | Solo PS 7+ |
| Sub-shell | `` ` `` | `%60` | Linux/bash | No | <mark style="background: #FF5582A6;">No: es el carácter de escape</mark> |
| Sub-expresión | `$()` | `%24%28%29` | Linux/bash y PowerShell | No | Sí |

> [!warning]+ Los dos errores de Windows
> - <mark style="background: #FF5582A6;">**El `;` no separa comandos en `cmd.exe`**</mark>, aunque sí en PowerShell. Si tu payload con `;` no hace nada contra un objetivo Windows, prueba `&` antes de darlo por cerrado.
> - **El backtick en PowerShell es el carácter de escape, no una sub-shell.** `` `whoami` `` no ejecuta nada: escapa la `w`. La sub-expresión de PowerShell es `$(...)`.
> - Y `&&`/`||` **no existen en Windows PowerShell 5.1** —el que viene de serie en Windows— : producen un error de parseo. Se añadieron en PowerShell 7. En un objetivo con PS 5.1, usa `;`.
>
> El tratamiento completo de Windows está en [[12 - Command injection en Windows]].

El uso es siempre: *entrada esperada* + *operador* + *comando*. Sobre un `Host Checker`, `127.0.0.1; whoami` produce:

```bash
ping -c 1 127.0.0.1; whoami
```

<mark style="background: #FFB8EBA6;">Buena costumbre antes de inyectar: probar el comando completo en una shell local</mark> para confirmar que la sintaxis es válida y no rompe por una razón ajena a la aplicación.

# Por qué `&&` y `||` se comportan distinto: exit codes

Todo comando devuelve un *exit code*: <mark style="background: #8000E1A6;">`0` es éxito y cualquier otro valor es fallo</mark>. `&&` ejecuta el segundo solo si el primero devolvió `0`; `||` solo si falló.

## El operador OR para payloads limpios

`||` tiene un uso táctico que conviene interiorizar: si **rompes a propósito** el comando original, solo se ejecuta el tuyo.

```shell-session
$ ping -c 1 || whoami
ping: usage error: Destination address required
www-data
```

Sin IP, `ping -c 1` falla → exit code ≠ 0 → `whoami` se ejecuta. El payload `|| whoami` con el campo vacío devuelve <mark style="background: #FF5582A6;">solo la salida de tu comando, sin el ruido del `ping`</mark> — mucho más limpio para leer y para automatizar la extracción. Es el primer ejemplo de algo recurrente: elegir el operador por el resultado que produce, no por costumbre.

Los dos usos tácticos complementarios:

```bash
127.0.0.1 | whoami        # el pipe descarta la salida del primero: solo ves la tuya
127.0.0.1 ; whoami        # ves las dos: útil para confirmar que el original sigue vivo
```

# La lección que de verdad importa: front-end ≠ back-end

Al probar `127.0.0.1; whoami` en un `Host Checker`, la aplicación lo rechaza con un *"Match the requested format"*. Pero con las DevTools abiertas en la pestaña *Network*, <mark style="background: #FFB86CA6;">no se dispara ninguna petición</mark>: la validación ocurre en JavaScript, antes de salir del navegador.

> [!warning]+ La validación de cliente no es una defensa
> Es habitual validar solo en el front-end —por reparto de equipos, por confiar en el navegador, por inercia— y dejar el back-end sin sanear. <mark style="background: #FFB86CA6;">La validación de cliente solo mejora la UX</mark>: se salta enviando la petición HTTP directamente con un proxy. <mark style="background: #FF5582A6;">Un rechazo "instantáneo" sin tráfico de red es la firma de este caso</mark> y debe llevarte al proxy de inmediato.

El procedimiento: interceptar una petición legítima con [[02 - Interceptación de peticiones|Burp o Caido]], enviarla a *Repeater* (`CTRL+R`), sustituir el valor por el payload, **URL-encodearlo** (`CTRL+U` en Burp) y enviar.

> [!important]+ URL-encoding no es opcional
> `&`, `;` y `+` tienen significado propio en una query string o en un cuerpo `x-www-form-urlencoded`. Sin codificar, el payload se parte **antes** de llegar a la aplicación: un `&` sin codificar se interpreta como separador de parámetros y tu comando desaparece. Codifica siempre los metacaracteres (`;`→`%3b`, `&&`→`%26%26`) y el espacio (`+` o `%20`).

# Operadores en otras inyecciones

La idea de "metacarácter que rompe el contexto" es transversal, y el mismo reflejo sirve para toda la familia:

| Tipo de inyección | Operadores típicos |
| - | - |
| OS Command Injection | `;` `&` `\|` `&&` `\|\|` `$()` `` ` `` |
| [[00 - Introducción a SQL Injection\|SQL Injection]] | `'` `;` `--` `/* */` |
| [[00 - Introducción a XPath Injection\|XPath Injection]] | `'` `or` `and` `not` `substring` |
| LDAP Injection | `*` `(` `)` `&` `\|` |
| Code Injection | `'` `;` `$()` `${}` `#{}` `%{}` |
| Header Injection (`CRLF`) | `\n` `\r\n` `%0d` `%0a` `%09` |

Orientativa e incompleta —el entorno manda—, pero entrena el ojo: ante un parámetro sospechoso, sabes qué carácter probar según dónde creas que termina tu entrada.

Cuando la aplicación **sí** filtra en el back-end, el paso siguiente es averiguar qué bloquea exactamente: [[03 - Identificación de filtros y defensas]].

> [!info]+ Fuentes de referencia
> - [GNU Bash Manual — Quoting y Command Substitution](https://www.gnu.org/software/bash/manual/bash.html#Shell-Expansions) — por qué `$()` expande dentro de comillas dobles y no dentro de simples.
> - [PortSwigger — OS command injection](https://portswigger.net/web-security/os-command-injection)
> - [PayloadsAllTheThings — Command Injection](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/Command%20Injection)
