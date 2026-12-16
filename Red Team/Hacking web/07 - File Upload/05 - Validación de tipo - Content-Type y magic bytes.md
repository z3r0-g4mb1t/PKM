---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
Descripción: "Por qué el Content-Type es un dato del cliente y los magic bytes se falsifican en la primera línea del fichero"
Fecha de actualización: 2026-12-15
Nota previa: "[[04 - Bypass de whitelist y doble extensión]]"
Nota siguiente: "[[06 - Uploads limitados - SVG, polyglots y metadatos]]"
Area: "[[File Upload.base|File Upload]]"
---

Validar solo la extensión no basta —ya hemos visto que `shell.php.jpg` puede ejecutar código—, así que las apps serias **inspeccionan también el contenido** para confirmar que el fichero es del tipo declarado. Hay dos mecanismos, de robustez muy distinta: la <mark style="background: #ADCCFFA6;">cabecera `Content-Type`</mark>, que pone el cliente y por tanto controlamos, y los <mark style="background: #ADCCFFA6;">`magic bytes`</mark> (la firma real del fichero), que se imitan anteponiéndolos al payload.

# Content-Type

El navegador adjunta automáticamente un `Content-Type` a cada parte del `multipart`, derivado de la extensión. El back-end puede confiar en él:

```php
$type = $_FILES['uploadFile']['type'];

if (!in_array($type, array('image/jpg', 'image/jpeg', 'image/png', 'image/gif'))) {
    echo "Only images are allowed";
    die();
}
```

