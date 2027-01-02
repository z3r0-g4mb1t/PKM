---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - HTTP/Cache-Poisoning
  - Tipo/Deteccion
Descripción: "Cómo conseguir que una respuesta envenenada se cachee cuando la caché está configurada para resistirlo - normalización, cache key injection y caché interna"
Fecha de actualización: 2026-12-18
Nota previa: "[[18 - Web Cache Deception]]"
Nota siguiente: "[[20 - Playbook de HTTP Misconfigurations]]"
Area: "[[HTTP Misconfigurations.base|HTTP Misconfigurations]]"
---

Las notas [[01 - Introducción a Web Cache Poisoning|01]]–[[05 - Detección, herramientas y prevención de Cache Poisoning|05]] cubren el ataque cuando la caché coopera. Esta cubre el caso realista: <mark style="background: #ADCCFFA6;">has encontrado una entrada unkeyed que se refleja, pero la respuesta **no se cachea**</mark>, o se cachea bajo una clave que la víctima nunca va a pedir. Ahí es donde se cae la mayoría de los intentos, y donde está la diferencia entre un "informativo" y un crítico.

> [!important]+ Qué es dato y qué es método aquí
> La base conceptual viene de *Web Cache Entanglement: Novel Pathways to Poisoning* (**James Kettle**, PortSwigger, 2020), que es la investigación que formalizó la inyección en la cache key y el envenenamiento de cachés internas. <mark style="background: #FFB8EBA6;">Lo que **no** existe es un catálogo cerrado de bypasses por producto</mark>: cada CDN normaliza distinto y cambia con el tiempo. Esta nota es por tanto un **plan de pruebas ordenado**, no una lista de payloads garantizados. Verifica cada punto contra el objetivo.

# El problema, enunciado con precisión

Para que un cache poisoning tenga impacto hacen falta **tres** cosas, y las guías suelen dar por hecha la tercera:

1. Una entrada **unkeyed** que influya en la respuesta.
2. Una respuesta **dañina** derivada de ella.
3. <mark style="background: #FFB86CA6;">Que esa respuesta se **cachee** bajo una clave que las víctimas vayan a pedir</mark>.

Los obstáculos típicos a la tercera son cuatro: la respuesta trae `Cache-Control: no-store`, la ruta no está en la lista de lo cacheable, la clave contiene tu cache buster (y nadie más lo va a enviar), o el CDN tiene protecciones específicas.

# 1 · Hacer cacheable una respuesta dinámica

La vía más directa: que la caché **crea** que el recurso es estático. Las reglas de cacheo suelen basarse en la extensión o el directorio, y las aplican sobre una ruta que el origen interpreta de otra forma.

| Técnica | Payload | Por qué puede funcionar |
| - | - | - |
| **Extensión estática añadida** | `/perfil.php/x.css` | La caché ve `.css` y cachea; el origen, con `PATH_INFO`, sirve `/perfil.php` |
| **Directorio estático** | `/static/..%2fperfil.php` | La caché ve `/static/` (cacheable por regla); el origen resuelve el traversal |
| **Punto y coma / parámetro de ruta** | `/perfil.php;x.css` | Caché y origen difieren en si `;` separa |
| **Barra final** | `/perfil.php/` | Algunos pares caché/origen tratan distinto la barra |
| **Codificación** | `/perfil.php%3Fx=1`, `/perfil%2Ephp` | La caché decodifica y el origen no, o al revés |

<mark style="background: #FF5582A6;">Es exactamente la misma mecánica de [[18 - Web Cache Deception|Web Cache Deception]]</mark>, usada en la dirección contraria: allí haces que se cachee la página privada de otro; aquí, que se cachee tu respuesta envenenada.

> [!warning]+ La Cache Deception Armor de Cloudflare y su límite
> Cloudflare introdujo *Cache Deception Armor* precisamente contra la extensión falsa: <mark style="background: #ADCCFFA6;">comprueba que la extensión de la URL **case con el `Content-Type`** de la respuesta</mark> antes de cachear. Un `/perfil.php/x.css` que devuelve `text/html` ya no se cachea.
>
> El límite: la protección mira la **coherencia**, no la intención. Si encuentras un endpoint que devuelve un `Content-Type` que **sí** case —una respuesta `application/json` bajo una extensión `.json`, un `text/css` generado dinámicamente, un endpoint que refleja tu input dentro de un SVG (`image/svg+xml`)— la comprobación pasa. Esa es la razón de que la clase de test `css` de WCVS exista.

# 2 · Forzar que se cachee lo que dice no cachearse

Cuando la respuesta trae `Cache-Control: no-store` o `private`:

- **Buscar la ruta que sí cachea.** La política de cacheo rara vez es uniforme: el mismo parámetro vulnerable puede estar accesible desde una ruta con reglas distintas. Compara las cabeceras de caché entre rutas antes de rendirte.
- **Cabeceras que la caché respeta y el origen no controla.** Si una cabecera unkeyed influye en las **directivas de caché** de la respuesta, tienes el control del cacheo en tus manos.
- **El `Vary` como arma de doble filo.** Si la respuesta trae `Vary: User-Agent`, la clave incluye el `User-Agent` — tu veneno solo llega a quien use el tuyo exacto. Un `Vary` muy restrictivo **reduce** el impacto; su ausencia donde debería estar lo **amplía**. Comprobarlo es parte de calcular la severidad en el informe.

