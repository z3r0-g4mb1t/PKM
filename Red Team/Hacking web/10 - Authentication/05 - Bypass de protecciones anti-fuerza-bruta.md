---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Authentication
Descripción: "Toda la fuerza bruta de las notas anteriores choca con dos defensas: rate limiting y CAPTCHA. Ambas se implementan mal con frecuencia"
Fecha de actualización: 2026-12-17
Nota previa: "[[04 - Fuerza bruta de códigos 2FA y MFA]]"
Nota siguiente: "[[06 - Credenciales por defecto]]"
Area: "[[Authentication.base|Authentication]]"
---

Toda la fuerza bruta de las notas anteriores choca con dos defensas: **rate limiting** y **CAPTCHA**. Ambas se implementan mal con frecuencia. El catálogo completo de evasión vive en [[07 - Defensas anti-fuerza-bruta|Brute Forcing]]; aquí están los dos fallos clásicos en el contexto de autenticación, con sus instancias reales.

# Rate limiting confiado en cabeceras

El rate limiting suele indexarse por IP de origen. <mark style="background: #FFB8EBA6;">El problema: detrás de un reverse proxy, load balancer o CDN, la IP de la conexión es la del *middlebox*, no la del cliente</mark>. Para recuperar la IP real, muchas apps confían en una cabecera HTTP como `X-Forwarded-For`.

Pero esa cabecera la controla el atacante. <mark style="background: #FF5582A6;">Randomizando `X-Forwarded-For` en cada petición, el contador de rate limit nunca se acumula</mark> y la fuerza bruta vuelve a ser viable:

```http
POST /login HTTP/1.1
X-Forwarded-For: 13.37.4.2      ← un valor distinto por intento
```

