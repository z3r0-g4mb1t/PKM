---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - TLS
Descripción: "En lugar de romper TLS, el SSL Stripping (o *HTTP downgrade*) fuerza a la víctima a no usar HTTPS en absoluto y comunicarse por HTTP plano"
Fecha de actualización: 2026-12-21
Nota previa: "[[07 - Heartbleed]]"
Nota siguiente: "[[09 - Primitivas criptográficas inseguras]]"
Area: "[[HTTPs-TLS.base|HTTPs/TLS]]"
---

En lugar de romper TLS, el **SSL Stripping** (o *HTTP downgrade*) fuerza a la víctima a **no usar HTTPS en absoluto** y comunicarse por [[HTTP]] plano. El atacante no descifra nada — hace que no haya nada que descifrar. <mark style="background: #FFB86CA6;">Requiere una posición de `man-in-the-middle`</mark>: capacidad de interceptar e inyectar mensajes entre víctima y servidor.

# Conseguir el MitM: ARP Spoofing

En una LAN, el protocolo **ARP** resuelve la dirección física (`MAC`) a partir de la IP. Cuando A quiere hablar con B, difunde un `ARP request` ("¿quién tiene 192.168.1.2?") y B responde con su MAC. A la cachea. <mark style="background: #ADCCFFA6;">El **ARP spoofing** envía respuestas ARP falsificadas</mark> para que la víctima guarde la MAC **del atacante** asociada a la IP del gateway/target. A partir de ahí, todo el tráfico de la víctima pasa por el atacante. Es difícil de detectar porque no altera la infraestructura.

```shell-session
# dsniff: hacerse pasar por 172.17.0.5 ante la víctima
$ sudo arpspoof -i docker0 172.17.0.5

# bettercap (más completo): envenenar y actuar
$ sudo bettercap -iface eth0
> set arp.spoof.targets 172.17.0.4
> arp.spoof on
```

`bettercap` restaura la caché ARP al parar (`arp.spoof off`), evitando limpieza manual. La víctima confirma el envenenamiento en su tabla `arp` (la MAC del gateway ahora es la del atacante).

> [!info] Contexto: dónde aplica esto
> ARP spoofing es un ataque de **red local** (pentest interno, WiFi abierta), no un bug web remoto. En una LAN también existen `DHCP spoofing`, `DNS spoofing` o `IPv6 RA` para lograr el MitM. La defensa de red es *Dynamic ARP Inspection* (DAI) en switches, entradas ARP estáticas y `arpwatch`.

# El ataque de SSL Stripping

Mantener el MitM y reenviar tráfico no basta: casi todos los servidores **redirigen HTTP → HTTPS**, y tras el handshake el atacante ya no ve el contenido. El truco del stripping es **partir la conexión en dos**:

```mermaid
sequenceDiagram
    participant V as Víctima
    participant A as Atacante (MitM)
    participant S as Servidor
    V->>A: GET http://banco.com (en claro)
    A->>S: GET http://banco.com
    S->>A: 301 → https://banco.com
    Note over A,S: El atacante NO reenvía el redirect
    A->>S: Establece HTTPS él mismo
    S->>A: Contenido (cifrado con el servidor)
    A->>V: Sirve el contenido por HTTP plano
    V->>A: credenciales / tarjeta (¡en claro!)
```

Quedan <mark style="background: #ADCCFFA6;">dos conexiones separadas: víctima↔atacante en **HTTP plano**, y atacante↔servidor en **HTTPS**</mark>. Desde el servidor, todo llega por un túnel TLS válido — la conexión "es segura". Pero la víctima envía credenciales, cookies o datos de pago **en claro** al atacante. Es un robo de sesión **a nivel de transporte** que complementa los [[10 - Ataques a tokens de sesión|ataques a tokens de sesión]] de capa aplicación. La herramienta clásica es el `sslstrip` de Moxie Marlinspike (2009); hoy se usa el módulo de `bettercap`.

# Defensa: HSTS (y su punto ciego)

La cabecera **`Strict-Transport-Security` (HSTS)** instruye al navegador a acceder a ese dominio **solo por HTTPS**; cualquier intento HTTP se convierte a HTTPS o se rechaza, sin llegar a la red.

```http
Strict-Transport-Security: max-age=31536000; includeSubDomains
```

`max-age` es el tiempo (en segundos; aquí 1 año) que el navegador recuerda la política. `includeSubDomains` la extiende a todos los subdominios, incluso no visitados.

