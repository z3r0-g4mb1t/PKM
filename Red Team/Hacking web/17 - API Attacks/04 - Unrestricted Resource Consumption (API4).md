---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - API
Descripción: "Del DoS clásico al denial-of-wallet: qué recursos mide OWASP, qué operaciones cuestan dinero en 2026 y cómo demostrar la ausencia de límites sin provocar una incidencia"
Fecha de actualización: 2026-12-23
Nota previa: "[[03 - Broken Object Property Level Authorization (API3)]]"
Nota siguiente: "[[05 - Broken Function Level Authorization (API5)]]"
Area: "[[API Attacks.base|API Attacks]]"
---

Una API es vulnerable a `Unrestricted Resource Consumption` si <mark style="background: #ADCCFFA6;">no limita las peticiones que consumen recursos</mark>. El encuadre clásico es el `DoS`, pero en infraestructura cloud con auto-escalado el servicio no se cae: <mark style="background: #FFB86CA6;">escala, y alguien paga la factura</mark>. Eso es el *denial-of-wallet*, y es lo que convierte esta categoría —la más "aburrida" del catálogo— en una de las más rentables en bug bounty.

OWASP enumera los recursos que hay que acotar, y vale la pena leerla como **lista de pruebas**: tiempo de ejecución, memoria asignable, descriptores de fichero, número de procesos, tamaño de subida, operaciones por cliente, **registros devueltos por página** y **gasto en servicios de terceros**. Cada uno es un test distinto.

# El caso base: subida sin límites

Con el rol `SupplierCompanies_UploadCertificateOfIncorporation` existe `POST /api/v1/supplier-companies/certificates-of-incorporation`, que guarda un PDF en disco **indefinidamente**.

```shell-session
$ dd if=/dev/urandom of=certificateOfIncorporation.pdf bs=1M count=30
```

La API acepta los 30 MB y confirma el tamaño. Sin validación de tamaño ni rate-limiting, repetir la subida <mark style="background: #FF5582A6;">llena el disco del servidor</mark>. Y tampoco valida la extensión:

```shell-session
$ dd if=/dev/urandom of=reverse-shell.exe bs=1M count=10
```

También pasa. Los ficheros se guardan en `wwwroot/SupplierCompaniesCertificatesOfIncorporations`.

## El default de la plataforma que lo convierte en otra cosa

La API es ASP.NET Core, donde **los ficheros estáticos de `wwwroot` se sirven públicamente por defecto**. El `.exe` recién subido se descarga sin autenticación:

```shell-session
$ curl -O http://TARGET/SupplierCompaniesCertificatesOfIncorporations/reverse-shell.exe
```

Dos consecuencias, y la segunda es la que sube la severidad:

- **Lectura de ficheros ajenos**: enumerando nombres se accede a los certificados de otros suppliers — documentos legales con datos de la empresa.
- **Alojamiento de malware en el dominio del cliente**: <mark style="background: #8000E1A6;">un binario servido desde el dominio legítimo pasa filtros de reputación</mark>. Es el uso que un atacante real le daría, y encadena con ingeniería social o con [[08 - LFI + File Upload a RCE|RCE por upload]] si el fichero acaba en una ruta ejecutable.

Ese patrón de "directorio público por defecto" no es exclusivo de ASP.NET: `express.static`, `autoindex on` en nginx, un bucket S3 con lectura anónima y los *volumes* montados en contenedores producen exactamente lo mismo.

# El catálogo de operaciones caras (2026)

Esto es lo que hay que buscar en una API moderna, ordenado por coste real:

| Operación | Por qué cuesta | Qué probar |
| - | - | - |
| **Endpoints que llaman a un LLM** | Se paga **por token**, y el prompt lo controlas tú | Entrada larga, `max_tokens` alto, contexto inflado. <mark style="background: #FF5582A6;">El vector más caro de 2026</mark> |
| SMS / email / push | Coste por envío + reputación del dominio | Reenvío de OTP en bucle, invitaciones masivas |
| Generación de PDF / informes | CPU y memoria por petición | Rango de fechas enorme, export completo |
| Transformación de imagen o vídeo | CPU, memoria, almacenamiento | Imagen de dimensiones absurdas (*pixel flood*) |
| APIs de terceros de pago | Geocoding, KYC, enriquecimiento, antifraude | Un endpoint que consulta por cada ítem de una lista que tú envías |
| Funciones serverless | Se paga por invocación y por GB-segundo | Volumen + tiempo de ejecución largo |
| Egress de datos | Se paga por GB salido | Descargas repetidas de objetos grandes |

Y los vectores de **amplificación de entrada**, donde pocos bytes generan mucho trabajo:

- **Paginación sin tope**: `?limit=1000000`, `?per_page=99999`. Prueba también valores **negativos**, `0` y cadenas: muchas APIs capan a 100 pero no validan el tipo, y un `-1` se convierte en "sin límite" en la consulta SQL.
- **Descompresión**: subir un `.zip`/`.gz` que se expande a gigabytes (*zip bomb*), o mandar el cuerpo con `Content-Encoding: gzip` si el servidor lo descomprime antes de medir el tamaño.
- **Expansión de entidades XML** ([[14 - Introducción a XXE|billion laughs]]) y **expansión de JSON** por anidamiento profundo.
- **[[00 - Introducción a ReDoS|ReDoS]]**: un patrón vulnerable en la validación de email o de nombre convierte 50 caracteres en segundos de CPU.
- **Consultas que fuerzan un escaneo completo**: filtros `LIKE '%a%'`, ordenaciones por columnas sin índice, agregados sobre todo el histórico.
- **Amplificación por batching**: [[07 - Abuso de coste - aliasing, batching y DoS|alias en GraphQL]] y endpoints `/batch` en REST.

> [!danger]+ Cómo se prueba esto sin provocar una incidencia
> Un DoS real es destructivo y casi siempre **fuera de alcance**. La prueba correcta demuestra **la ausencia del control**, no la caída:
>
> 1. **Una sola petición** que el control debería haber rechazado: un fichero de 30 MB aceptado, un `?limit=1000000` servido, un `.exe` guardado. Eso ya es el hallazgo.
> 2. **La curva**: tiempo de respuesta con límite 10, 100, 1.000 y 10.000. Cuatro peticiones y una tabla prueban el crecimiento.
> 3. **El coste unitario** medido, no el total: "cada petición genera un SMS de 0,04 €, y no hay límite" es más potente que mandar 10.000 SMS.
> 4. <mark style="background: #FF5582A6;">Nunca en producción sin autorización por escrito</mark>, y nunca contra endpoints que gastan dinero del cliente sin avisarle primero.

# El eslabón de la subida de ficheros

Como este caso lo mezcla todo, conviene separar qué se valida y para qué:

| Validación | Qué previene | Cómo se evade |
| - | - | - |
| Tamaño máximo | Agotamiento de disco | Muchas subidas pequeñas si no hay cuota |
| Extensión (allowlist) | Ejecución y hosting | Doble extensión, mayúsculas, bytes nulos, extensiones alternativas |
| **Magic bytes** del contenido | Fichero disfrazado | Polyglots (un PDF que también es un ZIP válido) |
| `Content-Type` declarado | Nada: lo pone el cliente | Se cambia y ya |
| Antivirus (`ClamAV`) | Malware conocido | Payload a medida |
| Almacenamiento **fuera** del webroot | Acceso directo y ejecución | — |
| Nombre generado por el servidor | Enumeración y traversal | — |

<mark style="background: #FFB8EBA6;">Las dos últimas filas son las que de verdad arreglan el problema</mark>; las demás son filtros. El tratamiento completo del vector está en [[00 - Introducción a los File Upload Attacks|File Upload]].

# Prevención

- **Límites explícitos**: tamaño de cuerpo y de fichero, timeout de ejecución, profundidad de JSON, número de elementos por array, y **tope duro de paginación** (validando tipo y signo).
- **Cuotas por usuario y por tenant**, no solo rate-limit por IP: el abuso viene de cuentas, y crear cuentas suele ser gratis.
- **Rate-limit específico y más estricto** en las operaciones caras de la tabla de arriba, y **presupuesto con alerta** en los servicios de pago (incluido el gasto en LLM).
- **Validar contenido** por magic bytes, almacenar **fuera del webroot** con nombre generado por el servidor y servirlo a través de un endpoint que autoriza.
- **Monitorizar el gasto**, no solo la disponibilidad: el *denial-of-wallet* no dispara ninguna alerta de latencia.

Siguiente: [[05 - Broken Function Level Authorization (API5)|BFLA]].

## Fuentes

- OWASP — [API4:2023 Unrestricted Resource Consumption](https://owasp.org/API-Security/editions/2023/en/0xa4-unrestricted-resource-consumption/) (lista de recursos a acotar, incluido el gasto en servicios de terceros)
- MITRE — [CWE-400](https://cwe.mitre.org/data/definitions/400.html) · [CWE-409](https://cwe.mitre.org/data/definitions/409.html) (bombas de descompresión)
- Microsoft — [Static files in ASP.NET Core](https://learn.microsoft.com/aspnet/core/fundamentals/static-files) (`wwwroot` servido por defecto)
- OWASP — [File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)
- HTB Academy — *API Attacks* (borrador de partida, 2024)
