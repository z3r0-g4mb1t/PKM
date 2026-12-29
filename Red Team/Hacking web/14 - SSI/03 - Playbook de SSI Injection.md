---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSI
  - Tipo/Playbook
Descripción: "El procedimiento de principio a fin: comprobar primero que el servidor interpreta SSI y en qué extensión, antes de gastar una sola directiva"
Fecha de actualización: 2026-12-29
Nota previa: "[[02 - Prevención y detección de SSI]]"
Nota siguiente: ""
Area: "[[SSI.base|SSI]]"
---

Las tres notas anteriores explican la técnica. Esta es la capa que falta: <mark style="background: #ADCCFFA6;">qué hacer, en qué orden, y cuándo abandonar</mark>. Para tenerla abierta durante un engagement.

La regla que define el sub-tema y que explica casi todos los falsos negativos: <mark style="background: #FF5582A6;">**la SSI no se interpreta en todas las páginas**</mark>. Hace falta que el servidor tenga SSI habilitado **y** que el fichero que refleja tu entrada tenga una extensión que el servidor someta al parser. Una inyección perfecta en un `.php` no produce nada.

# El flujo

```mermaid
flowchart TD
    A["Un campo se refleja<br>en una página servida"] --> B["1 · ¿Qué extensión<br>tiene la URL?"]
    B --> C{"¿.shtml .shtm .stm<br>o Apache con XBitHack?"}
    C -->|"No, y no hay forma<br>de llegar a una"| Z["Muy improbable:<br>cerrar salvo indicio fuerte"]
    C -->|"Sí / desconocido"| D["2 · Sonda inocua:<br>&lt;!--#echo var=\"DATE_LOCAL\" --&gt;"]
    D --> E{"¿se sustituye<br>por una fecha?"}
    E -->|"No, sale literal"| F["3 · Sin reflejo:<br>oráculo con #if expr"]
    E -->|"Sí"| G["SSI confirmada"]
    F --> H{"¿la respuesta cambia<br>entre dos #if?"}
    H -->|"No"| Z
    H -->|"Sí"| G
    G --> I["4 · Enumerar variables:<br>#echo var (universal)<br>#printenv (solo Apache)"]
    I --> J{"¿qué servidor es?"}
    J -->|"Apache / IIS"| K["5a · #exec cmd → RCE"]
    J -->|"nginx (SSI module)"| L["5b · NO hay exec:<br>solo include y block"]
    K --> M["6 · Reporte"]
    L --> N["5b · #include virtual<br>→ SSRF interna y CGI"]
    N --> M
```

# 1 · La pregunta previa: ¿se parsea esta página?

## Señales

| Indicio | Qué significa |
| - | - |
| URL termina en `.shtml`, `.shtm`, `.stm` | <mark style="background: #FFB86CA6;">La extensión por defecto del parser</mark>: muy probable |
| Apache con `XBitHack on` | Cualquier `.html` con el bit de ejecución se parsea |
| `Options +Includes` en la config | SSI habilitado |
| `AddOutputFilter INCLUDES .html` | Se parsean también los `.html` |
| Appliance, panel de router, hosting compartido antiguo | <mark style="background: #FFB8EBA6;">Terreno fértil</mark> |
| SPA moderna, API JSON, `.php`, `.jsp` | Prácticamente descartado |

<mark style="background: #8000E1A6;">Si el mismo contenido se sirve en dos rutas y una es `.shtml`, prueba ahí</mark>: es el caso que más veces convierte un "no vulnerable" en un hallazgo.

# 2 · Confirmar con la sonda más inocua

```text
<!--#echo var="DATE_LOCAL" -->
```

Si vuelve una fecha, hay SSI. Es la sonda correcta porque **no ejecuta nada**, no toca el sistema de ficheros y no dispara ninguna firma: es la diferencia entre confirmar y confirmar ruidosamente.

```text
<!--#printenv -->            ← variables de entorno: rutas, usuario, config
<!--#echo var="DOCUMENT_ROOT" -->
<!--#echo var="HTTP_USER_AGENT" -->
```

<mark style="background: #FFB86CA6;">`#printenv` es el equivalente de `{{ config.items() }}` en SSTI</mark> —y es **solo de Apache**: nginx no lo implementa, ahí hay que ir variable a variable con `<!--#echo var="DOCUMENT_URI" -->`—: a menudo revela rutas absolutas, el usuario del servidor y variables de configuración, y ya es un hallazgo reportable sin ejecutar un comando.

