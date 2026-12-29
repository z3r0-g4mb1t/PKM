---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - XSS
  - Tipo/Arsenal
Descripción: "El pipeline de hunting de XSS a escala: qué hace cada herramienta, con qué flags, qué devuelve y dónde falla"
Fecha de actualización: 2026-12-29
Nota previa: "[[07 - Evasión y ofuscación de XSS]]"
Nota siguiente: "[[09 - Defacing]]"
Area: "[[XSS.base|XSS]]"
---
Buscar XSS a mano en un programa con miles de endpoints no escala. <mark style="background: #ADCCFFA6;">El hunting a escala es un *pipeline* de cuatro fases: mapear la superficie → filtrar qué parámetros reflejan → confirmar ejecución → cubrir DOM y blind</mark>. Cada fase reduce el universo de prueba un orden de magnitud, y lo que llega al final se verifica a mano.

```text
gau/katana/Arjun   →   kxss/Gxss   →   Dalfox   →   verificación manual
  (superficie)         (reflejo)      (ejecución)
                                     ↘ DOM Invader / Eval Villain   (DOM)
                                     ↘ ezXSS / interactsh            (blind)
```

# 1. Mapear la superficie

## `gau` y `waybackurls` — URLs históricas

Vuelcan URLs que archivos públicos (Wayback Machine, Common Crawl, URLScan, AlienVault OTX) han visto para un dominio. <mark style="background: #FFB86CA6;">El valor está en los parámetros **olvidados**</mark>: endpoints que ya no están enlazados en la web actual pero siguen vivos en el servidor, y que por tanto nadie ha auditado desde entonces.

```shell-session
$ gau --subs --threads 10 target.htb | tee urls.txt
$ cat urls.txt | grep '=' | qsreplace FUZZ | sort -u > params.txt
```

`--subs` incluye subdominios; `qsreplace FUZZ` normaliza todos los valores a la misma palabra, lo que colapsa cientos de URLs que solo difieren en el valor del parámetro en una sola entrada única. Sin ese paso, la lista tiene un 90 % de duplicados funcionales.

> [!warning]+ Lo que `gau` no te dice
> Devuelve URLs que **existieron**, no que funcionen. Espera un porcentaje alto de `404`. Pásalo por `httpx` antes de fuzzear para no gastar peticiones: `cat urls.txt | httpx -mc 200,301,302,403 -silent`.

## `katana` — crawler que entiende JavaScript

Un crawler clásico sigue `<a href>`. `katana` además parsea el JavaScript y extrae endpoints que solo existen dentro del bundle — exactamente donde vive la API de una SPA.

```shell-session
$ katana -u https://target.htb -jc -kf all -d 3 -c 20 -o katana.txt
```

`-jc` activa el *JavaScript crawling* (el flag que lo diferencia de cualquier otro crawler), `-kf all` sigue los ficheros conocidos (`robots.txt`, `sitemap.xml`), `-d 3` limita la profundidad y `-c 20` la concurrencia. Para autenticado, `-H "Cookie: session=..."`.

## `Arjun` y `x8` — parámetros ocultos

Descubren parámetros que **no** aparecen en ninguna URL ni en el HTML: se prueban por diccionario y se detecta el que cambia la respuesta. <mark style="background: #FF5582A6;">Un parámetro sin documentar es casi siempre el que nadie ha auditado</mark> (`?debug=`, `?preview=`, `?template=`, `?callback=`).

```shell-session
$ arjun -u https://target.htb/search -m GET -t 10 -oJ arjun.json
$ x8 -u https://target.htb/search -w params.txt -X GET POST --output found.txt
```

`Arjun` es más cómodo (trae su propio diccionario y detecta el método); `x8` es mucho más rápido en superficies grandes y permite probar varios métodos a la vez. La señal en ambos es la misma: una diferencia estable en la respuesta al añadir el parámetro.

> [!important]+ La superficie no son solo parámetros de URL
> Ninguna de estas herramientas cubre cabeceras, fragmentos, nombres de fichero ni campos de perfil. <mark style="background: #FFB8EBA6;">Cubren una parte; el resto exige mirar el tráfico en el proxy</mark> con la lista de superficies de [[05 - Descubrimiento de XSS]] delante. **Param Miner** (Burp) es la pieza que cubre el hueco de las cabeceras ocultas.

