---
tags:
  - Web/Red-Team
  - Proxies
  - SQLi
  - Herramientas
Descripción: "Scanner, Intruder con Grep-Extract, Hackvertor para evadir filtros y Turbo Intruder para blind: el flujo de SQLi dentro de Burp sin salir a sqlmap"
Fecha de actualización: 2026-12-21
Nota previa: "[[Burp Suite]]"
Nota siguiente: "[[02 - Bambdas - filtrar y clasificar tráfico con código]]"
Area: "[[Burp Suite.base|Burp Suite]]"
---

La reacción por defecto ante un parámetro sospechoso es mandarlo a sqlmap. <mark style="background: #FF5582A6;">Casi siempre es prematuro</mark>: sqlmap necesita que le digas el contexto, el motor y la técnica para rendir, y esa información se obtiene antes, a mano, en Repeater. Esta nota es el trabajo que va **antes** de la herramienta automática, y los casos en los que no hace falta salir de Burp.

# El Scanner: qué detecta y qué no

Burp Scanner (solo en Professional) cubre la SQLi en sus cuatro modalidades y <mark style="background: #FFB8EBA6;">su implementación del time-based es la mejor del mercado</mark>: no mide "¿tardó más de N?", sino que correlaciona varios retardos distintos contra el tiempo de respuesta y comprueba la pendiente. Es el mismo razonamiento del analizador `time_delay` de [[02 - Operación a escala y evasión con nuclei|nuclei]] y la razón de que sus hallazgos temporales casi nunca sean falsos positivos.

Lo que conviene ajustar en la configuración del escaneo:

| Ajuste | Por qué |
| - | - |
| *Audit checks* → solo *Injection* | Un escaneo completo tarda horas; acotarlo a inyección lo deja en minutos |
| *Insertion point types* → activar *URL path filename / folder* | <mark style="background: #FFB86CA6;">Las inyecciones en segmentos de ruta se escapan del escaneo por defecto</mark> |
| *Insertion point types* → *Entire body* y *Parameter name* | Cubre cuerpos JSON/XML completos y nombres de parámetro |
| *Session handling rules* | Sin una macro de reautenticación, el escaneo pierde la sesión y audita páginas de login |
| *Resource pool* con límite de concurrencia | Evita tumbar al objetivo y, en time-based, evita falsear las mediciones |

Lo que el Scanner **no** ve: inyecciones que requieren un flujo de varios pasos, puntos en formatos que no parsea, y cualquier cosa en un parámetro que no haya descubierto el crawler — es decir, todo lo que encuentra [[00 - Arjun y el descubrimiento de parámetros ocultos|arjun]].

# Repeater: el trabajo que de verdad importa

La secuencia que resuelve el 90 % de los casos, en orden, y que ninguna herramienta automática hace por ti:

```http
POST /api/search HTTP/1.1
Host: target
Content-Type: application/json

{"query":"laptop","sort":"price"}
```

1. **Romper**: `"laptop'"` → ¿error 500, mensaje de base de datos, o respuesta distinta?
2. **Arreglar**: `"laptop''"` → si vuelve a la normalidad, <mark style="background: #8000E1A6;">el contexto es una cadena con comilla simple</mark>. Confirmado sin ambigüedad.
3. **Probar lógica**: `"laptop' AND '1'='1"` vs `"laptop' AND '1'='2"` → dos respuestas distintas significa oráculo booleano.
4. **Contar columnas**: `' ORDER BY 1-- -`, incrementando hasta el error.
5. **Identificar el motor**: `' AND 1=CONVERT(int,@@version)-- -` (MSSQL), `' AND 1=CTXSYS.DRITHSX.SN(1,(SELECT banner FROM v$version WHERE rownum=1))-- -` (Oracle), `' AND extractvalue(1,concat(0x7e,version()))-- -` (MySQL).

Con los pasos 2, 4 y 5 resueltos ya tienes **`--prefix`, `--suffix`, `--dbms` y `--technique`** para sqlmap. <mark style="background: #FF5582A6;">Esa es la diferencia entre un sqlmap que funciona en dos minutos y uno que no encuentra nada en una hora</mark>.

> [!important]+
> En Repeater, el atajo que más tiempo ahorra es **`Ctrl+R` desde cualquier sitio** (manda la petición a Repeater) y las **pestañas con nombre**: una pestaña por hipótesis (`ctx-string`, `ctx-numeric`, `order-by`), no una pestaña que vas sobrescribiendo. Cuando una funciona, tienes el histórico de lo que probaste; si la sobrescribes, no.

# Intruder: enumerar sin salir de Burp

Donde Intruder gana a sqlmap es en los casos acotados: ya sabes que hay inyección, sabes el contexto, y solo quieres **un dato concreto**.

La pieza clave es **Grep - Extract**, y casi nadie la usa. Configurada con el texto que delimita el dato en la respuesta, convierte la tabla de resultados de Intruder en una columna con el valor extraído de cada petición:

```text
Payload: ' UNION SELECT NULL,table_name,NULL FROM information_schema.tables LIMIT §0§,1-- -
Grep-Extract: entre <div class="product-name"> y </div>
```

Con un payload de tipo *Numbers* de 0 a 50, obtienes las 50 primeras tablas en una tabla ordenada, en 50 peticiones, sin fichero de sesión, sin huella de sqlmap y sin preguntas interactivas.

| Tipo de ataque | Cuándo |
| - | - |
| *Sniper* | Un punto de inyección, muchos payloads |
| *Battering ram* | El mismo payload en varios puntos a la vez |
| *Pitchfork* | Dos listas en paralelo (usuario↔contraseña) |
| *Cluster bomb* | Producto cartesiano: **la fuerza bruta de offsets y longitudes** |

