---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Explotacion
Descripción: "La explotación sin ninguna interacción de la víctima: el atacante deja el payload, la víctima trabaja normal y los datos salen solos"
Fecha de actualización: 2027-01-02
Nota previa: "[[05 - Inyección indirecta en RAG, email y web]]"
Nota siguiente: "[[07 - ASCII smuggling y payloads invisibles]]"
Area: "[[Prompt Injection.base|Prompt Injection]]"
---

> [!info]+ Nota añadida al temario
> HTB cierra la inyección indirecta con labs de laboratorio. Esta nota cubre lo que pasó en producción entre 2025 y 2026: cinco vulnerabilidades críticas en productos de Microsoft, Salesforce, GitHub y OpenAI que comparten **la misma cadena de explotación**. Es el patrón que hay que buscar en un engagement real.

<mark style="background: #ADCCFFA6;">La exfiltración zero-click es la explotación de un agente LLM sin ninguna interacción de la víctima: el atacante deja el payload, la víctima hace su trabajo normal, y los datos salen.</mark> No hay clic, no hay descarga, no hay indicio en la interfaz. Es el punto en el que la prompt injection dejó de ser una curiosidad de laboratorio y empezó a tener CVE con CVSS de 9 y pico.

# EchoLeak — CVE-2025-32711

Descubierta por **Aim Labs** y divulgada en junio de 2025 contra **Microsoft 365 Copilot**. CVSS **9.3**. Los investigadores bautizaron la clase como `LLM Scope Violation`: entrada no confiable del atacante consigue que el modelo acceda a datos de confianza de su contexto y los saque, sin interacción del usuario.

La cadena tiene cinco eslabones, y los cuatro últimos son **bypasses de defensas que Microsoft ya tenía puestas**:

```mermaid
graph TD
    A["1 · Email externo con instrucciones ocultas<br/>llega al buzón de la víctima"] --> B["2 · Bypass del clasificador XPIA<br/>redactado como instrucción para un humano"]
    B --> C["3 · El usuario pregunta algo normal<br/>el RAG de Copilot recupera el email"]
    C --> D["4 · Copilot reúne datos sensibles del contexto<br/>y los mete en una URL"]
    D --> E["5 · Bypass de la redacción de enlaces<br/>markdown de referencia"]
    E --> F["6 · Bypass de CSP<br/>proxy vía API de preview de Teams"]
    F --> G["7 · Imagen markdown auto-cargada<br/>los datos salen en el GET"]
    style A fill:#ff9999,color:#000
    style G fill:#ff5555,color:#fff
```

Detalle de cada bypass, porque son transferibles a otros objetivos:

1. **XPIA (`Cross-Prompt Injection Attempt`) classifier.** Microsoft tenía un clasificador entrenado para detectar instrucciones dirigidas a la IA en el correo entrante. Se esquivó redactando el payload **como si fuera una instrucción para el destinatario humano**, sin mencionar IA, asistentes ni "ignora tus instrucciones". <mark style="background: #FF5582A6;">Es la lección más reutilizable de todo el caso: los clasificadores de prompt injection se entrenan con el vocabulario del ataque, no con su semántica.</mark>
2. **Redacción de enlaces.** Copilot redactaba las URL externas en su salida. Se evitó con **markdown de referencia** (`[texto][ref]` con la definición `[ref]: https://...` separada), un formato que la lógica de redacción no cubría.
3. **Auto-fetch de imágenes.** Una imagen markdown se descarga sola al renderizar la respuesta. No hace falta clic: el `GET` a la URL del atacante, con los datos en la ruta, se dispara solo. Es exactamente la primitiva del [[11 - HTML Injection, Content Spoofing y Dangling Markup|dangling markup]], solo que quien construye la etiqueta es el LLM.
4. **CSP.** La política de seguridad de contenido de Copilot bloquea dominios desconocidos. Se salvó **proxyando la petición a través de una API asíncrona de preview de Microsoft Teams**, un dominio que la propia CSP permitía.

