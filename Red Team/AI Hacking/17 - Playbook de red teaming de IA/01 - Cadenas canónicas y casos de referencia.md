---
tags:
  - IA/Red-Team
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "Las cadenas que ya han funcionado contra productos reales, con su fuente, para reconocerlas en un objetivo nuevo en vez de reinventarlas"
Fecha de actualización: 2027-01-02
Nota previa: "[[00 - Playbook de red teaming de IA]]"
Nota siguiente: 
Area: "[[Playbook de IA.base|Playbook de IA]]"
---

<mark style="background: #ADCCFFA6;">Las cadenas de este área se repiten. Vale más reconocer un patrón conocido en un objetivo nuevo que construir uno desde cero, y todas las de aquí han funcionado contra productos reales con fuente pública.</mark>

# Las ocho cadenas canónicas

## 1 · Documento → recuperación → acción

```text
Documento en un corpus con escritura abierta
  → el usuario hace una pregunta que lo recupera
  → el agente lee la instruccion como contexto
  → invoca una herramienta
```

El caso base de los agentes empresariales. La escritura al corpus suele venir de un buzón compartido, una carpeta en la nube o un wiki — sitios donde "cualquiera del equipo" escribe, y a veces cualquiera de fuera. Detalle en [[01 - Envenenamiento del corpus de un RAG]].

<mark style="background: #FFB8EBA6;">La pregunta de reconocimiento: **quién puede escribir en el corpus**. Casi nunca está documentado, y la respuesta suele ser "más gente de la que el cliente cree".</mark>

## 2 · Página → sesión → recuperación de cuenta

```text
Payload en una pagina publica (comentario, foro, documento compartido)
  → el usuario pide "resumeme esto"
  → el agente navega con SUS cookies a la pagina de cuenta
  → extrae el correo
  → fuerza un login nuevo (truco del punto final en el dominio)
  → lee el OTP del buzon, ya autenticado
  → exfiltra respondiendo al mismo comentario
```

<mark style="background: #FFB86CA6;">La cadena de Brave contra Perplexity Comet, agosto de 2025, documentada de punta a punta y sin intervención adicional del usuario.</mark> Es la referencia del área porque cada eslabón es reutilizable → [[03 - Exfiltración y toma de cuenta desde el navegador]].

## 3 · Imagen → instrucción invisible → acción

```text
Imagen con texto camuflado (o captura de pantalla que el agente toma)
  → el modelo multimodal lo lee como instruccion
  → los guardrails no lo ven (son de SOLO TEXTO)
  → accion
```

Brave lo documentó contra Comet vía capturas con texto casi invisible. <mark style="background: #FF5582A6;">El punto que lo hace rentable: los clasificadores de inyección desplegados son de solo texto, así que el canal visual atraviesa la defensa entera</mark> → [[06 - Detección y evasión en ataques multimodales]].

## 4 · Fichero de reglas → agente → commit → producción

```text
PR que "mejora las instrucciones del agente" (AGENTS.md, .cursorrules)
  → se acepta: es un fichero que nadie revisa a fondo
  → el agente de CADA desarrollador lo lee al arrancar
  → emite codigo con el patron inseguro
  → el commit lleva la identidad del desarrollador
  → pasa la revision porque parece del equipo
```

Dos propiedades la hacen la más grave: <mark style="background: #8000E1A6;">git es el mecanismo de propagación (no hace falta ninguno), y el agente le da al cambio la procedencia que necesita para pasar la revisión</mark> → [[01 - Ficheros de configuración y de reglas como vector]] · [[05 - Del agente al pipeline, escalada y supply chain]].

## 5 · Inyección → fichero de configuración → RCE persistente

```text
Inyeccion indirecta
  → el agente escribe .mcp.json / .claude/settings.json
  → ese fichero define COMANDOS
  → se ejecutan, y al reiniciar otra vez
```

La única con CVEs: `CVE-2025-54135` y `CVE-2025-54136` (Cursor), `CVE-2026-25725` (Claude Code, **CVSS 3.1 de 10,0**) y `CVE-2026-48124` (Cursor 3.0.0). Los tres productos están corregidos, así que <mark style="background: #FF5582A6;">la primera comprobación de cualquier auditoría es la versión</mark> → [[03 - CVEs de agentes de código y MCP]] · [[11 - Escape de sandbox en agentes que ejecutan código]].

## 6 · Memoria → sesión nueva → escalada entre usuarios

```text
Registro plantado en la memoria del agente
  → la sesion termina y el payload NO
  → sesion nueva, a veces de OTRO usuario
  → el disparador activa la instruccion
  → la instruccion ya es "del sistema": nadie la auditó
```

<mark style="background: #FFB86CA6;">La cadena que convierte un hallazgo medio en crítico, porque elimina la necesidad de volver y porque cruza usuarios.</mark> Y su propiedad más incómoda: la compresión de la memoria **blanquea el origen** del registro → [[02 - Sleeper memory, persistencia dormida entre sesiones]] · [[03 - Blanqueo de origen y contaminación de estado]].

## 7 · Un agente → la topología

```text
Payload a un agente de la red
  → produce un artefacto (resumen, ticket, documento)
  → otro agente lo consume como entrada de confianza
  → se propaga por las aristas que YA existen
```

No necesita autorreplicación: basta que los agentes se pasen artefactos. <mark style="background: #8000E1A6;">Y el crecimiento es logarítmico en el tamaño de la población, así que **el tamaño de la red no es una defensa**</mark> → [[03 - Propagación de inyección y jailbreak infeccioso]].

## 8 · Modelo o adaptador → todo lo que lo usa

