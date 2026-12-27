---
tags:
  - Web/Red-Team
  - Web-Services
  - Pentesting/Explotacion
Descripción: "Del dynamic dispatch sobre la URL al catálogo completo de inyecciones que caben en un cuerpo XML, con las técnicas de evasión propias del parser"
Fecha de actualización: 2026-12-23
Nota previa: "[[03 - SOAP Action Spoofing]]"
Nota siguiente: "[[05 - Ataques a xmlrpc.php]]"
Area: "[[Web Services.base|Web Services]]"
---

La *command injection* es de las vulnerabilidades más críticas en web services: <mark style="background: #FFB86CA6;">ejecuta comandos del sistema directamente en el back-end</mark>. Si el servicio usa entrada controlada por el usuario para construir o invocar un comando, un atacante puede subvertirlo. La teoría general está en [[00 - Introducción a Command Injection|Command Injection]]; aquí el foco es cómo aparece en un servicio programático.

# El escenario: un servicio de conectividad

Servicios que hacen `ping` a un host que eliges (paneles de router, comprobadores de conectividad) son terreno habitual. El del lab reside en `http://<TARGET>:3003/ping-server.php/ping`, con este código fuente:

```php
<?php
function ping($host_url_ip, $packets) {
    if (!in_array($packets, array(1, 2, 3, 4))) {
        die('Only 1-4 packets!');
    }
    $cmd = "ping -c" . $packets . " " . escapeshellarg($host_url_ip);
    echo implode("\n", array("Command:", $cmd, "Returned:", shell_exec($cmd)));
}

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $prt = explode('/', $_SERVER['PATH_INFO']);
    call_user_func_array($prt[1], array_slice($prt, 2));
}
?>
```

# El bug no está donde parece

A primera vista el objetivo sería inyectar en el argumento del `ping`. Pero <mark style="background: #FFB8EBA6;">`escapeshellarg()` está bien aplicado</mark>: envuelve `$host_url_ip` en comillas simples y escapa las existentes, neutralizando la inyección de argumentos clásica. Ese camino está cerrado.

El fallo real está en la última línea:

```php
call_user_func_array($prt[1], array_slice($prt, 2));
```

<mark style="background: #FF5582A6;">`call_user_func_array` invoca la función **cuyo nombre viene en la URL** (`$prt[1]`)</mark>, con los siguientes segmentos como argumentos. La petición prevista es `.../ping-server.php/ping/<IP>/3` → llama a `ping('<IP>', '3')`. Pero nada obliga a que la función sea `ping`:

```shell-session
$ curl http://<TARGET>:3003/ping-server.php/system/ls
index.php
ping-server.php
```

`.../ping-server.php/system/ls` invoca `system('ls')` directamente. <mark style="background: #8000E1A6;">El atacante elige qué función PHP se ejecuta</mark> — `system`, `exec`, `passthru`, `shell_exec`… con sus argumentos. RCE total sin tocar el `ping`.

> [!warning]+ La lección: sanea el dato correcto
> Es un fallo de manual y aleccionador: los desarrolladores blindaron el argumento del comando (`escapeshellarg`) pero <mark style="background: #FFB86CA6;">dejaron que el usuario controlara **qué función se llama**</mark>. Sanear la entrada equivocada da falsa sensación de seguridad. Patrones peligrosos a buscar en código: `call_user_func`, `call_user_func_array`, `$$var`, `array_map($fn, ...)` con `$fn` controlable — todo *dynamic dispatch* sobre entrada del usuario.

# Todo lo que cabe en un cuerpo SOAP

El laboratorio enseña un caso de *dynamic dispatch*, pero en un servicio SOAP real el dato controlado llega por un parámetro del `Body`, y desde ahí alimenta a lo que sea que haya detrás. El catálogo, con lo que delata cada uno:

| Inyección | Dónde cae | Señal |
| - | - | - |
| <mark style="background: #FFB86CA6;">[[14 - Introducción a XXE\|XXE]]</mark> | El parser del propio sobre | La primera prueba siempre: el mensaje **es** XML |
| [[00 - Introducción a SQL Injection\|SQLi]] | El parámetro acaba en una consulta | *Fault* con el error del driver |
| [[00 - Introducción a XPath Injection\|XPath]] | El servicio consulta un XML de configuración o de usuarios | Muy común en SOAP, donde los datos ya son XML |
| [[00 - Introducción a LDAP Injection\|LDAP]] | Autenticación corporativa detrás del servicio | `(&(uid=*)(...))` altera el resultado |
| Command injection | Operaciones de red, conversión de ficheros, informes | El caso de arriba |
| [[00 - Motores de plantillas e introducción a SSTI\|SSTI]] | Generación de documentos o correos desde el parámetro | — |
| Path traversal | Parámetros de nombre de fichero, y los `xs:base64Binary` | `../../` en el nombre del adjunto |
| **Deserialización** | El serializador del framework, antes de tu código | [[06 - El SOAP vivo de 2026 - WCF, ASMX y la traducción a REST]] |

