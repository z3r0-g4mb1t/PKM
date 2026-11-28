---
tags:
  - C2
  - Red-Team
  - Pentesting/Post-Explotacion
Descripción: "Payloads staged vs stageless, qué son el stager y las etapas stage 0/1/2, y por qué la elección condiciona tamaño, fiabilidad y detección"
Fecha de actualización: 2026-11-23
Nota previa: "[[02 - Canales y protocolos de C2]]"
Nota siguiente: "[[04 - Panorama de frameworks C2 en 2026]]"
Area: "[[Fundamentos de C2.base|Fundamentos de C2]]"
---
---

Entre el acceso inicial y tener un implante completo latiendo hay un salto, y cómo lo das se llama *staging*. Es una decisión con consecuencias directas en el tamaño del artefacto, su fiabilidad y lo fácil que es cazarlo.

# Las etapas

El vocabulario de "etapas" describe la cadena desde la primera ejecución hasta el control pleno:

- **Stage 0** — el vector de acceso inicial: la macro, el `.lnk`, el HTA, el exploit, el USB. Su único trabajo es conseguir **ejecución** y lanzar lo siguiente.
- **Stage 1 — el stager** — un trozo de código mínimo cuya única misión es **descargar la siguiente etapa** y pasarle el control, normalmente en memoria.
- **Stage 2 — el implante completo** — el agente del C2 con todas sus capacidades.

<mark style="background: #ADCCFFA6;">Sliver se describe a sí mismo como un *stage 2 payload*</mark>: su implante es grande (compilación estática de Go con todos los protocolos dentro) y la propia documentación recomienda usar stagers para la entrega real cuando el tamaño importa.

# Staged vs stageless

La dicotomía práctica es si entregas el implante en **una pieza** o en **dos**.

- <mark style="background: #ADCCFFA6;">**Staged**: entregas un stager diminuto que tira del implante completo desde tu servidor de staging</mark>. Ventaja: el artefacto inicial cabe donde no cabría el implante entero (un slot de shellcode, una macro, un buffer de exploit), y el implante nunca toca el disco. Inconveniente: la **descarga de la etapa es un momento de detección clásico** — un EDR o un proxy que vea a un proceso recién nacido tirar de una URL y ejecutar lo que baja salta; y si el canal de staging está bloqueado, la cadena muere ahí.
- <mark style="background: #ADCCFFA6;">**Stageless**: el artefacto ya contiene el implante completo</mark>, sin segunda descarga. Ventaja: menos IOCs de red, nada de "pull" sospechoso, funciona aunque el egress para staging esté cerrado, y es más **fiable**. Inconveniente: el artefacto es grande y, si acaba en disco, ofrece más superficie a la firma estática.

<mark style="background: #8000E1A6;">La tendencia profesional en 2026 se inclina hacia stageless + un *loader* externo propio</mark> (shellcode generado con Donut, cargado con una técnica de inyección a medida), precisamente porque el *pull* del stager es de lo más señalizado y porque un loader propio controla la ejecución en memoria mejor que un stager genérico. El stager sigue siendo útil cuando el vector de entrega impone un tamaño mínimo.

# El stager clásico y el de Sliver

El patrón lo popularizó Metasploit: un `reverse_tcp` *stager* de pocos cientos de bytes que abre un socket, recibe el *stage* (Meterpreter) y salta a él. Ese modelo de "egg hunter" sigue vigente y es interoperable entre frameworks.

Sliver genera stagers compatibles con el formato de Metasploit y levanta un *stage listener* que sirve la etapa 2 cuando el stager la pide. La mecánica concreta —`generate stager`, `stage-listener`, los formatos de shellcode— está en [[08 - Listeners, jobs y staging]]. La relación con los payloads de MSF se cruza con [[04 - Payloads en Metasploit|Metasploit]] y el área [[Shells y Payloads.base|Shells y Payloads]].

# La detección del salto

Dos puntos calientes:

1. **El servidor de staging.** Servir la etapa 2 por HTTP plano desde una IP sin categorizar es un regalo para el defensor. Si usas staging, va detrás de un redirector con las mismas precauciones que el canal C2.
2. **La transición stager → stage.** El momento en que un proceso descarga un buffer y transfiere la ejecución a memoria RWX es un comportamiento que los EDR modelan bien. Un loader que evita páginas RWX y usa una técnica de ejecución sigilosa reduce esa huella — terreno del área [[Fundamentos de evasión.base|Evasión de defensas]].

> [!warning]+ El tamaño no es solo un problema de entrega
> Un implante de Sliver de varios MB no solo es incómodo de colocar: en disco es más material para el análisis estático y el *hunting* por *imphash*/entropía. La compilación estática de Go es cómoda para el operador y cara en OPSEC. La reducción de tamaño es justo lo que mejoró la v1.7.9. Lo trata [[21 - OPSEC del implante - ofuscación, símbolos y traffic encoders]].

> [!info]+ Fuentes
> [Sliver Docs — Getting Started](https://sliver.sh/docs?name=Getting+Started) y [Stagers](https://sliver.sh/docs?name=Stagers); [Rapid7 — Meterpreter staged vs stageless payloads](https://docs.rapid7.com/metasploit/meterpreter-payloads/); [TheWover — Donut](https://github.com/TheWover/donut). Consultadas 2026-11-23.
