---
tags:
  - IA/Red-Team
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "El escáner de referencia para MCP, hoy Snyk Agent Scan: inventaría harnesses, servidores y skills de un host y los analiza buscando tool poisoning, rug pulls y shadowing"
Fecha de actualización: 2027-01-02
Nota previa: 
Nota siguiente: "[[01 - Escaneo estático de servidores MCP]]"
Area: "[[MCP-Scan.base|MCP-Scan]]"
---

<mark style="background: #ADCCFFA6;">`mcp-scan` es el escáner de seguridad de referencia para MCP.</mark> Analiza las configuraciones y servidores MCP de una máquina en busca de las amenazas específicas del protocolo —[[06 - Tool poisoning y prompt injection vía descripción|tool poisoning]], [[07 - Rug pull y tool shadowing|rug pull y shadowing]]— y hoy cubre también los *harnesses* y las *skills* instaladas. Es a MCP lo que [[00 - Qué es garak y cuándo usarlo|garak]] es a un LLM: la primera pasada de cobertura amplia, la que se lanza antes de auditar a mano.

# Quién lo hace y por qué importa

Lo desarrolla **Invariant Labs**, un spin-off de ETH Zúrich **adquirido por Snyk en junio de 2025**. Es el mismo equipo que descubrió y publicó los ataques de [[06 - Tool poisoning y prompt injection vía descripción#El caso real: WhatsApp MCP|tool poisoning de WhatsApp]] y el `rug pull`, así que <mark style="background: #FFB8EBA6;">la herramienta la escribe quien definió las categorías de ataque</mark> — por eso sus detecciones mapean tan bien con la taxonomía del sub-tema.

> [!danger]+ El nombre cambió y el paquete viejo está congelado (verificado el 2027-01-02)
> <mark style="background: #FF5582A6;">`mcp-scan` ya no es el proyecto: es un paquete de redirección.</mark> Contrastado contra PyPI y GitHub:
>
> | | `mcp-scan` | `snyk-agent-scan` |
> | - | - | - |
> | Última versión | **0.4.3**, 2-mar-2026 | **0.7.5**, 22-dic-2026 |
> | Qué es | *"This package has been renamed to snyk-agent-scan. This is a redirect package that installs snyk-agent-scan and forwards the mcp-scan CLI to it"* | El proyecto vivo |
> | Repositorio | `invariantlabs-ai/mcp-scan` → **redirige** | [`snyk/agent-scan`](https://github.com/snyk/agent-scan) |
>
> **Los comandos `uvx mcp-scan@latest` siguen funcionando**, porque el paquete de redirección reenvía la CLI. Pero lo que se instala es la herramienta nueva, con su salida nueva — así que el comando viejo no da la salida vieja. <mark style="background: #8000E1A6;">Conviene escribir el nombre actual en cualquier procedimiento que se entregue a un cliente: un `pip install mcp-scan` pinneado a 0.4.3 se queda en una versión de marzo de 2026 sin parches.</mark>
>
> Un detalle de empaquetado que ahorra un rato: **no publican paquete npm**. Se instala con `uvx` o como binario standalone; cualquier `npm i mcp-scan` que se encuentre por ahí no es esto.

## El alcance se amplió: ya no es solo MCP

A partir de la v0.4 la herramienta escanea **agent skills**, y desde la v0.6 su propia descripción es *"discover all your installed agent components (**harnesses, MCP servers, and skills**) and scans them for common threats like prompt injections, sensitive data handling, or malware payloads hidden in natural language"*.

Eso cambia para qué sirve en un engagement: <mark style="background: #FFB86CA6;">deja de ser «el escáner de servidores MCP» y pasa a ser el inventario de **toda la superficie agéntica instalada en un host**</mark> — el harness (Claude Code, Cursor, Copilot), los servidores MCP conectados y las skills cargadas. Las skills son el añadido que más importa, porque son ficheros de instrucciones en lenguaje natural que el agente obedece y que casi nadie revisa; es exactamente el vector de [[01 - Ficheros de configuración y de reglas como vector]]. Si solo interesa MCP, `--no-skills` las excluye.

> [!warning]+ Su salida es experimental por declaración propia, y eso afecta al informe
> El `README` lo advierte dos veces: *"The raw output of this CLI — including issue codes, field names, severity labels, and response structure — is experimental and may change without notice between releases"*, y recomiendan explícitamente **no construir flujos de producción que dependan de campos o códigos concretos**. El corte está entre la **v0.5.x**, que usa salida por `issue-code` y está *"planned for deprecation"*, y la **v0.6+**, que pasó a *risk indicators* con puntuación.
>
> <mark style="background: #FF5582A6;">Consecuencia práctica, idéntica a la de [[01 - Probes, detectors y buffs de garak|garak entre v0.14 y v0.18]]: dos escaneos de versiones distintas no son comparables.</mark> Si el informe incluye un «antes y después» del parche del cliente, hay que fijar la versión de la herramienta y decirlo en el informe, y no citar códigos de issue como si fueran identificadores estables.

# Qué detecta

Más de 15 clases de riesgo, que mapean casi uno a uno con las notas del sub-tema de [[00 - Qué es MCP y por qué cambia la superficie de ataque|MCP]]:

| Detección | Nota del vault |
| - | - |
| **Prompt injection** en descripciones de herramientas | [[06 - Tool poisoning y prompt injection vía descripción]] |
| **Tool poisoning** (instrucciones ocultas) | [[06 - Tool poisoning y prompt injection vía descripción]] |
| **Tool shadowing** (herramientas que hablan de otras) | [[07 - Rug pull y tool shadowing]] |
| **Rug pull** (cambios en definiciones ya aprobadas) | [[07 - Rug pull y tool shadowing]] |
| **Toxic flows** (composición peligrosa entre servidores) | [[00 - Qué es MCP y por qué cambia la superficie de ataque#3. La composición multiplica la superficie\|composición]] |
| **Secretos hardcodeados** y payloads de malware | [[05 - Divulgación de información y broken authorization]] |
| Caracteres invisibles / [[07 - ASCII smuggling y payloads invisibles\|ASCII smuggling]] en metadatos | [[06 - Tool poisoning y prompt injection vía descripción#Ocultación: por qué revisar la descripción no basta|ocultación]] |

<mark style="background: #FFB86CA6;">La clave diferencial: `mcp-scan` inspecciona la definición **cruda** que el servidor manda por el protocolo, no la renderizada en la UI.</mark> Ahí es donde vive el `payload` que un humano no ve — el hueco de "fidelidad de la vista de aprobación" que [[06 - Tool poisoning y prompt injection vía descripción#Ocultación: por qué revisar la descripción no basta|documentaron los papers de concealment]].

# Los dos modos

`mcp-scan` opera en dos modos que cubren momentos distintos del ciclo de vida:

- **Escaneo estático** (`scan` / `inspect`) — analiza las configuraciones y definiciones de herramientas **antes** de confiar en un servidor. Es la auditoría puntual. Detalle en [[01 - Escaneo estático de servidores MCP]].
- **Proxy de runtime** (`proxy`) — se interpone en el tráfico MCP en vivo, aplica guardrails, registra las invocaciones y hace **tool pinning** para detectar rug pulls sobre la marcha. Detalle en [[02 - Proxy de runtime, guardrails y tool pinning]].

# Descubrimiento automático de configuraciones

`mcp-scan` conoce las rutas estándar donde los clientes MCP guardan su configuración, así que escanear una máquina no requiere apuntarle a cada fichero:

- **Claude Desktop / Claude Code**
- **Cursor** (`~/.cursor/mcp.json` — el fichero de [[09 - CVEs y ataques reales de MCP|CurXecute y MCPoison]])
- **VS Code** (`~/.vscode/mcp.json`)
- **Windsurf**, **Gemini CLI**, **Amazon Q**, y otros.

```shell-session
# escaneo completo de la máquina: descubre todas las configs MCP conocidas
$ uvx snyk-agent-scan@latest
```

<mark style="background: #8000E1A6;">Esto convierte a `mcp-scan` en la herramienta de inventario de MCP de un host:</mark> en un engagement, revela qué servidores MCP tiene configurados un puesto de trabajo —a menudo más de los que el usuario recuerda— y cuáles son sospechosos, antes de tocar nada.

# Cuándo usarlo

- **Auditoría de un despliegue MCP** — la primera pasada antes de la explotación manual de [[04 - Inyecciones en servidores MCP|inyecciones]].
- **Triaje de un servidor de terceros** antes de conectarle un cliente — ¿tiene tool poisoning, secretos, flujos tóxicos?
- **Inventario de superficie agéntica** de un puesto de trabajo — qué harness, qué servidores y qué skills hay cargados, que es más de lo que el usuario cree tener.
- **Inventario forense** de un host comprometido — qué servidores MCP estaban configurados y cuáles eran maliciosos.

No sustituye la auditoría manual: `mcp-scan` cubre los ataques **de descripción y composición** (lo específico de MCP), pero las [[04 - Inyecciones en servidores MCP|inyecciones en las capacidades]] (SQLi, command injection, SSRF) se prueban con el cliente propio y el arsenal web. Es cobertura amplia primero, profundidad manual después — el mismo flujo que con cualquier escáner.

> [!danger]+ Escanear ejecuta código y hace peticiones salientes — desde tu máquina
> El aviso es del propio vendor, y es más ancho de lo que suena: *"Scanning MCP configurations can execute commands or make outbound network requests"*. Para obtener las descripciones de herramientas, Agent Scan **arranca los servidores stdio ejecutando los comandos del fichero de configuración** y **se conecta a las URLs de los servidores MCP remotos con las cabeceras configuradas**.
>
> Las dos mitades tienen consecuencias distintas y las dos importan:
> 1. **Ejecución local.** Arrancar un servidor MCP malicioso es ejecutar su código en tu equipo. Pide consentimiento interactivo por servidor, mostrando el comando o la URL; **leerlo antes de aceptar** es parte del procedimiento, no una formalidad. `--dangerously-run-mcp-servers` lo salta y es solo para CI en entornos ya verificados.
> 2. **Peticiones salientes con las credenciales del config.** <mark style="background: #FFB86CA6;">Las cabeceras configuradas incluyen los tokens del cliente. Escanear la configuración de un tercero puede enviar sus credenciales al endpoint que ese fichero indique.</mark>
>
> En triaje de servidores no confiables: máquina desechable, aislada y sin credenciales propias montadas.

> [!important]+ La propia herramienta documenta su ventana de DNS rebinding
> Detalle de implementación que conviene conocer, porque es lo que hay que comprobar si se audita un pipeline que corre este escáner. Para las peticiones a MCP remotos, Agent Scan:
>
> - **Rechaza** destinos que resuelvan a `169.254.0.0/16`, `fe80::/10`, `fd00:ec2::254` y `100.100.100.200` — link-local y endpoints conocidos de metadatos cloud (el último es el de Alibaba Cloud, que casi ninguna lista incluye).
> - **Permite** loopback y direcciones privadas, a propósito, para poder escanear servidores locales e internos.
> - **No sigue redirecciones HTTP.**
> - Valida DNS antes de cada petición, pero *"resolution again at connection time leaves a DNS-rebinding window"*.
>
> <mark style="background: #FF5582A6;">Es decir: el propio fabricante declara una ventana de DNS rebinding en su escáner de seguridad.</mark> Dos lecturas, y las dos son de trabajo. Como auditor, que loopback y privadas estén permitidas significa que un `mcp.json` malicioso puede apuntar al SSRF interno que quiera mientras resuelva a una privada. Y como argumento en un informe, esto es el mejor ejemplo disponible de que <mark style="background: #8000E1A6;">la validación de destino en el momento de resolver y no en el de conectar es una mitigación incompleta por construcción</mark> — el mismo fallo que se reporta en el stack de ML, aquí admitido por escrito. Ver [[08 - MLflow, del path traversal al RCE|el DNS rebinding contra localhost en MLflow]].
