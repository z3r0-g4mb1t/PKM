---
tags:
  - Web/Red-Team
  - Seguridad/Prevencion-Vulnerabilidad
  - Server-Side/XSLT
  - Tipo/Defensa
Descripción: "Parametrizar en vez de concatenar es el arreglo; el resto es contención — con las tres preferencias de libxslt que casi nadie pone completas"
Fecha de actualización: 2026-12-21
Nota previa: "[[02 - Explotación de XSLT - lectura, SSRF y RCE]]"
Nota siguiente: "[[04 - Playbook de XSLT Injection]]"
Area: "[[XSLT.base|XSLT]]"
---

Como toda inyección de este módulo, la XSLT Injection se previene impidiendo que el input del usuario **se inserte en los datos XSL antes** de que el procesador los transforme — más unas medidas de *hardening* del propio procesador.

# Validar y codificar el input

Lo ideal es que el input del usuario **no llegue** a la hoja XSL antes del procesado. Cuando la salida debe reflejar datos del usuario y no queda más remedio que insertarlos, hay que **sanear y validar**. La defensa concreta depende del formato de salida: <mark style="background: #ADCCFFA6;">si el procesador genera HTML, HTML-encodear el input antes de insertarlo</mark> —convertir `<` en `&lt;` y `>` en `&gt;`— impide que se formen elementos `<xsl:...>`, cerrando la inyección. Es el mismo principio que en [[02 - Prevención y detección de SSI|SSI]] y [[00 - Introducción a XSS|XSS]]: si el atacante no puede introducir la sintaxis del lenguaje, no inyecta.

# La defensa real: parámetros, no concatenación

Antes que cualquier saneado está la corrección arquitectónica, y es la misma idea que las *prepared statements* frente a la [[00 - Introducción a SQL Injection|SQLi]]: <mark style="background: #ADCCFFA6;">separar la plantilla de los datos en lugar de construir una con los otros</mark>.

XSLT trae el mecanismo de serie. Se declara un parámetro en la hoja:

```xml
<xsl:param name="titulo"/>
<h1><xsl:value-of select="$titulo"/></h1>
```

y el valor se pasa **por la API del procesador**, no pegándolo en el texto de la hoja. En PHP:

```php
$proc = new XSLTProcessor();
$proc->importStylesheet($hojaFija);     // la hoja es un fichero, no una cadena construida
$proc->setParameter('', 'titulo', $_POST['titulo']);   // el dato va aparte
```

<mark style="background: #FF5582A6;">Con esto la inyección deja de existir, no se mitiga</mark>: el contenido del parámetro nunca se parsea como XSL, así que un `<xsl:value-of …>` dentro de él es texto y punto. El HTML-encoding de la sección anterior es la red de seguridad para el código heredado que ya concatena; esto es el arreglo.

# Cerrar `php:function` bien

No basta con "no usarlo": hay que mirar si **alguien lo habilitó** y con qué alcance. La documentación de PHP avisa de lo que pasa al llamarlo sin argumentos:

> *"`functions` defaults to null, meaning that by default calling this method enables access to **all** PHP functions."*

La corrección es pasar una lista explícita de lo que la plantilla necesita de verdad:

```php
// MAL: habilita todo PHP, incluido system()
$proc->registerPHPFunctions();

// BIEN: solo lo que la plantilla usa
$proc->registerPHPFunctions(['ucfirst', 'number_format']);
```

La firma admite una cadena con un nombre, un array indexado de nombres o un array asociativo que mapea nombre a *callable*. Y un detalle que ayuda al revisar código moderno: **desde PHP 8.4**, un nombre de callback inválido lanza `ValueError` y una entrada no invocable lanza `TypeError` — o sea que los errores de configuración dejan de ser silenciosos en versiones nuevas.

En revisión de código, el `grep` que importa es `registerPHPFunctions` **sin argumentos**, y cualquier `importStylesheet` cuyo argumento venga de una cadena construida.

# Las tres preferencias de `libxslt`, no una

