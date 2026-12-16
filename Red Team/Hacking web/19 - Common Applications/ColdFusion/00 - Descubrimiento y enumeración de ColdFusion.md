---
tags:
  - Web/Red-Team
  - ColdFusion
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Plataforma CFML heredada que sigue en entornos empresariales: puertos reales (con la errata del 8500 corregida) y cómo fijar la familia de versión"
Fecha de actualización: 2026-12-14
Nota previa: "[[01 - Vulnerabilidades web en thick clients]]"
Nota siguiente: "[[01 - Ataques a ColdFusion]]"
Area: "[[Common Applications.base|Common Applications]]"
---

<mark style="background: #ADCCFFA6;">Adobe ColdFusion es una plataforma de desarrollo web basada en Java</mark> (de 1995, hoy de Adobe) que usa el lenguaje **CFML** (`.cfm`, `.cfc`), con sintaxis de tags similar a HTML:

```html
<cfquery name="myQuery" datasource="myDataSource">
  SELECT * FROM myTable
</cfquery>
```

Es antiguo pero persiste en entornos empresariales y gubernamentales, y su historial de CVEs críticas (SQLi, XSS, path traversal, auth bypass, file upload) lo hace muy rentable.

# Puertos por defecto

| Puerto | Uso | Nota |
| - | - | - |
| 80 / 443 | HTTP / HTTPS a través de IIS o Apache | Cuando hay servidor web delante |
| **8500** | <mark style="background: #FF5582A6;">**Servidor web integrado (HTTP)**</mark> | El delator típico. Si está ocupado, toma el siguiente libre |
| 8300 | Servidor integrado en configuración *multiple instance* | Según el tipo de instalación |
| 5500 | `MONITORING_SERVER_PORT` — Server Monitor | Si está ocupado, toma uno aleatorio |
| 8009 / 8014 | `SHUTDOWN_PORT` y conector Tomcat (AJP) | ColdFusion moderno corre sobre Tomcat |
| 25 | SMTP saliente | Envío de correo desde la aplicación |

> [!warning]+ Errata frecuente
> El material de formación describe el **8500 como "comunicación por SSL"**. Es incorrecto y verificable contra la documentación de Adobe: <mark style="background: #8000E1A6;">el 8500 es el puerto del **servidor web integrado** y habla HTTP en claro</mark>, no HTTPS. Confundirlos lleva a intentar `https://host:8500` y concluir que el servicio no existe.
>
> Y los dos números más allá de esos: el 8500 sube al siguiente puerto libre si está ocupado, y el 5500 del Server Monitor pasa a uno aleatorio en el mismo caso — así que <mark style="background: #FFB8EBA6;">un escaneo acotado a los puertos "de ColdFusion" puede perderlo entero</mark>. Un `-p-` es lo correcto aquí, y la firma del servicio es lo que lo identifica, no el número.

# Enumeración

| **Método**               | **Señal**                                             |
| -------------------- | ------------------------------------------------- |
| Extensiones          | `.cfm` / `.cfc` en las URLs                       |
| Cabeceras HTTP       | `Server: ColdFusion`, `X-Powered-By: ColdFusion`  |
| Mensajes de error    | referencias a tags/funciones CFML                 |
| Ficheros por defecto | `admin.cfm`, **`/CFIDE/administrator/index.cfm`** |

```shell-session
$ nmap -p- -sC -Pn 10.129.247.30 --open
8500/tcp  open  fmtp        # puerto SSL de ColdFusion
```

Navegando a `IP:8500` aparecen los directorios **`CFIDE`** y **`cfdocs`** en la raíz (indicador claro), y `/CFIDE/administrator/` carga el **login del ColdFusion 8 Administrator** → versión confirmada.

> [!info]+ Versión → CVE
> HTB lista CVEs de la época: **CVE-2020-24450** (command injection), **CVE-2020-24449** (lectura de ficheros), **CVE-2021-21087**, **CVE-2019-15909** (XSS). Pero el vector actual y más grave es <mark style="background: #FFB86CA6;">**CVE-2023-26360** (RCE no autenticada vía *access control bypass*, CWE-284; en CISA KEV)</mark> — la RCE por deserialización WDDX es otra CVE (`CVE-2023-26359`/`CVE-2023-29300`), ver [[01 - Ataques a ColdFusion]]. Herramientas: `nuclei -tags coldfusion`, `metasploit` (`auxiliary/scanner/http/coldfusion_version`).

# Fijar la versión, que aquí es obligatorio

ColdFusion es de las aplicaciones donde la versión importa más, porque el salto entre familias cambia la superficie entera: <mark style="background: #ADCCFFA6;">ColdFusion 8/9/10 son productos de otra era —`/CFIDE/scripts/`, FCKeditor, JRun— mientras que 2018 y 2021 corren sobre Tomcat y comparten poco con ellos</mark>.

```shell-session
# El panel declara la versión en el pie y en el título
$ curl -s http://10.129.247.30:8500/CFIDE/administrator/index.cfm | grep -iE 'coldfusion ?(8|9|10|11|2016|2018|2021|2023)'

# Rutas que solo existen en las familias antiguas
$ for p in CFIDE/administrator/index.cfm CFIDE/adminapi/administrator.cfc CFIDE/scripts/ajax/FCKeditor/ cfdocs/ CFIDE/componentutils/; do
    printf '%-44s ' "$p"; curl -s -o /dev/null -w '%{http_code}\n' "http://10.129.247.30:8500/$p"
  done
```

| Señal | Qué indica |
| - | - |
| `/CFIDE/scripts/ajax/FCKeditor/` responde | <mark style="background: #FF5582A6;">Familia 8/9: FCKeditor presente</mark> |
| `/cfdocs/` accesible | Documentación de ejemplo sin eliminar: instalación por defecto |
| `/CFIDE/adminapi/*.cfc` responde | API de administración expuesta |
| Cabecera de sesión `CFID` / `CFTOKEN` | ColdFusion confirmado, cualquier versión |
| `Server: Apache-Coyote` sobre el 8500 | Familia 2016+, que corre sobre Tomcat |

> [!important]+
> `/cfdocs/` merece atención propia: es la documentación de ejemplo, y en instalaciones antiguas incluye <mark style="background: #8000E1A6;">plantillas `.cfm` **ejecutables**</mark> que han sido vector de varias vulnerabilidades. Su presencia es a la vez un fingerprint fiable y un hallazgo de endurecimiento por sí solo: Adobe lleva años diciendo que se elimine en producción.

A la explotación: [[01 - Ataques a ColdFusion]].

> [!info]+ Fuentes
> - [Adobe — List of ports and protocols in ColdFusion 11](https://helpx.adobe.com/coldfusion/kb/list-ports-protocols-coldfusion-11.html) (`MONITORING_SERVER_PORT` 5500, `SHUTDOWN_PORT` 8009, conector Tomcat 8014) y [Web server management](https://helpx.adobe.com/coldfusion/configuring-administering/web-server-management.html), que documenta el 8500 como puerto del servidor integrado y el salto al siguiente puerto libre si está ocupado.
> - [Adobe — Administering ColdFusion](https://helpx.adobe.com/coldfusion/configuring-administering/administering-coldfusion.html) para la ruta del panel.
> - [Adobe — Security bulletins and advisories](https://helpx.adobe.com/security.html) para el mapeo versión → CVE · [Catálogo KEV de CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), que incluye CVE-2023-26360.
> - Consultado 2026-12-14.
