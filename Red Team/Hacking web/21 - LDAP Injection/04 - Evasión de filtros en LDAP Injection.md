---
tags:
  - Web/Red-Team
  - LDAP
  - Pentesting/Explotacion
Descripción: "Explotar a pesar del filtro: sustituir el comodín por rangos, el igual por approxMatch y el componente bloqueado por un extensible match"
Fecha de actualización: 2026-12-27
Nota previa: "[[03 - Exfiltración de datos y explotación ciega]]"
Nota siguiente: "[[05 - Arsenal de herramientas LDAP]]"
Area: "[[LDAP Injection.base|LDAP Injection]]"
---

Como en el resto de inyecciones, lo que marca la diferencia es explotar **a pesar de los filtros**. En LDAP hay dos capas y conviene no confundirlas, porque se evaden de forma distinta: el **filtro de aplicación** (una blacklist en el código, o un escape incompleto) y el **WAF**. La metodología es la de siempre: aislar qué se bloquea y sustituirlo por una construcción equivalente.

La buena noticia para el atacante es que <mark style="background: #ADCCFFA6;">la gramática de filtros ofrece varias formas de expresar la misma pregunta</mark>, y casi ninguna blacklist las contempla todas.

# El mapa de sustituciones

| Bloqueado | Sustituto | Por qué funciona |
| - | - | - |
| Comodín `*` | `>=` / `<=` (búsqueda binaria) | No necesita subcadena: la [[03 - Exfiltración de datos y explotación ciega\|extracción por rangos]] |
| Comodín `*` | `(atributo:caseExactSubstringsMatch:=v)` | *Extensible match* con una regla de subcadena explícita |
| `=` | <mark style="background: #FFB86CA6;">`~=` (approxMatch)</mark> | RFC 4511: si el atributo no soporta aproximación, *"should be treated as an equalityMatch"* |
| `=` | `>=` y `<=` del mismo valor | La intersección de ambos es la igualdad |
| `&` | `\|` con la condición negada, o anidar `(!(…))` | De Morgan |
| `\|` | `&` ídem, o varios componentes en el `&` existente | Un `&` admite N argumentos |
| `(` / `)` | — | Son el núcleo de la sintaxis: si se escapan **ambos**, la inyección estructural muere |
| `admin` (valor en lista) | `adm*`, `ad*n`, `(cn~=admin)` | Subcadena o aproximación en vez del literal |

> [!important]+ `~=` es el mejor sustituto de `=`, y tiene respaldo normativo
> No es un truco de cheatsheet: RFC 4511 §4.5.1.7.6 dice que un `approxMatch` es TRUE cuando *"some locally-defined approximate matching algorithm… returns TRUE"*, que *"if a value matches for equality, it also satisfies an approximate match"*, y —la clave— que *"if approximate matching is not supported for the attribute, this filter item should be treated as an equalityMatch"*. <mark style="background: #8000E1A6;">Es decir: en el peor caso `~=` **es** `=`, y en el mejor casa más cosas</mark>. Un filtro que bloquea `=` y deja pasar `~=` está abierto de par en par.
> ```ldap
> # Bloqueado:  (&(uid=admin)(userPassword=x))
> # Entrada:    admin)(|(cn~=admin
> (&(uid=admin)(|(cn~=admin))(userPassword=x))
> ```

## Extensible match: la sintaxis que ninguna blacklist conoce

RFC 4511 §4.5.1.7.7 define `(type:matchingRule:=value)`, con dos piezas explotables:

```ldap
# 1. Regla explícita: elige tú el matching rule, saltándote el del esquema
(cn:caseExactMatch:=Administrator)

# 2. Sin 'type': compara el valor contra TODOS los atributos de la entrada
#    que soporten esa regla — un 'buscar en cualquier campo' nativo
(:caseIgnoreMatch:=admin)

# 3. dnAttributes: aplica además la comparación contra los AVA del DN
(uid:dn:=admin)
```

