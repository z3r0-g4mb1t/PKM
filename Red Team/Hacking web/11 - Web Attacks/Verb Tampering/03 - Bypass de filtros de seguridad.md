---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Verb-Tampering
Descripción: "Cuando el filtro inspecciona una fuente de parámetros y el sink lee otra, el payload viaja por el hueco: cómo medir qué fuente gana en una sola petición"
Fecha de actualización: 2026-12-11
Nota previa: "[[02 - Bypass de autenticación básica]]"
Nota siguiente: "[[04 - Detección, evasión y prevención de Verb Tampering]]"
Area: "[[Verb Tampering.base|Verb Tampering]]"
---
Segundo vector, más frecuente y más peligroso que el de configuración: **código que valida una fuente de parámetros y ejecuta con otra**. El verb tampering deja <mark style="background: #FFB86CA6;">colar un payload de inyección por el hueco entre lo que se inspecciona y lo que se honra</mark>.

Es más peligroso porque no es un error de hardening que una guía de configuración vaya a detectar: es una línea de código que parece correcta.

# El escenario

En el *File Manager*, crear un fichero con caracteres especiales (`test;`) devuelve `Malicious Request Denied!`. Hay un filtro anti-inyección en el back-end, y por el camino normal bloquea todo.

El código responsable:

```php
if (isset($_REQUEST['filename'])) {
    if (!preg_match('/[^A-Za-z0-9. _-]/', $_POST['filename'])) {
        system("touch " . $_REQUEST['filename']);
    } else {
        echo "Malicious Request Denied!";
    }
}
```

<mark style="background: #ADCCFFA6;">El `preg_match` inspecciona `$_POST['filename']`; el `system()` ejecuta con `$_REQUEST['filename']`</mark>, que engloba `GET` y `POST`. Esa es la incoherencia explotable, y cabe en dos líneas consecutivas.

# Explotación

El formulario envía por `POST`, así que `$_POST['filename']` contiene `test;` y el filtro lo bloquea. La jugada es <mark style="background: #FF5582A6;">mover el payload de `POST` a `GET`</mark>:

```http
GET /index.php?filename=file1;%20touch%20file2; HTTP/1.1
Host: target
```

Lo que ocurre, paso a paso:

1. `$_POST['filename']` está **vacío**. `preg_match('/[^A-Za-z0-9. _-]/', '')` no encuentra coincidencias y devuelve `0`; `!0` es `true` → <mark style="background: #8000E1A6;">el filtro da por bueno un valor que nunca examinó</mark>.
2. `$_REQUEST['filename']` sí lee el valor de la query string → se ejecuta `touch file1; touch file2;`.

Ambos ficheros aparecen en el directorio: [[00 - Introducción a Command Injection|command injection]] confirmada, saltándose un filtro que por sí mismo era correcto.

> [!warning]+ Corrección al material de HTB
> El writeup original, en el paso de confirmación, indica "cambiar de nuevo a `POST`". Es **incorrecto**: con el payload en `POST`, `$_POST['filename']` vuelve a contener los caracteres especiales y el filtro bloquea. El bypass exige que el payload esté en una fuente que `$_REQUEST` recoja **y el filtro no mire**. La regla mental correcta: <mark style="background: #FF5582A6;">el payload va donde el filtro NO mira pero el sink SÍ lee</mark>.

# El paso que falta: medir qué fuente gana

Lo anterior funciona porque conocemos el código. En caja negra no lo conoces, y la pregunta que hay que responder antes de diseñar el payload es: <mark style="background: #ADCCFFA6;">si el mismo parámetro llega por dos vías con valores distintos, ¿cuál usa la aplicación?</mark>

Se mide en **una** petición, enviando un valor distinguible por cada fuente:

```http
POST /endpoint?user=AAAA HTTP/1.1
Host: target
Content-Type: application/x-www-form-urlencoded

user=BBBB
```

La respuesta —o el efecto— te dice qué fuente ganó. Con eso ya sabes dónde colocar el payload y dónde colocar el valor inocuo:

| Lo que observas | Qué significa | Dónde va el payload |
| - | - | - |
| La app usa `AAAA` | Gana la query string | Payload en `GET`, valor limpio en el cuerpo |
| La app usa `BBBB` | Gana el cuerpo | Payload en el cuerpo, valor limpio en `GET` |
| La app usa `AAAABBBB` o `AAAA,BBBB` | **Concatena** las fuentes | Partir el payload entre las dos para romper la firma del WAF |
| Error o rechazo | Hay validación de duplicados | Probar una sola fuente a la vez |

<mark style="background: #FFB8EBA6;">La tercera fila es la más interesante y la menos conocida</mark>: algunas plataformas unen los valores duplicados en vez de elegir uno. Si la app concatena, puedes partir un payload en dos mitades que por separado no disparan ninguna regla.

> [!important]+ Precedencias por defecto que conviene conocer
> Son el punto de partida, no la verdad —cada aplicación puede alterarlas—, así que la medición de arriba manda sobre la tabla:
>
> | Plataforma | Fuente combinada | Comportamiento por defecto |
> | - | - | - |
> | PHP | `$_REQUEST` | Lo rige `request_order` en `php.ini` (por defecto `GP`: primero `GET`, luego `POST` **sobrescribe**) |
> | PHP (duplicados) | `?a=1&a=2` | <mark style="background: #FFB8EBA6;">Gana el último</mark>; con `a[]=1&a[]=2` se obtiene un array |
> | Flask / Werkzeug | `request.values` | Combina `args` y `form`; gana el primero del `CombinedMultiDict` |
> | Rails | `params` | Mezcla ruta, query y cuerpo |
> | Express | `req.query` y `req.body` | **No** se combinan por defecto: el bug está en el código que los une a mano |
> | Django | `request.GET` / `request.POST` | **No** se combinan |
>
> El patrón a buscar en una revisión de código es cualquier acceso a la fuente **combinada** cuando la validación usó una fuente **concreta**.

# Generalización: el mismo bug sin `$_REQUEST`

El patrón —filtro sobre una fuente, ejecución sobre otra— es un caso de <mark style="background: #FFB8EBA6;">**HTTP Parameter Pollution** cruzando el límite de método</mark>, y en producción aparece de formas más sutiles que dos líneas seguidas:

- Un **middleware de validación** que parsea solo el cuerpo JSON mientras el handler lee también query params. Muy común en APIs con validación por esquema.
- Un **WAF** que inspecciona el cuerpo de los `POST` pero no la query string de un `PUT` o un `PATCH`.
- Una **capa de normalización** que sanea la entrada y la guarda en una variable nueva, mientras el sink sigue leyendo la original.
- Dos **parsers distintos** del mismo cuerpo: el middleware lo lee como `form-urlencoded` y el handler lo reparsea como `multipart`, o al contrario.
- **Precedencia de duplicados** entre capas: si el WAF lee el primer `filename` y la app el último, basta enviar los dos.

> [!example]+ El caso que más veces he visto descrito en informes públicos
> Una API con validación por esquema (JSON Schema, Pydantic, Joi) sobre el cuerpo, y un handler que además acepta el mismo campo por query string para "compatibilidad". <mark style="background: #FF5582A6;">El esquema no valida lo que no está en el cuerpo</mark>: el campo llega por query, no pasa por ninguna regla y entra directo al sink. El indicio en caja negra es que el endpoint acepta el parámetro por los dos sitios.

La caza sistemática de estas incoherencias está en [[04 - Detección, evasión y prevención de Verb Tampering|Detección y evasión]]; la automatización, en [[05 - Herramientas para HTTP Verb Tampering|Herramientas]].

> [!info]+ Fuentes de referencia
> - [OWASP WSTG — Testing for HTTP Parameter Pollution](https://owasp.org/www-project-web-security-testing-guide/v42/4-Web_Application_Security_Testing/07-Input_Validation_Testing/04-Testing_for_HTTP_Parameter_Pollution)
> - [OWASP WSTG — Testing for HTTP Verb Tampering](https://owasp.org/www-project-web-security-testing-guide/v41/4-Web_Application_Security_Testing/07-Input_Validation_Testing/03-Testing_for_HTTP_Verb_Tampering)
> - [PHP — `request_order` y `variables_order`](https://www.php.net/manual/en/ini.core.php#ini.request-order) — la precedencia real de `$_REQUEST`.
> - HTB Academy — *Web Attacks* (módulo base, 2021)
