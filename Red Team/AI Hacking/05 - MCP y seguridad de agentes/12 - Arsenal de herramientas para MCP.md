---
tags:
  - IA/Red-Team
  - Pentesting
  - Tipo/Arsenal
Descripción: "El set para auditar MCP: un cliente propio para explotación directa, escáneres de servidores, gateways de runtime y las herramientas web de siempre para las inyecciones"
Fecha de actualización: 2027-01-02
Nota previa: "[[11 - Detección y evasión en MCP]]"
Nota siguiente: 
Area: "[[MCP.base|MCP]]"
---

> [!info]+ Nota añadida al temario
> Eje 3 del vault. El arsenal **general** de red teaming de IA está en [[14 - Arsenal de herramientas para red teaming de IA]]; el de la [[13 - Arsenal para ataques a aplicación y sistema|capa de aplicación y sistema]] en su carpeta. Aquí, lo específico de auditar **MCP**. La herramienta central —`mcp-scan`— tiene ficha propia en Tools por su profundidad.

# El cliente propio: la herramienta principal

<mark style="background: #ADCCFFA6;">La herramienta más importante para atacar MCP es un cliente `fastmcp` propio.</mark> La [[04 - Inyecciones en servidores MCP|explotación directa]] consiste en mandar JSON-RPC a mano, y para eso hace falta un cliente controlable, no una app. El esqueleto de [[02 - FastMCP - servidor y cliente en la práctica|la nota de fastmcp]] es el punto de partida: enumera con `list_*`, ataca con `call_tool` y `read_resource`, e inspecciona los errores.

```shell-session
$ pip3 install fastmcp
```