Es un fallo real y recurrente: [CVE-2020-35590](https://nvd.nist.gov/vuln/detail/CVE-2020-35590) —en el plugin **Limit Login Attempts Reloaded** (< 2.17.4) de WordPress, no en el core— es exactamente esto. Otras variantes (doble `X-Forwarded-For`, `X-Real-IP`, race conditions, variación de endpoint) y la rotación real de IP con `fireprox`, en [[07 - Defensas anti-fuerza-bruta|el catálogo de Brute Forcing]].

# CAPTCHA: cuándo no sirve de nada

El `CAPTCHA` convierte la fuerza bruta automatizada en una tarea manual. En teoría la frena; en la práctica falla de varias formas:

- <mark style="background: #FFB86CA6;">**Solución en la respuesta**</mark>: si el valor esperado del CAPTCHA viaja en el HTML o en una cabecera/cookie, lo lees y lo respondes — el reto es decorativo. Inspecciona siempre el DOM y el tráfico.
- **Solo cliente**: el CAPTCHA se valida en JavaScript pero el endpoint no lo comprueba server-side. Envías la petición directa sin el campo y pasa.
- **No se invalida**: un token de CAPTCHA reutilizable se resuelve una vez y se reenvía en cada intento.
- **Resolución automatizada**: los solvers basados en IA (reconocimiento de imagen/voz) y servicios como 2captcha han erosionado el valor de los CAPTCHA clásicos. Un reCAPTCHA "no soy un robot" mal integrado se salta con frecuencia.

> [!warning]+ Un control presente no es un control efectivo
> El error de evaluación más común: ver un CAPTCHA o un mensaje de rate limit y asumir que el endpoint está protegido. <mark style="background: #8000E1A6;">Hay que probar el bypass</mark> — randomizar la cabecera, quitar el campo del CAPTCHA, repetir el token. Un "429" que desaparece al añadir `X-Forwarded-For` es un hallazgo reportable por sí mismo, independientemente de si luego revientas alguna cuenta.

Cuando el rate limiting es real e infranqueable por estas vías, el ataque cambia de eje: en vez de muchas contraseñas contra un usuario, pocas contra muchos ([[02 - Fuerza bruta de contraseñas en el login|password spraying]]).

# Race condition: el contador que no es atómico

La evasión más limpia de todas, porque <mark style="background: #ADCCFFA6;">no evade el límite: lo adelanta</mark>. Casi todas las protecciones anti-fuerza-bruta siguen la misma secuencia: **leer** el contador de intentos → **comparar** con el umbral → **validar** la credencial → **escribir** el contador incrementado. Si esas cuatro operaciones no son atómicas, existe una ventana —microsegundos— en la que *n* peticiones leen el mismo valor del contador y todas concluyen que tienen permiso.

PortSwigger llama a esta clase <mark style="background: #FFB86CA6;">***limit overrun***</mark>: no saltarse el límite, sino consumir *n* unidades de un límite de 1. Aplicada a la autenticación:

| Objetivo | Lo que consigue |
| - | - |
| OTP de 2FA con 3 intentos | <mark style="background: #FF5582A6;">Lanzar 50 códigos y que los 50 se validen antes de que el contador llegue a 3</mark> |
| Login con lockout a los 5 fallos | Probar 100 contraseñas por ciclo de bloqueo en vez de 5 |
| Token de reset de un solo uso | Consumirlo dos veces: una para leer, otra para fijar |
| Códigos de invitación o cupones | Canjear *n* veces el que vale una |

## El single-packet attack

El problema histórico de explotar esto por red era el **jitter**: dos peticiones enviadas a la vez no llegan a la vez, y la diferencia de llegada (decenas de milisegundos) es mayor que la ventana de la race. <mark style="background: #8000E1A6;">La técnica que lo resolvió es el *single-packet attack* de James Kettle</mark>: aprovechar la multiplexación de HTTP/2 para meter **el último byte de decenas de peticiones en un único paquete TCP**, de modo que el servidor las recibe completas simultáneamente y el jitter de red desaparece de la ecuación.

Esto es lo que implementa Turbo Intruder, y el mecanismo son dos llamadas. `gate` retiene una parte de cada petición en la cola; `openGate` libera todas a la vez:

```python
def queueRequests(target, wordlists):
    # HTTP/2 → Engine.BURP2 dispara el single-packet attack.
    # Si el objetivo solo habla HTTP/1 → Engine.THREADED o Engine.BURP (last-byte sync, con jitter).
    engine = RequestEngine(endpoint=target.endpoint,
                           concurrentConnections=1,
                           engine=Engine.BURP2
                           )

    # 'gate' retiene parte de cada petición hasta que se invoca openGate
    for i in xrange(20):
        engine.queue(target.req, gate='race1')

    # con todas las peticiones 'race1' encoladas, se sueltan sincronizadas
    engine.openGate('race1')


def handleResponse(req, interesting):
    table.add(req)
```

Para atacar un OTP, la única modificación es sustituir el cuerpo por un código distinto en cada iteración:

```python
    for code in range(100000, 100020):
        engine.queue(target.req, str(code), gate='race1')
    engine.openGate('race1')
```

<mark style="background: #FFB8EBA6;">`concurrentConnections=1` no es un detalle menor</mark>: el ataque necesita que todas las peticiones viajen por la **misma** conexión para poder compartir paquete. Subirlo rompe la sincronización y devuelve el jitter.

## Cómo se lee el resultado

La señal no es un `200`, es una **incoherencia**:

- Más respuestas de "código incorrecto" que el límite declarado → el contador no se incrementó por cada intento.
- `Timestamps` negativos en la tabla de Turbo Intruder → el servidor respondió antes de recibir la petición completa; la sincronización no funcionó y hay que revisar el motor.
- Dos respuestas de éxito para un token de un solo uso → doble consumo confirmado.
- La misma petición repetida sin `gate` da `429` y con `gate` no → <mark style="background: #FF5582A6;">confirmación directa de que el límite es vulnerable a *overrun*</mark>, y vale como hallazgo aunque no se llegue a adivinar ningún código.

> [!warning]+ Qué invalida la prueba
> Un *rate limit* implementado en el **borde** (CDN, WAF) con un contador atómico en memoria compartida no es vulnerable a esto, y un balanceador que reparta las peticiones entre varios backends tampoco: cada backend ve pocas peticiones y la ventana se diluye. Si el ataque no funciona, antes de descartar la vulnerabilidad hay que comprobar por `concurrentConnections=1` que todo fue por una conexión, y mirar si la respuesta trae cabeceras de CDN. <mark style="background: #8000E1A6;">La defensa correcta no es un contador más rápido: es una restricción de unicidad o un bloqueo a nivel de base de datos</mark> (`SELECT ... FOR UPDATE`, `UNIQUE` sobre el par código-usuario), que hace imposible el doble consumo por construcción.

# Account lockout: un arma de doble filo

La tercera defensa clásica es el **account lockout**: bloquear la cuenta tras N intentos fallidos. Frena la fuerza bruta online, pero mal calibrado se convierte en un vector ofensivo por sí mismo.

> [!important]+ Lockout como DoS dirigido (OWASP WSTG-ATHN-03)
> Si el lockout se dispara con **pocos intentos** y no hay CAPTCHA ni *backoff* progresivo, un atacante puede **bloquear a voluntad la cuenta de una víctima concreta** fallando su login repetidamente — <mark style="background: #FFB86CA6;">sin necesitar su contraseña</mark>. Es un DoS dirigido: bloquear al admin durante una ventana de ataque, o la cuenta de un competidor en pleno checkout. <mark style="background: #FF5582A6;">Es un hallazgo reportable en bug bounty</mark> aunque nunca comprometas la cuenta. Cómo probarlo: falla el login de una cuenta conocida N veces y comprueba si se bloquea, con qué umbral, y si reactivarla exige acción del usuario legítimo. El diseño correcto usa lockout **temporal con backoff exponencial** + CAPTCHA, no bloqueo permanente disparado a las primeras de cambio.

> [!info]+ Fuentes
> - [PortSwigger — Bypassing brute-force protection](https://portswigger.net/web-security/authentication/password-based)
> - [CVE-2020-35590 — plugin *Limit Login Attempts Reloaded* (WordPress), X-Forwarded-For rate limit bypass](https://nvd.nist.gov/vuln/detail/CVE-2020-35590)
> - [PortSwigger — Smashing the state machine](https://portswigger.net/research/smashing-the-state-machine) (James Kettle): origen del *single-packet attack* y de la clase *limit overrun*. El script de `gate`/`openGate` es el ejemplo `race-single-packet-attack.py` del [repo de Turbo Intruder](https://github.com/PortSwigger/turbo-intruder), con sus propios comentarios
> - Catálogo de evasión: [[07 - Defensas anti-fuerza-bruta]]
