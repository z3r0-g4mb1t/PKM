---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
Descripción: "Redirigir las peticiones que el propio front-end emite: un path traversal en el cliente que convierte la aplicación en el ejecutor del ataque y anula los tokens CSRF"
Fecha de actualización: 2026-12-17
Nota previa: "[[13 - Escalado de Self-XSS]]"
Nota siguiente: "[[15 - Persistencia post-XSS con Service Workers]]"
Area: "[[XSS Avanzado.base|XSS Avanzado]]"
---
<mark style="background: #ADCCFFA6;">El `Client-Side Path Traversal` (CSPT) ocurre cuando el front-end construye la ruta de una petición a la API con datos que controlas, sin normalizarlos</mark>. Inyectando `../` cambias a qué endpoint va la petición que **la propia aplicación** emite.

Parece menor y no lo es, por una razón que lo coloca en una categoría propia: la petición maliciosa la lanza el código legítimo de la aplicación, desde su propio origen, con todo lo que eso arrastra.

# Por qué los tokens CSRF no sirven

```javascript
// Patrón vulnerable, omnipresente en SPAs
const id = new URLSearchParams(location.search).get('id');
await fetch(`/api/v1/users/${id}/preferences`, {
  method: 'POST',
  headers: {'X-CSRF-Token': token},     // ← el token va puesto, y es válido
  credentials: 'include',
  body: JSON.stringify(datos)
});
```

Con `?id=../../../admin/promote`, la URL que el navegador resuelve es `/api/v1/admin/promote`. Y esa petición lleva:

| Defensa | Por qué no aplica |
| - | - |
| Token anti-CSRF | <mark style="background: #FF5582A6;">Lo pone el front-end legítimo: es un token válido</mark> |
| `SameSite` | La petición es *same-site*: la lanza la propia aplicación |
| Validación de `Origin`/`Referer` | El origen es el correcto |
| Cabecera personalizada (`X-Requested-With`) | La pone el cliente legítimo |
| CORS | Es same-origin |

<mark style="background: #8000E1A6;">Eso es el `CSPT2CSRF`: un CSRF que atraviesa todas las defensas anti-CSRF porque no es cross-site</mark>. Es la razón del subtítulo del trabajo original de Doyensec: *"CSRF is dead, long live CSRF"*.

# Las dos piezas

Como en [[09 - Prototype Pollution hacia XSS|prototype pollution]], hace falta encadenar dos cosas:

1. <mark style="background: #ADCCFFA6;">El **source/sink**: un punto donde tu dato entra en la ruta de una petición</mark> sin codificarse.
2. El **gadget**: un endpoint de la API al que valga la pena redirigir la petición, compatible con el **método** y el **cuerpo** que el sink envía.

La segunda restricción es la que define el ataque y la que la gente ignora: si el sink hace un `POST` con un cuerpo JSON concreto, solo puedes alcanzar endpoints que acepten ese método y toleren ese cuerpo. <mark style="background: #FFB8EBA6;">Buscar el gadget consiste en cruzar la lista de endpoints de la API con el método del sink</mark>.

## Sources, por frecuencia

| Source | Ejemplo |
| - | - |
| Parámetro de query | `?id=`, `?file=`, `?next=`, `?return=` |
| Parámetro de ruta del router del front | `/app/user/<id>` leído con `useParams()` |
| Fragmento | `#/document/<id>` |
| <mark style="background: #FFB86CA6;">Dato de una respuesta de API</mark> | Un campo guardado que el front usa para construir otra ruta → **CSPT almacenado**, sin interacción |
| `postMessage` | Ver [[12 - XSS vía postMessage]] |

El cuarto es el más valioso: si un campo que puedes guardar (un nombre de fichero, un identificador externo) se usa después para construir una ruta, el ataque se dispara solo cuando la víctima carga la página, sin enlace ni clic.

# Los tres resultados

## 1. CSRF con efecto secundario

Redirigir un `POST`/`PUT`/`DELETE` a un endpoint que cambia estado: promover un usuario, borrar un recurso, cambiar una configuración, invitar a una cuenta. Es el impacto principal.

```text
?id=../../admin/users/1337/roles
?id=../../../account/email        (si el cuerpo que envía el sink encaja)
?id=../../tokens                  (POST → crear una API key)
```

## 2. Exfiltración de datos

Si el sink es un `GET` y **la respuesta se renderiza** en la página, redirigirlo a otro endpoint muestra datos que no deberías ver. Y si además el componente los pinta sin escapar, se convierte en el tercer caso.

## 3. CSPT hacia XSS

<mark style="background: #FF5582A6;">El caso que conecta esta nota con el resto del sub-tema</mark>: el front-end pide un recurso cuya ruta controlas y mete la respuesta en el DOM. Si consigues apuntar a un endpoint cuyo **contenido** tú controlas —tu propio perfil, un fichero que has subido, un comentario tuyo— controlas lo que se renderiza:

```javascript
// Sink vulnerable: ruta controlada + respuesta al DOM
const r = await fetch(`/api/v1/templates/${nombre}`);
contenedor.innerHTML = await r.text();      // ← y tú decides qué devuelve
```

```text
?nombre=../../uploads/mi-fichero.html
?nombre=../../users/me/bio          (tu propia bio, con el payload dentro)
```

Es un XSS almacenado construido sin que ningún campo reflejado ni ningún sanitizador haya fallado: la aplicación ha ido a buscar tu payload por su propio pie.

# Encontrarlo

> [!important]+ El método
> 1. **Inventariar los sinks**: dónde entra un dato en una plantilla de URL. En el bundle:
>    ```shell-session
>    $ grep -nE 'fetch\(`[^`]*\$\{|axios\.[a-z]+\(`[^`]*\$\{|url *= *`[^`]*\$\{' bundle.js
>    ```
>    Y en caliente, con el **DevTools** abierto en la pestaña Network: cambia un parámetro de la URL y observa si alguna petición saliente cambia su **ruta** (no solo su query).
> 2. **Probar el traversal**: `../`, `..%2f`, `..%252f`, `....//`, y la variante absoluta (`/otro/endpoint`) por si la plantilla concatena sin barra.
> 3. **Confirmar en Network** que la petición sale con la ruta alterada. Este paso es el que distingue un CSPT real de una suposición.
> 4. **Buscar el gadget**: lista los endpoints de la API (de la documentación, del propio bundle, de un `/openapi.json`) y filtra por el método del sink.

**Herramientas**, de la investigación original:

- <mark style="background: #FFB86CA6;">[`CSPTBurpExtension`](https://github.com/doyensec/CSPTBurpExtension)</mark> (Doyensec): detecta sinks de CSPT en el tráfico y ayuda a construir la cadena hasta el gadget. Es la pieza que hace el trabajo repetitivo.
- [`CSPTPlayground`](https://github.com/doyensec/CSPTPlayground): laboratorio con los escenarios vulnerables, para practicar los tres resultados antes de buscarlos en un objetivo real.
- **Eval Villain** o **DOM Invader** para ver qué entrada alimenta qué llamada.

# Defensa

La corrección es de una línea, y hay que entender por qué funciona:

```javascript
await fetch(`/api/v1/users/${encodeURIComponent(id)}/preferences`, ...);
```

<mark style="background: #ADCCFFA6;">`encodeURIComponent` codifica la barra como `%2F`</mark> —a diferencia de `encodeURI`, que la deja pasar—, así que el segmento deja de poder escapar de su posición. Complementos:

- **Validar el formato** del identificador (`/^[0-9a-f-]{36}$/` para un UUID) antes de usarlo. Es más robusto que codificar, porque no depende de cómo trate el `%2F` la infraestructura.
- Construir las URLs con la API `URL`/`URLSearchParams` en lugar de con *template literals*.
- En el **servidor**, no confiar en que el cliente mande rutas bien formadas: autorizar cada endpoint por sí mismo. <mark style="background: #FF5582A6;">Si `/api/v1/admin/promote` solo comprueba el token CSRF y no el rol del usuario, el CSPT es el síntoma y la autorización rota es la enfermedad</mark>.

> [!warning]+ El matiz del `%2F`
> Codificar no siempre basta, porque algunos servidores y proxies **normalizan o decodifican** `%2F` antes de enrutar, reabriendo el traversal. Por eso la validación de formato es la defensa primaria y la codificación la secundaria. Si auditas una corrección basada solo en `encodeURIComponent`, prueba `..%252f` y comprueba qué ruta llega al backend.

> [!info]+ Casos reales con CVE
> Tres CSPT2CSRF públicos y verificados —dos en Mattermost (uno con sink `POST`) y uno en el plugin JSON datasource de Grafana—, con el endpoint vulnerable exacto de cada uno, están tabulados en [[07 - Variantes de CSRF - login CSRF, method override y CSPT2CSRF#Casos reales verificados]], junto al encadenamiento GET→POST que usa la subida de ficheros como gadget.

El último vector del sub-tema es el que convierte un XSS puntual en control persistente del origen: [[15 - Persistencia post-XSS con Service Workers]].

> [!info]+ Fuentes de referencia
> - [Doyensec — Client-Side Path Traversal (CSPT)](https://blog.doyensec.com/2023/06/09/client-side-path-traversal.html) y el whitepaper *"Exploiting Client-Side Path Traversal — CSRF is dead, long live CSRF"* (Maxence Schmitt, OWASP AppSec Lisbon 2024).
> - [`CSPTBurpExtension`](https://github.com/doyensec/CSPTBurpExtension) · [`CSPTPlayground`](https://github.com/doyensec/CSPTPlayground)
> - [MDN — `encodeURIComponent()`](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/encodeURIComponent) — qué codifica frente a `encodeURI`.
