---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Authentication
Descripción: "Antes de forzar nada, prueba lo obvio. Muchísimas aplicaciones y dispositivos se instalan con credenciales por defecto que nunca se cambian, dando acceso autenticado sin esfuerzo"
Fecha de actualización: 2026-12-17
Nota previa: "[[05 - Bypass de protecciones anti-fuerza-bruta]]"
Nota siguiente: "[[07 - Reset de contraseña vulnerable]]"
Area: "[[Authentication.base|Authentication]]"
---

Antes de forzar nada, prueba lo obvio. <mark style="background: #ADCCFFA6;">Muchísimas aplicaciones y dispositivos se instalan con credenciales por defecto que nunca se cambian</mark>, dando acceso autenticado sin esfuerzo. OWASP lo lista como paso obligado del [Testing for Default Credentials](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/04-Authentication_Testing/02-Testing_for_Default_Credentials). Es *low-hanging fruit*, pero sigue siendo de los hallazgos más rentables, sobre todo en superficies internas y paneles olvidados.

# Dónde viven las credenciales por defecto

<mark style="background: #FFB8EBA6;">No es solo `admin:admin` en un router.</mark> En 2026 el problema se concentra en:

- **Paneles de administración** de CMS y frameworks (Tomcat `tomcat:tomcat`, Jenkins, Grafana `admin:admin`, BookStack `admin@admin.com:password`).
- **Dispositivos de red e IoT** — routers, cámaras, DVR, impresoras, ICS/SCADA.
- **Bases de datos y servicios** — `root` sin contraseña en MySQL/Mongo expuestos, `postgres:postgres`, Redis sin auth.
- **Infra y CI/CD** — consolas de Kubernetes, paneles de despliegue, entornos de staging clonados de producción. Los valores concretos por producto, con su contexto, en el catálogo de aplicaciones: [[01 - Observabilidad - Grafana, Kibana, Zabbix y Nagios|observabilidad]] (`Admin:zabbix`, `nagiosadmin:PASSW0RD`), [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos|cadena de suministro]] (`admin:Harbor12345`, `admin:admin123`) y [[02 - Paneles de base de datos y almacenamiento de objetos|paneles de datos]] (`minioadmin:minioadmin`).

# Fingerprinting primero: el paso que decide el resultado

Tirar `default-passwords.txt` contra un panel es la forma lenta y ruidosa de hacer esto. <mark style="background: #ADCCFFA6;">La forma rápida es identificar el producto y su versión exactos, y buscar **sus** credenciales en su propia documentación</mark>, que es donde están publicadas.

Las señales, por fiabilidad:

| Señal | Cómo se obtiene |
| - | - |
| **Hash del favicon** | <mark style="background: #FFB86CA6;">La huella más fiable y la menos conocida</mark>: identifica el producto aunque se hayan quitado banners y títulos |
| Título y cuerpo del login | `httpx -title -tech-detect` en una pasada |
| Cabeceras | `Server`, `X-Powered-By`, `X-Generator`, cookies con nombre de producto (`JSESSIONID`, `grafana_session`) |
| Rutas y recursos | `/static/js/vendor.<hash>.js`, `/wp-content/`, `/_next/` |

```shell-session
# Huella por favicon: el mismo hash que indexa Shodan en http.favicon.hash
$ curl -s https://target.htb/favicon.ico | base64 -w0 | python3 -c \
    "import mmh3,sys;print(mmh3.hash(sys.stdin.read()))"

# O directamente, que además detecta la tecnología
$ httpx -u https://target.htb -favicon -title -tech-detect -status-code
```

Con el producto identificado, la consulta es dirigida: la documentación de instalación de prácticamente todos estos productos publica la credencial inicial, porque hace falta para el primer arranque. <mark style="background: #8000E1A6;">No es un secreto filtrado: es un dato público que el operador debía haber cambiado</mark>, y eso es justo lo que lo hace reportable.

## El matiz que convierte el hallazgo en crítico o en nada

