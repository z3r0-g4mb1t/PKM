---
tags:
  - Blue-Team
  - Redes
  - Tipo/Introduccion
Descripción: "IDS e IPS desde el lado que los opera: qué se bloquea de verdad, cómo saber si el sensor ve lo que crees y qué hacer con una alerta"
Fecha de actualización: 2026-12-26
Nota previa: 
Nota siguiente: 
Area: "[[IDS e IPS.base|IDS e IPS]]"
---

<mark style="background: #ADCCFFA6;">Un **IDS** observa el tráfico y avisa; un **IPS** se sitúa en el camino del tráfico y además lo corta</mark>. La diferencia no es de capacidad de detección —el motor suele ser el mismo— sino de **dónde está conectado** y de qué pasa cuando se equivoca. Esa distinción gobierna todo lo demás: un IDS que falla genera una alerta inútil, un IPS que falla tira producción.

El funcionamiento interno de los motores (anatomía de una regla de Suricata, qué hace Zeek, qué se ve bajo TLS) está explicado desde la óptica del atacante en [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]], y no se repite aquí. <mark style="background: #FFB8EBA6;">Esta nota cubre lo que esa no toca: operarlos</mark>.

# IDS, IPS y NDR: tres cosas distintas

| | IDS | IPS | NDR |
| --- | --- | --- | --- |
| Conexión | Fuera de banda (SPAN/TAP) | **En línea** | Fuera de banda |
| Ante un positivo | Alerta | Alerta y **bloquea** | Alerta y da contexto |
| Coste de un falso positivo | Ruido para el analista | <mark style="background: #FF5582A6;">Corte de servicio</mark> | Ruido |
| Coste de un falso negativo | Ataque no visto | Ataque no visto | Ataque no visto |
| Si el dispositivo cae | El tráfico sigue | <mark style="background: #FFB86CA6;">El tráfico se detiene</mark> (o pasa sin inspección, según el *fail* configurado) | El tráfico sigue |
| Modelo | Firmas y heurística | Firmas y heurística | Comportamiento y metadatos |

<mark style="background: #8000E1A6;">La asimetría del IPS es lo que define su despliegue</mark>: como un falso positivo corta tráfico real, en la práctica nadie activa en modo bloqueo todo el conjunto de reglas. Se bloquea un subconjunto corto y muy fiable, y el resto se queda en alerta. Un «tenemos IPS» que en realidad significa «tenemos 30 reglas en bloqueo y 40.000 en alerta» es la situación normal, no una anomalía.

> [!important]+ `fail-open` o `fail-close`: la decisión que nadie documenta
> Un IPS en línea necesita saber qué hacer si se muere o se satura. **Fail-open** deja pasar el tráfico sin inspeccionar —se prioriza la disponibilidad— y **fail-close** lo detiene —se prioriza el control—. Casi todo el mundo elige fail-open sin decirlo, lo que significa que <mark style="background: #FF5582A6;">saturar el sensor equivale a desactivarlo</mark>.
>
> Es una pregunta de auditoría excelente precisamente porque la respuesta suele ser «no lo sé»: si el IPS va en fail-open y el atacante puede generar carga, tiene una vía de evasión que no requiere tocar ni una firma.

# Lo que el sensor no ve, no existe

Un motor perfecto conectado donde no pasa nada no detecta nada. <mark style="background: #8000E1A6;">Lo que de verdad limita a un IDS no son sus reglas, es su visibilidad</mark> — y esa es una propiedad del despliegue, no del producto.

La doctrina de colocación (por qué concentrar todo en el *egress* deja ciego el tráfico este-oeste, qué tipos de sensor hay y dónde van) está desarrollada en [[01 - Sensores defensivos - tipos y colocación]] y no se repite aquí. Lo que sí es específico del IDS es **cómo se mide si está viendo lo que crees que ve**, que es un problema distinto y mucho peor, porque falla en silencio.

Tres formas de estar ciego sin saberlo:

| Causa | Qué ocurre | Cómo se detecta |
| --- | --- | --- |
| **SPAN saturado** | Un puerto espejo de 1 Gb replicando varios enlaces de 1 Gb **descarta paquetes**. La consola no dice «estoy ciego», dice que todo va bien | Contadores de descarte del propio motor |
| **Tráfico que no cruza el sensor** | VM a VM en el mismo hipervisor, contenedores en el mismo nodo, dos equipos en el mismo switch | Comparar el volumen visto con el esperado del enlace |
| **Reensamblado desbordado** | Con demasiados flujos simultáneos, el motor deja de reensamblar y la inspección cae a paquete suelto | Contadores de `flow` y de memoria del motor |

> [!warning]+ Comprueba la visibilidad antes que las reglas
> El orden correcto al evaluar un despliegue es: primero **qué tráfico ve el sensor**, después qué reglas tiene. Al revés se pierde el tiempo afinando firmas sobre un enlace donde no pasa lo que importa.
>
> En Suricata las métricas están en `stats.log` y en el contador `capture.kernel_drops`, que es el que importa: <mark style="background: #FF5582A6;">un porcentaje de descarte distinto de cero significa que la detección es probabilística</mark>, no determinista. Conviene decirlo con esas palabras en un informe, porque cambia el valor de todas las conclusiones que se apoyan en «el IDS no vio nada».

