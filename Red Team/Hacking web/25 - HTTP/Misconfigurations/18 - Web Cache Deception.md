---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Cache-Deception
Descripción: "El gemelo inverso del cache poisoning: engañar a la caché para que guarde la respuesta privada de una víctima y servírtela a ti, explotando la discrepancia de rutas caché↔origen"
Fecha de actualización: 2026-12-03
Nota previa: "[[17 - Detección, herramientas y prevención de Session Puzzling]]"
Nota siguiente: ""
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---
---

El [[01 - Introducción a Web Cache Poisoning|cache poisoning]] mete **tu** contenido malicioso en una respuesta cacheada para que lo reciban **otros**. El **web cache deception (WCD)** hace lo contrario: <mark style="background: #ADCCFFA6;">engaña a la caché para que almacene la respuesta **privada de una víctima** y después te la sirve a **ti**</mark>. No inyectas nada; cosechas datos ajenos (perfiles, tokens, PII) de la caché. Descrito por Omer Gil (2017), medido a escala en *Cached and Confused* (USENIX 2020) y llevado al estado del arte por Martin Doyhenard en *Gotta cache 'em all* (DEF CON 32, 2024).

# La idea en una frase

Una caché decide si guarda una respuesta mirando **la ruta** (extensiones como `.css`, `.js`, `.jpg` suelen marcarse como estáticas y cacheables). El origen decide **qué devuelve** mirando *su* interpretación de la ruta. Si consigues una URL que <mark style="background: #FFB86CA6;">la **caché** ve como estática pero el **origen** resuelve como una página dinámica y autenticada</mark>, la caché guardará contenido privado bajo una clave que tú puedes volver a pedir.

```text
Víctima (autenticada) visita:   https://app.htb/account/profile/foo.css
  → el ORIGEN ignora "/foo.css" y sirve /account/profile  (datos de la víctima)
  → la CACHÉ ve ".css" y guarda la respuesta como recurso estático público
Atacante pide la MISMA URL (sin sesión):
  → la caché responde con el perfil de la víctima  ← deception
```

El requisito previo: hacer que la víctima **cargue** esa URL (un enlace, una imagen, un redirect). Como `.css`/`.jpg` parecen inocuos, el pretexto es fácil.

# Las tres fuentes de discrepancia (Doyhenard, 2024)

*Gotta cache 'em all* sistematizó **por qué** caché y origen discrepan. Son tres ejes, y cada uno da familias de payload:

1. **Path mapping** — cómo cada sistema mapea la URL a un recurso. Frameworks que aceptan *path parameters* o rutas "sobrantes": `/profile` y `/profile/x.css` resuelven **igual** en el origen (ignora el resto) pero **distinto** en la caché.
2. **Delimitadores** — <mark style="background: #FFB86CA6;">caché y origen no coinciden en qué carácter **termina** la ruta</mark>. Un `;`, `#`, `?`, `%23`, `%3F` o un byte concreto puede ser delimitador para uno y literal para el otro. Ejemplo: `/account%23.css` — el origen trata `%23` como `#` y corta en `/account`; la caché lo ve como parte de la ruta y guarda por la extensión `.css`.
3. **Normalización** — una ruta con `..`, `%2e`, dobles barras o codificaciones se **normaliza** en un extremo y no en el otro: `/static/..%2faccount` puede resolver a `/account` en el origen y quedar bajo `/static/` (cacheable) para la caché.

<mark style="background: #8000E1A6;">La misma mecánica de discrepancia alimenta tanto el *deception* como variantes de *poisoning*</mark>: si controlas la clave de caché a través de un delimitador, puedes cachear una respuesta contra una clave que la víctima pedirá.

# Metodología de caza

- Identifica qué marca la caché como cacheable: extensiones (`.css`, `.js`, `.png`, `.ico`, `.woff`) y a veces prefijos de ruta (`/static/`, `/assets/`). Las cabeceras `X-Cache: hit/miss`, `Age`, `CF-Cache-Status` lo delatan.
- Toma un endpoint que devuelve datos **privados** (tu `/account`, `/api/me`).
- Prueba sufijos y delimitadores: `/account/x.css`, `/account;x.css`, `/account%23x.css`, `/account%2fx.js`, `/account?x.css` (si la caché ignora la query en la clave), `/static/..%2faccount`.
- Confirmación: pide la URL **sin cookies** desde otra sesión. Si recibes datos de la primera sesión y `X-Cache: hit`, es WCD.

> [!warning]+ Falso positivo y alcance
> No basta con que `X-Cache: hit` aparezca: hay que ver **datos privados reales** de otra sesión. En un engagement real, usa **dos cuentas tuyas** (atacante y "víctima"), nunca coseches datos de usuarios reales — WCD sirve contenido de terceros y cruzar esa línea es acceso no autorizado y tratamiento ilícito de datos. Para la demo, basta tu propia cuenta víctima.

> [!important]+ Prevención (lo que de verdad lo corta)
> <mark style="background: #FF5582A6;">La defensa no es "no cachear `/account`": es que la **clave de caché** y la **resolución del origen** usen exactamente la misma ruta normalizada</mark>. Recomendaciones de la investigación: cachear por `Content-Type` real (no por extensión de URL), no reenviar al origen el sufijo tras un delimitador de caché, `Cache-Control: private/no-store` en todo lo autenticado, y normalizar la ruta **antes** de calcular la clave. Cloudflare y otros CDNs añadieron controles tras *Gotta cache 'em all*.

> [!info]+ Fuentes
> - [Martin Doyhenard — Gotta cache 'em all (DEF CON 32, 2024)](https://portswigger.net/research/gotta-cache-em-all)
> - [Cached and Confused: Web Cache Deception in the Wild (USENIX Security 2020)](https://www.usenix.org/conference/usenixsecurity20/presentation/mirheidari)
> - [PortSwigger — Web cache deception](https://portswigger.net/web-security/web-cache-deception)
