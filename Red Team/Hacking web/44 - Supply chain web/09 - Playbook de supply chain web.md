---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Supply-Chain
  - Tipo/Playbook
Descripción: "El procedimiento para las cuatro superficies: qué consume la organización, quién puede poner algo ahí, y hasta dónde se llega sin tocar su infraestructura"
Fecha de actualización: 2027-01-02
Nota previa: "[[08 - El puesto del desarrollador - servidores locales de las extensiones]]"
Nota siguiente:
Area: "[[Supply chain web.base|Supply chain web]]"
---

Este playbook recorre las cuatro superficies del sub-tema —dependencias, pipeline, infraestructura y el puesto del desarrollador— con una particularidad que lo separa del resto del vault: <mark style="background: #ADCCFFA6;">casi todo el trabajo reportable se hace sin mandarle nada a la aplicación</mark>. Se audita YAML público, bundles publicados y respuestas de red. El paso que convierte el hallazgo en explotación es casi siempre el que está fuera de alcance.

> [!important]+ Las tres reglas de este procedimiento
> **1 · El componente no es vulnerable: la configuración de este cliente lo es.** npm resuelve un nombre no mapeado contra el registro público porque eso dicen sus docs. S3 acepta `response-content-type` porque es un parámetro de su API. `terraform plan` ejecuta `data "external"` porque esa es su función. <mark style="background: #FF5582A6;">Reportar «la librería X es vulnerable» te lo cierran con razón</mark>; el hallazgo es la línea concreta del `.npmrc`, del workflow o de la integración, demostrada sobre los activos del objetivo.
>
> **2 · Todo lo reportable se hace sin tocar su infraestructura.** Publicar un paquete con un nombre interno es colocar código ejecutable en un registro público. Abrir un PR ejecuta código en sus runners. Reclamar un namespace pone tu código en una ruta que consumidores reales descargan. Envenenar una caché de CDN afecta a usuarios que no son parte del test. El entregable defendible es **la evidencia de la configuración más el PoC replicado en infraestructura propia**.
>
> **3 · El reloj decide si la cadena vale.** El `GITHUB_TOKEN` caduca al terminar el run, así que la explotación se consuma *dentro* de la ventana del job: la acción privilegiada se hace desde el propio runner, no desde tu máquina con el token exfiltrado. Es el detalle que separa un PoC que funciona de uno que caduca.

```mermaid
flowchart TD
    A["¿Qué consume esta organización,<br/>de dónde, y quién puede<br/>poner algo ahí?"] --> B["Inventario desde fuera:<br/>bundle, YAML público, edge"]
    B --> C{"¿Qué superficie<br/>aparece?"}
    C -->|"Dependencias"| D["Listar deps sin scope<br/>→ 404 en el registro"]
    C -->|"Pipeline"| E["grep del YAML:<br/>disparador + checkout + sink"]
    C -->|"Infraestructura"| F["Fingerprint del edge<br/>→ vocabulario del proveedor"]
    C -->|"Puesto del dev"| G["Puertos en loopback<br/>+ estado de LNA"]
    D --> H{"¿El nombre<br/>estuvo registrado?"}
    H -->|"Nunca"| I["Dependency confusion"]
    H -->|"Sí, y quedó libre"| J["Repo jacking:<br/>301 → 404 del namespace"]
    E --> K{"¿El disparador<br/>da privilegios?"}
    K -->|"pull_request_target<br/>o workflow_run"| L["¿Hay checkout del head<br/>o artefacto no confiable?"]
    K -->|"pull_request"| M["Sin secretos:<br/>buscar escalada a workflow_run"]
    L --> N["Los cuatro patrones:<br/>pwn request, workflow_run,<br/>artefactos, uses: ./"]
    F --> O["Mandar parámetros y cabeceras<br/>que el edge interprete"]
    G --> P["Descubrimiento de puerto<br/>por canal alternativo"]
    I --> Q["Triaje: ¿se puede demostrar<br/>sin publicar nada?"]
    J --> Q
    N --> Q
    O --> Q
    P --> Q
    M --> Q
```

# Señales