<mark style="background: #FF5582A6;">La variante 2 es la más potente y la que menos se usa</mark>: equivale al `contains(.,'admin')` de XPath, y permite buscar un valor sin nombrar ningún atributo —útil cuando la blacklist filtra nombres de atributo como `userPassword`—. La variante 3 (`dnAttributes TRUE`) hace que la comparación se aplique *"against all the AttributeValueAssertions in an entry's distinguished name"*, que es un camino a identificar entradas por su rama del árbol.

> [!warning]+ Y el mismo RFC te explica por qué fallan en silencio
> Un *extensible match* evalúa a `Undefined` si la regla no se reconoce, no es apta para el tipo, o el valor es inválido — y <mark style="background: #FFB8EBA6;">el servidor tiene prohibido devolver error por una `matchingRule` desconocida</mark>. Si pruebas `caseExactMatch` contra un servidor que no la tiene registrada para ese atributo, todas tus respuestas serán negativas sin un solo mensaje. Valida con control positivo, como en la [[03 - Exfiltración de datos y explotación ciega|nota anterior]].

# El escape hex: el malentendido que cuesta más tiempo

Los valores de un filtro admiten `\XX` para representar un byte (`\2a` = `*`). De ahí sale la creencia de que `\2a` "evade el filtro y sigue siendo comodín". **No.**

