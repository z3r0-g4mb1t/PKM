---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Fuzzing
Descripción: "La habilidad que de verdad se paga no es encontrar cosas sino decidir cuáles no se reportan, y probar las que sí sin tocar datos ajenos"
Fecha de actualización: 2026-12-15
Nota previa: "[[21 - Filtrado de la salida de fuzzing]]"
Nota siguiente: "[[23 - APIs web e identificación de endpoints]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Un resultado que pasa los [[21 - Filtrado de la salida de fuzzing|filtros]] no es un hallazgo: es un candidato. <mark style="background: #ADCCFFA6;">La validación decide dos cosas distintas —si es real y si merece reportarse— y la segunda se equivoca mucho más a menudo que la primera</mark>.

La experiencia dice que el error caro no es el falso positivo técnico, es reportar algo real que a nadie le importa. Eso cuesta credibilidad en un informe y cierra programas en bug bounty.

# Paso 1: descartar el ruido que sobrevivió

Antes de pensar en impacto, hay que eliminar las cuatro causas de falso positivo que atraviesan los filtros:

| Síntoma | Causa probable | Cómo se descarta en una petición |
| - | - | - |
| Todas las rutas "encontradas" miden lo mismo | Soft-404 que el filtro no cazó | Pide una ruta inventada: ¿responde igual? |
| Un *vhost* responde `200` con contenido genérico | Vhost por defecto del servidor | Compara con un `Host:` aleatorio |
| `403` que parece un panel | Página de bloqueo del WAF | Mira cabeceras y cuerpo: ¿hay un *ray id*, un `cf-` o un `Request blocked`? |
| El subdominio resuelve pero no existe | Comodín DNS (`*.target.com`) | Resuelve `zzz-no-existe-zzz.target.com`: ¿también resuelve? |

<mark style="background: #FF5582A6;">La prueba del comodín DNS es la que más informes malos evita</mark>, y cuesta un comando:

```shell-session
$ dig +short zzz-no-existe-zzz.target.com
203.0.113.10        # ← hay comodín: tu lista de 400 subdominios no vale nada
```

# Paso 2: el filtro de "¿esto se reporta?"

Cinco preguntas, y si alguna falla, no hay informe. Es el paso que convierte una lista de hallazgos en un entregable:

1. **¿Está en alcance?** Dominio, entorno y tipo de prueba. Un hallazgo fuera de alcance no es un hallazgo, es un problema.
2. **¿Es reproducible desde cero?** Sin tu cookie de sesión, sin tu estado previo, en una ventana limpia.
3. **¿Qué consigue un atacante que no pueda conseguir ya?** Si la respuesta es "nada", es informativo.
4. **¿Quién se ve afectado?** Solo tú (*self*), un usuario concreto, o cualquiera.
5. **¿Puedo enseñarlo en tres pasos?** Si el PoC necesita media página de preámbulo, normalmente es porque el impacto no se sostiene.

> [!important]+ Lo que casi nunca se reporta solo
> Esto aparece constantemente en el recon y, por sí mismo, no es un hallazgo:
> - **Cabeceras de seguridad ausentes** (`X-Frame-Options`, CSP, HSTS) sin un impacto demostrado encima.
> - **Banner de versión** o `Server:` expuesto, sin un CVE aplicable confirmado.
> - **`/robots.txt`, `/sitemap.xml`, `.well-known/`** — publicados a propósito.
> - **Listado de directorios de contenido estático** sin nada sensible dentro.
> - **Clickjacking** en una página sin acción de estado.
> - **Subdominio que resuelve** sin servicio detrás ni *takeover* confirmado.
> - **Rate limiting ausente** en un endpoint sin coste ni efecto de estado.
>
> <mark style="background: #8000E1A6;">Todo lo anterior cambia de categoría en cuanto lo encadenas con algo</mark>: un CSP ausente **más** un XSS reflejado es un XSS explotable; un listado de directorios **más** un `.sql` dentro es exposición de datos. El hallazgo es la cadena, no el eslabón.

# Paso 3: probar sin hacer daño

