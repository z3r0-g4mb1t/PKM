---
tags:
  - Web/Red-Team
  - Common-Applications
  - Pentesting/Explotacion
Descripción: "phpMyAdmin, Adminer, Metabase y MinIO: aplicaciones cuyo propósito es dar acceso a los datos, y qué queda cuando el acceso ya es legítimo"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Observabilidad - Grafana, Kibana, Zabbix y Nagios]]"
Nota siguiente: "[[03 - Servidores de aplicaciones Java legacy]]"
Area: "[[Common Applications.base|Common Applications]]"
---

Esta familia tiene una característica que la distingue de todas las demás: <mark style="background: #FFB86CA6;">su funcionalidad legítima **ya es** lo que un atacante quiere</mark>. No hay que escalar ni abusar de nada. Entrar en un phpMyAdmin es tener la base de datos; entrar en un MinIO es tener los objetos. Toda la dificultad está en el acceso, y ninguna en el impacto.

Eso cambia la metodología: aquí no se buscan CVEs primero, se buscan credenciales.

# phpMyAdmin

<mark style="background: #ADCCFFA6;">Interfaz web en PHP para administrar MySQL y MariaDB</mark>. Omnipresente en hosting compartido y en servidores heredados.

```shell-session
# Fingerprint y versión
$ curl -s http://target/phpmyadmin/ | grep -oE 'PMA_VERSION[^;]*'
$ curl -s http://target/phpmyadmin/README | head -5
$ curl -s http://target/phpmyadmin/doc/html/index.html | grep -oE 'phpMyAdmin [0-9.]+ documentation'

# Rutas habituales
$ ffuf -u http://target/FUZZ -w <(printf 'phpmyadmin\npma\nPMA\nphpMyAdmin\ndb\ndbadmin\nmysql\nsqladmin\nphpmyadmin2\n') -mc 200,301,401
```

| Vía de entrada | Detalle |
| - | - |
| Credenciales reutilizadas | <mark style="background: #FF5582A6;">La contraseña de la BBDD está en el `wp-config.php` o el `.env` de la aplicación que corre al lado</mark> |
| `root` sin contraseña | Frecuente en instalaciones de desarrollo promovidas |
| **CVE-2018-12613** | LFI → RCE en 4.8.0–4.8.1 vía el parámetro `target` de `index.php` |
| Fuerza bruta | Sin bloqueo de serie; `AllowNoPassword` activo en algunas configuraciones |

Con acceso, lo que se hace **no** es necesariamente subir una web shell con `INTO OUTFILE`. Esa vía requiere `FILE` y que `secure_file_priv` lo permita, y en 2026 falla la mayoría de las veces. <mark style="background: #8000E1A6;">Lo que casi siempre funciona y casi siempre basta: leer la tabla de usuarios de la aplicación y volcar los hashes</mark>, y leer la configuración. Ver [[08 - PostgreSQL lectura y escritura de archivos|lectura y escritura de ficheros desde el motor]] para el detalle de qué permite cada uno.

# Adminer

<mark style="background: #ADCCFFA6;">Un único fichero PHP que administra MySQL, PostgreSQL, SQLite, MS SQL, Oracle y MongoDB</mark>. Por ser un solo fichero, se sube "temporalmente" para depurar algo y se queda ahí para siempre: `adminer.php`, `adminer-4.8.1.php`, `a.php`.

```shell-session
$ ffuf -u http://target/FUZZ -w <(printf 'adminer.php\nadminer\nadminer-4.8.1.php\nadmin.php\na.php\ndb.php\n') -mc 200
```

> [!warning]+
> Adminer tiene una propiedad que lo hace mucho más peligroso de lo que parece, y que su propia documentación recoge: <mark style="background: #FF5582A6;">permite conectarse a **cualquier** servidor de base de datos, no solo a `localhost`</mark>. El formulario de login acepta un host arbitrario.
>
> Eso lo convierte en dos cosas a la vez: un pivote hacia cualquier base de datos alcanzable desde ese servidor —incluidas las que no están expuestas a Internet— y un SSRF con elección de protocolo. Un Adminer sin autenticar en el perímetro es acceso de red a todo el segmento interno de bases de datos.
>
> El vector inverso también existe y se ha explotado en campañas reales: hacer que un Adminer legítimo se conecte a un **MySQL controlado por el atacante**, que responde con `LOCAL INFILE` para leer ficheros del servidor donde corre Adminer. Es la clase de ataque que ninguna lista de CVEs recoge porque no es un fallo de Adminer, es cómo funciona el protocolo de MySQL.

# Metabase

Herramienta de *business intelligence*: paneles y consultas sobre bases de datos conectadas. El mismo modelo que Grafana —<mark style="background: #FFB8EBA6;">guarda credenciales de los orígenes y consulta desde el servidor</mark>— con una diferencia que importa: Metabase permite escribir **SQL nativo** desde la interfaz, no solo consultas generadas.

```shell-session
# Versión y estado de la instalación, sin autenticar
$ curl -s http://metabase.inlanefreight.local:3000/api/session/properties | jq '{version:."version"."tag", setup:."has-user-setup"}'
```

