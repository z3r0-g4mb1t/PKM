---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "La superficie cloud que no cuelga de ningún subdominio: buckets, URLs prefirmadas y por qué el ASN engaña cuando el objetivo vive en AWS"
Fecha de actualización: 2026-12-15
Nota previa: "[[24 - Fuzzing de APIs]]"
Nota siguiente: "[[26 - Escaneo dirigido con nuclei]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

El recon de DNS, subdominios y `vhosts` mapea lo que la organización publica por nombre, pero <mark style="background: #ADCCFFA6;">deja fuera buena parte de la superficie moderna: los activos alojados en la nube</mark> —buckets de almacenamiento, blobs, funciones serverless, registries—. Estos recursos rara vez cuelgan de un subdominio bonito; viven en el espacio de nombres del proveedor (`s3.amazonaws.com`, `blob.core.windows.net`) y son <mark style="background: #FFB86CA6;">una de las fuentes de fugas de datos más frecuentes en bug bounty</mark>. HTB no cubre este recon; en un programa real es de primera línea.

# Almacenamiento de objetos: el objetivo principal

El *object storage* mal configurado es el clásico. Cada proveedor tiene su esquema de URL y su modelo de permisos:

| Proveedor | Formato de URL | Servicio |
| - | - | - |
| AWS | `https://<bucket>.s3.amazonaws.com` · `s3://<bucket>` | S3 |
| Google Cloud | `https://storage.googleapis.com/<bucket>` | GCS |
| Azure | `https://<cuenta>.blob.core.windows.net/<contenedor>` | Blob Storage |

<mark style="background: #FFB8EBA6;">El nombre del bucket suele ser predecible</mark>: `nombre-empresa`, `empresa-backups`, `empresa-dev`, `assets-empresa`, `empresa-prod-logs`. Esa previsibilidad es justo lo que explota la enumeración.

## Descubrir buckets

- **Permutación de nombres** sobre el nombre de la org y sus productos: la herramienta de referencia es <mark style="background: #ADCCFFA6;">`cloud_enum`</mark> (multi-proveedor: AWS/Azure/GCP) y `S3Scanner` para S3/GCS. Generan variantes (`-dev`, `-staging`, `-backup`) y comprueban existencia y permisos.
- **Buscadores de buckets públicos**: `grayhatwarfare` indexa buckets abiertos y sus ficheros — una consulta por palabra clave de la org puede dar un *hit* directo sin escanear nada.
- **Extracción de fuentes ya recopiladas**: rastrea referencias a `s3.amazonaws.com`/`blob.core.windows.net` en el [[10 - Crawling web|HTML/JS crawleado]], en las [[13 - Web Archives|URLs históricas]] y en [[12 - Search Engine Discovery|GitHub/dorking]] — las apps filtran las URLs de sus propios buckets constantemente.

```shell-session
$ python3 cloud_enum.py -k nombre-empresa -k empresa --disable-azure
$ s3scanner scan --bucket nombre-empresa-backups
```

## Qué probar y qué impacto tiene

Confirmado un bucket, lo que cuenta es el **permiso**:

- <mark style="background: #FF5582A6;">**Listado** público (`READ` sobre el bucket)</mark> → enumeras todos los objetos: backups, dumps, `.env`, credenciales.
- **Lectura** de objetos → descargas el contenido aunque no puedas listar (si conoces nombres).
- <mark style="background: #FFB86CA6;">**Escritura** pública (`WRITE`)</mark> → el hallazgo más crítico: si el bucket sirve contenido del sitio (JS, imágenes), subir un fichero malicioso puede derivar en **XSS almacenado o RCE** sobre los usuarios de la web. Súbelo solo si el programa lo permite y con un PoC inocuo.

# Qué ha cambiado, y dónde está hoy el hallazgo

El bucket abierto de manual sigue existiendo, pero es menos frecuente de lo que sugieren las guías. La documentación de AWS afirma hoy que *"By default, new buckets, access points, and objects don't allow public access"*, así que el hallazgo rara vez viene de crear mal un bucket nuevo: viene del **legado** y de la **configuración activa**.

Y hay una frase de la propia documentación que conviene tener presente porque define la forma del fallo:

> *"Block public access settings don't alter existing policies or ACLs. Therefore, removing a block public access setting causes a bucket or object with a public policy or ACL to again be publicly accessible."*