El endurecimiento de `libxslt` se hace con preferencias **independientes**, y aquí está el error habitual:

| Preferencia | Qué corta |
| - | - |
| `XSL_SECPREF_READ_FILE` | `document('file:///…')` — lectura local |
| `XSL_SECPREF_WRITE_FILE` | Escritura de ficheros |
| <mark style="background: #FFB86CA6;">`XSL_SECPREF_READ_NETWORK`</mark> | `document('http://…')` — **el SSRF** |
| `XSL_SECPREF_WRITE_NETWORK` | Escritura por red |

<mark style="background: #8000E1A6;">Desactivar solo la lectura de ficheros deja el SSRF completamente abierto</mark>, y es exactamente la configuración que se encuentra en producción porque "lo de los ficheros" suena más grave. Si el procesador no necesita salir a la red —y casi nunca la necesita—, córtala también.

# Detección

Qué buscar del lado defensivo, en orden de fiabilidad:

| Señal | Por qué importa |
| - | - |
| `system-property(` en cualquier entrada de usuario | <mark style="background: #FF5582A6;">Cero falsos positivos</mark>: nadie escribe eso por accidente en un campo de formulario. Es la firma del *fingerprinting* |
| El literal `http://php.net/xsl` en una petición | La declaración del espacio de nombres de `php:function`. Igual de inequívoca |
| `document(` o `unparsed-text(` en una entrada | Intento de lectura o de SSRF |
| Peticiones salientes del proceso que ejecuta el procesador hacia destinos no previstos | Confirma el SSRF. Es la única señal que pilla el ataque **ciego**, que no deja rastro en la respuesta |
| Errores de parseo XML con ruta de fichero en el log, en ráfaga | El oráculo de lectura: cada fichero que el atacante prueba genera uno |

La última fila merece un apunte: como el `document()` fallido devuelve un conjunto de nodos vacío en lugar de un error ([[02 - Explotación de XSLT - lectura, SSRF y RCE|detalle y cita de la spec]]), <mark style="background: #FFB8EBA6;">el ataque exitoso puede ser más silencioso que el fallido</mark>. Monitorizar solo errores deja fuera precisamente el caso que importa; la telemetría útil es la de **conexiones salientes**.
# Hardening del procesador

Medidas que contienen el impacto si la inyección se cuela:

- <mark style="background: #FFB86CA6;">**Deshabilitar las funciones externas / PHP**</mark> en el procesador XSLT: sin `php:function`, desaparece el salto a LFI y RCE —la inyección queda, como mucho, en fuga de información—. Es la medida de mayor impacto.
- **Least privilege**: ejecutar el procesador XSLT como un proceso de bajo privilegio, para limitar qué puede leer o ejecutar un payload que sí funcione.
- **Mantener la librería actualizada** (`libxslt`, Saxon…): cierra vulnerabilidades conocidas del propio procesador.

> [!important]+ El control que de verdad corta el RCE
> En stacks PHP, el `php:function` es lo que convierte una inyección XSLT en RCE. **Deshabilitarlo** (no registrar el namespace de funciones PHP) y restringir el procesador con `XSL_SECPREF` —`XSL_SECPREF_READ_FILE` bloquea `document('file://…')`, `XSL_SECPREF_WRITE_FILE` la escritura— reduce drásticamente el impacto aunque exista la inyección. Combínalo con el HTML-encoding del input para cerrar el vector de raíz.

> [!info]+ Fuentes
> - [HackTricks — XSLT Server Side Injection](https://book.hacktricks.xyz/pentesting-web/xslt-server-side-injection-extensible-stylesheet-language-transformations) · [OWASP WSTG — Testing for XSLT Injection](https://owasp.org/www-project-web-security-testing-guide/)
> - [libxslt — security preferences (`XSL_SECPREF`)](https://gitlab.gnome.org/GNOME/libxslt)

Con esto se cierra el sub-tema **XSLT** y la rama de los cuatro ataques server-side. La MOC lo agrupa: [[XSLT.base|XSLT]].
