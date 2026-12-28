---
tags:
  - Web/Red-Team
  - LDAP
  - Pentesting/Explotacion
Descripción: "Extraer atributos del directorio con filtros de subcadena y rangos, y la lógica de tres valores que hace que un callejón sin salida parezca un negativo"
Fecha de actualización: 2026-12-27
Nota previa: "[[02 - Bypass de autenticación con LDAP]]"
Nota siguiente: "[[04 - Evasión de filtros en LDAP Injection]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

Más allá del bypass de login, la LDAP injection permite **extraer datos del directorio**. Hay dos casos: cuando la aplicación **muestra** los resultados (extracción directa) y cuando **no** los muestra pero responde distinto (extracción ciega, carácter a carácter, como en la [[05 - XPath ciega y basada en tiempo|blind XPath]] o la [[04 - Extracción de datos boolean-based|boolean-based SQLi]]).

# Por qué la extracción ciega funciona donde una lectura no

El mecanismo que explica todo el capítulo, y que casi nadie enuncia: <mark style="background: #ADCCFFA6;">en LDAP, **aplicar un filtro** y **leer el resultado** son permisos distintos</mark>. La tabla de niveles de acceso de OpenLDAP los separa explícitamente:

| Nivel | Para qué hace falta (texto del manual) |
| - | - |
| `auth` | *"needed to authenticate (bind)"* |
| `compare` | *"needed to compare"* |
| <mark style="background: #FFB86CA6;">`search`</mark> | <mark style="background: #FFB86CA6;">*"needed to apply search filters"*</mark> |
| `read` | *"needed to read search results"* |

Y *"each level implies all lower levels of access"*. <mark style="background: #8000E1A6;">Un atacante con `search` pero sin `read` nunca ve el valor, pero puede hacer que el servidor lo compare por él tantas veces como quiera</mark> — que es exactamente un oráculo. Esa es la razón de ser de la inyección ciega: no se lee el dato, se **adivina preguntando**.

De ahí también el primer diagnóstico útil: si el comodín amplía resultados sobre `uid` pero no hace nada sobre `description`, lo más probable no es un filtro de aplicación, sino una ACL distinta por atributo.

# Extracción con resultados visibles

Si la app refleja el resultado de la búsqueda, el comodín lo vuelca. Sobre un filtro como `(&(uid=admin)(objectClass=account))`, inyectando `*` en el `uid`:

```ldap
(&(uid=*)(objectClass=account))
```

devuelve **todas** las cuentas. Si el punto de inyección cae en una cláusula `OR`, un componente siempre verdadero fuerza a listar todo:

```ldap
(|(objectClass=organization)(objectClass=*))
```

Dos refinamientos que valen más que el volcado bruto:

```ldap
# Añadir un segundo componente OR para arrastrar entradas de otra objectClass
admin)(|(objectClass=groupOfNames
  → (&(uid=admin)(|(objectClass=groupOfNames))(objectClass=account))

# Apuntar a cuentas de servicio, que suelen tener credenciales en description
*)(description=*pass*
```

> [!important]+ Lo que de verdad buscas no es `userPassword`
> Como se explica en la [[00 - Introducción a LDAP Injection|introducción]], `userPassword` rara vez es extraíble y casi nunca es la contraseña en claro. <mark style="background: #FF5582A6;">El botín real de un directorio está en los atributos de texto libre</mark>: `description`, `info`, `comment`, `gecos`, `userParameters`, y en AD los extensionAttribute. Es el mismo patrón que hace rentable el `description` de AD ([[13 - LDAP en Active Directory]]): administradores que anotan ahí una contraseña temporal "para acordarse". Prioriza esos atributos antes que el hash.

# La trampa que arruina una extracción ciega: lógica de tres valores

Antes de escribir el script hay que entender cómo evalúa un servidor LDAP, porque determina qué significa un negativo. <mark style="background: #ADCCFFA6;">RFC 4511 §4.5.1.7 obliga a evaluar los filtros con la **lógica de tres valores** de X.511: TRUE, FALSE y **Undefined**</mark>, y dice literalmente: *"If the filter evaluates to FALSE or Undefined, then the entry is ignored for the Search"*.

Un componente de filtro evalúa a `Undefined` cuando *"the server would not be able to determine whether the assertion value matches an entry"* — y uno de los casos enumerados es *"The attribute type does not define the appropriate matching rule"*. Lo que lo convierte en una trampa:

