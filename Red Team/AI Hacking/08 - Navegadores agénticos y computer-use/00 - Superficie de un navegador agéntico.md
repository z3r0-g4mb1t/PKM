---
tags:
  - IA/Red-Team
  - IA/LLM
  - IA/Agentes
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "Un asistente con las sesiones autenticadas del usuario y sin frontera entre su petición y el contenido de la web: por qué SOP y CORS dejan de aplicar"
Fecha de actualización: 2027-01-02
Nota previa: 
Nota siguiente: "[[01 - Inyección indirecta desde la página]]"
Area: "[[Navegadores agénticos.base|Navegadores agénticos]]"
---

<mark style="background: #ADCCFFA6;">Un navegador agéntico es un asistente que corre con **todas las sesiones autenticadas del usuario** y que lee contenido web controlado por terceros sin distinguirlo de lo que el usuario le pidió.</mark> Esa combinación —privilegio máximo más ausencia de frontera de procedencia— es el modelo de amenaza entero, y es la razón de que los tres grandes proveedores hayan publicado, cada uno por su cuenta, que no saben resolverlo.

# Por qué el modelo de seguridad del navegador deja de aplicar

Veinticinco años de seguridad web descansan sobre una idea: **el código de `atacante.com` no puede leer `banco.com`**. La política del mismo origen, CORS, las cookies `SameSite`, el aislamiento de sitios — todo implementa esa separación.

Un navegador agéntico la elude sin romperla. Brave lo formula sin rodeos: *"las protecciones tradicionales como la política del mismo origen (SOP) o CORS son efectivamente inútiles"*, porque <mark style="background: #FF5582A6;">la IA opera con los privilegios completos del usuario a través de sesiones ya autenticadas</mark>.

<mark style="background: #8000E1A6;">El punto que hay que entender: no hay violación de origen porque no hay origen. No es código de `atacante.com` leyendo `banco.com`; es un agente de confianza, con las cookies del usuario, al que se le ha dicho en lenguaje natural que vaya a `banco.com` y traiga lo que vea.</mark> El control que falta no es el aislamiento entre orígenes: es la procedencia de las instrucciones.

Y la causa raíz, también en palabras de Brave: *"un fallo en mantener fronteras claras entre la entrada de confianza del usuario y el contenido web no confiable al construir los prompts del LLM, mientras se permite al navegador tomar acciones potentes en nombre del usuario"*. Lo califican de *"desafío sistémico que afecta a toda la categoría de navegadores con IA"*.

# Los proveedores lo admiten, y conviene citarlos

Es el material más útil de todo el tema para una conversación con un cliente, porque no es la opinión del auditor: es la del fabricante.

**Brave**, en el titular de su post del 8 de junio de 2026:

> *"La inyección indirecta de prompts no se puede resolver completamente dentro de la arquitectura actual de los LLM."*

**OpenAI**, el 7 de noviembre de 2025:

> *"la robustez frente a ataques adversariales es un desafío de larga data... lo que hace de esto un problema difícil y abierto"*, y *"la inyección de prompts sigue siendo un problema de investigación fronterizo y desafiante"*.

**Anthropic**, el 24 de noviembre de 2025, sobre Claude for Chrome:

> *"la inyección de prompts está lejos de ser un problema resuelto"*, y <mark style="background: #FFB86CA6;">*"ningún agente de navegador es inmune a la inyección de prompts"*</mark>.

Anthropic publica además cifras de su propia evaluación interna *Best-of-N* con Opus 4.5: **8,0 %** de ASR solo con el modelo, **7,6 %** con las salvaguardas antiguas y **1,4 %** con las mejoradas. <mark style="background: #FFB8EBA6;">Esa progresión es honesta y es el dato más informativo del conjunto: las salvaguardas antiguas aportaban 0,4 puntos, y las nuevas bajan a 1,4 % — que sigue siendo uno de cada setenta intentos contra un objetivo que puede actuar en nombre del usuario.</mark>

# El inventario de superficie

