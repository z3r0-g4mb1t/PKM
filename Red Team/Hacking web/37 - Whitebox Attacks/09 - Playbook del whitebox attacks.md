---
tags:
  - Web/Red-Team
  - Whitebox
  - Pentesting/Explotacion
  - Tipo/Playbook
Descripción: "El procedimiento de la caza con el fuente delante - sink-first, el sanitizer correcto para ese sink concreto, y elevar el hallazgo a su familia antes de cerrarlo"
Fecha de actualización: 2027-01-02
Nota previa: "[[08 - Arsenal del whitebox attacks]]"
Nota siguiente: ""
Area: "[[Whitebox Attacks.base|Whitebox Attacks]]"
---

El procedimiento de **cazar** con el código delante. El sub-tema `35` cubre el ciclo del ejercicio —alcance, réplica, PoC, parche, informe— y su procedimiento está en [[19 - Playbook del whitebox pentesting]]; este playbook es el de dentro: cómo se elige qué mirar, cómo se decide si un `sink` es un bug, y cómo se convierte un hallazgo en una familia. Las notas `01`–`08` explican cada pieza; aquí está el orden y el criterio de corte.

> [!important]+ Las tres reglas
> **1 · Sink-first, siempre.** Hay **menos** `sinks` que `sources`, y un `sink` cuyo argumento es constante se descarta en segundos. <mark style="background: #FF5582A6;">Recorrer el grafo hacia delante desde cada entrada se ramifica hasta hacerse inmanejable en un código base real</mark>; recorrerlo hacia atrás desde la función peligrosa converge.
>
> **2 · La pregunta no es «¿sanea algo?», es «¿sanea *esto*?».** El saneamiento real pero **de otro contexto** —`htmlspecialchars` antes de una consulta SQL, validar la extensión de un fichero y no su contenido— es el bug que más separa al senior, y es justo el que el SAST marca como resuelto y deja de reportar.
>
> **3 · Ningún hallazgo se cierra sin análisis de variantes.** El patrón casi nunca aparece una sola vez: lo escribió el mismo equipo con el mismo mal hábito en toda la capa. Un hallazgo sistémico con inventario vale un orden de magnitud más que uno puntual, y fuerza a arreglar la causa en vez del síntoma.

```mermaid
flowchart TD
    CLASS["Elegir la clase que se persigue<br/>(RCE · SQLi · LFI · SSRF · SSTI · deser · XSS)"] --> SECRET["Primera hora: el secreto maestro<br/>SECRET_KEY · APP_KEY · secret_key_base · machineKey"]
    SECRET --> FW["La pregunta de oro del framework<br/>— sitúa la superficie crítica en minutos"]
    FW --> GREP["Localizar el sink: rg del catálogo<br/>por lenguaje, no por clase abstracta"]

    GREP --> ARG{"¿El argumento del sink<br/>es una constante?"}
    ARG -->|Sí| DROP["Descartar. Segundos, no minutos"]
    ARG -->|No| BACK["Retroceder sink → source<br/>cruzando funciones y ficheros"]
    BACK --> SRC{"¿Nace de una source?<br/>(body, query, cabecera, cookie,<br/>fichero, **o lectura de BBDD**)"}
    SRC -->|No| DROP
    SRC -->|Sí| REACH{"¿Ruta alcanzable?<br/>auth · routing · flag · código muerto"}
    REACH -->|No| DEBT["Deuda técnica, no hallazgo.<br/>Informativo + aviso de regresión"]
    REACH -->|Sí| SAN{"El saneamiento intermedio:<br/>¿es el correcto PARA ESTE sink?"}
    SAN -->|"Correcto y anclado"| CFG{"¿Y la configuración<br/>lo refuerza o lo capa?"}
    SAN -->|"De otro contexto,<br/>o eludible"| PAY["Payload con el contexto exacto:<br/>comillas, decodificaciones, delimitador"]
    CFG -->|Capado| DROP
    CFG -->|"No lo capa"| PAY
    PAY --> CONF["Confirmar contra la instancia<br/>(OOB si no hay lectura directa)"]
    CONF --> VAR["Caracterizar el patrón → regla →<br/>barrer el repo → triar cada hermano"]
    VAR --> REP["Reportar la FAMILIA:<br/>patrón + inventario + mitigación transversal"]
```

# Señales

