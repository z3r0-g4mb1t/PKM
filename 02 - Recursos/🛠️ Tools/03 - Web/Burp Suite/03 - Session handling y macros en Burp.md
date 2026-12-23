---
tags:
  - Web/Red-Team
  - Proxies
  - Herramientas
Descripción: "Las tres piezas que la gente confunde (cookie jar, regla y macro), cuál resuelve cada problema, y por qué tu macro no funciona aunque el test diga que sí"
Fecha de actualización: 2026-12-21
Nota previa: "[[02 - Bambdas - filtrar y clasificar tráfico con código]]"
Nota siguiente: "[[04 - Extensiones propias con la Montoya API]]"
Area: "[[Burp Suite.base|Burp Suite]]"
---

Lanzas un Intruder de 3.000 peticiones contra un endpoint autenticado. A las 200 el token caduca y las 2.800 restantes devuelven `401`. <mark style="background: #FFB86CA6;">El resultado no es "no hay bug": es un experimento inválido</mark>, y si no te das cuenta lo descartas como negativo.

Esto es lo que resuelve el *session handling* de Burp, y es la función que más separa a quien usa Burp en serio de quien lo usa como proxy. También es la peor documentada y la más frustrante de depurar, porque **falla en silencio**.

# Tres piezas distintas, y casi todo el mundo las mezcla

| Pieza | Qué es | Cuándo la necesitas |
| - | - | - |
| **Cookie jar** | Un almacén de cookies que Burp mantiene al margen de cada herramienta | Cuando la sesión va en cookies y basta con que Repeater/Intruder usen las que el navegador ya tiene |
| **Regla de session handling** | Un *si pasa esto, haz esto otro* que se aplica a las peticiones salientes | Cuando hay que **hacer algo** antes de cada petición: inyectar un valor, comprobar si sigues dentro, renovar |
| **Macro** | Una secuencia de peticiones grabada que Burp reproduce | Cuando renovar la sesión requiere **llamar a endpoints** (login, refresh, obtener un CSRF token) |

<mark style="background: #ADCCFFA6;">Una macro no hace nada por sí sola</mark>: es solo una grabación. Lo que la ejecuta es una regla. Y la regla no sabe cuándo ejecutarla si no le defines la condición. Ese encadenamiento —regla → condición → macro— es el modelo que hay que tener claro antes de tocar la UI, porque la interfaz no lo sugiere en absoluto.

# Qué mecanismo resuelve tu problema

La pregunta no es "cómo configuro una macro", es "qué parte está rota":

| Síntoma | Mecanismo |
| - | - |
| Repeater funciona, Intruder devuelve `401` desde la primera petición | **Cookie jar**: Intruder no está usando las cookies. Habilita que esa herramienta lea del jar |
| Todo funciona N minutos y luego deja de funcionar | **Regla con comprobación de sesión + macro de renovación** |
| Cada petición necesita un token CSRF distinto que viene de la respuesta anterior | **Macro con el parámetro derivado de la respuesta previa** |
| El token va en una cabecera (`Authorization: Bearer …`) que caduca | **Regla que fija la cabecera**, alimentada por una macro de *refresh* |
| El token se calcula a partir del cuerpo de cada petición (HMAC, firma) | Ninguno de estos — necesitas [[04 - Extensiones propias con la Montoya API\|una extensión]] |
| Solo quieres sustituir un valor fijo | Ninguno — [[04 - Modificación automática (Match and Replace)\|Match & Replace]] y listo |

<mark style="background: #FF5582A6;">La última fila es la que más tiempo ahorra</mark>: mucha gente monta una macro de 20 minutos para algo que son 10 segundos de Match & Replace. Si el valor no depende de nada, no montes maquinaria.

# El flujo del caso habitual

Objetivo: que Intruder pueda correr 3.000 peticiones sin perder la sesión.

1. **Graba la renovación con el proxy puesto.** Haz login (o dispara el *refresh*) con el navegador de Burp y comprueba en el historial que las peticiones están ahí, en orden. Las macros se construyen **a partir del historial del proxy**, así que si no está grabado, no existe.
2. **Crea la macro** seleccionando esas peticiones del historial. Normalmente son una o dos: el `POST /login`, o el `POST /oauth/token` con el *refresh token*.
3. **Pruébala aislada** antes de meterla en ninguna regla. Si la macro no devuelve una sesión válida por sí misma, el resto no va a funcionar y vas a depurar en el sitio equivocado.
4. **Crea la regla** y dale el ámbito correcto: las herramientas a las que aplica (marca Intruder, que es el caso) y el ámbito de URL (restríngelo al objetivo, no a todas las URLs).
5. **Define la condición**: que Burp compruebe si la sesión sigue siendo válida, y qué considera "inválida" — una expresión que aparezca en la respuesta cuando te han echado (`"login"`, `"unauthorized"`, un `302` hacia `/login`).
6. **Encadena**: si es inválida → ejecuta la macro.
7. **Verifica con Repeater antes de lanzar el Intruder.** Manda la misma petición dos veces con un minuto de diferencia y mira si la regla se disparó.