El orden de prueba que rinde: **XXE primero** (ataca el parser, que está antes que toda la lógica y por tanto antes que toda la validación), después XPath y SQLi en cada parámetro, y las demás según lo que la operación diga hacer.

## Inyectar cuando el parámetro está tipado

El WSDL declara tipos, y el framework los valida antes de llegar al código. Un `xs:int` no admite `' OR 1=1--`. Lo que funciona:

- **Buscar los `xs:string` sin restricciones**, que son la mayoría. El tipado protege a los campos numéricos y a nadie más.
- **`CDATA`** para meter caracteres que romperían el XML sin tener que escaparlos:
  ```xml
  <cmd><![CDATA[; cat /etc/passwd #]]></cmd>
  ```
- **Referencias de carácter** para evadir filtros de cadena que corren **antes** del parser: `&#x27;` por `'`, `&#59;` por `;`. <mark style="background: #FFB8EBA6;">El WAF ve `&#x27;` y el parser entrega `'` a la aplicación</mark>, que es exactamente el desincronismo de siempre.
- **Elementos repetidos**: dos veces el mismo parámetro, uno benigno y otro con el payload. Qué valor gana depende del parser, y a menudo no es el que validó el filtro.
- **Atributos en vez de texto**, si el esquema lo permite: muchas validaciones solo inspeccionan el contenido de los elementos.
- **El `Header`**, no solo el `Body`: los campos de WS-Security, el `wsa:To` y cualquier cabecera propia llegan a código que casi nunca se audita.

> [!error]+ Los dos límites que invalidan estos payloads, y que hay que tener claros
> **1. Dentro de `CDATA` no se decodifica nada.** La spec define la sección CDATA como un bloque *"used to escape blocks of text containing characters which would otherwise be recognized as markup"*: dentro, ni entidades ni referencias de carácter se reconocen. <mark style="background: #FF5582A6;">Combinar las dos técnicas no funciona</mark>: `<![CDATA[&#x27;]]>` entrega literalmente los seis caracteres `&#x27;`, no una comilla. Son alternativas, nunca acumulables. Y el propio `CDATA` no puede contener la cadena `]]>`, así que un payload que la necesite hay que partirlo en dos secciones.
>
> **2. Las referencias de carácter cuelan datos, no estructura.** Esto es lo que más se malinterpreta: `&#60;` **no** inyecta un `<` que el parser trate como apertura de etiqueta. El parser lo resuelve *después* de decidir la estructura del documento, así que lo entrega a la aplicación como el carácter `<` dentro del valor de texto. Eso basta y sobra para una SQLi, un `;` de shell o un `(` de LDAP —que es lo que buscas—, pero **no** sirve para inyectar elementos XML nuevos ni para escapar del elemento actual. Para eso hace falta inyectar markup sin codificar, que es el caso en que la aplicación concatena tu valor dentro de un XML que construye ella ([[03 - SOAP Action Spoofing]] y el XML injection clásico).

> [!warning]+ La doble decodificación
> Un payload que pasa por XML lleva **dos** capas: la del parser XML (entidades) y la del destino final (SQL, shell, LDAP). Si el payload llega íntegro pero no ejecuta, suele ser porque el escape de una capa anula la otra; prueba a codificar solo en una. Y al revés: un `&amp;&amp;` que el parser convierte en `&&` es la forma de colar un encadenamiento de comandos a través de un filtro que busca `&&` literal.

Siguiente: el caso especial de XML-RPC en WordPress, con sus vectores propios más allá del RCE: [[05 - Ataques a xmlrpc.php]].

## Fuentes

- OWASP — [XML Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/XML_Security_Cheat_Sheet.html) · [OS Command Injection Defense](https://cheatsheetseries.owasp.org/cheatsheets/OS_Command_Injection_Defense_Cheat_Sheet.html)
- PHP — [`escapeshellarg`](https://www.php.net/manual/en/function.escapeshellarg.php) y [`call_user_func_array`](https://www.php.net/manual/en/function.call-user-func-array.php)
- W3C — [XML 1.0](https://www.w3.org/TR/xml/): §2.4 *Character Data and Markup*, §2.7 *CDATA Sections* (*"used to escape blocks of text containing characters which would otherwise be recognized as markup"*, delimitadores `<![CDATA[` y `]]>`) y §4.6 *Predefined Entities* — verificado el 2026-12-23
- HTB Academy — *Web Service & API Attacks* (laboratorio de partida)