> [!warning]+
> El Intruder de la **edición Community está limitado a un ritmo muy bajo** desde hace años, lo que lo hace inútil para cualquier enumeración seria. Si trabajas sin licencia, lo que sustituye a Intruder es **Turbo Intruder** (extensión gratuita, también en Community) o directamente [[00 - Introducción a Ghauri|un script propio]].

# Extensiones que importan para SQLi

| Extensión | Qué aporta, en concreto |
| - | - |
| **Hackvertor** | <mark style="background: #ADCCFFA6;">Etiquetas de transformación aplicadas en el momento del envío</mark>, también dentro de Repeater e Intruder |
| **Turbo Intruder** | Motor HTTP en Python con decenas de miles de peticiones por segundo |
| **Param Miner** | Parámetros y cabeceras ocultos (ver [[01 - Arjun frente a param-miner y x8]]) |
| **Logger++** | Registro de **todo** el tráfico con filtros avanzados y expresiones |
| **Autorize** | Repite cada petición con la sesión de otro usuario: control de acceso |
| **Burp Bounty** | Perfiles de escaneo activos definidos por el usuario |

## Hackvertor: evasión sin pelearse con el encoding

El problema recurrente al evadir un filtro es que cada capa de codificación hay que aplicarla a mano y rehacerla en cada prueba. Hackvertor lo resuelve con **etiquetas que se expanden al enviar**:

```text
<@urlencode><@hex_entities>' UNION SELECT NULL,version()-- -</@hex_entities></@urlencode>
```

Lo valioso es que las etiquetas funcionan **dentro de Intruder y del Scanner**: puedes fuzzear con 500 payloads y que los 500 salgan doblemente codificados, o con los caracteres convertidos a entidades HTML, sin preprocesar la lista. <mark style="background: #8000E1A6;">Es el equivalente a los tamper scripts de sqlmap, pero aplicable a cualquier herramienta de Burp</mark> — incluido el trabajo manual en Repeater, donde los tampers de sqlmap no llegan.

Las etiquetas más útiles contra filtros de SQLi: `<@urlencode>`, `<@d_url>` (doble URL), `<@hex_entities>`, `<@unicode_escapes>`, `<@utf7>`, `<@mysql_char>` y `<@random_case>`.

## Turbo Intruder: blind a velocidad real

Para extracción a ciegas, el cuello de botella es el número de peticiones. Turbo Intruder mantiene conexiones persistentes y procesa la respuesta con un *callback* en Python:

```python
def queueRequests(target, wordlists):
    engine = RequestEngine(endpoint=target.endpoint,
                           concurrentConnections=10,
                           requestsPerConnection=100,
                           pipeline=False)
    for pos in range(1, 33):
        for ch in range(32, 127):
            engine.queue(target.req, [str(pos), str(ch)], label='%d:%d' % (pos, ch))

def handleResponse(req, interesting):
    if 'Welcome back' in req.response:
        table.add(req)
```

<mark style="background: #FFB86CA6;">Con esto, extraer un hash de 32 caracteres son ~3.000 peticiones que se despachan en segundos</mark>, frente a los minutos de sqlmap con un hilo. Y el `handleResponse` permite oráculos que sqlmap no sabe expresar: un cambio en un campo JSON, una cabecera concreta, un número de elementos.

# Cuándo salir de Burp y cuándo no

```mermaid
flowchart TD
    A[Parámetro sospechoso] --> B[Repeater: contexto y motor]
    B --> C{¿Qué necesitas?}
    C -- Un dato concreto --> D["Intruder + Grep-Extract"]
    C -- Extracción masiva --> E["sqlmap con --prefix/--suffix/--dbms"]
    C -- Blind con oráculo raro --> F[Turbo Intruder]
    C -- Filtro que rompe todo --> G["Hackvertor en Repeater<br/>hasta encontrar la codificación"]
    G --> E
    C -- Ficheros, shell, UDF --> E
```

> [!important]+
> El criterio corto: <mark style="background: #FF5582A6;">Burp para **entender** la inyección, sqlmap para **explotarla** a volumen</mark>. Saltarse la primera parte es el error más común y el más caro — gastas media hora de sqlmap contra un objetivo donde una comilla doble en Repeater te habría dado el contexto en diez segundos.
>
> Y al revés: cuando lo que hace falta es volcar ocho tablas, leer `/etc/passwd` o montar un `--os-shell`, Burp no es la herramienta y pelearse con Intruder es tiempo perdido.

El flujo completo de explotación automática: [[00 - Introducción a SQLMap]]. El criterio transversal del arsenal: [[04 - Arsenal de herramientas para SQL injection]].

> [!info]+ Fuentes
> - Puntos de inserción y configuración del escaneo: [Burp Scanner documentation](https://portswigger.net/burp/documentation/scanner) y [Scan configuration options](https://portswigger.net/burp/documentation/desktop/settings/scanning), PortSwigger.
> - Grep-Extract y tipos de ataque de Intruder: [Burp Intruder documentation](https://portswigger.net/burp/documentation/desktop/tools/intruder), PortSwigger.
> - Hackvertor: [hackvertor/hackvertor](https://github.com/hackvertor/hackvertor) (Gareth Heyes, PortSwigger). Turbo Intruder: [PortSwigger/turbo-intruder](https://github.com/PortSwigger/turbo-intruder) y [su presentación original](https://portswigger.net/research/turbo-intruder-embracing-the-billion-request-attack) (James Kettle).
> - Todo consultado 2026-12-14.
