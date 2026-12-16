---
tags:
  - Web/Red-Team
  - SQLi
  - Pentesting/Explotacion
  - Tipo/Arsenal
Descripción: "El set profesional de SQLi en 2026 con el criterio de cuándo usar cada cosa: sqlmap, ghauri, Burp, nuclei, el SAST de código y el proxy OOB"
Fecha de actualización: 2026-12-14
Nota previa: "[[03 - Detección y telemetría de SQL injection]]"
Nota siguiente:
Area: "[[SQLi Evasión y arsenal.base|SQLi Evasión y arsenal]]"
---
El arsenal de SQLi no es "sqlmap y ya". Cada fase —descubrir, confirmar, explotar, revisar código— tiene su herramienta, y el error más común es lanzar sqlmap contra todo antes de haber confirmado nada a mano. Esta nota es la referencia de qué usar y, sobre todo, **cuándo**.

# El mapa por fase

```mermaid
flowchart LR
    A[Descubrir superficie] --> B[Confirmar a mano]
    B --> C[Explotar / volcar]
    C --> D[Revisar código]
    A -.- a1["Burp/caido · nuclei -dast<br/>arjun · x8 · ffuf"]
    B -.- b1[Burp Repeater · curl · navegador]
    C -.- c1["sqlmap · ghauri<br/>Turbo Intruder · script propio"]
    D -.- d1[semgrep · CodeQL]
```

# Explotación automática

## sqlmap — el estándar

[[SQLMap.base|sqlmap]] detecta y explota las cinco técnicas (UNION, error, boolean, time, stacked) contra todos los motores grandes. Es insustituible para volcar una vez confirmada la inyección. Las opciones que de verdad importan:

| Opción | Para qué |
| - | - |
| `-r request.txt` | Parte de una petición guardada de Burp — la forma correcta con APIs, cookies y JSON |
| `--level 1-5` / `--risk 1-3` | Dónde busca (nivel ≥2 Cookie, ≥3 UA/Referer, 5 Host) y qué payloads; `--risk 3` puede **modificar datos** |
| `--technique BEUST` | Limita a las técnicas que quieres (evita ruido) |
| `--tamper` | Evasión de WAF encadenando transformaciones |
| `--batch --random-agent` | No interactivo + UA aleatorio |
| `--dbms` / `--prefix` / `--suffix` | Fija motor y contexto cuando la detección falla |
| `--os-shell` / `--os-pwn` | RCE (web shell, Meterpreter) donde los privilegios lo permiten |

> [!danger]+
> <mark style="background: #FF5582A6;">Nunca lances `sqlmap --level 5 --risk 3 --crawl` contra producción a ciegas</mark>: `--risk 3` incluye payloads `OR`-based que sobre un `UPDATE`/`DELETE` afectan a todas las filas, y un crawl agresivo genera miles de peticiones que disparan el WAF y pueden alterar datos. Confirma el punto a mano, apúntalo con `*` o `-p`, y sube nivel/risk solo si hace falta.

## ghauri — tres casos concretos, no una segunda opinión