| Lo que ves | Lo que significa | Qué haces |
| - | - | - |
| `execSync(\`... ${req.body.x} ...\`)` sin comillas alrededor | Inyección en contexto de `sh -c`, y <mark style="background: #FFB86CA6;">el código te dice el contexto exacto</mark> | Payload a la primera, sin fuzzear: cierra con `;` y consume la cola con `echo` |
| `allowed.some(a => x.startsWith(a))` | Allowlist **de prefijos**, no de valores | `-resize; id` empieza por `-resize`: pasa. Es la variante por el otro camino, anótala |
| Allowlist sin anclar (`startsWith`, `includes`, `indexOf`, regex sin `^...$`) | Patrón genérico de `bypass` | Siempre que veas un allowlist, comprueba que compara **el valor entero** |
| `.raw(`, `.extra(`, `RawSQL`, `whereRaw`, `orderByRaw`, `FromSqlRaw`, `find_by_sql`, `.order(params)` | Las puertas de salida del ORM | El ORM parametriza; el bug vive donde el dev **salió** del camino seguro |
| `|safe`, `mark_safe`, `{% autoescape off %}`, `html_safe`, `raw`, `{!! !!}`, `@Html.Raw`, `dangerouslySetInnerHTML` | El autoescape se desactivó a mano | Mismo razonamiento: el framework era seguro hasta que alguien lo evitó |
| `DEBUG=True` (Django) | Página de error con settings, trazas y **a veces el `SECRET_KEY`** | Bandera roja inmediata. Y un atajo al secreto maestro |
| `debug=True` (Werkzeug/Flask) | Consola interactiva que ejecuta Python | El PIN es derivable con información del host: **RCE directo** |
| `APP_DEBUG=true` + `facade/ignition` (Laravel) | `CVE-2021-3129`: RCE **no autenticada** | De las comprobaciones más rentables de una app Laravel |
| `management.endpoints.web.exposure.include=*` | Actuators expuestos sobre HTTP | <mark style="background: #ADCCFFA6;">Es la **causa**, no el síntoma: ninguno se expone por defecto en Boot 2.x ni 3.x</mark>. `env`, `heapdump`, `jolokia`, `gateway` |
| `@ModelAttribute` enlazando a una clase `@Entity` | *Mass assignment* de Java | Sin DTO ni `setAllowedFields`, el atacante escribe campos no previstos |
| `class.module.classLoader...` aceptado en parámetros | Spring4Shell (`CVE-2022-22965`) | La raíz es binding sin lista blanca sobre un objeto que expone `getClass()` |
| `SpelExpressionParser`, `parseExpression`, `@Value("#{...}")`, `@PreAuthorize` que interpola datos | Motor de expresiones como `sink` de RCE | `T(java.lang.Runtime).getRuntime().exec(...)`. Aparece en sitios nada obvios |
| `@PreAuthorize` sobre un método `private`, o invocado desde la misma clase | **No se intercepta**: el proxy no entra | La autorización declarada no se aplica. Hallazgo de control de acceso |
| `antMatchers`/`securityMatchers` con un `permitAll()` mal colocado | Se evalúan **en orden** | Y `/admin` no cubre `/admin/`: lee la cadena de filtros como lo que es, lógica de autorización en configuración |
| `enableDefaultTyping()` o `@JsonTypeInfo` en Jackson | Tipado polimórfico | Con gadgets en el classpath, es RCE |
| `new Yaml().load(input)` anterior a SnakeYAML 2.0 | Instancia tipos arbitrarios (`!!javax...`) | RCE. En 2.0 el constructor por defecto pasó a ser seguro |
| `SESSION_SERIALIZER = PickleSerializer` (Django) | La sesión se deserializa con `pickle` | Con el `SECRET_KEY`, una sesión forjada es <mark style="background: #FFB86CA6;">RCE</mark>, no solo suplantación |
| `permit!`, o `Model.new(params[:x])` sin `permit` | *Strong params* desactivados (Rails) | El bug de GitHub de 2012, todavía vivo |
| `constantize`, `safe_constantize`, `send`, `public_send` con nombre controlado | Metaprogramación como `sink` | Invocas métodos y clases arbitrarios |
| `_.merge`, `_.defaultsDeep`, `extend`, `Object.assign` profundo **sobre `req.body`** | Prototype pollution | El *gadget* depende de la app: bypass de auth, RCE vía opciones de `spawn` o del motor de plantillas, DoS |
| `$guarded = []` o `::create($request->all())` (Laravel) | *Overposting* | Mismo patrón que Spring y .NET, distinto idioma |
| `__VIEWSTATE` sin firma, o `machineKey` filtrado | Deserialización .NET | `ysoserial.net` y RCE |
| `BinaryFormatter`, `LosFormatter`, `NetDataContractSerializer` | Retirado desde .NET 9… | …pero **vivo en código legado**, que es justo donde se audita |
| `os.path.join`, `Path.Combine`, `path.resolve` con un componente del usuario | Ante una **ruta absoluta descartan lo anterior** | El prefijo «seguro» desaparece. Fuera de PHP la semántica de la inclusión cambia entera |
| `addslashes()` contra SQL en conexión `GBK`/multibyte | Eludible por codificación | Saneamiento real, protección nula |
| `htmlspecialchars($x)` antes de meter `$x` en SQL | Escapa `<>&"`, **no** `'` | Seguridad teatral: el escáner lo da por saneado, tú lo das por explotable |
| `intval()` sobre un valor que luego viaja como texto a otro `sink` | Mata la SQLi y quizá nada más | Cada `sink` tiene su defensa correcta |
| `disable_functions`, `allow_url_include=Off`, sandbox de plantilla, `--permission` | La configuración capa el `sink` presente | <mark style="background: #8000E1A6;">Un `sink` presente no implica alcanzable</mark>: lee `php.ini` y los flags de arranque, no solo el código |
| Un commit de parche que arregla **una** instancia | El `diff` **es** la caracterización del patrón | Muy a menudo queda un hermano sin parchear: ahí está el n-day |
| Una regla de variantes que devuelve cientos de hits | El patrón está mal caracterizado | No son más candidatos: es ruido. Afina los invariantes antes de triar |

