---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
Descripción: "Tras resolver cientos o miles de hosts vivos, capturar su pantalla permite triarlos de un vistazo: paneles, logins, errores y apps olvidadas saltan a la vista"
Fecha de actualización: 2026-12-03
Nota previa: "[[31 - Bypass de 403 y 401]]"
Nota siguiente: "[[33 - Scope, programa y gestión de datos de recon]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---
---

En un programa con *scope* amplio, el pipeline de [[05 - Enumeración de subdominios|subdominios]] + [[06 - Fuerza bruta de subdominios|`httpx`]] escupe **cientos o miles** de hosts vivos. Visitarlos uno a uno es imposible. <mark style="background: #ADCCFFA6;">El recon visual captura una pantalla de cada host para triarlos de un vistazo</mark>: en una galería, los paneles de administración, logins, páginas de error, instalaciones por defecto y apps olvidadas <mark style="background: #FFB86CA6;">saltan a la vista en minutos</mark> en lugar de en días.

Es una técnica central en bug bounty que el material clásico de HTB no cubre, y aparece explícitamente en las metodologías senior (TBHM de Jason Haddix la lista como paso de recon).

# Por qué el ojo gana aquí

Un `httpx` te da código, título y tecnología en texto, pero <mark style="background: #8000E1A6;">una captura comunica en un segundo lo que una fila de texto no</mark>: que ese `200 OK` es en realidad un phpMyAdmin, un Jenkins sin auth, un Grafana, un panel de router, un "Index of /", o un *staging* con banner de debug. La vista humana detecta el patrón "esto pinta mal" mucho más rápido que cualquier regla.

# Herramientas

| Herramienta | Notas |
| - | - |
| <mark style="background: #ADCCFFA6;">`gowitness`</mark> (SensePost) | Go + Chrome headless, **mantenida**, con base de datos y **UI de informe** para navegar la galería. La opción por defecto hoy |
| `httpx -screenshot` (ProjectDiscovery) | Integra la captura en el propio pipeline de sondeo — ideal para no añadir una etapa aparte |
| `EyeWitness` (RedSiege) | Python, activa, **categoriza** las capturas y agrupa por tipo |
| `aquatone` | Clásico, pero **archivado/sin mantenimiento** — evítalo salvo legacy |

```shell-session
# En el propio pipeline (lo más cómodo)
$ subfinder -d target.com -silent | dnsx -silent | httpx -silent -screenshot -o shots/

# Con gowitness (galería navegable; sintaxis de la serie v3)
$ gowitness scan file -f hosts.txt --write-db
$ gowitness report server            # abre la galería en el navegador
```

# Qué buscar en la galería

<mark style="background: #FF5582A6;">Lo que delata un objetivo jugoso</mark>:

- **Instalaciones por defecto**: página de bienvenida de Apache/Nginx/IIS/Tomcat, phpMyAdmin, Jenkins, GitLab, Grafana, Kibana, Jupyter, consolas cloud.
- **Paneles de login** no vinculados desde la web principal (admin, VPN, dispositivos).
- **Banners de `dev`/`test`/`staging`** y entornos con menos controles.
- **Errores verbosos** (stack traces, páginas de framework en modo debug).
- **`directory listing`** ("Index of /").
- **UIs viejas**: un diseño anticuado suele significar software sin parchear → [[09 - Fingerprinting web|fingerprint]] + `CVE`.

# Trucos senior

- **Captura también rutas, no solo raíces**: alimenta a la herramienta los *vhosts* y las rutas interesantes del content discovery (`/admin`, `/api`, `/old`), no únicamente el `/` de cada host.
- **Dedupe por similitud**: miles de hosts comparten la misma página (hosting, *parking*, misma plantilla). `gowitness`/`EyeWitness` agrupan capturas parecidas; combínalo con el [[09 - Fingerprinting web|clustering por título y por hash de favicon]] (`httpx -title -favicon`) para colapsar lo idéntico y quedarte con lo singular.
- **Vhost correcto**: para capturar un *virtual host* sin DNS, pásale el `Host` adecuado o mapéalo en `/etc/hosts` ([[08 - Virtual Hosts]]); si no, capturas el vhost por defecto.
- **Re-captura periódica**: en recon continuo, volver a fotografiar la superficie delata **apps nuevas** aparecidas entre pasadas ([[33 - Scope, programa y gestión de datos de recon]]).

> [!warning]+ Coste y OPSEC
> Cada captura es una **carga completa de página** en Chrome headless: consume CPU/RAM y es lenta a gran escala —ajusta la concurrencia (`-threads`)—. Una visita suelta es tráfico de navegador normal (señal baja), pero fotografiar miles de hosts en ráfaga sí es un patrón detectable; espácialo si el *engagement* exige discreción. Y recuerda: solo hosts **dentro de scope** ([[33 - Scope, programa y gestión de datos de recon]]).

> [!info]+ Fuentes
> - [gowitness](https://github.com/sensepost/gowitness) · [httpx (`-screenshot`)](https://github.com/projectdiscovery/httpx) · [EyeWitness](https://github.com/RedSiege/EyeWitness)

El recon visual es un ejemplo de por qué, a esta escala, hace falta **gestionar** el flujo de datos: scope, organización de la salida y detección de lo que cambia. Eso es [[33 - Scope, programa y gestión de datos de recon]].