El principio es simple de enunciar y difícil de respetar cuando tienes el acceso delante: <mark style="background: #FFB86CA6;">demuestra la **capacidad**, no el contenido</mark>.

```shell-session
# Confirma que el fichero existe y tiene datos, sin descargarlo
$ curl -sI "https://target/backup/dump.sql"
HTTP/2 200
content-type: application/sql
content-length: 48291043
last-modified: Tue, 09 Dec 2026 03:11:04 GMT
```

Ahí hay un informe completo: existe, es un volcado SQL, pesa 48 MB y es de la semana pasada. <mark style="background: #FFB8EBA6;">No hace falta un solo byte del contenido</mark>, y `last-modified` además prueba que es un backup vivo y no un resto olvidado de 2019.

El mismo criterio por clase de hallazgo:

| Hallazgo | PoC suficiente | Lo que **no** se hace |
| - | - | - |
| Backup accesible | `curl -I`: tipo, tamaño, fecha | Descargarlo |
| SQLi | `@@version` o un `sleep` medido | `SELECT * FROM users` |
| Lectura arbitraria | `/etc/hostname` o un fichero propio | `/etc/shadow`, datos de clientes |
| IDOR | Dos cuentas **tuyas** de prueba | El objeto de un usuario real |
| XSS | `document.domain` en un *alert* | Robar la cookie de alguien |
| Panel expuesto | Captura de la pantalla de login | Probar credenciales por defecto sin permiso |
| Bucket abierto | Listado del índice | `sync` del bucket entero |

> [!danger]+ El límite no es técnico
> Descargar un volcado de base de datos con datos de personas es **tratamiento de datos personales ajenos**, con o sin autorización para probar. <mark style="background: #FF5582A6;">Si el programa exige "demostrar impacto" sobre datos reales, pídelo por escrito y que te digan sobre qué registro concreto</mark>. Y si en una prueba te llega información sensible sin buscarla, se documenta que ocurrió, no se guarda.

# Paso 4: la evidencia

Lo que hace que un informe se acepte a la primera:

- **La petición completa y la respuesta completa**, en texto, no en captura. Una captura no se puede reproducir.
- **Fecha y hora con zona**, para que el cliente la cruce con sus logs. Esto además te protege: delimita lo que hiciste tú.
- **La IP de origen desde la que probaste.**
- **Un PoC ejecutable** — un `curl` que se pega y funciona vale más que tres párrafos.
- **Secretos redactados** en el cuerpo del informe, con el valor completo en un anexo o canal aparte si el programa lo pide.

Y la higiene que se olvida: <mark style="background: #FFB86CA6;">quita tus cookies de sesión de los `curl` de ejemplo</mark>. Un informe que incluye tu token de autenticación se lo entrega a quien lo lea.

# Paso 5: el argumento de severidad

Una severidad es una afirmación que hay que sostener, y se sostiene con una **cadena**, no con un adjetivo:

```text
Flojo:  "Se ha encontrado un directorio de backups accesible. Severidad: Alta."

Sólido: "/backup/ permite listado sin autenticación (1) y contiene dump.sql de 48 MB
         con fecha del 09/12/2026 (2). Las cabeceras confirman content-type
         application/sql (3). Un volcado de la base de datos de producción es
         accesible para cualquier visitante no autenticado (4)."
```

Los cuatro números son hechos verificables y cada uno es una petición. Esa es la diferencia entre un informe que se discute y uno que se arregla.

> [!info]+ Fuentes
> - [OWASP WSTG — Reporting](https://owasp.org/www-project-web-security-testing-guide/latest/6-Reporting/README) · [PTES — Reporting](http://www.pentest-standard.org/index.php/Reporting)
> - [Bugcrowd — Vulnerability Rating Taxonomy](https://bugcrowd.com/vulnerability-rating-taxonomy) (la referencia práctica de qué se considera informativo)
> - [CVSS v4.0 — Specification](https://www.first.org/cvss/v4-0/specification-document) (FIRST)

El último frente del recon, y el que más superficie aporta hoy: [[23 - APIs web e identificación de endpoints]].
