---
tags:
  - Web/Red-Team
  - XPath
  - Tipo/Introduccion
Descripción: "El lenguaje de consulta sobre XML como superficie de inyección: la sintaxis que se abusa, qué versión implementa cada stack y hasta dónde llega el impacto"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Detección de XPath Injection]]"
Area: "[[XPath Injection.base|XPath Injection]]"
---

<mark style="background: #ADCCFFA6;">XPath (XML Path Language) es un lenguaje de consulta para navegar y extraer datos de documentos XML</mark> — el equivalente de SQL para las bases de datos relacionales. Cuando una aplicación construye una consulta XPath concatenando entrada del usuario sin sanitizar, aparece la **XPath injection**: <mark style="background: #FFB86CA6;">el atacante reescribe el predicado de la consulta para saltarse la autenticación o volcar el documento XML entero</mark>. La mecánica es la misma que en [[00 - Introducción a SQL Injection|SQL injection]] —romper el contexto de una cadena y alterar la lógica—, solo que el backend es un árbol XML en lugar de un DBMS.

<mark style="background: #FFB8EBA6;">Es un hallazgo menos frecuente que la SQLi</mark> porque pocas aplicaciones modernas usan XML como almacén principal, pero sobrevive en nichos que conviene reconocer: formularios de login respaldados por un fichero `users.xml`, buscadores sobre catálogos XML, lectores de configuración, y sobre todo sistemas *legacy* o embebidos (routers, appliances, IoT) donde XML sigue siendo el formato nativo. También aflora en flujos que procesan XML de terceros —SAML, feeds, documentos importados—.