# 2. Filtrar reflejos

De cientos de parámetros, solo unos pocos reflejan la entrada **y** dejan pasar caracteres de ruptura de contexto. Filtrar esto antes de lanzar un escáner es lo que hace viable el pipeline.

```shell-session
$ cat params.txt | kxss | tee reflected.txt
$ cat params.txt | Gxss -c 50 -p xss1
```

`kxss` (de `tomnomnom`) inyecta un marcador y reporta, por parámetro, **qué caracteres especiales sobreviven sin escapar** (`" ' < > ( )`). `Gxss` hace lo propio con concurrencia configurable (`-c`) y marcador personalizado (`-p`).

> [!warning]+ Confirman reflejo, no XSS
> <mark style="background: #FF5582A6;">`kxss` y `Gxss` no dicen que haya XSS</mark>: dicen que un parámetro se refleja y que ciertos caracteres no se escapan. Es el filtro previo. Un parámetro que refleja `<` y `>` sin escapar es un candidato con muy alta probabilidad; uno que solo refleja el texto es casi siempre un no.

# 3. Confirmar la ejecución

## `Dalfox` — el estándar actual

<mark style="background: #ADCCFFA6;">`Dalfox` analiza el contexto del reflejo, genera payloads adaptados a ese contexto, verifica la ejecución con un navegador headless y trae callback de blind integrado</mark>. Es lo que de verdad se usa hoy, y la diferencia con un escáner genérico es el análisis de contexto.

```shell-session
# Pipeline: lo que salió del filtro de reflejos
$ cat reflected.txt | dalfox pipe --waf-evasion --skip-bav --worker 50 -o dalfox.txt

# Un objetivo concreto, con sesión y callback de blind
$ dalfox url "https://target.htb/search?q=FUZZ" \
    -H "Cookie: session=..." \
    -b https://tu-id.oast.pro \
    --custom-payload payloads.txt --follow-redirects
```

Los flags que importan:

| Flag | Qué hace |
| - | - |
| `--waf-evasion` | Aplica las codificaciones de [[07 - Evasión y ofuscación de XSS\|evasión]] automáticamente |
| `--skip-bav` | Omite las comprobaciones de *Basic Another Vulnerability* (SQLi, SSTI): mucho más rápido y menos ruidoso si solo buscas XSS |
| `-b <url>` | Blind XSS: inyecta además un payload que llama a ese receptor |
| `--worker N` | Concurrencia. Bájalo si hay rate limiting |
| `--custom-payload` | Tus propios payloads, los que el WAF del objetivo no conoce |
| `--deep-domxss` | Análisis más agresivo de sinks del DOM |

Lo valioso de su salida es el bloque `[POC]`, que incluye la URL exacta reproducible y el tipo de verificación (`[V]` verificado con navegador, `[R]` solo reflejado). <mark style="background: #FFB8EBA6;">Reporta solo los `[V]`, y aun así reprodúcelos a mano</mark>.

## `nuclei` — XSS conocidos, no XSS nuevos

`nuclei` no descubre XSS por análisis de contexto: comprueba patrones y CVE concretos. Es la herramienta para barrer muchos hosts buscando lo ya conocido, no para encontrar un bug nuevo en un objetivo.

```shell-session
$ nuclei -l hosts.txt -tags xss,dom -severity medium,high,critical -rl 50
```

`-rl 50` limita a 50 peticiones por segundo, que es la diferencia entre un escaneo y un baneo.

## `XSStrike`

Genera payloads analizando el contexto y el comportamiento del filtro, con buen rendimiento en casos manuales donde hay un WAF y quieres ver qué pasa. Más lento y menos mantenido que `Dalfox`; útil como segunda opinión sobre un parámetro concreto.

```shell-session
$ python xsstrike.py -u "https://target.htb/search?q=test" --crawl --blind
```

# 4. DOM XSS

Los escáneros de reflejo no ven el DOM XSS: el payload no aparece en la respuesta del servidor. Hace falta instrumentar el navegador.

