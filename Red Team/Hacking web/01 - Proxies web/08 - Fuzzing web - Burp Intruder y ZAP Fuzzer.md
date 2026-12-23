---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Proxies
Descripción: "Cuándo el fuzzer del proxy gana a ffuf y cuándo no: attack types de Intruder, processors de ZAP y el throttling que inutiliza la Community"
Fecha de actualización: 2026-12-21
Nota previa: "[[07 - Proxying de herramientas]]"
Nota siguiente: "[[09 - Escáner de vulnerabilidades - Burp y ZAP Scanner]]"
Area: "[[Proxies web.base|Proxies web]]"
---
Más allá del proxy, Burp y ZAP traen **fuzzers** integrados. <mark style="background: #ADCCFFA6;">Un web fuzzer itera una wordlist sobre una posición de la petición</mark> — directorios, parámetros, valores, credenciales. Son el equivalente gráfico de [[15 - Introducción al web fuzzing|ffuf/gobuster]], con la ventaja de operar sobre la petición exacta que ya tienes capturada (cookies, cabeceras, cuerpo).

# Burp Intruder

Localiza la petición en el historial, clic derecho → `Send to Intruder` (`CTRL+I`). Tiene cuatro pasos.

1. **Positions** — marcas dónde va el *payload* con `§`. Para fuzzear directorios, envuelves la parte a iterar: `GET /§DIRECTORY§/`.
	![Burp Intruder, pestaña Positions: petición GET con la posición de payload marcada con § y el selector de attack type.](burp_intruder_position.png)
2. El **attack type** define cómo se combinan posiciones y payloads — el mismo concepto que en [[01 - Wordlists, keywords y modos de ffuf|ffuf]]:

| **Tipo**            | **Qué hace**                                                |
| --------------- | ------------------------------------------------------- |
| `Sniper`        | Un set, una posición a la vez (fuzzing de un parámetro) |
| `Battering Ram` | Mismo payload en **todas** las posiciones a la vez      |
| `Pitchfork`     | Varios sets **alineados** por línea (user[i] + pass[i]) |
| `Cluster Bomb`  | **Todas** las combinaciones (user × pass)               |

3. **Payloads** — eliges el tipo (`Simple List`, `Runtime file` para wordlists enormes sin agotar memoria, `Character Substitution`...) y cargas la wordlist (`Load` → p. ej. SecLists `common.txt`).
4. **Payload processing y encoding** — reglas sobre cada palabra: saltar las que casen un regex (`Skip if matches ^\..*$` ignora las que empiezan por `.`), añadir extensión, y URL-encodear.

En **Settings**, `Grep - Match` marca las respuestas que contienen una cadena (p. ej. `200 OK`) para localizar el acierto entre el ruido. `Start Attack`, ordenas por estado/longitud, y el hit aparece:

![Resultados de Intruder: el payload "admin" devuelve 200 OK (longitud 244), el resto 404 — directorio /admin/ descubierto.](Proxies-web/burp_intruder_attack.png)

> [!warning]+ El throttling de la Community lo cambia todo
> <mark style="background: #FF5582A6;">Burp Intruder gratis está limitado a ~1 petición/segundo</mark>; un `ffuf` hace 10.000/s. Para wordlists grandes, el Intruder Community es inusable — usa la CLI ([[16 - Herramientas de fuzzing|ffuf]]) o Burp Pro (sin límite). El Intruder gratis se reserva para ataques **cortos y precisos** donde el control sobre la petición compensa la lentitud: forzar un login con pocas contraseñas, [[02 - Fuerza bruta de contraseñas en el login|password spraying]] contra OWA/Citrix/VPN, fuzzear un parámetro concreto. En Pro, la extensión **Turbo Intruder** supera de largo al Intruder nativo y trae el *single-packet attack* HTTP/2 (clave para [[02 - El single-packet attack (modernización 2023)|race conditions]]) — ver [[10 - Extensiones y BApp Store|extensiones]].

## La aritmética que hay que hacer antes de pulsar Start

El attack type no es una preferencia, es una multiplicación — y elegir mal lanza un ataque que no termina nunca o que tumba al objetivo:

| **Tipo**        | **Peticiones con 2 posiciones y listas de 1.000**                      |
| --------------- | ---------------------------------------------------------------------- |
| `Sniper`        | **2.000** (itera una posición cada vez, la otra con su valor original) |
| `Battering Ram` | **1.000**                                                              |
| `Pitchfork`     | **1.000** (se para en la lista más corta)                              |
| `Cluster Bomb`  | <mark style="background: #FF5582A6;">1.000.000</mark>                  |

<mark style="background: #FFB8EBA6;">`Cluster Bomb` con dos wordlists medianas es un ataque de días</mark>, y la diferencia con `Pitchfork` es justo la que separa "probar 1.000 pares usuario:contraseña conocidos" de "probar todas las combinaciones". Haz la cuenta antes, siempre.

Y el hábito que ahorra el error más tonto: Burp **auto-coloca** posiciones `§` en todos los parámetros que detecta. Lo primero al abrir `Positions` es `Clear §` y marcar a mano las que quieres. Si no, tu `Sniper` está fuzzeando también el token de sesión.

## `Grep - Extract`: de fuzzer a extractor de datos

