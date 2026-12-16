---
tags:
  - Web/Red-Team
  - Splunk
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Dos puertos, dos superficies de autenticación, y el dato que nadie explota: Splunk sabe exactamente qué ve y qué no ve el equipo azul"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Arsenal de herramientas para Jenkins]]"
Nota siguiente: "[[01 - Ataques a Splunk]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Splunk es una plataforma de analítica de logs, usada casi siempre como SIEM</mark>. Custodia los registros de toda la organización y <mark style="background: #FFB86CA6;">suele correr como `root` en Linux o `SYSTEM` en Windows</mark>, porque necesita leer logs de cualquier origen. Habitual en interno, raro en externo.

El foco no son sus CVEs —aunque las hay, y recientes— sino la **autenticación débil o ausente** y el abuso de funcionalidad documentada.

# Lo que de verdad contiene, y que casi nadie usa

Antes de pensar en el RCE conviene entender qué es Splunk desde el punto de vista de un operador: <mark style="background: #FF5582A6;">es la respuesta a la pregunta "¿qué ve el equipo azul?"</mark>.

Con acceso de lectura a Splunk se puede consultar:

| Consulta | Qué revela |
| - | - |
| `\| rest /services/data/inputs/...` | **Qué orígenes de datos están configurados**: qué hosts envían logs y cuáles no |
| `index=*` y `\| metadata type=sourcetypes` | Qué tipos de evento se recogen de verdad |
| `\| rest /services/saved/searches` | <mark style="background: #8000E1A6;">Las alertas y búsquedas guardadas: las reglas de detección, literalmente</mark> |
| `index=_internal` | La actividad del propio Splunk, incluidas búsquedas de los analistas |
| `index=wineventlog EventCode=4688` | Si se recoge creación de procesos, que es lo que delata una web shell |

Esto no es anecdótico: <mark style="background: #FFB8EBA6;">leer `saved/searches` es leer el catálogo de detecciones de la organización</mark>, con sus consultas exactas y sus umbrales. En un ejercicio de red team declarado, es el hallazgo más instructivo que se puede entregar — y en uno sigiloso, es el mapa de dónde no pisar.

Además contiene lo evidente: logs con credenciales en líneas de comandos, tokens en cabeceras registradas, correos, nombres de usuario y la topología completa de la red deducible de los orígenes de datos.

# Fingerprinting

```shell-session
$ nmap -sV -p 8000,8089,8191,9997 10.129.201.50
8000/tcp  open  ssl/http  Splunkd httpd        # interfaz web
8089/tcp  open  ssl/http  Splunkd httpd        # gestión / API REST
8191/tcp  open  http                           # KV Store (MongoDB interno)
9997/tcp  open  ?                              # recepción de datos de forwarders
```

| Puerto | Superficie |
| - | - |
| **8000** | La interfaz web. Donde está el login y la mayoría de los vectores |
| **8089** | <mark style="background: #FF5582A6;">La API REST de gestión: una superficie de autenticación **independiente**</mark> |
| 8191 | KV Store (MongoDB embebido) |
| 9997 | Recepción de datos de *forwarders*; sin autenticación salvo que se configure |

> [!important]+
> El **8089 es la superficie que se olvida**. Es la API de gestión completa, con autenticación propia, y responde aunque la interfaz web esté detrás de un SSO o restringida por IP. Vale la pena probarla por separado:
>
> ```shell-session
> $ curl -sk -u admin:changeme https://10.129.201.50:8089/services/server/info | head -30
> $ curl -sk https://10.129.201.50:8089/services/server/info        # sin credenciales
> ```
>
> <mark style="background: #8000E1A6;">`/services/server/info` devuelve versión, sistema operativo, nombre del host, licencia y rol del servidor</mark> — exactamente lo que necesitas para decidir el resto. Y el campo del tipo de licencia es el que te dice si estás ante el caso siguiente.

# El agujero clásico: la licencia Free