Como lo fija el cliente, <mark style="background: #FF5582A6;">es una validación client-side disfrazada de server-side</mark>: lo cambiamos en el proxy. Para descubrir qué tipos se aceptan, fuzzeamos la cabecera con la [wordlist de Content-Types de SecLists](https://github.com/danielmiessler/SecLists/blob/master/Discovery/Web-Content/web-all-content-types.txt), reducida a imágenes para ir más rápido:

```shell-session
$ wget https://raw.githubusercontent.com/danielmiessler/SecLists/refs/heads/master/Discovery/Web-Content/web-all-content-types.txt
$ grep 'image/' web-all-content-types.txt > image-content-types.txt
```

Después basta con interceptar la subida del web shell y cambiar su `Content-Type` a, por ejemplo, `image/jpeg` (el tipo MIME canónico según IANA; `image/jpg` es un alias informal, conviene probar ambos).

> [!note]+ Hay dos cabeceras Content-Type
> Una petición de upload lleva el `Content-Type` **del fichero** (en su parte del `multipart`, abajo) y el `Content-Type` **de la petición** completa (arriba, normalmente `multipart/form-data`). Casi siempre hay que tocar el del fichero; pero si el contenido se envía como `POST` plano, solo existe el principal y es ese el que se modifica.

# MIME / magic bytes

La validación más común y más fiable inspecciona el **MIME real** del fichero a partir de su [firma o magic bytes](https://en.wikipedia.org/wiki/List_of_file_signatures): los primeros bytes que identifican el formato, independientemente de la extensión.

| Tipo | Firma (hex) | ASCII |
| - | - | - |
| GIF | `47 49 46 38 39 61` | `GIF89a` |
| JPEG | `FF D8 FF` | (no imprimible) |
| PNG | `89 50 4E 47` | `.PNG` |
| PDF | `25 50 44 46` | `%PDF` |

<mark style="background: #FFB8EBA6;">La firma de GIF (`GIF89a`, o la antigua `GIF87a`) es la más fácil de falsificar porque es ASCII imprimible</mark> —el resto empiezan por bytes no imprimibles—. A `libmagic` (lo que usan `file`, `finfo` y `mime_content_type()`) le basta incluso con el prefijo de 4 bytes `GIF8` para clasificar el fichero como GIF. Demostración con el comando `file`:

```shell-session
$ echo "this is a text file" > text.jpg && file text.jpg
text.jpg: ASCII text
$ echo "GIF89a" > text.jpg && file text.jpg
text.jpg: GIF image data
```

Anteponer la firma cambió el MIME percibido a imagen GIF, pese a que el contenido y la extensión no lo son. En PHP la comprobación se hace con `mime_content_type()`:

```php
$type = mime_content_type($_FILES['uploadFile']['tmp_name']);
if (!in_array($type, array('image/jpg','image/jpeg','image/png','image/gif'))) {
    echo "Only images are allowed"; die();
}
```

El bypass: <mark style="background: #8000E1A6;">anteponer `GIF89a` al web shell y mantener la extensión `.php`</mark>. El fichero pasa como imagen GIF para `mime_content_type()` y, al servirse con extensión `.php`, ejecuta el código:

```php
GIF89a
<?php system($_REQUEST['cmd']); ?>
```

Combinado con el spoofing del `Content-Type`, supera filtros que validan ambas cosas a la vez.

# Cuando los magic bytes no bastan

Aquí está el matiz que separa el lab del objetivo real, y hay que contarlo con el manual delante porque la intuición falla:

| Comprobación | Qué hace según el manual | Resistencia al prefijo `GIF89a` |
| - | - | - |
| `mime_content_type()` | *"Returns the MIME content type for a file as determined by using information from the magic.mime file"* | <mark style="background: #FF5582A6;">Ninguna</mark>: decide por los primeros bytes |
| `finfo_file()` | *"This function is used to get information about a file"*, sobre la base de datos *magic* que abre `finfo_open()` | Ninguna, por el mismo motivo |
| `getimagesize()` | Devuelve dimensiones y tipo para *"any supported given image file"* | <mark style="background: #FFB8EBA6;">Menos de la que se le atribuye: ver abajo</mark> |
| Re-procesado (Pillow, ImageMagick, `sharp`) | Transforma la imagen | **Alta**: destruye cualquier payload que no sobreviva al re-encode |

> [!warning]+ Corrección: `getimagesize()` no es el control estricto que todos dan por supuesto
> La idea extendida —y que esta nota afirmaba en una versión anterior— es que `getimagesize()` parsea la estructura y por tanto rechaza un `GIF89a` seguido de código PHP. <mark style="background: #FF5582A6;">El manual de PHP dice lo contrario, y con una advertencia explícita</mark>:
>
> > *"This function expects `filename` to be a valid image file. If a non-image file is supplied, it may be incorrectly detected as an image and the function will return successfully, but the array may contain nonsensical values."*
>
> Es decir: un fichero que no es imagen **puede pasar** y devolver éxito, con dimensiones sin sentido. Si el código de la aplicación solo comprueba `if (getimagesize($f) !== false)` —que es el patrón habitual— y no valida las dimensiones, el prefijo puede bastar.
>
> Y la frase que remata la cuestión, también del manual:
>
> > *"Do not use `getimagesize()` to check that a given file is a valid image. Use a purpose-built solution such as the Fileinfo extension instead."*
>
> <mark style="background: #8000E1A6;">PHP recomienda exactamente la dirección opuesta a la que suponen los tutoriales</mark>: Fileinfo (`finfo`) **en lugar de** `getimagesize()`, no al revés. Ninguna de las dos es una validación de seguridad, pero `getimagesize()` es la que el propio lenguaje desaconseja para esto.
>
> Consecuencia operativa: <mark style="background: #FFB86CA6;">cuando te topes con `getimagesize()`, prueba el prefijo antes de asumir que necesitas un polyglot</mark>. Y si hace falta el polyglot, lo sabrás por el mensaje de error, no por la función que aparezca en el código.

> [!danger]+ Lo que PHP dice del `Content-Type` que envía el cliente
> No hace falta argumentar que `$_FILES['uploadFile']['type']` no sirve: lo dice su documentación.
>
> > *"The mime type of the file, if the browser provided this information. […] This mime type is however **not checked on the PHP side** and therefore do not take its value for granted."*
>
> Y en su propio ejemplo:
>
> > *"You could use the `$_FILES['userfile']['type']` variable to throw away any files that didn't match a certain type criteria, but use this only as first of a series of checks, because this value is **completely under the control of the client** and not checked on the PHP side."*
>
> Es la cita que zanja un debate con un desarrollador en una reunión de triaje: el control no es débil, es inexistente, y su propio lenguaje lo documenta así.

La respuesta al re-procesado —y a una validación de dimensiones— es el **polyglot**: una imagen real con el payload incrustado donde sobrevive (metadatos EXIF, o un *chunk* que el re-encode preserve). Eso, junto con SVG y el resto de vectores de los uploads "limitados", se trata en la [[06 - Uploads limitados - SVG, polyglots y metadatos|nota siguiente]].

> [!info]+ Fuentes
> - [PortSwigger — Flawed validation of the file's contents](https://portswigger.net/web-security/file-upload#flawed-validation-of-the-file-s-contents)
> - [Wikipedia — List of file signatures](https://en.wikipedia.org/wiki/List_of_file_signatures)
> - [PHP — POST method uploads](https://www.php.net/manual/en/features.file-upload.post-method.php) (`$_FILES[...]['type']` no se comprueba del lado de PHP), [`getimagesize()`](https://www.php.net/manual/en/function.getimagesize.php) (la advertencia de no usarla para validar), [`mime_content_type()`](https://www.php.net/manual/en/function.mime-content-type.php) y [`finfo_open()`](https://www.php.net/manual/en/function.finfo-open.php)
> - [HackTricks — File Upload (magic bytes)](https://book.hacktricks.xyz/pentesting-web/file-upload)

Aunque no logremos un upload arbitrario, un tipo permitido puede seguir siendo un arma: [[06 - Uploads limitados - SVG, polyglots y metadatos]].