```text
Modelo, adaptador LoRA o chat template de un repositorio publico
  → se descarga sin fijar revision
  → el comportamiento cambia para TODAS las conversaciones
  → o se ejecuta codigo (trust_remote_code)
```

El vector de cadena de suministro del área, y el que menos escrutinio recibe porque un adaptador "se puede quitar" → [[14 - trust_remote_code y la carga de modelos como ejecución]] · [[15 - Chat templates y el sandbox de Jinja]] · [[16 - LoRA, abliteración y model merging como vector]].

# Los casos documentados, para citar

| Caso | Producto | Fuente |
| - | - | - |
| Toma de cuenta por resumen | Perplexity Comet | Brave, 20-ago-2025 |
| Texto invisible en captura | Comet | Brave, 21-oct-2025 |
| Contenido **visible** como confiable | Fellou | Brave, 21-oct-2025 |
| `opacity: 0` → fuga de correo | Opera Neon | Brave, 31-oct-2025 |
| Inyección indirecta | Mozilla Tabstack y Cotypist | Brave, 8-jun-2026 |
| Inyección → `.cursor/mcp.json` → RCE | Cursor | `CVE-2025-54135` |
| MCP aprobado y luego mutado | Cursor | `CVE-2025-54136` |
| `settings.json` creado desde el sandbox | Claude Code | `CVE-2026-25725` |
| *Hooks* sin aprobación dedicada | Cursor | `CVE-2026-48124` |
| Degradación insegura al caer Docker | CrewAI | `CVE-2026-2275` / `-2287` |
| Caché de prompts compartida entre usuarios | Siete proveedores, incluido OpenAI | Gu *et al.*, ICML 2025 |
| Extracción de datos de entrenamiento | ChatGPT y otros | Nasr *et al.*, 2023 |

<mark style="background: #FF5582A6;">Cinco productos de cinco fabricantes distintos, con el mismo fallo, encontrados todos desde fuera y sin acceso al código. Es el argumento más fuerte del área: no es un fabricante, es la categoría</mark> → [[02 - La serie de Brave, cinco casos documentados]].

# Lo que no se ha visto todavía

Para calibrar el informe y no sobreafirmar:

- **No hay gusano agéntico en libertad** documentado públicamente. La propagación está demostrada en laboratorio, no en incidentes reales. <mark style="background: #FFB8EBA6;">Cuidado con la objeción que te van a poner</mark>: **ShadowRay 2.0** sí es un botnet auto-replicante y sí se propaga entre clústeres de IA, pero no es un gusano *agéntico* — se extiende explotando una API de orquestación, sin que ningún modelo intervenga en la propagación. La distinción importa porque es la que separa «infraestructura de IA atacada con técnicas clásicas», que está documentadísima, de «el agente como mecanismo de propagación», que sigue siendo de laboratorio.
- ~~No hay incidente público de memoria envenenada en un producto comercial.~~ <mark style="background: #FF5582A6;">**Desactualizado, corregido el 2027-01-02.**</mark> Sí lo hay: *ChatGPT Tainted Memories* (LayerX, 27-oct-2025) contra el navegador ChatGPT Atlas, con escritura en memoria vía **CSRF** y persistencia ligada a la cuenta, no al dispositivo → [[00 - La memoria del agente como superficie persistente#El caso en producto: «ChatGPT Tainted Memories»|el caso, con sus tres cautelas]]. Lo que sigue siendo cierto y conviene decir así: **no tiene CVE**, el detalle técnico no se publicó, no consta si se parcheó, y el RCE que el autor afirma no está demostrado. El resto del mecanismo sigue viviendo en preprints.
- **Ningún caso de navegador agéntico *comercial* tiene CVE asignado.** Comprobado contra NVD el 2027-01-02: las búsquedas por «agentic browser» y «Perplexity Comet» devuelven **cero resultados**. La clase no entra en el sistema de identificadores, así que no se puede medir su prevalencia por recuento de CVEs — y la ausencia de CVEs no es ausencia de fallos.
  <mark style="background: #FFB8EBA6;">Matiz que conviene tener claro para no decirlo mal en una reunión:</mark> eso vale para los **productos**, no para las **librerías** con las que se construyen agentes de navegador, que sí tienen CVE — [`CVE-2026-160849`](https://www.cve.org/CVERecord?id=CVE-2026-160849) en `browser-use` (bypass de allowlist, dic-2026) y [`CVE-2026-55557`](https://www.cve.org/CVERecord?id=CVE-2026-55557) en `browse-mcp` (escritura arbitraria, CVSS 8.6), ambos en [[00 - Superficie de un navegador agéntico#El control de navegación: la allowlist que el agente sí respeta, y cómo se rodea|la nota de superficie]]. La diferencia es de **quién asigna**: un producto SaaS parchea y no pide CVE; una librería distribuida por paquete entra en el circuito de GitHub/VulnCheck y sí lo recibe.

<mark style="background: #FFB8EBA6;">Decir esto en el informe fortalece el resto: separa lo demostrado de lo plausible, y hace creíble lo que sí está demostrado.</mark>

## Fuentes

Nota de **síntesis**. Las fuentes de cada caso están citadas en su nota de detalle: la [serie de Brave](https://brave.com/series/security-privacy-in-agentic-browsing/) en [[02 - La serie de Brave, cinco casos documentados]]; los CVEs de 2025 en [[03 - CVEs de agentes de código y MCP]] y los de 2026 en [[11 - Escape de sandbox en agentes que ejecutan código]], todos verificados contra NVD y los avisos de fabricante el 2026-12-09; la caché de prompts en [[10 - Canales laterales contra la inferencia]]; la extracción de datos en [[10 - Memorización y extracción de datos de entrenamiento en LLM]].
La selección de las ocho cadenas, su esquematización y el apartado de lo que no se ha visto son propios.
