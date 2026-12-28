---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Recon
  - Fuzzing
Descripción: "Evasión de volumen y huella, no de payload: ritmo, jitter, rotación de origen y el User-Agent que te delata antes del primer hallazgo"
Fecha de actualización: 2026-12-28
Nota previa: "[[26 - Escaneo dirigido con nuclei]]"
Nota siguiente: "[[28 - Origen real tras WAF, CDN y balanceadores]]"
Area: "[[Reconocimiento Web.base|Reconocimiento Web]]"
---

Antes de evadir conviene saber **qué se registra**, que es menos de lo que parece y distinto de lo que se supone ([[35 - Telemetría del recon - qué ve el defensor|la telemetría del recon]]). Dicho eso: el recon y el fuzzing a escala generan **mucho** tráfico, y eso choca de frente con las defensas perimetrales: WAFs, *rate limiting* y baneo de IP. <mark style="background: #ADCCFFA6;">La evasión en esta fase no es de payload —eso pertenece a cada vulnerabilidad— sino de **volumen y huella**</mark>: cómo lanzar miles de peticiones sin que te corten ni te delaten. Esta nota reúne la doctrina que en el resto del sub-tema aparece como avisos sueltos ([[09 - Fingerprinting web|fingerprinting]], [[17 - Fuzzing de directorios y archivos|dirs]], [[18 - Fuzzing recursivo|recursivo]], [[26 - Escaneo dirigido con nuclei|nuclei]]).

# Primero, identificar la defensa

No se evade a ciegas. Antes de subir el ritmo, determina qué hay enfrente:

- **`wafw00f`** para confirmar y *fingerprintear* el WAF (parte del [[09 - Fingerprinting web|fingerprinting]]).
- **Lee las respuestas**: un `403`/`406` súbito = WAF; un `429 Too Many Requests` = rate-limit; un *captcha* o un *tarpitting* (respuestas que se ralentizan) = protección anti-automatización. <mark style="background: #FF5582A6;">Cada síntoma pide una contramedida distinta</mark>: el `429` se trata bajando ritmo o rotando IP; el `403` del WAF, cambiando la huella de la petición.

# Control de ritmo

La primera palanca, y la que más baneos evita, es **bajar y aleatorizar** el volumen:

| Herramienta | Limitar ritmo | Concurrencia | Jitter / delay |
| - | - | - | - |
| `ffuf` | `-rate 50` | `-t 10` | `-p 0.1-2.0` (delay aleatorio) |
| `feroxbuster` | `--rate-limit 50` | `-t 10` | `--rate-limit` + scan-limit |
| `nuclei` | `-rl 50` | `-c 10` | — |

<mark style="background: #FFB8EBA6;">El `jitter` (delay aleatorio entre peticiones) es clave</mark>: un patrón de peticiones perfectamente regular grita "bot". `ffuf -p 0.1-2.0` introduce una pausa variable que imita tráfico humano y diluye la firma temporal.

# Lo que `-p` hace de verdad, y los tres errores de ritmo

El flag de retardo de `ffuf` está documentado como *"Seconds of `delay` between requests, or a range of random delay. For example `0.1` or `0.1-2.0`"*. <mark style="background: #ADCCFFA6;">Un valor único es un retardo fijo; un rango es un retardo aleatorio dentro de él</mark> — y solo el segundo sirve de evasión, porque un intervalo constante es una firma tan buena como un `User-Agent`.

Tres errores que cuestan el acceso:

| Error | Por qué falla | Qué hacer |
| - | - | - |
| Subir `-rate` pero dejar `-t 40` | <mark style="background: #FFB8EBA6;">`-rate` limita peticiones por segundo, `-t` limita hilos concurrentes</mark>. Con 40 hilos llegan 40 conexiones a la vez aunque el total por segundo sea bajo: el pico es lo que dispara la defensa | Bajar los dos: `-rate 30 -t 5` |
| Poner retardo fijo | El patrón perfectamente regular es más detectable que el volumen | Rango: `-p 0.1-1.5` |
| Reintentar al primer `429` | Reintentar inmediatamente es la señal de bot por excelencia y suele escalar de `429` a baneo | Parar, esperar, y leer `Retry-After` si viene |

