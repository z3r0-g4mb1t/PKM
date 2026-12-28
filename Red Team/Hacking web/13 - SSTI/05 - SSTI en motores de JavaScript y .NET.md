---
tags:
  - Web/Red-Team
  - Pentesting/Enumeracion
  - Server-Side/SSTI
Descripción: "Identificar Handlebars, EJS, Nunjucks, Pug y Razor, y la pregunta previa a todo - si el proyecto considera la ejecución desde plantilla un bug o una feature"
Fecha de actualización: 2026-12-27
Nota previa: "[[04 - Evasión de filtros y sandbox en SSTI]]"
Nota siguiente: "[[06 - Explotación de SSTI en motores de Node]]"
Area: "[[SSTI.base|SSTI]]"
---

Las notas 02 y 03 cubren Jinja2 y Twig, que son los motores con los que se enseña SSTI. <mark style="background: #FFB8EBA6;">En bug bounty moderno el objetivo medio corre Node</mark>, y ahí los motores son otros: Handlebars, EJS, Nunjucks, Pug. La diferencia entre ellos no es sintáctica — es **qué considera cada proyecto que es un fallo**.

# La pregunta que decide si cobras

Antes de escribir el reporte: <mark style="background: #FF5582A6;">¿el mantenedor del motor considera esto una vulnerabilidad?</mark> Si la respuesta es no, el hallazgo no es "SSTI en la librería X" —te lo cerrarán citando su propia documentación—, sino "la aplicación pasa entrada del usuario a una función documentada como peligrosa", y hay que demostrar el impacto en **esa aplicación**.

| Motor | Postura del proyecto | Qué reportas |
| - | - | - |
| **Handlebars** | <mark style="background: #ADCCFFA6;">Es un **bug**</mark>. Documenta límites de seguridad y emite CVE cuando se rompen | La CVE y la versión. El triaje lo acepta directo |
| **Nunjucks** | Riesgo **documentado**. Avisa de que no hay sandbox, sin tratarlo como defecto propio | Que la app llama a una función que su doc declara insegura |
| **Pug** | **Feature**. El JS inline en plantillas es por diseño | Igual: el fallo es de la app, no del motor |
| **EJS** | **Feature**, y el mantenedor lo dice con todas las letras | El endpoint, el parámetro y la ejecución. **Nunca** la clase |

Las tres citas que sostienen esa tabla:

> Handlebars: *"Do not rely on Handlebars alone as a security sandbox."* y *"Compiling a user-provided or otherwise untrusted AST is inherently unsafe and must never be done."*
>
> Nunjucks: *"nunjucks does not sandbox execution so **it is not safe to run user-defined templates or inject user-defined content into template definitions**. On the server, you can expose attack vectors for accessing sensitive data and remote code execution."*
>
> Pug: *"Pug allows you to write inline JavaScript code in your templates."* — su única advertencia documentada es de XSS, no de RCE.
>
> EJS: *"Never, never give users direct access to the EJS `render` function. EJS is effectively a JS runtime. Its entire purpose is to execute arbitrary strings of JS."*