> [!important]+ La prueba que se convierte en barra libre
> <mark style="background: #FF5582A6;">Splunk Enterprise en modo de prueba pasa automáticamente a la licencia **Free** al expirar, y la Free **no incluye autenticación**</mark>: no hay usuarios, no hay roles, cualquiera que llegue al 8000 entra como administrador.
>
> Un administrador que probó Splunk hace dos años y lo olvidó deja exactamente eso en la red. Es, junto con las credenciales por defecto, la vía de entrada más común, y por eso un Splunk que aparece en el informe de [[01 - Descubrimiento y enumeración de aplicaciones|EyeWitness]] merece una visita inmediata y no un escaneo.

Para las instancias con autenticación: `admin:changeme` en versiones antiguas (aparecía incluso en la propia página de login), y en las modernas la contraseña se fija al instalar — lo que en la práctica significa `Password123`, `Welcome1`, `Splunk123` o el nombre de la empresa.

# Los ficheros que importan

Si consigues lectura de ficheros —por un [[00 - Introducción a File Inclusion|LFI]], por un CVE o tras el acceso—, estos tres son el objetivo:

| Fichero | Contenido |
| - | - |
| `$SPLUNK_HOME/etc/passwd` | <mark style="background: #FFB86CA6;">La base de usuarios **de Splunk**</mark>, con hashes. No confundir con `/etc/passwd` del sistema |
| `$SPLUNK_HOME/etc/auth/splunk.secret` | La clave con la que Splunk cifra las contraseñas de sus configuraciones |
| `$SPLUNK_HOME/etc/system/local/*.conf` y `apps/*/local/*.conf` | Credenciales de integraciones, cifradas con `splunk.secret` |

El patrón es el mismo que en [[01 - Ataques a Jenkins|Jenkins]]: <mark style="background: #ADCCFFA6;">la clave y lo que cifra viven en la misma máquina</mark>, porque el servicio tiene que poder usar los secretos sin intervención. Con `splunk.secret` y los `.conf`, las credenciales se descifran offline.

# Versión → CVE

| CVE | Afectadas | Qué da |
| - | - | - |
| **CVE-2024-36991** | Splunk Enterprise **en Windows** < 9.2.2, 9.1.5, 9.0.10 | <mark style="background: #FF5582A6;">Path traversal **sin autenticar** en `/modules/messaging/`</mark> → lectura de ficheros |
| **CVE-2023-46214** | < 9.0.7, 9.1.2 | RCE por XSLT inseguro |
| **CVE-2022-43571** | Varias | RCE autenticada |

CVE-2024-36991 merece atención: es **solo Windows** (el tratamiento de separadores de ruta es lo que lo hace explotable ahí y no en Linux), no requiere autenticación, basta con que la interfaz web esté habilitada, y hay prueba de concepto pública. <mark style="background: #8000E1A6;">Combinado con los tres ficheros de arriba, convierte una lectura de ficheros en el almacén de credenciales completo</mark>.

El vector más durable, sin embargo, no depende de ninguna versión: es el abuso de los *scripted inputs* y las aplicaciones personalizadas, que son funcionalidad documentada y existen en todas las versiones ([[01 - Ataques a Splunk]]).

> [!info]+ Fuentes
> - [Splunk — Ports that Splunk Enterprise uses](https://docs.splunk.com/Documentation/Splunk/latest/InheritedDeployment/Ports) (8000, 8089, 8191, 9997) · [REST API Reference](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTprolog) y el endpoint [`server/info`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTsystem) · [Securing Splunk Enterprise — user authentication](https://docs.splunk.com/Documentation/Splunk/latest/Security/Aboutusercredentials) · [About Splunk Free](https://docs.splunk.com/Documentation/Splunk/latest/Admin/MoreaboutSplunkFree) (la licencia Free no admite autenticación de usuarios).
> - CVE-2024-36991: [aviso oficial SVD-2024-0711](https://advisory.splunk.com/advisories/SVD-2024-0711) (versiones afectadas y condición de Splunk Web habilitado) y [NVD](https://nvd.nist.gov/vuln/detail/CVE-2024-36991).
> - [Splunk — `splunk.secret` y cifrado de contraseñas](https://docs.splunk.com/Documentation/Splunk/latest/Security/Secureyouradminaccount).
> - Consultado 2026-12-14.
