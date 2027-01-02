---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP
  - HTTP/Cache-Poisoning
  - HTTP/Host-Header
  - HTTP/Session-Puzzling
  - Tipo/Playbook
Descripción: "Las tres ramas del despliegue - caché, cabecera Host y estado de sesión - con el orden de pruebas, los cache busters bien puestos y el criterio de severidad"
Fecha de actualización: 2027-01-01
Nota previa: "[[19 - Evasión de defensas de caché]]"
Nota siguiente: ""
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Las notas anteriores explican cada vector del **despliegue** —caché, proxy inverso, estado de sesión—. Esta es la capa de procedimiento: <mark style="background: #ADCCFFA6;">por qué rama entrar según lo que tienes delante, qué confirma cada paso y cuándo lo que tienes deja de valer la pena</mark>.

Tres reglas gobiernan las tres ramas: <mark style="background: #FF5582A6;">**la caché se mide, no se lee**</mark> —las cabeceras mienten u ocultan capas enteras—; **el cache buster va en algo keyed o no aísla nada**; y <mark style="background: #8000E1A6;">lo que decide la severidad no es el reflejo, es si la respuesta se cachea bajo una clave que las víctimas van a pedir</mark>. Ahí muere la mayoría de los intentos, y ahí está la frontera entre un informativo y un crítico.

# El flujo

```mermaid
flowchart TD
    A["App web desplegada<br>tras algo"] --> B{"¿Qué tienes delante?"}
    B -->|"Via, X-Cache, Age,<br>CF-Cache-Status"| C["1 · Rama CACHÉ"]
    B -->|"Enlaces absolutos,<br>redirects, emails"| D["2 · Rama HOST"]
    B -->|"Flujo multi-paso<br>con cookie de sesión"| E["3 · Rama SESIÓN"]
    C --> C1["Mapear la cache key<br>variando un elemento cada vez"]
    C1 --> C2{"¿Entrada unkeyed<br>reflejada?"}
    C2 -->|"Sí"| C3["¿Se cachea bajo una clave<br>que pedirá la víctima?"]
    C2 -->|"No"| C4["Discrepancia caché↔origen:<br>fat GET, cloaking,<br>delimitadores, normalización"]
    C4 --> C3
    C3 -->|"Sí"| C5["Poisoning · severidad por TTL y alcance"]
    C3 -->|"No"| C6["Deception: ¿guarda la página<br>PRIVADA de otro?"]
    D --> D1{"¿Dónde se refleja<br>el Host de control?"}
    D1 -->|"Decisión de acceso"| D2["Auth bypass · fuzzear IPs internas"]
    D1 -->|"Enlace de email"| D3["Reset poisoning → ATO"]
    D1 -->|"script src / form action"| D4["Override header unkeyed<br>→ converge con la rama CACHÉ"]
    D1 -->|"Una petición saliente"| D5["Es SSRF, no host header"]
    E --> E1["Mapear dónde se ESCRIBE<br>y dónde se LEE cada variable"]
    E1 --> E2["Cruzar flujos: empezar uno,<br>abandonarlo, entrar en otro"]
```

# Señales

