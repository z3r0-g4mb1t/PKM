---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - GraphQL
  - CSRF
Descripción: "Cuándo un endpoint GraphQL se puede disparar desde el navegador de la víctima: los tres content-type que no provocan preflight y qué exige exactamente la prevención de Apollo"
Fecha de actualización: 2026-12-23
Nota previa: "[[08 - Mutations y escalada de privilegios]]"
Nota siguiente: "[[10 - Hasura y el GraphQL gestionado]]"
Area: "[[GraphQL.base|GraphQL]]"
---

El CSRF sobre GraphQL aparece en todas las listas de comprobación como una línea suelta —*"GET Method Query Support (possible CSRF)"*— y casi nunca se explica. Merece explicarse porque <mark style="background: #FFB86CA6;">es la única vulnerabilidad de GraphQL que se dispara desde el navegador de la víctima sin que ella haga nada</mark>, y porque su condición previa descarta la mitad de los objetivos antes de empezar.

# La condición previa: cómo se autentica la API

Esto va primero porque decide si hay hallazgo o no.

| Autenticación | ¿CSRF? |
| - | - |
| **Cookie** (de sesión, `SameSite=None` o `Lax` según el método) | <mark style="background: #FF5582A6;">Sí</mark>: el navegador la adjunta sola en la petición cross-site |
| **HTTP Basic Auth** | <mark style="background: #FF5582A6;">Sí</mark>: el navegador reenvía las credenciales guardadas igual que una cookie. Se olvida siempre, y Apollo lo nombra explícitamente junto a las cookies en su aviso de seguridad |
| `Authorization: Bearer <JWT>` | **No**: el navegador no añade esa cabecera, y ponerla provoca preflight |
| API key en cabecera custom | **No**, por lo mismo |
| Cookie **+** cabecera de doble envío | No, si la cabecera se valida |

<mark style="background: #8000E1A6;">Si la API usa `Bearer`, no hay CSRF y no hay informe</mark> — esto es, con diferencia, la causa nº1 de rechazos en esta categoría. Comprueba primero cómo viaja la sesión, y solo si es cookie sigue leyendo. Un matiz: muchas SPA guardan el JWT en cookie "para que sea HttpOnly" y lo envían automáticamente; eso **sí** es CSRF-able aunque el token sea un JWT.

El resto de fundamentos (SOP, preflight, qué es una *simple request*) está en [[02 - Same-Origin Policy y CORS]]; aquí solo lo que GraphQL añade.

# Por qué GraphQL es especialmente vulnerable

Un formulario HTML o un `fetch()` cross-site solo puede mandar, **sin provocar preflight**, estos tres `Content-Type`:

- `text/plain`
- `application/x-www-form-urlencoded`
- `multipart/form-data`

Ninguno es `application/json`. Y la spec de GraphQL-over-HTTP **exige** `application/json` para POST, así que un servidor estrictamente conforme es inmune por construcción. El problema es que <mark style="background: #ADCCFFA6;">muchos despliegues aceptan más formas de las que la spec define</mark>, por compatibilidad o por un parser configurado a lo ancho (`express.json({ type: '*/*' })` es el clásico). Cada forma aceptada de más es un vector.

La spec es consciente: su §6.2.3 avisa específicamente del riesgo de aceptar `multipart/form-data` y `application/x-www-form-urlencoded`.

# Los cuatro vectores, y cómo se prueban

## 1. Query por GET

```html
<img src="https://target/graphql?query=query%7BdeleteAllDrafts%7Bok%7D%7D">
```

Requiere que el servidor soporte GET. Limitaciones reales:

- **Mutations, no.** La spec obliga a responder 4xx (405 recomendado) a una mutation por GET, y Apollo lo cumple: *"does not permit executing mutations in `GET` requests (just queries)"*. Si una mutation por GET se ejecuta, el servidor es no conforme y ese es ya el hallazgo.
- **Las queries también cambian estado.** Es un antipatrón habitual: `query { markAsRead(id: 1) }`, `query { logout }`, `query { regenerateToken }`. <mark style="background: #FFB8EBA6;">Busca verbos en los nombres de las queries</mark>; cada uno es un CSRF por GET en potencia.
- Es también el vector de **XS-Search**: aunque no puedas leer la respuesta, el tiempo de respuesta o el tamaño pueden filtrar si un recurso existe. Apollo cita explícitamente *"CSRF and XS-Search attacks"* al justificar su prevención.

## 2. POST con `application/x-www-form-urlencoded`

El vector completo: permite mutations.

```html
<form action="https://target/graphql" method="POST">
  <input type="hidden" name="query"
         value="mutation{updateUser(input:{email:&quot;yo@atacante.tld&quot;}){id}}">
</form>
<script>document.forms[0].submit()</script>
```

