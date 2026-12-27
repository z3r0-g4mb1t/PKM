---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
Descripción: "Cómo decide un WAF y cómo se evade: filtro de app vs perímetro, paranoia levels del CRS, encoding, HPP, confusión de Content-Type y escribir un tamper"
Fecha de actualización: 2026-12-26
Nota previa: "[[01 - Oráculos no convencionales]]"
Nota siguiente: "[[03 - Detección y telemetría de SQL injection]]"
Area: "[[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]]"
---
Evadir un filtro es inútil si no sabes **qué** y **cómo** filtra. Esta nota separa los dos adversarios —el filtro de la aplicación y el WAF perimetral— porque se evaden de forma distinta, y desarrolla el repertorio moderno más allá del `/**/` y las mayúsculas mixtas de [[05 - Bypass de caracteres comunes|la nota de bypass]].

# Primero: ¿filtro de app o WAF?

Son adversarios distintos y confundirlos hace perder tiempo:

| | Filtro de aplicación | WAF perimetral |
| - | - | - |
| Dónde | En el código, tras recibir la petición | Antes, en el CDN/proxy |
| Qué mira | Un parámetro concreto, con su lógica | Toda la petición, con firmas genéricas |
| Síntoma de bloqueo | 200 con mensaje propio, o 500 | **403/406/429**, página del CDN, `Server` cambiado |
| Cómo se evade | Equivalencias que su regex no contempla | Sintaxis que su parser no modela |

<mark style="background: #FF5582A6;">La prueba de 10 segundos</mark>: envía el payload a un parámetro inexistente o a una ruta que no existe. Si igual da 403, el bloqueo es del **WAF** (es independiente del parámetro). Si solo bloquea en el parámetro real, es **filtro de app**.

# Entender el WAF: cómo decide

No se evade a ciegas lo que se puede modelar. El OWASP **Core Rule Set** (CRS v4, el motor de ModSecurity y de muchos WAF comerciales) decide en dos capas:

- **`libinjection`**: un **tokenizador**, no una lista de palabras. Convierte el payload en una huella de tokens (`s&1c` para `' OR 1=1`) y la compara con un catálogo de huellas de SQLi conocidas. Es la regla **942100** y vive en **paranoia level 1**. <mark style="background: #ADCCFFA6;">Resistente a mayúsculas y comentarios (los normaliza), vulnerable a payloads cuya huella no esté catalogada</mark>.
- **Reglas por patrón** (regex): detectan `UNION SELECT`, `information_schema`, funciones peligrosas. Están repartidas por **paranoia levels** crecientes (`942130` boolean-based en PL2, etc.).

Los **paranoia levels** (1–4) son el dial clave: PL1 detecta lo evidente con pocos falsos positivos; subir detecta más y rompe más tráfico legítimo. <mark style="background: #8000E1A6;">Casi todo el mundo despliega en PL1, así que la evasión se apunta a lo que PL1 no cubre</mark>. El sandbox del CRS acepta la cabecera `x-crs-paranoia-level` para probar niveles.

# El repertorio de evasión, por técnica

## Encoding y doble encoding

El WAF decodifica una vez; si la app decodifica **otra** vez, un doble-encoding pasa el WAF y se reconstituye en la app:

```text
%2527    -> el WAF ve %27, la app lo decodifica a '
%25%32%37-> triple capa
```

Variantes: Unicode (`%u0027`), *overlong* UTF-8, y la clave de JSON `\u0027` que el parser del backend convierte en comilla **después** del WAF.

## Comentarios y espacios

`UN/**/ION`, `/*!50000UNION*/` (comentario ejecutable de MySQL), sustitutos de espacio (`%0a`, `%09`, `%0c`, paréntesis). Útiles contra filtros de app por regex; <mark style="background: #FFB8EBA6;">cada vez menos contra WAFs modernos, porque `libinjection` normaliza comentarios antes de tokenizar</mark>.

## HTTP Parameter Pollution (HPP)

Enviar el mismo parámetro dos veces. El WAF y el backend pueden quedarse con copias distintas:

```http
?id=1&id=2' UNION SELECT ...
```

Si el WAF inspecciona la primera ocurrencia y el servidor de aplicación usa la última (o las concatena, como PHP/`HPP`), el payload llega sin pasar por la firma. Depende del par WAF↔framework.

## Confusión de `Content-Type`

<mark style="background: #FF5582A6;">Muchos WAF solo parsean el cuerpo si el `Content-Type` es uno que conocen</mark>. Declarar un tipo que el WAF no inspecciona pero el framework sí acepta deja pasar el payload en el cuerpo:

