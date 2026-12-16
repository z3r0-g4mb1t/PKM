---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
Descripción: "Cuando lo que se sube es un contenedor —ZIP, TAR, DOCX, XLSX— el ataque va contra el extractor y contra el parser XML que lleva dentro"
Fecha de actualización: 2026-12-15
Nota previa: "[[07 - Procesamiento server-side - ImageMagick, Ghostscript y Upload2Shell]]"
Nota siguiente: "[[09 - Nombre de fichero y race conditions]]"
Area: "[[File Upload.base|File Upload]]"
---

Un archivo comprimido no es un fichero: es un **sistema de ficheros serializado** que el servidor va a desempaquetar. <mark style="background: #ADCCFFA6;">Cada entrada del archivo lleva su propia ruta, sus propios permisos y, según el formato, su propio tipo (fichero normal, enlace simbólico, enlace duro, dispositivo)</mark>, y todo eso lo decide el atacante. Las funciones de importar, restaurar un backup, instalar un plugin o subir un documento ofimático aceptan contenedores a diario, y el validador casi siempre mira el contenedor, no lo que lleva dentro.

# ZIP Slip — la ruta de la entrada

El fallo canónico, [bautizado por Snyk en 2018](https://github.com/snyk/zip-slip-vulnerability): el extractor concatena el directorio destino con el nombre de entrada del archivo y escribe, sin comprobar que el resultado siga dentro del destino. Una entrada llamada `../../../../var/www/html/shell.php` escribe donde quiera. <mark style="background: #FF5582A6;">Colocar un web shell en la raíz web es RCE directo; sobrescribir `~/.ssh/authorized_keys`, un `.so` o un fichero en `/etc/cron.d/` también</mark>.

La comprobación que falta siempre es la misma, canonicalizar y verificar el prefijo **antes** de abrir el destino:

```java
// Java — el patrón correcto (el que falta en los CVE de esta familia)
Path destino = base.resolve(entry.getName()).normalize();
if (!destino.startsWith(base)) {
    throw new IOException("Entrada fuera del directorio destino: " + entry.getName());
}
```

> [!warning]+ Matiz que casi nadie cuenta: en Python, `extractall` ya se defiende
> El PoC que circula por todas partes (`z.writestr("../../../shell.php", ...)` extraído con `zipfile.extractall`) **no funciona**. El manual de `zipfile` es explícito: si el nombre de la entrada es absoluto, *"a drive/UNC sharepoint and leading (back)slashes will be stripped"*, y *"all `..` components in a member filename will be removed"* (el ejemplo que da el propio manual: `../../foo../../ba..r` queda en `foo../ba..r`). <mark style="background: #8000E1A6;">Es decir: el ZIP Slip en Python exige que la aplicación **no** use `extractall`</mark>, sino su propio bucle con `ZipFile.open()` + escritura manual, o `zipfile.Path`, del que el manual avisa aparte: *"The `Path` class does not sanitize filenames within the ZIP archive"*. Antes de dar por muerto el vector contra una app Python, mira **cómo** extrae.

Donde sí es nativo es en **Java** (JAR/WAR, importadores de Spring, sistemas de plugins), en **Go**, en **Node** (`unzipper`, `adm-zip`, `tar-fs`) y en **.NET** (`ZipFile.ExtractToDirectory` antes de .NET 5 no validaba; las versiones modernas sí). En Java el *check* ausente es validar `ZipEntry.getName()` contra `..` antes de extraer — exactamente lo que el ejemplo de arriba corrige.

## Casos reales, y uno mal citado

| CVE | Producto | Clase real | Nota |
| - | - | - | - |
| `CVE-2024-57728` | SimpleHelp ≤ 5.5.7 | **ZIP Slip confirmado** | El CNA lo dice literal: *"by uploading a crafted zip file (i.e. zip slip)"*. CVSS 3.1 **7.2**, pero `PR:H`: exige usuario **admin**. En [KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog?field_cve=CVE-2024-57728) desde 2026-04-24, uso en ransomware *"Known"* |
| `CVE-2024-1708` | ConnectWise ScreenConnect ≤ 23.9.7 | **Path traversal, no ZIP Slip** | <mark style="background: #FF5582A6;">Se cita mucho como ZIP Slip y no lo es</mark>: el registro lo titula *"path traversal"*, CWE-22, y no menciona archivos ni extracción. CVSS 3.1 **8.4** (`AV:N/AC:L/PR:H/UI:R/S:C/C:H/I:H/A:H`). KEV desde 2026-04-28 |

La diferencia no es cosmética: si clasificas mal la clase, buscas el bug en el sitio equivocado. <mark style="background: #FFB8EBA6;">ZIP Slip se busca en el código de extracción; el path traversal de escritura, en el endpoint que recibe la ruta</mark>.

# Enlaces simbólicos: el ZIP Slip que sobrevive a la validación de rutas

Una capa por encima, y la que más se escapa en revisiones. `TAR` —y `ZIP` con el campo de atributos externos de Unix— puede declarar una entrada como **enlace simbólico**. Si el extractor valida las rutas pero crea los enlaces tal cual, el atacante gana lectura o escritura fuera del destino en dos pasos:

```shell-session
$ ln -s /var/www/html evil
$ tar -cf payload.tar evil                     # 1) el symlink, ruta inocente
$ rm evil && mkdir -p evil && echo '<?php system($_GET[0]); ?>' > evil/x.php
$ tar -rf payload.tar evil/x.php               # 2) escribe "a través" del symlink
```

Todas las rutas del archivo están dentro del destino; <mark style="background: #FFB86CA6;">el que sale es el enlace</mark>. La variante de solo-lectura es igual de útil: un symlink a `/etc/passwd` o a `../config/.env` dentro de un `.zip` que la app descomprime **y luego sirve** da lectura arbitraria sin tocar ninguna ruta sospechosa.

> [!important]+ Python `tarfile`: el estado real en 2026
> `tarfile` arrastró esta clase durante 15 años con `extractall` equivalente a `fully_trusted`. La corrección llegó por [PEP 706](https://peps.python.org/pep-0706/) como un parámetro `filter=`, **añadido en Python 3.12**, con tres valores:
>
> | Filtro | Qué permite |
> | - | - |
> | `fully_trusted` | Todo lo que diga el archivo (el comportamiento histórico) |
> | `tar` | Quita barras iniciales, rechaza rutas absolutas o con unidad, rechaza entradas que acaben fuera del destino, limpia `setuid`/`setgid`/*sticky* |
> | `data` | Lo de `tar` **más**: rechaza enlaces (duros o blandos) a rutas absolutas o fuera del destino, rechaza dispositivos y *pipes*, normaliza permisos y limpia `uid`/`gid` |
>
> <mark style="background: #FF5582A6;">El default pasó a `data` solo en **Python 3.14**</mark>; en 3.12 y 3.13 seguía siendo `fully_trusted` (con `DeprecationWarning`). O sea: **cualquier servicio en Python ≤ 3.13 que llame a `extractall()` sin `filter=` es vulnerable por defecto**, y es un `grep` de un minuto en caja blanca. Y el propio manual avisa de que ningún filtro lo cubre todo: *"None of the available filters blocks all dangerous archive features"*.
>
> Fuente: [docs.python.org — tarfile, Extraction filters](https://docs.python.org/3/library/tarfile.html#extraction-filters).

# Documentos ofimáticos: un ZIP con XML dentro

Aquí está el vector que más se subestima, porque el validador ve `.docx` y piensa "documento". <mark style="background: #ADCCFFA6;">Un fichero OOXML (`.docx`, `.xlsx`, `.pptx`) es un ZIP con una estructura fija de XML dentro</mark>, y lo mismo vale para ODF (`.odt`, `.ods`). Desempaquetarlo y volver a empaquetarlo es trivial:

```shell-session
$ mkdir doc && cd doc && unzip ../plantilla.docx
$ ls
[Content_Types].xml  _rels/  docProps/  word/
```

Las piezas que importan: `[Content_Types].xml` (mapea extensiones a tipos MIME), `_rels/.rels` (relaciones del paquete) y `word/document.xml` (el contenido). Cualquiera de ellas es un XML que el servidor va a parsear si extrae texto, genera una vista previa o convierte a PDF.

**XXE.** Se inyecta un `DOCTYPE` con entidad externa en el XML que se parsee —`word/document.xml` es el candidato obvio, pero `[Content_Types].xml` suele parsearse **antes** y con menos atención—:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE w:document [ <!ENTITY xxe SYSTEM "file:///etc/passwd"> ]>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body><w:p><w:r><w:t>&xxe;</w:t></w:r></w:p></w:body>
</w:document>
```

Se vuelve a comprimir manteniendo la estructura (`zip -r ../evil.docx . -x '.*'`) y se sube. Si el servidor renderiza el documento, el contenido del fichero aparece en la vista previa; si no, se usa el XXE ciego con una entidad de parámetro externa hacia tu `interactsh`. La mecánica completa del vector está en [[14 - Introducción a XXE|XXE]] y la automatización en [`oxml_xxe`](https://github.com/BuffaloWill/oxml_xxe), pero el punto aquí es que **el upload es el vehículo** y el validador de extensión no ve nada raro.

> [!tip]+ Por qué los conversores a PDF son el mejor objetivo
> Un endpoint que convierte DOCX a PDF (LibreOffice *headless*, Aspose, Tika, Gotenberg) es un parser XML **más** un renderizador que resuelve recursos. Es decir: XXE *y* SSRF *y* lectura de ficheros vía `file://`, con la salida —el PDF— devuelta al atacante. <mark style="background: #8000E1A6;">Es el oráculo de exfiltración más cómodo que existe en un upload</mark>: lo que lees sale impreso en el documento que te descargas.

**Fórmulas (CSV / XLSX).** Si el fichero se descarga y se abre en Excel o LibreOffice, una celda que empieza por `=`, `+`, `-`, `@` o tabulador se evalúa como fórmula. Con la macro de DDE —`=cmd|'/c calc'!A1`— o con `WEBSERVICE()` para exfiltración silenciosa, el impacto cae en la máquina de quien abre el fichero, no en el servidor. <mark style="background: #FFB8EBA6;">Es un hallazgo real pero de severidad discutida</mark>: muchos programas de bug bounty lo tratan como *informative* porque exige que la víctima confirme el diálogo de Excel. Mira las reglas del programa antes de invertir tiempo.

# Bombas de descompresión

La asimetría entre tamaño comprimido y descomprimido es un DoS barato. El ejemplo canónico, [`42.zip`](https://www.bamsoftware.com/hacks/zipbomb/), son 42 KB que expanden a **4,5 PB** mediante cinco niveles de anidamiento (16 ficheros por nivel, 4,3 GB cada hoja). Las variantes modernas de un solo nivel —sin anidar, para que las atraviesen los extractores que se niegan a recursar— llegan a ratios de ~28 millones a 1 reutilizando los mismos datos comprimidos desde varias entradas del directorio central.

El equivalente en imagen es el **pixel flood**: un PNG o JPEG con cabecera que declara dimensiones gigantescas (`0xFFFF × 0xFFFF`) y muy pocos datos. El decodificador reserva ancho × alto × canales en RAM antes de leer los píxeles. <mark style="background: #FFB86CA6;">Un fichero de 10 KB puede pedir 16 GB</mark>.

La defensa no es detectar la bomba, es **imponer un presupuesto**: límite de ratio de compresión, límite de bytes escritos acumulados, límite de número de entradas, límite de profundidad de anidamiento, y para imágenes un límite de megapíxeles (`Image.MAX_IMAGE_PIXELS` en Pillow, `-limit` en ImageMagick) **antes** de decodificar.

# Checklist para auditar un endpoint que acepta archivos

```text
1. ¿Qué formatos acepta?        zip · tar(.gz/.bz2/.xz) · 7z · jar/war · apk · docx/xlsx/odt
2. ¿Quién extrae?               librería y versión → ¿sanea rutas? ¿crea symlinks?
3. ¿Dónde extrae?               ¿dentro del webroot? ¿se sirve después?
4. Prueba 1 — ruta:             entrada "../../x.txt" → ¿aparece fuera del destino?
5. Prueba 2 — symlink:          symlink a /etc/passwd → ¿se sigue al leer o al escribir?
6. Prueba 3 — XML:              DOCTYPE con entidad externa en [Content_Types].xml y en document.xml
7. Prueba 4 — presupuesto:      ratio alto moderado (p. ej. 1:1000) → ¿hay límite? (sin tumbar nada)
8. ¿Hay un worker asíncrono?    retardo observable → el parseo ocurre sin WAF y con más privilegios
```

> [!danger]+ Las bombas se prueban con cabeza
> Probar un ZIP bomb real contra un objetivo en producción es provocar un incidente, no demostrar un bug. <mark style="background: #FF5582A6;">Usa un ratio moderado y comprueba si existe el límite</mark>; con que el servidor acepte 1:1000 sin rechistar ya tienes el hallazgo. Lanzar `42.zip` contra un cliente es, en el mejor de los casos, una conversación incómoda.

> [!info]+ Fuentes
> - [Snyk — Zip Slip](https://github.com/snyk/zip-slip-vulnerability) (origen de la clase y matriz de librerías afectadas)
> - Registros primarios: [CVE-2024-57728](https://cveawg.mitre.org/api/cve/CVE-2024-57728) (zip slip explícito) · [CVE-2024-1708](https://cveawg.mitre.org/api/cve/CVE-2024-1708) (path traversal, **no** zip slip) · [KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog)
> - [docs.python.org — tarfile: Extraction filters](https://docs.python.org/3/library/tarfile.html#extraction-filters) y [zipfile](https://docs.python.org/3/library/zipfile.html) (comportamiento real de saneado) · [PEP 706](https://peps.python.org/pep-0706/)
> - [bamsoftware — A better zip bomb](https://www.bamsoftware.com/hacks/zipbomb/) (cifras de ratio sin anidamiento) · [oxml_xxe](https://github.com/BuffaloWill/oxml_xxe)
> - [OWASP — File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)

El contenedor y su contenido no agotan la superficie. Queda el dato más controlado de todos —el **nombre** del fichero— y la ventana de tiempo entre que el servidor lo guarda y lo valida: [[09 - Nombre de fichero y race conditions]].