| Lo que devuelve el objetivo | Qué significa | Paso |
| - | - | - |
| `X-Cache: HIT` · `X-Cache-Status: HIT` · `CF-Cache-Status: HIT` | Hay caché y estás en un carril ya poblado | 0 |
| `Age: 0` que no avanza entre peticiones | No hay caché en esa ruta, o tu buster funcionó | 0 |
| `Age` > 0 con un `X-Cache: MISS` del borde | <mark style="background: #FFB8EBA6;">Hay una **segunda caché** detrás del CDN</mark>, menos endurecida | 0 |
| `Cache-Control: no-store` en la respuesta | **No concluyas nada**: `CDN-Cache-Control` manda sobre esto y se elimina antes de llegarte | 0 |
| `Vary: User-Agent` | Te obliga a envenenar cada grupo por separado (baja el alcance) y te da un cache buster gratis | 1 |
| Cambias un parámetro y sigues recibiendo `HIT` | Ese parámetro es **unkeyed** → candidato a entrega de payload | 1 |
| Cambias un parámetro y recibes `MISS` | Es **keyed** → sirve como cache buster, no como vector | 1 |
| Una petición **limpia** devuelve tu payload | <mark style="background: #FF5582A6;">Poisoning confirmado</mark>. Sin esto solo tienes un reflejo | 1 |
| `<link href="http://evil.htb/…">` tras mandar `Host: evil.htb` | El `Host` alimenta enlaces absolutos → candidato a reset y a cache poisoning | 2 |
| `The admin area can only be accessed locally!` | Decisión de acceso basada en `Host` o `X-Forwarded-For` | 2 |
| Un tamaño de respuesta distinto al del vhost por defecto en `ffuf -fs` | Ese valor de `Host` es uno de los «internos» que la app acepta | 2 |
| Una interacción DNS/HTTP en Collaborator desde la infraestructura del objetivo | <mark style="background: #FF5582A6;">Ya es hallazgo</mark>, aunque no leas la respuesta: el `Host` llegó a un componente que hace peticiones → es SSRF | 2 |
| Una interacción OOB **antes** de que nadie pueda haber pulsado | El escáner de correo detonó el enlace → ATO **sin interacción**, de media a crítica | 2 |
| `Please complete Phase 1 first` | La fase vive en una variable de sesión → candidata a interleaving | 3 |
| El mensaje de error de login **muestra el username** en una petición sin ese parámetro | La sesión se pobló antes de validar → población prematura | 3 |
| Tras logout sigues viendo datos, o ves los de otro | Valor por defecto inseguro (`user_id = 0`) | 3 |
| El paso 2 de un flujo no reenvía el usuario y el backend lo sabe | Hay variables de sesión entre pasos → mapea quién las escribe | 3 |
| Burp Sequencer estima ~14 bits de entropía | Session ID gravemente débil: reporta el **cálculo**, no el barrido | 3 |

> [!danger]+ Sin control, no hay oráculo
> - **Para la caché**: un `?cb=<aleatorio>` en algo **keyed** en cada prueba, y la verificación desde **otra sesión, otro navegador y, si puedes, otra IP**. <mark style="background: #FF5582A6;">Un `HIT` en tu propia conexión puede ser la caché del navegador, no la del CDN</mark>.
> - **Para el `Host`**: la línea base es qué devuelve un `Host` que seguro no existe (`definitivamente-no-existe-9f3a.htb`). Sin ese tamaño no puedes filtrar nada, porque el vhost por defecto responde `200` a todo.
> - **Para la sesión**: la misma petición **sin cookie**. Si el comportamiento cambia, el contexto vive en la sesión — que es justo lo que quieres atacar.
>
> Y la regla transversal: <mark style="background: #8000E1A6;">una variable por intento</mark>. Si cambias la codificación y el payload a la vez y funciona, no sabes cuál era la llave.

# 0 · ¿Hay caché, y cuál de ellas manda?

El error de diagnóstico más frecuente de todo el bloque es leer `Cache-Control: no-store` y cerrar la rama. No hay **una** caché: hay una **cadena**, y cada eslabón obedece a una cabecera distinta:

| Cabecera | A quién gobierna | ¿La ves tú? |
| - | - | - |
| `Cloudflare-CDN-Cache-Control` | Solo Cloudflare | No |
| `CDN-Cache-Control` | Cualquier CDN que la entienda | <mark style="background: #FFB8EBA6;">**No** — se elimina antes del navegador</mark> |
| `Surrogate-Control` | Cachés intermedias (Fastly, Varnish) | No |
| `Cache-Control` | CDN **y** navegador | Sí |

Así que una respuesta puede decirte `no-store` y estar cacheada en el borde durante diez minutos. <mark style="background: #FF5582A6;">La forma de salir de dudas no es leer cabeceras, es medir</mark>: pide dos veces y compara `Age`, `X-Cache` y el tiempo de respuesta. Dos escalones de latencia distintos (rápido / medio / lento) delatan una caché interna detrás del CDN — y la interna suele estar mucho menos endurecida porque «solo recibe tráfico de confianza».

`Vary` merece el mismo escepticismo: es lo que la caché **declara**, no necesariamente lo que hace. Un CDN con una `proxy_cache_key` a medida puede ignorar el `Vary` del origen por completo.