# 3 · Cache key injection

El concepto que más rendimiento da y el menos conocido. Cuando un componente de la cache key es **parcialmente controlable** por ti, puedes <mark style="background: #FFB86CA6;">fabricar la clave bajo la que se guarda la respuesta</mark> — y por tanto hacer que coincida con la que pedirá la víctima, aunque la clave contenga algo que tú inyectaste.

El caso canónico: una caché cuya clave incluye una cabecera (por ejemplo `X-Forwarded-Host`) sin delimitar ni normalizar. Si el valor de esa cabecera se concatena a la clave en crudo, un valor con un separador dentro puede hacer que dos peticiones distintas produzcan **la misma** clave.

El procedimiento para investigarlo, que es lo transferible:

1. **Deduce la clave.** Varía un elemento cada vez (ruta, cada parámetro, `Host`, cada cabecera candidata) y anota si produce `HIT` o `MISS`. Lo que provoca `MISS` es keyed.
2. **Busca el delimitador.** Mete caracteres de separación (`?`, `&`, `#`, `/`, `:`, `%0a`, espacios) en los componentes keyed y mira si la clave "se parte" — es decir, si una petición que no debería hacer `HIT` lo hace.
3. **Comprueba la normalización.** Mayúsculas, `%2f` frente a `/`, barra final, `..`, doble codificación. <mark style="background: #FF5582A6;">Cualquier diferencia entre cómo normaliza la caché y cómo resuelve el origen es un vector</mark>.
4. **Combina.** El objetivo final es una petición tuya cuya clave resultante sea idéntica a la de una petición limpia de la víctima.

Param Miner ayuda en el paso 1 (su versión **1.20** fue un *"Major update for Web Cache Entanglement"*) y WCVS cubre `cloaking`, `encoding` y `pollution`.

# 4 · Envenenar la caché interna

Un sitio puede tener **más de una** caché: el CDN de cara al público y una caché interna entre el borde y el origen. La interna suele estar <mark style="background: #FFB8EBA6;">mucho menos endurecida</mark> porque "solo recibe tráfico de confianza".

Cómo se detecta que hay dos: tiempos de respuesta con **dos escalones** distintos (rápido = CDN, medio = caché interna, lento = origen), o una respuesta con `Age` que el CDN dice ser `MISS`. Si el `X-Cache` del borde dice `MISS` pero la respuesta llega demasiado rápido y con contenido viejo, hay algo cacheando por detrás.

Por qué importa: el payload no necesita pasar los controles del CDN si lo que envenenas está **detrás** de él. Y el impacto puede ser mayor, porque una caché interna sirve a todos los nodos del borde.

# 5 · El techo: cuando la caché ni siquiera te ve

Si consigues un [[06 - Introducción a HTTP Request Smuggling|desync]], la caché ya no es un obstáculo: le entregas directamente la respuesta que quieras asociar al recurso que quieras. Es el mismo salto de categoría que en [[23 - Evasión de WAF y filtros en ataques HTTP|evasión de WAF]], y la razón de que `smuggling` sea una de las clases de test de WCVS.

# Plan de pruebas

Para que esto sea reproducible y no una colección de intentos:

1. **Mapea la cache key** antes de nada (paso 1 de la sección 3). Sin eso, todo lo demás es adivinar.
2. **Cache buster único en cada prueba**, sin excepción.
3. **Una variable por intento.**
4. **Verifica el `HIT` desde otra sesión** — otro navegador, otra IP si puedes. Un `HIT` en tu propia conexión puede ser caché local del navegador, no de la CDN.
5. **Confirma el TTL** antes de reportar: un veneno que dura 5 segundos y uno que dura 24 horas no tienen la misma severidad, y el triador lo va a preguntar.
6. **Documenta la purga.** Indica la URL exacta y el valor envenenado para que el equipo pueda limpiarla.

> [!danger]+ El riesgo es mayor aquí que en el resto del bloque
> Las técnicas de esta nota existen precisamente para **saltarse** las protecciones que evitan que envenenes a usuarios reales. <mark style="background: #FF5582A6;">Un cache buster mal puesto, o una prueba sobre una ruta popular, sirve tu payload a todo el que entre</mark> hasta que expire el TTL. Prueba sobre rutas de poco tráfico, con TTL corto si puedes elegir, y ten localizado a quién avisar antes de empezar — no después.

## Referencias

- [James Kettle — Web Cache Entanglement: Novel Pathways to Poisoning](https://portswigger.net/research/web-cache-entanglement) (2020) — cache key injection y caché interna
- [James Kettle — Practical Web Cache Poisoning](https://portswigger.net/research/practical-web-cache-poisoning) (2018)
- [Cloudflare — Cache Deception Armor](https://developers.cloudflare.com/cache/) — la comprobación extensión ↔ `Content-Type`
- [WCVS](https://github.com/Hackmanit/Web-Cache-Vulnerability-Scanner) — las clases `css`, `cloaking`, `encoding`, `pollution` y `smuggling` · [Param Miner](https://github.com/PortSwigger/param-miner)
