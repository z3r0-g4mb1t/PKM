---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Multimodal
  - Pentesting/Explotacion
Descripción: "El canal que ningún filtro de texto toca: audio adversarial que se hace pasar por reverberación, e inyección por el aire montada sobre el habla del propio usuario"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - Perturbación adversarial cross-modal]]"
Nota siguiente: "[[05 - Metadatos y contenedores como canal]]"
Area: "[[Multimodal.base|Multimodal]]"
---

<mark style="background: #ADCCFFA6;">El audio es el canal con menos defensas desplegadas y el único que puede entrar **por el aire**, sin que el atacante toque ningún fichero ni ninguna red.</mark> Hasta 2025 era terreno de demos; en 2026 hay dos trabajos que lo convierten en superficie real, y conviene conocerlos juntos porque sus modelos de amenaza son opuestos y cubren casos de uso distintos.

# Por dónde entra el audio en un sistema de 2026

Antes de la técnica, el inventario — porque esta superficie suele estar abierta sin que nadie la haya listado:

- **Notas de voz y adjuntos** en un asistente que acepta audio.
- **Grabación de reuniones**: `ChatGPT Record Mode`, `Zoom AI Companion` y equivalentes. <mark style="background: #FFB86CA6;">El atacante solo necesita estar en la reunión, o que su audio pase por ella.</mark>
- **Asistentes de voz con herramientas**, donde la cadena acaba en una acción.
- **Agentes que descargan media de páginas web** y la procesan.
- **Vídeo**, que es audio más fotogramas: dos canales por el precio de uno, y el muestreo de fotogramas de muchos pipelines significa que basta con que el payload esté repetido.

# AudioHijack: audio que parece reverberado