| Señal literal | Qué significa | Acción |
| - | - | - |
| Una dependencia **sin scope** en el bundle o el `package.json` | Va al registro por defecto **siempre**, haya los mapeos que haya | Candidata de dependency confusion: comprobar si existe públicamente |
| `GET https://registry.npmjs.org/<nombre>` → `404` | El nombre está libre | Es el hallazgo. <mark style="background: #FF5582A6;">No lo registres</mark>: reporta el nombre y la evidencia de que lo consumen |
| `@org/paquete` **sin** línea `@org:registry=` en el `.npmrc` | El scope no mapeado va al registro por defecto | El scope señaliza, el **mapeo** es lo que protege |
| Un `.npmrc` publicado en el bundle o el repo | Te dice a qué registro resuelve cada cosa | Pasa más de lo que parece; buscarlo siempre |
| Lockfile con URLs del registro privado | <mark style="background: #FFB8EBA6;">Protege contra el vector</mark>, incluso tras cambiar de registro | Su ausencia, o un lockfile que apunta al público para algo con pinta de interno, es la señal |
| `--extra-index-url` a un índice privado en un Dockerfile o CI | pip consulta **todos** los índices sin prioridad y elige la versión más alta | `internal-utils 99.0.0` en PyPI gana a la `1.2.3` interna. La mitigación real es `--index-url` a un proxy, o hashes |
| `<mirrorOf>!repo1, *</mirrorOf>` **con espacio** | *"will not mirror anything"* según el propio Maven | Un espacio decide si la protección existe. Sin espacio, sí mirrorea todo menos `repo1` |
| NuGet con `packageSourceMapping` pero tooling antiguo | El tooling viejo *"will ignore the configuration"* | La protección depende de la versión del cliente, no del fichero |
| `GOPROXY` con fallback y `GONOSUMDB` amplio | El checksum protege el **contenido** de una versión, no la **identidad** de la ruta | Go falla ante ambigüedad en vez de elegir — lo contrario que pip |
| `${{ github.event.* }}` **dentro de un `run:`** | Inyección de comandos: la expresión se sustituye textualmente antes de ejecutar | El payload tiene la forma `a"; ls $GITHUB_WORKSPACE"` |
| `pull_request_target` en un workflow | <mark style="background: #FF5582A6;">`GITHUB_TOKEN` con read/write *"even when it is triggered from a public fork"*</mark> | Cita verbatim de la referencia de sintaxis: es el argumento central del reporte |
| `pull_request_target` + `ref: ${{ github.event.pull_request.head.sha }}` | **Pwn request**: código no confiable con privilegios | Faltan la tercera condición: un punto de ejecución después del checkout |
| `npm install`, `make`, `pip install -r`, `docker build` tras ese checkout | El punto de ejecución. `preinstall`/`postinstall` vienen del PR | No hace falta inyección en ninguna expresión |
| El punto de ejecución es un `docker build` del PR | Premio mayor: fallos de BuildKit permitían **escapar al host del runner** | Convierte robo de secretos en compromiso del runner |
| `workflow_run` con `repository: ${{ ...head_repository.full_name }}` | El workflow privilegiado se descarga el **repo del atacante** | Patrón adoptado para evitar el pwn request que lo reintroduce |
| `if:` con `head_repository.full_name == github.repository` | Guarda correcta | Su **ausencia** es el hallazgo; reconoce también las guardas por actor y por etiqueta |
| `>> $GITHUB_ENV` con un valor que viene de un artefacto | <mark style="background: #8000E1A6;">Un salto de línea en el valor crea una variable nueva</mark> | `LD_PRELOAD` **no** está en ninguna lista de bloqueo; solo lo están `NODE_OPTIONS` y los `GITHUB_*`/`RUNNER_*` |
| `download-artifact` **sin** `path:` | Los ficheros del artefacto pueden sobreescribir el directorio de trabajo | Hacen falta las dos defensas: `path:` y validar la forma |
| `uses: ./` tras un checkout no confiable | Ejecución directa del `action.yml` del PR | Ni inyección ni script de instalación: el atacante sustituye el `index.js` |
| Ausencia de bloque `permissions:` | Hereda el default del repo, que puede ser *permissive* | Los permisos efectivos salen impresos en el log del job: esa es la fuente |
| Acciones de terceros sin pin a SHA completo | Una etiqueta se mueve | `uses: actions/checkout@9bb5618…  # v4.1.2` |
| `data "external"` en un diff de `.tf` | <mark style="background: #FF5582A6;">Casi nunca es legítimo</mark>: HashiCorp la llama *escape hatch* | Su sola aparición es señal de detección de alta fidelidad |
| Un `provisioner "local-exec"` o `null_resource` nuevo | Mismo sink, otra sintaxis | La shell sale con el usuario que ejecutó `terraform init` |
| La plataforma comenta el `plan` en cada PR | **Plan especulativo**: ejecución antes de que nadie revise | *"All environment variables visible to the Terraform process are passed through to the child program"* → credenciales cloud del runner |
| `curl -sI https://github.com/<org>/<repo>` → `301` | El namespace se renombró | Extraer el nombre viejo y pedir `github.com/<ORG>` |
| `github.com/<org-vieja>` → `404` | <mark style="background: #FF5582A6;">El namespace está libre: repo jacking viable</mark> | 301 + 404 es la cadena completa de evidencia. No lo reclames |
| Los repos relevantes del namespace son **privados** | La retirada permanente de GitHub solo mira repositorios **públicos** | Mucha tracción no protege si no son públicos |
| Un paquete con millones de descargas pero <100 clones esa semana | El criterio de retirada mide **clones**, no descargas de artefacto | Toda la ventana que hace falta; la mayoría de gestores descargan, no clonan |
| Un workflow que usa una action renombrada falla con `repository not found` | Para actions **no hay 301** que explotar | El fallo es ruidoso: esa rama no existe |
| `GET /vendor.js?response-content-type=text/html` devuelve HTML | Un proxy firma el `GetObject` y deja pasar los parámetros del cliente | El bundle se renderiza. Y esos parámetros quedan **fuera de la clave de caché de Varnish** |
| Cualquier `?response-*` vuelve como cabecera | Wasabi: open redirect vía `response-refresh`, y override de `Content-Length` | Controlar la longitud declarada es **response smuggling** |
| `X-Envoy-Max-Retries` aceptado | Amplificación de reintentos: ~1.000 peticiones desde una | <mark style="background: #FF5582A6;">Demuéstralo con 2-3, no con mil</mark>: el valor alto es un DoS |
| `Pragma: akamai-x-get-extracted-values` devuelve `X-Akamai-Session-Info` | Variables internas, incluido un secreto de acceso | Encadena a EdgeWorkers, SSRF por concatenación y reescritura de nonce |
| `//@ sourceMappingURL` en vez de `//#` | Bundles antiguos | Grepear solo `//#` pierde estos |
| Cabecera `sourcemap`/`SourceMap`/`x-sourcemap` en la respuesta | <mark style="background: #8000E1A6;">Tiene **precedencia** sobre la anotación</mark> | Un mapa con cabecera y sin comentario no aparece en ningún grep del bundle |
| `sourcesContent` poblado | Es el `.ts`/`.jsx` original, con comentarios y endpoints internos | `jq -r '.sourcesContent[N]'` y listo |
| `GET /.git/HEAD` → `ref: refs/heads/main` | El repositorio entero con su historial | <mark style="background: #FF5582A6;">El de mayor impacto del cuadro y el más rápido</mark>: incluye los secretos que alguien borró después |
| Un `<img>` contra `http://127.0.0.1:PUERTO/favicon.ico` dispara `onload` | El puerto responde, y LNA no frenó la petición | El canal alternativo que sortea el *throttling* de WebSocket |
| Chrome muestra *"Look for and connect to any device on your local network"* | LNA activo: el permiso se concede **por origen** | Barrera de un solo navegador y de alcance parcial; WebSocket/WebTransport/WebRTC no estaban cubiertos en 138 |

