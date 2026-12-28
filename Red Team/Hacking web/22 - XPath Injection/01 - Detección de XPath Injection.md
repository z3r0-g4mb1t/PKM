---
tags:
  - Web/Red-Team
  - XPath
  - Pentesting/Enumeracion
Descripción: "Reconocer un backend XML, identificar el motor por su mensaje de error y fijar el contexto de inyección antes de gastar un solo payload"
Fecha de actualización: 2026-12-27
Nota previa: "[[00 - Introducción a XPath Injection]]"
Nota siguiente: "[[02 - Bypass de autenticación con XPath]]"
Area: "[[XPath Injection.base|XPath Injection]]"
---

El material de referencia da la detección por supuesta y salta directo a explotar. En un test real el reto es triple: <mark style="background: #ADCCFFA6;">reconocer que hay un backend XML/XPath detrás</mark> —algo poco habitual—, **identificar qué motor es** —porque eso fija el techo del ataque— y confirmar la inyección sin falsos positivos. Se sistematiza igual que la [[01 - Detección de SQL Injection|detección de SQLi]].

# Paso 1: reconocer un backend XML/XPath

El primer obstáculo en caja negra es sospechar que la consulta es XPath y no SQL. Señales:

- **Mensajes de error** que delatan el parser (tabla del paso 2).
- **Stack tecnológico**: PHP (`SimpleXML`/`DOMXPath`), Java (`javax.xml.xpath`), .NET (`System.Xml`), Python (`lxml`), Ruby (`Nokogiri`). Endpoints que consumen o devuelven XML.
- **Contexto de la app**: <mark style="background: #FFB8EBA6;">logins y buscadores de aplicaciones pequeñas, appliances, IoT o sistemas legacy</mark>, donde un fichero XML sustituye a la base de datos. También paneles de administración de productos empaquetados que guardan su catálogo o su configuración en XML — el vector de la CVE de Plesk.
- **Artefactos visibles**: una URL que menciona `.xml`, un endpoint `/export?format=xml`, o un parámetro cuyo valor es el nombre de un campo (`sort=title`, `field=name`) — ese es el que cae en la **ruta de nodo**.

# Paso 2: identificar el motor por su error

<mark style="background: #FF5582A6;">Este es el paso que más rinde y el que casi nadie hace</mark>: el mensaje de error no solo confirma la inyección, **nombra el motor**, y con el motor sabes si `doc()` y `unparsed-text()` están disponibles o si estás limitado a XPath 1.0 ([[00 - Introducción a XPath Injection|tabla de versiones]]).

Las firmas siguientes están tomadas de la plantilla `dast/vulnerabilities/injection/xpath-error-based.yaml` de **nuclei**, que es la referencia mantenida para esto:

| Firma en la respuesta | Motor | Versión XPath | Techo del ataque |
| - | - | - | - |
| `SimpleXMLElement::xpath()` · `DOMXPath::query()` · `DOMXPath::evaluate()` con `Invalid predicate` / `Invalid expression` / `xmlXPathEval: evaluation failed` | **PHP** (libxml2) | 1.0 | Extracción · <mark style="background: #FF5582A6;">RCE si hay `registerPhpFunctions`</mark> |
| `XPathEvalError: Invalid predicate` / `Invalid expression` | **Python lxml** | 1.0 + EXSLT | Extracción · regex `re:test` |
| `javax.xml.xpath.XPathExpressionException` | **Java JDK** | 1.0 | Extracción |
| `net.sf.saxon.trans.XPathException` | <mark style="background: #FFB86CA6;">**Saxon**</mark> | <mark style="background: #FFB86CA6;">2.0 / 3.1</mark> | <mark style="background: #FFB86CA6;">SSRF (`doc()`), lectura de ficheros (`unparsed-text()`)</mark> |
| `System.Xml.XPath.XPathException` | **.NET** | 1.0 | Extracción |
| `Nokogiri::XML::XPath::SyntaxError` | **Ruby Nokogiri** | 1.0 | Extracción |
| `misquoted literal... expected single quote` / `expected double quote` | libxml2 (genérico) | 1.0 | <mark style="background: #8000E1A6;">Te dice **qué comilla** cerrar</mark> |

