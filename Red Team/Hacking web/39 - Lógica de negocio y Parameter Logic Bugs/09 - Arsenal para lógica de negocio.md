---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Logica-de-Negocio
  - Tipo/Arsenal
Descripción: "El instrumental de la caza de lógica con la configuración real que hay que darle: scripts de carrera, descubrimiento de parámetros y matrices de autorización"
Fecha de actualización: 2026-12-29
Nota previa: "[[08 - Detección y metodología de la lógica de negocio]]"
Nota siguiente: "[[10 - Playbook de lógica de negocio]]"
Area: "[[Lógica de negocio.base|Lógica de negocio]]"
---

Ninguna herramienta **encuentra** un logic bug: eso lo hace el método de [[08 - Detección y metodología de la lógica de negocio|la nota anterior]]. Lo que sí hacen es volver viable lo que a mano no lo es: <mark style="background: #ADCCFFA6;">descubrir parámetros que la interfaz no enseña, barrer una matriz de valores, cubrir una API entera con varias sesiones y disparar peticiones con solape de microsegundos</mark>. Esta nota es la configuración concreta de cada una — porque el valor no está en saber que Turbo Intruder existe, sino en tener el script delante.

# Carreras: el grupo paralelo de Repeater

Para una carrera de negocio (cupón de un solo uso, canje, retirada de saldo) el camino corto es nativo y cubre la mayoría de casos sin escribir código:

1. Manda la petición a **Repeater** (`CTRL+R`).
2. Duplica la pestaña con `CTRL+D` tantas veces como intentos quieras (20 va sobrado).
3. Selecciona las pestañas → clic derecho → **Add tabs to group** → nombra el grupo.
4. En el desplegable del botón `Send`, elige **Send group in parallel**.

<mark style="background: #FFB8EBA6;">Sobre HTTP/2, "in parallel" activa el *single-packet attack*</mark>: Burp retiene el último frame de cada petición y los libera juntos, de modo que las 20 llegan al servidor dentro del mismo paquete TCP y el *jitter* de red deja de importar ([[02 - El single-packet attack (modernización 2023)|detalle de la técnica]]). Sobre HTTP/1.1 recae en *last-byte sync*, que es peor pero sigue funcionando.

Lo que miras en los resultados **no es el código de estado**: es cuántos efectos se aplicaron. Diez `200 OK` con un solo descuento aplicado no es un bug; cinco `200` y cinco `409` con **tres** descuentos aplicados sí lo es. Comprueba siempre el estado en la aplicación, no la respuesta.

# Turbo Intruder: cuando Repeater no llega

Turbo Intruder entra cuando necesitas más de ~30 peticiones, lógica condicional entre ellas, o combinar carrera con wordlist. Es una extensión con motor propio y scripting en **Jython (Python 2)** — de ahí el `xrange` del ejemplo oficial, que en Python 3 no existiría.

Plantilla canónica de PortSwigger, `race-single-packet-attack.py`, **verbatim del repositorio**:

```python
def queueRequests(target, wordlists):

    # if the target supports HTTP/2, use engine=Engine.BURP2 to trigger the single-packet attack
    # if they only support HTTP/1, use Engine.THREADED or Engine.BURP instead
    # for more information, check out https://portswigger.net/research/smashing-the-state-machine
    engine = RequestEngine(endpoint=target.endpoint,
                           concurrentConnections=1,
                           engine=Engine.BURP2
                           )

    # the 'gate' argument withholds part of each request until openGate is invoked
    # if you see a negative timestamp, the server responded before the request was complete
    for i in xrange(20):
        engine.queue(target.req, gate='race1')

    # once every 'race1' tagged request has been queued
    # invoke engine.openGate() to send them in sync
    engine.openGate('race1')


def handleResponse(req, interesting):
    table.add(req)
```

Cómo leerlo y cómo tocarlo:

- **`gate='race1'`** es el mecanismo entero: cada `queue` deja la petición incompleta (retiene parte del cuerpo) y `openGate('race1')` libera a todas a la vez. Sin el *gate*, las peticiones salen según se encolan y la carrera se diluye.
- **`concurrentConnections=1`** no es un error: con `Engine.BURP2` quieres **una** conexión HTTP/2 multiplexada, no veinte conexiones compitiendo. Subirlo rompe el single-packet.
- **El timestamp negativo** que advierte el comentario es la señal de diagnóstico más útil: significa que el servidor respondió **antes** de que la petición estuviera completa, es decir, que el *gate* no retuvo lo que creías. Si lo ves, la carrera no se está ejecutando como piensas.
- **Para una carrera con valores distintos** en cada petición (p. ej. 20 cupones diferentes), sustituye `target.req` por una versión con el marcador `%s` y encola `engine.queue(target.req, word, gate='race1')` iterando una wordlist.

> [!warning]+ Dos trampas que arruinan una carrera y no son del script
> **Falsos negativos por front-end**: si el objetivo está tras un CDN o un balanceador que reparte las conexiones, tus 20 peticiones pueden acabar en **back-ends distintos** y nunca competir por la misma fila. Señal: resultados erráticos entre ejecuciones. Comprueba si hay afinidad de sesión y fija la conexión.
> **Falsos positivos por reintento del cliente**: antes de cantar un bug, reproduce la secuencia **en serie** con los mismos N intentos. Si el efecto también se duplica en serie, lo que tienes no es una carrera sino una [[06 - Idempotencia, reintentos y webhooks|falta de idempotencia]] — distinto bug, distinta remediación en el reporte.

# Descubrimiento de parámetros: lo que la interfaz no enseña

El [[01 - Parameter tampering y mass assignment|tampering]] necesita saber **qué campos existen**. Dos herramientas con roles distintos:

**Param Miner** (extensión de Burp) infiere parámetros, cabeceras y cookies no documentados observando diferencias en la respuesta. Clic derecho sobre la petición → `Extensions > Param Miner > Guess params`. Lo que importa es la configuración, no el lanzamiento:

- Marca **`Guess body parameters`** para JSON/formularios (por defecto va a por `query string`, que no es donde vive el mass assignment).
- **`Guess JSON parameter names`** cuando el cuerpo sea JSON: prueba claves anidadas, que es justo donde se esconden `user.role` o `attributes.is_admin`.
- Sube **`Add dynamic/static cachebuster`** si hay caché por medio, o los resultados serán ruido.
- Los hallazgos no salen en una pestaña propia: aparecen como **issues** en `Dashboard`, así que si no miras ahí concluirás que no encontró nada.

**Arjun** (CLI) hace el barrido rápido por wordlist, y es lo que lanzas primero porque tarda segundos:

```shell-session
$ arjun -u https://target.tld/api/v1/profile -m JSON -c 50 -d 0.2 -oJ arjun-profile.json
```

- `-m JSON` (también `GET`, `POST`, `XML`) — el método de inyección; usar el que la API realmente acepta o todo son falsos negativos.
- `-c 50` fragmenta en lotes de 50 parámetros por petición; bájalo si el servidor trunca cuerpos largos.
- `-d 0.2` mete retardo entre peticiones: obligatorio si hay rate limiting, y educado en bug bounty.
- `-w` para una wordlist propia — y aquí está el truco que multiplica el acierto: <mark style="background: #FF5582A6;">construye la wordlist desde **la propia aplicación**</mark>, extrayendo los nombres de campo que devuelven sus respuestas JSON. Lo que el objeto expone al leer suele ser escribible:

```shell-session
$ curl -s -H "Authorization: Bearer $TOKEN" https://target.tld/api/v1/me \
    | jq -r '.. | objects | keys[]' | sort -u > campos-reales.txt
$ arjun -u https://target.tld/api/v1/profile -m JSON -w campos-reales.txt
```

Esa wordlist de 40 nombres del propio dominio vale más que una genérica de 25.000.

# Autorización a escala: Autorize

Es la pieza indispensable para el eje de identidad de la matriz y para todo el [[07 - Lógica multi-tenant y de organización|multi-tenant]]. La idea: navegas con la sesión del usuario **privilegiado** y Autorize reenvía cada petición en segundo plano con las credenciales del usuario **de menor privilegio**, comparando las respuestas.