**CVE-2023-38646** es el caso que conviene entender: durante la instalación inicial, Metabase expone un `setup-token` por API, y ese token permitía a un atacante **no autenticado** ejecutar código mediante una conexión a base de datos H2 manipulada. Afecta a las versiones anteriores a 0.46.6.1 (y sus equivalentes Enterprise). <mark style="background: #8000E1A6;">El patrón —un token de instalación que sigue siendo válido después de la instalación— aparece en muchas aplicaciones y merece comprobarse siempre</mark>: `has-user-setup` en `false` sobre una instancia en uso es por sí solo un hallazgo.

# MinIO

<mark style="background: #ADCCFFA6;">Almacenamiento de objetos compatible con la API de S3</mark>, autogestionado. Es el S3 de quien no usa AWS, y hereda todos sus problemas de configuración más algunos propios.

```shell-session
# Identificación: responde como S3 pero se delata en las cabeceras
$ curl -sI http://minio.inlanefreight.local:9000/ | grep -i server
Server: MinIO

# Listado anónimo de un bucket, si la política lo permite
$ curl -s "http://minio.inlanefreight.local:9000/<bucket>/?list-type=2" | head -40

# Con credenciales, el cliente oficial es lo práctico
$ mc alias set t http://minio:9000 "$AK" "$SK" && mc ls --recursive t/
```

| Vector | Detalle |
| - | - |
| Credenciales por defecto | <mark style="background: #FF5582A6;">`minioadmin:minioadmin`</mark>, las de la documentación de inicio rápido |
| Políticas de *bucket* abiertas | Lectura o escritura anónima, igual que en S3 |
| Consola en el puerto 9001 | Interfaz de administración, a menudo expuesta junto al 9000 |
| **CVE-2023-28432** | Divulgación de información en despliegues en clúster: filtra las credenciales raíz sin autenticar |

CVE-2023-28432 está en el catálogo de vulnerabilidades explotadas de CISA y merece el detalle: un `POST` a `/minio/bootstrap/v1/verify` en un despliegue **en clúster** (no en un nodo único) devuelve las variables de entorno del proceso, entre ellas `MINIO_ROOT_USER` y `MINIO_ROOT_PASSWORD`. <mark style="background: #FFB8EBA6;">La precondición del clúster es la que decide</mark>, y es la que los escáneres no comprueban: contra un MinIO de un solo nodo el endpoint no filtra nada, así que el hallazgo marcado por versión es un falso positivo con frecuencia.

# Telemetría y defensa

Lo que estas aplicaciones registran es, en general, poco y mal. phpMyAdmin no lleva registro propio; lo que queda son el log de acceso del servidor web y, del lado del motor, el *general query log* de MySQL si está activo —rara vez lo está, porque es caro. Adminer no registra nada. Metabase sí lleva un registro de consultas con su autor, que es lo que lo hace la más auditable de las cuatro. MinIO registra el acceso a objetos si se configura, y la consola deja rastro de los cambios de política.

> [!important]+ Para el informe
> 1. **Ninguna de estas aplicaciones debería ser alcanzable desde Internet.** Es la única medida que resuelve la familia entera.
> 2. **Buscar y eliminar los `adminer.php` olvidados.** Un barrido del *document root* por ficheros PHP sueltos es la comprobación más rentable que se le puede pedir a un cliente.
> 3. **Credenciales por defecto**: `minioadmin:minioadmin` y `root` sin contraseña.
> 4. **Separar la cuenta de la aplicación de la de administración**: la aplicación no necesita `FILE` ni `SUPER`, y sin esos privilegios la base de datos comprometida deja de ser el servidor comprometido.
> 5. **Revisar las políticas de los *buckets*** de MinIO como se revisarían las de S3.

Siguiente familia, la de más impacto por CVE: [[03 - Servidores de aplicaciones Java legacy|los servidores de aplicaciones Java]].

> [!info]+ Fuentes
> - [Adminer — documentación y seguridad](https://www.adminer.org/en/) (conexión a servidores arbitrarios desde el formulario de login) · [phpMyAdmin — Security](https://www.phpmyadmin.net/security/) y sus avisos, incluido [PMASA-2018-4 (CVE-2018-12613)](https://www.phpmyadmin.net/security/PMASA-2018-4/).
> - CVE-2023-38646: [aviso de Metabase](https://www.metabase.com/blog/security-advisory) y las versiones corregidas 0.46.6.1 y equivalentes · [Metabase API](https://www.metabase.com/docs/latest/api-documentation).
> - CVE-2023-28432: [aviso de MinIO](https://github.com/minio/minio/security/advisories/GHSA-6xvq-wc2c-3h3x) (la condición del despliegue en clúster) e inclusión en el [catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) · [MinIO — Security and access keys](https://min.io/docs/minio/linux/administration/identity-access-management.html).
> - [MySQL — `secure_file_priv`](https://dev.mysql.com/doc/refman/8.4/en/server-system-variables.html#sysvar_secure_file_priv) y [`LOCAL INFILE`](https://dev.mysql.com/doc/refman/8.4/en/load-data-local-security.html).
> - Consultado 2026-12-14.