> [!important]+ El techo no es "leer un XML": puede ser RCE
> Conviene corregir de entrada la idea de que la XPath injection es un bug de bajo impacto. En mayo de 2026, [`CVE-2026-44962`](https://nvd.nist.gov/vuln/detail/CVE-2026-44962) describe una XPath injection en el buscador del *APS Application Catalog* de **Plesk** donde *"user-supplied input is interpolated into XPath queries without proper sanitization"*, y el resultado es que <mark style="background: #FF5582A6;">un usuario autenticado con privilegios bajos **ejecuta comandos arbitrarios del sistema operativo**</mark>. CVSS 3.1: **9.9 CRITICAL**. Parcheada en 18.0.75.1 y 18.0.76.2.
>
> El mecanismo que permite ese salto —funciones del lenguaje anfitrión invocables desde una expresión XPath— se explica en [[06 - Evasión de filtros y WAF en XPath|la nota de evasión y capacidades del motor]]. Lo importante aquí: el techo lo pone **el motor**, no el lenguaje XPath.

# El documento XML como árbol

Para inyectar en XPath hay que entender la estructura sobre la que opera. Un documento XML es un **árbol de nodos** con un único nodo raíz. Tomemos como referencia este documento, que reutilizaremos en todo el sub-tema:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<academy_modules>
  <module>
    <title>Web Attacks</title>
    <author>21y4d</author>
    <tier difficulty="medium">2</tier>
    <category>offensive</category>
  </module>
  <!-- this is a comment -->
  <module>
    <title>Attacking Enterprise Networks</title>
    <author co-author="LTNB0B">mrb3n</author>
    <tier difficulty="medium">2</tier>
    <category>offensive</category>
  </module>
</academy_modules>
```

El nodo raíz es `academy_modules`. A partir de él hay **nodos elemento** (`module`, `title`), **nodos atributo** (`difficulty="medium"`, `co-author="LTNB0B"`), **nodos texto** (el contenido `Web Attacks`, `mrb3n`) y **nodos comentario**. Sumando los nodos de *namespace* y de *processing instruction* —que rara vez tocaremos— hay <mark style="background: #ADCCFFA6;">7 tipos de nodo</mark> en total. Cada nodo elemento o atributo tiene exactamente un **padre** y un número arbitrario de **hijos**; los nodos con el mismo padre son **hermanos**. Toda consulta parte de un **nodo de contexto** que marca el punto de arranque — por eso la misma consulta puede dar resultados distintos según desde dónde se evalúe.

# Sintaxis XPath imprescindible

Estas son las piezas con las que se construyen los `payloads`. En el módulo trabajamos siempre con la **sintaxis abreviada** (la completa está en la especificación W3C).

**Selección de nodos:**

| Consulta | Selecciona |
| - | - |
| `module` | los nodos hijo `module` del nodo de contexto |
| `/` | el nodo raíz del documento |
| `//` | los descendientes del nodo de contexto (desde la raíz si la consulta empieza por `//`) |
| `.` | el nodo de contexto |
| `..` | el nodo padre |
| `@difficulty` | el nodo atributo `difficulty` |
| `text()` | los nodos texto hijos |

**Predicados** (filtran el resultado, como el `WHERE` de SQL; van entre corchetes `[]`):

| Consulta | Selecciona |
| - | - |
| `/academy_modules/module[1]` | el primer `module` (equivale a `[position()=1]`) |
| `/academy_modules/module[last()]` | el último `module` |
| `//module[tier=2]/title` | el `title` de los módulos con `tier` igual a 2 |
| `//module/tier[@difficulty="medium"]/..` | los módulos cuyo `tier` tiene `difficulty=medium` |

Los predicados admiten operandos aritméticos (`+ - * div mod`), de comparación (`= != < <= > >=`) y lógicos (`and`, `or`).

**Comodines y unión:**

| Consulta | Selecciona |
| - | - |
| `node()` | cualquier nodo |
| `*` | cualquier nodo elemento (no descendientes, a diferencia de `//`) |
| `@*` | cualquier nodo atributo |
| `//a/text() \| //b/text()` | une los resultados de dos consultas con el operador `\|` |

> [!info]+ El operador unión `|` es la clave de la exfiltración
> Igual que en SQLi la `UNION SELECT` permite injertar una segunda consulta, en XPath el operador `|` concatena el resultado de dos rutas. `' | //text()` filtrado en una consulta vulnerable devuelve **todos los nodos texto del documento** — la técnica base de la [[03 - Exfiltración de datos con XPath|exfiltración in-band]].

# La pregunta que decide todo: ¿qué versión de XPath hay detrás?

Casi todo el material público mezcla técnicas de XPath 1.0 y 2.0+ como si fueran el mismo lenguaje. No lo son, y <mark style="background: #FF5582A6;">la diferencia es la que separa "leer el XML" de "leer `/etc/passwd` y hacer SSRF"</mark>. Verificado contra la documentación oficial de cada stack:

| Stack | Versión que implementa | Fuente (cita literal) |
| - | - | - |
| **PHP** `DOMXPath` / `SimpleXML` | <mark style="background: #FFB8EBA6;">1.0</mark> | *"Allows to use XPath 1.0 queries on HTML or XML documents"* |
| **Python** `lxml` | 1.0 (+ EXSLT) | *"lxml supports XPath 1.0, XSLT 1.0 and the EXSLT extensions through libxml2 and libxslt"* |
| **Java** `javax.xml.xpath` (JDK) | 1.0 | *"The XPath API supports XML Path Language (XPath) Version 1.0"* |
| **.NET** `System.Xml.XPath` | 1.0 | — |
| **Saxon** (HE/PE/EE) | <mark style="background: #FFB86CA6;">2.0 / 3.1</mark> | el motor que hay que añadir a propósito |
| **BaseX**, **eXist-db** | 3.1 (XQuery) | bases de datos XML nativas |

<mark style="background: #8000E1A6;">La conclusión práctica: la inmensa mayoría de aplicaciones web son XPath **1.0**</mark>, donde `doc()`, `document()`, `unparsed-text()`, `codepoints-to-string()` y `matches()` **no existen**. Si un cheatsheet te ofrece `doc('http://atacante/')` para sacar una SSRF y el objetivo es PHP, no va a funcionar nunca — y pasarás una hora pensando que hay un filtro.

| Función | XPath 1.0 | XPath 2.0+ | Para qué sirve al atacante |
| - | - | - | - |
| `substring()`, `string-length()`, `count()`, `name()` | ✅ | ✅ | Extracción ciega y *schema walking* |
| `contains()`, `starts-with()`, `translate()` | ✅ | ✅ | Comparaciones y evasión de `=` |
| `concat()` | ✅ | ✅ | Construir cadenas |
| `doc()` / `document()` | ❌ | ✅ | <mark style="background: #FFB86CA6;">SSRF y exfiltración out-of-band</mark> |
| `unparsed-text()` | ❌ | ✅ | <mark style="background: #FFB86CA6;">Lectura de ficheros locales</mark> |
| `matches()` (regex) | ❌ | ✅ | Comparación potente, evasión |
| `codepoints-to-string()` | ❌ | ✅ | Fabricar caracteres **sin comillas** |
| `php:function()` | <mark style="background: #FF5582A6;">✅ si la app lo habilita</mark> | — | <mark style="background: #FF5582A6;">Ejecución de código PHP</mark> |
| `re:test()` (EXSLT) | ✅ en lxml, por defecto | — | Regex en un motor "1.0" |

> [!warning]+ Las dos excepciones que rompen la regla "1.0 = inofensivo"
> - <mark style="background: #FF5582A6;">**PHP permite llamar a funciones PHP desde XPath**</mark>. `DOMXPath::registerPhpFunctions()` *"enables the ability to use PHP functions within XPath expressions"*, y llamado sin argumentos es **sin restricciones**. Si la aplicación lo invoca, una XPath inyectada puede ejecutar código. Es el camino que convierte un 1.0 en un RCE → [[06 - Evasión de filtros y WAF en XPath]].
> - **lxml trae regex de EXSLT activada por defecto**: *"By default, XPath supports regular expressions in the EXSLT namespace"*, con el parámetro `regexp` que *"defaults to True"*. La función es `re:test()`, no `matches()`. Un motor 1.0 con un primitivo de regex disponible.

# Dónde aparece la XPath injection

<mark style="background: #FF5582A6;">Cualquier parámetro que termine dentro de una expresión XPath es candidato</mark>: campos de usuario/contraseña de un login contra `users.xml`, parámetros de búsqueda o filtrado sobre un catálogo XML, y valores que alimentan lectores de configuración. El patrón vulnerable canónico es la concatenación directa:

```php
$query = "/users/user[username/text()='" . $_POST['username'] . "' and password/text()='" . $_POST['password'] . "']";
```

A diferencia de SQL, XPath **no distingue comillas simples de dobles a nivel de motor** pero sí las usa para delimitar literales dentro del predicado, así que el carácter que rompe la consulta suele ser la comilla (`'` o `"`) que cierra el literal — igual que en el contexto *string* de la SQLi. No hay `UNION SELECT`, `information_schema` ni comentarios `--`; en su lugar se abusa del operador `|`, de funciones como `substring()`, `count()` o `name()`, y de la lógica booleana del predicado.

<mark style="background: #FFB8EBA6;">Y hay una superficie que casi nadie mapea</mark>: el parámetro que elige **qué campo se muestra**. Ese valor no cae en el predicado sino en la **ruta de nodo**, y es el que permite injertar un `| //text()` — ver [[03 - Exfiltración de datos con XPath|exfiltración]].

> [!warning]+ No confundir con XXE ni con XSLT injection
> Las tres tocan XML pero son bugs distintos, con remediaciones distintas. <mark style="background: #FFB8EBA6;">XPath injection manipula una **consulta** sobre un documento XML</mark>; el `XXE` abusa del **parser** para declarar entidades externas (LFI/SSRF); la [[00 - Inyección XSLT|XSLT injection]] inyecta en la **plantilla de transformación**. Identificar cuál tienes delante determina toda la explotación posterior — y la pista está en qué parte del flujo controlas: el dato consultado (XPath), el documento de entrada (XXE) o la hoja de estilo (XSLT).

El siguiente paso es la metodología para **detectar** el punto de inyección, identificar el motor y confirmar el contexto antes de explotar: [[01 - Detección de XPath Injection]].

> [!info]+ Fuentes
> Especificación: [XML Path Language (XPath) 1.0 (W3C)](https://www.w3.org/TR/1999/REC-xpath-19991116/) y [XPath 3.1](https://www.w3.org/TR/xpath-31/) · versiones por stack verificadas en [PHP `DOMXPath`](https://www.php.net/manual/en/class.domxpath.php), [lxml — XPath and XSLT](https://lxml.de/xpathxslt.html) y [Javadoc `javax.xml.xpath` (JDK 21)](https://docs.oracle.com/en/java/javase/21/docs/api/java.xml/javax/xml/xpath/package-summary.html) · [`DOMXPath::registerPhpFunctions`](https://www.php.net/manual/en/domxpath.registerphpfunctions.php) · [`CVE-2026-44962`](https://nvd.nist.gov/vuln/detail/CVE-2026-44962) verificada en NVD el 2026-12-27 · [PortSwigger — XPath injection](https://portswigger.net/web-security/xpath-injection).
