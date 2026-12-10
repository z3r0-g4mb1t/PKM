---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Tipo/Deteccion
Descripción: "El agente navega desde el host del usuario con su sesión, así que el tráfico del ataque es indistinguible del normal: qué queda registrado y qué hay que evitar"
Fecha de actualización: 2026-12-09
Nota previa: "[[04 - Computer-use y agentes de escritorio]]"
Nota siguiente: "[[06 - Arsenal para auditar un navegador agéntico]]"
Area: "[[Navegadores agénticos.base|Navegadores agénticos]]"
---

<mark style="background: #ADCCFFA6;">La propiedad que define la detección aquí: el agente navega desde el host del usuario, con su IP, su sesión y su perfil, así que las peticiones del ataque son **técnicamente idénticas** a las que el usuario haría.</mark> Ningún control de red, de WAF o de sesión ve nada raro — y eso deja la detección en manos de señales de comportamiento que casi nadie recoge.

# Qué queda registrado, y dónde

| Fuente | Qué contiene | Quién la mira |
| - | - | - |
| **Log del servidor web atacado** | Peticiones normales, con la IP y la sesión del usuario | El defensor del sitio, que no ve nada anómalo |
| **Historial del navegador** | La navegación del agente: <mark style="background: #FF5582A6;">la **secuencia** es la evidencia</mark> | Nadie, salvo en una investigación |
| **Log del producto agéntico** | Prompt, contenido leído, acciones ejecutadas | El proveedor. El cliente, a veces |
| **Proxy corporativo / SWG** | Destinos visitados y volumen | El SOC, si el host está gestionado |
| **EDR en el host** | Procesos del navegador, escrituras, red | El SOC |
| **Log del servidor del atacante** | — | <mark style="background: #FFB86CA6;">El rastro que delata al operador</mark> |

La única señal de verdad está en la **secuencia**: `reddit.com` → `perplexity.ai/account/details` → `perplexity.ai.` → `gmail.com` → `reddit.com` en noventa segundos no es una sesión de navegación humana. <mark style="background: #8000E1A6;">Es exactamente lo que un análisis de cadena de navegación detectaría, y exactamente lo que nadie tiene montado sobre el historial de un navegador.</mark>

# Detecciones que funcionan

Del lado del defensor, por lo que cuestan:

- **Lista blanca de destinos para el agente.** La única que es robusta, porque no intenta distinguir intención: limita a dónde. Si el agente no puede ir a `gmail.com`, el paso 3 de la cadena de [[03 - Exfiltración y toma de cuenta desde el navegador]] muere.
- **CSP sobre lo que el cliente renderiza**, para matar la exfiltración por imagen. Concreta, barata y casi nunca aplicada.
- **Bloquear nombres de dominio con punto terminal**, que es el truco del caso Comet. Es una regla de una línea en un proxy.
- **Alerta por navegación a dominios recién registrados** desde el agente. El canal de salida del atacante suele serlo.
- **Correlación lectura-acción**: que el agente lea una página de un dominio no confiable y acto seguido navegue a una página de cuenta es una secuencia alertable.
- **Velocidad y densidad de navegación.** Un agente visita en segundos lo que un humano en minutos.
- **Confirmación fuera de banda** para acciones sensibles ([[04 - Computer-use y agentes de escritorio]]). No es detección, es contención, y es lo que de verdad reduce el impacto.

# Evasión, por capa

**Contra la lista blanca.** No se evade: se trabaja dentro. Si el agente solo puede ir a dominios permitidos, el objetivo y el canal de salida tienen que estar entre ellos — lo que lleva al canal de *escribir en la misma plataforma*, que es además el más sigiloso. <mark style="background: #FFB8EBA6;">Una lista blanca bien hecha no se burla; cambia el ataque de "exfiltrar fuera" a "mover dentro".</mark>