```http
Content-Type: application/xml        (el WAF no parsea XML, el framework de Spring sí)
Content-Type: text/plain             (algunos frameworks aún leen el body)
```

## Transfer-Encoding: chunked

Partir el cuerpo en *chunks* hace que un WAF que no reensambla vea fragmentos sin la firma completa, mientras el servidor web reensambla el payload entero. Es primo del [[06 - Introducción a HTTP Request Smuggling|request smuggling]].

## Sintaxis que el WAF no modela

La categoría más potente en 2026, porque no ofusca un payload conocido sino que usa una **gramática** que el WAF no implementa:

- **SQL-en-JSON** (Claroty 2022): operadores `->`, `JSON_EXTRACT`. Parcheado en los grandes WAF desde 2023, vivo en los desactualizados.
- **Dollar quoting** de PostgreSQL (`$$`), funciones poco comunes, sintaxis de un motor que el WAF asume que no está.
- **Comentarios condicionales por versión** (`/*!80000 ... */`).

# Evadir el filtro de app: el método

Contra un filtro de código, la evasión es **sistemática**, no creativa: identifica qué prohíbe (leyéndolo en white-box, o por prueba/error) y sustituye cada elemento prohibido por un equivalente. El primer diagnóstico es **"¿el filtro borra o rechaza?"**: si borra la keyword una vez, `UNIUNIONON` se recompone; si rechaza, hay que evitarla por completo. El [[03 - Live-debugging de aplicaciones Java|debugger]] y los [[04 - Búsqueda de errores SQL en los logs|logs]] muestran cómo queda el payload tras el filtro, y convierten la adivinanza en observación.

# Escribir un tamper de sqlmap

Cuando una transformación concreta evade el WAF, se automatiza como un *tamper script* de [[SQLMap.base|sqlmap]] y se encadena con otros. Un tamper es una función `tamper(payload)` que devuelve el payload transformado:

```python
# tamper/space2json.py  (ejemplo: sustituye espacios por un comentario que el WAF no ve)
from lib.core.enums import PRIORITY
__priority__ = PRIORITY.NORMAL

def tamper(payload, **kwargs):
    return payload.replace(" ", "/**/") if payload else payload
```

```shell-session
$ sqlmap -u "https://target/?id=1" --tamper=space2comment,charencode,between --random-agent
```

<mark style="background: #ADCCFFA6;">Los tampers se **componen**</mark>: `between` reemplaza `>` por `NOT BETWEEN`, `charencode` codifica, `space2comment` sustituye espacios. Combinarlos según lo que bloquee el WAF concreto es la forma automatizada de lo que harías a mano. sqlmap trae decenas (`--list-tampers`), pero el filtro a medida casi siempre pide uno propio.

> [!danger]+
> Evadir el WAF no es gratis: <mark style="background: #FF5582A6;">cada payload bloqueado queda registrado</mark>, y una ráfaga de 403 es exactamente lo que dispara la revisión del Blue Team y el bloqueo por IP. En un engagement real, afina el payload con pocas peticiones y, si tienes el código, desarróllalo en local. La huella que dejas y cómo reducirla están en [[03 - Detección y telemetría de SQL injection]].

Evadir es la cara ofensiva; la defensiva —qué telemetría dejas y cómo la lee el equipo azul— es la nota siguiente: [[03 - Detección y telemetría de SQL injection]]. El **motor** que hay detrás de todo esto (modelo de seguridad negativa, cadena de transformaciones, aritmética del *anomaly scoring* y las tres grietas estructurales del modelo) está desarrollado en [[09 - WAF por dentro - motores, reglas y anomaly scoring]].

> [!info]+ Fuentes
> - [OWASP CRS — Paranoia levels](https://coreruleset.org/docs/concepts/paranoia_levels/) y [sandbox con `x-crs-paranoia-level`](https://coreruleset.org/docs/development/sandbox/) · [regla 942100 / libinjection](https://github.com/coreruleset/coreruleset/blob/main/rules/REQUEST-942-APPLICATION-ATTACK-SQLI.conf)
> - [Claroty Team82 — SQL-en-JSON WAF bypass](https://claroty.com/team82/research/js-on-security-off-abusing-json-based-sql-to-bypass-waf)
> - [sqlmap — Tamper scripts](https://github.com/sqlmapproject/sqlmap/tree/master/tamper) y [cómo escribir uno](https://github.com/sqlmapproject/sqlmap/wiki/Usage#tamper-injection-data)