# 3 · Si no hay reflejo: el oráculo

Cuando la entrada va a una página que no ves —una plantilla de error, un log servido, un fichero de inclusión—, la vía es `#if`:

```text
<!--#if expr="1=1" -->A<!--#else -->B<!--#endif -->
<!--#if expr="$DOCUMENT_ROOT = /var/www/html" -->A<!--#else -->B<!--#endif -->
```

Dos peticiones con condición verdadera y falsa que produzcan respuestas distintas confirman la ejecución sin reflejo directo. Mismo principio de validación que en cualquier oráculo: <mark style="background: #FF5582A6;">control positivo y control negativo antes de concluir nada</mark>.

# 4-5 · Escalar según el servidor

| Servidor | Directivas disponibles | Techo |
| - | - | - |
| **Apache** (`mod_include`) | `exec cmd`, `exec cgi`, `include`, `printenv`, `echo`, `if` | <mark style="background: #FF5582A6;">RCE</mark> |
| **IIS** (SSI habilitado) | `exec cmd`, `include` | RCE |
| **nginx** (`ngx_http_ssi_module`) | `include`, `block`, `echo`, `if`, `set`, `config` | <mark style="background: #FFB8EBA6;">**No existe `exec`**</mark>: sin RCE directa |
| Appliance embebido | Variable | Leer la documentación del firmware |

```text
<!--#exec cmd="id" -->                        Apache / IIS → RCE
<!--#include virtual="/cgi-bin/script.cgi" --> ejecuta el CGI → RCE indirecta
<!--#include file="secret.txt" -->             solo el mismo directorio
<!--#include virtual="/admin/panel" -->        SSRF interna: trae una ruta protegida
```

> [!important]+ `file` frente a `virtual` es la distinción que decide el alcance
> `include file` resuelve una ruta **relativa al directorio actual** y no sale de él; `include virtual` resuelve una **URL del propio servidor**, así que atraviesa la configuración entera: alias, rutas protegidas por IP, y —lo importante— <mark style="background: #8000E1A6;">el directorio CGI, donde incluir un script significa **ejecutarlo**</mark>. En nginx, donde no hay `exec`, `include virtual` es la única vía de escalada y suele bastar: trae el contenido de endpoints internos que el navegador no puede pedir.

# 6 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| Petición cruda + respuesta con la fecha o la salida | Reproducibilidad |
| **La extensión del fichero y el servidor** | Determina si hay `exec` y por tanto la severidad |
| Salida de `#printenv` **redactada** | Prueba la fuga sin volcar la config en el ticket |
| PoC de ejecución mínima (`id`) si hay `exec` | Clase RCE |
| Corrección | No dejar que el input forme directivas; quitar `Options +Includes` donde no haga falta; `IncludesNOEXEC` → [[02 - Prevención y detección de SSI\|nota 02]] |
| Detección recomendada | Alertar ante `<!--#` en cualquier parámetro de entrada: <mark style="background: #FFB86CA6;">cero falsos positivos</mark> |

> [!danger]+ Alcance
> `#exec cmd` es ejecución de comandos: confirma con `id` y para. Y `#include virtual` sobre una ruta administrativa devuelve contenido al que no deberías tener acceso — captura lo mínimo que pruebe el bypass y no navegues por ahí.

# Criterio de abandono

- La entrada se refleja pero `<!--#echo var="DATE_LOCAL" -->` sale literal en todas las rutas probadas → el servidor no parsea esa página. <mark style="background: #FFB8EBA6;">Antes de cerrar, busca una variante `.shtml` de la misma vista</mark>.
- Se escapa `<` a `&lt;` → la entrada está saneada; no hay bug.
- Hay SSI pero es nginx y `include virtual` no alcanza nada interesante → reporta la inyección con el impacto real (fuga de entorno), que sigue siendo válida.
- El objetivo es una aplicación moderna sin rastro de `.shtml` ni de `mod_include` → el coste de seguir no compensa; hay clases más probables en la misma superficie.

> [!info]+ Notas que sostienen cada paso
> [[00 - Inyección SSI (Server-Side Includes)|00 · qué es y dónde vive]] · [[01 - Explotación de SSI - oráculos, exec e include|01 · oráculos, exec e include]] · [[02 - Prevención y detección de SSI|02 · corrección y detección]].