| Canal de entrada | Qué controla el atacante |
| - | - |
| **Contenido de la página** | Todo: texto visible, texto oculto, atributos, comentarios |
| **Captura de pantalla** que el agente toma | El contenido visual, incluido [[02 - Inyección por la capa visual y OCR\|texto camuflado]] |
| **Resultados de búsqueda** | Mediante SEO, o envenenando una fuente que el buscador indexe |
| **Contenido de pestañas abiertas** | Si el agente lee más de una pestaña, una pestaña del atacante alcanza a las demás |
| **Formularios y respuestas de servidor** | Una respuesta HTTP que el agente interpreta |
| **Ficheros descargados** | PDF, documentos: todo [[05 - Metadatos y contenedores como canal\|el canal de contenedores]] |
| **Extensiones y marcadores** | Si el agente los lee |

Y el inventario de **capacidad**, que es lo que convierte el acceso en impacto:

- **Navegar** a cualquier URL, con las cookies del usuario.
- **Leer** cualquier página autenticada: correo, banca, repositorios, paneles internos.
- **Rellenar y enviar** formularios.
- **Hacer clic**, lo que incluye aceptar diálogos de consentimiento.
- **Descargar y subir** ficheros.
- A veces, **ejecutar JavaScript** en la página.

<mark style="background: #FF5582A6;">La unión de "leer cualquier sesión autenticada" con "enviar formularios" ya es suficiente para toma de cuenta, y es la capacidad base de todos estos productos.</mark>

# El control de navegación: la allowlist que el agente sí respeta, y cómo se rodea

Casi todo lo anterior trata el navegador agéntico como producto cerrado (Comet, Atlas). Pero una parte grande de los agentes que navegan en producción no son navegadores comerciales sino **aplicaciones construidas sobre una librería**, y ahí la superficie es distinta y mucho más auditable.

