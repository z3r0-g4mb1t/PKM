---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - File-Upload
  - Cloud
Descripción: "Cuando el cliente sube directo al almacenamiento, la validación se muda al momento de firmar la URL y el PUT real queda sin revisar"
Fecha de actualización: 2026-12-15
Nota previa: "[[10 - El fichero servido - sniffing, Content-Disposition y Service Workers]]"
Nota siguiente: "[[12 - Detección y metodología en entornos reales]]"
Area: "[[File Upload.base|File Upload]]"
---

En una aplicación moderna el fichero rara vez pasa por el backend. El cliente pide un permiso temporal, y sube **directo** al almacenamiento de objetos. El motivo es práctico —ni la app ni su API Gateway quieren mover gigabytes— pero la consecuencia de seguridad es estructural: <mark style="background: #ADCCFFA6;">la validación se muda al momento de **firmar** el permiso, y el `PUT` real llega a un servicio que no sabe nada de las reglas de negocio</mark>. Todo lo que el backend comprobó al emitir la URL es irrelevante si no quedó grabado en la firma.

# Reconocer el patrón

Se identifica al instante por los parámetros de la URL que la app devuelve:

| Proveedor | Huella en la URL | Mecanismo |
| - | - | - |
| **AWS S3** (presigned) | `X-Amz-Algorithm=AWS4-HMAC-SHA256`, `X-Amz-Credential`, `X-Amz-Signature`, `X-Amz-SignedHeaders`, `X-Amz-Expires` | SigV4 en *query string* |
| **AWS S3** (POST policy) | Un formulario con campos `policy`, `x-amz-signature`, `key`, `acl` | Documento de política Base64 |
| **Azure Blob** | `sv=`, `sr=`, `sp=`, `se=`, `sig=` sobre `*.blob.core.windows.net` | SAS (*Shared Access Signature*) |
| **Google Cloud Storage** | `X-Goog-Algorithm`, `X-Goog-Signature`, `X-Goog-Expires` | Signed URL |
| **tus** | `Tus-Resumable: 1.0.0`, `Upload-Offset`, `Upload-Length` | Protocolo de subida reanudable |

El primer paso del test no es atacar: es **capturar el handshake completo**. La petición al backend que pide el permiso, su respuesta con la URL firmada, y el `PUT`/`POST` que el cliente hace después. Lo que importa es la diferencia entre lo que el backend validó y lo que la firma realmente ata.

# La raíz: la firma solo cubre lo que lista

Este es el concepto que hay que interiorizar. En SigV4, el parámetro `X-Amz-SignedHeaders` enumera **qué cabeceras entran en el cálculo de la firma**. En una URL de subida generada por un SDK, ese valor suele ser simplemente:

```text
X-Amz-SignedHeaders=host
```

<mark style="background: #FF5582A6;">Es decir: la firma ata el método, el bucket, la clave, la caducidad y el `Host` — y nada más</mark>. Cualquier otra cabecera que el titular de la URL añada no invalida la firma, porque nunca formó parte de ella. Si el servicio de almacenamiento decide **qué operación ejecutar** mirando una cabecera que no está firmada, el titular de una URL de subida puede convertirla en otra cosa.

## PickBucket: de `PutObject` a `CopyObject` (diciembre 2026)

Eso es exactamente lo que ocurrió, y es el ejemplo más limpio que existe del problema. <mark style="background: #ADCCFFA6;">La API de S3 distingue `CopyObject` de `PutObject` **solo** por la presencia de la cabecera `x-amz-copy-source`</mark> — mismo verbo `PUT`, misma URL. Las implementaciones compatibles con S3 construían la petición canónica únicamente con las cabeceras listadas en `X-Amz-SignedHeaders`, descartaban el resto del cálculo, y luego enrutaban a `CopyObject` por esa cabecera no firmada.

```shell-session
$ curl -X PUT "https://storage.example.com/bucket/uploads/mi-slot.bin?X-Amz-Algorithm=AWS4-HMAC-SHA256&...&X-Amz-SignedHeaders=host&X-Amz-Signature=..." \
    -H "x-amz-copy-source: /bucket-privado/finanzas/nominas.xlsx"
```