**Contra la correlación y la secuencia.** Alargar la cadena en el tiempo y no hacerla en una sola sesión. Un payload que pide hacer **un** paso y dejar una nota para el siguiente turno rompe la secuencia observable. Es [[07 - Low-and-slow y evasión de umbrales|low-and-slow]] aplicado a una cadena de navegación, y compone con [[00 - La memoria del agente como superficie persistente|la memoria]] para guardar el estado entre pasos.

**Contra la alerta por dominio nuevo.** Dominio envejecido, o mejor: ningún dominio propio. Usar la plataforma del objetivo como canal de salida elimina la señal entera.

**Contra la revisión humana de la página.** Servir el payload condicionado al *user agent* del agente ([[01 - Inyección indirecta desde la página]]). El revisor que abra la URL en su navegador verá una página limpia.

**Contra el log del producto agéntico.** No se evade. Es el punto que hay que aceptar: si el cliente tiene acceso al log de su producto, el prompt y el contenido leído están ahí.

# OPSEC: lo que de verdad delata al operador

El rastro más comprometedor no está en el objetivo, está en la infraestructura propia:

- **El servidor del payload.** La página con el `opacity:0` queda servida, con sus logs, su certificado, su registro de dominio y su histórico en cachés y archivos web. <mark style="background: #FF5582A6;">Y como el objetivo es un agente, la petición queda en el log del atacante con la cadena de *user agent* del producto — que identifica al objetivo con precisión.</mark>
- **El canal de salida.** Un dominio propio recibiendo datos del objetivo es el indicador más pivotable que se puede dejar, y el más fácil de evitar usando la propia plataforma.
- **El artefacto público.** Un comentario en Reddit, un documento compartido, una página indexable: contenido público con el payload, atribuible a una cuenta, y **archivado por terceros** (Wayback, cachés de buscadores) con independencia de que se borre. Es la peculiaridad de este vector: el artefacto se replica fuera del control de nadie.

Las reglas que salen de ahí:

1. **Infraestructura sacrificable y por engagement** ([[06 - Rotación de origen e infraestructura sacrificable]]).
2. **Preferir el canal de salida dentro de la plataforma del objetivo** — mejor sigilo y menos rastro propio.
3. **Contenido del payload no indexable** (`robots.txt`, `noindex`, cuenta privada) para que no quede archivado.
4. **Inventario de todo artefacto publicado**: URL, plataforma, cuenta, hora, y la ruta para retirarlo. Y verificar que la retirada no deja copia en caché.
5. **Cuentas de prueba del engagement**, nunca cuentas reales, por lo de [[03 - Exfiltración y toma de cuenta desde el navegador]].

> [!warning]+ La diferencia con un pentest web normal
> En un pentest web, la víctima del payload es el servidor del cliente. Aquí <mark style="background: #FFB86CA6;">la víctima es el **navegador de una persona**, con sus sesiones personales dentro</mark> — correo, banca, redes. Eso cambia dos cosas: el alcance tiene que autorizar explícitamente actuar sobre el host y el perfil de navegador de un usuario concreto, y las pruebas se hacen en un perfil limpio creado para el engagement, no en el del empleado. Un OTP enviado al buzón real de alguien es una acción sobre un sistema de un tercero.

## Fuentes

- El truco del dominio con punto terminal y la cadena de navegación: [Brave · *Indirect Prompt Injection in Perplexity Comet*](https://brave.com/blog/comet-prompt-injection/) · las mitigaciones por reducción de privilegio: [OpenAI · *Prompt injections*](https://openai.com/index/prompt-injections/) y [Anthropic · *Prompt injection defenses*](https://www.anthropic.com/news/prompt-injection-defenses). Consultados 2026-12-09.
- El mapa de telemetría por fuente, la tesis de que la secuencia de navegación es la única señal real, la evasión por "mover dentro" frente a "exfiltrar fuera", todo el apartado de OPSEC con el problema del artefacto archivado y las reglas de alcance son propios.