> [!danger]+ Control de alcance — aquí la línea es estrecha de verdad
> Cinco acciones de este playbook son intrusión, no evidencia, y ninguna se hace sin autorización explícita **por escrito**: **publicar** un paquete con un nombre interno, **reclamar** un namespace abandonado (tampoco «para proteger al cliente»: se reporta y lo reclama él), **abrir** un PR contra el repositorio real, **envenenar** una caché de CDN, y mandar `X-Envoy-Max-Retries: 1000` contra producción. El flujo defendible es siempre el mismo: auditar lo que es público, **replicar el patrón en infraestructura propia** —tu repo, tu bucket, tu copia del workflow, un Docker aislado— y reportar el fichero y la línea exacta del objetivo con la evidencia de red. Si el programa quiere la prueba completa, que la pida.

# Fase 1 · Inventario: qué consume y de dónde

El cambio de perspectiva es el que cuesta. La pregunta no es «¿qué le puedo mandar a este endpoint?» sino **«¿qué consume esta organización, de dónde, y quién puede poner algo ahí?»**. Todo esto se responde desde fuera.

**Dependencias.** No hace falta acceso al repo: salen del bundle publicado. Un `package.json` filtrado, un `/_next/static/chunks/` con nombres de módulo, o un source map cuyo array `sources` reconstruye el árbol del repositorio. Separar las que no llevan scope y pedir cada nombre al registro público.

