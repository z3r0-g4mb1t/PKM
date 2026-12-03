---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
Descripción: "Node/Express (prototype pollution, template RCE), Laravel (APP_KEY a RCE) y .NET (overposting, ViewState): los sinks propios de los tres stacks restantes"
Fecha de actualización: 2026-12-03
Nota previa: "[[05 - Internals de framework II - Django, Flask y Rails]]"
Nota siguiente: "[[07 - Del sink al exploit - caso práctico end-to-end]]"
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---
---

Cierro el recorrido de internals con los tres stacks restantes. Cada uno tiene una "llave maestra" o un sink característico que un senior busca de primero: en Node la **prototype pollution**, en Laravel el **`APP_KEY`**, en .NET el **model binding** y el **ViewState**.

# Node / Express

- **Prototype pollution** — el sink estrella de JS. Funciones de *merge* recursivo (`_.merge`, `_.defaultsDeep`, `Object.assign` profundo, `extend`) que copian claves `__proto__`/`constructor.prototype` desde JSON de usuario contaminan el prototipo global. El resultado es un *gadget* que, según la app, da bypass de auth, [[01 - Prototype Pollution server-side|RCE]] (vía `child_process` options, template engines) o DoS. Grep: `merge`, `extend`, `Object.assign` sobre `req.body`. Sub-tema propio en [[Prototype Pollution.base|27]].
- **Inyección de comandos**: `child_process.exec(userInput)` (pasa por `sh`), `spawn(cmd, {shell:true})`.
- **Template RCE**: `ejs`, `pug`, `handlebars` renderizando entrada → RCE (ejs con `outputFunctionName`, pug con interpolación).
- **NoSQLi**: operadores en el body (`{"$gt":""}`, `{"$where":"..."}`) si el query no castea tipos → [[NoSQL Injection.base|NoSQLi]].
- **Path traversal**: `res.sendFile`/`express.static` con ruta de usuario sin `path.resolve` + comprobación de prefijo.
- **`eval`/`Function`/`vm`** con entrada; `require(userInput)`.

# Laravel (PHP)

- **`APP_KEY` = RCE** — la clave que cifra las cookies y firma la sesión. Si se filtra (repo público, `.env` expuesto, [[03 - PHP wrappers I - php filter y disclosure de código|disclosure]]), puedes **forjar** la cookie `laravel_session`/`X-XSRF-TOKEN`; y como Laravel **deserializa** el valor descifrado, una cookie forjada es <mark style="background: #FFB86CA6;">deserialización PHP → RCE</mark> (la base de **CVE-2018-15133**). Buscar `APP_KEY` es prioridad uno en una app Laravel.
- **Mass assignment**: `$fillable`/`$guarded`; `$guarded = []` o `::create($request->all())` → [[01 - Parameter tampering y mass assignment|overposting]].
- **Blade**: `{{ }}` escapa; `{!! $x !!}` **no** → XSS.
- **SQLi**: `DB::raw`, `whereRaw`, `orderByRaw` con interpolación.
- **Ignition debug RCE (CVE-2021-3129)**: con `APP_DEBUG=true` y la librería Ignition, un fallo de `file_get_contents`/`league/flysystem` daba RCE no autenticada — mira si `APP_DEBUG` está activo.

# .NET (ASP.NET / Core)

- **Overposting (mass assignment)** — el model binder enlaza el request a la entidad; sin `[Bind(Include=...)]`, atributos `[BindNever]` o un ViewModel/DTO, el atacante escribe propiedades no previstas (`IsAdmin`). Patrón idéntico al de [[04 - Internals de framework I - Spring (Java)|Spring]].
- **ViewState (Web Forms)** — campo `__VIEWSTATE` serializado con `LosFormatter`/`ObjectStateFormatter`. Si no está firmado/cifrado (o se filtra el `machineKey`), es <mark style="background: #FFB86CA6;">deserialización .NET → RCE</mark> con `ysoserial.net`. Cubierto a fondo en [[Deserialización avanzada.base|deserialización avanzada]].
- **`BinaryFormatter`/`LosFormatter`/`NetDataContractSerializer`** sobre entrada → deser RCE. `BinaryFormatter` está retirado desde .NET 9, pero sobrevive en código legado.
- **Razor**: `@Html.Raw(userInput)` → XSS.
- **SQLi**: `SqlCommand` con concatenación (lo seguro es `SqlParameter`); EF `FromSqlRaw`/`ExecuteSqlRaw` con interpolación.
- **Path/SSRF/Process**: `Path.Combine` con entrada, `HttpClient` con URL de usuario, `Process.Start`.

# El cierre: cada framework, una pregunta de oro

<mark style="background: #8000E1A6;">Node → "¿hay un merge recursivo sobre `req.body`?"; Laravel → "¿dónde está el `APP_KEY` y está `APP_DEBUG` activo?"; .NET → "¿se enlaza a entidades sin allowlist y hay ViewState/BinaryFormatter?"</mark>. Tres preguntas que, respondidas, te sitúan en la superficie crítica de cada stack en minutos. Con ellas se llega al [[07 - Del sink al exploit - caso práctico end-to-end|caso práctico]].

> [!warning]+ El secreto filtrado es un multiplicador universal
> En Laravel (`APP_KEY`), Django/Flask/Rails ([[05 - Internals de framework II - Django, Flask y Rails|nota 05]], `SECRET_KEY`/`secret_key_base`) y .NET (`machineKey`), el mismo patrón se repite: una clave que firma/cifra material de confianza, cuya fuga escala a suplantación y a RCE por deserialización. En toda auditoría whitebox, **localizar y evaluar la gestión de secretos es trabajo de primera hora**.

> [!info]+ Fuentes
> - [PortSwigger — Prototype pollution](https://portswigger.net/web-security/prototype-pollution) · [Laravel CVE-2018-15133 (APP_KEY → deser)](https://www.ambionics.io/blog/laravel-decrypt-ssrf)
> - [Microsoft — Model binding / overposting](https://learn.microsoft.com/aspnet/core/mvc/models/model-binding) · [OWASP — Deserialization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Deserialization_Cheat_Sheet.html)
