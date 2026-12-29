---
tags:
  - Web/Red-Team
  - SQLi
  - Tipo/Introduccion
Descripción: "La SQL injection es la explotación de una consulta que mezcla código y datos en una misma cadena, y de un parser que no sabe distinguirlos"
Fecha de actualización: 2026-12-29
Nota previa:
Nota siguiente: "[[01 - Detección de SQL Injection]]"
Area: "[[SQL Injection.base|SQL Injection]]"
---
La `SQL injection` (*SQLi*) es la **explotación de una consulta SQL que mezcla, sin separar, código y datos**. Pese a ser una de las vulnerabilidades más antiguas y documentadas, sigue apareciendo —cada vez en sitios menos obvios— y su impacto va desde el volcado completo de la base de datos hasta la ejecución de comandos en el servidor. Dominar SQLi exige primero entender cómo una aplicación web habla con su base de datos; los [[Consultas y operadores SQL|fundamentos de SQL]] son el prerrequisito.

# La raíz: una frontera de *parsing*, no de validación

Casi todo el material de SQLi empieza por "no confíes en la entrada del usuario", y esa formulación es la que lleva a los desarrolladores a escribir filtros que luego se evaden. La causa real es más concreta y más útil de entender.

Un cliente SQL no envía al motor una estructura de datos con "la consulta" por un lado y "los valores" por otro. Envía **una cadena de texto**, y el motor la pasa por un *lexer* y un *parser* que la trocean en tokens (palabras clave, identificadores, literales, operadores) y construyen un árbol sintáctico del que sale el plan de ejecución. <mark style="background: #ADCCFFA6;">La frontera entre "código" y "dato" existe únicamente dentro de ese parser, en forma de delimitadores: una comilla abre un literal, otra lo cierra</mark>.

De ahí se deduce todo lo demás. Cuando la aplicación construye la cadena concatenando entrada del usuario, el atacante no está "metiendo datos raros": <mark style="background: #8000E1A6;">está escribiendo, carácter a carácter, parte del texto que el parser va a tokenizar</mark>. Si consigue emitir un delimitador de cierre, los tokens siguientes se interpretan como código. El motor no tiene forma de saber que esa comilla la escribió un usuario y no el programador: para él son bytes del mismo *stream*.

Esto explica por qué las defensas tienen la jerarquía que tienen, y es la razón por la que [[09 - Mitigación de SQL Injection|parametrizar]] no es "una buena práctica más":

- **Escapar** la comilla es pelearse con el lexer en su propio terreno. Funciona mientras aciertes con *todos* los delimitadores, el *charset* y el contexto. Es frágil por diseño.
- **Parametrizar** cambia el protocolo: la sentencia con marcadores (`?`, `$1`) se envía y se parsea **primero**, el plan queda fijado, y los valores viajan después en un mensaje aparte. <mark style="background: #FFB86CA6;">Cuando el dato llega, ya no hay parser que engañar: el árbol sintáctico está construido</mark>.

Esa misma lógica predice dónde sobrevive la SQLi hoy: en las partes de la consulta que **no se pueden** enviar como parámetro (un nombre de columna, la dirección de un `ORDER BY`) y en los sitios donde alguien volvió a concatenar.

# Cómo las aplicaciones web usan SQL

Tras instalar un DBMS, la aplicación lo usa para almacenar y recuperar datos. En PHP, por ejemplo, se conecta y lanza consultas con `mysqli`:

```php
$conn = new mysqli("localhost", "root", "password", "users");
$query = "SELECT * FROM logins";
$result = $conn->query($query);
```

El problema nace cuando la consulta incorpora **entrada del usuario**. Un buscador de usuarios típico construye la query concatenando lo que el usuario escribe:

```php
$searchInput = $_POST['findUser'];
$query = "SELECT * FROM logins WHERE username LIKE '%$searchInput'";
$result = $conn->query($query);
```

<mark style="background: #FF5582A6;">Esa concatenación directa, sin sanear, es el patrón vulnerable</mark>. El dato del usuario pasa a formar parte del texto de la consulta, y el motor no distingue dónde acaba el dato y empieza el código.

# Anatomía de un SQL injection

En la query del buscador, todo lo que escribimos va dentro de `'%...'`. Si introducimos `admin`, queda `'%admin'` y se trata como término de búsqueda. Pero al introducir una comilla simple cerramos el literal y lo que sigue se interpreta como SQL. Con la entrada `1'; DROP TABLE users;` la consulta resultante sería:

```sql
SELECT * FROM logins WHERE username LIKE '%1'; DROP TABLE users;'
```