> [!success]+ `misquoted literal` es el mensaje más útil del sub-tema
> Cuando libxml2 responde *"misquoted literal... expected double quote"*, te está diciendo exactamente dos cosas: que tu entrada entra en un literal de cadena, y <mark style="background: #FFB86CA6;">**con qué carácter** está delimitado ese literal</mark>. Eso resuelve el paso 3 de un tirón, sin tantear. Es el equivalente XPath al `unterminated quoted string` de MySQL.

> [!info]+ Una regex compuesta para el Repeater
> Para no revisar respuestas a ojo, configura este patrón como *Grep - Match* en Burp o como filtro en Caido. Cubre los siete motores:
> ```text
> (SimpleXMLElement::xpath|DOMXPath::(query|evaluate))|XPathEvalError|javax\.xml\.xpath\.XPathExpressionException|net\.sf\.saxon\.trans\.XPathException|System\.Xml\.XPath\.XPathException|Nokogiri::XML::XPath::SyntaxError|misquoted literal
> ```

# Paso 3: fijar el contexto de inyección

Antes de explotar hay que saber qué carácter rompe la consulta. Cuatro contextos, y el `payload` correcto es distinto en cada uno:

| Contexto | Consulta típica | Cómo romperlo | Cómo reparar |
| - | - | - | - |
| Literal en predicado | `[x='INPUT']` | `'` | `' or '1'='1` |
| Dentro de función | `[contains(d,'INPUT')]` | `')` | `') or ('1'='1` |
| Numérico | `[position()=INPUT]` | sin comillas | `1 or 1=1` |
| <mark style="background: #FFB8EBA6;">Ruta de nodo</mark> | `/a/b/INPUT` | pasos de ruta | `INPUT \| //text()` |

<mark style="background: #FF5582A6;">El cuarto es el que se pasa por alto y el más potente</mark>: cuando el parámetro elige el campo de salida, la entrada no cae en un predicado sino en la ruta, y ahí el operador `|` injerta una consulta entera. Mapea **todos** los puntos de entrada con un proxy antes de probar, y clasifica cada uno por contexto.

## El sondeo mínimo, en tres peticiones

```text
1.  '        → ¿error de parser?  Sí → literal con comilla simple. Y el error nombra el motor.
2.  ''       → ¿vuelve a la normalidad? Sí → confirma que rebalanceaste: inyección real.
3.  ' or '   → ¿cambia el resultado? Sí → controlas la lógica del predicado.
```

<mark style="background: #8000E1A6;">Tres peticiones bien elegidas sustituyen a cien payloads de catálogo</mark>, y no acumulan puntuación de anomalía en el WAF. El paso 2 es el que descarta el falso positivo: un `500` por una comilla puede ser cualquier cosa; un `500` con una comilla que **desaparece** con dos comillas es una inyección.

# Paso 4: técnicas de detección según lo que veas

- **Basada en error**: la vía directa, y la que identifica el motor. Confirmar siempre con el rebalanceo.
- **Diferencial booleano**: `' or '1'='1` (todos los resultados) frente a `' or '1'='2` (ninguno). En contexto de función, `') or ('1'='1` vs `') or ('1'='2`. Si la respuesta cambia, hay inyección.
- **Ciega**: sin salida ni error, se usa el oráculo de comportamiento (ver [[05 - XPath ciega y basada en tiempo]]).
- **Basada en tiempo**: no hay `sleep()` en XPath; se fuerza cómputo cuadrático. Frágil, ver nota 05.
- **Out-of-band**: <mark style="background: #FFB8EBA6;">solo si el motor es XPath 2.0+</mark> (`doc()`, `document()`). Contra PHP, Python o Java estándar **no existe**: si el `payload` OOB no dispara, no es un filtro, es que la función no está en el lenguaje.

> [!warning]+ El error de método que cuesta más tiempo en este sub-tema
> Probar `doc('http://collab/')` contra una app PHP y concluir "hay egress filtering" o "hay WAF". <mark style="background: #FF5582A6;">No hay nada que filtrar: `doc()` es una función de XPath 2.0 y PHP implementa 1.0</mark>. Identifica el motor **primero** (paso 2) y solo entonces elige el repertorio. Es exactamente la información que el `detect` de [[07 - Arsenal de herramientas XPath|XCat]] reporta como `doc-function: False` / `oob-http: False`, y que la gente ignora en su salida.