# El tuning es el trabajo, no un ajuste

Un conjunto de reglas recién instalado produce miles de alertas diarias, casi todas irrelevantes para ese entorno concreto. Si nadie las afina, el resultado es predecible y es el peor de todos: <mark style="background: #FF5582A6;">el analista aprende a ignorar la consola</mark>, y a partir de ahí el IDS es un gasto, no un control.

Afinar significa cuatro cosas, en este orden:

1. **Definir las variables de red de verdad.** `$HOME_NET`, `$EXTERNAL_NET`, `$HTTP_SERVERS`, `$DNS_SERVERS`. Son lo primero porque la mitad de las reglas dependen de la dirección del flujo: con `$HOME_NET` mal puesto, una regla de tráfico saliente se dispara con el entrante.
2. **Desactivar lo que no aplica.** Reglas de productos que no existen en el parque. No es pereza: cada regla activa consume inspección y cada alerta imposible resta atención.
3. **Suprimir y acotar por origen.** El escáner de vulnerabilidades propio, el servidor de backup, el monitor que hace barridos legítimos. En Suricata, `threshold.config` permite `suppress` por firma y dirección, que es preferible a desactivar la regla entera: sigue viva para el resto de la red.
4. **Escribir reglas propias para lo que es tuyo.** Nadie publica una firma para el protocolo interno de tu ERP ni para la ruta de administración que solo tú conoces. Ahí es donde un IDS deja de ser genérico.

> [!important]+ Lo que un atacante asume sobre tu tuning
> Vale la pena verlo desde el otro lado. El operador ofensivo da por hecho dos cosas, y suele acertar: que **los perfiles por defecto de las herramientas están firmados** —así que personaliza el suyo— y que **lo personalizado no lo está**, porque nadie publica reglas para tráfico que no ha visto nunca.
>
> <mark style="background: #8000E1A6;">La consecuencia defensiva es la inversa de lo que parece</mark>: tus reglas propias, las que describen qué es normal *en tu red*, son las que un atacante no puede anticipar. Las firmas públicas detectan al que no se molestó; las propias, al que sí. Por eso el punto 4 de la lista no es opcional aunque sea el más caro.

# Qué hacer con una alerta

Una alerta no es un incidente: es una hipótesis que hay que confirmar o descartar. El triaje mínimo:

| Pregunta | Dónde se responde |
| --- | --- |
| ¿Qué dice exactamente la firma que ha visto? | El `msg` y el `classtype` de la regla, leyendo la regla, no el título de la consola |
| ¿Se consumó o solo se intentó? | La respuesta del servidor: un `404` tras un intento de explotación cambia la conclusión |
| ¿Es vulnerable el destino? | Inventario y nivel de parche del host concreto |
| ¿Hay más contexto en el mismo flujo? | Los logs de Zeek (`conn`, `http`, `dns`, `ssl`) o el `pcap` si se guardó |
| ¿Es un patrón o un hecho aislado? | Buscar la misma firma por origen y por destino en una ventana amplia |

<mark style="background: #FFB86CA6;">La tercera fila es la que más alertas cierra</mark>: la mayoría de los intentos de explotación que ve un sensor perimetral son escaneo automatizado contra software que la organización ni siquiera tiene. Y la cuarta es la que convierte una alerta en una investigación: el valor de Zeek no es detectar, es que cuando algo pasa existe el registro de qué más ocurrió en ese flujo ([[Análisis del tráfico de red]]).

> [!danger]+ El modo de fallo que de verdad importa
> No es el falso positivo ni el falso negativo. Es la **alerta correcta que nadie miró**. Las intrusiones conocidas que se investigaron después suelen tener, en el registro, la alerta que lo habría parado, disparada semanas antes y perdida entre el ruido.
>
> Es un problema de proceso, no de tecnología: <mark style="background: #FF5582A6;">un conjunto de reglas sin afinar y sin nadie asignado a revisarlo produce exactamente el mismo resultado que no tener IDS</mark>, con el coste añadido de creer que se tiene. Si solo se puede hacer una cosa, afinar hasta un volumen que una persona pueda revisar de verdad vale más que añadir firmas.

> [!info]+ Fuentes y relación con el lado ofensivo
> Los motores por dentro, la anatomía de una regla de Suricata, qué ve Zeek y qué queda expuesto bajo TLS: [[10 - IDS, IPS y NDR por dentro - Suricata, Snort y Zeek]]. Los WAF, que son el equivalente en capa 7 y tienen su propia lógica de *anomaly scoring*: [[09 - WAF por dentro - motores, reglas y anomaly scoring]]. Documentación de referencia de los motores: [Suricata](https://docs.suricata.io/), [Zeek](https://docs.zeek.org/). Proceso de análisis y recogida de tráfico: [[Análisis del tráfico de red]] y [[Proceso de análisis]].