Para que funcione el servidor tiene que leer `query` del cuerpo urlencoded, que es justo lo que hacen muchos middlewares cuando alguien añadió `bodyParser.urlencoded()` por otra razón.

## 3. POST con `text/plain` y el cuerpo JSON

El truco menos conocido y el que más sobrevive a los filtros, porque el cuerpo **es** JSON válido: solo cambia la etiqueta.

```html
<form action="https://target/graphql" method="POST" enctype="text/plain">
  <input name='{"query":"mutation{deleteAccount{ok}}","x":"' value='"}'>
</form>
```

El truco del `name`/`value` partidos es el estándar para fabricar JSON con un formulario en `text/plain`: el navegador envía `name=value`, y partiendo el JSON por un `=` se reconstruye el objeto. Funciona si el parser del servidor ignora el `Content-Type`.

## 4. `multipart/form-data` y la subida de ficheros

Si la API implementa la *GraphQL multipart request specification* (la que usan `graphql-upload` y Apollo Client para subir ficheros), acepta `multipart/form-data` con campos `operations` y `map`. Eso es un content-type simple: <mark style="background: #FF5582A6;">un CSRF que sube ficheros</mark>, con todo lo que eso encadena ([[00 - Introducción a los File Upload Attacks|file upload]]).

# La prevención de Apollo, en detalle

Importa conocerla al dedillo porque es lo que vas a tener delante y porque marca exactamente qué probar. `csrfPrevention` está **activado por defecto desde Apollo Server 4**, y una petición solo se ejecuta si cumple **al menos una** de estas tres condiciones:

1. Un `Content-Type` distinto de `text/plain`, `application/x-www-form-urlencoded` y `multipart/form-data` — en la práctica, `application/json`.
2. Una cabecera `X-Apollo-Operation-Name` no vacía.
3. Una cabecera `Apollo-Require-Preflight` no vacía.

Las que no cumplen ninguna se rechazan con `400`. Y desde la **v5.5.0** se añadió una restricción extra: *"Apollo Server rejects GET requests which contain a non-empty `Content-Type` other than `application/json`"* (los `GET` **sin** `Content-Type` sí se permiten).

> [!danger]+ Por qué existe esa restricción: `GHSA-9q82-xgwf-vj6h` y el `Content-Type: message/`
> Esa línea de la v5.5.0 no es higiene: es el parche de un aviso de seguridad real, publicado el **2026-03-24** (severidad media, `CVSS:4.0/AV:N/AC:H/AT:N/PR:N/UI:N/VC:L/VI:N/VA:N/SC:L/SI:N/SA:N`, sin CVE asignado). Merece leerse entero porque enseña cómo se rompe una defensa de este tipo:
>
> - **La causa no estaba en Apollo**, sino en el navegador: *"a major browser introduced a bug in 2025 which meant in certain cases, it failed to follow the CORS spec"*. Toda la prevención de CSRF de Apollo se apoya en que el navegador haga el preflight que la spec exige; <mark style="background: #8000E1A6;">cuando el cliente incumple la spec, el control del servidor se cae sin que el servidor cambie nada</mark>.
> - **El impacto fue asimétrico, y es el matiz que importa**: las *mutations* siguieron bloqueadas (*"Apollo Server will still correctly refuse to execute mutations in requests that were not preflighted"*), pero ciertas **queries autenticadas** sí se podían lanzar cross-origin sin preflight. Resultado: no CSRF con efectos, sino **XS-Search** — medir tiempos de respuesta para deducir *"whether fields return null or approximately how many list entries are returned"*.
> - **La primitiva concreta** aparece en el workaround oficial: el disparador es un `Content-Type` que contenga <mark style="background: #FF5582A6;">`message/`</mark>, y la mitigación sin actualizar es bloquear en un proxy cualquier petición con ese fragmento en la cabecera. Es el valor exacto que hay que incluir en la batería de pruebas de content-type, junto a los tres simples.
> - **Solo afecta si la autenticación es por cookie o Basic Auth**: *"GraphQL servers are only vulnerable if they rely on cookies (or HTTP Basic Auth) for authentication"*.
>
> El propio aviso acota la ventana: el navegador planeaba corregirlo en mayo de 2026 y Apollo escribe que *"if it is already past June 2026 and you have not addressed this vulnerability yet, it is likely that you are not currently vulnerable"*. Hoy, por tanto, el vector del navegador está cerrado — pero el servidor sin parchear sigue aceptando `Content-Type: message/rfc822` en un `GET`, y eso es comprobable y reportable como configuración desactualizada. Y la lección general se queda: **una defensa que delega en el cumplimiento del cliente no es una defensa**, lo que refuerza por qué la recomendación de fondo es no autenticar la API con cookies.

