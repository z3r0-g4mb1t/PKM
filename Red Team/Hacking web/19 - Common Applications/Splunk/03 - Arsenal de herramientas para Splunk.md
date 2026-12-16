---
tags:
  - Web/Red-Team
  - Splunk
  - Pentesting/Enumeracion
  - Tipo/Arsenal
Descripción: "La API de gestión del 8089 como herramienta principal, qué cubren los módulos y plantillas, y el descifrado offline de splunk.secret"
Fecha de actualización: 2026-12-14
Nota previa: "[[02 - Detección y evasión en Splunk]]"
Nota siguiente: "[[PRTG Network Monitor]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Igual que en [[03 - Arsenal de herramientas para Jenkins|Jenkins]], <mark style="background: #ADCCFFA6;">la herramienta principal es `curl` contra la API de gestión</mark>. Splunk documenta cientos de endpoints REST en el 8089, y preguntar es siempre mejor que adivinar.

# Fase 1: identificar sin autenticarse

```shell-session
$ nmap -sV -p 8000,8089,8191,9997 10.129.201.50

# Versión, SO, nombre de host y tipo de licencia, en una petición
$ curl -sk https://10.129.201.50:8089/services/server/info | grep -oE '<s:key name="[a-zA-Z_]+">[^<]*' | head -25

# ¿Responde la web sin login? Señal de licencia Free
$ curl -sk -o /dev/null -w '%{http_code}\n' https://10.129.201.50:8000/en-US/app/launcher/home
```

<mark style="background: #FFB8EBA6;">Un 200 en `/en-US/app/launcher/home` sin cookie de sesión es el hallazgo</mark>: significa instancia sin autenticación, y ahí termina la fase de acceso. Un 303 hacia `/account/login` significa que hay autenticación y toca la fase 2.

# Fase 2: credenciales y CVEs

```shell-session
$ nuclei -u https://10.129.201.50:8000 -tags splunk -severity high,critical -sresp -srd ./ev
$ nuclei -u https://10.129.201.50:8000 -id CVE-2024-36991 -v
```

| Herramienta | Qué cubre | Límite |
| - | - | - |
| `nuclei -tags splunk` | Versión, endpoints expuestos, CVEs conocidas | No comprueba la licencia ni los permisos efectivos |
| `auxiliary/scanner/http/splunk_web_login` (msf) | Credenciales contra la interfaz web | Solo el 8000 |
| `curl -u` contra el 8089 | <mark style="background: #FFB86CA6;">Credenciales contra la **API**, que es otra puerta</mark> | Manual |
| `hydra https-post-form` | Fuerza bruta del formulario web | Hay que construir el formulario |

> [!important]+
> Probar las credenciales **contra los dos puertos**. El 8089 autentica con Basic auth, lo que lo hace trivial de probar con `curl -u`, y hay instalaciones donde la interfaz web está detrás de un SSO o restringida por IP mientras la API sigue aceptando la cuenta local de administrador.
>
> ```shell-session
> $ curl -sk -u 'admin:changeme' https://10.129.201.50:8089/services/authentication/current-context | grep -i username
> ```
>
> <mark style="background: #8000E1A6;">`current-context` es el `whoAmI` de Splunk</mark>: devuelve el usuario con el que te ve el servidor y sus roles. Es la comprobación correcta tras cualquier credencial, antes de intentar nada más.

# Fase 3: enumeración con acceso

La API es la herramienta; estas son las consultas que importan:

```shell-session
$ S=https://10.129.201.50:8089 ; A='-sk -u admin:PASS'
$ curl $A $S/services/authentication/users                 # usuarios y roles
$ curl $A $S/services/authorization/roles                  # capacidades por rol
$ curl $A $S/services/apps/local                           # aplicaciones instaladas
$ curl $A $S/services/data/inputs/monitor                  # qué logs se recogen
$ curl $A $S/services/saved/searches                       # reglas de detección
$ curl $A $S/services/licenser/groups                      # tipo de licencia
$ curl $A $S/services/deployment/server/clients            # forwarders gestionados
$ curl $A $S/services/server/settings                      # rutas, incl. SPLUNK_HOME
```

