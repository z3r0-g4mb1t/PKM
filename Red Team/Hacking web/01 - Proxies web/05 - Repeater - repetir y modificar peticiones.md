---
tags:
  - Web/Red-Team
  - Pentesting/Explotacion
  - Proxies
Descripción: "El bucle central del testing manual: del historial a Repeater iterando payloads, con grupos de pestañas y envío en paralelo single-packet"
Fecha de actualización: 2026-12-21
Nota previa: "[[04 - Modificación automática (Match and Replace)]]"
Nota siguiente: "[[06 - Codificación y decodificación]]"
Area: "[[Proxies web.base|Proxies web]]"
---
Interceptar, modificar, reenviar y comprobar en el navegador son 5-6 pasos por cada intento. Para enumerar un sistema probando comando tras comando, es inviable. <mark style="background: #ADCCFFA6;">`Repeater` (Burp) y el `Request Editor` (ZAP) permiten reenviar cualquier petición ya capturada, modificarla al vuelo y ver la respuesta en la misma ventana</mark> — sin interceptar nada. Es donde el pentester pasa la mayor parte del tiempo.

# El historial: el punto de partida

Todo lo que pasa por el proxy queda en el **historial**: Burp en `Proxy > HTTP History`, ZAP en su pestaña `History`. Ambos filtran y ordenan (imprescindible cuando hay miles de peticiones).

![Historial HTTP de Burp con las peticiones POST/GET, sus códigos de estado, URL y tipo MIME.](burp_history_tab.png)

> [!important]+ Original vs. editado (gotcha de Burp)
> Burp guarda **tanto** la petición original como la modificada; si editaste una, la cabecera del panel dice `Original Request` y puedes cambiar a `Edited Request` para ver lo que de verdad se envió. <mark style="background: #FFB8EBA6;">ZAP solo muestra la petición final.</mark> Ambos mantienen además historial de **WebSockets** (conexiones asíncronas tras la carga) — relevante en testing avanzado.

# Repeater (Burp)

Localiza la petición en el historial (o en cualquier sitio), `CTRL+R` para enviarla a `Repeater`, `CTRL+SHIFT+R` para ir a la pestaña, y `Send`. La respuesta aparece al lado. Modificas, reenvías, observas — el **bucle central** del testing manual:

![Pestaña Repeater de Burp con una petición POST a /ping modificada con command injection y la respuesta con el listado de ficheros.](burp_repeat_modify.png)

<mark style="background: #FFB86CA6;">Cambiar el comando y obtener su salida al instante</mark> convierte la enumeración por command injection en algo tan ágil como una shell. Atajo útil: clic derecho → `Change Request Method`<mark style="background: #FF5582A6;"> alterna POST/GET sin reescribir la petición</mark>.

> [!important]+ Repeater moderno (2025)
> - **Shadow Repeater** (Burp AI, Pro): mientras pruebas a mano, muta en segundo plano tu petición probando variaciones del payload y avisa si alguna cambia la respuesta — amplía tu ataque manual sin esfuerzo (ver [[Burp Suite.base|ficha de Burp]]).
> - **Grupos de pestañas**: agrupa peticiones relacionadas y envíalas en paralelo o en secuencia — la diferencia entre los dos modos está desglosada más abajo, porque elegir mal invalida el resultado.

## Lo que casi nadie usa de Repeater

Tres funciones que cambian el día a día y que no están a la vista:

1. **El historial *dentro* de la pestaña.** Las flechas `<` y `>` junto a `Send` recorren **todas las versiones de la petición que has enviado en esa pestaña**, con su respuesta. <mark style="background: #FF5582A6;">Es la red de seguridad para la pregunta "¿qué narices mandé hace cuatro intentos, cuando funcionó?"</mark> — la que normalmente se responde reconstruyendo de memoria. Vas atrás, lo lees, y sigues.
2. **Notas y color por pestaña.** Una sesión larga acaba con veinte pestañas llamadas `1`, `2`, `3`. Renombrarlas por lo que prueban y colorear las que tienen algo vivo convierte Repeater en el cuaderno del engagement. Al reportar, la pestaña **es** la evidencia.
3. **Sacar la petición fuera.** `Copy as curl command` te lleva la petición exacta —con cookies, cabeceras y cuerpo— a la terminal, a un script o a un reporte. Es el puente para probar con otra herramienta sin reconstruir nada a mano, y el formato en el que un PoC se lee mejor en un informe.

