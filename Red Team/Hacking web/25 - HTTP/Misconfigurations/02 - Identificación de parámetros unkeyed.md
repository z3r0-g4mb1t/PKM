---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - HTTP/Cache-Poisoning
Descripción: "El primer paso de todo cache poisoning es encontrar una entrada unkeyed que llegue reflejada a la respuesta"
Fecha de actualización: 2026-12-28
Nota previa: "[[01 - Introducción a Web Cache Poisoning]]"
Nota siguiente: "[[03 - Ataques de Web Cache Poisoning]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

El primer paso de todo cache poisoning es **encontrar una entrada unkeyed** que llegue reflejada a la respuesta. <mark style="background: #ADCCFFA6;">El parámetro que entrega el payload **debe** ser unkeyed</mark>: si fuese keyed, la víctima tendría que enviarlo ella misma para que su cache key coincidiera con la envenenada — y eso ya es un [[02 - XSS Reflejado|XSS reflejado]] normal, sin el multiplicador de la caché.

# La metodología: HIT vs MISS

Un parámetro es **keyed** o **unkeyed** según si cambia la respuesta cacheada. Se prueba variando su valor y observando si llega respuesta fresca (`MISS`) o cacheada (`HIT`):

- Cambio el valor y la respuesta **cambia** / hay `MISS` → el parámetro es **keyed** (entra en la cache key).
- Cambio el valor y recibo **la misma** respuesta cacheada / `HIT` → es **unkeyed**.

Ejemplo de rastreo sobre tres parámetros:

```text
?language=en          → MISS, luego HIT
?language=de          → MISS           → distinto → language es KEYED
?...&content=Hello    → MISS, luego HIT
?...&content=Other    → MISS           → distinto → content es KEYED
?...&ref=test123      → MISS, luego HIT
?...&ref=Hello        → HIT (¡aún!)    → NO cambia la key → ref es UNKEYED ✓
```

`ref` es unkeyed: variar su valor sigue devolviendo el `HIT`, luego no forma parte de la cache key. Si además se **refleja sin sanitizar**, tienes el vector:

```http
GET /index.php?language=unusedvalue&ref="><script>alert(1)</script> HTTP/1.1
Host: webcache.htb
```

Cacheada esa respuesta, <mark style="background: #FFB86CA6;">todo usuario que pida `/index.php?language=unusedvalue` recibe el XSS</mark> sin interacción. Con un payload que haga una petición autenticada en nombre de la víctima se escala a acciones privilegiadas:

```html
<script>var x=new XMLHttpRequest();x.open('GET','/admin.php?reveal_flag=1',true);x.withCredentials=true;x.send();</script>
```

# Cabeceras unkeyed: el vector más jugoso

No solo los parámetros GET: es **muy común** que **cabeceras** unkeyed influyan en la respuesta (cabeceras de debug o de proxy que el backend refleja). Misma metodología, y <mark style="background: #FFB8EBA6;">suelen ser más explotables porque el usuario normal nunca las envía</mark>. La checklist que **siempre** se prueba (lista de PortSwigger):

| Cabecera | Uso típico abusable |
| - | - |
| `X-Forwarded-Host` | El backend construye URLs/enlaces absolutos con ella → [[08 - Password Reset Poisoning]], import de scripts |
| `X-Forwarded-Scheme` / `X-Forwarded-Proto` | Fuerza redirects `http→https→` loops o cambia recursos |
| `X-Host`, `X-Forwarded-Server` | Variantes del anterior |
| `X-Original-URL`, `X-Rewrite-URL` | Reescriben la ruta interna |
| `X-Backend-Server` | Cabecera de debug que apunta de dónde carga un script |
| `User-Agent`, `Cookie` | A veces reflejados o keyed por `Vary` |

```http
GET /index.php?language=de HTTP/1.1
Host: webcache.htb
X-Backend-Server: t.htb"></script><script>...payload...</script>//
```

# Cache Busters: imprescindible en un objetivo real

> [!warning] Sin cache buster, tus resultados son ruido
> En un lab con `X-Cache-Status` es trivial. En producción, con **miles de usuarios** golpeando el sitio a la vez, es imposible saber si un `HIT` viene de tu parámetro unkeyed o de que **otro usuario** cacheó la respuesta un segundo antes. Además, <mark style="background: #FF5582A6;">si envenenas mal, sirves el payload roto a usuarios reales</mark> hasta que expire el TTL — ruidoso y potencialmente dañino.
>
> La solución es el **cache buster**: un valor **único** en algo **keyed** en cada prueba, que te da un "carril" de caché propio, aislado del resto de usuarios. Toda prueba de cache poisoning en real se hace con cache buster.