<mark style="background: #FF5582A6;">Por [RFC 4515 §3](https://www.rfc-editor.org/rfc/rfc4515), el escape representa el **byte literal como dato**, no preserva la función de metacarácter</mark>: `(uid=\2a)` se evalúa como igualdad exacta contra la cadena `"*"` — no casa ningún usuario real. Cuándo sirve de verdad, entonces:

- **Sí sirve** si hay una **decodificación intermedia no estándar**: la aplicación decodifica `\XX` (o `%XX`, o entidades) *antes* de construir el filtro. Entonces el `*` nace después del punto de control y el filtro de la app nunca lo vio.
- **Sí sirve** para inyectar un carácter prohibido *como dato*, por ejemplo un paréntesis en un valor legítimo.
- **No sirve** si quien procesa el `\XX` es el parser LDAP: ahí llega como literal.

El test que lo resuelve en una petición: envía `\2a` donde el `*` ya funciona. Si devuelve lo mismo que `*`, hay decodificación intermedia; si devuelve lo mismo que el literal `*`… no la hay.

# Lo que el escape correcto deja fuera (y el fallo de Karaf)

Conviene saber qué escapa cada función, porque ahí están los huecos:

| Contexto | Caracteres que exige escapar | Función típica |
| - | - | - |
| **Filtro** (RFC 4515) | `*` `(` `)` `\` NUL | `ldap_escape($v, "", LDAP_ESCAPE_FILTER)` |
| **DN** (RFC 4514) | `"` `+` `,` `;` `<` `>` `\`, espacio inicial/final, `#` inicial | `ldap_escape($v, "", LDAP_ESCAPE_DN)` |

> [!example]+ `CVE-2026-90979` (Apache Karaf): escape parcial = sin escape
> El código sustituía los marcadores `%u`, `%dn` y `%fqdn` en una plantilla de filtro y aplicaba una sola transformación: **duplicar las barras invertidas**.
> ```java
> filter = filter.replaceAll(Pattern.quote("%u"), Matcher.quoteReplacement(user));
> filter = filter.replace("\\", "\\\\");
> ```
> El aviso lo dice sin rodeos: *"This does not escape the other characters RFC 4515 requires escaping in an LDAP search filter: `*`, `(`, `)`, and NUL"*. <mark style="background: #FFB86CA6;">Un `\` duplicado no te detiene; un `)` sí cambia la estructura</mark>. Y el detalle que convierte esto en una lección de metodología: dos de las cuatro rutas de llamada **sí** escapaban bien (`LDAPLoginModule` y `LDAPPubkeyLoginModule` pasaban antes por `Util.doRFC2254Encoding()`), lo que enmascaró el bug. Las vulnerables eran `GSSAPILdapLoginModule` y `LDAPBackingEngine.listRoles`. <mark style="background: #FF5582A6;">Prueba cada ruta de autenticación por separado: formulario, Basic, SSO, SPNEGO, API</mark>.

# Evasión de WAF

<mark style="background: #ADCCFFA6;">Los WAF rara vez modelan sintaxis LDAP</mark>. El `OWASP Core Rule Set` tiene familias dedicadas a SQLi (`942*`), XSS (`941*`) y RCE (`932*`), pero no un equivalente para inyección de filtro LDAP; lo que bloquea es colateral —paréntesis y comodines que suman **puntuación de anomalía** por reglas genéricas—. Esa mecánica de puntuación acumulativa, explicada a fondo en [[03 - Identificación de filtros y defensas|la nota de identificación de filtros de command injection]], cambia el objetivo del bypass:

- <mark style="background: #8000E1A6;">No se trata de evitar "la firma", sino de **bajar la puntuación total**</mark>: menos metacaracteres, `payload` más corto, sin nombres de atributo sensibles.
- Un `)(|(&` acumula cuatro metacaracteres en cinco bytes. Un `admin*` acumula uno. Si el comodín basta, no inyectes estructura.

Cuando sí hay una firma concreta:

- **Encoding en la capa HTTP**: URL-encoding y *double URL-encoding* (`%28` = `(`, `%2a` = `*`, `%2528` → `%28` → `(`). Ataca al parser del WAF, no al de LDAP.
- **Ubicación alternativa del parámetro**: si el WAF solo inspecciona el cuerpo, mueve el valor a la query string, a una cabecera (`Authorization`, `X-Remote-User`) o a un JSON anidado. El caso LibreNMS demuestra que la superficie real incluye cabeceras.
- **Lógica alternativa**: reescribir con `~=`, rangos o *extensible match* en lugar del `payload` de catálogo.

> [!important]+ Principio de evasión
> El blacklist es **finito**; las representaciones equivalentes, prácticamente infinitas. <mark style="background: #FF5582A6;">No ofusques el `payload` conocido — usa una construcción que el filtro no contemple</mark> (rangos en vez de comodín, `~=` en vez de `=`, extensible match en vez de un componente nombrado). Misma regla que en [[06 - Evasión de filtros y WAF en XPath|XPath]] y [[05 - Bypass de caracteres comunes|SQLi]].

# Cuándo parar: la allowlist

Hay un caso en el que no existe repertorio de evasión y conviene reconocerlo pronto: que la aplicación valide con **allowlist** en vez de blacklist.

| Señal | Interpretación |
| - | - |
| Rechaza cualquier carácter no alfanumérico, incluido un `.` o un `-` | Regex anclada de formato |
| El rechazo es idéntico para `*`, `)`, `admin` y `zzzz` | Comprueba lo bueno, no busca lo malo |
| Un nombre de usuario legítimo con apóstrofo (`O'Brien`) también falla | Allowlist estricta |

<mark style="background: #ADCCFFA6;">Ante una allowlist bien hecha, el camino es cambiar de superficie</mark>: otro parámetro, otra cabecera, otro endpoint, la ruta de SSO, o el DN si la app construye uno. Insistir con `payloads` contra una regex `^[a-zA-Z0-9]{1,20}$` es tiempo perdido y peticiones registradas.

> [!info]+ Fuentes
> Semántica de `approxMatch` y *extensible match*: [RFC 4511 §4.5.1.7](https://www.rfc-editor.org/rfc/rfc4511#section-4.5.1) · escape de filtros: [RFC 4515 §3](https://www.rfc-editor.org/rfc/rfc4515#section-3) · escape de DN: [RFC 4514](https://www.rfc-editor.org/rfc/rfc4514) · [`CVE-2026-90979`](https://nvd.nist.gov/vuln/detail/CVE-2026-90979) (Apache Karaf, verificada en NVD) · [OWASP Core Rule Set](https://coreruleset.org/) · técnicas de [HackTricks — LDAP Injection](https://book.hacktricks.wiki/en/pentesting-web/ldap-injection.html) y [PayloadsAllTheThings](https://swisskyrepo.github.io/PayloadsAllTheThings/LDAP%20Injection/).

Con el repertorio de evasión cubierto, toca el tooling — y su honesta escasez: [[05 - Arsenal de herramientas LDAP]].