La configuración es donde se falla:

1. Pega en el cuadro superior las **cabeceras del usuario de bajo privilegio** (la `Cookie` completa, o el `Authorization: Bearer …`). No el del privilegiado.
2. Si la app usa token en cabecera **y** cookie, hay que pegar ambos — si falta uno, todo sale como "no autorizado" y el resultado es basura.
3. Configura **Interception filters** para excluir estáticos (`.js`, `.css`, imágenes) o el ruido tapará los hallazgos.
4. Añade un **Enforcement Detector**: una cadena que aparece cuando el acceso se deniega de verdad (`"Forbidden"`, `"not authorized"`). Sin esto, Autorize marca como sospechosa cualquier respuesta de tamaño parecido.

Luego navegas la aplicación **entera** como privilegiado y lees la columna de estado:

| Estado | Significado |
| - | - |
| `Bypassed!` | La respuesta del usuario bajo es **igual** → candidato a IDOR/BFLA, verificar a mano |
| `Enforced!` | Se denegó correctamente |
| `Is enforced??? (please configure enforcement detector)` | Autorize no sabe decidir — te está diciendo que configures el detector |

<mark style="background: #8000E1A6;">Un `Bypassed!` no es un hallazgo: es una pista.</mark> Hay que reproducirlo a mano y comprobar que el dato devuelto es realmente del otro usuario y no una respuesta vacía con el mismo tamaño. Para engagements con tres o más roles, **AuthMatrix** formaliza la matriz rol × endpoint y da trazabilidad para el informe.

# Marcar lo interesante: una Bambda

En una API grande, encontrar las peticiones que mueven valor es la mitad del trabajo. Una **Bambda** (snippet Java en `Proxy > HTTP history > Filter`) resalta de oficio todo lo que toca dinero, identidad o privilegio:

```java
var interesante = java.util.List.of(
    "price", "amount", "total", "quantity", "currency",
    "role", "is_admin", "user_id", "owner_id", "tenant_id", "organization_id",
    "coupon", "discount", "balance", "credit");
var cuerpo = requestResponse.request().bodyToString().toLowerCase();
var query  = requestResponse.request().query() == null ? "" : requestResponse.request().query().toLowerCase();
return interesante.stream().anyMatch(k -> cuerpo.contains(k) || query.contains(k));
```

Pegas eso en el filtro del historial y te quedan solo las peticiones candidatas. Es el equivalente a releer 4.000 peticiones a mano, en un segundo.

# Lo que NO sirve

<mark style="background: #FF5582A6;">Los escáneres automáticos (Burp Scanner, ZAP, Nessus, nuclei) **no** detectan lógica de negocio</mark>, y no es una limitación de implementación sino conceptual: no tienen el modelo del dominio, así que no pueden saber que `quantity=-3` es un bug aquí y una devolución legítima allá. Su valor en esta clase es cero salvo para encontrar los *otros* bugs con los que luego encadenas. Un informe que dependa de ellos para la lógica de negocio la deja pasar entera — y es exactamente el hueco que un auditor humano justifica.

> [!info]+ Fuentes
> - [`race-single-packet-attack.py`](https://github.com/PortSwigger/turbo-intruder/blob/master/resources/examples/race-single-packet-attack.py) del repositorio de Turbo Intruder (script citado verbatim, consultado 2026-12-21) y [Smashing the state machine](https://portswigger.net/research/smashing-the-state-machine), Kettle 2023
> - [PortSwigger — Send group in parallel / single-packet](https://portswigger.net/burp/documentation/desktop/tools/repeater/send-group) · [Bambdas](https://portswigger.net/burp/documentation/desktop/bambdas)
> - [Param Miner](https://github.com/PortSwigger/param-miner) · [Arjun](https://github.com/s0md3v/Arjun) · [Autorize](https://github.com/Quitten/Autorize) · [AuthMatrix](https://github.com/SecurityInnovation/AuthMatrix)

> [!info]+ El procedimiento completo
> El orden de uso y el criterio de elección: [[10 - Playbook de lógica de negocio]].