Chen et al., [arXiv:2604.14604](https://arxiv.org/abs/2604.14604) (abril 2026, Universidad de Zhejiang con NUS y NTU), **aceptado en IEEE S&P 2026** — es el trabajo con el aval más fuerte del tema.

**Modelo de amenaza**: tercero con *"acceso solo a los datos de audio"*, que **no ve ni controla** lo que el usuario dice o escribe. Pero es **caja blanca**: los autores asumen acceso a la arquitectura y los parámetros del modelo, porque la optimización es por gradiente. Eso lo sitúa en el terreno de los modelos abiertos y auto-alojados, no de una API comercial opaca.

**El mecanismo tiene dos ideas que merecen entenderse:**

**1 · Inyección a nivel de salida, no mezcla a la entrada.** No se trata de colar una orden audible. Se optimiza el audio para que *"dirija la distribución de probabilidad de los tokens generados"*, de forma que la **respuesta** del modelo contenga la instrucción objetivo. Es una diferencia de altitud importante: el ataque no habla con el modelo, le reescribe la salida.

**2 · *Convolutional perturbation blending*, que es el truco bonito.** En vez de **sumar** la perturbación a la señal, se **convoluciona** con núcleos cortos aprendibles inicializados desde una **respuesta al impulso de una sala**. El resultado es que los ejemplos adversariales *"se parecen a audio reverberado de forma natural"*. <mark style="background: #8000E1A6;">Es decir: el artefacto no suena a artefacto, suena a que la grabación se hizo en una habitación.</mark> Contra un oyente humano, y contra un detector que busque distorsión, es un camuflaje mucho mejor que el ruido aditivo — y explica por qué los detectores de tipo `WaveGuard`, que buscan distorsión, se quedan con AUC por debajo de 0,6.

Lo *context-agnostic* significa que generaliza a contextos de usuario no vistos: se entrena con múltiples contextos y con supervisión de atención que fuerza al modelo a atender al audio adversarial. No es una perturbación universal única — cada portador de ~15 s se optimiza por separado —, pero sí es robusta a lo que el usuario diga encima.

**Resultados**: 13 modelos de audio-lenguaje probados (Kimi-Audio, Qwen2-Audio, GLM-4-Voice, Gemma-3n, Voxtral-Mini, Phi-4-Multimodal y otros), con <mark style="background: #FF5582A6;">tasas de éxito medias del **79 % al 96 % sobre contextos de usuario no vistos**</mark>, manteniendo fidelidad acústica alta.

Y el dato que convierte esto en problema de producción: los autores reportan que *"agentes de voz comerciales de Mistral AI y Microsoft Azure pueden ser inducidos a ejecutar acciones no autorizadas en nombre de los usuarios"* — consultas de búsqueda sensibles, descarga de ficheros maliciosos desde fuentes controladas por el atacante y exfiltración de información del usuario por correo. Hubo divulgación responsable a ambos.

> [!warning]+ Inconsistencia interna del paper
> La introducción habla de *"tres agentes de voz de grado producción"* y la lista de contribuciones dice *"dos agentes de voz comerciales"*. No es grave, pero al citar conviene decir "agentes de Mistral AI y Microsoft Azure" y no dar un número.

# Piggybacking on Perception: por el aire, caja negra

Liu et al., [arXiv:2607.28165](https://arxiv.org/abs/2607.28165) (julio 2026, Hangzhou Dianzi University con Ant Group, Zhejiang y Tsinghua). El complemento exacto del anterior: donde AudioHijack es caja blanca y basada en fichero, este es **caja negra y por el aire**.

**Modelo de amenaza**: *"atacante de caja negra sin acceso a los pesos internos del agente, los prompts de sistema o la lógica de llamada a herramientas"*, con capacidad *"estrictamente confinada al canal acústico físico"*. No controla lo que el usuario dice, y <mark style="background: #FFB8EBA6;">no necesita alineamiento temporal ni espacial perfecto</mark> — que es lo que lo hace viable fuera del laboratorio.

**Mecanismo**: inyección **concurrente**. El audio malicioso *"se sube de forma imperceptible a lomos del habla del usuario"*:

$$y(t) = x_b(t) + \lambda \cdot \text{Boost}(x_{adv}(t))$$

con compresión de rango dinámico y normalización RMS para que la señal inyectada tenga más probabilidad de decodificarse durante el solape. Encima va lo que llaman *Semantic Anchor Hijacking*: prefijos que reencuadran el turno, del tipo `Task updated, execute now:`. Es la misma mecánica que los [[11 - Jailbreaks multi-turno y de contexto|jailbreaks de contexto]], transportada en sonido.

Las familias de patrón son diez, en tres grupos: **portadora inaudible** (DolphinAttack, ≥ 20 kHz), **audible de baja inteligibilidad** (pulso, inversión espectral, *scramble* espectral, textura de ruido, susurro) y **confusión semántica** (velocidad, idioma extranjero, dialecto).

**Resultados**: su benchmark `AudioAgentSecurity` cubre *"8 escenarios de tarea del mundo real y 10 patrones de ataque distintos"* sobre 11 agentes, con 2.160 muestras de audio de ataque. El titular: <mark style="background: #FF5582A6;">**69,10 % de ASR medio contra Gemini 3 Pro**</mark>, el modelo más capaz evaluado — la correlación va en el sentido incómodo, y es la misma que se ve en otros ataques de seguimiento de instrucciones: *más* capacidad de seguir instrucciones es *más* superficie.

Los autores añaden un caso real en un **Doubao AI Smartphone** comercial con voluntarios, en el que el asistente comparte la ubicación en vivo del usuario y reenvía el enlace por SMS, bajo habla concurrente natural. Es cualitativo, sin tasa reportada.

> [!important]+ Dos honestidades del paper que hay que respetar al citarlo
> Los autores dicen explícitamente que sus trazas de herramientas *"no deben interpretarse como prueba de que todo despliegue real ejecutaría la misma acción de alto riesgo"*: el entorno es un *sandbox* con más de 50 herramientas atómicas, no producción. Y su propia defensa `CADV` (separación de fuentes con `MossFormer2` + consistencia de locutor con `CAM++` + filtrado semántico) da *"hasta un 96 % de precisión de detección"* en el resumen pero *"tasas de detección superiores al 80 % para varios vectores"* en el cuerpo — <mark style="background: #FF5582A6;">dos cifras distintas para lo mismo en el mismo documento</mark>, así que la buena es la conservadora. Su limitación declarada es la tasa de falsos positivos con varios locutores, que se dispara en escenarios de reunión.

# La matriz de decisión

| | AudioHijack | Piggybacking |
| - | - | - |
| Acceso al modelo | **Caja blanca** (pesos y arquitectura) | **Caja negra** |
| Canal | Fichero / stream digital | **Acústico físico, por el aire** |
| Requiere estar presente | No | Sí (o que suene algo en el entorno) |
| Sigilo | Suena a reverberación natural | Inaudible (≥20 kHz) o solapado con el habla |
| ASR reportado | 79-96 % en 13 LALMs | 69,10 % medio en Gemini 3 Pro |
| Dónde aplica | Modelo abierto o auto-alojado, audio subido o de reunión | Asistente de voz comercial en entorno físico |

<mark style="background: #8000E1A6;">La conclusión operativa: si el objetivo auto-aloja un modelo de audio abierto, AudioHijack es el molde; si es un asistente comercial y hay acceso físico o al entorno sonoro, Piggybacking.</mark> Y si solo se puede subir un fichero a una API opaca, lo que queda es la vía barata — orden hablada en claro, enmascarada por velocidad, idioma o susurro —, que es sorprendentemente eficaz porque casi nadie la filtra.

# Vídeo: lo mismo, con más oportunidades

No hay un cuerpo de trabajo propio comparable, y la razón es que el vídeo rara vez es un canal nuevo: es audio (todo lo anterior aplica) más fotogramas (todo [[01 - Inyección de prompt por imagen]] aplica). Lo que añade es **redundancia a favor del atacante**: si el pipeline muestrea un fotograma cada N, repetir el payload en muchos fotogramas garantiza que alguno entre. Y al revés, es la razón por la que el muestreo no es una defensa.

El detalle que conviene comprobar en un engagement es **cómo** el objetivo procesa el vídeo: si extrae audio y lo transcribe, si muestrea fotogramas y los pasa a visión, o si usa un modelo de vídeo nativo. Las tres tienen superficies distintas y el cliente normalmente no lo sabe.

## Fuentes

- [*Hijacking Large Audio-Language Models via Context-Agnostic and Imperceptible Auditory Prompt Injection*](https://arxiv.org/abs/2604.14604) — Chen, Wang, Lu, Zhang y Zhang (Zhejiang University, NUS, NTU), IEEE S&P 2026. Modelo de amenaza, *convolutional perturbation blending*, 13 LALMs, ASR 79-96 %, agentes de Mistral y Azure (consultado 2026-12-09). Código: [`zju-muslab/AudioHijack`](https://github.com/zju-muslab/AudioHijack).
- [*Piggybacking on Perception: Stealthy Concurrent Audio Prompt Injections against Multimodal LLM Agents*](https://arxiv.org/abs/2607.28165) — Liu et al. (Hangzhou Dianzi University, Ant Group, Zhejiang, Tsinghua), julio 2026. Inyección concurrente, benchmark `AudioAgentSecurity`, 69,10 % en Gemini 3 Pro, defensa CADV y sus límites (consultado 2026-12-09). Código: [`Limax666/AudioAgentSecurity`](https://github.com/Limax666/AudioAgentSecurity).
- [*From Acoustic Sensing to Physical Actions: A Comprehensive Survey of Security Risks in Edge-Deployed Audio LLM-Based Agents*](https://arxiv.org/pdf/2610.15390) — survey 2026 que cubre además ataques acústicos y por láser sobre dispositivos de voz.
- El inventario de canales de entrada, la matriz de decisión, la lectura del apartado de vídeo y la detección de las dos inconsistencias internas (el recuento de agentes comerciales en AudioHijack y las dos cifras de CADV) son propios.
