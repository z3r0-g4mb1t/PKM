---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
Descripción: "Overrides de respuesta en S3, cabeceras internas de Envoy y debugging de Akamai - cuando el componente hace lo que documenta y eso basta para comprometerlo"
Fecha de actualización: 2026-12-22
Nota previa: "[[02 - Inyección en workflows de CI-CD]]"
Nota siguiente: "[[04 - Fuga de código por source maps y artefactos de build]]"
Area: "[[Supply chain web.base|Supply chain web]]"
---

La investigación de Zakhar Fedotkin de diciembre de 2026 formaliza una clase que estaba suelta: <mark style="background: #ADCCFFA6;">features de infraestructura que funcionan exactamente como su documentación dice, expuestas a un cliente que no debería poder activarlas</mark>. No hay CVE, no hay versión vulnerable, no hay parche. Hay una configuración que deja al cliente hablar con el edge.

> [!important]+ Todo lo que sigue es la afirmación del investigador
> Los objetivos del artículo están redactados (un banco, un fabricante de coches, una plataforma de construcción de webs sin nombrar), así que los impactos concretos **no son verificables de forma independiente**. Lo que sí es verificable y reutilizable es el **mecanismo**, que es lo que esta nota recoge.

# AWS S3: los overrides de `GetObject`

La API de S3 permite al cliente alterar las cabeceras de la respuesta con parámetros de query: `response-content-type`, `response-content-disposition` y compañía. Pensados para que una aplicación sirva una descarga con el nombre correcto.

El problema aparece cuando <mark style="background: #FF5582A6;">un proxy firma las peticiones `GetObject` con sus propias credenciales y deja pasar los parámetros del cliente</mark>. Entonces cualquiera puede decidir con qué `Content-Type` se sirve un objeto:

```http
GET /vendor.js?response-content-type=text/html
```

El bundle de JavaScript de la aplicación se sirve como HTML y se renderiza. El artículo aprovecha un gadget de constantes de cadena de AngularJS viejo dentro del propio bundle — el mismo tipo de gadget que en [[05 - Bypass de CSP|los bypass de CSP]].

Y el agravante: **`response-content-disposition` y `response-content-type` quedan fuera de la clave de caché de Varnish**, así que la respuesta `text/html` cacheada se sirve a otros usuarios. Es [[03 - Ataques de Web Cache Poisoning|envenenamiento de caché]] por un parámetro *unkeyed* que nadie pensó en keyear porque forma parte de la API de otro servicio.

## Wasabi: cualquier cabecera `response-`

En Wasabi el comportamiento es más amplio: <mark style="background: #FFB86CA6;">cualquier parámetro que empiece por `response-` se devuelve como cabecera</mark>. Dos consecuencias documentadas en el artículo:

```http
GET /?response-refresh=0;   url=http://psres.net/
```

Eso produce una cabecera `Refresh` → **open redirect**. Y lo más serio:

```http
POST /?response-content-length=1337
```

`Content-Length` y `Transfer-Encoding` se pueden sobrescribir, lo que abre **response smuggling** ([[06 - Introducción a HTTP Request Smuggling|smuggling]]): si tú controlas la longitud declarada de una respuesta, controlas dónde cree el proxy que empieza la siguiente.

# Envoy: cabeceras internas sin sanear

Envoy distingue peticiones internas de externas y **no sanea las cabeceras internas** de las primeras. Si Envoy está detrás de otro proxy que hace que todo le llegue clasificado como interno, el cliente puede poner cabeceras `X-Envoy-*`:

| Cabeceras | Efecto reportado |
| - | - |
| `X-Envoy-Upstream-Rq-Per-Try-Timeout-Ms: 1` + `X-Envoy-Max-Retries: 1000` | <mark style="background: #8000E1A6;">~1.000 peticiones al backend desde **una** petición</mark> — amplificación de reintentos |
| `X-Envoy-Upstream-Rq-Per-Try-Timeout-Ms` (variando) | Enumeración de servicios internos por el tiempo de respuesta |
| `X-Envoy-Upstream-Alt-Stat-Name` | Blind XSS en la página `/stats` del interfaz de administración |

La amplificación de reintentos es un hallazgo de impacto real y fácil de demostrar sin causar daño (basta medir, no hace falta mandar mil). Es, de hecho, un vector de [[00 - Introducción a ReDoS|agotamiento de recursos]] con una sola petición.