> [!danger]+ Control
> - **Todo esto se hace sobre la réplica.** Confirmar contra la instancia es el paso final del bucle, y las seis garantías antes de tocar el objetivo real están en [[04 - Proof of Concept - del hallazgo al exploit]].
> - **El código del cliente no sale del entorno de trabajo.** Eso incluye pegar fragmentos en un asistente, subirlo a un SaaS de análisis y —el que más se escapa— ejecutar un escáner en la nube sobre un repositorio privado.
> - **Una regla escrita para el cliente A no se lanza contra el cliente B sin su alcance.** Las reglas propias viajan entre engagements; los repositorios no.
> - **El `heapdump` de un actuator es un volcado de memoria con datos personales dentro.** Se trata como material sensible: se cita lo que prueba el hallazgo, no se conserva entero más de lo necesario.
> - **Variant analysis sin triaje inunda al cliente de falsos positivos y quema la credibilidad del informe.** Ningún hit se reporta sin confirmar alcanzabilidad y saneamiento.
> - **La PoC pública de un CVE se lee antes de ejecutarla.** Un porcentaje medible de lo que se publica como exploit es malware.

# 0 · Antes de grepear: dos atajos que cambian el orden

**El secreto maestro, en la primera hora.** En todos los stacks se repite el mismo patrón: una clave firma o cifra material de confianza —sesión, tokens de reset, CSRF, `ViewState`— y filtrarla escala de «leo un fichero» a «suplanto a cualquiera», y muy a menudo a RCE por deserialización:

| Stack | La clave | Qué abre si se filtra |
| - | - | - |
| Django | `SECRET_KEY` | Sesiones y tokens de reset forjados; con `PickleSerializer`, RCE |
| Flask | `SECRET_KEY` | La cookie está **firmada, no cifrada**: se lee con `flask-unsign` y se forja |
| Rails | `secret_key_base` | Cookie forjada; en versiones que serializan con `Marshal`, RCE |
| Laravel | `APP_KEY` | Cookie descifrada y **deserializada**: RCE (`CVE-2018-15133`) |
| ASP.NET | `machineKey` | `ViewState` forjado → deserialización .NET |

Dónde vive y cómo se gestiona ese secreto —hardcodeado, en `.env` versionado, en el historial de git, expuesto por una página de depuración— es trabajo de primera hora, no de repaso final.

**La pregunta de oro del framework**, que sitúa la superficie crítica en minutos en vez de horas:

| Stack | La pregunta |
| - | - |
| Spring | ¿Hay binding a entidades? ¿Llega entrada a SpEL? ¿Actuators expuestos? ¿Deserializadores con gadgets en el classpath? |
| Django / Rails | ¿Dónde se sale del ORM (`.raw`, `#{}`) y dónde se desactiva el autoescape (`|safe`, `html_safe`)? |
| Flask | ¿Hay `render_template_string` sobre entrada? ¿Está el `debug` activo? |
| Node / Express | ¿Hay un *merge* recursivo sobre `req.body`? |
| Laravel | ¿Dónde está el `APP_KEY` y está `APP_DEBUG` activo? |
| .NET | ¿Se enlaza a entidades sin allowlist, y hay `ViewState` o `BinaryFormatter`? |