[`ghauri`](https://github.com/r0oth3x49/ghauri) está especializado en boolean y time. Lo que de verdad lo justifica son **tres opciones que sqlmap no tiene**, cada una con su síntoma:

| Opción | Síntoma que la pide |
| - | - |
| `--fetch-using=between` | <mark style="background: #FF5582A6;">El filtro bloquea `>` y `<`</mark>, y los tampers de operadores no bastan |
| `--safe-chars="[]"` | El URL-encoding rompe la petición (parámetros tipo `filters[name]=v`) |
| `--confirm` | sqlmap reporta inyección pero extrae basura: revalida cada payload antes de extraer |

A cambio no tiene UNION, ni tampers, ni lectura de ficheros, ni `--os-shell`, y cubre cuatro motores frente a treinta y uno. <mark style="background: #ADCCFFA6;">Es el segundo intento con criterio, no una segunda opinión genérica</mark>: si sqlmap no encuentra nada, lo más probable es que falle el **contexto**, y eso se arregla con `--prefix`/`--suffix` y confirmación manual, no cambiando de binario. Desarrollado en [[02 - Ghauri frente a SQLMap - criterio de elección]].

## El script propio

Cuando la herramienta no puede —API con firma HMAC por petición, oráculo no estándar, flujo multi-paso, segundo orden— se escribe un `oracle(q)` en Python con `requests` y se aplican [[05 - Optimización de la extracción|bisección y paralelización]]. Es lo que separa confirmar una inyección de explotarla de verdad en un objetivo difícil.

# Descubrimiento y confirmación

| Herramienta | Rol | Cuándo |
| - | - | - |
| **Burp Suite** / **caido** | Proxy, Repeater, Scanner | Mapear superficie, confirmar a mano, crawl autenticado |
| **nuclei** `-dast` | Fuzzing de parámetros con analizadores | Barridos masivos en bug bounty |
| **arjun** / **x8** | Parámetros ocultos | Antes de fuzzear: lo que el crawler no ve |
| **curl** | Confirmación atómica | La sonda de una línea, sin ruido de herramienta |

Tres cosas concretas, porque "usa nuclei" no es información:

**nuclei con `-dast`** no comprueba rutas conocidas: inyecta en los parámetros de las peticiones que le des y decide con **analizadores**. El de SQLi (`sqli_error`) toma una petición de referencia, inyecta ocho tokens que rompen contextos SQL y busca firmas de error de siete motores **que no estaban en la línea base** — ese control contra la respuesta original es lo que lo hace fiable. El de tiempo (`time_delay`) no mide "¿tardó más de N?", sino que <mark style="background: #FFB8EBA6;">correlaciona varios retardos distintos contra el tiempo de respuesta y comprueba la pendiente</mark>, que es lo que descarta latencia de red y picos de carga. Ver [[01 - Escribir plantillas de nuclei]] y [[02 - Operación a escala y evasión con nuclei]].

**arjun** no es fuerza bruta: construye un *fingerprint* de la respuesta "no pasa nada" con nueve factores y envía bloques de 250 nombres, bisecando los que producen anomalía — 25.889 candidatos en unas centenares de peticiones. Y su `--passive` recupera de Wayback, CommonCrawl y OTX los parámetros que el endpoint recibió **de verdad**, a coste cero de peticiones. Ver [[00 - Arjun y el descubrimiento de parámetros ocultos]].

**Burp para SQLi** concretamente: `Ctrl+R` al Repeater y romper/arreglar con `'` y `''` para fijar el contexto; **Grep - Extract** en Intruder cuando solo quieres un dato; **Hackvertor** para aplicar codificaciones en el envío, también dentro de Intruder y del Scanner; **Turbo Intruder** para blind a volumen con un oráculo en Python. Ver [[01 - Burp Suite aplicado a SQL injection]].

<mark style="background: #FFB86CA6;">La confirmación manual en Repeater antes de automatizar no es opcional</mark>: establece contexto, motor y canal, y evita lanzar sqlmap a ciegas contra un parámetro que resultará no ser vulnerable.

# Revisión de código (white-box / SAST)

En un assessment con acceso al código, el camino más rápido es leerlo:

- **[[00 - Qué es Semgrep y para qué sirve|semgrep]]**: reglas por lenguaje para concatenación de SQL (`java.lang.security.audit.sqli`, equivalentes para PHP, Python, JS). Rápido, en el pipeline CI.
- **[[02 - Taint tracking y consultas de flujo de datos|CodeQL]]**: sigue el flujo de datos `source`→`sink` (taint), lo que caza la [[07 - SQL Injection de segundo orden|segundo orden]] que semgrep por patrón no ve.
- **`grep`** con los patrones del estilo del autor (ver [[02 - Búsqueda de strings en el código]]): insustituible para lo específico de la base de código.

# Captura OOB

Para la [[09 - Exfiltración Out-of-Band por DNS|exfiltración out-of-band]] y la confirmación de inyecciones mudas:

| Herramienta | Nota |
| - | - |
| **interactsh** | Siete protocolos (DNS, HTTP/S, SMTP, LDAP, SMB, FTP), correlación por identificador de 20 caracteres **más un nonce de 13** |
| **Burp Collaborator** | Integrado en Burp Pro; el servidor público **prohíbe exfiltrar** (usar servidor privado) |
| **Servidor DNS propio** | `tcpdump`/`responder`/`dnsmasq`; imprescindible en redes internas |

Dos detalles que deciden si el canal funciona:

**DNS primero, siempre.** Un servidor con *egress filtering* casi siempre resuelve nombres porque lo necesita para operar. <mark style="background: #8000E1A6;">Una consulta DNS que llega y un HTTP que no, confirma la vulnerabilidad y te informa de la postura de red en un solo dato</mark>.

**El nonce por payload.** Sin un prefijo distinto por punto de inyección (`a1.<id>.oast.fun` en un parámetro, `b2.<id>...` en otro), una interacción te dice "algo funcionó" pero no **qué**. En un barrido de 200 parámetros eso no sirve de nada.

> [!danger]+
> Los dominios públicos (`oast.fun`, `oast.pro`, `oast.live`…) están en todas las listas de bloqueo desde hace años, y además <mark style="background: #FF5582A6;">el nombre de dominio consultado —donde van los datos que exfiltras— viaja en claro en la consulta DNS</mark>. En un engagement con datos del cliente, servidor propio con `-domain` y `-t`. Ver [[09 - interactsh - el canal out-of-band]].

# La regla que recorre todo el sub-tema

> [!important]+
> <mark style="background: #8000E1A6;">La herramienta acelera lo que ya entiendes; no sustituye el entendimiento</mark>. El flujo profesional es: descubrir con Burp/nuclei → **confirmar a mano** el contexto, motor y canal → automatizar con sqlmap/ghauri afinado al punto exacto → caer al script propio cuando la herramienta no llega. Invertir ese orden —sqlmap primero— genera ruido, dispara defensas y falla justo en los casos interesantes (API, segundo orden, oráculo raro) que son los que de verdad pagan en 2026.

Con el arsenal cubierto se cierra el sub-tema de evasión y arsenal de SQL injection. Para la visión completa de defensa, [[09 - Mitigación de SQL Injection|Mitigación]]; para la detección desde el lado azul, [[03 - Detección y telemetría de SQL injection|la nota anterior]].

> [!info]+ Fuentes
> - [sqlmap](https://github.com/sqlmapproject/sqlmap) y su [wiki de uso](https://github.com/sqlmapproject/sqlmap/wiki/Usage) · [ghauri](https://github.com/r0oth3x49/ghauri)
> - [nuclei](https://github.com/projectdiscovery/nuclei) `v3.11.1` (analizadores `sqli_error` y `time_delay` en `pkg/fuzz/analyzers/`) · [arjun](https://github.com/s0md3v/Arjun) `2.2.7` (factores de anomalía en `arjun/core/anomaly.py`) · [x8](https://github.com/Sh1Yo/x8) `4.3.1` · [ffuf](https://github.com/ffuf/ffuf)
> - [Semgrep registry — sqli](https://semgrep.dev/r?q=sqli) · [CodeQL — SQL injection](https://codeql.github.com/codeql-query-help/) · [interactsh](https://github.com/projectdiscovery/interactsh) (longitudes de correlación en `pkg/settings/settings.go`)
> - Verificaciones de código fuente consultadas 2026-12-14