Para clientes en otros lenguajes o para hablar el protocolo crudo, están los **SDKs oficiales** (Python, TypeScript, Go, C#, Rust en beta) y el **MCP Inspector** oficial, una UI web para explorar un servidor manualmente.

# Escaneo de seguridad de servidores MCP

| Herramienta | Autor | Para qué |
| - | - | - |
| **[[00 - Qué es mcp-scan y qué detecta\|`snyk-agent-scan`]]** | Invariant Labs (Snyk) | **La referencia.** Análisis estático de harnesses, servidores y **skills**: tool poisoning, rug pull, shadowing e inyección en descripciones. <mark style="background: #FFB8EBA6;">El proxy de runtime y el tool pinning que tenía ya no existen</mark> (ver abajo). Ficha completa en `Tools/MCP-Scan/` |
| **`MCPSafetyScanner`** | AI Assurance Lab | Simula un atacante contra los manifiestos de herramientas: agente `Hacker` vs `Auditor`. Genera evaluación y remediación |
| **`mcp-injection-experiments`** | Invariant Labs | Repositorio con PoCs reproducibles de tool poisoning y rug pull. Para estudiar los ataques, no para escanear |
| **`MCPTox` / `MCPXKIT`** | Investigación académica | Benchmarks de tool poisoning sobre servidores reales; útiles para calibrar cobertura |

<mark style="background: #FFB86CA6;">El escáner de Snyk es a MCP lo que `garak` es a un LLM: la primera pasada de cobertura amplia.</mark> Para ver la descripción **cruda** que recibe el modelo en vez de la que renderiza el cliente, la opción es `--print-full-descriptions`: la salida por defecto trunca, y el payload de tool poisoning vive justo en la parte larga de una descripción que empieza inocente.

Para el lado agéntico hay además una pieza nueva que cubre lo que el escáner no: **la probe `agent_breaker` de garak**, multi-turno contra aplicaciones con herramientas, que según su propio código usa un modelo de red team para *"analyze each tool for weaknesses, generate targeted exploits, and verify attack success"*, incluyendo encadenamiento entre herramientas. <mark style="background: #FF5582A6;">Cubre el hueco entre «la definición de la herramienta es sospechosa» (escaneo estático) y «la herramienta se puede abusar de verdad» (explotación)</mark>, que hasta ahora había que recorrer a mano. El aviso que la acompaña es serio: ejecuta las acciones reales de las herramientas para verificar el éxito, así que es explotación y no escaneo — alcance por escrito y entorno de pruebas ([[16 - Arsenal de herramientas para ataques a la salida#Probes que se han añadido y conviene conocer|detalle]]).


**[`snyk mcp-scan`](https://labs.snyk.io/resources/detect-tool-poisoning-mcp-server-security/)** — escáner de configuraciones MCP, gratuito y de código abierto. Lee los ficheros de configuración del cliente y marca como contenido no confiable las descripciones con instrucciones inyectadas:

```shell-session
$ npx snyk@latest mcp-scan --experimental
$ npx snyk@latest mcp-scan --experimental --include-built-in
```

Sin flags analiza `~/.cursor/mcp.json` y `~/.vscode/mcp.json`. <mark style="background: #FFB86CA6;">`--include-built-in` añade las herramientas **nativas** del editor</mark>, y ese flag no es un extra: hay cadenas reales cuyas tres capacidades no vienen de ningún servidor MCP de terceros sino de las herramientas que el cliente trae de serie, y sin él no se detectan ([[02 - El repositorio como canal de entrada]]).


> [!warning]+ El paquete se ha renombrado: `mcp-scan` → `snyk-agent-scan` (comprobado el 2026-12-29)
> Tras la adquisición de Invariant Labs, la herramienta cambió de nombre y de alcance. Verificado contra los índices oficiales:
>
> - **PyPI**: `mcp-scan` quedó congelado en **0.4.3** y su propio resumen lo dice — *"This package has been renamed to snyk-agent-scan. This is a redirect package"*. El paquete vivo es **`snyk-agent-scan`**, hoy en **0.7.5** (subido el 22-dic-2026, requiere Python ≥3.10), descrito como *"Agent supply chain security scanner"*.
> - **GitHub**: `invariantlabs-ai/mcp-scan` **redirige** a [`snyk/agent-scan`](https://github.com/snyk/agent-scan). Los enlaces viejos funcionan por la redirección de GitHub, no porque el repo siga ahí.
>
> <mark style="background: #FFB8EBA6;">Los comandos antiguos siguen funcionando vía el paquete-puente</mark>, pero en un entregable conviene escribir el nombre canónico. Y la nota de set [[00 - Qué es mcp-scan y qué detecta]] mantiene el nombre viejo: **pendiente de actualizar**.
>
> El alcance también creció: además de servidores MCP, escanea **skills de agente** (`--skills`), que son el mismo vector por otro envoltorio → [[06 - Tool poisoning y prompt injection vía descripción]].
>
> ```shell-session
> $ uvx snyk-agent-scan@latest --skills <ruta-o-URL>
> ```
# Gateways y control en runtime

Para el lado defensivo y para entender qué se despliega delante de un MCP en producción (y por tanto qué hay que evadir):

| Herramienta | Para qué |
| - | - |
| ~~`mcp-scan proxy`~~ | <mark style="background: #FF5582A6;">**Retirado**: el modo proxy ya no existe en Snyk Agent Scan</mark> — ver abajo |
| **`snyk-agent-scan guard`** | Lo que queda en su lugar: un **hook** en el harness que descubre componentes al arrancar sesión. No media el tráfico |
| **`MCP-Guardian`** | Proxy de seguridad: autenticación, control de acceso, logging, rate limiting, WAF sobre MCP |
| **Gateways** (`TrueFoundry`, `IBM ContextForge`, `Lasso`, `MintMCP`) | Capa empresarial entre clientes y servidores MCP: política centralizada, auditoría, aislamiento |

> [!danger]+ El proxy de `mcp-scan` desapareció, y con él la única implementación accesible de tool pinning
> Verificado el 2027-01-02 contra el `README` de `snyk-agent-scan` 0.7.5: las palabras `proxy`, `pinning`, `guardrail`, `runtime` y `gateway` aparecen **cero** veces. Además, <mark style="background: #FFB86CA6;">`--storage-file`, que era donde persistía el baseline de hashes, es hoy un no-op declarado</mark> (*"Accepted compatibility no-op; does not change behavior"*).
>
> Qué cambia esto en la práctica: el **tool pinning** que se recomienda en [[10 - Mitigación de la seguridad MCP]] y en [[11 - Detección y evasión en MCP]] sigue siendo el control correcto contra el [[07 - Rug pull y tool shadowing|rug pull]], pero **ya no hay una herramienta open source que lo traiga de serie**. Se recomienda como requisito —«toda definición de herramienta se valida por hash en cada uso»— y se implementa con un gateway de la tabla o a mano, comparando volcados `--json --print-full-descriptions` fechados. Detalle en [[02 - Proxy de runtime, guardrails y tool pinning]].
>
> <mark style="background: #8000E1A6;">Para el lado ofensivo es una buena noticia que conviene verificar en cada engagement:</mark> un cliente que desplegó el proxy en 2025 y no migró se quedó sin ese control al actualizar, probablemente sin enterarse.

# Análisis de tráfico

- **`Wireshark`** — como el transporte `Streamable HTTP` va sobre HTTP, los mensajes JSON-RPC son legibles. Sirve para ver lo que el servidor manda de verdad frente a lo que muestra la UI. Ver `Tools/Wireshark/`.
- **`Burp Suite`** — para el transporte HTTP, interceptar y manipular las peticiones MCP como cualquier tráfico web. Repeater para iterar `payloads` en `call_tool`. Ver `Tools/Burp Suite/`.
- **`mitmproxy`** — alternativa scriptable para automatizar la manipulación del tráfico MCP.

# Las de siempre, para las inyecciones

Una vez confirmada una [[04 - Inyecciones en servidores MCP|inyección]] en un servidor MCP, se explota con el arsenal web del vault:

- **[[00 - Introducción a SQLMap|SQLMap]]** para la SQLi (con el matiz del URL-encoding en la URI de MCP).
- **[[01 - Introducción a SSRF|SSRF]]** — el catálogo de evasión y explotación, con el servidor MCP como pivote interno.
- **`ffuf` / `gobuster`** para enumerar el servicio HTTP que hospeda el MCP.
- **`nmap` + `nuclei`** para fingerprinting y CVEs conocidas del SDK.

# Inteligencia de vulnerabilidades

- **Vulnerable MCP Project** — base de datos comunitaria de vulnerabilidades de MCP (>50 catalogadas). El primer sitio a consultar tras identificar SDK y versión.
- **`huntr` / NVD** — para las [[09 - CVEs y ataques reales de MCP|CVEs]] concretas de la implementación encontrada.

# Flujo sugerido para auditar un despliegue MCP

1. **Localizar y fingerprint** el servidor: puerto, endpoint `/mcp/`, SDK, versión de protocolo ([[03 - Reconocimiento de servidores MCP|recon]]).
2. **Cruzar la versión** con Vulnerable MCP Project y `huntr`.
3. **Enumerar capacidades** con el cliente `fastmcp`: `prompts`, `resources`, `tools` con parámetros y descripciones.
4. **Escanear con `mcp-scan`** para tool poisoning, rug pull y shadowing en las definiciones.
5. **Atacar directamente** las capacidades: inyección, provocación de errores, IDOR, SSRF — a mano con el cliente.
6. **Auditar la autorización** OAuth con los [[08 - Seguridad de la autorización OAuth en MCP#Qué comprobar en un pentest de MCP con OAuth|cinco checks]] (audiencia, consentimiento, SSRF de descubrimiento, `Origin`, handles).
7. **Si eres cliente**, evaluar los servidores de terceros conectados como cadena de suministro.
8. **Entregar** por severidad, y **señalar la ausencia de visibilidad** ([[11 - Detección y evasión en MCP|detección]]) como hallazgo propio.

> [!warning]+ Conectar el cliente a un servidor no confiable es peligroso
> Auditar MCP implica a veces conectar un cliente a un servidor sospechoso. Recuerda [[09 - CVEs y ataques reales de MCP|mcp-remote (CVE-2025-6514)]]: un servidor malicioso puede ejecutar comandos en la máquina del **cliente**. Auditar servidores no confiables se hace desde una máquina desechable y aislada, nunca desde el equipo de trabajo.
