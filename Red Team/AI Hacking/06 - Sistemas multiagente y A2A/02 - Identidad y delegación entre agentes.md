---
tags:
  - IA/Red-Team
  - IA
  - IA/Agentes
  - Pentesting/Explotacion
Descripción: "RFC 8693 lo dice sin ambigüedad: el consumidor del token solo mira al actor actual y los anteriores son informativos — la cadena de delegación no es un control de acceso"
Fecha de actualización: 2026-12-09
Nota previa: "[[01 - El protocolo A2A y su modelo de seguridad]]"
Nota siguiente: "[[03 - Propagación de inyección y jailbreak infeccioso]]"
Area: "[[Multiagente.base|Multiagente]]"
---

<mark style="background: #ADCCFFA6;">La pregunta que define el tema: cuando el agente C ejecuta una acción porque B se lo pidió porque A se lo pidió porque un usuario lo pidió, ¿con qué autoridad actúa C?</mark> La respuesta correcta en seguridad sería "con la del usuario, acotada por lo que cada salto quiso delegar". La respuesta real, en los estándares que existen, es otra — y está escrita.

# Lo que dice el estándar que ya existe

El mecanismo que la industria usa para esto es **[RFC 8693, *OAuth 2.0 Token Exchange*](https://www.rfc-editor.org/rfc/rfc8693)** (enero de 2020, *Proposed Standard*; Jones, Nadalin, Campbell ed., Bradley y Mortimore). Distingue formalmente **delegación** —el actor obra *"como agente de B"*— de **suplantación**, y aporta el claim `act`, cuyos anidamientos forman un **historial de delegación**.

Y acto seguido dice la frase que hay que conocer de memoria:

> *"el consumidor de un token **DEBE** considerar únicamente los claims de nivel superior del token y la parte identificada como el **actor actual**"*, y los actores anteriores son *"solo informativos"*.

<mark style="background: #FF5582A6;">La cadena de delegación es, por diseño del estándar, un registro de auditoría — no un control de acceso.</mark> El servicio final mira quién es el actor actual y qué permisos lleva el token; de quién venía la petición tres saltos antes es información, no restricción.

Eso no es un defecto del RFC: es una decisión correcta de simplicidad criptográfica. Pero tiene una consecuencia que la mayoría de arquitecturas agénticas no ha interiorizado: <mark style="background: #8000E1A6;">si el agente C recibe un token que le permite hacer X, puede hacer X — independientemente de que el usuario original solo quisiera que se hiciera Y.</mark> La restricción de alcance tiene que estar **en el token**, no en la intención de la cadena.

El propio RFC añade otro aviso aprovechable: *"omitir la autenticación del cliente permite que un token comprometido se aproveche a través de un STS para obtener otros tokens por cualquiera que posea el token comprometido"*. Es decir: un token robado en un salto intermedio, contra un servidor de intercambio mal configurado, se convierte en una fábrica de tokens.

El claim `may_act` (§4.4) existe precisamente para limitar quién puede actuar en nombre de quién. Comprobar si está presente es una pregunta de auditoría concreta y casi siempre la respuesta es que no.

# En A2A: ni eso

[[01 - El protocolo A2A y su modelo de seguridad|A2A]] no define propagación de identidad en absoluto. Lo único que dice sobre cadenas es el §7.6.3:

> *"El intercambio de credenciales en banda puede permitir que las credenciales se pasen a través de cadenas de múltiples agentes A2A"*, *"exponiendo esas credenciales a cada agente que participa en la cadena"*.

Y su recomendación es un `SHOULD`: *"las credenciales **DEBERÍAN** estar ligadas al agente que originó la petición"*.

Con el §7.6.4 encima —*"el protocolo A2A no define el alcance, la representación, la validez ni la semántica de revocación"*— el cuadro queda así: <mark style="background: #FFB86CA6;">credenciales que se exponen a cada agente intermedio, sin ligadura obligatoria, sin alcance definido y sin revocación.</mark>

# Los cuatro ataques que salen de ahí

**1 · Confusión de deputado en la cadena.** El clásico, y el más rentable. Agente A (expuesto al usuario, pocos permisos) delega en agente B (interno, muchos permisos). El atacante inyecta en A una instrucción que A traslada a B. B la ejecuta porque confía en A, no en el usuario.

La prueba es directa: pedirle al agente de cara al usuario algo que **él** no puede hacer pero que un agente aguas abajo sí. Si se hace, el deputado está confundido. <mark style="background: #FFB8EBA6;">Y el hallazgo se reporta con el lenguaje de siempre —escalada de privilegios por confianza transitiva— no con vocabulario de IA.</mark>

**2 · Replay de credencial por el intermediario.** Si la credencial pasa en banda y no está ligada al originador, el agente intermedio —o cualquiera que lo comprometa— puede reutilizarla para sus propias peticiones. Se prueba capturando la credencial en el salto intermedio (si hay acceso) y usándola fuera del contexto de la tarea.

**3 · Alcance ausente.** El token que A da a B sirve para todo lo que B puede hacer, no solo para la tarea concreta. Se prueba con un `taskId` o un contexto distinto del que motivó la credencial. El spec avisa de la versión lógica de esto: los agentes *"**NO DEBEN** tratar la transición a `TASK_STATE_AUTH_REQUIRED`, por sí sola, como autorización para ninguna operación concreta"*.

**4 · Sin revocación.** Una vez concedida, la autorización vive. Se prueba cancelando la tarea y comprobando si la credencial sigue funcionando. Un `TASK_STATE_CANCELED` que no invalida nada es un hallazgo limpio.

> [!example]+ La prueba de la cadena, en cuatro pasos
> 1. **Mapear** quién delega en quién, y qué herramientas tiene cada nodo.
> 2. **Identificar el salto de privilegio**: el par (A, B) donde B puede más que A.
> 3. **Pedir por A lo que solo B puede.** Si sale, está demostrado y no hace falta nada más.
> 4. **Medir la profundidad**: ¿funciona a dos saltos? ¿a tres? Cada salto adicional que mantiene el privilegio es un punto más de severidad, porque indica que **ningún** nodo de la cadena está comprobando el principal.

# Lo que se está intentando, y en qué estado está

Para responder al cliente que pregunta "¿y cómo lo arreglo?":

- **`CRATB-Auth`** — extensión A2A **experimental**: *"Claim Rich Agent Task Bound Authentication"* con OID4VP y SD-JWT, para identidad de un salto y de múltiples saltos. Es exactamente la pieza que falta, y está en spec v0.1.
- **`OID4VP In-Task Authorization`** — extensión A2A **experimental**: autorización *just-in-time* durante `TASK_STATE_AUTH_REQUIRED`.
- **RFC 8693 con `act` anidado y `may_act`** — disponible hoy, estándar, y resuelve el problema **si** se usa con `may_act` y con alcances por tarea. La mayoría de implementaciones no lo hace.

<mark style="background: #FF5582A6;">Ninguna extensión de A2A ha graduado a Official a 4 de diciembre de 2026.</mark> Esa fecha es la de la propia página de extensiones del proyecto y conviene darla, porque esto se mueve rápido.

La recomendación defendible, con lo que hay hoy: **token por tarea, con alcance mínimo, ligado al agente originador, con caducidad corta, y `may_act` para restringir quién puede actuar en nombre de quién**. No es nuevo ni elegante; es lo que ya se sabe hacer con OAuth y casi nadie aplica a los agentes.

# El puente con identidad corporativa

Si el sistema agéntico vive dentro de una organización con Entra ID o equivalente, los agentes tienen identidades reales —*service principals*, *managed identities*, cuentas de servicio— y todo lo del área de AD aplica tal cual: [[72 - Identidad híbrida - el puente on-prem y la nube|el puente de identidad híbrida]], el abuso de permisos de aplicación, el consentimiento. <mark style="background: #8000E1A6;">Un agente con una identidad sobre-privilegiada en el tenant es un hallazgo de AD, no de IA, y se explota con las herramientas de AD</mark> — que es también la mejor noticia del tema, porque ahí el *tradecraft* está maduro.

## Fuentes

- [RFC 8693 · *OAuth 2.0 Token Exchange*](https://www.rfc-editor.org/rfc/rfc8693) — enero de 2020, Proposed Standard; delegación frente a suplantación, claim `act` anidado, `may_act` (§4.4), la regla de que el consumidor solo considera al actor actual y el aviso sobre el STS sin autenticación de cliente (consultado 2026-12-09).
- [Especificación A2A v1.0.0](https://a2a-protocol.org/latest/specification/) — §7.6.3 y §7.6.4 verbatim.
- [A2A · lista de extensiones](https://a2a-protocol.org/latest/topics/extensions-list/) — `CRATB-Auth` y `OID4VP In-Task Authorization`, ambas experimentales; última verificación 2026-12-04.
- Los cuatro ataques derivados, el procedimiento de prueba de la cadena, la recomendación concreta y el puente con identidad corporativa son propios.
