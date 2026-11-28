---
tags:
  - C2
  - Red-Team
  - Pentesting/Post-Explotacion
Descripción: "El compromiso central de todo C2 moderno: el modelo asíncrono por check-in (sleep/jitter) frente a la sesión interactiva en tiempo real, y cuándo usar cada uno"
Fecha de actualización: 2026-11-23
Nota previa: "[[00 - Qué es un C2 y el modelo de operación]]"
Nota siguiente: "[[02 - Canales y protocolos de C2]]"
Area: "[[Fundamentos de C2.base|Fundamentos de C2]]"
---
---

Todo C2 moderno ofrece dos modos de operar un implante, y la elección entre ellos es la primera decisión de OPSEC de cualquier engagement. El vocabulario lo fijó **Cobalt Strike** con su `Beacon`, y el resto del ecosistema lo heredó.

# El modelo asíncrono — el beacon

<mark style="background: #ADCCFFA6;">Un **beacon** es un implante que duerme la mayor parte del tiempo y solo despierta cada cierto intervalo para preguntar al servidor si hay trabajo pendiente</mark>. Tres parámetros lo gobiernan:

- **`sleep` / `interval`** — cuánto duerme entre *check-ins* (p. ej. 60 s).
- **`jitter`** — porcentaje de aleatoriedad que se suma o resta al intervalo para que los check-ins no caigan en un reloj perfecto.
- **`check-in`** — la llamada en sí: "¿tienes tareas para mí?" → recibe la cola → ejecuta → devuelve resultados en el siguiente ciclo (o en el mismo, según el canal).

Con `interval` 60 s y `jitter` 30 %, el implante llama a casa en algún momento **entre 42 y 78 segundos** cada vez. Ese desorden es deliberado: un canal que late en un intervalo fijo es el patrón que cazan las analíticas de *beaconing* como **RITA** o Zeek, midiendo la regularidad temporal de las conexiones a un mismo destino. <mark style="background: #FFB8EBA6;">El jitter rompe el patrón ingenuo, pero los NDR modernos modelan la distribución y el jitter uniforme también se detecta</mark> — por eso importa además el *canal* por el que viaja (ver [[02 - Canales y protocolos de C2]]).

El precio del sigilo es la **latencia**: cada tarea tarda hasta un `interval` en empezar, y las tareas de una misma check-in se ejecutan en orden (FIFO) y bloquean. <mark style="background: #FF5582A6;">Una tarea larga retrasa el resultado de todas las que compartan ese check-in</mark> — en la práctica, las tareas largas (un `screenshot` recurrente, un port-scan) se lanzan en su propio ritmo para no congelar la cola.

# El modelo interactivo — la sesión

<mark style="background: #ADCCFFA6;">Una **sesión** mantiene un canal en vivo —conexión persistente o *long-polling*— con respuesta inmediata</mark>, como una shell de toda la vida pero dentro del framework. Es lo que necesitas para lo que no tolera latencia:

- Una `shell` o un `proxy SOCKS` fluido.
- *Port forwarding* interactivo.
- Depurar algo en el momento, iterar rápido sobre un host.

El coste es el inverso: <mark style="background: #FFB86CA6;">un canal constante es ruidoso y fácil de modelar</mark>. Una conexión TLS que dura horas contra el mismo destino, con tráfico continuo, es exactamente lo que un analista busca.

# La disciplina operativa

La regla del operador maduro: **beacon por defecto, sesión solo cuando la necesitas y por el menor tiempo posible**.

- Durante el reconocimiento y la espera, `sleep` largo (minutos, horas si el engagement es lento) para desaparecer del radar.
- Cuando vas a trabajar activamente, bajas el `sleep` a unos segundos para ganar interactividad, haces el trabajo, y vuelves a subirlo.
- Si necesitas interactividad real, abres una sesión desde el beacon, operas, y la **cierras** en cuanto acabas, dejando el beacon latiendo.

# Cómo lo implementa Sliver

Sliver materializa los dos modos de forma explícita y con una restricción importante:

- Se genera un implante en **beacon mode** o en **session mode** (`generate beacon` vs `generate`). El prompt lo refleja: <mark style="background: #FFB8EBA6;">rojo para una sesión, azul para un beacon</mark>.
- Un beacon puede abrir una sesión interactiva con el comando `interactive`, y cerrarla con `close` sin matar el implante — el beacon sigue latiendo mientras la sesión está abierta.
- Solo puede abrir sesión **por un protocolo C2 con el que se compiló**: si no metiste `--http` al generar, no habrá sesión HTTP.
- La conversión es de ida: <mark style="background: #8000E1A6;">un implante compilado como *session* no se puede pasar a *beacon*</mark> (al revés sí, vía `interactive`). Es una decisión de planificación: si quieres las dos opciones, genera en beacon mode.

El detalle de generación está en [[03 - Generación de implantes - beacons vs sessions]] y la interacción en [[10 - Interacción - sessions y beacons]].

> [!info]+ Fuentes
> [Sliver Docs — Getting Started (beacon vs session)](https://sliver.sh/docs?name=Getting+Started); el modelo `sleep`/`jitter` y la detección de beaconing en [MITRE ATT&CK T1029/T1573](https://attack.mitre.org/tactics/TA0011/) y la herramienta [Active Countermeasures RITA](https://www.activecountermeasures.com/free-tools/rita/). Consultadas 2026-11-23.
