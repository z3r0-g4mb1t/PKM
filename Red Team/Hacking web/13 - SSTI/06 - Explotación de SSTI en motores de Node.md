---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Server-Side/SSTI
Descripción: "La CVE de EJS que sí fue bug, las tres de Handlebars de 2026, y el código vulnerable de cada motor - parameter pollution, configuración o payload según cuál sea"
Fecha de actualización: 2026-12-22
Nota previa: "[[05 - SSTI en motores de JavaScript y .NET]]"
Nota siguiente: "[[07 - Prevención de SSTI]]"
Area: "[[SSTI.base|SSTI]]"
---

Identificado el motor, el camino es distinto en cada uno: <mark style="background: #FF5582A6;">parameter pollution en EJS, configuración en Handlebars, y payload de plantilla clásico en Nunjucks y Pug</mark>. Esta nota recorre los cuatro con su código vulnerable.

# EJS: parameter pollution, no inyección de plantilla

El patrón que el mantenedor da por sentado, y que por tanto no es bug de la librería:

```javascript
// VULNERABLE: las opciones del motor salen del usuario
app.get('/page', (req, res) => {
  res.render('index', req.query);     // <- el objeto de datos ES la query
});
```

Ese `req.query` no solo alimenta la plantilla: EJS lo interpreta **también como opciones internas**. De ahí la única vía que EJS sí reconoció y parcheó:

> *"The ejs (aka Embedded JavaScript templates) package 3.1.6 for Node.js allows server-side template injection in `settings[view options][outputFunctionName]`. This is parsed as an internal option, and overwrites the `outputFunctionName` option with an arbitrary OS command (which is executed upon template compilation)."*
>
> — [GHSA-phwq-j96m-2c2q](https://github.com/advisories/GHSA-phwq-j96m-2c2q)

| Dato | Valor |
| - | - |
| Afectadas | `< 3.1.7` |
| Parcheada | `3.1.7` |
| CVSS v3.1 | **9.8 Crítica** (`AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H`) |
| CWE | CWE-74 |

La ruta del parámetro es `settings[view options][outputFunctionName]`: contenedor externo `settings`, interno `view options`.

```http
GET /page?settings[view%20options][outputFunctionName]=x;process.mainModule.require('child_process').execSync('id');var%20x HTTP/1.1
Host: target
```

<mark style="background: #FFB8EBA6;">El valor se escribe **dentro del código generado**</mark>, así que el payload tiene que ser JavaScript sintácticamente válido en ese punto — por eso termina redeclarando la variable. Y se ejecuta *"upon template compilation"*, no al renderizar: no hace falta que la plantilla llegue a pintarse.

Esto se prueba como un [[01 - Parameter tampering y mass assignment|mass assignment]] normal, no como una inyección de plantilla. En el hilo #735 aparecen además `settings[view options][client]` y `settings[view options][escapeFunction]` como camino posterior; el mantenedor lo cerró sin parche, así que trátalo como "puede funcionar, no está reconocido".

El arreglo separa datos de opciones:

```javascript
// Los datos van explícitos, nunca el objeto de la petición entero
res.render('index', { nombre: req.query.nombre });
```

> [!info]+ Las etiquetas de EJS, por si el payload va en la plantilla
> Cuando el vector no es `req.query` sino una plantilla editable, conviene distinguirlas. Lista documentada:
>
> | Etiqueta | Qué hace |
> | - | - |
> | `<%` | *"'Scriptlet' tag, for control-flow, no output"* |
> | `<%=` | *"Outputs the value into the template (escaped)"* |
> | <mark style="background: #FFB86CA6;">`<%-`</mark> | *"Outputs the unescaped value into the template"* — el relevante para XSS |
> | `<%#` | Comentario: sin ejecución ni salida |
> | `<%_` / `_%>` / `-%>` | Control de espacios y saltos de línea |
>
> <mark style="background: #ADCCFFA6;">El `<%` sin signo es el que ejecuta sin imprimir</mark> —el equivalente del `-` de Pug—, y es por tanto el que se usa para una shell sin alterar la salida.

# Handlebars: buscar el `true`, no el payload

Aquí el grep no es de sintaxis de plantilla sino **de configuración**, y son opciones de *runtime* —se pasan al ejecutar la plantilla, no al compilarla—, que es donde no se miran:

```javascript
const tpl = Handlebars.compile(source);

// VULNERABLE: abre el acceso al prototipo en tiempo de ejecución
tpl(datos, {
  allowProtoMethodsByDefault: true,      // <- CVE-2026-106445 lo necesita
  allowCallsToHelperMissing: true        // <- la doc lo llama inseguro
});
```

| Opción | Desde | Por defecto | Qué abre |
| - | - | - | - |
| `allowProtoPropertiesByDefault` | 4.7.0 | `false` | Propiedades del prototipo. `__proto__` sigue prohibido |
| `allowProtoMethodsByDefault` | 4.7.0 | `false` | Métodos del prototipo. `constructor` y los `__define/lookupGetter/Setter__` siguen prohibidos salvo allowlist |
| `allowedProtoProperties` / `allowedProtoMethods` | 4.6.0 | — | Allowlists por clave que anulan lo anterior |
| <mark style="background: #FF5582A6;">`allowCallsToHelperMissing`</mark> | 4.3.0 | `false` | La doc lo llama **inseguro**: *"allows template authors to fabricate templates for Remote Code Execution"* |

Y el aviso general de esa página: *"Allowing prototype properties may allow template authors to execute arbitrary code on the machine where Handlebars is running."*

## Las tres CVE de 2026 (parcheadas en 4.7.10)

| CVE / GHSA | Qué es | Severidad | Afectadas |
| - | - | - | - |
| `CVE-2026-106445` · [GHSA-p8wg-vrv2-v86f](https://github.com/advisories/GHSA-p8wg-vrv2-v86f) | Bypass de la comprobación de propiedad propia; llega a `Function` vía `constructor`. **Requiere `allowProtoMethodsByDefault: true`** | CVSS v4 **9.2** | `>= 3.0.0, <= 4.7.9` |
| `CVE-2026-106446` · [GHSA-8r5x-fm3f-whwj](https://github.com/advisories/GHSA-8r5x-fm3f-whwj) | Confusión de tipos del AST en `compile` — la plantilla llega como **objeto**. Bypass de `CVE-2026-33937` | CVSS v3.1 **9.8** | `>= 4.0.0, <= 4.7.9` |
| `CVE-2026-106444` · [GHSA-xw65-4hp5-5hc7](https://github.com/advisories/GHSA-xw65-4hp5-5hc7) | Breakout de `</script>` al incrustar plantillas precompiladas en línea → XSS, no RCE | CVSS v3.1 **4.7** | `<= 4.7.9` |

El segundo es el que se escapa a una revisión centrada en cadenas:

```javascript
// VULNERABLE: la plantilla llega como OBJETO, no como cadena
const ast = JSON.parse(await db.get('plantilla'));
Handlebars.compile(ast);
```

> [!warning]+ El matiz que cambia dónde buscar
> El advisory dice: *"Applications that only ever pass template **strings** are not affected."* <mark style="background: #8000E1A6;">Si `compile()` siempre recibe un `string`, ese vector no aplica</mark> — lo que hay que auditar es **de dónde sale el argumento**, no qué contiene. Un `JSON.parse`, una fila de base de datos o una respuesta de API convierten esto en un bug de deserialización disfrazado de SSTI.

# Nunjucks: una función, un bug

```javascript
// VULNERABLE: renderString con contenido del usuario
nunjucks.renderString(req.body.plantilla, datos);

// Seguro: render carga una plantilla de disco
nunjucks.render('perfil.njk', datos);
```

<mark style="background: #FF5582A6;">`renderString` es literalmente la señal</mark> — la documentación la define como *"Same as `render`, but renders a raw string instead of loading a template"* y repite bajo ella el aviso de no permitir plantillas de usuario. Si aparece con algo que venga de la petición, de la base de datos o de un fichero subido, tienes el hallazgo.

Un detalle que evita perder tiempo: **el autoescape está activo por defecto** (*"By default, nunjucks will escape all output"*), así que el XSS trivial no suele estar. Lo que no hay es sandbox de **ejecución**.

# Pug: el `-` que no deja rastro

El riesgo no está en la llamada sino en **cómo interpola la plantilla**:

```pug
p Seguro: #{usuario.nombre}
p Riesgo de XSS: !{usuario.bio}
- var cmd = require('child_process').execSync('id')
p= usuario.nombre
p!= usuario.bio
```

Línea por línea: `#{}` escapa · `!{}` no escapa (*"can be mighty risky if that content comes fresh from your users"*) · `-` es código **no bufferizado** (*"It does not directly add anything to the output"*) · `=` escapa (*"For security, buffered code is first HTML escaped"*) · `!=` no escapa (*"unsafe for user input"*).

> [!warning]+ El `-` es el que importa, y es invisible en la salida
> De las cinco líneas, solo la tercera ejecuta código arbitrario, y <mark style="background: #FFB86CA6;">es la única que no cambia nada de lo que se pinta</mark>. Eso lo hace ideal para una *reverse shell* o una petición OOB sin romper el render —y difícil de detectar revisando el resultado en vez de la plantilla—. Si auditas una plantilla Pug editable por el usuario, el `-` al principio de línea es la primera búsqueda, antes que cualquier `!{}`.

> [!tip]+ Cómo se reporta cada uno
> - **Handlebars** → cita la CVE y la versión. Bug reconocido con parche; el triaje lo acepta directamente.
> - **EJS** → **no** cites la clase. Demuestra el impacto en la aplicación: endpoint, parámetro, ejecución. Si la versión es `< 3.1.7`, ahí sí cita `CVE-2022-29078` con la ruta completa.
> - **Nunjucks** y **Pug** → el hallazgo es que la aplicación pasa entrada de usuario a una función que su documentación declara insegura. <mark style="background: #ADCCFFA6;">Cita esa frase en el reporte</mark>: convierte tu afirmación en la del propio proyecto, que es mucho más difícil de discutir.

## Fuentes

- [GHSA-phwq-j96m-2c2q](https://github.com/advisories/GHSA-phwq-j96m-2c2q) — `CVE-2022-29078`: descripción verbatim, rangos, CVSS 9.8 y CWE-74. **La ficha de NVD no se pudo leer** (la página se renderiza por JS), así que los valores vienen del advisory de GitHub
- [mde/ejs#735](https://github.com/mde/ejs/issues/735) — los parámetros `client` y `escapeFunction` del camino posterior, cerrado sin parche
- [Handlebars — Runtime options](https://handlebarsjs.com/api-reference/runtime-options.html) — las cuatro opciones con sus valores por defecto y versiones de introducción, y las dos citas sobre RCE
- [GHSA-p8wg-vrv2-v86f](https://github.com/advisories/GHSA-p8wg-vrv2-v86f) · [GHSA-8r5x-fm3f-whwj](https://github.com/advisories/GHSA-8r5x-fm3f-whwj) · [GHSA-xw65-4hp5-5hc7](https://github.com/advisories/GHSA-xw65-4hp5-5hc7) — las tres CVE de 2026 y la nota de que las plantillas como cadena no están afectadas
- [Nunjucks API](https://mozilla.github.io/nunjucks/api.html) — el comportamiento de `renderString` y del autoescape
- [ejs.co](https://ejs.co/) y [mde/ejs — Tags](https://github.com/mde/ejs#tags) — la lista completa de etiquetas verbatim
- [Pug — interpolation](https://pugjs.org/language/interpolation.html) y [code](https://pugjs.org/language/code.html) — las cinco sintaxis con sus advertencias
- Consultado todo el 2026-12-21