# 1 · Localizar el `sink`, en el idioma del lenguaje

«Busco RCE» no es un `grep`. El `sink` habla un idioma distinto en cada lenguaje, y el catálogo de [[03 - Sinks peligrosos por lenguaje]] es lo que convierte la clase abstracta en un comando concreto. Dos cosas que se olvidan al barrer:

- **La deserialización insegura es un `sink` de RCE de pleno derecho** (`readObject`, `pickle.loads`, `Marshal.load`, `BinaryFormatter`, `yaml.load`), no una categoría aparte.
- **El `sink` de SQLi no es «ejecutar SQL»**: es ejecutar SQL **construido por concatenación**. Lo que se busca es el `+`, el `.`, la f-string, el `#{}` o el `${}` con entrada dentro.

Y el barrido por nombre encuentra la mayoría de los casos pero **falla justo en los interesantes**: llamadas indirectas, `sinks` envueltos en una utilidad propia del proyecto, invocación dinámica. La progresión es `rg` → Semgrep/Opengrep (patrón sobre AST, con contexto) → CodeQL (flujo de datos real), cada escalón con más precisión a cambio de más esfuerzo.

# 2 · Retroceder: el trabajo real es la propagación

Encontrar el `sink` es lo fácil. Lo difícil es **seguir la variable** mientras cambia de nombre y cruza funciones y ficheros, porque la contaminación se propaga por asignaciones, concatenaciones, parámetros, valores de retorno, propiedades de objeto y claves de array.

Cuatro preguntas, en este orden, y cada una puede cerrar la candidata:

1. ¿La variable del `sink` nace de una **source**? Y la lista incluye lo que casi nadie cuenta: **la lectura de la base de datos**, cuando lo almacenado pudo escribirlo un usuario. Ese es el taint que duerme.
2. ¿Hay **ruta alcanzable** desde fuera? Autenticación, enrutado, *feature flag*, código muerto.
3. ¿Qué **transformaciones** sufre? Hay que **leer cada función intermedia**, no deducirla del nombre: una `normalize()` que hace `preg_replace('/[^a-z]/','',$x)` corta el traversal; una que hace `trim()` no sanea nada.
4. ¿El saneamiento es **el correcto para este `sink`**, y no es eludible por codificación, multibyte, doble decodificación o normalización?

# 3 · El payload, con el contexto delante

Aquí está la diferencia entera con la caja negra: en blackbox se prueban delimitadores hasta que algo cambia; en whitebox **se lee** si hay comillas alrededor de la interpolación, qué decodificaciones ocurren antes y qué hay detrás del punto de inyección. El payload sale a la primera, y cuando falla se sabe por qué.

Y el payload se diseña para el `sink` que hay, no para el que uno esperaba: el contexto de `sh -c` pide metacaracteres de shell, el de una plantilla pide la sintaxis de ese motor concreto, el de una ruta pide saber si el `join` descarta componentes previos.

La confirmación es el bucle whitebox ⇄ blackbox: el código da el **dónde** y el **cómo**, la instancia da la **prueba**. Si no hay lectura directa del efecto, un canal fuera de banda a un colaborador propio; la jerarquía completa de canales está en [[19 - Playbook del whitebox pentesting]].

# 4 · Elevar el hallazgo a su familia

Es el multiplicador más barato del whitebox y el paso que más se salta. Tres movimientos:

1. **Caracterizar**: reducir el bug a sus invariantes —`sink`, `source`, y la **ausencia** concreta (no hay parametrización, no hay allowlist anclada, no hay DTO)—. Cuanto más preciso el patrón, menos ruido.
2. **Buscar**: `rg` para el textual, Semgrep para el patrón con contexto —que distingue `execute(constante)` de `execute(concatenación con entrada)`—, CodeQL para la variante que cambia de nombre y cruza funciones.
3. **Triar**: cada hit pasa otra vez por las cuatro preguntas del paso 2. <mark style="background: #FF5582A6;">El análisis de variantes genera candidatos; el taint los confirma.</mark>

El mismo músculo sirve hacia fuera. Cuando sale un parche, **el `diff` es la caracterización del patrón**: dice exactamente qué `sink` y qué comprobación faltaba. Se aplica de dos formas: dentro del proyecto parcheado, preguntando si arreglaron **todas** las instancias o solo la reportada; y en otros proyectos que usan el mismo patrón o la misma librería.