> [!warning] HSTS no protege la PRIMERA visita
> HSTS es *Trust-On-First-Use*: si el navegador **nunca** ha visitado el sitio, su primera petición puede ir por HTTP y ser strippeada. Ese hueco lo cierra la <mark style="background: #FFB8EBA6;">**HSTS preload list**</mark> ([hstspreload.org](https://hstspreload.org)): una lista **precargada en el propio navegador** (Chrome, Firefox, Safari) de dominios forzados a HTTPS desde el minuto cero, sin necesidad de visita previa. Un dominio serio debe estar en ella.


# HTTPS-First, y la carrera que lo salta (Chrome, dic-2026)

Desde **Chrome 154**, "Always Use Secure Connections" viene activado por defecto: una navegación top-level a `http://` se promueve a `https://`, y si la promoción falla el navegador **no cae de vuelta a HTTP**, muestra un aviso. Sobre el papel eso mata el stripping clásico.

Gareth Heyes publicó en diciembre de 2026 una condición de carrera que lo salta sin aviso. El fallo es que <mark style="background: #FF5582A6;">dos comprobaciones de Chrome miran cosas distintas</mark>:

| Comprobación | Qué consulta |
| - | - |
| `HttpsUpgradesInterceptor::MaybeCreateLoaderOnHstsQueryCompleted` | El *pending entry* del controlador de **la pestaña** — compartido por todos los frames |
| `HttpsUpgradesNavigationThrottle::WillStartRequest` | El tipo de transición de **la propia navegación** |

Ambas comprueban `PAGE_TRANSITION_FORWARD_BACK`, pero sobre objetos diferentes. La secuencia para explotarlo:

1. **Una navegación bloqueada previa** a la URL `http://` objetivo en esa pestaña (por ejemplo con `window.open`). Chrome anota el *failed upgrade*.
2. Un **iframe con un `history.back()` pendiente**, que deja el *pending entry* del controlador marcado como back/forward.
3. Una **navegación normal del main frame** a esa misma URL `http://` llega al interceptor durante su búsqueda asíncrona de HSTS. El interceptor ve el *pending entry* back/forward y **se salta la promoción**; el throttle mira la navegación real, ve que no es back/forward y **la deja pasar**.

<mark style="background: #8000E1A6;">Sin promoción no hay redirección fallida, y sin redirección fallida no hay aviso</mark>: la página carga por HTTP en claro, en el puerto 80, y un atacante de red vuelve a poder manipular la respuesta.

La ventana temporal es cómoda: la comprobación del interceptor ocurre tras un *round trip* de Mojo por la consulta HSTS, y la navegación `back` del iframe se mantiene pendiente durante un *round trip* al servidor del atacante (~70 ms). La investigación reporta que **funcionó al primer intento**.

> [!warning]+ Qué hace falta y qué no
> La precondición es **una página que pueda abrir o controlar un contexto de navegación top-level** (un `window.open`, un popup). No hace falta MitM para provocar la carga en claro — el MitM hace falta después, para aprovecharla. <mark style="background: #FFB8EBA6;">Probado en Chrome 157</mark>. El artículo propone el arreglo (que el interceptor consulte el tipo de transición de su propia navegación, no el *pending entry* del controlador) pero **no afirma que se haya publicado**, así que hay que verificarlo contra la versión del objetivo.
>
> Consecuencia práctica para el pentest: **"el navegador fuerza HTTPS" ha dejado de ser una mitigación que se pueda dar por buena** sin comprobar la versión. HSTS con `preload` sigue siendo la defensa que no depende de esta lógica.

# La versión web del stripping: `X-Forwarded-Proto`

Esta es la parte que convierte una nota de red en una nota de bug bounty, y el material clásico no la toca. <mark style="background: #ADCCFFA6;">Una aplicación detrás de un proxy que termina TLS **no sabe** si el cliente llegó por HTTPS</mark>: desde su punto de vista toda petición entra por HTTP plano desde el proxy. Para saberlo lee una cabecera que el proxy añade:

```http
X-Forwarded-Proto: https
```

Y ahí está el problema de siempre: <mark style="background: #FF5582A6;">esa cabecera es **input del cliente**</mark> si el borde no la sanea. Exactamente el mismo antipatrón que el [[06 - Introducción a los Host Header Attacks|`Host`]] y que `X-Forwarded-For`.

## Qué rompe exactamente

Mandar `X-Forwarded-Proto: http` sobre una conexión HTTPS legítima puede provocar, según cómo use la app el valor:

| Decisión de la app | Consecuencia de mentirle |
| - | - |
| Emitir o no `Strict-Transport-Security` | <mark style="background: #FFB86CA6;">La app **deja de mandar HSTS**</mark> — y si consigues que esa respuesta se cachee, se lo quitas a todos |
| Poner el flag `Secure` en las cookies | Cookies de sesión emitidas **sin `Secure`**, viajables por HTTP plano |
| Redirigir a HTTPS (`if proto != https → 301`) | **Bucle de redirección** (el proxy ya está en HTTPS) → DoS del endpoint |
| Construir URLs absolutas | Enlaces, formularios y enlaces de reset generados con esquema `http://` → *downgrade* servido por el propio sitio |
| Decidir si la petición es "interna" | Un bypass más de los de [[07 - Bypass de autenticación por Host Header\|auth por cabecera]] |

Las variantes a probar, porque cada stack lee una distinta: `X-Forwarded-Proto`, `X-Forwarded-Protocol`, `X-Forwarded-Scheme`, `X-Url-Scheme`, `Front-End-Https: off`, `X-Forwarded-Ssl: off`, y la estándar del [RFC 7239](https://www.rfc-editor.org/rfc/rfc7239) `Forwarded: proto=http`.

```shell-session
# Línea base: ¿emite HSTS?
$ curl -sI https://target.htb/ | grep -i 'strict-transport\|set-cookie'

# ¿La app se cree la cabecera? Compara ambas respuestas
$ curl -sI https://target.htb/ -H 'X-Forwarded-Proto: http' | grep -i 'strict-transport\|set-cookie\|location'
```

> [!success]+ Por qué este hallazgo vale más de lo que parece
> Por sí solo, "la app omite HSTS si le mandas una cabecera" suena menor: solo te afecta a ti. <mark style="background: #8000E1A6;">El multiplicador es la caché</mark>. Si `X-Forwarded-Proto` resulta ser un [[02 - Identificación de parámetros unkeyed|parámetro unkeyed]], envenenas la respuesta sin HSTS —o con cookies sin `Secure`— y se la sirves a **todos los visitantes**, que es precisamente lo que el stripping clásico necesitaba un MitM para lograr.
>
> Es el patrón del módulo entero: una cabecera "inexplotable" se weaponiza con [[01 - Introducción a Web Cache Poisoning|cache poisoning]]. Pruébalo siempre que encuentres una app detrás de un CDN.

**La corrección** es la misma de todo este bloque: el borde debe <mark style="background: #FF5582A6;">**sobrescribir** `X-Forwarded-Proto`, no reenviar el valor del cliente</mark>, y la app no debe aceptarlo de ningún origen que no sea su proxy de confianza.

```nginx
# Nginx: fija el valor, no lo propaga
proxy_set_header X-Forwarded-Proto $scheme;
```

Nótese que `proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;` —que se ve en guías— hace justo lo contrario: <mark style="background: #FF5582A6;">propaga lo que mandó el cliente</mark>. Si lo encuentras en una revisión de configuración, es el bug.
# Realidad 2026 y bypasses

El SSL stripping "clásico" es hoy mucho más difícil, pero no ha muerto:

- Los navegadores traen **HTTPS-First / HTTPS-Only mode** (Chrome, Firefox) y envían `Upgrade-Insecure-Requests`.
- **Bypass de HSTS con dominios look-alike** (`sslstrip2` de Leonardo Nve, caplet `hstshijack` de bettercap): si el sitio no usa `includeSubDomains` ni preload, el atacante redirige a subdominios/homoglifos no cubiertos (`wwww.` , `web.`) que sí acepta HTTP.
- Ataques a la noción de tiempo (NTP) para caducar el `max-age` de HSTS.

> [!success] Qué reportas en un pentest web
> Aquí no lanzas ARP spoofing (eso es red interna): el hallazgo web es la **ausencia o debilidad de HSTS**. Revísalo siempre:
> - Falta la cabecera `Strict-Transport-Security` → SSL stripping trivial.
> - HSTS sin `includeSubDomains` → subdominios strippables.
> - Dominio **no** en la preload list → primera visita vulnerable.
>
> ```shell-session
> $ testssl.sh --headers target.htb      # comprueba HSTS y su config
> $ curl -sI https://target.htb | grep -i strict
> ```
> Ver la auditoría completa en [[11 - Detección, testeo y hardening de TLS]]. Este ataque conecta con los [[10 - Downgrade Attacks|Downgrade Attacks]]: ambos degradan la seguridad forzando un canal más débil.

## Referencias

- [Moxie Marlinspike — sslstrip (Black Hat 2009)](https://www.thoughtcrime.org/software/sslstrip/)
- [hstspreload.org](https://hstspreload.org/)
- [bettercap — módulo `arp.spoof`](https://www.bettercap.org/modules/ethernet/spoofers/arp.spoof/) (el envenenamiento ARP; el *hstshijack* es un **caplet** aparte, no este módulo)
- [RFC 7239 — Forwarded HTTP Extension](https://www.rfc-editor.org/rfc/rfc7239) — la alternativa estándar a las cabeceras `X-Forwarded-*`
- [PortSwigger Research — Racing past HTTPS-First](https://portswigger.net/research/racing-past-https-first) (Gareth Heyes, 8-dic-2026) — la discrepancia entre el interceptor y el throttle, la secuencia de tres pasos, los ~70 ms de ventana y que Chrome 154 es cuando cambió el valor por defecto. Consultado el 2026-12-21
