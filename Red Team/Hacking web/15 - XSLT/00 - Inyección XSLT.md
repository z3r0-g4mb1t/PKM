---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/XSLT
  - Tipo/Introduccion
Descripción: "Cuando el input entra en la hoja de estilos en vez de en los datos: dónde aparece de verdad el patrón y por qué el procesador decide el techo"
Fecha de actualización: 2026-12-27
Nota previa: ""
Nota siguiente: "[[01 - Fingerprinting y capacidades del procesador XSLT]]"
Area: "[[XSLT.base|XSLT]]"
---

`XSLT` (eXtensible Stylesheet Language Transformations) es un lenguaje para **transformar documentos XML** en otros formatos —HTML, texto, otro XML—. Las apps lo usan para volcar datos de un XML dentro de una respuesta HTML. <mark style="background: #ADCCFFA6;">La `XSLT Injection` ocurre cuando el input del usuario se inserta en los datos XSL **antes** de que el procesador los transforme</mark>: el atacante inyecta elementos XSL que el procesador ejecuta al generar la salida. Es el último de los [[00 - Introducción a los ataques server-side|ataques server-side]] de este tema.

# XSLT en 30 segundos

Una hoja XSLT define la plantilla de salida y la rellena con datos del XML. Elementos clave: `<xsl:template match="...">` (a qué nodo aplica), `<xsl:value-of select="...">` (extrae el valor de un nodo), `<xsl:for-each select="...">` (itera), más `<xsl:sort>` y `<xsl:if test="...">`. Por ejemplo, sobre un XML de frutas:

```xslt
<xsl:template match="/fruits">
  Frutas:
  <xsl:for-each select="fruit">
    <xsl:value-of select="name"/> (<xsl:value-of select="color"/>)
  </xsl:for-each>
</xsl:template>
```

produce una línea por fruta. Lo relevante para el ataque: si controlamos parte de la hoja XSL, podemos añadir nuestros propios elementos `<xsl:...>`.

# Dónde aparece de verdad

El patrón vulnerable no es "la app usa XSLT", es **la app construye la hoja XSL con datos de entrada**. Los sitios donde pasa:

- **Generación de informes y exportaciones.** Un XML de datos + una plantilla XSL que produce el HTML o el PDF, con el título, el rango de fechas o el nombre del cliente insertados en la plantilla.
- **Integraciones B2B y procesamiento de documentos.** Facturación electrónica, SOAP heredado, intercambio de catálogos: dominios donde el XML sigue siendo el formato nativo y donde [[00 - Introducción a Web Services y APIs|los web services]] viven.
- **Plantillas de correo y de documentos configurables por el cliente.** Lo más peligroso: la aplicación **ofrece** editar la plantilla como una funcionalidad, con lo que la inyección es por diseño y la única barrera es el *sandbox* del procesador.
- **Renderizado de feeds.** RSS/Atom transformados a HTML del lado servidor.

<mark style="background: #FFB86CA6;">Cuando la edición de plantillas es una feature de pago, el bug se convierte en "cualquier cliente de la plataforma puede ejecutar código en el servidor"</mark> — y eso es un fallo multi-tenant, no solo una inyección ([[07 - Lógica multi-tenant y de organización|lógica multi-tenant]]).

# La distinción que define la clase: datos vs hoja de estilos

Una transformación XSLT recibe **dos** documentos, y solo uno de ellos es código:

| Entrada | Qué es | Si el input llega aquí |
| - | - | - |
| El **XML de datos** | Datos | <mark style="background: #FFB86CA6;">Seguro</mark> en cuanto a XSLT (otra cosa es [[14 - Introducción a XXE\|XXE]]) |
| La **hoja XSL** | <mark style="background: #FF5582A6;">Código ejecutable</mark> | XSLT injection |

<mark style="background: #8000E1A6;">Es exactamente la misma frontera que separa valor de plantilla en [[00 - Motores de plantillas e introducción a SSTI|SSTI]]</mark>, y la misma que separa parámetro de consulta en SQLi. Por eso el diagnóstico en revisión de código es idéntico: buscar dónde se **concatena** entrada en el documento XSL antes de llamar al procesador.

```php
// VULNERABLE: el título del informe entra en la hoja de estilos
$xsl = str_replace('{{title}}', $_GET['title'], file_get_contents('report.xsl'));
$proc->importStylesheet(new SimpleXMLElement($xsl));

// SEGURO: el valor entra como parámetro de la transformación
$proc->setParameter('', 'title', $_GET['title']);
```

> [!important]+ `setParameter()` es el equivalente de la consulta parametrizada
> XSLT **tiene** un mecanismo nativo para meter valores sin que sean código: `<xsl:param name="title"/>` en la hoja y `setParameter()` (o `XsltArgumentList` en .NET, `setParameter` en `javax.xml.transform`) desde la aplicación. <mark style="background: #FFB86CA6;">Existe en los cuatro stacks principales y casi nadie lo usa</mark>, porque `str_replace` sobre la plantilla «funciona». Nombrarlo explícitamente en un informe es lo que convierte el hallazgo en algo que el desarrollador puede arreglar en una tarde → [[03 - Prevención y detección de XSLT|nota 03]].

# Cómo se ataca

Lo relevante para el ataque: si controlamos parte de la hoja XSL, podemos añadir nuestros propios elementos `<xsl:…>`. A partir de ahí el proceso es siempre el mismo y está desarrollado en las dos notas siguientes:

1. **Confirmar e identificar el procesador** — [[01 - Fingerprinting y capacidades del procesador XSLT|fingerprinting]]. No es un paso opcional: el estándar deja a cada implementación decidir qué puede tocar del exterior, así que <mark style="background: #FF5582A6;">no existe "el payload de XSLT", existe el payload de *ese* procesador</mark>.
2. **Explotar según sus capacidades** — [[02 - Explotación de XSLT - lectura, SSRF y RCE|lectura, SSRF y RCE]]: `php:function` en PHP, `unparsed-text()` en 2.0+, `document()` en todos.

Como en [[00 - Motores de plantillas e introducción a SSTI|SSTI]], el orden importa: identificar primero, disparar después.

> [!info]+ Fuentes
> - [W3C — XSLT 1.0](https://www.w3.org/TR/xslt-10/) (la versión que implementa la mayoría de procesadores desplegados) · [XSLT 3.0](https://www.w3.org/TR/xslt-30/)
> - [PayloadsAllTheThings — XSLT Injection](https://github.com/swisskyrepo/PayloadsAllTheThings/tree/master/XSLT%20Injection)

El reverso defensivo cierra el sub-tema: [[03 - Prevención y detección de XSLT]].
