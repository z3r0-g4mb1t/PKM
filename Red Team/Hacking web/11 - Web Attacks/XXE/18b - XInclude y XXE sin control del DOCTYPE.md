---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XXE
Descripción: "Cuando tu entrada se inserta dentro de un XML que construye el servidor no puedes declarar un DOCTYPE, y XInclude es la única vía que queda"
Fecha de actualización: 2026-12-11
Nota previa: "[[18 - Exfiltración de datos ciega (OOB)]]"
Nota siguiente: "[[18c - XXE en SAML y SSO federado]]"
Area: "[[XXE.base|XXE]]"
---
Todas las técnicas anteriores asumen algo que en una aplicación real pocas veces es cierto: que **controlas el documento XML completo**, con su declaración y su `DOCTYPE`. <mark style="background: #FFB86CA6;">El caso frecuente es el contrario</mark>: envías un parámetro normal —un nombre, un identificador— y el servidor lo inserta dentro de un XML que construye él, para hablar con un servicio interno por SOAP o con un procesador de documentos.

Ahí no hay `DOCTYPE` que declarar: tu entrada aterriza en medio del árbol, mucho después de la cabecera. <mark style="background: #ADCCFFA6;">`XInclude` resuelve exactamente ese escenario</mark>, porque es un mecanismo de inclusión que funciona a nivel de **elemento**, no de declaración.

# Por qué el XXE clásico no sirve aquí

```mermaid
flowchart TD
    A["Tu parámetro:<br/>productId=123"] --> B["El servidor construye:<br/>&lt;?xml...?&gt;&lt;req&gt;&lt;id&gt;123&lt;/id&gt;&lt;/req&gt;"]
    B --> C{"¿Dónde aterriza<br/>tu entrada?"}
    C -->|"Dentro de un elemento,<br/>tras la cabecera"| D["No puedes declarar<br/>un DOCTYPE: ya pasó"]
    D --> E["Las entidades externas<br/>no son una opción"]
    E --> F[("XInclude: inclusión<br/>a nivel de elemento")]
    style D fill:#ffe0e0
    style F fill:#e0ffe0
```

Una entidad se declara en el prólogo del documento. Si tu texto se inyecta en `<id>AQUÍ</id>`, declarar `<!DOCTYPE ...>` en ese punto produce un documento mal formado y el parser aborta. <mark style="background: #8000E1A6;">`XInclude` en cambio es un elemento más, y un elemento se puede poner donde ya hay elementos</mark>.

# El payload

```xml
<foo xmlns:xi="http://www.w3.org/2001/XInclude">
  <xi:include parse="text" href="file:///etc/passwd"/>
</foo>
```

Tres piezas, y cada una es obligatoria:

| Pieza | Para qué | Si falta |
| - | - | - |
| `xmlns:xi="http://www.w3.org/2001/XInclude"` | Declara el espacio de nombres de XInclude | El procesador no reconoce el elemento y lo ignora |
| `parse="text"` | <mark style="background: #FF5582A6;">Incluye el recurso como **texto plano**</mark> | Por defecto es `xml`, y entonces el fichero debe ser XML válido o falla |
| `href="file:///..."` | El recurso a incluir | — |

El `parse="text"` es el detalle que decide si funciona. Sin él, `XInclude` intenta parsear `/etc/passwd` como XML, no lo consigue y produce un error de inclusión en lugar del contenido. <mark style="background: #FFB8EBA6;">Con `parse="text"` cualquier fichero es válido</mark>, lo que además esquiva de un golpe todo el problema de los caracteres que rompen el XML y hace innecesarios el `php://filter` y el `CDATA`.

Y el elemento envolvente (`<foo>` arriba) no siempre hace falta: si tu entrada ya está dentro de un elemento del documento del servidor, basta inyectar el `<xi:include>` con su declaración de namespace inline.

# Los otros atributos, y lo que compran