# Paso 5: fingerprinting — distinguir XPath de SQLi, LDAP y NoSQL

<mark style="background: #FF5582A6;">`' or '1'='1` dispara bypass de login en SQLi, XPath **y** LDAP</mark> — por sí solo no dice qué motor hay detrás. Diferenciar es crítico para no quemar peticiones con el repertorio equivocado:

| Prueba | SQLi | XPath | LDAP | NoSQL |
| - | - | - | - | - |
| Comentario `-- ` / `#` | ✅ | ❌ | ❌ | ❌ |
| `UNION SELECT` | ✅ | ❌ | ❌ | ❌ |
| `count(/*)`, `string-length()`, `name()` | ❌ | ✅ | ❌ | ❌ |
| Operador unión `\|` sobre rutas | ❌ | ✅ | ❌ | ❌ |
| Sintaxis de filtro `*)(uid=*` | ❌ | ❌ | ✅ | ❌ |
| `{"$ne": null}` | ❌ | ❌ | ❌ | ✅ |

<mark style="background: #8000E1A6;">Confirmar con funciones propias de XPath</mark> (`count`, `string-length`, `name`) descarta SQLi/LDAP y fija el vector antes de invertir esfuerzo. El `payload` más discriminante, porque no existe en ningún otro motor:

```text
' and string-length(name(/*[1]))>0 and '1'='1
```

La [[01 - Detección de LDAP Injection|detección de LDAP]] y la [[02 - Detección de NoSQL injection|de NoSQL]] aplican el mismo criterio en espejo.

# Paso 6: caja blanca

Con acceso al código la detección es determinista. Los sinks:

```shell-session
$ grep -rnE "->(xpath|query|evaluate)\(" --include="*.php" .
$ grep -rnE "registerPhpFunctions|registerPhpFunctionNS" --include="*.php" .   # ← el camino a RCE
$ grep -rnE "XPathFactory|\.compile\(|evaluate\(" --include="*.java" .
$ grep -rnE "\.xpath\(|etree\.XPath\(" --include="*.py" .
$ grep -rnE "SelectNodes|SelectSingleNode|XPathExpression" --include="*.cs" .
```

<mark style="background: #FFB86CA6;">La segunda línea es la que hay que mirar primero en un código PHP</mark>: si aparece `registerPhpFunctions`, cualquier XPath injection de esa aplicación es candidata a ejecución de código, no a lectura de un XML.

> [!info]+ WAF y realidad en 2026
> A diferencia de la SQLi, <mark style="background: #FFB86CA6;">los WAF rara vez traen firmas específicas de XPath</mark>: el `OWASP Core Rule Set` tiene familias para SQLi (`942*`), XSS (`941*`) y RCE (`932*`), no una de XPath. Lo que bloquea es colateral —una comilla y un `or` suman puntuación de anomalía por reglas de SQLi—, lo que produce el efecto curioso de que <mark style="background: #8000E1A6;">un `payload` de XPath puede bloquearse por parecerse a una SQLi</mark>, y reescribirlo sin `or` (con `|` o con `contains()`) lo cuela. Lo que el defensor sí ve está en [[09 - Detección y telemetría de XPath Injection]].

Confirmada la inyección, identificado el motor y fijado el contexto, el primer objetivo práctico suele ser saltarse la autenticación: [[02 - Bypass de autenticación con XPath]].

> [!info]+ Fuentes
> Firmas de error tomadas de la plantilla [`xpath-error-based.yaml` de nuclei-templates](https://github.com/projectdiscovery/nuclei-templates/blob/main/dast/vulnerabilities/injection/xpath-error-based.yaml) (consultada el 2026-12-27) · metodología contrastada con [PortSwigger — XPath injection](https://portswigger.net/web-security/xpath-injection), [OWASP WSTG-INPV-09](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/07-Input_Validation_Testing/09-Testing_for_XPath_Injection) y [HackTricks — XPATH injection](https://book.hacktricks.wiki/en/pentesting-web/xpath-injection.html) · versiones por stack: documentación oficial citada en la [[00 - Introducción a XPath Injection|nota 00]].