Encontrar `admin:admin` no es automáticamente un hallazgo grave. Lo que determina la severidad:

- **Qué hace la cuenta.** Un Grafana de solo lectura es *medium*; un Jenkins con el *Script Console* es <mark style="background: #FF5582A6;">ejecución remota de código inmediata</mark>, porque la consola de Groovy ejecuta en el controlador. Lo mismo con el *manager* de Tomcat: con `manager-script` se despliega un `.war`, y eso es una shell.
- **Si estaba expuesto a internet** o solo en la red interna.
- **Si la credencial da acceso a credenciales.** Un panel de CI/CD o un Vault mal configurado no es un acceso: es una llave al resto.

> [!danger]+ El límite que no se cruza
> Entrar con una credencial por defecto es acceso autorizado solo si el alcance lo cubre. <mark style="background: #FF5582A6;">Una vez dentro, verificar el nivel de privilegio **no** significa usarlo</mark>: leer el nombre del usuario conectado y la versión demuestra el acceso; desplegar un `.war` en el Tomcat de producción o ejecutar Groovy en el Jenkins del cliente es un cambio en un sistema vivo, no una prueba. En bug bounty, el límite habitual es demostrar el login y parar; pasar de ahí convierte un informe pagado en un incidente.

# Cómo obtenerlas

| Recurso | Qué ofrece |
| - | - |
| [CIRT.net](https://www.cirt.net/passwords) | Base histórica de credenciales por defecto por fabricante |
| [SecLists Default-Credentials](https://github.com/danielmiessler/SecLists/tree/master/Passwords/Default-Credentials) | `default-passwords.txt` para fuzzing |
| [SCADAPASS](https://github.com/scadastrangelove/SCADAPASS) | Credenciales por defecto de equipos industriales |
| Búsqueda dirigida | `"<producto> default credentials"` → la doc de instalación suele revelarlas |

<mark style="background: #FFB86CA6;">Identifica primero el producto y versión</mark> (fingerprinting, banners, favicon hash) y busca **sus** credenciales concretas, en vez de tirar una lista genérica. Un favicon o un `Server:` header te dicen qué buscar en la doc oficial.

# Automatización

Probar credenciales por defecto a escala es trabajo de herramienta:

```shell-session
$ nuclei -u https://target -t http/default-logins/        # plantillas de login por defecto
$ changeme -t http://target                                # escáner dedicado a default creds
```

- <mark style="background: #FFB86CA6;">`nuclei`</mark> tiene una categoría entera de plantillas `default-logins` que prueban las credenciales conocidas de cada producto que detecta.
- `changeme` y `default-http-login-hunter` automatizan el mismo chequeo contra paneles HTTP.
- En bug bounty, **Shodan/Censys** localizan paneles expuestos a internet (`http.title:"Login"`, `product:"..."`) sobre los que probar el default.

> [!warning]+ El "cambiaron la contraseña pero no el usuario"
> Aunque cambien la contraseña por defecto, conservar el **usuario** por defecto (`admin`, `root`, `sa`) ya estrecha el ataque a la mitad: te ahorras la [[01 - Enumeración de usuarios|enumeración]] y atacas solo la contraseña. Reportar el usuario por defecto retenido es válido como debilidad de *defense-in-depth*.

> [!info]+ Fuentes
> - [OWASP WSTG — Testing for Default Credentials](https://owasp.org/www-project-web-security-testing-guide/latest/4-Web_Application_Security_Testing/04-Authentication_Testing/02-Testing_for_Default_Credentials)
> - [httpx](https://github.com/projectdiscovery/httpx) para la huella por favicon y `-tech-detect` · [Shodan — `http.favicon.hash`](https://www.shodan.io/search/filters)
> - [nuclei (ProjectDiscovery)](https://github.com/projectdiscovery/nuclei) · [changeme](https://github.com/ztgrace/changeme) · [SCADAPASS](https://github.com/scadastrangelove/SCADAPASS)