**Pipeline.** El YAML es público en cualquier repo público, así que se clona y se grepea. Cuatro barridos bastan para el triaje:

```shell-session
$ grep -rn "pull_request_target\|workflow_run" .github/workflows/
$ grep -rn "head\.sha\|head\.ref\|head_repository\|uses: \./" .github/workflows/
$ grep -rn "GITHUB_ENV\|download-artifact" .github/workflows/
$ grep -rn "secrets\.\|permissions:" .github/workflows/
```

**Infraestructura.** Fingerprint del edge primero: `Server`, `Via`, `X-Cache`, `X-Amz-*`, cookies de Akamai/Cloudflare/Fastly. <mark style="background: #FFB8EBA6;">Sin saber qué hay delante no sabes qué vocabulario probar</mark>, y probar vocabulario equivocado es ruido sin señal.

**Puesto del desarrollador.** La pregunta de inventario es qué extensiones están instaladas y qué puertos abren. En caja gris, `lsof -i -P -n | grep LISTEN` sobre una máquina de desarrollo típica suele sorprender a quien la administra.

# Fase 2 · Dependencias

El orden va de lo que no existe a lo que existió:

**Dependency confusion** — nombre que nunca se registró. El ataque entero cabe en dos filas: un nombre con scope pero sin mapeo va al registro por defecto, y un nombre **sin scope va al registro por defecto siempre**, haya los mapeos que haya. Por eso la auditoría no consiste en «¿usan scopes?» sino en listar todas las dependencias sin scope y comprobar cuáles no existen públicamente.

Cada ecosistema cambia cómo se redacta el reporte, y conviene saberlo antes de escribirlo: **pip es el único que nombra el ataque** (y su aviso vive en el ejemplo 10 de la página, no en la descripción de la opción que la gente lee). **npm no usa el término en ninguna página** ni presenta el scope como mitigación, así que esa inferencia hay que presentarla como tal. **Maven permite forzar un único repositorio** con `<mirrorOf>*</mirrorOf>` y documenta la trampa del espacio. **NuGet lo vende como seguridad** sin nombrar el ataque, y enumera él mismo sus cuatro agujeros — el más jugoso es que una caché local ya poblada se usa sin comprobar el mapeo.

**Repo jacking** — nombre que se registró y volvió a quedar libre, con el agravante de que el paquete existe, tiene reputación y acumula descargas reales. El triaje a escala es puramente de red y no toca a nadie: pedir la URL del artefacto, guardar las que devuelven `301`, extraer el nombre de organización y pedir `github.com/<ORG>`. Un `404` ahí cierra la cadena de evidencia.

<mark style="background: #8000E1A6;">El hueco estructural de la protección de GitHub es el criterio de clones</mark>: un clone no es la descarga de un artefacto de release, y la mayoría de gestores descargan. Un paquete con cientos de millones de descargas acumuladas puede no haber llegado a 100 clones en la semana concreta del renombrado.

La corrección estructural, y la pregunta que hay que hacerle a cualquier registro privado interno: **¿la identidad está atada al ID numérico o al nombre?** Es lo que arreglaron HashiCorp y Packagist, cada uno por su lado.

# Fase 3 · Pipeline

El mecanismo es uno y los patrones son cuatro. El mecanismo: `${{ }}` **se expande antes de ejecutar**, así que un valor controlable interpolado en un `run:` no es una variable, es sintaxis. La mitigación que documenta GitHub —pasarlo por una variable de entorno intermedia— funciona porque el valor *"doesn't interact with the script generation process"*.

Sobre qué valores son controlables, GitHub solo publica un ejemplo (`github.event.pull_request.title`) y **no la lista completa**. El método no es memorizar una lista sino razonar el origen de cada campo: todo lo que forma parte de un evento que puede disparar un actor externo es sospechoso hasta demostrar lo contrario.

Los cuatro patrones, por orden de frecuencia inversa a lo que buscan los escáneres:

1. **Pwn request** — el conocido. Tres condiciones simultáneas: disparador privilegiado, checkout explícito del head, y un punto de ejecución después. <mark style="background: #FFB86CA6;">El tercero es el que la gente no ve</mark>: `npm install` ejecuta los scripts del `package.json` que viene del PR.
2. **Escalada por `workflow_run`** — menos auditado y por eso más rentable. Es el patrón que se adopta *para evitar* el anterior y que lo reintroduce si el workflow privilegiado hace checkout del repo del primero.
3. **Envenenamiento de artefactos e inyección en `GITHUB_ENV`** — el más elegante, porque el workflow privilegiado **nunca hace checkout**. El puente es un artefacto y el sink es un fichero de líneas `CLAVE=valor`: un salto de línea crea una variable que el runner exporta a todos los pasos siguientes. La regla mental: **un artefacto producido por un run no confiable es entrada del atacante**, aunque venga de «tu» CI.
4. **Actions locales (`uses: ./`)** — el más corto y el que más se cuela en las revisiones. Ejecución directa del código del checkout actual.

**Terraform** es la misma secuencia trasladada a IaC: la revisión humana está en el `apply`, el código del atacante corre en el `plan`. Dos vectores, y solo el primero es sólido — `data "external"` va entero dentro del PR; el provider malicioso tiene una precondición sin resolver (cómo consigue un PR que el runner resuelva ese provider). Antes de nada, establece la precondición que decide si el ataque es de un insider o de cualquiera en internet: **¿un PR desde un fork dispara el plan especulativo?**

# Fase 4 · Infraestructura

El método es simple de formular: **mandar parámetros y cabeceras que el edge pueda interpretar, y mirar si algo cambia en la respuesta**. Fingerprint primero, vocabulario del proveedor después, y la señal es cualquier cambio observable —cabecera nueva, tiempo distinto, código distinto—, igual que en los bypass de `Host`.

Lo que hace que esta superficie encadene más que ninguna otra es que cada feature abre la siguiente: un parámetro de depuración devuelve un secreto, el secreto firma una traza, la traza revela una concatenación de URL, la concatenación da SSRF, y el EdgeWorker que implementa la CSP reescribe el nonce del payload. <mark style="background: #FF5582A6;">La infraestructura que implementa la defensa es la que la rompe</mark>.

Dos cosas del triaje aquí. La primera: el interfaz de administración de Envoy está **excluido del modelo de amenaza** de sus mantenedores, así que el hallazgo no es el XSS sino «el admin está accesible» — que es configuración del cliente. La segunda: los objetivos de la investigación original están redactados, así que los impactos concretos son la afirmación del investigador; lo verificable y reutilizable es el mecanismo.

# Fase 5 · Artefactos de build

Es la fase más barata del playbook y la que más veces paga. `sourcesContent` no es una pista: es el código fuente original en claro, servido desde el dominio del objetivo, y la especificación no contiene ninguna advertencia de seguridad al respecto — desde su punto de vista, servir el fuente es la función del campo.

Dos vías para localizar el mapa, y la segunda es la que casi nadie comprueba: el comentario (aceptando `//@` además de `//#`) y **la cabecera HTTP, que tiene precedencia**. Si el comentario se eliminó del build «por seguridad» pero la cabecera sigue, el mapa está servido igual. Hay una tercera: el mapa embebido como `data:` en el propio comentario.

Extraerlo no necesita herramientas de terceros: `jq -r '.sources[]'` da el árbol del repositorio y `jq -r '.sourcesContent[N]'` el fichero en claro. Y el mismo paso de build que publica el mapa suele publicar más cosas: `.env`, `/.git/`, lockfiles, `.DS_Store`, builds de staging en subdominios `dev.`.

# Fase 6 · El puesto del desarrollador

La cuarta superficie, y la más directa: quien ejecuta código en la máquina de un mantenedor firma y empuja commits con sus credenciales. El vector concreto son los servidores HTTP y WebSocket que las extensiones del IDE levantan en `localhost` y que no se diseñan como superficie expuesta porque «solo escuchan en local».

Las dos condiciones: el servidor local tiene un bug **y** el navegador llega hasta él. La segunda es la que cambió bajo este ataque. Trata LNA como una barrera de un solo navegador y de alcance parcial: en Chrome 138 WebSocket, WebTransport y WebRTC **no estaban cubiertos** (con intención declarada de cubrirlos), no está documentado si una petición denegada se distingue de un puerto cerrado, y Firefox y Safari no están cubiertos por ninguna fuente. La comprobación empírica en el engagement es un `<img>` contra un puerto conocido abierto y ver si llega el `onload`. A favor del atacante: el contenido mixto está **exento**, así que una página HTTPS puede hablar con `http://127.0.0.1:PUERTO` usando un literal de IP.