# 1 · Rama caché

## Mapear la clave antes de nada

Varía **un** elemento cada vez —la ruta, cada parámetro, el `Host`, cada cabecera candidata— y anota `HIT`/`MISS`. Lo que provoca `MISS` es keyed. Sin este mapa, todo lo demás es adivinar.

<mark style="background: #FF5582A6;">El cache buster tiene que ir en algo **keyed**</mark>. Es el punto que más se malinterpreta: en un parámetro unkeyed no cambia la clave y no te aísla de nadie — sigues compartiendo carril con todos los usuarios. Por orden de preferencia: un parámetro nuevo (`?cb=9f3a1`); un parámetro keyed existente (`?language=cb-9f3a1`) cuando la caché solo clavija parámetros concretos; la ruta (`/index.php/cb9f3a1`) si ni los args entran en la clave; o `Accept-Encoding: gzip, deflate, cb9f3a1` cuando el `Vary` lo incluye. En la rama Host, el buster va en el propio `Host`, que es keyed.

## El bucle que prueba el hallazgo

```text
1. GET /?language=en&cb=A                                  → MISS  (línea base, carril A)
2. GET /?language=en&cb=A                                  → HIT   (hay caché en este carril)
3. GET /?language=en&cb=B  + X-Forwarded-Host: evil.htb    → MISS  (envenenas el carril B)
4. GET /?language=en&cb=B                                  → HIT con el payload   ✅
```

<mark style="background: #8000E1A6;">El paso 4 es el hallazgo: una petición **limpia**, sin tu cabecera, que recibe tu payload</mark>. Si el paso 4 no lo devuelve, no tienes cache poisoning — tienes, como mucho, un reflejo. Y necesitas un buster **nuevo** si buscas un `MISS` fresco, y **el mismo** si buscas el `HIT` envenenado: confundirlo es la causa del «me funcionó pero no lo reproduzco».

Las cabeceras rinden más que los parámetros, porque un usuario normal nunca las envía: `X-Forwarded-Host`, `X-Forwarded-Scheme`/`-Proto`, `X-Host`, `X-Forwarded-Server`, `X-Original-URL`, `X-Rewrite-URL`, `X-Backend-Server`. Param Miner las barre con busters automáticos — pero **déjalo para después del recon**, porque cosecha nombres del tráfico en scope, y **no trae control de ritmo**: instala *Distribute Damage* antes de lanzarlo contra producción.

## Si no hay nada unkeyed reflejado

La caché parece segura; lo que queda es fabricar una **discrepancia entre lo que la caché usa como clave y lo que el origen usa para responder**:

| Técnica | Payload | Discrepancia que explota |
| - | - | - |
| **Fat GET** | un `GET` con cuerpo `language=de` | El servidor lee el body de un GET; la caché solo la URL. Lo desaconseja el [RFC 9110 §9.3.1](https://www.rfc-editor.org/rfc/rfc9110#section-9.3.1), **no** el 7231 (derogado) |
| **Parameter cloaking** | `?language=en&a=b;language=de` | El `;` separa para el framework (Bottle, `CVE-2020-28473`) y no para la caché. El clon se esconde pegado a un parámetro **unkeyed** |
| **Extensión estática** | `/perfil.php/x.css` · `/myAccount$a.css` | La caché cachea por extensión; el origen ignora el sufijo |
| **Directorio estático** | `/static/..%2fperfil.php` | Unos normalizan la ruta antes de aplicar reglas de caché y otros no |
| **Delimitadores** | `/account%23x.css` · `/account;x.css` | Caché y origen no coinciden en qué carácter **termina** la ruta |
| **Precedencia de duplicados** | el mismo parámetro repetido | Unos toman el primero, otros el último |

> [!warning]+ El límite de la Cache Deception Armor
> Cloudflare comprueba que la extensión de la URL **case con el `Content-Type`** de la respuesta antes de cachear, lo que mata el `/perfil.php/x.css` que devuelve `text/html`. <mark style="background: #FFB8EBA6;">Pero mira la coherencia, no la intención</mark>: un endpoint que devuelve `application/json` bajo `.json`, un `text/css` generado dinámicamente o un reflejo dentro de un SVG (`image/svg+xml`) pasan la comprobación. Es la razón de que la clase de test `css` de WCVS exista.

La misma mecánica, en la dirección contraria, es la **Web Cache Deception**: que la caché guarde la página privada de otro y te la sirva a ti. <mark style="background: #FF5582A6;">Para confirmarla no basta un `X-Cache: HIT`</mark>: hace falta ver datos privados reales de otra sesión — y se demuestra con **dos cuentas tuyas**, nunca cosechando las de terceros.

## Arsenal, con el flag que importa

```shell-session
# WCVS: fija los parámetros que la app espera, genera informe y EXCLUYE lo destructivo
$ wcvs -u https://target.htb/ -sp language=en -gr -st dos,smuggling -rr 10

# Las cinco clases que no están en el README (y donde menos ha mirado todo el mundo)
$ wcvs -u https://target.htb -ot cookies,css,forwarding,dos,encoding -gr
```

<mark style="background: #FF5582A6;">`dos` y `smuggling` no son tests inocuos</mark>: el primero deja el recurso caído hasta que expire el TTL, el segundo manda peticiones ambiguas que desincronizan la cadena. El cache buster te protege de envenenar a terceros, no de tirar el servicio.

# 2 · Rama Host

El procedimiento es corto y el orden importa:

1. Manda el `Host` a un valor de control y **busca dónde se refleja**: cuerpo, enlaces absolutos (`<script src>`, `<link>`, `action`), cabecera `Location`, o —el más valioso— un **correo**.
2. Prueba **todas** las override headers: `X-Forwarded-Host`, `X-Host`, `X-Forwarded-Server`, `Forwarded`, `X-HTTP-Host-Override`, `X-Original-Host`. Y las dos primas que no tocan el host pero deciden otras cosas: `X-Forwarded-For` (IP de origen) y `X-Forwarded-Proto` (esquema, que rompe HSTS y el flag `Secure`).
3. Si el objetivo habla HTTP/2 o HTTP/3, <mark style="background: #FF5582A6;">el `Host` no existe: su función la cumple `:authority`</mark>, y suele seguir un camino de validación **distinto**. Manda los dos con valores diferentes y mira cuál usa el WAF y cuál el origen. Es el rincón más fértil y el que casi nadie prueba.
4. Si hay validación, atácala: el puerto que no se valida (`target.htb:1337`), el sufijo (`eviltarget.htb` pasa un `endsWith`), el prefijo (`target.htb.evil.com`), `@`, `#`, `%2e`, regex sin anclar. <mark style="background: #8000E1A6;">Son exactamente los mismos bypasses que en SSRF, CORS y `redirect_uri` de OAuth</mark>: guárdalos como un módulo mental reutilizable, junto con las representaciones de loopback (`2130706433`, `0x7f000001`, `127.1`, `::1`, `127.0.0.1.nip.io`).

Dos saltos de categoría que cambian la severidad:

- **Reset de contraseña**: es el único flujo donde **tú** controlas la petición que genera el enlace que recibe **otro**. Manda el reset con el email de la víctima y tu dominio OOB en `Host` o `X-Forwarded-Host`. <mark style="background: #FFB86CA6;">La objeción «necesita que la víctima pulse» está obsoleta</mark>: las suites de correo corporativo recorren las URLs antes de entregar el mensaje, y tu dominio de Collaborator **no tiene reputación por definición**. No lo asumas: **mídelo**. Si llega una interacción antes de que nadie pueda haber pulsado, es ATO sin interacción del usuario.
- **Host → SSRF**: si el `Host` llega a un componente que **hace una petición** con él (generador de PDF, capturas, webhook, health check), ya no es un host header attack. Señales: la respuesta tarda con un host que no resuelve, o el `502` varía según el valor.

Y el fuzzing, que falla casi siempre por lo mismo — no filtrar la línea base:

```shell-session
# Todos los vhosts inexistentes devuelven lo mismo: filtra por TAMAÑO, no por código
$ ffuf -u http://target.htb/admin.php -w ips.txt -H 'Host: FUZZ' -fs 752 -rate 50

# El vector que más se olvida: fuzzear las propias cabeceras de override
$ ffuf -u http://target.htb/admin.php -w http-request-headers-common.txt -H 'FUZZ: 127.0.0.1' -fs 752
```

# 3 · Rama sesión

<mark style="background: #FF5582A6;">Ningún escáner detecta esto</mark>: es lógica de estado pura, así que la «detección» es un método manual.

1. **Inventaría los flujos** con sesión: login, registro, reset, cambio de email, 2FA, checkout, KYC.
2. **Mapea cada variable**: dónde se **escribe** (y con qué protección) y dónde se **lee** para decidir algo. <mark style="background: #8000E1A6;">El bug aparece cuando una escritura poco protegida alimenta una lectura de alta confianza</mark>.
3. **Busca los cuatro cruces conocidos**, cada uno con su prueba:

| Patrón | Cómo se prueba | Resultado |
| - | - | - |
| **Variable compartida entre flujos** | Mete el usuario objetivo por el paso 1 del reset y entra directo a `/profile.php` | El reset hace de login sin credenciales |
| **Población prematura** | Login inválido y <mark style="background: #FF5582A6;">**dropea el redirect**</mark> de limpieza: la sesión queda marcada activa | Bypass de autenticación *fail-open* |
| **Contador de fase compartido** | Empieza el reset (fase 2), completa el registro (fase 3), vuelve al paso 3 del reset | Se salta la pregunta de seguridad → ATO |
| **Valor por defecto inseguro** | Logout y vuelve a una página autenticada | `user_id = 0` es una cuenta real |

El patrón generalizable —y lo que convierte esto en método— es el de la población prematura: <mark style="background: #ADCCFFA6;">cuando la seguridad depende de una petición de seguimiento (un redirect, un callback, un webhook), descártala y observa qué estado queda a medias</mark>.

Y el apunte que rinde doble: session puzzling y race conditions son el **mismo bug desde dos ángulos** —uno rompe el **orden** de los pasos, el otro su **aislamiento**—. Mientras mapeas los flujos, anota qué pasos son **no idempotentes** (consumir un token, decrementar un contador, avanzar de fase): son candidatos a las dos cosas, y probar ambas cuesta poco más que probar una.

Para los session IDs, mide la entropía con Sequencer (≥1000 tokens) en vez de barrer el espacio. <mark style="background: #FFB86CA6;">El cálculo de «forzable» ha cambiado</mark>: Turbo Intruder sobre HTTP/3 alcanza ~100.000 rps, con lo que 36⁴ cae en ~17 segundos y 36⁶ en unas horas. A ese ritmo tiras el servicio, así que **reporta el cálculo, no el barrido**.

# 4 · Reporte

| Pieza | Por qué el triaje la pide |
| - | - |
| La petición **limpia** que recibe el payload | Es lo que separa un poisoning de un reflejo |
| **Qué entrada era unkeyed**, y cómo lo comprobaste | Fija la corrección: meterla en la clave o dejar de usarla |
| El **TTL** medido | Un veneno de 5 s y uno de 24 h no tienen la misma severidad, y te lo van a preguntar |
| El **alcance**: ¿hay `Vary` que fragmente las víctimas? | Un `Vary: User-Agent` te obliga a envenenar por grupos y baja la severidad honestamente |
| La **URL exacta y el valor envenenado** | Para que puedan **purgar**. Avisa de inmediato si envenenas algo por accidente |
| En la rama Host, **si hubo clic o no** | ATO con interacción y ATO sin ella se triajan distinto |
| En la rama sesión, la **secuencia exacta de pasos** | Es el PoC: sin el orden, no es reproducible |
| Corrección | Que **todo** lo que influya en la respuesta sea keyed; URLs absolutas desde configuración, nunca desde el `Host`; una variable de sesión = un propósito, con flag `is_logged_in` dedicado y `session_destroy()` en el logout |
| Detección recomendada | `%0d%0a` en parámetros que acaban en cabeceras; un `X-Accel-Expires` que la app nunca emite; divergencias de normalización entre clave y origen |

> [!danger]+ Límites de alcance
> - **Nunca envenenes la caché real.** Un payload roto en una ruta popular deja el recurso servido a todo el que entre hasta que expire el TTL: eso es un DoS a usuarios reales y es motivo de expulsión de un programa. Prueba sobre rutas de poco tráfico y con el buster puesto antes de la primera petición, no después.
> - **Web cache deception sirve datos de terceros.** Dos cuentas tuyas, y ni una petición más allá de la demostración.
> - **Reset poisoning**: el token que capturas es el de una cuenta real si usaste un email real. Usa el tuyo, o una cuenta de prueba del programa.
> - **Ten localizado a quién avisar antes de empezar**, no después. Muchos CDN permiten purgar.

# Criterio de abandono

- <mark style="background: #FF5582A6;">No hay caché en ninguna ruta relevante</mark> —`Age` que no avanza, sin `X-Cache`, sin dos escalones de latencia— → cierra la rama caché y céntrate en Host y sesión. Antes de cerrar, comprueba si hay una **caché interna**: el borde puede decir `MISS` y haber algo cacheando detrás.
- <mark style="background: #FF5582A6;">Hay entrada unkeyed reflejada pero la respuesta no se cachea bajo ninguna clave útil</mark> → tienes un reflejo, no un hallazgo de caché. Reporta el XSS por lo que es y no infles el impacto.
- <mark style="background: #FF5582A6;">El `Host` se refleja pero está validado y ningún bypass entra</mark> → prueba `:authority` si hay h2/h3, y las override headers contra la caché. Si tampoco, cierra: un reflejo del `Host` sin vía de entrega es informativo.
- <mark style="background: #FF5582A6;">El `Host` no se refleja en ningún sitio</mark> → antes de cerrar, mira si alguien **hace una petición** con él. Una resolución DNS desde el objetivo convierte el cierre en un hallazgo.
- <mark style="background: #FF5582A6;">Los flujos multi-paso usan variables con nombres separados por flujo</mark> (`reset_phase`, `reg_phase`) y el control de acceso mira un flag dedicado → el puzzling está cerrado. Queda probar race conditions sobre los pasos no idempotentes.
- <mark style="background: #FF5582A6;">El PoC funcionó una vez y no se reproduce</mark> → casi siempre es el cache buster: buster nuevo para un `MISS` fresco, el mismo para verificar el `HIT`. Vuelve al paso 1, no al catálogo de payloads.

> [!info]+ Notas que sostienen cada paso
> [[00 - Introducción a las HTTP Misconfigurations|00 · el encuadre]] · [[01 - Introducción a Web Cache Poisoning|01 · cache key y jerarquía de cabeceras]] · [[02 - Identificación de parámetros unkeyed|02 · el bucle y dónde va el buster]] · [[03 - Ataques de Web Cache Poisoning|03 · vectores y CPDoS]] · [[04 - Técnicas avanzadas de Cache Poisoning|04 · fat GET y cloaking]] · [[05 - Detección, herramientas y prevención de Cache Poisoning|05 · WCVS y Param Miner]] · [[06 - Introducción a los Host Header Attacks|06 · override headers y `:authority`]] · [[07 - Bypass de autenticación por Host Header|07 · auth bypass y fuzzing]] · [[08 - Password Reset Poisoning|08 · reset poisoning y Safe Links]] · [[09 - Web Cache Poisoning por Host Header|09 · donde convergen las dos ramas]] · [[10 - Bypass de validación del Host Header|10 · bypasses reutilizables]] · [[11 - Detección, herramientas y prevención de Host Header Attacks|11 · ffuf bien hecho y el salto a SSRF]] · [[12 - Introducción a Session Puzzling|12 · las tres causas raíz]] · [[13 - Session IDs débiles|13 · entropía y el nuevo techo de rps]] · [[14 - Variables de sesión compartidas - bypass de autenticación|14 · escritura débil, lectura confiada]] · [[15 - Población prematura de sesión|15 · dropear el redirect]] · [[16 - Variables de sesión compartidas - account takeover|16 · interleaving de fases]] · [[17 - Detección, herramientas y prevención de Session Puzzling|17 · método manual y la conexión con las races]] · [[18 - Web Cache Deception|18 · el gemelo inverso]] · [[19 - Evasión de defensas de caché|19 · cuando la caché se resiste]].