- <mark style="background: #FFB86CA6;">**DOM Invader**</mark> (en el navegador de [[Burp Suite]]): engancha sources y sinks, y te muestra qué entrada llega a qué sink **con la pila de llamadas**. Flujo real: activarlo, poner un canario en el campo *Inject canary*, navegar por la aplicación y revisar la pestaña `DOM`. Trae además detección automática de [[09 - Prototype Pollution hacia XSS|prototype pollution]] y de [[08 - DOM Clobbering|clobbering]]. Es la herramienta decisiva del tema.
- **Eval Villain** (extensión de Firefox, de Doyensec): equivalente ligero; engancha `eval`, `innerHTML`, `document.write` y avisa en consola cuando reciben datos que controlas, mostrando las transformaciones intermedias. Muy cómodo para [[14 - Client-Side Path Traversal (CSPT)|CSPT]].
- Para revisión estática, recupera los *sourcemaps* si están publicados y busca los sinks con los `grep` de [[05 - Descubrimiento de XSS]]. Sobre un bundle minificado sin sourcemap, el análisis dinámico gana siempre.

# 5. Blind XSS

El detalle completo está en [[06 - Blind XSS]]; el instrumental, resumido:

```shell-session
# Receptor completo (cookies, DOM, captura, localStorage)
$ docker compose up -d        # xsshunter-express

# Solo callback, sin montar nada
$ interactsh-client -v
```

`xsshunter-express` y `ezXSS` dan el informe completo; `interactsh` y *Burp Collaborator* solo el callback, que es lo que necesitas cuando basta confirmar ejecución o cuando quieres la señal **DNS** que atraviesa una CSP restrictiva.

# 6. Forjar y ofuscar payloads

- <mark style="background: #ADCCFFA6;">**Hackvertor**</mark> (extensión de Burp, de Gareth Heyes): aplica codificaciones con etiquetas inline **dentro** de la petición en Repeater, de modo que iteras variantes sin recodificar a mano. Se escribe el payload envuelto en etiquetas y Burp lo transforma al enviar:
  ```text
  <@base64>alert(1)<@/base64>
  <@hex_entities><svg onload=alert(1)><@/hex_entities>
  <@urlencode><@dec_entities>alert(1)<@/dec_entities><@/urlencode>
  ```
  Las etiquetas se **anidan**, que es justo lo que hace falta para la doble codificación de [[07 - Evasión y ofuscación de XSS|el modelo de capas]]. Es la herramienta que convierte el bypass de WAF de media hora en dos minutos.
- **CyberChef**: para construir y verificar cadenas de transformación fuera de Burp, y para decodificar lo que recibas del callback.
- **Burp Scanner** (Pro): su escáner activo cubre los tres tipos y su análisis de contexto es mejor que el del open-source cuando hay filtros de por medio. Como siempre, confirma a mano.

> [!important]+ Ninguna herramienta razona sobre el impacto
> Todo el pipeline anterior termina en "esto ejecuta JavaScript". <mark style="background: #FF5582A6;">Lo que decide el valor del hallazgo —qué puede hacer una sesión en ese origen, si hay vector de entrega sin interacción, si el dato se cachea— no lo calcula ninguna herramienta</mark>. Esa parte es [[00 - Introducción a XSS|razonamiento sobre el origen]] y [[02 - XSS Reflejado|sobre la entrega]], y es donde está la diferencia entre un informe de `low` y uno de `critical`.

Con la vulnerabilidad confirmada, pasamos a explotarla. El primer ataque, el más simple y el que sirve de prueba visual, es el `defacing`: [[09 - Defacing]].

> [!info]+ Fuentes y repos
> - [Dalfox](https://github.com/hahwul/dalfox) · [XSStrike](https://github.com/s0md3v/XSStrike) · [nuclei](https://github.com/projectdiscovery/nuclei)
> - [gau](https://github.com/lc/gau) · [katana](https://github.com/projectdiscovery/katana) · [Arjun](https://github.com/s0md3v/Arjun) · [x8](https://github.com/Sh1Yo/x8) · [httpx](https://github.com/projectdiscovery/httpx)
> - [kxss](https://github.com/tomnomnom/hacks/tree/master/kxss) · [Gxss](https://github.com/KathanP19/Gxss) · [qsreplace](https://github.com/tomnomnom/qsreplace)
> - [Hackvertor](https://github.com/hackvertor/hackvertor) · [Eval Villain](https://github.com/doyensec/eval_villain) · [Param Miner](https://github.com/PortSwigger/param-miner)

> [!info]+ El procedimiento completo
> El **orden** en que se usan estas herramientas, y en qué punto cada una deja de aportar, está en [[14 - Playbook de XSS]].
