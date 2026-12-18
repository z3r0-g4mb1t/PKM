---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Cache-Poisoning
  - Tipo/Deteccion
Descripción: "El arsenal del cache poisoning con la referencia real de flags de WCVS y Param Miner, y la prevención que de verdad cierra el vector"
Fecha de actualización: 2026-12-18
Nota previa: "[[04 - Técnicas avanzadas de Cache Poisoning]]"
Nota siguiente: "[[06 - Introducción a los Host Header Attacks]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Probar a mano miles de cabeceras y parámetros para hallar cuáles son unkeyed es inviable en un objetivo real. Esta nota reúne el **arsenal** que automatiza la [[02 - Identificación de parámetros unkeyed|detección]] con cache busters y la [[04 - Técnicas avanzadas de Cache Poisoning|discrepancia]] caché↔servidor, más cómo **prevenir** el ataque.

| Herramienta | Tipo | Qué cubre |
| - | - | - |
| **WCVS** | CLI Go (Hackmanit) | <mark style="background: #ADCCFFA6;">13 clases de test, cache buster automático, informe</mark>. El más completo |
| **Param Miner** | Extensión Burp | Descubrimiento de entradas ocultas a escala dentro del flujo manual |
| [`toxicache`](https://github.com/xhzeem/toxicache) | CLI Go | Barrido masivo sobre listas de URLs |
| **nuclei** | Templates | Triage automatizado |

# WCVS — la referencia que el README no da

El README de WCVS está incompleto y <mark style="background: #FF5582A6;">varios flags que circulan en guías no existen</mark> (`-urls`, `-gu`, `-cl`, `--cache-buster`, `-cookies`). Lo que sigue está contrastado contra su `pkg/flags.go`. Su propia ayuda (`wcvs -h`) es la fuente autoritativa.

```shell-session
# Lo básico: un objetivo, fijando el parámetro que la app espera, con informe
$ wcvs -u http://simple.wcp.htb/ -sp language=en -gr
[+] Query Parameter ref was successfully poisoned! cb: 829054... poison: 793369...
[+] URL: http://simple.wcp.htb/?language=en&ref=793369015723&cb=829054467467

# Una lista de objetivos (nótese: -u con prefijo file:, NO un flag -urls)
$ wcvs -u file:path/to/url_list

# Diccionarios propios de cabeceras y parámetros
$ wcvs -u https://target.htb -hw "file:/opt/wordlists/headers.txt" \
                             -pw "file:/opt/wordlists/params.txt"

# Informe en un directorio concreto, con log, escapando el JSON
$ wcvs -u https://target.htb -gr -gl -gp ./wcvs-out -ej

# A través de Burp, para inspeccionar lo que manda
$ wcvs -u https://target.htb -up -purl http://127.0.0.1:8080
```

## Los flags que importan

| Flag | Forma larga | Qué hace |
| - | - | - |
| `-u` | `--url` | El objetivo. <mark style="background: #FFB8EBA6;">Acepta `file:<ruta>` para una lista</mark> |
| `-sp` | `--setparameters` | Parámetros que la app **espera** (`language=en`). Sin esto se prueba contra una respuesta que quizá no es la real |
| `-sh` / `-sc` | `--setheaders` / `--setcookies` | Cabeceras y cookies fijas. Admiten `file:<ruta>` |
| `-ot` / `-st` | `--onlytest` / `--skiptest` | <mark style="background: #FF5582A6;">El flag más útil</mark>: limita o excluye clases de test. Ver la lista abajo |
| `-cb` | `--cachebuster` | Nombre del cache buster (por defecto `cbwcvs`) |
| `-ch` | `--cacheheader` | Cabecera de HIT/MISS propia, cuando el CDN usa una no estándar |
| `-rr` | `--reqrate` | **Peticiones por segundo**. Por defecto sin límite |
| `-t` / `-to` | `--threads` / `--timeout` | Hilos (20) y timeout (15 s) |
| `-gr` / `-gp` / `-gl` / `-gc` | `--generatereport` / `--generatepath` / `--generatelog` / `--generatecompleted` | Informe, directorio de salida, log y lista de URLs completadas |
| `-r` / `-rl` / `-rin` / `-rex` / `-red` | `--recursivity` y familia | Crawling recursivo, límite de profundidad, incluir/excluir, dominios |
| `-f` | `--force` | Ejecutar los tests **aunque no se detecte caché** o el cachebuster no funcione |
| `-is` / `-cldiff` / `-hmdiff` | `--ignorestatus` / `--contentlengthdifference` / `--hitmissdifference` | Afinado de la detección: códigos a ignorar, umbral de diferencia de longitud (5000, `0` desactiva) y de tiempo HIT/MISS (30 ms) |
| `-post` / `-sb` / `-ct` | `--post` / `--setbody` / `--contenttype` | Cambiar a POST. <mark style="background: #FFB8EBA6;">Con `-post`, **fat GET y parameter cloaking se omiten**</mark> |

## Las 13 clases de test

Los valores válidos de `-ot`/`-st`, que es lo que de verdad te deja dirigir el escaneo:

`deception` · `cookies` · `css` · `forwarding` · `smuggling` · `dos` · `headers` · `parameters` · `fatget` · `cloaking` · `splitting` · `pollution` · `encoding`

Cinco de ellas **no aparecen en la lista de features del README** y solo están en el código: <mark style="background: #FFB86CA6;">`cookies` (cookie poisoning), `css` (CSS poisoning), `forwarding` (múltiples cabeceras de forwarding), `dos` (cache-poisoned DoS) y `encoding` (parameter encoding)</mark>. Si solo lees el README, te pierdes un tercio de la herramienta.

```shell-session
# Solo lo que no está documentado, que es donde menos ha mirado todo el mundo
$ wcvs -u https://target.htb -ot cookies,css,forwarding,dos,encoding -gr

# Todo menos lo destructivo
$ wcvs -u https://target.htb -st dos,smuggling -rr 10
```

> [!danger]+ `dos` y `smuggling` no son tests inocuos
> La clase **`dos`** prueba *cache-poisoned denial of service*: envenenar la caché con una respuesta de error para que el recurso quede inservible. <mark style="background: #FF5582A6;">Si funciona, el recurso queda caído hasta que expire el TTL</mark>. La clase `smuggling` manda peticiones ambiguas que pueden desincronizar la cadena.
>
> En un objetivo de bug bounty, **excluye ambas** (`-st dos,smuggling`) salvo autorización explícita, y usa `-rr` para no saturar. El cache buster protege de envenenar a terceros, pero no protege de tirar el servicio.

> [!warning]+ Dos erratas de la documentación de WCVS
> - <mark style="background: #FF5582A6;">`-sb` (`--setbody`): el README y la ayuda dicen `file:`, pero el código exige `path:`</mark>. El ejemplo `-sb "file:/home/user/body.txt"` del README **manda la cadena literal**, no el contenido del fichero.
> - La ayuda de `-rex` (`--recexclude`) se refiere a un flag `-cp`/`-completedpath` que **no existe**.
>
> Los ficheros de salida se llaman `WCVS_<fecha_hora>_<8 caracteres>` en el directorio de `-gp`, con sufijos `_Log.txt` y `_Completed.txt`.

# Param Miner — descubrimiento dentro de Burp

Hace algo distinto de WCVS y por eso son complementarios: <mark style="background: #ADCCFFA6;">**descubre entradas que no sabías que existían**</mark>. Clic derecho sobre una petición → **`Guess (cookies|headers|params)`**.

Cómo funciona por dentro, que explica su potencia y sus limitaciones:

- Combina la lógica de *diffing* de **Backslash Powered Scanner** con una **búsqueda binaria** que le permite probar <mark style="background: #FFB86CA6;">hasta **65.000 nombres de parámetro por petición**</mark>. Por eso puede barrer diccionarios enormes sin lanzar 65.000 peticiones.
- Los nombres salen de un diccionario incorporado **más palabras cosechadas del tráfico en scope** — así que cuanto más hayas navegado el objetivo, mejor funciona. Merece la pena dejarlo para después del recon, no antes.
- Puede **auto-minar todo el tráfico en scope** si lo activas.
- Varias peticiones seleccionadas se atacan a la vez con un pool de hilos.
- En **Burp Pro** los hallazgos salen como *scanner issues*; en Community, en **Extender → Extensions → Param Miner → Output**.
- Requiere **Burp 2021.9 o superior**.

> [!important]+ Rate limiting: no lo tiene
> Param Miner **no trae control de ritmo propio**. Para limitarlo hay que instalar la extensión **Distribute Damage**, también de PortSwigger. <mark style="background: #FF5582A6;">Lanzarlo sin eso contra un objetivo de producción es una forma rápida de que te bloqueen la IP</mark> o de saturar el sitio.
>
> Su versión **1.20** fue un *"Major update for Web Cache Entanglement"*, es decir, está puesto al día con la segunda investigación de Kettle sobre caché; la 1.06 añadió diccionarios propios y detección basada en fuzzing; la 1.21 marca en la interfaz los ajustes que has cambiado respecto al valor por defecto y permite resetearlos — útil cuando heredas una configuración rara y no sabes qué has tocado.

```shell-session
# toxicache — barrido masivo sobre URLs recolectadas
$ cat urls.txt | toxicache -o results.txt
# nuclei — triage rápido
$ nuclei -tags cache -u https://target.htb
```

# Prevención

El cache poisoning es difícil de prevenir porque <mark style="background: #FFB8EBA6;">suele haber **desconexión** entre quien programa el backend y quien configura la caché</mark>: el dev puede ignorar que hay una caché delante, y el admin de la caché puede no saber qué parámetros alteran la respuesta.

- **No usar la configuración por defecto** de la caché: ajústala a la app concreta.
- <mark style="background: #FF5582A6;">Que **todo** parámetro o cabecera que influya en la respuesta sea **keyed**</mark> — la regla de oro. Si algo cambia la salida, tiene que estar en la cache key.
- **Desactivar fat GET** en el servidor: un `GET` con cuerpo no tiene uso legítimo.
- **Normalizar la cache key igual que el origen normaliza la URL**, o no normalizar en ninguno de los dos. Las divergencias de normalización son la causa del parameter cloaking.
- **Parchear todo XSS del lado cliente** aunque no sea explotable de forma clásica (por requerir una cabecera custom): el cache poisoning lo weaponiza.
- **Cachear solo lo verdaderamente estático** y **nunca** respuestas con `Set-Cookie`, `Authorization` o contenido por-usuario. Marcar lo dinámico con `Cache-Control: no-store`.
- Usar `Vary` correctamente, y en CDN activar protecciones como la *Cache Deception Armor* de Cloudflare.

> [!warning]+ Recordatorio operativo y ético
> Todo lo de este bloque se prueba **siempre con cache buster**. Un escáner sin él (o un PoC descuidado) envenena la caché real y <mark style="background: #FFB86CA6;">DoSea a usuarios legítimos</mark> hasta expirar el TTL. WCVS y Param Miner lo gestionan solos; si automatizas con scripts propios, añade tú el buster único por petición.
>
> Y si envenenas algo por accidente: muchos CDN permiten **purgar** la caché. Avisa al programa de inmediato e indica la URL exacta y el valor envenenado para que puedan purgarla.

Las técnicas para que el payload sobreviva a los filtros de la propia caché están en [[19 - Evasión de defensas de caché]]. El siguiente vector, los [[06 - Introducción a los Host Header Attacks|Host Header Attacks]], comparte terreno: la cabecera `Host` es a menudo la entrada unkeyed que envenena la caché.

## Referencias

- [WCVS — Web Cache Vulnerability Scanner (Hackmanit)](https://github.com/Hackmanit/Web-Cache-Vulnerability-Scanner) — flags contrastados contra `pkg/flags.go`
- [Param Miner](https://github.com/PortSwigger/param-miner) — mecanismo y changelog de su README · [Distribute Damage](https://github.com/PortSwigger/distribute-damage)
- [toxicache](https://github.com/xhzeem/toxicache)
- [PortSwigger — Preventing web cache poisoning](https://portswigger.net/web-security/web-cache-poisoning#how-to-prevent-web-cache-poisoning-vulnerabilities)