## Dónde poner el cache buster (y el error que casi todos cometen)

<mark style="background: #FF5582A6;">El buster tiene que ir en algo **keyed**</mark>. Es el punto que más se malinterpreta: si lo pones en un parámetro unkeyed, no cambia la cache key y no te aísla de nada — sigues compartiendo carril con todos los usuarios. Las cuatro ubicaciones válidas, por orden de preferencia:

| Dónde | Ejemplo | Cuándo usarlo |
| - | - | - |
| **Un parámetro nuevo** | `?cb=9f3a1` | El caso normal. Funciona si la caché clavija **todos** los args |
| **Un parámetro keyed existente** | `?language=cb-9f3a1` | <mark style="background: #FFB8EBA6;">Cuando la caché solo clavija parámetros concretos</mark> (`proxy_cache_key …$arg_language`) y un `cb` nuevo sería ignorado |
| **La ruta** | `/index.php?x=1` → `/index.php/cb9f3a1?x=1` | Si ni los args están en la key. Cuidado: puede cambiar la respuesta |
| **`Accept-Encoding` con un valor raro** | `Accept-Encoding: gzip, deflate, cb9f3a1` | Cuando el `Vary` incluye `Accept-Encoding`. Es la vía estándar en CDN |

Y la regla que se olvida en la segunda petición: <mark style="background: #FF5582A6;">**cada petición de verificación necesita un buster nuevo**</mark> si lo que quieres es un `MISS` fresco; y **el mismo** buster si lo que quieres es comprobar el `HIT` envenenado. Confundir ambas cosas es la causa del "me ha funcionado pero no lo puedo reproducir".

> [!example]+ El bucle de prueba, paso a paso
> ```text
> 1. GET /?language=en&cb=A              → MISS   (línea base, carril A)
> 2. GET /?language=en&cb=A              → HIT    (confirma que hay caché en este carril)
> 3. GET /?language=en&cb=B  + X-Forwarded-Host: evil.htb   → MISS  (envenenas el carril B)
> 4. GET /?language=en&cb=B              → HIT con el payload  ← ✅ CONFIRMADO
> ```
> El paso 4 es el que prueba el hallazgo: una petición **limpia**, sin tu cabecera, que recibe tu payload. <mark style="background: #8000E1A6;">Si el paso 4 no devuelve el payload, no tienes cache poisoning</mark> — tienes, como mucho, un reflejo. Y hazlo desde otra sesión o navegador para descartar caché local.

# Herramienta clave: Param Miner

El bucle completo, con el orden de ramas y el criterio de abandono, está en [[20 - Playbook de HTTP Misconfigurations]].

Probar la checklist a mano es lento. **Param Miner** (extensión de Burp de PortSwigger) automatiza justo esto: prueba miles de cabeceras y parámetros de un diccionario, **añade cache busters automáticamente** y detecta cuáles son unkeyed y se reflejan (`Guess headers`, `Guess GET parameters`). Es el estándar para descubrir entradas unkeyed a escala. Lo detallamos, junto al resto del arsenal, en [[05 - Detección, herramientas y prevención de Cache Poisoning]].

> [!info] Detectar caché cuando no hay `X-Cache`
> Si el servidor no informa, la caché se infiere por: la cabecera `Age` (>0 = cacheada), el **tiempo de respuesta** (un `HIT` es notablemente más rápido), un `Date` que no avanza entre peticiones, o contenido dinámico que se queda "congelado". El descubrimiento del reflejo se apoya en las mismas técnicas que el [[05 - Descubrimiento de XSS|descubrimiento de XSS]].

## Referencias

- [PortSwigger — Identifying cache oracles & unkeyed inputs](https://portswigger.net/web-security/web-cache-poisoning#how-to-identify-web-cache-poisoning-vulnerabilities)
- [Param Miner (Burp extension)](https://github.com/PortSwigger/param-miner)

> [!example]+ Proyecto del catálogo
> El [[23 - Envenenador de caché por confusión de clave]] mapea automáticamente qué entradas entran en la clave de caché y cuáles no, y de esa discrepancia clave↔aplicación saca tanto el poisoning como el cache deception.