> [!warning]+ Las etiquetas exactas de la UI, pendientes de confirmar
> El modelo de arriba es correcto, pero **no doy por verificados los nombres literales de los botones**. La documentación de PortSwigger ([Sessions settings](https://portswigger.net/burp/documentation/desktop/settings/sessions), [Session handling rule editor](https://portswigger.net/burp/documentation/desktop/settings/sessions/session-handling-rules), [Macro editor](https://portswigger.net/burp/documentation/desktop/settings/sessions/macros)) solo se leyó parcialmente: la parte textual se cortó y el resto llegó como resumen, así que las etiquetas que siguen son aproximadas y hay que contrastarlas en la propia aplicación.
>
> Ruta: **`Settings → Sessions`**, con las reglas y las macros como **ajustes de proyecto** (aplican solo al proyecto abierto — <mark style="background: #FFB8EBA6;">cambiar de proyecto te las deja atrás</mark>, igual que las Bambdas).
>
> Acciones de regla que la documentación enumera, sin confirmar su redacción exacta: *añadir cookies del cookie jar* · *fijar una cookie o un valor de parámetro* · *comprobar si la sesión actual es válida y ejecutar sub-acciones según el resultado* · *pedir recuperación de sesión en el navegador* · *ejecutar una macro* · *ejecutar una macro posterior a la petición* · *invocar una extensión* · *fijar el valor de una cabecera* · *reemplazar partes de la petición* · *aplicar autenticación*.
>
> El editor de regla tiene dos pestañas, **`Details`** y **`Scope`**, y el ámbito se acota por herramienta, por URL (todas / el scope de la suite / uno propio) y por parámetros presentes en la petición.

# Por qué tu macro no funciona

Esta es la parte que no está escrita en ningún sitio y la que de verdad necesitas.

**1 · El `Test macro` pasa pero en vivo falla.** El test ejecuta la macro de forma aislada. En vivo, la macro corre *dentro* del contexto de la regla, y si la regla también manipula cookies, las dos cosas se pisan. Prueba la regla con **una sola petición en Repeater**, no con el botón de test.

**2 · La macro se ejecuta pero el valor no llega a la petición.** Grabar la macro no transfiere nada a la petición real. <mark style="background: #FF5582A6;">Si el token va en una cabecera, necesitas además una acción que **fije esa cabecera**</mark> con el valor que la macro obtuvo. La macro consigue el token; la regla lo coloca. Son dos pasos y la UI no obliga a hacer el segundo.

**3 · El parámetro derivado no se deriva.** Para un CSRF token que cambia en cada respuesta, el parámetro tiene que estar configurado para tomar su valor de una respuesta anterior, no un valor fijo. Si ves el mismo token repetido en todas las peticiones del Intruder, es esto: se quedó con el valor grabado.

**4 · El token está en el cuerpo JSON y Burp no lo ve como parámetro.** Burp reconoce parámetros de URL, de formulario y de cookie con naturalidad; un campo dentro de un JSON anidado no siempre lo es. Ahí se usa una **ubicación de parámetro personalizada** en la respuesta —se le dice a Burp entre qué dos cadenas está el valor— o se pasa a una extensión.

**5 · La regla no aplica a la herramienta que estás usando.** El ámbito por herramienta se olvida constantemente. Si el Intruder no está marcado, la regla no existe para el Intruder.

**6 · La condición de "sesión inválida" nunca casa.** Si pusiste que detecte la cadena `login` y el objetivo responde con un `401` y cuerpo vacío, la condición no se cumple nunca y la macro no se dispara jamás. <mark style="background: #8000E1A6;">Comprueba primero cómo responde **de verdad** el objetivo cuando te echa</mark>: mándale una petición con la cookie borrada y lee la respuesta. Esa respuesta es la que define la condición, no lo que supones.

> [!tip]+ El diagnóstico de 30 segundos
> Antes de desmontar nada: pon un filtro en el historial que te deje solo las peticiones de la macro, o añade una [[02 - Bambdas - filtrar y clasificar tráfico con código|Bambda]] que marque las respuestas con `Set-Cookie` de sesión. Si **no ves las peticiones de la macro en el historial** cuando lanzas el Intruder, la regla no se está disparando — es un problema de ámbito o de condición, y no de la macro. Si las ves pero la petición principal sigue fallando, la macro corre y el valor no se está transfiriendo. Ese único dato divide el problema por la mitad.

# Cookie jar: el caso fácil que se resuelve solo

Antes de montar nada, comprueba si tu problema es simplemente que una herramienta no lee las cookies. Por defecto <mark style="background: #ADCCFFA6;">el cookie jar se actualiza con el tráfico del **Proxy**</mark>, y las demás herramientas (Intruder, Scanner, Sequencer, Repeater, extensiones) se configuran aparte. Si navegas con el navegador de Burp y luego Repeater falla, suele bastar con dejar que lea del jar y añadir la acción de inyectar sus cookies.

Es el 60 % de los casos y son dos clics. Las macros son para el otro 40 %.

> [!info]+ Relación con otras notas
> La autorización **por rol** se prueba con [[10 - Extensiones y BApp Store|Autorize]], que necesita una sesión válida de dos usuarios — o sea que esta nota es su requisito previo. Para objetivos que firman cada petición, el camino es [[04 - Extensiones propias con la Montoya API|una extensión]]. Y para ataques donde el *timing* importa, ten en cuenta que una regla que renueva la sesión **inyecta peticiones extra** y rompe la medición: desactívala antes de un [[02 - El single-packet attack (modernización 2023)|single-packet attack]].

> [!info]+ Fuentes
> - [PortSwigger — Sessions settings](https://portswigger.net/burp/documentation/desktop/settings/sessions), [Session handling rule editor](https://portswigger.net/burp/documentation/desktop/settings/sessions/session-handling-rules) y [Macro editor](https://portswigger.net/burp/documentation/desktop/settings/sessions/macros), consultadas el 2026-12-21. **Las tres se leyeron solo parcialmente** (el contenido se truncó y el resto llegó como resumen), por lo que las etiquetas literales de la UI están marcadas como no verificadas en el callout correspondiente. El índice de `Settings` no publica página propia de *cookie jar*
> - El modelo de tres piezas, la tabla de decisión y los seis modos de fallo son propios, de uso de la herramienta