<mark style="background: #FF5582A6;">El bloqueo es una compuerta, no un arreglo</mark>: la política permisiva sigue debajo, intacta. Un bucket "protegido" por Block Public Access puede volverse público en cuanto alguien desactiva ese ajuste para depurar algo — y nadie lo revisa después. Es la razón de que merezca la pena re-comprobar un bucket que ya diste por cerrado semanas atrás.

Tres superficies que rinden más que el barrido de nombres:

| Superficie | Qué buscar | Dónde aparece |
| - | - | - |
| **URLs prefirmadas** | Caducidad larguísima, parámetros no firmados, `X-Amz-SignedHeaders=host` a secas | En el HTML, en el JS y en respuestas de la API |
| **Política de bucket permisiva** | `"Principal": "*"` con `s3:GetObject` sobre `arn:…/*`, o condiciones que no acotan nada | Legible si el bucket expone `?policy` o vía un SSRF a la API de control |
| **Credenciales en artefactos** | Claves en un bundle de JS, en un `.env` servido, en un backup | [[29 - Recon de JavaScript]] y [[13 - Web Archives]] |

<mark style="background: #8000E1A6;">La URL prefirmada es la que más se pasa por alto</mark>: es un enlace que concede acceso a un objeto privado y que a menudo acaba en un correo, un ticket o el HTML de una página pública. Si la caducidad es de días o años, es equivalente a un bucket abierto para ese objeto, y basta encontrarla en un `wayback` para demostrarlo.

# Recon por organización: ASN, Shodan y Censys

Más allá de los buckets, conviene mapear toda la huella cloud de la org:

- **ASN → rangos IP**: identifica el `Autonomous System` de la organización (`asnmap` de ProjectDiscovery, `bgp.he.net`) y resuelve sus rangos para escanearlos con [[09 - Fingerprinting web|httpx]]/`naabu`.

  > [!warning]+ El ASN engaña en entornos cloud
  > <mark style="background: #FFB8EBA6;">Si el objetivo está en AWS/GCP/Azure, las IPs pertenecen al **proveedor**, no a la org</mark>, así que el ASN apunta a Amazon, no a tu objetivo, y escanear ese rango es inútil (y fuera de scope). El ASN solo rinde cuando la empresa tiene rango propio (banca, telcos, on-premise). En cloud puro, pivota a Shodan/Censys por certificado y favicon.

- **Shodan / Censys / FOFA** por organización: filtra por `org`, por `ssl.cert.subject.CN`, o por el [[09 - Fingerprinting web|hash del favicon]] para encontrar paneles, servicios expuestos y hosts cloud que no aparecen en DNS. Es el equivalente "por contenido" del recon por nombre.
- **Otros activos**: funciones (Lambda/Cloud Functions) tras un API Gateway, contenedores y `registries` expuestos, snapshots públicos. Suelen aflorar al fingerprintear los rangos o en las respuestas de la propia app.

> [!important]+ Scope antes que nada
> Los activos cloud tienen reglas de *scope* propias y a veces ambiguas: un bucket puede pertenecer a un tercero (CDN, proveedor SaaS) y quedar fuera del programa. <mark style="background: #8000E1A6;">Verifica la titularidad antes de tocar nada</mark> y respeta la política del proveedor (AWS exige autorización para ciertos tests). Demuestra el impacto con lo mínimo —listar un objeto, leer un fichero no sensible— y nunca exfiltres datos reales de clientes.

> [!info]+ Fuentes y herramientas
> - [cloud_enum](https://github.com/initstring/cloud_enum) · [S3Scanner](https://github.com/sa7mon/S3Scanner) · [grayhatwarfare](https://buckets.grayhatwarfare.com/)
> - [asnmap](https://github.com/projectdiscovery/asnmap) (ProjectDiscovery) · [Shodan](https://www.shodan.io/) · [Censys](https://search.censys.io/)
> - [AWS — Blocking public access to your Amazon S3 storage](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html) (el bloqueo no altera políticas ni ACL existentes) y [Controlling ownership of objects](https://docs.aws.amazon.com/AmazonS3/latest/userguide/ensure-object-ownership.html)
> - [HackTricks Cloud](https://cloud.hacktricks.xyz/) — metodología por proveedor

Con la superficie completa mapeada —DNS, subdominios, vhosts, APIs y ahora activos cloud—, el paso natural es **escanearla** en busca de vulnerabilidades conocidas de forma dirigida: [[26 - Escaneo dirigido con nuclei]].