`href` y `parse` son los que se ven en toda hoja de trucos, pero la spec define cuatro más, y dos tienen valor ofensivo directo.

## `accept` y `accept-language`: las únicas cabeceras que puedes poner

La spec dice que un procesador <mark style="background: #ADCCFFA6;">debería reenviar el valor de `accept` y `accept-language` como cabeceras `Accept` y `Accept-Language`</mark> en la petición HTTP de la inclusión:

```xml
<xi:include href="http://internal/api/report" parse="text"
            accept="application/json"
            accept-language="en"/>
```

Eso es más de lo que da una entidad externa, que no permite cabecera alguna. Y conviene saber exactamente **cuánto** más:

| Objetivo | ¿Alcanzable con XInclude? |
| - | - |
| Un endpoint interno que requiere `Accept: application/json` | <mark style="background: #FF5582A6;">Sí</mark> — es justo lo que resuelve |
| Negociación de contenido para obtener XML en vez de HTML | Sí, y evita que la respuesta rompa el parser |
| IMDSv2 de AWS (`X-aws-ec2-metadata-token`) | No |
| Metadatos de GCP (`Metadata-Flavor: Google`) | No |
| Azure IMDS (`Metadata: true`) | No |

<mark style="background: #8000E1A6;">Son dos cabeceras concretas, no cabeceras arbitrarias</mark>, así que la limitación de [[16 - XXE a RCE, SSRF y DoS|la nota 16]] sigue en pie: los servicios de metadatos modernos quedan fuera de alcance. Lo que sí desbloquea es la API interna que devuelve `406 Not Acceptable` a una petición sin `Accept` — un caso frecuente en microservicios y que con entidades externas es un callejón sin salida.

## `xpointer`: incluir solo una parte

Con `parse="xml"` se puede seleccionar un fragmento del recurso en lugar del documento entero:

```xml
<xi:include href="http://internal/config.xml"
            xpointer="element(/1/3)"/>
```

> [!warning]+ `xpointer` y `parse="text"` son incompatibles
> La spec lo declara **error fatal**: `xpointer` no puede aparecer con `parse="text"`. Y como `parse="text"` es lo que querrás el 90 % del tiempo (lee cualquier fichero sin que tenga que ser XML válido), <mark style="background: #FFB8EBA6;">las dos técnicas más útiles de esta nota se excluyen mutuamente</mark>. La elección: `parse="text"` para leer ficheros arbitrarios, `parse="xml"` + `xpointer` cuando el objetivo ya es un documento XML y solo quieres un nodo.
>
> Los procesadores están obligados a soportar el esquema `element()` y el marco XPointer; `xpointer()` —el que permite XPath— es **opcional**, así que un payload con XPath puede fallar por no estar implementado y no por estar protegido.

## `xi:fallback`: un oráculo booleano para XXE ciego

Es el atributo que convierte XInclude en una herramienta de **detección**, no solo de explotación. Un `xi:fallback` es el contenido que el procesador usa <mark style="background: #ADCCFFA6;">cuando la inclusión falla por un error de recurso</mark> —no se pudo obtener el `href`—:

```xml
<foo xmlns:xi="http://www.w3.org/2001/XInclude">
  <xi:include href="http://10.0.0.5:8080/" parse="text">
    <xi:fallback>CERRADO</xi:fallback>
  </xi:include>
</foo>
```

Si la respuesta refleja `CERRADO`, el recurso no se pudo obtener. Si refleja cualquier otra cosa —o nada—, sí se obtuvo. <mark style="background: #FF5582A6;">Eso es un escáner de puertos interno con una señal limpia y binaria</mark>, sin depender de diferencias de tiempo ni de mensajes de error, que es lo que hay que usar con entidades externas.