> [!important]+ Lee la respuesta antes de reaccionar
> La cabecera `Retry-After` existe precisamente para esto, y muchos rate limiters la envían. <mark style="background: #8000E1A6;">Respetarla no es cortesía: es lo que evita que un límite temporal se convierta en un bloqueo persistente</mark>.
> ```shell-session
> $ curl -sI https://target.htb/api/users | grep -iE 'retry-after|ratelimit|x-rate'
> retry-after: 60
> x-ratelimit-limit: 100
> x-ratelimit-remaining: 0
> ```
> Las cabeceras `X-RateLimit-*` son aún mejores: te dicen el presupuesto **antes** de agotarlo, así que puedes calcular el `-rate` en lugar de descubrirlo a base de baneos.

# Rotación: IP, User-Agent y cabeceras

Cuando el límite es **por IP**, hay que repartir el origen:

- **Rotación de IP real**: `fireprox` levanta un AWS API Gateway que rota la IP de origen en cada petición. <mark style="background: #FF5582A6;">Aviso</mark>: su propio README advierte que usarlo contra sistemas que no son tuyos "probablemente viola la AWS Acceptable Use Policy y puede llevar a la suspensión de tu cuenta AWS" — riesgo real a mitad de un engagement; además AWS publica sus rangos IP, así que un WAF serio bloquea el tráfico de API Gateway en bloque. `fireprox` está sin commits desde abril-2023; el sucesor multi-cloud es <mark style="background: #ADCCFFA6;">`OmniProx`</mark> (Azure/GCP/Cloudflare/Alibaba — no AWS). Alternativa: distribuir el escaneo con `axiom` entre varias VMs efímeras (ver [[14 - Automatización del recon|automatización]]); `--proxy` con una lista de proxies, o `Tor` (lento, último recurso).
- **`X-Forwarded-For` spoofing**: algunos rate-limits y controles de acceso confían en cabeceras de IP de cliente. Inyectar `X-Forwarded-For`/`X-Real-IP` con valores variables a veces salta el contador por IP sin cambiar de origen real. <mark style="background: #8000E1A6;">Barato de probar y sorprendentemente efectivo en backends mal configurados</mark>.
- **Rotación de `User-Agent`**: alternar UAs de navegadores reales reduce el bloqueo por firma.

# La huella de la herramienta

Las herramientas se delatan solas: <mark style="background: #FFB86CA6;">`ffuf` y `nuclei` envían un `User-Agent` por defecto reconocible</mark> (`Fuzz Faster U Fool`, `Nuclei - Open-source...`) que cualquier WAF tiene en su lista negra. Sobrescríbelo siempre con uno realista:

```shell-session
$ ffuf -u https://target.htb/FUZZ -w wordlist.txt -H "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64)" -rate 30 -p 0.1-1.5
```

# Cuándo NO evadir

> [!warning]+ Las reglas del programa mandan sobre el sigilo
> En bug bounty, evadir el rate-limit puede **violar las normas del programa** y costarte la recompensa o el acceso. <mark style="background: #FF5582A6;">Muchos programas piden explícitamente respetar los límites y no usar escaneo agresivo</mark>. La evasión de volumen es para pentest autorizado con objetivo de cobertura, o cuando el programa lo permite. Si las reglas exigen prudencia, baja el ritmo y acepta que el recon tarde más — un baneo te deja sin objetivo, y saltarte las reglas, sin pago.

> [!example]+ Proyecto del catálogo
> La huella que esta nota enseña a esconder es la que cualquier herramienta propia hereda de su cliente HTTP: el [[34 - Estándar de ingeniería del catálogo Python]] fija qué se hace con ella en el tramo Python del catálogo, y el [[35 - Estándar de ingeniería del catálogo Go]] la variante doble (runtime y TLS) que deja un binario Go.

> [!info]+ Fuentes y herramientas
> - [wafw00f](https://github.com/EnableSecurity/wafw00f) · [fireprox](https://github.com/ustayready/fireprox) (AWS API Gateway; abandonado desde 2023) · [OmniProx](https://github.com/ZephrFish/OmniProx) (multi-cloud) · [axiom](https://github.com/pry0cc/axiom)
> - [ffuf wiki](https://github.com/ffuf/ffuf/wiki) (flags `-rate`/`-p`) · [nuclei rate limiting](https://docs.projectdiscovery.io/tools/nuclei/running#rate-limit)

Todo lo anterior asume que hay que pasar **a través** de la defensa. Queda la vía que la hace innecesaria: <mark style="background: #8000E1A6;">si el servidor de origen sigue aceptando conexiones directas, no hay WAF que evadir</mark> — [[28 - Origen real tras WAF, CDN y balanceadores]].