Añadir `?output_mode=json&count=0` a cualquiera de ellas devuelve JSON completo sin paginar, que es lo que se quiere para procesarlo con `jq`.

<mark style="background: #FF5582A6;">`authorization/roles` es la que decide si hay RCE</mark>: devuelve las capacidades de cada rol, y las que importan son `admin_all_objects`, `edit_scripted` (crear *scripted inputs*), `install_apps` y `edit_input_defaults`. Sin ellas, el vector de la aplicación personalizada no existe por mucho que tengas una sesión válida.

Lo mismo desde la barra de búsqueda, con `| rest` y sin tocar el 8089: ver [[01 - Ataques a Splunk]].

# Fase 4: credenciales almacenadas

```shell-session
$ curl $A "$S/services/storage/passwords?output_mode=json&count=0" | jq '.entry[] | {name:.name, realm:.content.realm, user:.content.username}'
```

El endpoint `storage/passwords` lista las credenciales guardadas y, con los permisos adecuados, **devuelve `clear_password`** — Splunk las descifra por ti, igual que hace Jenkins. Si solo tienes los ficheros, el descifrado offline necesita `splunk.secret` y los `.conf`, y hay utilidades públicas para ello (`splunksecrets` es la más usada).

| Herramienta | Para qué |
| - | - |
| [`splunksecrets`](https://github.com/HurricaneLabs/splunksecrets) | Cifrar y descifrar valores con `splunk.secret` |
| `jq` | Procesar la salida JSON de la API, que es voluminosa |
| `trufflehog` | Secretos en los propios logs indexados |

> [!important]+
> <mark style="background: #FFB86CA6;">El contenido indexado es un objetivo en sí mismo, y suele valer más que el RCE</mark>. Los logs de una organización contienen credenciales en líneas de comando (`sqlcmd -P`, `net use`), tokens en URLs registradas por los proxies, cabeceras `Authorization` en logs de aplicación, y correos completos si hay integración con el gateway.
>
> ```text
> index=* "password=" OR "pwd=" OR "Authorization: Bearer" | head 100
> index=* sourcetype=*powershell* | search "ConvertTo-SecureString" OR "-AsPlainText"
> ```
>
> Es lectura, no escritura: no modifica nada, no instala nada y no lanza ningún proceso. En términos de relación impacto/riesgo es la mejor acción disponible en Splunk, y la que más veces ha dado un hallazgo crítico sin tocar el sistema.

# Qué no está en la lista

> [!info]+
> **Escáneres de vulnerabilidades genéricos** como fuente de verdad: identifican la versión y poco más. Lo que decide en Splunk —el tipo de licencia, las capacidades del rol, el contenido indexado— no lo mira ninguno.
>
> **Exploits de CVE sin comprobar la plataforma**: CVE-2024-36991 es **solo Windows**. Lanzarlo contra un Splunk en Linux es tiempo perdido, y `server/info` ya te había dicho el sistema operativo en la fase 1.

Siguiente herramienta de monitorización: [[PRTG Network Monitor]].

> [!info]+ Fuentes
> - [Splunk — REST API Reference](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTprolog) y los endpoints [`server/info`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTsystem), [`authentication/current-context`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTaccess), [`authorization/roles`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTaccess) y [`storage/passwords`](https://docs.splunk.com/Documentation/Splunk/latest/RESTREF/RESTaccess) · [Capabilities por rol](https://docs.splunk.com/Documentation/Splunk/latest/Security/Rolesandcapabilities).
> - [Splunk — `splunk.secret`](https://docs.splunk.com/Documentation/Splunk/latest/Security/Secureyouradminaccount) y [`splunksecrets`](https://github.com/HurricaneLabs/splunksecrets) para el descifrado offline.
> - [nuclei](https://github.com/projectdiscovery/nuclei) · CVE-2024-36991: [SVD-2024-0711](https://advisory.splunk.com/advisories/SVD-2024-0711) (solo Windows).
> - Consultado 2026-12-14.
