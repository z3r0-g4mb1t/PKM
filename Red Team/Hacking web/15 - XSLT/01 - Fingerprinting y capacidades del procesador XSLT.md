---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Server-Side/XSLT
Descripción: "En XSLT el payload no existe hasta saber qué procesador hay detrás: cómo identificarlo con system-property y qué puede hacer cada uno"
Fecha de actualización: 2026-12-21
Nota previa: "[[00 - Inyección XSLT]]"
Nota siguiente: "[[02 - Explotación de XSLT - lectura, SSRF y RCE]]"
Area: "[[XSLT.base|XSLT]]"
---

En [[00 - Motores de plantillas e introducción a SSTI|SSTI]] identificar el motor es útil. <mark style="background: #FF5582A6;">En XSLT es obligatorio</mark>, y la razón está en la propia especificación: el estándar define el lenguaje, pero deja a cada implementación decidir qué puede tocar del mundo exterior. Dos procesadores conformes con la misma versión de XSLT tienen capacidades de ataque completamente distintas.

El W3C lo dice sin ambigüedad sobre la función que accede a recursos externos:

> *"An XSLT processor is not required to support any particular URI schemes. The documentation for an XSLT processor should specify which URI schemes the XSLT processor supports."*
>
> — [W3C, XSLT 1.0](https://www.w3.org/TR/xslt-10/), §12.1

<mark style="background: #8000E1A6;">Traducido al trabajo: no hay un payload de XSLT. Hay un payload por procesador</mark>, y lanzarlos a ciegas produce negativos falsos en cadena.

# Las tres propiedades del sistema

La especificación define exactamente tres propiedades en el espacio de nombres XSLT, y las define así, verbatim:

| Propiedad | Qué devuelve, según el W3C |
| - | - |
| `xsl:version` | *"a number giving the version of XSLT implemented by the processor; for XSLT processors implementing the version of XSLT specified by this document, this is the number 1.0"* |
| `xsl:vendor` | *"a string identifying the vendor of the XSLT processor"* |
| `xsl:vendor-url` | *"a string containing a URL identifying the vendor of the XSLT processor"* |

Se leen así:

```xml
<xsl:value-of select="system-property('xsl:version')" />
<xsl:value-of select="system-property('xsl:vendor')" />
<xsl:value-of select="system-property('xsl:vendor-url')" />
```

> [!warning]+ El vacío no significa "no inyectable"
> La especificación dice que, si la propiedad no existe, *"the empty string should be returned"*. <mark style="background: #FFB8EBA6;">Un resultado vacío es indistinguible de "la inyección no funciona"</mark> si solo pruebas una propiedad. Por eso se piden las tres y, mejor aún, se envuelven en texto propio:
>
> ```xml
> VER[<xsl:value-of select="system-property('xsl:version')" />]
> ```
>
> Si en la respuesta aparece `VER[]`, la inyección **sí** funciona y lo que falta es la propiedad. Si aparece el literal `VER[<xsl:value-of …`, no se está interpretando nada. Si no aparece nada, estás mirando el sitio equivocado. Tres resultados distintos, tres conclusiones distintas — y es el mismo truco de delimitadores que en [[01 - Identificación de SSTI|identificación de SSTI]].

Las propiedades `product-name` y `product-version` son de XSLT **2.0**: pedirlas es en sí una prueba de versión, porque en un procesador 1.0 vuelven vacías.

# Qué te dice la versión

El número de `xsl:version` no es trivia: **particiona el arsenal**.

| Versión | Qué habilita |
| - | - |
| **1.0** | `document()` para traer recursos por URI. Sin lectura de texto plano nativa, sin regex, sin `xsl:evaluate` |
| **2.0** | Añade `unparsed-text()` (leer un fichero como texto), expresiones regulares y tipos de datos |
| **3.0** | Añade `xsl:evaluate` (evaluar XPath dinámico), `json-to-xml()` y `transform()` |

<mark style="background: #FFB86CA6;">Un procesador 1.0 no es un procesador seguro</mark> — `document()` basta para SSRF y, según el esquema soportado, para leer ficheros. Pero sí determina que `unparsed-text('/etc/passwd')` vaya a fallar, y eso te ahorra concluir mal.

# La matriz que importa

Lo que de verdad decide el siguiente payload:

| Procesador | Dónde aparece | Versión | El vector característico |
| - | - | - | - |
| **libxslt** | PHP (`XSLTProcessor`), Python (`lxml`), `xsltproc` | 1.0 | <mark style="background: #FF5582A6;">`php:function` si la app llamó a `registerPHPFunctions()`</mark> → RCE directa. Si no, `document()` con los *security prefs* como único freno |
| **Saxon** (HE/PE/EE) | Java y .NET | 2.0 / 3.0 | `unparsed-text()`, y en 3.0 `xsl:evaluate`. Las funciones de extensión Java dependen de la licencia y la configuración |
| **Xalan-J** | Java (histórico, aún en productos viejos) | 1.0 | Funciones de extensión Java por espacio de nombres |
| **System.Xml.Xsl** | .NET | 1.0 | Scripting embebido si está habilitado; `XsltSettings` controla scripts y `document()` |
| **MSXML** | Windows / componentes legacy | 1.0 | Bloques de script embebidos |

El patrón: <mark style="background: #ADCCFFA6;">**ningún** procesador ejecuta código por defecto. Todos lo ejecutan si alguien activó la opción</mark>. El trabajo de enumeración consiste en averiguar si esa opción está puesta, y la vía más rápida es probarla.

# Fingerprinting cuando no hay salida

Si la inyección no refleja nada —el resultado se renderiza en otro sitio, o se descarta— quedan dos fuentes:

1. **Los mensajes de error.** Cada procesador tiene su dialecto, y un error de XML mal formado con la ruta del fichero `.xsl`, un número de línea o un nombre de clase Java identifica la pila sin necesidad de reflejo. Un `500` con cuerpo vacío no, pero un `500` con traza sí.
2. **La existencia de una función como oráculo.** Invocar una función que solo existe en una versión concreta produce un error distinto a invocar una que existe pero falla. <mark style="background: #8000E1A6;">Eso convierte "¿hay error o no?" en una respuesta binaria sobre la versión</mark>, igual que un [[01 - Introducción a Blind SQL Injection|oráculo booleano]].

Con el procesador identificado y su versión clara, el siguiente paso es el que paga: [[02 - Explotación de XSLT - lectura, SSRF y RCE|lectura de ficheros, SSRF y ejecución]].

## Fuentes

- [W3C — XSLT 1.0](https://www.w3.org/TR/xslt-10/) (Recomendación del 16-nov-1999): las definiciones verbatim de `system-property`, las tres propiedades del espacio XSLT, la cadena vacía para propiedades desconocidas y §12.1 sobre esquemas de URI no garantizados
- La matriz de procesadores es propia; la capacidad concreta de cada uno **se comprueba en el objetivo**, no se asume por la tabla
- Consultado el 2026-12-21
