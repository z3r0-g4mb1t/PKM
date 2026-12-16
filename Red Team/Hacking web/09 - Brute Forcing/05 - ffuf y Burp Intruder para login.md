---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Brute-Forcing
Descripción: "El brute force de login web real: ffuf con control total de la petición y Burp Intruder con recursive grep para los tokens CSRF rotativos que tumban a Hydra"
Fecha de actualización: 2026-12-10
Nota previa: "[[04 - Medusa]]"
Nota siguiente: "[[06 - Fingerprinting del control anti-fuerza-bruta]]"
Area: "[[Brute Forcing.base|Brute Forcing]]"
---
Contra un formulario web, [[03 - Hydra|Hydra]] y [[04 - Medusa|Medusa]] se quedan cortos: no leen tokens que cambian por petición ni siguen flujos de varios pasos. <mark style="background: #ADCCFFA6;">Las dos herramientas que de verdad usas para brute-forcear un login web son `ffuf` y Burp Intruder</mark>, porque te dan control total sobre la petición y, en el caso de Burp, sobre el token dinámico. Esta nota cubre las dos y el patrón que resuelve el CSRF rotativo.

# `ffuf`: el fuzzer que ya usas, apuntando al login

`ffuf` es el mismo fuzzer del [[15 - Introducción al web fuzzing|recon]], pero en vez de rutas fuzzea credenciales. Su ventaja sobre Hydra es el control total de la petición y los **filtros de respuesta**: decides exactamente qué cuenta como éxito.

**Dos wordlists, modo clusterbomb** (todas las combinaciones usuario×contraseña):

```shell-session
$ ffuf -u https://target/login -X POST \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    -d 'username=UF&password=PF' \
    -w users.txt:UF -w passwords.txt:PF \
    -mode clusterbomb -fr 'Invalid credentials'
```

Lo mismo partiendo de una petición guardada de Burp (más fiable: copia cabeceras, cookies y cuerpo exactos):

```shell-session
$ ffuf -request login.req -request-proto https \
    -mode clusterbomb -w users.txt:UF -w passwords.txt:PF -fr 'Invalid credentials'
```

Las piezas que importan:

| Pieza | Para qué |
| - | - |
| `-mode clusterbomb` | Todas las combinaciones (user×pass) |
| `-mode pitchfork` | Empareja línea a línea — para listas `user:pass` ya alineadas (credential stuffing) |
| `-fr 'Invalid'` | **Filtra** (oculta) las respuestas de fallo; lo que queda es candidato |
| `-fc 401` / `-mc 200,302` | Filtra/matchea por **código** — cuando el éxito es un redirect |
| `-fs 1234` / `-fw N` | Filtra por tamaño o número de palabras — cuando fallo y éxito solo difieren en longitud |
| `-rate N` / `-p 0.1-2` | Limita la tasa / añade *delay* con jitter contra el rate limiting |

<mark style="background: #FF5582A6;">El arte está en elegir bien el discriminante</mark> (`-fr`, `-fc`, `-fs`): si el login devuelve siempre `200` y solo cambia una frase, filtras por esa frase; si cambia el tamaño, por tamaño. Elegir mal produce falsos positivos o negativos masivos — verifica siempre a mano la credencial "encontrada".

# Burp Intruder: cuando controlas desde la GUI

Intruder es el equivalente en Burp, con dos modos que replican a ffuf:

- **Cluster bomb**: dos payload sets (usuario y contraseña), todas las combinaciones.
- **Pitchfork**: dos sets en paralelo, posición a posición (combos alineados).

Se marca la posición del payload (`§user§`, `§pass§`), se cargan las listas, y en la pestaña de resultados se ordena por **Status / Length** para que el acierto (status o tamaño distinto) salte a la vista. <mark style="background: #FFB8EBA6;">Intruder de la versión Community va *throttled* (lento a propósito)</mark>; para volumen real se usa Turbo Intruder (ver abajo) o Burp Pro.

# El problema que lo cambia todo: el token CSRF rotativo

Casi todo login moderno incrusta un token anti-CSRF que **cambia en cada carga** de la página. Hydra, Medusa y un `ffuf` ingenuo mandan siempre el mismo token (o ninguno), así que <mark style="background: #8000E1A6;">**todos** los intentos fallan con "token inválido" — un falso negativo que parece "ninguna credencial funciona"</mark>. La trampa clásica del brute force web.

```http
POST /login HTTP/1.1
Content-Type: application/x-www-form-urlencoded

username=admin&password=PASS&csrf_token=a1b2c3d4e5...   <- cambia cada vez
```

Para cada intento hay que: (1) pedir la página de login, (2) extraer el token fresco de la respuesta, (3) enviarlo junto con la credencial. Tres salidas profesionales:

## 1. Burp Intruder con *recursive grep* (lo estándar)

Modo **Pitchfork**. Un payload set es la contraseña; el otro es de tipo *Recursive grep*, configurado para extraer el token de la respuesta **anterior** y reinyectarlo en la petición siguiente. Se define el patrón de extracción (el valor entre `name="csrf_token" value="` y `"`) y Burp encadena petición→token→petición automáticamente. Es la herramienta de referencia para esto.

## 2. Turbo Intruder (volumen + token)

La extensión [Turbo Intruder](https://github.com/PortSwigger/turbo-intruder) usa un script Python para definir el ataque: en el mismo script puedes hacer la petición `GET` previa, scrapear el token y enviarlo en el `POST`. Además alcanza miles de peticiones/seg y hace el *single-packet attack* HTTP/2 que explotan las [[07 - Defensas anti-fuerza-bruta|race conditions]] anti-lockout.

## 3. Un script con `requests.Session()`

Cuando nada encaja (flujo multi-paso, firma HMAC, cabecera calculada), el control total es un script:

```python
import re, requests

s = requests.Session()
for pw in open("passwords.txt"):
    pw = pw.strip()
    page = s.get("https://target/login").text
    token = re.search(r'name="csrf_token" value="([^"]+)"', page).group(1)
    r = s.post("https://target/login",
               data={"username": "admin", "password": pw, "csrf_token": token})
    if "Invalid" not in r.text:
        print("FOUND:", pw); break
```

`requests.Session()` mantiene cookies y estado entre la `GET` y el `POST`, que es justo lo que el token necesita para validarse. <mark style="background: #FFB86CA6;">`patator` empaqueta este patrón (pre-petición + scrape + envío) como herramienta</mark>, sin escribir el bucle — ver [[09 - Arsenal de herramientas para Brute Forcing]].

> [!warning]+ Verifica, limita y no asumas "sin protección"
> Dos errores caros: (1) dar por buena una credencial que ffuf/Intruder marcó sin **probarla a mano** — un discriminante mal puesto inventa aciertos; (2) concluir "no hay rate limiting" porque la primera ráfaga pasó, cuando en realidad hay *shadow throttling* o un lockout que salta a los 5 intentos. Antes de atacar en serio, caracteriza el control: [[06 - Fingerprinting del control anti-fuerza-bruta]].

> [!info]+ Fuentes
> - [ffuf — repositorio oficial](https://github.com/ffuf/ffuf) · [brute force de login POST con ffuf (ACCEIS)](https://www.acceis.fr/brute-force-http-post-form-with-ffuf/)
> - [PortSwigger — Burp Intruder: recursive grep payloads](https://portswigger.net/burp/documentation/desktop/tools/intruder/configure-attack/payload-types#recursive-grep) · [Turbo Intruder](https://github.com/PortSwigger/turbo-intruder)