La comilla rompe el `LIKE`, y `DROP TABLE users` se ejecuta como sentencia propia. <mark style="background: #FFB86CA6;">La comilla sobrante final deja la consulta mal formada y provoca un error de sintaxis</mark> (`syntax error near "'"`), que en sí mismo es la primera señal de que hay inyección. Para que el ataque funcione, la query modificada debe quedar **sintácticamente válida**: como rara vez tenemos el código fuente, se recurre a [[03 - Uso de comentarios|comentarios]] o a equilibrar las comillas.

> [!warning]+
> El ejemplo del `DROP` apilado tras `;` **no funciona en MySQL** con la API estándar (`mysqli->query()` ejecuta una sola sentencia; haría falta `multi_query()`), pero **sí en MSSQL y PostgreSQL**, que permiten *stacked queries* por defecto. Es un matiz crítico de `fingerprinting`: la técnica de explotación depende del motor. En MySQL las inyecciones reales se apoyan en `UNION`, subconsultas y condiciones, no en apilar sentencias.

# Los dos ejes de la clasificación

La taxonomía habitual ("in-band, blind, out-of-band") mezcla dos preguntas distintas. Separarlas evita confusiones que luego cuestan horas de explotación:

| **Eje**                | **Pregunta**                                           | **Valores**                                                                   |
| ---------------------- | ------------------------------------------------------ | ----------------------------------------------------------------------------- |
| *Canal de salida*      | ¿Por dónde me vuelve el dato?                          | In-band (`UNION`, error) · Blind (booleano, tiempo) · Out-of-band (DNS, HTTP) |
| *Momento de ejecución* | ¿El payload detona en mi petición o en otra posterior? | Primer orden · [[07 - SQL Injection de segundo orden\|Segundo orden]]         |

Son **ortogonales**: existe la segundo-orden a ciegas por tiempo igual que la de primer orden con `UNION` visible. Confundirlos es el motivo por el que muchos escáneres no encuentran la segundo-orden: prueban los canales de salida, pero solo observan la respuesta **inmediata**.

![[types_of_sqli.jpg]]

Sobre el eje del canal de salida:

- **In-band**: la salida aparece en la misma respuesta. Dos variantes: `Union Based` (se usa `UNION` para dirigir el resultado a columnas visibles) y `Error Based` (se provoca un error de conversión o de [[XPath Injection.base|Xpath]] que arrastra el dato al mensaje).
- **Blind**: no hay salida directa; se infiere dato a dato con un **oráculo** binario. `Boolean Based` (una condición decide si la página responde de una u otra forma), `Time Based` (una condición introduce un retardo) y el canal que HTB omite, el **error condicional** (la condición decide si hay error o no).
- **Out-of-band (OOB)**: sin acceso a la salida ni al tiempo, se obliga al servidor a conectar con un dominio que controlamos. Es el único canal que delata una inyección totalmente muda.

> [!info]+
> Cada tipo se trabaja en su módulo del path: la **`Union Based`** en este; la **`Boolean`/`Time Based`** y la **OOB** en [[01 - Introducción a Blind SQL Injection|Blind SQL Injection]]; la **`Error Based`** y la de [[07 - SQL Injection de segundo orden|segundo orden]] en SQLi avanzado; los canales no estándar en [[01 - Oráculos no convencionales]].

# Qué dicen los datos en 2026 (y por qué se contradicen)

Dos referencias que se citan a la vez y apuntan en direcciones opuestas:

- En el **OWASP Top 10:2025** (publicado en noviembre de 2025) la categoría *Injection* **baja a la quinta posición**, `A05:2025`. Es la primera vez en la historia de la lista que sale del top 3. Arriba quedan Broken Access Control (#1), Security Misconfiguration (#2) y la nueva Software Supply Chain Failures (#3).
- En el **CWE Top 25 de 2025**, `CWE-89` (SQL Injection) **sube al puesto 2**, desde el 3 que ocupaba en 2024.

No es una contradicción: <mark style="background: #FFB86CA6;">miden cosas distintas</mark>. El OWASP Top 10 se construye sobre la **tasa de incidencia** en aplicaciones escaneadas —y ahí los frameworks modernos, que parametrizan por defecto, han hecho su trabajo—. El CWE Top 25 se construye sobre **CVE reales y su presencia en el catálogo KEV** de CISA, es decir, sobre vulnerabilidades explotadas de verdad en productos concretos. <mark style="background: #FF5582A6;">La lectura conjunta es la que importa para un pentester: la SQLi es menos frecuente por aplicación, pero cuando aparece se explota y se arma antes que casi cualquier otra cosa</mark>.

# Dónde sobrevive SQLi hoy

<mark style="background: #FFB8EBA6;">El uso generalizado de `prepared statements` y ORMs ha reducido drásticamente la SQLi clásica</mark>, pero <mark style="background: #FF5582A6;">no la ha erradicado</mark>. Los nichos, ordenados por rentabilidad real en bug bounty:

- **Cláusulas no parametrizables** (`ORDER BY`, `LIMIT`, nombres de tabla o columna), que incluso los ORM construyen concatenando — ver [[00 - Inyección en identificadores y cláusulas no parametrizables]].
- **Métodos *raw* de ORM** (`.raw()`, `$queryRawUnsafe`, `createQuery`) y *operator injection*: ver [[11 - Inyección en ORMs]].
- **APIs y cuerpos JSON/GraphQL**, donde la entrada llega por rutas que escapan a la validación del formulario clásico.
- **Cabeceras y cookies** reflejadas en consultas de logging o analítica.
- **Inyección de [[07 - SQL Injection de segundo orden|segundo orden]]**, donde el dato malicioso se almacena y detona en una consulta posterior.
- **Código legacy y dispositivos embebidos** (routers, NAS, cámaras, paneles internos), donde nunca llegó el framework que parametriza.

El impacto justifica el esfuerzo: <mark style="background: #FFB86CA6;">lectura y modificación de datos arbitrarios, bypass de autenticación, y —según privilegios— lectura/escritura de ficheros y ejecución de comandos en el host del DBMS</mark>. El siguiente paso es saber **detectarla** de forma metódica: [[01 - Detección de SQL Injection]].

> [!important]+ SQL no es la única inyección del backend
> `A05 Injection` del OWASP Top 10 cubre **toda** la familia, y en un objetivo real el almacén no siempre es relacional. El método es el mismo —entrada que cruza de dato a sintaxis— y cambian el lenguaje y el repertorio:
>
> | Si el backend es… | La clase es | Diferencia clave con SQLi |
> | - | - | - |
> | Un documento XML | [[00 - Introducción a XPath Injection\|XPath Injection]] | No hay `UNION` ni comentarios; el `' or '1'='1` sí funciona |
> | Un directorio (AD, OpenLDAP) | [[00 - Introducción a LDAP Injection\|LDAP Injection]] | Notación prefija, y **dos** superficies: filtro y DN |
> | MongoDB, CouchDB, Redis | [[01 - Introducción a la NoSQL injection\|NoSQL Injection]] | Operadores (``, ``) en vez de sintaxis de cadena |
> | Un motor de plantillas | [[00 - Motores de plantillas e introducción a SSTI\|SSTI]] | <mark style="background: #FFB86CA6;">Es clase RCE, no clase lectura-de-datos</mark> |
> | Una transformación XML | [[00 - Inyección XSLT\|XSLT]] | El payload depende del **procesador**, no del lenguaje |
>
> Conviene saberlo al detectar: un `'` que rompe la respuesta no implica SQLi. El [[08 - Playbook de LDAP Injection\|playbook de LDAP]] y el [[10 - Playbook de XPath Injection\|de XPath]] empiezan justo por distinguir cuál de las tres tienes delante.

> [!info]+ Variante moderna — `text-to-SQL`
> Cuando un LLM traduce lenguaje natural a SQL, el atacante no controla un valor dentro de la consulta: controla **la consulta entera**. Las sentencias preparadas dejan de aplicar, porque <mark style="background: #FF5582A6;">no hay plan fijo del que separar los datos</mark> — la defensa se desplaza a los privilegios de la cuenta y a una capa de autorización por fila. Ver [[02 - SQL injection a través del LLM]].

> [!info]+ Fuentes
> - [OWASP Top 10:2025 — A05 Injection](https://owasp.org/Top10/2025/A05_2025-Injection/) (posición y criterio de la lista) · [Introducción a la edición 2025](https://owasp.org/Top10/2025/0x00_2025-Introduction/)
> - [CWE Top 25 2025](https://cwe.mitre.org/top25/archive/2025/2025_cwe_top25) y [edición 2024](https://cwe.mitre.org/top25/archive/2024/2024_top25_list) (puesto de `CWE-89` y metodología basada en CVE/KEV)
> - [PortSwigger — SQL injection](https://portswigger.net/web-security/sql-injection) (taxonomía por canal de salida)

> [!info]+ El procedimiento completo
> El procedimiento de principio a fin —de la detección al volcado, con las ramas de blind y evasión— está en [[10 - Playbook de SQL Injection]].