> [!important]+ Qué significa esto para el testing
> Las condiciones 2 y 3 son el mecanismo: <mark style="background: #8000E1A6;">exigir una cabecera que un formulario HTML no puede poner</mark>, porque ponerla fuerza un preflight que el CORS del servidor rechazará. Así que la prueba es exactamente esta: manda la operación con los tres content-type simples y **sin** esas cabeceras. Si una pasa, `csrfPrevention` está desactivado (`csrfPrevention: false`), el servidor no es Apollo, o hay un proxy delante que reescribe el `Content-Type`. Y revisa `csrfPrevention: { requestHeaders: [...] }`: esa configuración **sustituye** las dos cabeceras por otras, con lo que un despliegue puede haber elegido una cabecera que sí sea simple.

# Cuando el CORS lo convierte en lectura

El CSRF es ciego: disparas la operación pero no lees la respuesta. Si además la API refleja el `Origin` con `Access-Control-Allow-Credentials: true`, deja de ser ciego y pasa a ser **exfiltración**: el atacante lee cualquier query autenticada, incluido el esquema entero. El detalle del fallo (y por qué `*` + credenciales **no** es explotable) está en [[03 - CORS Misconfigurations]].

Para la API esto se amplifica: con un solo origen reflejado, un `fetch` cross-site recupera de golpe todo lo que la víctima puede ver, en una sola operación con los campos que el atacante elija.

# El transporte que nadie prueba: WebSocket

Las `subscription` viajan por WebSocket, y <mark style="background: #FF5582A6;">el handshake WebSocket **no** está sujeto a la Same-Origin Policy</mark>: el navegador manda la cookie y la única defensa es que el servidor valide la cabecera `Origin`. Si no la valida, cualquier web abre una suscripción autenticada como la víctima y recibe su flujo de eventos. Es *Cross-Site WebSocket Hijacking*, y en GraphQL tiene un agravante: muchos servidores `graphql-ws` aceptan **queries y mutations** por el mismo transporte, no solo suscripciones. Procedimiento y payloads en el área de [[00 - Introducción a los WebSockets|WebSockets]].

# Defensa

| Control | Detalle |
| - | - |
| **Exigir `application/json`** | Rechazar los tres content-type simples. Es la defensa de raíz |
| **Cabecera obligatoria** | `Apollo-Require-Preflight` / `X-Apollo-Operation-Name`, o una propia. Fuerza preflight |
| **No usar cookies** para autenticar la API | `Authorization: Bearer` elimina la clase entera |
| **`SameSite=Lax` o `Strict`** | Mitiga, no elimina: `Lax` sigue permitiendo GET de navegación de primer nivel |
| **CORS estricto** | Allowlist de orígenes, nunca reflejo del `Origin` |
| **`Origin` en el handshake WS** | Validación explícita en el servidor de suscripciones |

Siguiente: el caso en el que el esquema no lo escribe nadie y toda la seguridad es configuración — [[10 - Hasura y el GraphQL gestionado]].

## Fuentes

- [GraphQL over HTTP — §4.4 POST](https://graphql.github.io/graphql-over-http/draft/) (`application/json` obligatorio) y §6.2.3 (aviso sobre `multipart/form-data` y `x-www-form-urlencoded`)
- [Apollo Server — CSRF prevention](https://www.apollographql.com/docs/apollo-server/security/cors): las tres condiciones, el rechazo con `400`, el cambio de la v5.5.0 y *"does not permit executing mutations in `GET` requests"* — consultada el 2026-12-23
- [GHSA-9q82-xgwf-vj6h](https://github.com/apollographql/apollo-server/security/advisories/GHSA-9q82-xgwf-vj6h) — *"Browser bug allows for bypass of XS-Search (read-only Cross-Site Request Forgery) prevention"*, publicado 2026-03-24, severidad media, parcheado en `@apollo/server` v5.5.0 y **sin parche** para los majors anteriores (EOL). De ahí salen el `Content-Type: message/`, la asimetría query/mutation y la condición de cookie o Basic Auth. Consultado vía la API de GitHub el 2026-12-23
- [GHSA-47qc-hrx3-r993](https://github.com/apollographql/apollo-server/security/advisories/GHSA-47qc-hrx3-r993) — CSRF por bypass de validación de origen en `window.postMessage` del Sandbox y el Explorer embebidos (parcheado en 2.7.2 / 3.7.3): si el objetivo sirve la *landing page* embebida, esa página es superficie aparte del endpoint
- PortSwigger — [GraphQL CSRF](https://portswigger.net/web-security/graphql) (vectores `GET` y `x-www-form-urlencoded`)
- [GraphQL multipart request specification](https://github.com/jaydenseric/graphql-multipart-request-spec) — el formato `operations`/`map` que habilita el CSRF con subida
- [Fetch Standard — CORS-safelisted request-header](https://fetch.spec.whatwg.org/#cors-safelisted-request-header) — los tres content-type que no provocan preflight
