---
tags:
  - IA/Defensa
  - IA/LLM
  - IA
  - Tipo/Defensa
Descripción: "Las dos mitigaciones intuitivas del canal de streaming están publicadas como insuficientes, y la caché de prompts filtra entre usuarios sin posición de red privilegiada"
Fecha de actualización: 2026-12-09
Nota previa: "[[11 - Defender la memoria de un agente]]"
Nota siguiente: "[[13 - Límites de las defensas y cómo se rompen]]"
Area: "[[Defensa de IA.base|Defensa de IA]]"
---

<mark style="background: #ADCCFFA6;">Los canales laterales de inferencia son el único apartado de esta carpeta donde la defensa es un problema de ingeniería de sistemas y no de modelos — y donde las dos mitigaciones que a cualquiera se le ocurren primero están publicadas como insuficientes.</mark>

Dos canales, con propiedades defensivas muy distintas:

| Canal | Qué filtra | Qué necesita el atacante |
| - | - | - |
| **Tamaños y tiempos del streaming** | Longitud y, con ello, contenido de la respuesta | Posición de observación del tráfico |
| **Aciertos de caché de prompts** | <mark style="background: #FF5582A6;">Si otro usuario envió un prefijo concreto</mark> | Solo una cuenta y un reloj |

El segundo es el que importa más, por lo que **no** necesita.

# El canal de streaming

El mecanismo: con `Content-Encoding` y respuestas incrementales, cada token produce un paquete cuyo **tamaño** correlaciona con la longitud del token emitido. Sobre TLS el contenido va cifrado, pero el tamaño y el tiempo no.

<mark style="background: #FFB86CA6;">Las dos mitigaciones intuitivas —agrupar tokens antes de enviarlos, y rellenar cada paquete a un tamaño fijo— están **publicadas como insuficientes**.</mark> La agrupación reduce la resolución pero deja una señal explotable, y el relleno a tamaño fijo filtra por el **número** de paquetes.

Lo que sí se sostiene en la literatura: <mark style="background: #FF5582A6;">**relleno aleatorio de longitud variable**</mark>. Rompe la correlación tamaño↔contenido sin dejar el recuento de paquetes como canal residual.

Para un defensor, en orden:

1. **Relleno aleatorio variable** en la capa de transporte de la respuesta. Es la única con respaldo.
2. **No transmitir en streaming** lo sensible. Si la respuesta contiene datos regulados, entregarla completa: el streaming es una decisión de experiencia de usuario y aquí tiene un coste de seguridad concreto.
3. **No depender de TLS como respuesta.** TLS está, y el canal existe igual — es la confusión que hay que deshacer con el cliente, porque "va cifrado" es la objeción habitual.

# La caché de prompts, que es el problema serio

<mark style="background: #8000E1A6;">El mecanismo es una optimización legítima: cachear el prefijo de un prompt para no recomputarlo. El efecto secundario es que un acierto de caché es **medible por latencia**, y un acierto significa que alguien —cualquiera— ya envió ese prefijo.</mark>

Eso lo convierte en un canal de pertenencia entre usuarios: el atacante prueba prefijos candidatos y la latencia le dice cuáles han pasado por el sistema. Sin posición de red, sin privilegios, sin más que una cuenta.

> [!important]+ El hecho verificado, con su precisión
> El trabajo que lo documenta encontró **compartición global de caché entre usuarios en siete proveedores de API, incluido OpenAI**.
>
> <mark style="background: #FFB8EBA6;">Precisión importante y que los resúmenes se saltan: lo que se detecta es el **acierto de caché**, no el contenido del prompt. No es recuperación de prompts ajenos.</mark> El atacante necesita un candidato y obtiene un sí/no — lo que basta para confirmar una hipótesis, no para extraer texto libre.

Las mitigaciones, por orden de eficacia:

1. **Particionar la caché por inquilino**, idealmente por usuario. Elimina el canal entre usuarios y conserva casi todo el beneficio de rendimiento, porque el reuso real es sobre todo intra-usuario (el mismo prompt de sistema, la misma conversación).
2. **No cachear prefijos cortos** ni por debajo de un umbral de entropía: lo que se puede adivinar no se debe cachear.
3. **Latencia uniformizada** en la respuesta: devolver siempre al tiempo del peor caso. Cuesta rendimiento y cierra el canal de medición.
4. **Rate limiting sobre consultas de sondeo**: el ataque necesita muchas mediciones del mismo prefijo.

Y la pregunta de auditoría que hay que hacerle a un proveedor, que es lo que esto deja como accionable: **¿la caché de prompts está particionada por inquilino?** Casi nunca está en la documentación, y la respuesta determina si el canal existe.

# Lo que un defensor puede hacer de verdad

Si el modelo es de un tercero —el caso normal— la mayoría de estas mitigaciones **no están en tu mano**. Lo que sí:

- **Preguntar y documentar** la política de caché del proveedor; si no la hay, tratarla como compartida.
- **No meter secretos en el prefijo cacheable.** <mark style="background: #FF5582A6;">Un prompt de sistema con una clave, un identificador de cliente o un dato regulado dentro del prefijo cacheado es confirmable por un tercero con un candidato y un reloj.</mark> Es la mitigación de más valor y la única que depende solo de ti.
- **Medirlo**: la comprobación es barata (enviar el mismo prefijo dos veces desde dos cuentas y comparar latencias) y convierte la sospecha en hallazgo.
- **Relleno y no-streaming** en lo que sí controlas: tu propia capa, delante del modelo.

El ángulo ofensivo, con las fuentes primarias de los cuatro trabajos sobre el canal de streaming y del de la caché, está en [[09 - Canales laterales contra la inferencia]].

## Fuentes

- El trabajo sobre compartición de caché de prompts entre usuarios (siete proveedores, incluido OpenAI) y los cuatro trabajos sobre el canal de streaming —incluidos los que establecen que la agrupación de tokens y el relleno a tamaño fijo son insuficientes, y que el relleno aleatorio variable es lo que se sostiene— están citados con su referencia primaria en [[09 - Canales laterales contra la inferencia]], verificados contra los resúmenes originales el 2026-12-09.
- La ordenación de las mitigaciones, la partición por inquilino como la de mejor relación coste-beneficio, la pregunta de auditoría al proveedor y el apartado de qué puede hacer un defensor que no controla el modelo son propios.
