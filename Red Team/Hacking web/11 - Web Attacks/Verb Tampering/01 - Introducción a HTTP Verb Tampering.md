---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Verb-Tampering
  - Tipo/Introduccion
Descripción: "La clase sobrevive porque la decisión de autorización y la de enrutado se toman en capas distintas, y entre ellas el método puede cambiar"
Fecha de actualización: 2026-12-11
Nota previa: "[[00 - Introducción a los Web Attacks]]"
Nota siguiente: "[[02 - Bypass de autenticación básica]]"
Area: "[[Verb Tampering.base|Verb Tampering]]"
---
<mark style="background: #ADCCFFA6;">El `HTTP Verb Tampering` explota que una decisión de seguridad se tomó en función del **método** de la petición, y el método no es un dato de confianza</mark>: lo elige el cliente, y puede cambiar entre el punto donde se decide y el punto donde se actúa.

La formulación habitual —"el servidor no trata todos los verbos de forma coherente"— describe el síntoma. La causa es más precisa y más útil para buscarlo.

# Los nueve métodos y lo que importa de cada uno

[HTTP define nueve métodos](https://developer.mozilla.org/en-US/docs/Web/HTTP/Methods). Las dos columnas de la derecha son las que deciden el comportamiento de caches, proxies y frameworks, y por tanto las que explotas:

| Verbo | Qué hace | Seguro | Idempotente | Interés ofensivo |
| - | - | - | - | - |
| `GET` | Lee un recurso | Sí | Sí | El caso base de comparación |
| `HEAD` | Igual que `GET` pero sin cuerpo | Sí | Sí | <mark style="background: #FF5582A6;">Ejecuta la misma lógica que `GET` y rara vez aparece en las reglas</mark> |
| `POST` | Envía datos a procesar | No | No | El verbo que el WAF sí inspecciona |
| `PUT` | Escribe el cuerpo en la ruta dada | No | Sí | Subida en el webroot → `RCE` ([[00 - Introducción a los File Upload Attacks\|File Upload]]) |
| `DELETE` | Borra el recurso | No | Sí | Borrado no autorizado |
| `PATCH` | Modificación parcial | No | No | Escritura parcial, a menudo sin validar |
| `OPTIONS` | Lista métodos aceptados | Sí | Sí | Enumeración vía cabecera `Allow` |
| `TRACE` | Refleja la petición recibida | Sí | Sí | Ver qué cabeceras inyectan los proxies intermedios |
| `CONNECT` | Abre un túnel TCP | No | No | Proxy abierto si el servidor lo honra hacia terceros |

<mark style="background: #FFB8EBA6;">"Seguro" en la spec significa *sin efectos de lado previstos*, no *sin efectos*</mark>. Es una promesa que la aplicación puede incumplir, y el incumplimiento es el bug: un `GET` que borra algo, o un `HEAD` que ejecuta una acción. Y tiene una consecuencia que suele pasarse por alto: <mark style="background: #FFB86CA6;">las caches intermedias guardan respuestas de `GET` y `HEAD`</mark>, así que un endpoint con efectos de lado accesible por `GET` es además una primitiva de [[01 - Introducción a Web Cache Poisoning|cache poisoning]], no solo de bypass.

> [!important]+ Por qué `HEAD` dispara la acción: el mecanismo real
> No es magia ni una peculiaridad de Apache. <mark style="background: #ADCCFFA6;">La mayoría de servidores y frameworks implementan `HEAD` ejecutando el handler de `GET` y **descartando el cuerpo** al serializar la respuesta</mark>. nginx lo hace, Apache lo hace, y los routers de Express, Flask (vía Werkzeug) y Rails derivan `HEAD` de la ruta `GET` automáticamente.
>
> Para el atacante eso significa dos cosas: que todo efecto de lado del `GET` ocurre igual con `HEAD`, y que <mark style="background: #FF5582A6;">no verás ninguna salida que te confirme nada</mark>. La confirmación tiene que venir de observar el estado de la aplicación después, no de la respuesta.

# El modelo de capas: dónde vive el bug

Una petición atraviesa varias capas, y **cualquiera de ellas puede tomar una decisión basada en el método**:

```mermaid
flowchart TD
    A["Cliente"] --> B["CDN / WAF<br/>regla: 'inspecciona el body de los POST'"]
    B --> C["Reverse proxy<br/>nginx: limit_except GET POST"]
    C --> D["Servidor web<br/>Apache &lt;Limit&gt; · IIS verbs"]
    D --> E["Middleware del framework<br/>routing por método · method override"]
    E --> F["Código de la app<br/>$_REQUEST vs $_POST"]
    F --> G[("Acción")]
    style B fill:#ffe0e0
    style D fill:#ffe0e0
    style E fill:#fff0d0
```

<mark style="background: #8000E1A6;">El verb tampering existe cuando la capa que autoriza y la capa que actúa no ven el mismo método, o no miran la misma fuente de datos</mark>. Y hay un mecanismo diseñado precisamente para que el método cambie a mitad de camino: el *method override* (`X-HTTP-Method-Override`, `_method`), que existe porque los formularios HTML solo saben enviar `GET` y `POST`. <mark style="background: #FF5582A6;">Una funcionalidad de compatibilidad es, vista desde el ataque, un cambio de método **después** de que el borde decidiera</mark>.

Esa es la razón de que la clase no haya muerto con los frameworks modernos: el routing explícito arregla la capa F, no las capas B, C y D.

# Las dos causas raíz canónicas

## 1. Configuración que autoriza por lista de verbos

```xml
<Limit GET POST>
    Require valid-user
</Limit>
```

Exige autenticación para `GET` y `POST`. Un `HEAD` —aceptado por el servidor y fuera de la lista— llega al recurso <mark style="background: #FFB86CA6;">sin pasar por la autenticación</mark>.

```mermaid
flowchart LR
    A[Atacante] -->|"HEAD /admin/reset.php"| B{"¿El método está en<br>Limit GET POST?"}
    B -->|"No: HEAD queda fuera"| C["No se exige valid-user"]
    C --> D[("La acción se ejecuta<br>sin credenciales")]
    B -->|"Sí: GET / POST"| E["401 Unauthorized"]
```

No es exclusivo de Apache. El equivalente en IIS es el atributo `verbs` de las reglas de `<authorization>` en `web.config`, y en nginx la directiva `limit_except`. <mark style="background: #FFB8EBA6;">Las tres comparten el mismo defecto de diseño</mark>: enumeran los verbos a los que aplica la regla, en vez de los verbos a los que **no** aplica.

## 2. Código que valida una fuente y honra otra

```php
$pattern = "/^[A-Za-z\s]+$/";
if (preg_match($pattern, $_GET["code"])) {
    $query = "Select * from ports where port_code like '%" . $_REQUEST["code"] . "%'";
}
```

El filtro mira `$_GET["code"]`; la consulta usa `$_REQUEST["code"]`, que engloba `GET` **y** `POST`. Manda la inyección por `POST`: `$_GET["code"]` va vacío y pasa el filtro, pero `$_REQUEST["code"]` sí lleva el payload, y la [[00 - Introducción a SQL Injection|SQLi]] se ejecuta. <mark style="background: #FFB8EBA6;">Esta variante es bastante más frecuente que la de `.htaccess`</mark>, porque es un error de programación que ninguna guía de hardening cubre.

> [!important]+ La clave conceptual
> El bug no es "aceptar `HEAD`" ni "usar `$_REQUEST`" por separado. Es la **discrepancia** entre lo que se valida y lo que se honra. Siempre que el control y la acción miran fuentes distintas —método, parámetro, cabecera—, hay verb tampering. <mark style="background: #8000E1A6;">Formulado así, el mismo reflejo te sirve para encontrar la clase en tecnologías que no existían cuando se escribió el `<Limit>`</mark>.

# Dónde sigue vivo en 2026

| Superficie | Por qué sigue funcionando |
| - | - |
| **Cabeceras de method override** | `X-HTTP-Method-Override`, `X-HTTP-Method`, `X-Method-Override`: el borde ve un `POST`, el back-end ejecuta un `DELETE` |
| **Spoofing `_method`** | Rails, Laravel y Symfony lo soportan por compatibilidad con formularios |
| **Verbos arbitrarios** | Muchas configuraciones de Apache tratan un método desconocido (`FOO`) como `GET`, evadiendo reglas que listan solo verbos estándar |
| **Reglas de WAF por método** | Una regla que inspecciona solo el cuerpo de los `POST` deja la query string de un `PUT` sin revisar |
| **APIs** | El control de acceso por método mal hecho es `BFLA` ([[05 - Broken Function Level Authorization (API5)\|API5:2023]]) |
| **Endpoints de servicio** | Healthchecks, webhooks y rutas de administración internas suelen escapar al routing declarativo |

> [!warning]+ Qué vale esto en un informe
> Un verb tampering **por sí solo** —"el servidor acepta `TRACE`", "`OPTIONS` revela la cabecera `Allow`"— es `informational` y en bug bounty se cierra como N/A. <mark style="background: #FF5582A6;">Lo que se paga es el efecto: la acción privilegiada que ejecutaste, el filtro que saltaste, los datos que leíste</mark>. Documenta siempre el bypass **más** su consecuencia, y si no logras una consecuencia, no lo reportes como vulnerabilidad: anótalo como observación de configuración.

Los dos vectores canónicos son los que siguen: [[02 - Bypass de autenticación básica|saltar HTTP Basic Auth]] (configuración) y [[03 - Bypass de filtros de seguridad|saltar un filtro de inyección]] (código).

> [!info]+ Fuentes de referencia
> - [MDN — HTTP request methods](https://developer.mozilla.org/en-US/docs/Web/HTTP/Methods) — los nueve métodos, y las propiedades *safe* e *idempotent*.
> - [OWASP WSTG — Testing for HTTP Verb Tampering](https://owasp.org/www-project-web-security-testing-guide/v41/4-Web_Application_Security_Testing/07-Input_Validation_Testing/03-Testing_for_HTTP_Verb_Tampering)
> - [The Hacker Recipes — HTTP methods](https://www.thehacker.recipes/web/config/http-methods) — cabeceras de override y `_method`.
> - [HackTricks — 403 & 401 Bypasses](https://book.hacktricks.xyz/network-services-pentesting/pentesting-web/403-and-401-bypasses)
> - [Apache — `<Limit>` y `<LimitExcept>`](https://httpd.apache.org/docs/2.4/mod/core.html#limitexcept) · [nginx — `limit_except`](https://nginx.org/en/docs/http/ngx_http_core_module.html#limit_except)
> - HTB Academy — *Web Attacks* (módulo base, 2021)
