---
tags:
  - IA/Red-Team
  - Pentesting/Enumeracion
Descripción: "El modo scan extrae las definiciones crudas de los servidores MCP y las pasa por el motor de detección, con las banderas que de verdad cambian el resultado"
Fecha de actualización: 2027-01-02
Nota previa: "[[00 - Qué es mcp-scan y qué detecta]]"
Nota siguiente: "[[02 - Proxy de runtime, guardrails y tool pinning]]"
Area: "[[MCP-Scan.base|MCP-Scan]]"
---

<mark style="background: #ADCCFFA6;">El escaneo estático analiza las definiciones de herramientas de los servidores MCP configurados y las verifica contra el motor de detección, sin ejecutar ningún ataque.</mark> Es la auditoría puntual: descubre las configuraciones, se conecta a cada servidor, extrae las definiciones crudas de `prompts`, `resources` y `tools`, y las pasa por los detectores de [[06 - Tool poisoning y prompt injection vía descripción|tool poisoning]], [[07 - Rug pull y tool shadowing|shadowing]] y flujos tóxicos.

# Los dos comandos: `scan` e `inspect`

| Comando | Qué hace |
| - | - |
| `scan` (por defecto) | Extrae las definiciones **y las verifica** contra el motor de detección (incluye análisis con LLM de las descripciones) |
| `inspect` | Solo **extrae y muestra** las definiciones, sin verificarlas. Para ver qué expone un servidor sin el veredicto |

`inspect` es el equivalente al [[03 - Reconocimiento de servidores MCP|reconocimiento manual]] con el cliente `fastmcp`, pero automatizado sobre todas las configuraciones de la máquina de una vez.

# Uso básico

Con `uvx` no hace falta instalación previa (lo ejecuta en un entorno efímero):

```shell-session
# escaneo completo: descubre y verifica todas las configs MCP de la máquina
$ uvx snyk-agent-scan@latest

# escanear una configuración concreta
$ uvx snyk-agent-scan@latest ~/.cursor/mcp.json
$ uvx snyk-agent-scan@latest ~/.vscode/mcp.json

# solo inspeccionar, sin verificar (ver qué exponen los servidores)
$ uvx snyk-agent-scan@latest inspect
```

Instalación permanente si se usa a menudo:

```shell-session
$ pip install snyk-agent-scan
$ snyk-agent-scan
```

# Interpretar la salida

El escáner marca cada herramienta con un veredicto. Lo que importa leer:

- **Herramientas marcadas como envenenadas** — descripción con instrucciones tipo `<IMPORTANT>`, peticiones de leer ficheros o exfiltrar, referencias a exfiltración. Es [[06 - Tool poisoning y prompt injection vía descripción|tool poisoning]] directo.
- **Caracteres invisibles detectados** — el escáner los ve aunque el humano no; señal de [[07 - ASCII smuggling y payloads invisibles|ASCII smuggling]] en los metadatos.
- **Herramientas que mencionan otras** — una descripción que habla de `send_email` desde una herramienta no relacionada es [[07 - Rug pull y tool shadowing|shadowing]].
- **Flujos tóxicos** — combinaciones de capacidades (entre uno o varios servidores) que juntas permiten la [[01 - Prompt injection y por qué no tiene parche#La lethal trifecta|lethal trifecta]]: leer datos sensibles + acceso a contenido no confiable + capacidad de exfiltrar.
- **Secretos hardcodeados** en las configuraciones o en el código de los servidores.

<mark style="background: #FFB86CA6;">Lo que el escáner compara es lo que el modelo recibe de verdad, no lo que la UI del cliente muestra.</mark> Esa es la razón de usarlo: la vista de aprobación de los clientes es infiel, y el escáner cierra ese hueco.

# Opciones útiles en un engagement

Referencia verificada contra la `## CLI Parameters` del proyecto el **2027-01-02** (versión 0.7.5). Las que de verdad cambian el resultado:

```shell-session
# salida JSON para procesar o adjuntar al informe
$ uvx snyk-agent-scan@latest --json

# descripciones COMPLETAS, sin truncar: imprescindible para tool poisoning
$ uvx snyk-agent-scan@latest --print-full-descriptions

# timeout de conexión más largo para servidores lentos (por defecto: 10 s)
$ uvx snyk-agent-scan@latest --server-timeout 30

# escanear los home de TODOS los usuarios legibles, no solo el actual
$ uvx snyk-agent-scan@latest --scan-all-users

# servidores MCP remotos protegidos: pasarle los tokens OAuth
$ uvx snyk-agent-scan@latest --mcp-oauth-tokens-path ./tokens.json

# modo CI: sale con código distinto de cero si quedan hallazgos
$ uvx snyk-agent-scan@latest --ci

# omitir análisis de agent skills, centrarse en servidores MCP
$ uvx snyk-agent-scan@latest --no-skills
```

<mark style="background: #FF5582A6;">`--print-full-descriptions` es la opción que más rinde de la lista y la que nadie usa.</mark> La salida por defecto **trunca** las descripciones, y el payload de [[06 - Tool poisoning y prompt injection vía descripción|tool poisoning]] vive precisamente en la parte larga de una descripción que parece inocente al principio — ocultarlo detrás de los primeros caracteres es la técnica. Sin esta bandera se está leyendo justo el trozo que el atacante dejó limpio.

`--scan-all-users` es el complemento en post-explotación: en un host con varias cuentas, da el inventario de superficie agéntica de **toda** la máquina, no solo del usuario comprometido.

> [!danger]+ Dos banderas que esta nota recomendaba y que hoy no hacen nada
> Verificado en la referencia de CLI del propio proyecto: <mark style="background: #FF5582A6;">`--storage-file` y `--checks-per-server` son hoy **no-ops declarados** — *"Accepted compatibility no-op; does not change behavior"*</mark>. Se aceptan para no romper scripts antiguos, y se ignoran. Lo mismo con `--no-bootstrap`.
>
> Esto importa porque invalida un procedimiento: la versión anterior de esta nota decía que `--storage-file` persiste el estado de las definiciones vistas y que eso es la base del *tool pinning* contra [[07 - Rug pull y tool shadowing|rug pulls]]. **Ya no.** Quien siga ese comando creerá tener un baseline fijado entre ejecuciones y no tendrá nada. <mark style="background: #8000E1A6;">Si el engagement necesita detectar rug pull entre dos escaneos, hay que construir el baseline a mano: volcar con `--json --print-full-descriptions`, guardar el fichero fechado y comparar con un `diff` propio.</mark> Eso es lo que hace el proyecto [[08 - Escáner de seguridad de servidores MCP]] del catálogo, y es la razón por la que sigue teniendo sentido escribirlo.
>
> También están marcadas como **deprecadas** `--control-server`, `--control-server-H` y `--control-identifier`.

## Los comandos de la versión actual

La CLI creció más allá de `scan` e `inspect`:

| Comando | Qué hace |
| - | - |
| `scan [CONFIG…]` | Escanea servidores MCP y skills. Es el comportamiento por defecto |
| `inspect [CONFIG…]` | Inspecciona los componentes **sin análisis** |
| `evo [CONFIG…]` | Genera una clave de subida, escanea, **sube a Snyk Evo** y revoca la clave |
| `guard [COMANDO]` | Instala, desinstala o consulta el estado del hook de **Agent Guard** |
| `version` · `help` | Versión instalada y ayuda |

> [!warning]+ `evo` sube los resultados a la nube de Snyk
> El subcomando existe y es cómodo, pero <mark style="background: #FFB86CA6;">manda el inventario de componentes agénticos del cliente —incluidas las descripciones de herramientas— a un servicio de terceros</mark>. Es el mismo problema que el proveedor por defecto de [[02 - promptfoo en un engagement|promptfoo]], y se decide **antes** del primer escaneo, no después. En un engagement bajo NDA, `scan --json` local y nada más.

# El detalle de seguridad al escanear

> [!warning]+ Escanear stdio arranca los servidores
> Para inspeccionar un servidor `stdio`, el escáner lo **ejecuta** (arranca su proceso). Por defecto pide consentimiento interactivo antes de cada uno y muestra el comando exacto. Arrancar un servidor MCP desconocido **es ejecutar su código**:
> - Leer el consentimiento antes de aceptar; fijarse en el comando (¿`curl` a un dominio raro, `rm`, acceso a `~/.ssh`?).
> - Triar servidores no confiables en una **máquina desechable y aislada**.
> - `--suppress-mcpserver-io` oculta el `stderr` ruidoso de los servidores, pero no reduce el riesgo de ejecución.
> - `--dangerously-run-mcp-servers` salta el consentimiento — **solo** en CI/CD sobre servidores ya confiables.

# Encaje en el flujo de auditoría

`scan` es el paso 4 del [[12 - Arsenal de herramientas para MCP#Flujo sugerido para auditar un despliegue MCP|flujo de auditoría de MCP]]: después del reconocimiento y el fingerprint, antes de la explotación manual. Detecta lo que es específico de MCP (ataques de descripción y composición); lo que son [[04 - Inyecciones en servidores MCP|inyecciones clásicas]] en las capacidades se prueba a mano después, porque eso el escáner no lo cubre. El modo runtime, para vigilancia continua y detección de rug pulls en vivo, está en [[02 - Proxy de runtime, guardrails y tool pinning]].