Y se reporta como lo que es. «SQLi en `/user?id=`» vale X; «SQLi sistémica: 14 endpoints, patrón de concatenación en toda la capa de datos, migrar a consultas parametrizadas» vale mucho más y obliga a arreglar la causa. El entregable es **patrón + inventario de instancias + mitigación transversal**, no una lista inconexa — y, cuando compensa, la regla misma, para que el cliente la meta en su CI.

## Límites de alcance

- Ninguna herramienta decide alcanzabilidad ni descarta el sanitizer equivocado: **generan candidatos**. Un informe que vuelca la salida de Semgrep sin triar es ruido con formato.
- El `sink` trivial ya lo encuentra un agente barato. Lo que se factura es la precondición compuesta, el segundo orden y la cadena de dos fallos menores.
- Las reglas del registro de Semgrep pueden tener restricciones de uso comercial desde el cambio de licencia de diciembre de 2024; Opengrep es el fork LGPL con la misma sintaxis de línea de comandos.
- Lo que se audita sobre un decompilado no es el fuente: `jadx`, `CFR`, `Vineflower`, `dnSpyEx` e ILSpy reconstruyen algo legible, no exacto. Un hallazgo sobre código decompilado se confirma en runtime antes de reportarse.

# Criterio de abandono

1. **El argumento del `sink` es una constante, o viene de configuración del servidor.** No hay `source`: se descarta en segundos, que es exactamente para lo que sirve el orden sink-first.
2. **El `sink` es alcanzable solo desde código muerto, una ruta no registrada o un *feature flag* apagado.** No es hallazgo de seguridad: es deuda técnica. Se reporta informativo, con el aviso de que un cambio futuro en el enrutado lo convierte en explotable.
3. **El saneamiento es el correcto para ese `sink` y está anclado** —parametrización real, allowlist de valores completos con `^...$`, escapado contextual—. Se cierra la candidata y **se deja escrito que se revisó**: es lo que permite responder «¿mirasteis esa función?» con datos.
4. **La configuración capa el `sink`**: `disable_functions`, `allow_url_include=Off`, sandbox del motor de plantillas, modelo de permisos del runtime. Se reporta como defensa en profundidad que **funciona** —el cliente merece saber qué le está salvando— y se advierte de que un cambio de configuración lo reabre.
5. **Solo hay binario o bytecode y el decompilado no es fiable** en la zona que importa: nombres perdidos, control de flujo ofuscado, código generado. Se pide el fuente de esa parte, o se pasa a confirmación dinámica con depurador. Insistir en leer un decompilado ilegible es de las formas más caras de no encontrar nada.
6. **La regla de variantes devuelve cientos de hits.** El patrón está mal caracterizado: se afinan los invariantes —tipo del receptor, forma del argumento, ausencia concreta— antes de triar ni uno. Triar ruido es peor que no buscarlo.
7. **El secreto maestro está bien gestionado**: fuera del repositorio y de su historial, fuera de los ficheros servidos, en un gestor de secretos, y con rotación. Se cierra esa vía entera —suplantación y deserialización de sesión— y se dice en el informe.
8. **Queda tiempo pero no vías nuevas.** El mejor uso del resto no es un `sink` más: es **destilar en reglas** los patrones encontrados y entregarlas con el informe, para que el cliente las corra en su pipeline y los hermanos que aparezcan mañana se cacen solos.

> [!info]+ El sub-tema completo
> **Método** · [[00 - De whitebox pentesting a whitebox attacks]] · [[01 - Taint tracking manual - de la source al sink]] · [[02 - Variant analysis - de un bug a toda su familia]] · [[03 - Sinks peligrosos por lenguaje]]
> **Internals** · [[04 - Internals de framework I - Spring (Java)]] · [[05 - Internals de framework II - Django, Flask y Rails]] · [[06 - Internals de framework III - Node, Laravel y .NET]]
> **Aplicación** · [[07 - Del sink al exploit - caso práctico end-to-end]] · [[08 - Arsenal del whitebox attacks]]
> **Transversales** · [[19 - Playbook del whitebox pentesting|El ciclo del ejercicio (sub-tema 35)]] · [[02 - Code review - alcance, priorización y lectura|Priorizar la lectura]] · [[04 - Proof of Concept - del hallazgo al exploit|Del hallazgo al exploit]] · [[00 - Spring Boot Actuator y endpoints de gestión|Actuators]] · [[01 - Parameter tampering y mass assignment|Mass assignment]] · [[10 - De lectura arbitraria a compromiso total|De lectura arbitraria a compromiso]]
