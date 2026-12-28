---
tags:
  - Web/Red-Team
  - XPath
  - Tipo/Defensa
Descripción: "Parametrizar donde la librería lo permite, el DOMXPath::quote que PHP 8.4 añadió sin anunciarlo como defensa, y por qué hashear no arregla nada"
Fecha de actualización: 2026-12-27
Nota previa: "[[07 - Arsenal de herramientas XPath]]"
Nota siguiente: "[[09 - Detección y telemetría de XPath Injection]]"
Area: "[[XPath Injection.base|XPath Injection]]"
---

La XPath injection se previene, pero con un matiz que la diferencia de la SQLi: <mark style="background: #FFB8EBA6;">no existe un mecanismo de consultas parametrizadas universal para XPath</mark> en todos los lenguajes y librerías. La buena noticia es que la afirmación habitual —"solo queda sanitizar a mano"— se quedó desfasada: <mark style="background: #ADCCFFA6;">cuatro de los cinco stacks principales ofrecen hoy una forma de no concatenar</mark>.

# Parametrización: la defensa correcta, stack por stack

Como en SQL, la idea es **precompilar** la expresión con variables y *bindear* los valores, nunca concatenar.

| Stack | Mecanismo | Desde |
| - | - | - |
| **Python** `lxml` | Variables XPath nativas: `tree.xpath("//user[username=$u]", u=valor)` | siempre |
| **Java** `javax.xml.xpath` | `XPathVariableResolver` + `$username` en la expresión | siempre |
| **.NET** `System.Xml.XPath` | `XsltContext` / `XsltArgumentList` con variables | siempre |
| **PHP** | <mark style="background: #FFB86CA6;">`DOMXPath::quote()`</mark> | **PHP 8.4.0** |
| **Ruby** Nokogiri | `doc.xpath('//user[@name=$v]', nil, v: valor)` | siempre |

```python
# lxml — parametrizado. El valor nunca se interpreta como sintaxis.
tree.xpath("/users/user[username=$u and password=$p]", u=username, p=password)
```

```java
// Java — resolver de variables; $username se liga fuera de la expresión
XPath xp = XPathFactory.newInstance().newXPath();
xp.setXPathVariableResolver(v -> "username".equals(v.getLocalPart()) ? userInput : null);
XPathExpression e = xp.compile("/users/user[username/text()=$username]");
```

> [!important]+ PHP 8.4 añadió la pieza que faltaba — y no la vendió como defensa
> `DOMXPath::quote()` (PHP ≥ 8.4.0) tiene la firma `public static function quote(string $str): string` y el manual la describe como *"Quotes `str` for use in an XPath expression"*. Resuelve justo el caso difícil, el de una cadena con **los dos tipos de comilla**, emitiendo un `concat()`:
> ```php
> DOMXPath::quote("'quoted' name");              // → "'quoted' name"   (comillas dobles)
> DOMXPath::quote("'different' \"quote\" styles"); // → concat("'different' ",'"quote" styles')
> ```
> ```php
> // Uso correcto
> $q = "/users/user[username/text()=" . DOMXPath::quote($_POST['username']) . "]";
> ```
> Su implementación en `ext/dom/xpath.c` tiene **tres ramas**, y saberlo evita el error de uso más común:
>
> | Entrada | Qué devuelve |
> | - | - |
> | Sin `'` | la cadena envuelta en comillas **simples** |
> | Sin `"` | la cadena envuelta en comillas **dobles** |
> | Con las dos | un `concat(...)` por tramos — el propio código cita *"the concat() trick published by Robert Rossney"* |
>
> <mark style="background: #FF5582A6;">En los tres casos devuelve el literal **con sus delimitadores incluidos**</mark>, así que la trampa es envolverlo otra vez:
>
> ```php
> // MAL: doble comillado. Rompe la consulta y, con una entrada que traiga ambas comillas, vuelve a abrir la inyección
>  = "/users/user[username='" . DOMXPath::quote() . "']";
> // BIEN: quote() ya pone las comillas
>  = "/users/user[username=" . DOMXPath::quote() . "]";
> ```
>
> Detalle útil: el parámetro se parsea con el especificador `"p"` de `zend_parse_parameters`, el de rutas, que **rechaza cadenas con byte nulo**. Un `%00` en la entrada lanza excepción en vez de truncar.
>
> <mark style="background: #FF5582A6;">El matiz honesto: el manual **nunca** usa las palabras *safe*, *escape* ni *injection*</mark> — ni el `UPGRADING` de PHP 8.4, que solo dice *"Added DOMXPath::quote() to quote a string for use in an XPath expression"*. Se presenta como utilidad de comillas, no como control de seguridad, y ahí está la razón de que casi nadie la use: el desarrollador no la encuentra buscando "PHP XPath injection prevention". Conviene nombrarla explícitamente en el informe.

<mark style="background: #8000E1A6;">Donde la librería lo soporte, esta es la solución correcta: elimina la clase de bug de raíz, no la parchea</mark>.

# Si hay que sanitizar

Si la plataforma no permite variables ni `quote()`, hay que validar toda entrada antes de insertarla:

- **Allowlist** — la opción preferida: permitir solo el conjunto de caracteres que el campo necesita y rechazar el resto. Para un `username`, `^[a-zA-Z0-9._-]{1,32}$` cubre el 99 % de los casos legítimos.
- **Validar tipo, formato y semántica**: si se espera un entero, exigir solo dígitos; <mark style="background: #8000E1A6;">si el valor pertenece a un conjunto fijo —como el parámetro `f ∈ {fullstreetname, streetname}` del buscador— validarlo contra ese conjunto</mark>. Esto es corrección **semántica**, no sintáctica, y es la que cierra la inyección en la **ruta de nodo**, que ningún escape de comillas toca.
- **Blacklist** — último recurso: bloquear `' " / @ = * [ ] ( )`.

> [!warning]+ La inyección en la ruta de nodo no se arregla escapando comillas
> Es el punto ciego de casi toda la remediación que se ve en código. El parámetro que elige **qué campo mostrar** no cae dentro de un literal: cae en la ruta, y ahí un `| //text()` no necesita ni una comilla ([[03 - Exfiltración de datos con XPath|nota 03]]). <mark style="background: #FF5582A6;">Escaparlo no sirve de nada; lo único que sirve es un mapeo a una lista cerrada</mark>:
> ```php
> $campos = ['fullstreetname' => 'fullstreetname', 'streetname' => 'streetname'];
> $f = $campos[$_GET['f']] ?? 'fullstreetname';   // ← nunca el valor del usuario
> ```

# Cerrar el camino a RCE

Si la aplicación es PHP y usa `DOMXPath`, hay una comprobación que va antes que cualquier otra:

```php
// PELIGROSO: expone TODAS las funciones de PHP a cualquier expresión XPath
$xpath->registerPhpFunctions();

// Aceptable: restringido a lo que de verdad se necesita
$xpath->registerPhpFunctions(['substr', 'strtolower']);

// Mejor: no registrarlas en absoluto
```

<mark style="background: #FFB86CA6;">El parámetro `restrict` existe precisamente para esto</mark> — el manual lo describe como *"Use this parameter to only allow certain functions to be called from XPath"*— y acepta un nombre, un array de nombres o (desde PHP 8.4) un array asociativo con *callables*. Sin él, una XPath injection deja de ser lectura de datos y pasa a ser [[06 - Evasión de filtros y WAF en XPath|ejecución de comandos]].

# Defensa en profundidad

| Medida | Qué cierra |
| - | - |
| **No mostrar errores del parser** en producción | <mark style="background: #FF5582A6;">Mata el fingerprinting del motor y la detección error-based</mark> — la vía más rentable del atacante |
| Respuesta **uniforme** ante resultado vacío vs error | Mata el oráculo booleano de la [[05 - XPath ciega y basada en tiempo\|extracción ciega]] |
| No usar Saxon si no se necesita 2.0+ | Elimina `doc()` y `unparsed-text()`, es decir SSRF y lectura de ficheros |
| Minimizar datos sensibles en el XML | No guardar credenciales junto a datos consultables; separar ficheros por sensibilidad |
| `lxml` con `regexp=False` | Quita el primitivo `re:test()` de EXSLT que viene activado por defecto |
| Límite de resultados y de tiempo | Acota el volcado y el `payload` cuadrático temporal |
| WAF | Capa adicional, **nunca** el arreglo: no hay firmas de XPath en el CRS |

> [!important]+ Apagar los errores es la mitigación de mejor relación coste-beneficio
> Toda la detección eficiente de este sub-tema depende de que el mensaje del parser llegue al navegador: es lo que confirma la inyección **y** lo que nombra el motor, es decir, lo que le dice al atacante si puede aspirar a RCE o solo a leer un XML ([[01 - Detección de XPath Injection|nota 01]]). <mark style="background: #8000E1A6;">Un `display_errors=Off` no arregla el bug, pero convierte un hallazgo de diez minutos en uno de tres horas</mark> — y muchos atacantes abandonan antes.

> [!warning]+ El hash de la contraseña no es una defensa
> Un error recurrente: creer que hashear la contraseña antes de insertarla cierra el bug. Solo cierra **un** punto de inyección; el `username` sigue abierto, y es justamente el que queda explotable ([[02 - Bypass de autenticación con XPath]]). La mitigación real es parametrizar o validar **toda** entrada, no una sola. Misma filosofía que en la [[10 - Prevención de SQL Injection|prevención de SQLi]] y la [[06 - Prevención de LDAP Injection|de LDAP]].

Lo que el defensor ve cuando todo esto falla está en [[09 - Detección y telemetría de XPath Injection]].

> [!info]+ Fuentes
> [`DOMXPath::quote` (PHP Manual, PHP ≥ 8.4.0)](https://www.php.net/manual/en/domxpath.quote.php), con la implementación leída en [`php-src` — `ext/dom/xpath.c`](https://github.com/php/php-src/blob/master/ext/dom/xpath.c) y el anuncio en [`UPGRADING` de PHP 8.4](https://github.com/php/php-src/blob/PHP-8.4/UPGRADING) el 2026-12-27 · [`DOMXPath::registerPhpFunctions`](https://www.php.net/manual/en/domxpath.registerphpfunctions.php) · variables XPath: [lxml — XPath and XSLT](https://lxml.de/xpathxslt.html) y [`XPathVariableResolver` (JDK 21)](https://docs.oracle.com/en/java/javase/21/docs/api/java.xml/javax/xml/xpath/XPathVariableResolver.html) · [OWASP — XPATH Injection](https://owasp.org/www-community/attacks/XPATH_Injection) · [OWASP Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Injection_Prevention_Cheat_Sheet.html).