> [!important]+ Dos restricciones de la spec que rompen el payload
> **Exactamente un** `xi:fallback` por `xi:include`: cero está bien, pero dos es **error fatal** y el documento entero se rechaza. Si estás generando payloads en bucle, es el fallo que más cuesta diagnosticar porque el error no menciona el `fallback`.
>
> Y el fallback solo se activa ante un **error de recurso**, no ante cualquier error: si el recurso se obtiene pero el contenido rompe el parseo, no hay fallback que te salve. Con `parse="text"` eso no pasa, que es otra razón para preferirlo.

# El requisito que lo limita

<mark style="background: #FF5582A6;">`XInclude` solo funciona si el procesador tiene el soporte activado</mark>, y eso no es el comportamiento por defecto en todas partes:

| Stack | Estado |
| - | - |
| Java (`DocumentBuilderFactory`) | Se activa con `setXIncludeAware(true)`; <mark style="background: #FFB8EBA6;">muchos frameworks lo activan</mark> para poder modularizar configuración XML |
| PHP (`libxml`) | Soportado vía `DOMDocument::xinclude()`, llamada explícita |
| .NET | No hay soporte nativo de XInclude en los lectores estándar |
| Python `lxml` | Soportado, con `xinclude()` explícito |

Eso hace de `XInclude` una prueba de coste bajísimo y resultado binario: un payload, y si no funciona el procesador no es *XInclude-aware*. Conviene incluirlo en la batería estándar contra cualquier parámetro que sospeches que termina en un XML, precisamente porque es el único vector cuando no controlas el prólogo.

> [!important]+ Dónde probarlo primero
> | Superficie | Por qué encaja |
> | - | - |
> | Un parámetro que acaba en una petición SOAP interna | El patrón canónico: API REST por fuera, SOAP por dentro |
> | Buscadores y filtros que se traducen a XPath o a una consulta XML | Tu texto se inserta en un documento construido |
> | Generadores de informes y de facturas con plantilla XML/XSL | El servidor compone el XML con tus datos |
> | Campos de importación o de mapeo de datos | Se serializan a XML antes de procesarse |
>
> El indicio en caja negra: <mark style="background: #FFB86CA6;">un parámetro inocuo que al recibir un `<` devuelve un error de parseo XML</mark>. Ese error te dice que tu texto viaja a un parser aunque la petición que envías sea JSON o un formulario.

# La defensa, y por qué se olvida

La configuración segura de un parser suele cubrir DTD y entidades externas y <mark style="background: #FF5582A6;">dejarse `XInclude` abierto</mark>, porque es una característica distinta y menos conocida. En Java, la línea que falta es:

```java
dbf.setXIncludeAware(false);
```

<mark style="background: #8000E1A6;">Un parser con `disallow-doctype-decl` a `true` y `XIncludeAware` a `true` sigue siendo explotable</mark>: has cerrado la puerta del prólogo y dejado abierta la del cuerpo. Es un hallazgo que merece mención aparte en el informe, porque el equipo creerá razonablemente que ya aplicó el *hardening* de XXE.

La recomendación completa por parser está en [[19 - Detección, evasión y prevención de XXE|la nota de prevención]], y el caso particular de SAML —donde el documento lo construye el proveedor de identidad— en [[18c - XXE en SAML y SSO federado]].

> [!info]+ Fuentes de referencia
> - [W3C — XML Inclusions (XInclude) 1.0, Second Edition](https://www.w3.org/TR/xinclude/) — el atributo `parse`, el reenvío de `accept`/`accept-language` como cabeceras HTTP, `xpointer` incompatible con `parse="text"`, y la regla de un solo `xi:fallback`.
> - [PortSwigger — XInclude attacks](https://portswigger.net/web-security/xxe#xinclude-attacks) — el escenario de la entrada insertada en un XML del servidor.
> - [OWASP — XXE Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/XML_External_Entity_Prevention_Cheat_Sheet.html) — `setXIncludeAware(false)` entre los flags obligatorios.
> - [Oracle — `DocumentBuilderFactory.setXIncludeAware`](https://docs.oracle.com/javase/8/docs/api/javax/xml/parsers/DocumentBuilderFactory.html#setXIncludeAware-boolean-)