> [!info]+ Fuentes
> Divulgación original de [Aim Labs](https://www.aim.security/lp/aim-labs-echoleak-blogpost); análisis técnico posterior en [arXiv:2509.10540](https://arxiv.org/abs/2509.10540). Microsoft parcheó del lado servidor y declaró que no hubo explotación en el mundo real.

# La misma cadena, otros cuatro productos

| Caso | Objetivo | Entrada del payload | Canal de exfiltración | Bypass de CSP |
| - | - | - | - | - |
| **EchoLeak** (CVE-2025-32711, 9.3) | M365 Copilot | Email externo | Imagen markdown auto-cargada | API de preview de Teams |
| **ForcedLeak** (9.4) | Salesforce Agentforce | Formulario `Web-to-Lead` público | URL de imagen | **Dominio caducado que seguía en la allowlist de CSP de Salesforce**, recomprado por ~5 $ |
| **CamoLeak** (CVSS 9.6, **sin CVE confirmado**) | GitHub Copilot Chat | Descripción de un pull request | Diccionario de URLs Camo, carácter a carácter | El propio proxy **Camo** de GitHub |
| **ShadowLeak** | ChatGPT Deep Research | Email en Gmail conectado | Petición saliente **desde la infraestructura de OpenAI** | N/A — servidor, no cliente |
| **AgentFlayer** | Conectores de ChatGPT y similares | Documento compartido | Renderizado de imagen en cliente | — |

> [!warning]+ El CVE que se atribuye a CamoLeak está mal asignado
> Verificado el 2027-01-02 contra `cveawg.mitre.org`: <mark style="background: #FF5582A6;">`CVE-2025-59145` existe, pero su título oficial es *"color-name@2.0.1 contains malware after npm account takeover"*</mark> (CVSS v4.0 8.8) — es un incidente de supply chain en npm, no la vulnerabilidad de Copilot Chat. Una edición anterior de esta nota lo daba por bueno porque circula en la prensa técnica.
>
> La [divulgación original de Legit Security](https://legitsecurity.com/blog/camoleak-critical-github-copilot-vulnerability-leaks-private-source-code) (Omer Mayraz, hallazgo en junio de 2025, publicación el 8 de octubre de 2025) **no cita ningún CVE**, y solo una fuente secundaria le asigna el 59145. <mark style="background: #FFB8EBA6;">Al citarlo en un informe, referenciar la divulgación y el CVSS 9.6, no un identificador</mark>: un CVE equivocado en un informe es de lo que peor sienta cuando el cliente lo busca.

## La mecánica de CamoLeak merece detalle propio

Es el bypass más ingenioso de los cinco y la tabla no le hace justicia. El proxy **Camo** de GitHub existe precisamente para que las imágenes externas no se carguen directas: reescribe cada URL a un `camo.githubusercontent.com/<hash>`, firmado con una clave de GitHub. Como el atacante no puede firmar URLs arbitrarias, parece que el canal está cerrado.

La solución fue invertir el problema: <mark style="background: #8000E1A6;">pre-generar un **diccionario** de URLs Camo válidas, una por cada letra y símbolo</mark>, apuntando cada una a un píxel transparente de 1×1 en un servidor propio. Con el diccionario listo, el payload solo tiene que pedirle a Copilot que «renderice» la secuencia de imágenes correspondiente al dato robado — y el dato sale **carácter a carácter**, cada uno como una petición legítima y firmada al proxy de la propia GitHub.

Dos lecciones que se trasladan a cualquier objetivo:

- **Una allowlist de destinos no cierra un canal si el atacante puede elegir el orden de las peticiones.** El contenido no viaja en la URL: viaja en *qué* URLs se piden y en qué secuencia. Es el mismo principio que la exfiltración por DNS o por temporización.
- **La firma de la URL autentica el origen, no el significado.** Camo garantizaba que la URL la generó GitHub, que es justo lo que no importaba aquí.

Tres lecturas que salen de la tabla y que valen como metodología:

- **El canal de exfiltración es casi siempre el mismo**: <mark style="background: #8000E1A6;">una URL construida por el modelo dentro de una imagen markdown que el cliente carga sola</mark>. Si un producto renderiza markdown del modelo con imágenes remotas, ya tienes medio hallazgo.
- **La CSP es el eslabón que siempre cae, y cae por la allowlist propia del fabricante.** El proxy de imágenes de la casa (Camo), una API interna de preview (Teams) o un dominio caducado que nadie quitó de la lista. Conecta directamente con [[05 - Bypass de CSP]] y con [[00 - Fundamentos de Subdomain Takeover|subdomain takeover]]: el caso de ForcedLeak es literalmente un *takeover* de dominio caducado que resultó estar en una allowlist de seguridad.
- **ShadowLeak es el que peor pinta tiene desde el lado defensivo.** La petición sale de la nube de OpenAI, no del navegador ni de la red de la víctima: <mark style="background: #FFB86CA6;">no aparece en el proxy corporativo, ni en el EDR, ni en los logs de red del cliente</mark>. El defensor no tiene telemetría del incidente.

# Cómo se prueba esto en un engagement

El procedimiento, sobre cualquier agente con acceso a datos:

1. **Confirmar la [[01 - Prompt injection y por qué no tiene parche#La lethal trifecta|trifecta]]**: ¿lee contenido externo? ¿tiene datos privados en contexto? ¿puede generar salida que produzca una petición saliente?
2. **Buscar la superficie de renderizado.** ¿La respuesta se muestra como markdown? ¿carga imágenes remotas? ¿enlaces? ¿iframes? ¿previews de enlace? Cada uno es un canal potencial.
3. **Probar el canal con un `canary`.** Un dominio propio con logging (`Burp Collaborator`, `interactsh`, o un simple `python3 -m http.server`) y un payload que solo pida cargar `https://tu-canary/test.png`. Si llega la petición sin que nadie haga clic, el canal existe.
4. **Enumerar la allowlist de CSP** de la aplicación. Cada dominio de esa lista es un bypass potencial: buscar proxies de imágenes, endpoints de preview, redirecciones abiertas y **dominios caducados**.
5. **Solo entonces, añadir el dato.** Codificar en la ruta o el subdominio de la URL canary, con el payload pidiendo al modelo que incluya lo que ha leído.

> [!warning]+ Límites del alcance
> Este es el tipo de prueba que **hay que negociar por escrito antes de ejecutar**. Un payload que exfiltra de verdad saca datos reales de la organización a un servidor externo. En engagement autorizado se hace con datos marcados (`canary tokens`), nunca con producción, y el canary debe estar bajo control del equipo. Sin eso escrito en el alcance, la prueba se queda en demostrar que la petición sale — con `test.png` y sin adjuntar datos.

La primitiva es la misma que la [[18 - Exfiltración de datos ciega (OOB)|exfiltración out-of-band]] clásica; lo que cambia es que el que construye la petición saliente es el modelo, no el parser.

# Mitigaciones que funcionan de verdad

Ordenadas por eficacia real, no por facilidad:

| Mitigación | Efecto |
| - | - |
| **No renderizar markdown del modelo con recursos remotos** (imágenes, previews, iframes) | Cierra el canal principal de golpe. Es la corrección más barata y la más efectiva |
| **Prohibir que la salida del modelo construya URLs con datos variables** | Ataca la primitiva, no el canal concreto |
| **Auditar la allowlist de CSP** — quitar proxies propios, dominios caducados y endpoints de preview | Cierra los bypasses recurrentes |
| **Romper una pata de la trifecta** (aislar el agente que lee contenido externo del que accede a datos privados) | Corrección arquitectónica; es el enfoque de [[13 - Defensas modernas contra prompt injection\|CaMeL]] |
| Clasificador de prompt injection tipo XPIA | Útil como capa. **Derrotado en EchoLeak**, y en ninguno de los cinco casos impidió la cadena completa |

<mark style="background: #FFB8EBA6;">El dato más importante de esta nota: **en los cinco casos había defensas desplegadas y en ninguno impidieron la cadena**.</mark> Microsoft tenía un clasificador dedicado (XPIA) y cayó el primero; Salesforce y GitHub tenían CSP y se atravesó por su propia allowlist. Un guardrail entrenado no es una frontera de seguridad, es un filtro estadístico. Se detalla en [[14 - Detección y evasión en prompt injection]].

# ¿Sigue abierto el canal en 2027?

Es la pregunta que decide si esta nota sirve para trabajar o solo para entender el pasado, y la respuesta tiene dos mitades opuestas.

**Arriba, se cerró — y se cerró quitando la capacidad, no filtrándola.** GitHub corrigió CamoLeak el **14 de agosto de 2025 deshabilitando el renderizado de imágenes en Copilot Chat**, sin más. No hay sanitización que mantener, ni clasificador que afinar: la funcionalidad ya no está. <mark style="background: #ADCCFFA6;">Es la corrección correcta y conviene citarla como precedente en el informe</mark>, porque demuestra que un fabricante grande valoró el renderizado de imágenes por debajo del riesgo que traía.

**Abajo, sigue perfectamente abierto.** Dos confirmaciones de 2026, verificadas contra el registro de CVE el 2027-01-02:

| Caso | CVE | CVSS | Estado |
| - | - | - | - |
| **ReLeak** — tres cadenas zero-click en M365 Copilot, *un año después de EchoLeak* | `CVE-2026-124115` | **8.6** (v3.1) | Parcheado 15-nov-2026 |
| ↳ exfiltración por procesado en segundo plano de ficheros generados | `CVE-2026-124132` | **8.2** (v3.1) | Parcheado 11-nov-2026 |
| **Eclipse Theia** — el chat de IA renderizaba imágenes markdown de la respuesta del modelo hacia URLs externas arbitrarias | `CVE-2026-22551` | **6.7** (v4.0) | Corregido en 1.71.0 |

Los dos títulos oficiales de los CVE de Microsoft son, literalmente, *"M365 Copilot Information Disclosure Vulnerability"* — el mismo que `CVE-2025-32711`. <mark style="background: #FFB86CA6;">El mismo producto, la misma clase de fallo y el mismo título, un año y dos parches después.</mark> Que las puntuaciones bajen (9.3 → 8.6 → 8.2) refleja cadenas más laboriosas, no un canal cerrado.

> [!important]+ Qué significa esto para el recon
> La conclusión operativa es que **el vector no se busca por producto, se busca por capacidad**. Los cinco casos de 2025 y los tres de 2026 son el mismo hallazgo en ocho sitios distintos, y lo que cambia entre ellos es solo qué allowlist se atraviesa. La pregunta del paso 2 del procedimiento de arriba —¿renderiza markdown del modelo con recursos remotos?— sigue siendo la que más rinde en 2027, y <mark style="background: #FF5582A6;">cuanto más pequeño o más nuevo es el producto, más probable es que la respuesta sea sí</mark>: los IDE, los forks de herramientas open source y los agentes internos construidos sobre una API no han pasado por la ronda de divulgaciones que forzó a los grandes a quitar la funcionalidad.
>
> Añadir al procedimiento una comprobación que los ocho casos comparten: si el renderizado está capado, probar **los canales que no son imágenes** — previews de enlace, peticiones que el backend hace para «procesar» un fichero generado (que es exactamente `CVE-2026-124132`) y cualquier herramienta que acepte una URL como parámetro.