> [!warning]+ El XSS del admin no se arregló, y el motivo importa
> Los mantenedores de Envoy **excluyeron el interfaz de administración de su modelo de amenaza** y no lo arreglaron. <mark style="background: #FFB8EBA6;">Eso no significa que no sea reportable al cliente</mark>: significa que el hallazgo es "el interfaz de administración de Envoy está accesible", que es un problema de configuración del cliente, y el XSS es la demostración del impacto. Reportarlo como bug de Envoy te lo cierran; reportarlo como exposición del admin, no.

# Akamai: del debugging a SSRF y bypass de CSP

La cadena más larga del artículo, y la que mejor ilustra que estas features encadenan:

1. **`Pragma: akamai-x-get-extracted-values`** devuelve variables internas en `X-Akamai-Session-Info`, entre ellas un secreto que el artículo llama "JWT" (<mark style="background: #FFB8EBA6;">aclarando que no lo es</mark>). Ese token dio acceso a un sitio de desarrollo con `Authorization: token <token>`.
2. **EdgeWorkers**: las trazas de depuración requieren un token HMAC en `Akamai-Ew-Trace`, que la clave filtrada permite generar.
3. Con las trazas, se ve que un parámetro `page` se **concatena** en una URL. `GET /?page=@psres.net` apunta a otro host alojado en Akamai → **SSRF**, limitado porque la red de Akamai bloquea peticiones fuera de ella. Es el patrón de concatenación de [[05 - Evasión de defensas SSRF|la evasión de defensas SSRF]]: el `@` convierte lo anterior en userinfo.
4. **Bypass de CSP por reescritura de nonce**: el payload

```text
GET /?page=@psres.net#'><script nonce=''>alert(1)</script>
```

   recibe su `nonce` **sustituido por el válido** por el propio EdgeWorker, así que el script pasa la CSP. <mark style="background: #FF5582A6;">La infraestructura que implementa la defensa es la que la rompe</mark>.
5. **NetStorage**: cabeceras de depuración expusieron credenciales de la API, y según el artículo había ficheros legibles entre cuentas.

Esta cadena es la fase de infraestructura del [[09 - Playbook de supply chain web|playbook]].

# Cómo se busca esto

El método es el del artículo, y es simple de formular: **mandar parámetros y cabeceras que el edge pueda interpretar, y mirar si algo cambia en la respuesta**.

1. **Fingerprint del edge** primero — `Server`, `Via`, `X-Cache`, `X-Amz-*`, cookies de Akamai/Cloudflare/Fastly. Sin saber qué hay delante, no sabes qué vocabulario probar.
2. **Parámetros de query con prefijos del proveedor**: `response-*` (S3/Wasabi), y los que documente el proveedor concreto.
3. **Cabeceras internas**: `X-Envoy-*`, `X-Forwarded-*`, `Pragma:` con los valores de debugging del proveedor, las `X-Akamai-*`.
4. **Medir, no asumir**: la señal es un cambio en la respuesta (cabecera nueva, tiempo distinto, código distinto), igual que en [[10 - Bypass de validación del Host Header|los bypass de Host]].

Herramientas publicadas con la investigación: [`d0ge/bart`](https://github.com/d0ge/bart) (la herramienta, un wordlist de cabeceras y skills de agente) y checks en [`PortSwigger/bambdas`](https://github.com/PortSwigger/bambdas) — que se cargan como se describe en [[02 - Bambdas - filtrar y clasificar tráfico con código|la nota de Bambdas]].

> [!danger]+ La amplificación de reintentos es un DoS
> `X-Envoy-Max-Retries: 1000` multiplica por mil la carga sobre el backend. **Demostrar que el parámetro se acepta no requiere mandar mil peticiones**: con un valor bajo (2-3) y la medición del número de peticiones que llegan ya tienes la prueba. Enviar el valor alto contra producción es un DoS, esté o no en el alcance. El artículo recomienda explícitamente un entorno Docker aislado para su herramienta.

## Fuentes

- [PortSwigger Research — Pwned as intended: weaponizing documentation at scale](https://portswigger.net/research/pwned-as-intended) (Zakhar Fedotkin, 12-dic-2026) — **toda la materia de esta nota**: los overrides de `GetObject` y su exclusión de la clave de caché de Varnish, el prefijo `response-` de Wasabi con el open redirect y el override de `Content-Length`, las tres cabeceras de Envoy con sus efectos y la postura de los mantenedores sobre el admin, y la cadena de Akamai completa (Pragma → token → `Akamai-Ew-Trace` → SSRF → reescritura de nonce → NetStorage)
- Herramientas: [d0ge/bart](https://github.com/d0ge/bart) · [PortSwigger/bambdas](https://github.com/PortSwigger/bambdas)
- Consultado el 2026-12-21. Los objetivos del artículo están redactados: los impactos concretos son la afirmación del investigador, no verificados aquí
