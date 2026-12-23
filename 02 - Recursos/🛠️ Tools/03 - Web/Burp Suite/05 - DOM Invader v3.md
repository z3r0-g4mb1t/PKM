---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - XSS
  - Tipo/Arsenal
Descripción: "Qué trae la reescritura de diciembre de 2026 - confirmación de hallazgos, veredicto de defensas por sink, escaneo de parámetros y una API de comandos para agentes"
Fecha de actualización: 2026-12-21
Nota previa: "[[04 - Extensiones propias con la Montoya API]]"
Nota siguiente:
Area: "[[Burp Suite.base|Burp Suite]]"
---

DOM Invader se reescribió entero en TypeScript y salió con **Burp 2026.12.2**, sustituyendo a la extensión original en el navegador de Burp. No es un cambio cosmético: pasa de "marca dónde llega el canario" a <mark style="background: #ADCCFFA6;">decirte si el hallazgo es explotable y qué defensa lo bloquea</mark>.

# Lo que resuelve: el triaje de hallazgos del DOM

El problema de la v2 era el ruido. El canario aparecía en veinte sinks y había que comprobar a mano cuáles eran reales. La v3 ataca eso por dos vías:

## Confirmación

El payload lleva un **número por ejecución**, y la herramienta comprueba si ese número llega a ejecutarse. El veredicto es explícito:

| Veredicto | Significado |
| - | - |
| `Confirmed` | El payload ejecutó. Es real |
| `Not confirmed` | Llegó al sink pero no ejecutó |
| `Can't confirm` | No se pudo determinar — requiere revisión manual |

<mark style="background: #FFB86CA6;">`Can't confirm` es la categoría útil</mark>: separa "no explotable" de "no lo sé", que es justo donde se pierden los hallazgos buenos.

## Veredicto de defensas, por sink

Para cada sink evalúa la CSP y las Trusted Types del frame y da un veredicto:

| Veredicto | Qué significa |
| - | - |
| `Not blocked` | Nada lo impide |
| `Restricted` | Hay restricción parcial |
| `Blocked` | La política lo bloquea |
| `Blocked (seen)` | El navegador **reportó la violación** — confirmado en ejecución, no deducido de la política |

Esto es lo que antes había que razonar a mano leyendo la CSP junto al sink. Conecta directamente con [[05 - Bypass de CSP|el bypass de CSP]]: si un sink sale `Restricted`, ahí es donde buscar el gadget.

# Lo nuevo que no existía

**Escaneo de parámetros de URL** — prueba cada parámetro en frames ocultos y puede seguir el canario `'"<>\` para reportar, carácter a carácter, si **se conserva, se codifica o se elimina**. Es un mapa de filtrado por parámetro, automático; el trabajo que normalmente se hace con [[08 - Fuzzing web - Burp Intruder y ZAP Fuzzer|Intruder]] y una lista de caracteres.

**Nuevas superficies escaneadas**:

- **DOM clobbering** → [[08 - DOM Clobbering]]
- **Gadgets de atributos HTML**
- **JSON y XML que la página lee** (no solo parámetros)
- **Gadgets de prototype pollution**, con plantillas de contaminación personalizables → [[09 - Prototype Pollution hacia XSS]]

**Sinks de petición sin depurador**: marca `fetch`, `XMLHttpRequest`, `WebSocket`, `EventSource`, `sendBeacon` y la base de `new URL` sin necesidad de activar el depurador de Chrome. Útil para [[14 - Client-Side Path Traversal (CSPT)|CSPT]] y para [[12 - XSS vía postMessage|postMessage]].

**Mensajes web ampliados**: `BroadcastChannel`, `MessagePort`, workers y **service workers**, con suplantación de origen.

**Pestaña de memoria**: dónde aparecen URLs y posiciones del canario en la memoria de JavaScript.

# La API de comandos (lo interesante para automatizar)

La v3 expone una API pensada para que la maneje un agente, no solo un humano:

```text
tasks.list · tasks.get · settings.forTask · findings.list · findings.confirm
```

<mark style="background: #8000E1A6;">Eso significa que el escaneo del DOM se puede orquestar desde fuera</mark> —lanzar tareas, leer hallazgos y pedir confirmación— y encaja con lo que ya se puede hacer desde la [[04 - Extensiones propias con la Montoya API|Montoya API]] en el lado servidor. El artículo de lanzamiento incluye una demo con Burp AT.

> [!warning]+ Dos ajustes que importan en un engagement
> - **La tasa de escaneo es de 5 peticiones por segundo por defecto.** Con escaneo de parámetros activo eso se multiplica por el número de parámetros: en un objetivo con rate limiting o WAF, bájala antes de empezar.
> - **Los escaneos pueden eliminar la CSP y `X-Frame-Options` de los frames ocultos** para poder probar. Es necesario para la herramienta y es inofensivo (solo afecta a los frames que ella crea), pero conviene saberlo antes de concluir que "la CSP del objetivo no se aplica".
>
> Las funciones de depurador requieren el depurador de Chrome, y un *shadow root* cerrado oculta los frames de escaneo a la página — un falso negativo estructural que conviene tener presente.

> [!info]+ Compatibilidad
> El artículo afirma que **todos los casos de prueba originales siguen pasando**, así que la v3 no pierde cobertura respecto a la v2. Los bancos de prueba públicos están en `portswigger-labs.net/dom-invader/` y `portswigger-labs.net/dom-invader-prototype-pollution/`.

## Fuentes

- [PortSwigger Research — DOM Invader v3](https://portswigger.net/research/dom-invader-v3) (Gareth Heyes, 11-dic-2026) — todo el contenido de esta nota: los veredictos de confirmación y de defensas, las superficies nuevas, los sinks de petición sin depurador, la API de comandos, la tasa de 5 req/s por defecto y la eliminación de CSP en frames ocultos
- Versión de lanzamiento: Burp 2026.12.2
- Consultado el 2026-12-21