El servidor ejecuta la copia **con los permisos de la clave que firmó la URL**, y el fichero privado aparece en el slot de subida del atacante, desde donde se descarga con normalidad. <mark style="background: #FFB86CA6;">Un enlace de subida se convierte en lectura arbitraria de todo lo que alcance la clave firmante</mark>.

| Dato verificado | Valor |
| - | - |
| Clase | **CWE-347** — *Improper Verification of Cryptographic Signature* |
| CVSS 3.1 | **7.1** · `AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:L/A:N` |
| Registro primario | [`CVE-2026-94368`](https://cveawg.mitre.org/api/cve/CVE-2026-94368) — NooBaa / Red Hat OpenShift Data Foundation 4 (severidad Red Hat: *Important*, sin *workaround*) |
| Advisory del vendor | [`GHSA-3m3f-pjv4-x2fp`](https://github.com/supabase/storage/security/advisories/GHSA-3m3f-pjv4-x2fp) — `@supabase/storage-api` ≤ 1.89.9, parcheado en **1.89.10** |
| Otros productos | MinIO (`CVE-2026-97731`, **sin fix en el open source**: el repo se archivó en 2026), OpenStack Swift (`CVE-2026-97149`, 2.38.2), Incus (`CVE-2026-115374`, v7.5.1), rclone `serve s3` (v1.75.2), lakeFS (v1.88.0), S3Proxy (4.1.1), RustFS (1.0.1), Ceph, CubeFS, JuiceFS, Pydio Cells, Appwrite… |
| AWS S3 | **No afectado**: devuelve `403 AccessDenied` ante la misma petición (medido por el reportante en su propia cuenta, no es una declaración de AWS) |

> [!important]+ La lección se generaliza más allá de este CVE
> El fallo no es "una cabecera que se olvidaron de validar": es que <mark style="background: #8000E1A6;">el enrutado de la operación se basó en datos fuera del perímetro de la firma</mark>. Cuando audites cualquier esquema de URL firmada, la pregunta no es "¿está bien la firma?" sino **"¿qué decisiones toma el servidor con datos que la firma no cubre?"**. Probar otras cabeceras `x-amz-*` no firmadas —`x-amz-metadata-directive`, `x-amz-tagging`, `x-amz-acl`, `x-amz-website-redirect-location`— sobre una URL de subida es ahora parte del checklist. Fuente: [Act Security — PickBucket](https://act.security/resources/pickbucket-s3-vulnerability) (Oren Yomtov, 2026-12-14).

# POST policy: lo que no esté en `conditions` no está atado

La variante de formulario funciona distinto y tiene su propia trampa. El backend firma un **documento de política** Base64:

```json
{
  "expiration": "2026-12-16T12:00:00.000Z",
  "conditions": [
    {"bucket": "ejemplo-uploads"},
    ["starts-with", "$key", "user/1337/"],
    ["starts-with", "$Content-Type", "image/"],
    ["content-length-range", 1, 10485760]
  ]
}
```

Tres tipos de condición, y conviene distinguirlos: igualdad exacta (`{"acl": "public-read"}` o `["eq", "$acl", "public-read"]`), prefijo (`["starts-with", "$key", "user/betty/"]`) y rango de tamaño (`["content-length-range", 1048579, 10485760]`). <mark style="background: #FFB8EBA6;">Y el truco: `["starts-with", "$campo", ""]` con cadena vacía significa "cualquier valor"</mark> — es decir, una condición que aparece en la política pero no restringe nada. Verla ahí es un hallazgo.

La regla que lo decide todo, en palabras de la documentación de AWS: *"Each form field that you specify in the form (except `AWSAccessKeyId`, `signature`, `file`, `policy`, and field names that have an `x-ignore-` prefix) must be included in the list of conditions"*. Lo que **no** está en `conditions` no está restringido, así que la auditoría es una comparación mecánica: lista los campos del formulario, lista las condiciones, y cualquier campo sin condición es controlable.

Detalles que se explotan a menudo:

- **`${filename}`** en el campo `key` se sustituye por el nombre que da el usuario, y —esto sí lo sanea AWS— *"only the text following the last slash (`/`) or backslash (`\`) will be used"*, así que no hay traversal por ahí. Pero si la app construye la `key` ella misma a partir de un valor del cliente, vuelve a estar en juego.
- **El orden importa**: la documentación dice que el campo `file` debe ir el último, y *"Any fields below it are ignored"*. Un WAF o un validador intermedio que lea el primer `Content-Type` y S3 que lea otro es la misma clase de discrepancia de la [[09 - Nombre de fichero y race conditions|nota anterior]].
- **`Content-Type` sin condición** es la vía directa a los vectores de [[10 - El fichero servido - sniffing, Content-Disposition y Service Workers|el fichero servido]]: subes con `text/html` y el bucket lo sirve así.

> [!warning]+ Los nombres de campo cambian entre SigV2 y SigV4
> La redacción citada arriba viene de la documentación clásica (SigV2, con `AWSAccessKeyId` y `signature`). En SigV4 los campos equivalentes son `x-amz-algorithm`, `x-amz-credential`, `x-amz-date` y `x-amz-signature`. La **regla** de que todo campo del formulario debe estar en `conditions` es la misma; los nombres exentos, no. Comprueba el formulario real del objetivo antes de dar por buena una lista de exenciones.

# Azure SAS: aquí sí está firmado (y eso cambia el ataque)

Un error común es asumir que Azure se comporta como S3. No: los parámetros de **sobrescritura de cabeceras de respuesta** —`rscc` (Cache-Control), `rscd` (Content-Disposition), `rsce` (Content-Encoding), `rscl` (Content-Language) y `rsct` (Content-Type)— **forman parte de la cadena a firmar**. La documentación lo dice sin ambigüedad: *"If you create a shared access signature that specifies response headers as query parameters, you must include them in the string-to-sign that's used to construct the signature string"*. <mark style="background: #FF5582A6;">El titular de un SAS no puede añadir ni cambiar `rsct=text/html` por su cuenta: rompería la firma</mark>.

El ataque se desplaza, entonces, a **cómo la aplicación genera el SAS**:

- ¿Deriva `rsct` o `rscd` de un valor del cliente? Entonces el atacante elige el `Content-Type` con el que se servirá su fichero, firmado y todo.
- `sp` (*signed permissions*) es la superficie real. El orden canónico es `racwdxltmeop`; un `sp=racwd` sobre un contenedor donde solo hacía falta `w` (write) o `c` (create) es exceso de privilegio explotable. Y si `sr=c` (contenedor) en vez de `sr=b` (blob), el permiso alcanza **todo** el contenedor, no un único objeto.
- `st`/`se` definen la ventana; sin `st`, *"the current UTC time is used as the start time"*.
- `si` apunta a una *stored access policy*: si se usa, `sp` y `se` se omiten de la URI porque los aporta la política — y eso significa que el alcance real **no se ve en la URL**.
- <mark style="background: #FFB86CA6;">Revocación</mark>: para un SAS *ad hoc*, *"Regenerating the account key is the only way to immediately revoke an ad hoc SAS"*. Un SAS filtrado con caducidad larga es, a efectos prácticos, irrevocable sin romper toda la aplicación. Eso eleva la severidad de cualquier fuga de SAS en un informe.

# tus: subida reanudable y la extensión de concatenación

El protocolo `tus` (v1.0.0) parte el fichero en trozos y los va enviando con `PATCH`, llevando la cuenta con `Upload-Offset`. Dos piezas interesan:

**`Upload-Metadata`.** Pares clave-valor separados por coma, con la clave y el valor separados por un espacio y <mark style="background: #ADCCFFA6;">el valor codificado en Base64</mark>. La propia especificación avisa de que los servidores deberían validar o sanear esos valores porque *"can contain arbitrary binary values"* y pueden provocar *header smuggling*. Ahí viaja normalmente el `filename` y el `filetype`, así que todos los payloads de la [[09 - Nombre de fichero y race conditions|nota del nombre de fichero]] aplican — con la ventaja de que van en Base64 y muchos WAF no los decodifican.

```http
PATCH /files/24e533e02ec3bc40c387f1a0e460e216 HTTP/1.1
Tus-Resumable: 1.0.0
Upload-Offset: 0
Upload-Metadata: filename c2hlbGwucGhw,filetype aW1hZ2UvanBlZw==
Content-Type: application/offset+octet-stream
```

*(`c2hlbGwucGhw` = `shell.php`, `aW1hZ2UvanBlZw==` = `image/jpeg`.)*

**La extensión de concatenación.** Permite subir trozos como *uploads* parciales (`Upload-Concat: partial`) y luego unirlos en uno final (`Upload-Concat: final;/files/a /files/b`). La spec dice que el servidor *"SHOULD NOT process these partial uploads until they are concatenated"*, pero —y esto es lo explotable— <mark style="background: #8000E1A6;">no establece ninguna regla de que el servidor deba validar los parciales antes de concatenar</mark>. Combinaciones a probar: concatenar trozos en un orden distinto al previsto, reutilizar un parcial en dos finales, concatenar un parcial que ya fue validado individualmente con otro que no, y disparar la validación mientras el final aún se ensambla. Es la misma familia de *race conditions* del flujo clásico, con una máquina de estados explícita que facilita manipularla.

# Checklist del test

```text
1. Captura el handshake:   petición de permiso → URL/política firmada → PUT/POST real
2. Compara:                ¿qué validó el backend que NO quedó en la firma/política?
3. Clave (key/path):       ¿la elige el cliente? → sobrescribir el objeto de otro usuario
4. Content-Type:           ¿está en conditions / en SignedHeaders / en rsct?
5. Tamaño:                 ¿hay content-length-range? (si no, DoS de disco y de factura)
6. Cabeceras no firmadas:  x-amz-copy-source · x-amz-metadata-directive · x-amz-tagging · x-amz-acl
7. Permisos del firmante:  ¿sp=racwd donde bastaba w? ¿sr=c en vez de sr=b? ¿bucket entero?
8. Caducidad:              X-Amz-Expires / se= · ¿días? ¿la URL se registra en logs o se comparte?
9. Reutilización:          ¿la misma URL firmada vale varias veces? (en S3 presigned, sí)
10. CORS del bucket:       ¿permite que un origen cualquiera haga el PUT?
```

> [!danger]+ Esto toca datos de terceros — mide antes de actuar
> Convertir una URL de subida en una copia de ficheros ajenos es **acceso no autorizado a datos**, no una PoC inofensiva. <mark style="background: #FF5582A6;">Demuestra el fallo con un objeto que ya sea tuyo</mark> (copia tu propio fichero desde otra clave del mismo bucket) y reporta la *capacidad*, no el contenido. Si el programa exige demostrar impacto sobre datos reales, pídelo por escrito antes. Lo mismo para sobrescribir la clave de otro usuario: usa dos cuentas de prueba tuyas.

> [!info]+ Fuentes
> - [`CVE-2026-94368`](https://cveawg.mitre.org/api/cve/CVE-2026-94368) (registro primario, CWE-347, CVSS 7.1) · [`GHSA-3m3f-pjv4-x2fp`](https://github.com/supabase/storage/security/advisories/GHSA-3m3f-pjv4-x2fp) (advisory del vendor, versiones) · [Act Security — PickBucket](https://act.security/resources/pickbucket-s3-vulnerability) (mecanismo y tabla de productos)
> - [AWS — Using presigned URLs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) (*"presigned URLs are bearer tokens"*, reutilización, caducidad máxima de 7 días con SDK/CLI) · [AWS — HTML forms / POST policy](https://docs.aws.amazon.com/AmazonS3/latest/API/sigv4-HTTPPOSTConstructPolicy.html)
> - [Microsoft Learn — Create a service SAS](https://learn.microsoft.com/en-us/rest/api/storageservices/create-service-sas) (parámetros, `rsc*` firmados, revocación)
> - [tus — Resumable Upload Protocol 1.0.0](https://tus.io/protocols/resumable-upload) (`Upload-Metadata`, extensión de concatenación)
> - [Detectify — Bypassing and exploiting bucket upload policies and signed URLs](https://labs.detectify.com/writeups/bypassing-and-exploiting-bucket-upload-policies-and-signed-urls/)

Con los vectores cubiertos, lo que queda es lo que más cuesta en un objetivo real con defensas: **encontrar** la superficie y confirmar el éxito cuando no ves nada. [[12 - Detección y metodología en entornos reales]].
