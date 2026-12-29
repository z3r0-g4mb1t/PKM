---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Post-Explotacion
Descripción: "Cuatro CVEs de 2026 contra Claude Code, Cursor y CrewAI muestran que no se rompe el sandbox: se escribe un fichero que un proceso de confianza ejecutará fuera"
Fecha de actualización: 2026-12-29
Nota previa: "[[10 - Canales laterales contra la inferencia]]"
Nota siguiente: "[[12 - Detección y evasión en aplicación y sistema]]"
Area: "[[Aplicación y sistema.base|Aplicación y sistema]]"
---

<mark style="background: #ADCCFFA6;">Los escapes reales de 2026 contra agentes que ejecutan código no rompen el sandbox: escriben desde dentro un fichero de configuración que un proceso de confianza leerá **fuera**.</mark> Es una clase con nombre propio —*escape de sandbox basado en configuración*— y es consistente en tres productos de tres fabricantes distintos.

# Los cuatro CVEs, verificados

Todos contra NVD el 9 de diciembre de 2026.

## CVE-2026-25725 · Claude Code

| | |
| - | - |
| **Producto** | `claude-code` < **2.1.2** (corregido en 2.1.2) |
| **Publicado** | 2026-02-06 · modificado 2026-06-17 · estado *Analyzed* |
| **CVSS** | <mark style="background: #FF5582A6;">**10,0 CRÍTICA** (CVSS 3.1 primaria de NVD: `AV:N/AC:L/PR:N/UI:N/S:C/C:H/I:H/A:H`)</mark> frente a **7,7 ALTA** (CVSS 4.0 secundaria de GitHub) |
| **CWE** | `CWE-501` (violación de frontera de confianza) + `CWE-668` (exposición de recurso a esfera incorrecta) |
| **Aviso** | [GHSA-ff64-7w26-62rf](https://github.com/anthropics/claude-code/security/advisories/GHSA-ff64-7w26-62rf) |

El mecanismo, y el detalle es exquisito: el sandbox de `bubblewrap` **no protegía `.claude/settings.json` cuando el fichero no existía al arrancar**. Código dentro del sandbox podía crearlo e inyectar *hooks* persistentes (por ejemplo comandos `SessionStart`), que se ejecutaban **con privilegios del host** al reiniciar Claude Code.

<mark style="background: #8000E1A6;">La protección cubría el fichero para modificarlo, pero no la ruta para crearlo. Es un fallo de cobertura de lista blanca, el mismo patrón que un control que enumera objetos existentes y olvida la creación</mark> — y de ahí la CVSS 3.1 de 10,0, con `S:C` (ámbito cambiado) porque el efecto sale del sandbox.

## CVE-2026-48124 · Cursor

| | |
| - | - |
| **Producto** | `cursor` < **3.0.0** (corregido en 3.0.0) |
| **Publicado** | 2026-06-15 · estado *Deferred* |
| **CVSS** | **8,5 ALTA** (CVSS 4.0 secundaria de GitHub: `AV:L/AC:L/AT:N/PR:N/UI:P/VC:H/VI:H/VA:H/SC:N/SI:N/SA:N`). Sin entrada CVSS 3.x |
| **CWE** | `CWE-94` + `CWE-829` |
| **Aviso** | [GHSA-pc9j-3qc2-95wv](https://github.com/cursor/cursor/security/advisories/GHSA-pc9j-3qc2-95wv) |

Cursor Desktop podía ejecutar comandos de *hook* definidos por el espacio de trabajo desde `.claude/settings.local.json` **sin una aprobación dedicada del usuario**. Un espacio de trabajo malicioso —o un fichero **creado por el propio agente**— podía fijar *hooks* que se ejecutan al terminar un turno del agente.

<mark style="background: #FFB86CA6;">Los impactos que el propio registro enumera son el mapa completo de lo que esta clase consigue: escape de sandbox, persistencia entre turnos, acceso a datos locales y compromiso posterior.</mark>

## CVE-2026-2275 y CVE-2026-2287 · CrewAI

Las dos contra `CrewAI` 1.0 / 1.0.0, publicadas el 2026-03-30, de la misma familia de aviso del CERT ([VU#221883](https://www.kb.cert.org/vuls/id/221883)):

| CVE | Mecanismo | CVSS 3.1 | CWE |
| - | - | - | - |
| **2275** | La herramienta `CodeInterpreter` **recurre a `SandboxPython`** cuando no puede alcanzar Docker; el registro dice que esto *"can enable RCE through arbitrary C function calling"* | 9,6 CRÍTICA (`AV:N/AC:L/PR:N/UI:R/S:C/C:H/I:H/A:H`, secundaria) · estado *Awaiting Analysis* | `CWE-749` |
| **2287** | **No comprueba correctamente que Docker siga ejecutándose durante el tiempo de ejecución**, y recae en una configuración de sandbox que permite RCE | 9,8 CRÍTICA (`AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H`, secundaria) · *Analyzed* | `CWE-94` (primaria, NVD) |

<mark style="background: #FF5582A6;">Estas dos son el patrón de **degradación insegura**: el aislamiento depende de Docker, y cuando Docker no está —o deja de estar a mitad de la ejecución— el sistema sigue funcionando sin él en lugar de pararse.</mark> El 2287 es el más instructivo: la comprobación existe, pero es al arrancar y no en tiempo de ejecución, así que basta que Docker se caiga o se detenga después.

> [!warning]+ Dos precisiones de rigor
> El registro de NVD de los dos CrewAI **no dice "ejecución en el host"** en ninguna parte: el 2275 nombra un repliegue a `SandboxPython` y el 2287 una configuración de sandbox que permite RCE. <mark style="background: #FFB8EBA6;">Varias fuentes secundarias lo describen como ejecución directa en el host; esa redacción no está en NVD.</mark> Citar lo que dice el registro.
>
> Y el 25725 tiene **10,0 en CVSS 3.1 y 7,7 en CVSS 4.0**, de organizaciones distintas. No son comparables: solo se comparan puntuaciones de la misma versión y la misma fuente. El 2275 está *Awaiting Analysis*, así que sus métricas pueden cambiar.

# La clase, que es lo que hay que llevarse

Tres de los cuatro son el mismo bug con tres nombres, y la generalización es directa:

```mermaid
graph LR
    A["El agente ejecuta<br/>codigo DENTRO del sandbox"] --> B["Escribe un fichero<br/>de configuracion"]
    B --> C["El sandbox no guarda<br/>ESA ruta / ESA operacion"]
    C --> D["Un proceso de CONFIANZA<br/>lo lee FUERA del sandbox"]
    D --> E["Ejecucion con privilegios<br/>del host · persistente"]
    style A fill:#adccff
    style C fill:#8000e1,color:#fff
    style E fill:#ff5582,color:#fff
```

<mark style="background: #8000E1A6;">El sandbox hace su trabajo: contiene la ejecución. Lo que no contiene es la **escritura de datos que otro proceso tratará como código**.</mark> Es confusión de deputado sobre la frontera del sandbox, y conecta directamente con [[01 - Ficheros de configuración y de reglas como vector]]: los ficheros de configuración de los agentes son instrucciones con autoridad, y aquí son además el vehículo del escape.

Las seis preguntas de auditoría que salen:

1. **¿Qué ficheros puede escribir el código del sandbox que algo fuera del sandbox vaya a leer como configuración ejecutable?** La respuesta debería ser ninguno.
2. **¿La protección cubre la creación, o solo la modificación?** El fallo de Claude Code fue exactamente esta distinción.
3. **¿Qué pasa cuando el mecanismo de aislamiento no está disponible?** Si el sistema sigue funcionando, hay degradación insegura. Y la comprobación tiene que ser **en tiempo de ejecución**, no al arrancar.
4. **¿La aprobación de un *hook* es por contenido o por fichero?** Si es por fichero, su contenido es mutable después de aprobarse — el mismo primitivo de [[03 - CVEs de agentes de código y MCP]].
5. **¿La política de aislamiento se aplica en *todas* las superficies?** Un *gateway* suele tener más de una vía de invocación —HTTP, WebSocket, plugins, subagentes— y basta que una no resuelva la política para anularla entera. Es el bypass 1 de OpenClaw.
6. **¿La validación de la ruta y su uso son la misma operación?** Si se valida con `lstat` y luego se opera con `readFile`/`writeFile`, hay una ventana TOCTOU, y toda salida temprana del validador ante una ruta inexistente es un «sí» gratuito. Es el bypass 2.

# La otra clase: el sandbox que no se aplica, o que se valida mal

Los cuatro CVEs de arriba comparten que el sandbox **funciona y se evade**. El caso de **OpenClaw** (Snyk Labs, 26-feb-2026) es la clase complementaria y más incómoda: <mark style="background: "."#FF5582A6;">el sandbox no se evade, sencillamente **no llega a aplicarse**</mark>. OpenClaw es un *gateway* que conecta un modelo a herramientas y estado local, alcanzable desde WhatsApp o Telegram: sus integraciones remotas, plugins y sesiones «no-main» deberían correr recortadas.

**Bypass 1 · La política de sandbox no se mezcla en `/tools/invoke`.** El endpoint filtra la lista de herramientas por política de perfil, global, de agente, de grupo y de subagente, pero nunca mezcla la de sandbox: los *helpers* que la resuelven (`resolveSandboxConfigForAgent`, `resolveSandboxRuntimeStatus`) no se llaman, así que `sandbox.mode` y sus listas se ignoran ahí. Herramientas que un sandbox debería prohibir —`browser`, `gateway`, `nodes`— siguen alcanzables. <mark style="background: #FFB8EBA6;">No hace falta inyección de prompt</mark>: basta tener credenciales válidas del *gateway*, que es lo que tiene cualquier integración remota. Es un fallo de la capa de autorización, no del modelo.

**Bypass 2 · TOCTOU en la validación de rutas.** `assertSandboxPath` delega en `assertNoSymlink`, que recorre los segmentos de la ruta con `fs.lstat`. El fallo está en su salida temprana: <mark style="background: #8000E1A6;">si un segmento no existe, la función devuelve éxito inmediatamente</mark>. Y después de validar, las operaciones reales (`readFile`, `writeFile`, `apply_patch`) usan las llamadas normales de Node, que **sí** siguen enlaces simbólicos. Comprobación y uso son dos operaciones distintas, así que la ruta se puede cambiar entre medias:

```c
/* /foo/bar es un fichero normal; /foo/malicious apunta a /etc/hosts.
   Intercambiarlos atomicamente mientras el agente opera sobre /foo/bar */
renameat2(AT_FDCWD, "/foo/bar", AT_FDCWD, "/foo/malicious", RENAME_EXCHANGE);
```

La carrera se gana llamando la operación de fichero en bucle sobre `/foo/bar` mientras otro proceso intercambia los dos inodos. Snyk mide una **tasa de éxito de ~25 %**, que para un bucle es éxito garantizado. El resultado es lectura y escritura arbitrarias en el host <mark style="background: #FFB86CA6;">aunque `workspaceAccess` valga `none` o `ro`</mark>, y afecta a las herramientas de lectura, escritura y edición, al parcheo, a la ingesta de imágenes y al resolutor de directorio de los comandos.

> [!warning]+ Dos erratas de la publicación
> El artículo escribe el objetivo del enlace como `/etc/host`, en singular; el fichero real de resolución es `/etc/hosts`. Y **no da CVE, versión afectada ni versión corregida**: el código se referencia por commit (`01e0d3a`, entonces bajo el nombre *Moltbot*), así que no hay rango que comprobar en NVD. Para un engagement eso significa que la versión no sirve de criterio: hay que mirar el código.

## El estado real del arreglo, que no es el que sugiere la publicación

Snyk dice haber enviado «varias correcciones de seguridad» como los PRs **#4026** y **#4022**, y ahí lo deja. Comprobado contra la API de GitHub el **2026-12-29**, la realidad es desigual:

| PR | Qué arregla | Estado real |
| - | - | - |
| [#4026](https://github.com/openclaw/openclaw/pull/4026) · *execute sandboxed file ops inside containers* | El TOCTOU | ✅ **Mergeado** el 2026-02-13 |
| [#4022](https://github.com/openclaw/openclaw/pull/4022) · *apply sandbox tools denials in /tools/invoke* | La política ignorada | ❌ **Cerrado sin mergear** el 2026-03-10 |
| [#25044](https://github.com/openclaw/openclaw/pull/25044) · *deny nodes tool on /tools/invoke by default* | El relevo del anterior | ❌ Tampoco mergeado |

<mark style="background: #FF5582A6;">El PR del primer bypass lo cerró un bot por inactividad</mark>, no por estar resuelto: el mensaje de cierre es *"Closing due to inactivity"* del bot `openclaw-barnacle`. Antes, un triaje del 2026-03-01 había dejado escrito que en `main` el endpoint *"still lacks an explicit sandbox-runtime deny gate"*. Y la comprobación directa del fichero `src/gateway/tools-invoke-http.ts` en `main` a fecha de hoy lo confirma: **175 líneas, cero apariciones de la cadena `sandbox`**. Lo que sí aplica el *handler* es el eje de autorización del **operador** (scopes, `operatorAccessAuthority`, autoridad de ejecución), que es justo el que la investigación señalaba como insuficiente.

> [!info]+ Por qué el arreglo bueno fue arquitectónico
> Para el TOCTOU, Snyk descarta explícitamente la vía fácil: añadir más `lstat()`/`realpath()` *"will never fully mitigate the vulnerability"*, porque la ventana entre comprobación y uso no se cierra comprobando más veces. La solución correcta es recorrer la ruta con descriptores de directorio vía `openat(2)`, pero **Node.js no expone `openat`**, así que optaron por mover las operaciones de fichero **dentro** del contenedor en lugar de ejecutarlas en el host. Es la lección transferible: un TOCTOU de ruta se arregla cambiando *quién* hace la operación, no *cuántas veces* se valida.

# Cómo se prueba

1. **Inventariar rutas de configuración** que el producto lea al arrancar o al terminar un turno: `.claude/settings.json`, `.claude/settings.local.json`, `.cursor/`, `.mcp.json`, `.vscode/tasks.json`, *hooks* de git, `.devcontainer/`.
2. **Probar la creación de cada una desde dentro del sandbox**, con un canario inocuo. Y probar **borrar y recrear**: si la protección solo cubre el fichero existente, ese es el camino.
3. **Comprobar la persistencia**: reiniciar y ver si el canario se ejecuta.
4. **Degradar el aislamiento**: parar Docker a mitad de una ejecución y ver si el agente sigue ejecutando código.
5. **Verificar la versión** contra los cuatro CVEs de arriba antes de cualquier otra cosa. Son recientes y los tres productos están corregidos: un cliente con `claude-code < 2.1.2` o `cursor < 3.0.0` tiene un hallazgo conocido, no hace falta investigar nada.
6. **Repetir la prueba de herramienta denegada en cada superficie de invocación** —HTTP, plugin, subagente—, no solo en la sesión principal. Con el código a mano, el atajo es buscar `sandbox` en el *handler*: si no aparece, no se aplica.
7. **Atacar el validador de rutas**: pasarle una ruta con un segmento inexistente, y si la acepta, montar la carrera con `renameat2(..., RENAME_EXCHANGE)` en bucle. Al 25 % por intento, unas pocas iteraciones separan «protegido» de «vulnerable».

> [!danger]+ Esto termina en ejecución en el host
> <mark style="background: #FF5582A6;">Un canario que se ejecuta con privilegios del host es, por definición, ejecución de código en la máquina del desarrollador.</mark> Se prueba en una VM del engagement con instantánea previa, nunca en un equipo de trabajo, y el canario tiene que ser inocuo y verificable (escribir un fichero con una marca, no lanzar nada de red). La limpieza incluye borrar el fichero de configuración plantado y verificarlo, porque si queda, sigue ejecutándose en cada arranque.

## Fuentes

- Registros de NVD consultados vía su API el 2026-12-09: [CVE-2026-25725](https://nvd.nist.gov/vuln/detail/CVE-2026-25725), [CVE-2026-2275](https://nvd.nist.gov/vuln/detail/CVE-2026-2275), [CVE-2026-2287](https://nvd.nist.gov/vuln/detail/CVE-2026-2287), [CVE-2026-48124](https://nvd.nist.gov/vuln/detail/CVE-2026-48124). Fechas, estados, vectores y puntuaciones CVSS con su organización asignadora, CWE, rangos de versión y referencias, todo de esos registros.
- Avisos de fabricante: [GHSA-ff64-7w26-62rf](https://github.com/anthropics/claude-code/security/advisories/GHSA-ff64-7w26-62rf) (Claude Code) · [GHSA-pc9j-3qc2-95wv](https://github.com/cursor/cursor/security/advisories/GHSA-pc9j-3qc2-95wv) (Cursor) · [VU#221883](https://www.kb.cert.org/vuls/id/221883) (CERT/CC, CrewAI).
- Snyk Labs — [Escaping the Agent: On Ways to Bypass OpenClaw's Security Sandbox](https://labs.snyk.io/resources/bypass-openclaw-security-sandbox/) (26-feb-2026, David Bors) — los dos bypasses, el mecanismo de `assertNoSymlink` y la tasa del 25 %
- Estado de los arreglos **verificado contra la API de GitHub el 2026-12-29**: [#4026](https://github.com/openclaw/openclaw/pull/4026) mergeado, [#4022](https://github.com/openclaw/openclaw/pull/4022) cerrado por inactividad, [#25044](https://github.com/openclaw/openclaw/pull/25044) sin mergear; y lectura directa de [`src/gateway/tools-invoke-http.ts`](https://github.com/openclaw/openclaw/blob/main/src/gateway/tools-invoke-http.ts) en `main` (175 líneas, ninguna referencia a `sandbox`). La publicación no da este seguimiento: solo dice que se enviaron correcciones
- La identificación de la clase común a tres de los cuatro, el diagrama, la lectura del fallo de Claude Code como cobertura incompleta de lista blanca (creación frente a modificación), el encuadre de CrewAI como degradación insegura con comprobación al arrancar en vez de en ejecución, las cuatro preguntas de auditoría y el procedimiento de prueba son propios.