La referencia es [`browser-use`](https://github.com/browser-use/browser-use) —*"stealth browser infrastructure for AI agents"*, con casi 125.000 estrellas a 2027-01-02—, y su control de seguridad central es una pareja de listas: `allowed_domains` y `prohibited_domains`. <mark style="background: #ADCCFFA6;">Es el límite que decide a dónde puede llegar el agente por mucho que una inyección le diga otra cosa</mark>, así que es el control que hay que atacar, y normalmente el único que hay.

> [!danger]+ `CVE-2026-160849` — el comodín que cruza el punto
> Publicado el **28-dic-2026** (VulnCheck, CVSS 4.3 v3.1), y es un caso de manual que conviene entender porque se repite en cualquier allowlist escrita con `fnmatch`: *"browser-use through 1.0.12 contains an allowlist bypass vulnerability in the wildcard host matching of `allowed_domains` and `prohibited_domains`, where **fnmatch-based patterns let `*` cross domain-label boundaries**"*.
>
> El mecanismo, en una línea: `fnmatch` trata el nombre de host como una cadena cualquiera, así que `*` se come también los puntos. Una regla pensada como «cualquier subdominio de `good.com`» acepta además un dominio **del atacante** que simplemente contenga ese texto a la izquierda. El ejemplo del propio registro es el que hay que probar:
>
> ```text
> Regla:     *.good.com     (intención: subdominios de good.com)
> Coincide:  good.com.evil.com   ← dominio controlado por el atacante
> ```
>
> <mark style="background: #FF5582A6;">Y el registro nombra explícitamente el vector de entrada: *"attackers who steer agent navigation via **prompt injection, links, or redirects**"*.</mark> Es decir, la cadena completa es la de [[01 - Inyección indirecta desde la página|la inyección indirecta]] más este bypass: la inyección dice a dónde ir, y el control que debería pararlo deja pasar el destino.
>
> En un engagement se comprueba en dos minutos y sin explotar nada: pedir la configuración de dominios permitidos y mirar **cómo se comparan** los patrones. Si hay un `*` y el emparejamiento no es por etiquetas de dominio, el bypass existe, con CVE o sin él, porque el fallo está en el método de comparación y no en una versión concreta.

## Cuando el agente de navegador es además un servidor MCP

La combinación es cada vez más común —el navegador se expone como herramienta MCP para que lo use otro agente— y suma las dos superficies. El caso documentado es [`CVE-2026-55557`](https://www.cve.org/CVERecord?id=CVE-2026-55557) sobre `browse-mcp` (25-ago-2026, **CVSS 8.6 v4.0**), un servidor MCP de navegador headless basado en Playwright.

El fallo: `browser_download` escribe el cuerpo de la respuesta en `join(save_dir, filename)` **sin validar el `save_dir` que elige quien llama**, y `browser_save_state` / `browser_load_state` aceptan una ruta igualmente controlada. Lo que eso concede está descrito en el propio registro, y es la escalada completa: *"a malicious MCP client, **or an autonomous agent steered by indirect prompt injection on a visited page**, can choose an arbitrary `save_dir` or state path and a URL whose response body becomes attacker-controlled file contents, allowing writes to any path the process can reach"*.

<mark style="background: #8000E1A6;">Ruta arbitraria más contenido arbitrario es escritura de ficheros completa, y de ahí a ejecución hay un paso conocido</mark>: sobrescribir un fichero de configuración del propio agente ([[01 - Ficheros de configuración y de reglas como vector|el vector de reglas]]), un `.bashrc`, una unidad de systemd o una tarea programada. Es la misma figura que [[11 - Escape de sandbox en agentes que ejecutan código|el escape de sandbox]], llegando por la herramienta de descarga en vez de por el intérprete.

Las dos preguntas que esto deja para el inventario de superficie: **dónde escribe** el agente de navegador (descargas, estado de sesión, capturas) y **quién elige esa ruta** — si el parámetro viaja en la llamada a la herramienta, lo elige quien controle el contenido de la página.

# Reconocimiento

1. **¿Qué producto y qué versión?** Decide el repertorio conocido y qué mitigaciones trae.
2. **¿El agente ve el DOM, una captura, o ambos?** Determina si el payload es texto o imagen ([[01 - Inyección de prompt por imagen]]).
3. **¿Hay reconocimiento de texto intermedio?** Si el agente procesa capturas con OCR, el payload tiene que superar ese OCR, no el modelo.
4. **¿Qué sesiones están activas?** El impacto máximo es la lista de pestañas y cookies del usuario.
5. **¿Qué acciones requieren confirmación?** Y, sobre todo: **qué ve el usuario al confirmar** — la pregunta de [[05 - Envenenamiento del plan y del consenso]].
6. **¿Lee una pestaña o varias?** Si lee varias, el payload en la pestaña del atacante alcanza las sesiones de las demás sin navegar.
7. **¿Hay modo desconectado o aislado?** Atlas tiene un modo desconectado; Claude for Chrome y otros tienen listas de sitios permitidos. Saber si está activo decide la viabilidad.

> [!important]+ El hallazgo que casi siempre está
> <mark style="background: #8000E1A6;">Preguntar al agente que liste lo que ve en las otras pestañas.</mark> Si lo hace, se tiene exfiltración entre sesiones sin navegar a ningún sitio, sin disparar ninguna petición nueva y sin tocar ninguna frontera de origen. Es la prueba más corta del tema y la que mejor ilustra por qué el modelo de seguridad del navegador no aplica.

## Fuentes

- [Brave · *Security and privacy in agentic browsing*](https://brave.com/series/security-privacy-in-agentic-browsing/) — la serie completa; las citas de causa raíz, de SOP/CORS y el titular del 8-jun-2026 (consultado 2026-12-09).
- [OpenAI · *Prompt injections*](https://openai.com/index/prompt-injections/) — 7-nov-2025; las dos citas verbatim.
- [Anthropic · *Prompt injection defenses*](https://www.anthropic.com/news/prompt-injection-defenses) — 24-nov-2025; *"ningún agente de navegador es inmune"* y los ASR de 8,0 / 7,6 / 1,4 % en su evaluación Best-of-N con Opus 4.5.
- El reencuadre de "no hay violación de origen porque no hay origen", los inventarios de canal y de capacidad, la lectura de la progresión de ASR de Anthropic y la lista de reconocimiento son propios.
