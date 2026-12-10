---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Pentesting/Enumeracion
Descripción: "A2A v1.0 delega toda la seguridad al transporte y lo dice por escrito: qué garantiza el protocolo, qué deja al implementador y dónde está el hueco explotable"
Fecha de actualización: 2026-12-09
Nota previa: "[[00 - Superficie de ataque de un sistema multiagente]]"
Nota siguiente: "[[02 - Identidad y delegación entre agentes]]"
Area: "[[Multiagente.base|Multiagente]]"
---

<mark style="background: #ADCCFFA6;">A2A (*Agent2Agent*) va por la **v1.0.0** y su modelo de seguridad se resume en una frase de su propia documentación: la identidad no viaja en el payload, viaja en el transporte.</mark> Eso no es un descuido —está declarado y es una decisión de diseño deliberada— pero sí es el punto del que salen la mayoría de los hallazgos, porque deja en manos del implementador exactamente lo que el implementador no sabe hacer.

> [!info]+ Gobernanza, que suele citarse mal
> A2A fue **aceptado como proyecto de etapa Growth en la Agentic AI Foundation (AAIF)**, que la Linux Foundation dirige — anunciado en el blog del proyecto el 27 de agosto de 2026. <mark style="background: #FFB8EBA6;">No fue "donado a la Linux Foundation" directamente</mark>, que es como se repite en buena parte del material secundario. La distinción importa poco técnicamente y mucho a la hora de citar con precisión.

# Qué es, en términos operativos

Un protocolo para que un agente **cliente** encargue tareas a un agente **servidor**. Tres piezas:

**1 · Transportes.** Tres bindings normativos: **JSON-RPC** (§9), **gRPC** (§10) y **HTTP+JSON/REST** (§11). Se admiten bindings propios, identificados por URI (§5.8, §12). Los *webhooks* van por HTTP plano con payload JSON, sea cual sea el binding del agente (§3.5.1).

**2 · Agent Card.** El documento que describe a un agente. Campos obligatorios: `name`, `description`, `supportedInterfaces`, `version`, `capabilities`, `defaultInputModes`, `defaultOutputModes`, `skills`. Opcionales: `provider`, `documentationUrl`, `securitySchemes`, `securityRequirements`, `signatures`, `iconUrl`. Se descubre en `https://{dominio}/.well-known/agent-card.json`, por registro o por configuración directa (§8.2).

**3 · Ciclo de vida de la tarea.** Estados `TASK_STATE_*`: `SUBMITTED`, `WORKING`, `COMPLETED`, `FAILED`, `CANCELED`, `REJECTED`, `INPUT_REQUIRED`, `AUTH_REQUIRED` (§4.1.3). Los cuatro del medio son terminales; `INPUT_REQUIRED` y `AUTH_REQUIRED` son estados **interrumpidos**.

# El modelo de seguridad, en las palabras del propio spec

Esta es la parte que hay que conocer literalmente, porque es la base de todo hallazgo de A2A:

> *"Los payloads del protocolo A2A, como los mensajes JSON-RPC, no llevan información de identidad de usuario o de cliente directamente. La identidad se establece en la capa de transporte/HTTP."*
> — página *Enterprise-Ready*, sección «No Identity in Payload»

> *"La información de identidad se maneja en la capa de protocolo, no dentro de la semántica de A2A."*
> — §7

> *"Los límites de autorización los define el modelo de autorización de cada agente, no los prescribe el protocolo."*
> — §13.1

<mark style="background: #FF5582A6;">Traducido: A2A no tiene un modelo de autorización. Tiene un hueco con forma de modelo de autorización, y cada implementación lo rellena como puede.</mark> Es una decisión defendible —delegar en mecanismos web estándar es más sólido que inventar criptografía— pero tiene una consecuencia directa para el atacante: **no hay nada que romper en el protocolo, hay que mirar qué puso el implementador en el hueco**.

## Los cuatro `SHOULD` que son `MUST` en la práctica

El spec usa el vocabulario de RFC 2119 con rigor, y los `SHOULD` marcan exactamente dónde una implementación puede ser conforme y vulnerable a la vez:

| Cláusula | Qué dice | Qué significa para el atacante |
| - | - | - |
| §8.4 | *"Las Agent Cards **PUEDEN** (MAY) ir firmadas digitalmente usando JSON Web Signature (JWS)"* | <mark style="background: #FFB86CA6;">Una card sin firmar es conforme al spec</mark> |
| §8.4.3 | Los clientes *"**DEBERÍAN** (SHOULD) verificar al menos una firma antes de confiar en una Agent Card"* | No verificar también es conforme. Ver [[04 - Agent card spoofing y agentes maliciosos en el registro]] |
| §7.2 | Los clientes *"**DEBERÍAN** verificar la identidad del servidor A2A validando su certificado TLS"* | `SHOULD`, no `MUST`. Un cliente que no lo valide es interceptable |
| §7.6.3 | Las credenciales *"**DEBERÍAN** estar ligadas al agente que originó la petición"* | Si no lo están, son reutilizables por cualquier agente de la cadena |

Ese último es el que más rinde, y tiene nota propia: [[02 - Identidad y delegación entre agentes]].

## Lo que el spec sí exige (y hay que comprobar)

El §13 tiene requisitos duros que son, de hecho, una lista de comprobación de pentest escrita por los propios autores:

- **§13.1**: *"Las comprobaciones de autorización **DEBEN** ocurrir antes de cualquier consulta a base de datos u operación que pudiera filtrar información sobre la existencia de recursos fuera del alcance de autorización del llamante."*  → Es la prohibición explícita del **post-filtrado**, el mismo fallo que en [[06 - Aislamiento multi-tenant y fuga entre inquilinos|RAG multi-inquilino]]. Probar con un `taskId` ajeno y mirar si la diferencia entre "no existe" y "no autorizado" es observable.
- **§13.2**: los clientes *"**DEBEN** validar la autenticidad del webhook usando las credenciales de autenticación proporcionadas"*, y los agentes *"**DEBERÍAN** validar las URLs de webhook para prevenir SSRF"*, incluido rechazar rangos de IP privadas.  → <mark style="background: #FF5582A6;">**SSRF por webhook de notificación push es el hallazgo de infraestructura más directo de A2A</mark>, y la validación es un `SHOULD`.** Probar con `169.254.169.254`, `127.0.0.1` y los rangos internos.
- **§14.1.1**: *"Las referencias a ficheros dentro de mensajes A2A **DEBEN** validarse para prevenir server-side request forgery (SSRF)."*  → Segundo canal de SSRF, por referencia a fichero en el mensaje.
- **§13.3**: *"La operación Get Extended Agent Card **DEBE** requerir autenticación"*, y las cards extendidas *"**NO DEBERÍAN** incluir información sensible que pudiera explotarse si se filtrara"*.  → Probar el endpoint de card extendida sin credenciales.
- **§13.4**: las credenciales *"**DEBEN** tratarse como secretos"*.

# Las grietas declaradas

El spec admite por escrito sus propios límites, y eso vale oro en un informe:

**§7.6.4** — *"El protocolo A2A no define el alcance, la representación, la validez ni la semántica de revocación de la decisión de autorización ni de la credencial."*

<mark style="background: #8000E1A6;">Sin semántica de revocación definida: una autorización concedida dentro de una tarea no tiene forma estándar de retirarse ni de caducar. Es el fallo de clase de un token sin expiración, elevado a propiedad del protocolo.</mark>

**§7.6.3** — el intercambio de credenciales *"en banda"* *"puede permitir que las credenciales se pasen a través de cadenas de múltiples agentes A2A"*, *"exponiendo esas credenciales a cada agente que participa en la cadena"*.

**§3.7** — *"Los mensajes **NO DEBEN** considerarse un mecanismo de entrega fiable para información crítica."*

**§7.6.4** — *"Los agentes **NO DEBEN** tratar la transición de estado a `TASK_STATE_AUTH_REQUIRED`, por sí sola, como autorización para ninguna operación concreta."*  → Es un aviso contra un fallo lógico concreto: tratar la petición de autorización como si fuera la autorización. Vale la pena probarlo, porque el spec no advertiría de ello si no lo hubieran visto.

# Las extensiones que intentan tapar el hueco

La gobernanza de extensiones tiene dos niveles, **Official** y **Experimental**, bajo la organización `a2aproject` en GitHub. A fecha de la página de extensiones (*"última verificación: 2026-12-04"*), <mark style="background: #FFB8EBA6;">**ninguna extensión ha graduado a Official**</mark>. Las dos relevantes para seguridad:

- **`CRATB-Auth`** (experimental): *"Claim Rich Agent Task Bound Authentication"* con OID4VP y credenciales SD-JWT, para verificación de identidad de **un salto y de múltiples saltos**. Spec v0.1, propuesta en el issue #2355.
- **`OID4VP In-Task Authorization`** (experimental): autorización *just-in-time* durante `TASK_STATE_AUTH_REQUIRED`, propuesta #1463.

Y el que mejor ilustra el estado del arte: el ejemplo **`Secure Passport`** en `a2a-samples` pasa la identidad del llamante en los **metadatos del `Message`**, y está descrito como un *"prototipo en Python con firmas simuladas"*.

> [!warning]+ Qué concluir de esto en un engagement
> <mark style="background: #FF5582A6;">La identidad propagada entre agentes en A2A es, a diciembre de 2026, territorio experimental.</mark> Si un cliente afirma tener identidad de extremo a extremo en su despliegue A2A, lo ha construido él, y eso es exactamente lo que hay que auditar. Y el repositorio de avisos de seguridad de A2A **no tiene ninguno publicado** — lo que no significa que no haya fallos, significa que nadie los está reportando ahí todavía.

## Fuentes

- [Especificación A2A v1.0.0](https://a2a-protocol.org/latest/specification/) — §4.1.3, §7, §8, §13, §14.1.1; todas las citas verbatim de esta nota (consultada 2026-12-09).
- [A2A · *Enterprise-Ready Features*](https://a2a-protocol.org/latest/topics/enterprise-ready/) — «No Identity in Payload» y la delegación a mecanismos web estándar.
- [A2A · *A New Chapter for A2A: Joining the Agentic AI Foundation*](https://a2a-protocol.org/latest/blog/2026/08/27/a-new-chapter-for-a2a-joining-the-agentic-ai-foundation/) — 27-ago-2026; etapa Growth en la AAIF.
- [A2A · lista de extensiones](https://a2a-protocol.org/latest/topics/extensions-list/) — `CRATB-Auth`, `OID4VP In-Task Authorization`, niveles Official/Experimental; última verificación 2026-12-04.
- [Avisos de seguridad de `a2aproject/A2A`](https://github.com/a2aproject/A2A/security/advisories) — sin avisos publicados a la fecha de consulta.
- La tabla de los cuatro `SHOULD`, la lectura del §13 como lista de comprobación de pentest y la conclusión sobre el estado experimental de la identidad propagada son propias.