> [!danger]+ El servidor tiene **prohibido** avisarte
> RFC 4511 §4.5.1.7: <mark style="background: #FF5582A6;">*"Servers MUST NOT return errors if attribute descriptions or matching rule ids are not recognized"*</mark>. Es decir:
> - Un **FALSE** (el valor no casa) y un **Undefined** (la pregunta no se puede responder) producen **exactamente la misma respuesta**: ninguna entrada, sin error.
> - Si fuerza-bruteas con un operador que el atributo no soporta, **todas** tus peticiones vuelven negativas y concluirás que el valor no existe, cuando la realidad es que nunca estuviste preguntando nada.
>
> El propio RFC lo ilustra: para un atributo que el servidor no reconoce, `(shoeSize=*)`, `(shoeSize=12)`, `(shoeSize>=12)` y `(shoeSize<=12)` *"each evaluate to Undefined"*.
>
> **Antídoto operativo**: valida el oráculo con un **control positivo conocido** antes de lanzar el bucle. Si `(uid=admin)` (un valor que sabes cierto) no devuelve positivo por el canal que estás usando, el oráculo está roto y lo que midas después es ruido.

## Qué operador depende de qué regla

| Filtro | Regla de comparación que lo gobierna (RFC 4511) | Si el atributo no la tiene |
| - | - | - |
| `(a=v)` *equality* | `EQUALITY` | `Undefined` |
| `(a=v*)` *substrings* | `SUBSTR` | `Undefined` |
| `(a=*)` *present* | ninguna — TRUE si el atributo está presente | `Undefined` solo si el atributo no se reconoce |
| `(a>=v)` *greaterOrEqual* | <mark style="background: #FFB8EBA6;">solo `ORDERING`</mark> | `Undefined` |
| `(a<=v)` *lessOrEqual* | `ORDERING` **y** `EQUALITY` | `Undefined` |
| `(a~=v)` *approxMatch* | algoritmo local | <mark style="background: #FFB86CA6;">degrada a igualdad</mark> |

> [!important]+ Dos matices de la spec que cambian la táctica
> **1. `>=` es TRUE cuando la regla devuelve FALSE, y eso no es una errata.** El texto dice: *"The filter is TRUE when the ORDERING rule returns FALSE"*. Parece al revés hasta que recuerdas que las reglas `ORDERING` de X.500 implementan **"menor que"**: `a >= v` es cierto exactamente cuando `a < v` es falso. <mark style="background: #8000E1A6;">Operativamente importa porque explica la asimetría</mark>: `>=` solo necesita `ORDERING`, mientras que `<=` es TRUE si `ORDERING` **o** `EQUALITY` devuelven TRUE — por eso en atributos raros `<=` a veces responde y `>=` no.
> **2. `~=` degrada a igualdad.** *"If approximate matching is not supported for the attribute, this filter item should be treated as an equalityMatch"*. <mark style="background: #FFB86CA6;">Eso convierte `~=` en un sustituto directo de `=` cuando el `=` está en la blacklist</mark> — y lo convierte además en una técnica fiable, no en un tiro al aire. Es el fundamento del bypass que recoge la [[04 - Evasión de filtros en LDAP Injection|nota de evasión]].

# Extracción ciega, paso a paso

El caso realista: la app no muestra datos, pero <mark style="background: #ADCCFFA6;">responde de forma distinta según la consulta devuelva algo o no</mark> ("modo mantenimiento" vs "credenciales inválidas", `302` vs `200`, un contador de resultados). Esa diferencia es el oráculo. LDAP no tiene `sleep`, así que sin ese indicador no hay extracción posible.

**Fase 1 — enumerar qué atributos tiene la entrada.** Un filtro de presencia por atributo candidato:

```ldap
(&(uid=htb-stdnt)(description=*))    # ¿tiene description?
(&(uid=htb-stdnt)(info=*))           # ¿tiene info?
(&(uid=htb-stdnt)(mail=*))
```

<mark style="background: #FF5582A6;">Pero recuerda el aviso de arriba: un negativo aquí no distingue "el atributo no está en esta entrada" de "el atributo no existe en el esquema"</mark>. Ambos devuelven nada, sin error. Para desambiguar, consulta el `subschemaSubentry` si tienes acceso al puerto 389, o fíate solo de los positivos.

**Fase 2 — la longitud.** Reduce el espacio antes de atacar los caracteres:

```ldap
# Hay atributo, ¿cuántos caracteres? Con subcadena, un comodín por posición:
(&(uid=htb-stdnt)(description=?????*))     # ¿≥5?   (si el servidor soporta '?')
# Portable: tantear el prefijo vacío con rangos, o directamente ir a la fase 3.
```

**Fase 3 — el valor, carácter a carácter** con filtros de subcadena:

```ldap
(&(uid=htb-stdnt)(description=a*))     # ¿empieza por 'a'? → no
(&(uid=htb-stdnt)(description=p*))     # ¿por 'p'?         → sí
(&(uid=htb-stdnt)(description=p@*))    # segundo carácter  → '@'
(&(uid=htb-stdnt)(description=p@s*))   # …
```

Se itera el charset por posición hasta que ningún carácter dé positivo → valor completo.

**Fase 4 — exfiltrar un atributo cuando el punto de inyección está en otro campo.** Se inyecta una cláusula `OR` y se usa una contraseña deliberadamente falsa, de modo que el único camino a `TRUE` sea la condición que pruebas. Con usuario `htb-stdnt)(|(description=p*` y contraseña `invalid)`:

```ldap
(&(uid=htb-stdnt)(|(description=p*)(userPassword=invalid)))
```

<mark style="background: #8000E1A6;">Como la contraseña es falsa, el `OR` solo es verdadero si lo es la condición del `description`</mark> — el oráculo queda limpio de interferencias.

## Optimización: búsqueda binaria con rangos

Iterar un charset de 70 caracteres cuesta ~70 peticiones por posición. Con `>=` el coste baja a ~log₂(70) ≈ **7**:

```ldap
(&(uid=htb-stdnt)(description>=m))     # ¿≥ 'm'? → divide el espacio en dos
(&(uid=htb-stdnt)(description>=s))     # afina
```

<mark style="background: #FFB86CA6;">Un orden de magnitud menos de peticiones, que en un objetivo con *rate limiting* es la diferencia entre extraer y que te baneen</mark>. Mismo razonamiento que la [[05 - Optimización de la extracción|optimización de la blind SQLi]]. Dos condiciones:

- El atributo necesita una regla `ORDERING` (si no, `Undefined` silencioso: valida con control positivo).
- La comparación sigue la regla del atributo, que para `directoryString` suele ser **case-insensitive**: obtienes el valor pero no las mayúsculas.

> [!warning]+ El casing hay que recuperarlo aparte
> <mark style="background: #FFB8EBA6;">La mayoría de atributos de texto usan reglas que ignoran mayúsculas</mark> (`caseIgnoreMatch`, `caseIgnoreSubstringsMatch`). La fuerza bruta te da `password123` aunque el valor sea `Password123`. Si lo que extraes es una credencial que vas a reutilizar en un sistema case-sensitive, tendrás que probar variantes de capitalización — o, mejor, pasarla por un ataque de reglas en [[00 - Introducción a Hashcat|Hashcat]] en vez de adivinar a mano.

## Truco de spec: varios fragmentos en una sola pregunta

RFC 4511 §4.5.1.7.2 restringe a **como mucho un** `initial` y **uno** `final`, pero permite **varios** `any`:

```ldap
# Válido: un initial, tres any, un final. Una sola petición resuelve varias hipótesis.
(&(uid=htb-stdnt)(description=P*a*s*s*!))
```

<mark style="background: #8000E1A6;">Sirve para validar una hipótesis completa de golpe</mark> en vez de confirmarla carácter a carácter: si sospechas que el valor es una contraseña con un patrón conocido (política corporativa, sufijo de año), un solo filtro lo confirma o lo descarta.

> [!important]+ Automatiza, pero valida primero
> Iterar posición × charset a mano es inviable. El script mínimo es un bucle que construye el filtro, envía la petición y lee el oráculo → [[05 - Arsenal de herramientas LDAP]]. Pero antes de lanzarlo: **control positivo, control negativo y un contador de peticiones**. Sin control positivo no sabes si el oráculo vive; sin control negativo no distingues un `TRUE` real de una respuesta por defecto; sin contador, no sabes cuándo te metiste en un *rate limit* y empezaste a medir basura.

Antes de las herramientas, lo que marca la diferencia en un objetivo con defensas: la [[04 - Evasión de filtros en LDAP Injection|evasión de filtros]].

> [!info]+ Fuentes
> Semántica de filtros y lógica de tres valores: [RFC 4511 §4.5.1.7](https://www.rfc-editor.org/rfc/rfc4511#section-4.5.1) · niveles de acceso: [OpenLDAP Admin Guide §8.2.3](https://www.openldap.org/doc/admin26/access-control.html) · técnica de extracción: [*"LDAP Injection & Blind LDAP Injection in Web Applications"* (Alonso & Parada, Black Hat Europe 2008)](https://www.blackhat.com/presentations/bh-europe-08/Alonso-Parada/Whitepaper/bh-eu-08-alonso-parada-WP.pdf), que formalizó la extracción con `>=`/`<=` y comodines.