## Grupos de pestañas: en paralelo ≠ en secuencia

El matiz importa porque son **dos ataques distintos**:

| **Modo de envío**                       | **Qué consigue**                                                                                                                                                                                                                                     |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| *En paralelo* (*single-packet*, HTTP/2) | Que varias peticiones se procesen en la **misma ventana de tiempo**, eliminando el *jitter* de red. Es la base del ataque de [[02 - El single-packet attack (modernización 2023)\|race conditions]]                                                  |
| *En secuencia, una sola conexión*       | Que varias peticiones viajen **por la misma conexión TCP/TLS**, en orden. Es lo que necesitan los ataques de [[06 - Introducción a HTTP Request Smuggling\|smuggling]] y de desincronización, donde lo que importa es qué ve el back-end en el flujo |
| *En secuencia, conexiones separadas*    | Reproducir un flujo multi-paso tal cual (login → acción → verificación)                                                                                                                                                                              |

<mark style="background: #ADCCFFA6;">Elegir "en secuencia" cuando querías "en paralelo" produce un falso negativo limpio</mark> en una race condition: las peticiones llegan ordenadas, el servidor las procesa ordenadas, y concluyes que no hay bug.

## HTTP/2 y los pseudo-encabezados

Burp habla HTTP/2 de forma nativa y el **Inspector** deja editar los pseudo-encabezados (`:method`, `:path`, `:authority`, `:scheme`) por separado del resto. Dos consecuencias prácticas:

- `:authority` es el equivalente del `Host` en HTTP/2, así que todo lo que pruebas inyectando en `Host` se prueba también ahí — y a menudo solo una de las dos vías está filtrada.
- Poder construir a mano una petición HTTP/2 malformada es el requisito para [[14 - HTTP2 Downgrading|downgrade smuggling]]: el front-end la traduce a HTTP/1.1 y el desajuste es el bug.

> [!tip]+ Antes de dar por negativo un intento
> Comprueba que estás mirando lo que crees. La pestaña `Render` enseña la respuesta como la vería el navegador, que no es lo mismo que el HTML crudo; y el selector de `Pretty`/`Raw`/`Hex` cambia lo que ves, no lo que mandas. <mark style="background: #FFB8EBA6;">En `Pretty`, Burp reformatea JSON y XML</mark>: si tu payload depende de espacios, saltos de línea o un orden exacto, trabaja en `Raw`.

# Request Editor y HUD (ZAP)

En ZAP, clic derecho sobre la petición → `Open/Resend with Request Editor`, modificas y `Send`. El menú `Method` cambia el verbo HTTP. Desde el **HUD**, `Replay in Console` muestra la respuesta en la propia ventana, o `Replay in Browser` la renderiza.

> [!important]+ El flujo profesional real
> <mark style="background: #FF5582A6;">El 80% del hacking web manual es: navegar con interceptación off → encontrar la petición interesante en el historial → mandarla a Repeater → iterar payloads.</mark> Repeater es donde pruebas un `' OR 1=1`, ajustas un payload de [[00 - Introducción a XSS|XSS]], afinas un [[02 - Ataques a la verificación de firma JWT|JWT]] manipulado o reenvías el login para capturar dos tokens. Domínalo y casi todo lo demás es accesorio.

Como se ve en la petición `POST`, los datos van **URL-encoded** — manejar ese encoding correctamente es esencial y es lo siguiente.

> [!info]+ Fuentes
> - [PortSwigger — Burp Repeater](https://portswigger.net/burp/documentation/desktop/tools/repeater)
