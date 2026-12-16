---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - File-Inclusion
Descripción: "php filter convierte una inclusión que ejecuta en una lectura que devuelve fuente, y es el wrapper que ninguna directiva de allow_url_ bloquea"
Fecha de actualización: 2026-12-15
Nota previa: "[[04 - Traversal en la capa de servidor - Apache, Nginx, IIS y proxies]]"
Nota siguiente: "[[06 - PHP wrappers II - RCE y filter chains]]"
Area: "[[File Inclusion.base|File Inclusion]]"
---

Una LFI en PHP tiene un problema que no tienen las demás: <mark style="background: #ADCCFFA6;">`include()` **ejecuta** lo que incluye</mark>. Pedir `config.php` no devuelve credenciales, devuelve una página en blanco: el fichero se ejecutó, definió unas variables y no imprimió nada. Los [wrappers de PHP](https://www.php.net/manual/en/wrappers.php) resuelven esto convirtiendo la inclusión en una lectura filtrada.

# Por qué Base64 y no texto plano

La explicación habitual —"Base64 impide que el código se ejecute"— describe el efecto pero no la causa, y la causa importa para elegir filtro.

El parser de PHP trabaja en dos modos: fuera de `<?php … ?>` el contenido se **imprime** tal cual; dentro, se **ejecuta**. Un fichero PHP incluido entra en modo ejecución en cuanto aparece la etiqueta de apertura. <mark style="background: #8000E1A6;">Lo que hace falta, entonces, no es "evitar la ejecución" sino **garantizar que la secuencia `<?` no aparezca en la salida**</mark>. Base64 lo garantiza por construcción: su alfabeto es `A-Z a-z 0-9 + / =`, y ahí no hay ni `<` ni `?`.

Eso también explica por qué otros filtros sirven igual, y por qué algunos no:

| Filtro | ¿Neutraliza `<?` | Comentario |
| - | :-: | - |
| `convert.base64-encode` | ✅ | El estándar. Alfabeto cerrado, sin caracteres de etiqueta |
| `convert.quoted-printable-encode` | ✅ | Alternativa real cuando un WAF bloquea la cadena `base64` |
| `string.rot13` | ⚠️ | Rota letras, **no** símbolos: `<?php` queda como `<?cuc`, así que **sigue abriendo etiqueta**. Inútil para esto |
| `string.toupper` / `tolower` | ❌ | No toca símbolos |
| `convert.iconv.*` a UTF-16 | ⚠️ | Intercala bytes nulos y rompe la etiqueta, pero la salida es ilegible por HTTP |
| `zlib.deflate` | ✅ | Comprime; hay que encadenarlo con Base64 para que viaje por HTTP |

<mark style="background: #FF5582A6;">`string.rot13` aparece en varias guías como alternativa a Base64 y no funciona para este fin</mark>: ROT13 solo afecta a `[A-Za-z]`, así que el `<?` sobrevive intacto y PHP vuelve a entrar en modo ejecución.

# La sintaxis, completa

```text
php://filter/read=<lista>/resource=<objetivo>
php://filter/write=<lista>/resource=<objetivo>
php://filter/<lista>/resource=<objetivo>          ← se aplica a AMBAS cadenas
```

Tres reglas del manual que evitan la mayoría de los fallos silenciosos:

1. **`resource` va al final**: *"must be located at the end of your `php://filter` specification"*. Si lo pones antes del `read=`, el wrapper no se arma y recibes un error genérico que parece un `404`.
2. **Los filtros se encadenan con `|`**: *"Multiple filter chains can be specified on one path"*, *"separated by the pipe character (`|`)"*. El ejemplo del propio manual es `php://filter/read=string.toupper|string.rot13/resource=...`.
3. **Sin `read=` ni `write=`, la lista se aplica a las dos direcciones.** Es lo que ves en las cadenas generadas automáticamente, donde no aparece ningún `read=`.

> [!important]+ `php://filter` no lo bloquea `allow_url_fopen`
> La tabla de resumen del manual para `php://filter` es inequívoca: en la fila *"Restricted by `allow_url_fopen`"* pone **"No"**. <mark style="background: #FFB86CA6;">Es decir, el endurecimiento más habitual de PHP no afecta a este wrapper</mark>, y por eso es la primera cosa que hay que probar en cualquier *sink* de PHP que acepte una ruta.
>
> La fila de `allow_url_include` dice *"`php://input`, `php://stdin`, `php://memory` and `php://temp` only"* — una afirmación que **no concuerda con el código fuente** y que se desmonta con detalle en [[06 - PHP wrappers II - RCE y filter chains|la nota siguiente]].

# El uso básico

```shell-session
$ curl -s "http://target/index.php?language=php://filter/read=convert.base64-encode/resource=config" \
  | grep -oE '[A-Za-z0-9+/=]{40,}' | base64 -d
```

<mark style="background: #FFB8EBA6;">Funciona incluso con la extensión `.php` añadida por el código</mark>: si el *sink* es `include($_GET['language'] . ".php")`, se pide `resource=config` y la concatenación produce `config.php`. Ésta es la respuesta real al problema de [[02 - Bypasses de filtros - traversal, encoding y normalización|la extensión añadida]], y la razón de que los bypasses de null byte ya no hagan falta.

# Trucos operativos que marcan la diferencia

**Comprimir antes de codificar.** Un fichero de código de 200 KB en Base64 son 270 KB de respuesta, y a menudo supera algún límite intermedio. Encadenando `zlib.deflate` delante, el tamaño cae mucho:

```text
php://filter/read=zlib.deflate|convert.base64-encode/resource=vendor/autoload
```

```shell-session
$ curl -s "http://target/?language=php://filter/read=zlib.deflate|convert.base64-encode/resource=config" \
  | grep -oE '[A-Za-z0-9+/=]{40,}' | base64 -d | python3 -c "import sys,zlib; sys.stdout.buffer.write(zlib.decompress(sys.stdin.buffer.read(), -15))"
```

El `-15` del `wbits` no es opcional, y el motivo lo da el manual: *"Compression filters do **not** generate headers and trailers used by command line utilities such as `gzip`"*. <mark style="background: #FF5582A6;">La salida es *raw deflate* sin cabecera</mark>, así que `gunzip` falla y hay que pedir explícitamente el modo sin cabecera. Es el error que hace pensar que el payload no funcionó.

**Partir la salida en líneas.** `convert.base64-encode` admite parámetros: `line-length` (*"the base64 output will be split into chunks of `line-length` characters each"*) y `line-break-chars`. Útil cuando la aplicación recorta o reformatea cadenas muy largas.

**Rodear un WAF que bloquea la palabra `base64`.** `convert.quoted-printable-encode` cumple la misma función y rara vez está en las listas negras.

**Saber qué filtros hay de verdad.** El manual avisa de que su lista es parcial: *"Your version of PHP may have more filters (or fewer) than those listed here"*, y recomienda `stream_get_filters()`. En un contexto *whitebox* esa llamada resuelve en un segundo si `iconv` está disponible —requisito de `convert.iconv.*`, que el manual condiciona a que *"iconv support is enabled"*— y por tanto si las [[06 - PHP wrappers II - RCE y filter chains|filter chains]] son viables.

# El catálogo, para no tener que buscarlo

| Categoría | Filtros | Disponibilidad |
| - | - | - |
| **String** | `string.rot13`, `string.toupper`, `string.tolower`, `string.strip_tags` | `strip_tags` *"has been DEPRECATED as of PHP 7.3.0"* |
| **Conversion** | `convert.base64-encode`, `convert.base64-decode`, `convert.quoted-printable-encode`, `convert.quoted-printable-decode`, `convert.iconv.*` | `iconv.*` solo *"if iconv support is enabled"* |
| **Compression** | `zlib.deflate`, `zlib.inflate`, `bzip2.compress`, `bzip2.decompress` | *"available if zlib support is enabled"* / *"if bz2 support is enabled"* |
| **Encryption** | `mcrypt.*`, `mdecrypt.*` | *"DEPRECATED as of PHP 7.1.0"* — descartable en cualquier objetivo actual |

La sintaxis de `convert.iconv.*` acepta dos formas que el manual declara *"semantically equivalent"*: `convert.iconv.<entrada>.<salida>` y `convert.iconv.<entrada>/<salida>`. <mark style="background: #FFB8EBA6;">La variante con barra es un bypass de WAF gratuito</mark> cuando una regla busca el punto separador.

# De leer un fichero a reconstruir la aplicación

Leer `config.php` es el principio. El valor está en el mapa completo, y el método es iterativo:

```text
1. index.php  →  localiza los include/require y las rutas de configuración
2. Sigue cada referencia; cada fichero revela más referencias
3. En paralelo, fuzzea nombres que el código no enlaza:
   ffuf -w .../directory-list-2.3-small.txt -u http://target/FUZZ.php
   (con LFI no filtras por código de estado: lees 200, 301, 403... todos)
4. Objetivos de alto valor, en este orden:
   .env · config.php · composer.json (→ versiones para buscar CVEs)
   vendor/composer/installed.json (→ inventario exacto de dependencias)
   .git/config · docker-compose.yml · Dockerfile
```

`composer.json` y `vendor/composer/installed.json` son los más infravalorados: <mark style="background: #FFB86CA6;">te dan la versión exacta de cada librería del proyecto</mark>, lo que convierte un ejercicio de caja negra en una búsqueda dirigida de CVEs y de gadgets de deserialización. Qué se hace después con el código está en [[01 - Taint tracking manual - de la source al sink|taint tracking manual]], y el catálogo de objetivos de lectura, en [[10 - De lectura arbitraria a compromiso total]].

> [!info]+ Reutilización en otros ataques
> `php://filter` no es exclusivo de LFI: cualquier *sink* que acepte una ruta o una URI lo admite. Aparece en [[14 - Introducción a XXE|XXE]] (como `SYSTEM "php://filter/..."` para exfiltrar ficheros que romperían el parser XML), en el [[06 - Uploads limitados - SVG, polyglots y metadatos|XXE por SVG]], y en cualquier `file_get_contents`, `simplexml_load_file` o `fopen` con entrada controlada.

> [!info]+ Fuentes
> - [php.net — `php://`](https://www.php.net/manual/en/wrappers.php.php) (sintaxis, posición de `resource`, encadenado con `|`, tabla de restricciones, límite de 2 MB de `php://temp`)
> - [php.net — Filtros](https://www.php.net/manual/en/filters.php) y sus cuatro categorías: [String](https://www.php.net/manual/en/filters.string.php), [Conversion](https://www.php.net/manual/en/filters.convert.php) (parámetros de `base64-encode`, sintaxis de `iconv`), [Compression](https://www.php.net/manual/en/filters.compression.php) (sin cabeceras gzip), [Encryption](https://www.php.net/manual/en/filters.encryption.php)
> - [PayloadsAllTheThings — File Inclusion](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/File%20Inclusion)

Leer es la mitad. La otra mitad —convertir este mismo wrapper en ejecución de comandos sin subir nada— es la técnica que redefinió el ataque: [[06 - PHP wrappers II - RCE y filter chains]].