<mark style="background: #8000E1A6;">Esa última frase, de [mde/ejs#735](https://github.com/mde/ejs/issues/735), viene acompañada de la declaración de que los reportes basados en `res.render('index', req.query)` **no deberían enviarse como vulnerabilidades**.</mark> Saberlo antes ahorra una tarde.

# Cómo se distinguen desde fuera

El árbol de `{{7*7}}` de la [[01 - Identificación de SSTI|nota de identificación]] no separa estos motores: dos no usan esa sintaxis, y otro la usa **sin evaluar expresiones**.

| Motor | Delimitador | Ante `{{7*7}}` |
| - | - | - |
| **Nunjucks** | `{{ }}` | **Evalúa a `49`** — indistinguible de Jinja2 con esa sonda |
| **Handlebars** | `{{ }}` | <mark style="background: #ADCCFFA6;">**No** tiene sintaxis de operadores</mark>, así que `7*7` no es una expresión válida |
| **EJS** | `<%= %>` | No reacciona; el delimitador es otro |
| **Pug** | `#{ }` | No reacciona con llaves dobles |

La batería completa, para lanzarla de una vez en el mismo campo y comparar qué sobrevive:

```text
{{7*7}}          → 49 en Nunjucks · sin efecto en Handlebars (no hay operadores)
{{this}}         → objeto de contexto en Handlebars; error o vacío en Nunjucks
<%= 7*7 %>       → 49 en EJS
#{7*7}           → 49 en Pug
@(7*7)           → 49 en Razor (.NET)
```

<mark style="background: #FFB8EBA6;">La segunda fila es la discriminación clave</mark>: si el delimitador `{{ }}` se procesa —desaparece de la salida, o produce un error de plantilla— pero `{{7*7}}` **no** devuelve `49`, Handlebars es el candidato principal. Y eso cambia el ataque entero: no buscas un payload de plantilla, buscas una opción de configuración.

Lo que sostiene esa fila, con precisión: la gramática documentada de Handlebars solo admite **rutas, llamadas a helpers, subexpresiones entre paréntesis y literales** —*"numbers, strings, `true`, `false`, `null` and `undefined`"`*—, y la documentación lista explícitamente el `*` entre los caracteres que un identificador **no puede contener**. No hay sintaxis de operadores en ningún punto.

> [!warning]+ Lo que la documentación de Handlebars **no** dice
> Es tentador describir Handlebars como *logic-less* —se repite por todas partes—, pero <mark style="background: #FFB8EBA6;">su página principal no usa ese término</mark>: se describe como *"Minimal templating on steroids"*. Y en ninguna parte afirma explícitamente "no evalúa aritmética". La conclusión se deriva de la gramática, no de una frase. Verificado el 2026-12-22.

> [!important]+ Confirma el motor antes de elegir el camino
> Las tablas y la batería de sondas de arriba describen el comportamiento que **se deriva del diseño documentado** de cada motor; no son mediciones propias contra cada versión. <mark style="background: #FF5582A6;">Confírmalo en el objetivo</mark> con un error de plantilla, una cabecera `X-Powered-By`, o el `package.json` / el bundle del front ([[29 - Recon de JavaScript]]).
>
> Equivocarse de motor cuesta aquí más que entre Jinja2 y Twig, porque las vías no se parecen en nada: **payload de plantilla** en Nunjucks y Pug, **configuración** en Handlebars, y **parameter pollution** en EJS. Las tres, en [[06 - Explotación de SSTI en motores de Node|la nota siguiente]].

# Razor (.NET)

Microsoft documenta `@{ }` para bloques de código, `@(…)` para expresiones explícitas y `@Expr` para implícitas, y que *"C# expressions that evaluate to a string are HTML encoded"*. El único aviso de seguridad de esa página es de XSS: *"Using `HtmlHelper.Raw` on unsanitized user input is a security risk."*

<mark style="background: #FFB8EBA6;">Lo que **no** encontré documentado</mark>: ninguna postura de Microsoft sobre compilar plantillas Razor a partir de cadenas no confiables, que es el escenario de SSTI real (bibliotecas de renderizado en runtime del estilo de RazorLight). Si te lo encuentras, el análisis se hace contra la documentación de **esa** biblioteca, no contra la de Razor — y conviene decirlo así en el reporte en vez de citar a Microsoft para algo que Microsoft no afirma.

## Fuentes

- [Handlebars — Security guide](https://handlebarsjs.com/guide/security.html) — las dos citas de sandbox y AST
- [Nunjucks API](https://mozilla.github.io/nunjucks/api.html) — el aviso verbatim sobre plantillas definidas por el usuario
- [Pug — code](https://pugjs.org/language/code.html) — que el JS inline es una característica documentada
- [mde/ejs#735](https://github.com/mde/ejs/issues/735) — la cita del mantenedor y su postura sobre los reportes con `req.query`
- [Microsoft — Razor syntax](https://learn.microsoft.com/en-us/aspnet/core/mvc/views/razor) — la sintaxis y el único aviso (`HtmlHelper.Raw`); verificado que **no** cubre la compilación de plantillas no confiables
- Consultado el 2026-12-21
