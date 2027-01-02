---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - CSRF
  - CORS
  - Tipo/Arsenal
Descripción: "El set real: XSRFProbe v3 con su matriz de 28 tests mapeada a cada nota del sub-tema, Corsy para el barrido, y por qué Repeater sigue siendo insustituible"
Fecha de actualización: 2026-12-17
Nota previa: "[[10 - Detección y telemetría de CSRF]]"
Nota siguiente: "[[12 - Playbook de CSRF y CORS]]"
Area: "[[CSRF.base|CSRF]]"
---

A diferencia de la [[15 - Arsenal de herramientas para NoSQL|NoSQLi]], aquí sí hay una herramienta dedicada viva y seria. El reparto de 2026:

| Herramienta | Estado verificado | Para qué |
| - | - | - |
| [**XSRFProbe**](https://github.com/0xInfection/XSRFProbe) | <mark style="background: #FF5582A6;">**v3.0.0, jul-2026**</mark> — reescrita de cero | Auditoría CSRF completa: 28 tests con ID, PoC y análisis de token |
| [Corsy](https://github.com/s0md3v/Corsy) | Último push **sep-2022**, release `1.0-rc` de ene-2021 | Barrido CORS a escala; sigue funcionando |
| [CORScanner](https://github.com/chenjj/CORScanner) | Último push **nov-2021**, `1.0.1` de abr-2021 | Alternativa multihilo; mismo nivel de abandono |
| [CSPTBurpExtension](https://github.com/doyensec/CSPTBurpExtension) | `v1`, jul-2024 (una sola release) | Única herramienta para [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF\|CSPT2CSRF]] |
| Burp Repeater + Clickbandit | — | Confirmación manual y PoC de clickjacking |

# XSRFProbe v3: la matriz de tests

<mark style="background: #ADCCFFA6;">Lo que hace útil a la v3 no es que escanee, sino que cada test tiene un **identificador** que aparece en consola y en el campo `test_id` del JSON</mark>, así que cada hallazgo se traza al test exacto que lo produjo. Y esa matriz cubre, casi punto por punto, lo que enseñan las notas de este sub-tema:

| ID | Qué comprueba | Nota del sub-tema |
| - | - | - |
| `D1` | No hay token anti-CSRF | [[01 - Fundamentos y defensas de CSRF\|01]] |
| <mark style="background: #FFB86CA6;">`D2`</mark> | **El formulario de login no lleva token** | [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Login CSRF: el ataque al revés\|07]] |
| `T2` | La validación depende del método (`GET` ↔ `POST`) | [[05 - Bypass de SameSite y defensas de cabecera\|05]] |
| `T3` / `T7` | El token se puede omitir / aceptar vacío | [[06 - Tokens CSRF débiles y CSRF con JSON\|06]] |
| `T4` | El token no está atado a la sesión (replay entre sesiones) | 06 |
| `T5` | El token está atado a una cookie que no es la de sesión (`csrfKey`) | [[04 - Bypass de tokens CSRF vía CORS\|04]] |
| `T6` | *Double-submit cookie* ingenuo (cookie == cuerpo, sin binding) | 06 |
| `T8` | El token en cabecera personalizada se puede omitir o forjar | 06 |
| <mark style="background: #FFB86CA6;">`M1` / `M2`</mark> | **Method override** por `_method` y por `X-HTTP-Method-Override` | [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Method override: revivir el `POST` desde un `GET`\|07]] |
| `M4` | Bypass de validación cambiando el `Content-Type` | 06 |
| `R0` / `R1` | `Referer` no validado / bypass omitiéndolo | 05 |
| `R2a`/`R2b`/`R2c` | Bypass del regex de `Referer`: como subdominio, en la query, en la ruta | 05 |
| `O1`/`O2`/`O3` | Bypass de `Origin`: `null`, truco de subdominio, omitiendo la cabecera | [[03 - CORS Misconfigurations\|03]] |
| <mark style="background: #FF5582A6;">`S2`/`S3`/`S4`</mark> | **Bypass de `SameSite`**: redirect client-side, XSS en subdominio hermano, refresco de cookie / flujo OAuth | 05 |
| `C1` / `C2` | Postura de cookie: atributo `SameSite` y su ausencia | 01 |
| `E1` / `A1` | Token con encoding débil / predictibilidad post-escaneo | 06 |

Dos detalles que deciden si un test llega a ejecutarse:

- <mark style="background: #8000E1A6;">Los tests `S*` exigen el navegador headless</mark> (`--browser`), porque un bypass de `SameSite` solo se puede demostrar en un navegador real que aplique la política. Sin ese flag, la familia entera se salta en silencio.
- Los `T*`/`M*`/`R*`/`O*` dependen del motor de *diffing* de respuestas: si el endpoint no produce una diferencia observable, el test no concluye. Es la misma calibración de oráculo que en cualquier detección a ciegas.

## Uso real

```shell-session
# Reconocimiento inicial: rastrear el sitio y auditar los formularios que encuentre
$ xsrfprobe -u https://target.htb --crawl --max-depth 3 --max-urls 50 \
      --cookie "session=eyJ..." --random-agent --delay 1 --json informe.json

# Solo el endpoint que ya sabes que importa, sin rastreo ni PoC automático
$ xsrfprobe -u https://target.htb/account/email --cookie "session=..." --skip-poc --verbose

# Con navegador headless: habilita la familia S* (los bypass de SameSite)
$ xsrfprobe -u https://target.htb --cookie "session=..." \
      --browser --geckodriver-path /usr/local/bin/geckodriver --browser-timeout 30

# Forzar los tests de cabecera aunque el diffing no los considere concluyentes
$ xsrfprobe -u https://target.htb/api/profile --cookie "session=..." --force-header-tests

# Validar automáticamente que el PoC generado funciona de verdad
$ xsrfprobe -u https://target.htb/account/email --cookie "session=..." --auto-validate-poc
```

Los flags que cambian el resultado, no solo la verbosidad:

| Flag | Por qué importa |
| - | - |
| `--cookie` | <mark style="background: #FF5582A6;">Sin sesión no hay CSRF que probar</mark>. Es el error número uno: lanzar la herramienta sin autenticar y concluir que no hay nada |
| `--browser` + `--geckodriver-path` | Desbloquea `S2`/`S3`/`S4`; sin esto no se auditan los bypass de `SameSite` |
| `--delay` / `--timeout` | Cada test fallido es una línea de log; el *rate limit* y el ruido se controlan aquí ([[10 - Detección y telemetría de CSRF\|nota 10]]) |
| `--skip-poc` / `--no-form-submit` | <mark style="background: #FFB8EBA6;">**Imprescindibles en producción**</mark>: sin ellos la herramienta **envía** los formularios que encuentra, es decir, ejecuta las acciones |
| `--auto-validate-poc` | Confirma el PoC antes de reportarlo — ejecuta la acción, así que solo contra una cuenta propia |
| `--enum-subdomains` | Alimenta `S3` (XSS en subdominio hermano) y el bypass de `Referer` por subdominio |
| `--exclude` | Sacar del rastreo `/logout`, `/delete` y cualquier ruta destructiva |

> [!danger]+ Esta herramienta no es de solo lectura
> <mark style="background: #FF5582A6;">`--auto-validate-poc` y el envío de formularios **ejecutan las acciones** que están probando</mark>: cambian emails, borran recursos, cierran sesiones. Contra cualquier objetivo que no sea tuyo, la primera pasada va con `--skip-poc --no-form-submit --exclude "/logout,/delete"` y la validación se hace a mano sobre una cuenta de prueba. Es la misma advertencia que en la [[10 - Detección y telemetría de CSRF#El PoC de CSRF es irreversible por definición|nota de detección]], y aquí con más motivo porque la herramienta rastrea y toca endpoints que no elegiste.

# Corsy y el barrido de CORS

Corsy prueba las misconfiguraciones conocidas (reflejo de origen, `null`, prefijo/sufijo, pre-dominio) sobre una URL o una lista. Su CLI es minúscula y conviene conocerla entera porque la documentación es escasa:

```shell-session
# Un objetivo
$ python3 corsy.py -u https://target.htb/api/me

# Una lista de subdominios ya descubiertos, con hilos y delay
$ python3 corsy.py -i subdominios.txt -t 10 -d 0.5 -o corsy.json

# Autenticado: sin la cookie, un endpoint privado responde 401 y no se evalúa nada
$ python3 corsy.py -u https://target.htb/api/me --headers "Cookie: session=eyJ..."
```

| Flag | Qué hace |
| - | - |
| `-u` / `-i` | URL única / fichero de URLs o subdominios |
| `-t` | Hilos (por defecto **2** — súbelo para barridos grandes) |
| `-d` | Delay entre peticiones |
| `-o` | Salida JSON |
| `--headers` | <mark style="background: #FFB86CA6;">Cabeceras adicionales — aquí va la cookie de sesión</mark> |

<mark style="background: #8000E1A6;">El `--headers` con la cookie es lo que separa un barrido inútil de uno útil</mark>: una misconfiguración de CORS solo importa si el endpoint devuelve datos autenticados, y sin sesión ninguno los devuelve. Un Corsy sin cookie reporta "no vulnerable" en endpoints que sí lo son.

Encadenado con el pipeline habitual de reconocimiento:

```shell-session
$ subfinder -d target.htb -silent | httpx -silent -mc 200 > vivos.txt
$ python3 corsy.py -i vivos.txt -t 10 -o corsy.json
$ jq -r '.[] | select(.acac == "true") | .url' corsy.json   # los que reflejan CON credenciales
```

> [!warning]+ El escáner confirma el reflejo, tú confirmas el impacto
> Un escáner marca que el origen se refleja, pero <mark style="background: #FF5582A6;">el impacto depende de **qué** datos hay tras el endpoint y de si la cookie es `SameSite=None`</mark>. Una misconfig sobre un endpoint público sin datos es *informational*; la misma sobre `/api/me` con `SameSite=None` es *high*. Y el salto de severidad real está en la [[03 - CORS Misconfigurations#5. Envenenamiento de caché por falta de `Vary: Origin`|falta de `Vary: Origin`]], que ningún escáner de esta lista comprueba: ahí hay que mirar la cabecera a mano.

# CSPT2CSRF: la extensión de Doyensec

La única herramienta que existe para esta clase. No escanea: **marca** en Burp las peticiones cuyo path contiene un segmento que podría venir de entrada del usuario, que es el 90 % del trabajo de encontrar el sink.

```shell-session
$ git clone https://github.com/doyensec/CSPTBurpExtension
# Burp → Extensions → Add → Python/Jython → cargar la extensión
```

Se complementa con dos cosas del mismo equipo: **reglas de Semgrep** para revisión de código y un **filtro Bambda** para la vista de proxy de Burp. En revisión de fuente, el patrón a buscar es una variable sin validar dentro de un template literal de ruta — `fetch(\`/api/${id}/x\`)`.

# Lo que solo se hace a mano

| Tarea | Por qué no hay herramienta |
| - | - |
| Entender la **lógica exacta** de validación de `Origin` | Requiere probar prefijo, sufijo, subdominio, `null` y ver cuál pasa — y razonar por qué |
| [[03 - CORS Misconfigurations#5. Envenenamiento de caché por falta de `Vary: Origin`\|Envenenamiento de caché]] | Exige dos peticiones correlacionadas y leer `Age` |
| [[08 - Clickjacking#DoubleClickjacking: el ataque que no usa iframe\|DoubleClickjacking]] | Es un ataque de temporización de interfaz; no hay petición que firmar |
| Verificar [[09 - Fetch Metadata y el diseño anti-CSRF de 2026\|Fetch Metadata]] | Quitar `Sec-Fetch-Site` y `Origin` en Repeater y comparar |
| Valorar el **impacto** | Ninguna herramienta sabe qué vale el endpoint que acabas de romper |

Piezas de apoyo en Burp: **Repeater** para todo lo anterior, **Param Miner** para descubrir cabeceras y parámetros ocultos que disparen un reflejo, **Clickbandit** para generar el PoC de clickjacking, y **Collaborator** o `interactsh` para recibir la exfiltración con TLS válido sin montar tu propio [[00 - Primitivas y entorno de explotación|servidor]].

# Flujo de referencia

```text
subfinder + httpx            → superficie
   ↓
Corsy -i vivos.txt --headers → candidatos CORS (con cookie, o no sirve)
   ↓
XSRFProbe --skip-poc --no-form-submit → matriz de 28 tests, por ID
   ↓
Burp Repeater                → confirmar lógica, Vary: Origin, Fetch Metadata
   ↓
CSPTBurpExtension            → sinks de CSPT2CSRF en el bundle
   ↓
PoC a mano / Clickbandit     → demostrar impacto en cuenta propia
```

> [!info]+ Fuentes
> - Estado de mantenimiento verificado contra la API de GitHub (`pushed_at` y `releases/latest`) el 2026-12-17.
> - Matriz de tests y flags de [XSRFProbe](https://github.com/0xInfection/XSRFProbe) leídos de su `README.md` y de `xsrfprobe/core/options.py`; flags de [Corsy](https://github.com/s0md3v/Corsy) de su `corsy.py`.
> - [CSPTBurpExtension](https://github.com/doyensec/CSPTBurpExtension) · [Param Miner](https://github.com/PortSwigger/param-miner) · [Burp Clickbandit](https://portswigger.net/burp/documentation/desktop/tools/clickbandit)