Es la función que convierte Intruder en otra herramienta y la que casi nadie usa. <mark style="background: #ADCCFFA6;">`Grep - Match` te dice si una cadena aparece; `Grep - Extract` te saca el valor y lo pone como una columna más de la tabla de resultados</mark>.

Se configura señalando el fragmento en una respuesta de ejemplo, y Burp deduce los delimitadores de inicio y fin. A partir de ahí, cada fila del ataque trae ese dato extraído.

Para qué sirve de verdad:

- **Enumerar y volcar a la vez.** Iteras `GET /api/user/§1§` y extraes el campo `email` de cada respuesta. Al terminar no tienes "cuáles respondieron 200", tienes **la tabla de correos** — que es la evidencia del [[06 - Introducción a IDOR|IDOR]], no solo su indicio.
- **Medir en vez de mirar.** Extrae un campo que cambie (un saldo, un contador, un rol) y ordena por esa columna.
- **Oráculos de inyección.** En [[01 - Introducción a Blind SQL Injection|blind SQLi]] o en bypass de filtros, extraer el mensaje de error completo separa los 500 que son "input raro" de los que son "la consulta ha petado".
- **Encadenar valores.** Combinado con `Pitchfork`, extraer un token de la respuesta de un paso para usarlo en el siguiente — aunque para flujos de verdad eso es trabajo de una [[03 - Session handling y macros en Burp|macro de session handling]].

> [!tip]+ El payload nulo, para repetir sin variar
> `Payload type → Null payloads` genera **N payloads vacíos**: la misma petición repetida N veces sin cambiar nada. Es cómo se prueba la idempotencia de una operación ([[06 - Idempotencia, reintentos y webhooks|reenviar un pago]]), cómo se busca una respuesta inconsistente, y cómo se genera carga controlada sobre un endpoint. No hace falta wordlist.

## Resource pools: concurrencia y OPSEC

La pestaña `Resource pool` controla cuántas peticiones concurrentes y con qué retardo corre **este** ataque, de forma independiente del resto. Dos usos:

1. **No tumbar al objetivo.** Un ataque a 100 hilos contra una app pequeña es una denegación de servicio accidental, y en bug bounty eso te saca del programa. Bajar la concurrencia y meter retardo es parte del [[11 - OPSEC y evasión de detección|comportamiento aceptable]], no una limitación.
2. **No contaminar la medición.** Si el objetivo tiene rate limiting, un ataque rápido empieza a devolver `429` y todo lo que midas después es basura. Y al revés: para [[02 - El single-packet attack (modernización 2023)|race conditions]] necesitas lo contrario, que es justamente donde Intruder no sirve y entra Turbo Intruder.

> [!warning]+ La columna `Length` miente más de lo que parece
> Ordenar por longitud es el reflejo correcto, pero tiene dos trampas. Una respuesta **comprimida** o con *chunked encoding* puede variar de tamaño sin que cambie el contenido, y una página de error personalizada puede medir exactamente lo mismo que una de éxito. <mark style="background: #8000E1A6;">Cuando la longitud no discrimina, añade una columna con `Grep - Extract`</mark> sobre un fragmento que sí cambie, o compara dos respuestas concretas con `Comparer`. Lo mismo aplica al tiempo: una latencia alta puede ser el objetivo pensando, o tu red.

# ZAP Fuzzer

La gran ventaja de ZAP: <mark style="background: #FFB86CA6;">su fuzzer no tiene throttling</mark>, así que de gratis a gratis supera al Intruder Community. Clic derecho sobre la petición → `Attack > Fuzz`. Conceptos paralelos:

- **Fuzz Location**: como las *positions*, seleccionas la palabra y `Add` (marca verde).
- **Payloads**: `File` (tu wordlist), `File Fuzzers` (wordlists integradas, p. ej. `dirbuster`), `Numberzz` (secuencias). No necesitas traer wordlist propia.
- **Processors**: transforma cada payload — Base64, MD5/SHA, URL encode, prefix/postfix, o un `Script` propio.
- **Options**: hilos concurrentes (`20` para ir rápido) y estrategia `Depth first` (todas las pass de un user antes de pasar al siguiente) vs `Breadth first`.

Ordenas por código de respuesta; el `200` con payload `skills` revela `/skills/`. Otros indicadores de acierto: **tamaño** de respuesta distinto (página diferente) o **RTT** alto (clave para [[08 - Extracción de datos time-based|SQLi time-based]]).

> [!important]+ Cuándo proxy-fuzzer y cuándo CLI
> <mark style="background: #8000E1A6;">Regla práctica</mark>: fuzzing **masivo** de contenido/directorios → `ffuf` en CLI (rapidísimo). Fuzzing que necesita la **petición exacta** con su estado (cookies de sesión, CSRF token, cabeceras, flujo multistep) → Intruder/ZAP Fuzzer, porque parten de la petición real capturada. Y si pagas Pro, Intruder une lo mejor de ambos.

> [!info]+ Fuentes
> - [PortSwigger — Burp Intruder](https://portswigger.net/burp/documentation/desktop/tools/intruder) · [attack types](https://portswigger.net/burp/documentation/desktop/tools/intruder/configure-attack/attack-types)
> - [ZAP — Fuzzer](https://www.zaproxy.org/docs/desktop/addons/fuzzer/)