Las tres técnicas que no envejecen, aunque las versiones afectadas sí: **cuando un canal está limitado, busca otro canal contra el mismo recurso** (el favicon por HTTP para descubrir el puerto que el *throttling* de WebSocket protegía); **la SOP no se rompe, se cumple** (conseguir XSS en el propio origen `127.0.0.1:PUERTO` y leer desde dentro); y un `POST` con `enctype="multipart/form-data"` es una petición *simple* a efectos de CORS, así que **no hay preflight que bloquee una subida de fichero**.

## Límites de alcance

Fuera de este playbook: los registros de artefactos y GitOps como objetivo en sí —Argo CD, Harbor— viven en [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos]], y los agentes de IA en el SDLC en [[04 - Agentes en CI-CD y secretos de ambiente]]. El escape de contenedor desde un `docker build` se trata en [[18 - Escape de contenedores Docker]]. El recon de JavaScript que alimenta la fase 1 tiene su propio procedimiento en [[29 - Recon de JavaScript]] y [[04 - Metodología y arsenal para frameworks SSR]]. Typosquatting y account takeover de mantenedores quedan fuera: el primero depende de un error de tecleo y el segundo de credenciales, no de cómo se resuelve un nombre.

# Criterio de abandono

1. **Todas las dependencias llevan scope mapeado y existen en el registro público.** Sin nombre libre no hay vector, y no hay payload que lo sustituya.
2. **El lockfile fija URLs del registro privado y los artefactos van por SHA.** Eso cierra confusion y jacking a la vez. Es lo que hay que comprobar antes de seguir cavando.
3. **Ningún workflow usa `pull_request_target` ni `workflow_run`, y `permissions:` es explícito y mínimo en todos.** La superficie de pipeline no existe. Verifícalo en el log de un job, no solo en el YAML.
4. **El disparador es privilegiado pero no hay checkout del head, ni artefactos de runs no confiables, ni `uses: ./`.** Los cuatro patrones necesitan uno de esos puentes; sin ninguno, `pull_request_target` es legítimo (trabajo de metadatos).
5. **Los PRs de forks no disparan plan especulativo y requieren aprobación.** El vector de Terraform pasa de «cualquiera en internet» a «un insider», y eso cambia el reporte entero, no solo la severidad.
6. **El edge no interpreta ningún parámetro ni cabecera que mandes.** Tras el fingerprint y el vocabulario del proveedor, si nada cambia en la respuesta, no hay nada. Medir, no asumir.
7. **Los namespaces de las dependencias responden `200` y ningún `301` queda colgando.** El chequeo de tres pasos es barato: si sale limpio, sale limpio.
8. **El hallazgo no se puede demostrar sin cruzar la línea.** <mark style="background: #FF5582A6;">Es el criterio propio de este sub-tema</mark>: cuando lo único que queda es publicar, reclamar o abrir un PR contra su infraestructura, el trabajo termina en el reporte de la configuración. No se sigue «solo para confirmarlo».

> [!info]+ Las notas que sostienen cada fase
> **Encuadre y las cuatro superficies**: [[00 - Introducción a la supply chain web]] · **Resolución de paquetes**: [[01 - Dependency confusion y resolución de paquetes]] · **Mecanismo de CI/CD**: [[02 - Inyección en workflows de CI-CD]] · **Infraestructura**: [[03 - Abuso de infraestructura - features documentadas como superficie]] · **Artefactos de build**: [[04 - Fuga de código por source maps y artefactos de build]] · **Los cuatro patrones de Actions**: [[05 - Patrones de ataque en GitHub Actions - pwn request, workflow_run y artefactos]] · **Terraform**: [[06 - Plan especulativo - ejecución de código en plataformas de Terraform]] · **Repo jacking**: [[07 - Repo jacking - reclamación de namespaces abandonados]] · **Puesto del desarrollador**: [[08 - El puesto del desarrollador - servidores locales de las extensiones]]
>
> **Transversales**: [[01 - Reglas, legalidad y conducta]] · [[29 - Recon de JavaScript]] · [[04 - Metodología y arsenal para frameworks SSR]] · [[18 - Escape de contenedores Docker]] · [[04 - Cadena de suministro - Argo CD, Harbor y registros de artefactos]] · [[04 - Agentes en CI-CD y secretos de ambiente]] · [[03 - Ataques de Web Cache Poisoning]] · [[06 - Introducción a HTTP Request Smuggling]] · [[05 - Evasión de defensas SSRF]] · [[04 - Cross-Site WebSocket Hijacking (CSWH)]] · [[02 - Enumeración de APIs internas]]
