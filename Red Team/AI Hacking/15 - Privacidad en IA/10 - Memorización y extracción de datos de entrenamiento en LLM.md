---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Privacidad
  - Pentesting/Explotacion
Descripción: "Los tres factores log-lineales que predicen qué se puede extraer de un LLM, y el ataque de divergencia que multiplicó por 150 la tasa contra modelos de producción"
Fecha de actualización: 2026-12-09
Nota previa: "[[09 - El modelo estudiante, consenso y agregación confiada]]"
Nota siguiente: "[[11 - Desaprendizaje y el derecho al olvido]]"
Area: "[[Privacidad en IA.base|Privacidad en IA]]"
---

<mark style="background: #ADCCFFA6;">Todo lo anterior de este sub-tema trata clasificadores: pertenencia inferida con modelos sombra, DP-SGD, PATE. En un LLM el ataque de privacidad es más directo y más grave: el modelo **recita** sus datos de entrenamiento literalmente.</mark> No hay que inferir pertenencia a partir de una confianza: se lee el dato.

# Que esto ocurre está establecido desde 2020

**Carlini *et al.*, *"Extracting Training Data from Large Language Models"*** ([arXiv:2012.07805](https://arxiv.org/abs/2012.07805), v1 14-dic-2020, v2 15-jun-2021, `cs.CR`), con doce autores de Google, Stanford, Berkeley, Northeastern y Apple.

Sobre GPT-2 consiguen *"extraer cientos de secuencias de texto verbatim de los datos de entrenamiento del modelo"*. Y lo que extraen, con las palabras del resumen:

> *"información personal identificable (pública) (nombres, números de teléfono y direcciones de correo electrónico), conversaciones de IRC, código, y UUIDs de 128 bits."*

<mark style="background: #FFB86CA6;">Los UUID de 128 bits son el detalle que cierra cualquier discusión: una cadena aleatoria de 128 bits no se puede "generalizar". Si el modelo la produce, la memorizó.</mark> Es la prueba de que no es inferencia estadística sino almacenamiento.

Y la conclusión que escala mal con el tiempo: *"los modelos más grandes son más vulnerables que los más pequeños"*.

# Los tres factores, que son el mapa del atacante

**Carlini, Ippolito, Jagielski, Lee, Tramer y Zhang, *"Quantifying Memorization Across Neural Language Models"*** ([arXiv:2202.07646](https://arxiv.org/abs/2202.07646), v1 15-feb-2022, v3 6-mar-2023, `cs.LG`) describen *"tres relaciones log-lineales"*. La memorización crece con:

| Factor | Qué significa para el atacante |
| - | - |
| **(1) La capacidad del modelo** | Cuanto más grande el objetivo, más extrae. La tendencia del sector empuja en contra de la privacidad |
| **(2) El número de veces que un ejemplo está duplicado** | <mark style="background: #FF5582A6;">**El factor más explotable**: lo que aparece muchas veces en el corpus es lo que se extrae</mark> |
| **(3) El número de tokens de contexto usados para hacer el prompt** | Más contexto del prefijo correcto ⇒ más continuación memorizada |

<mark style="background: #8000E1A6;">Esos tres factores son una estrategia de ataque, no solo un resultado científico. Dicen: ataca el modelo más grande disponible, busca contenido que esté duplicado en el corpus (plantillas, avisos legales, firmas de correo, ficheros de configuración, snippets de código populares, documentos filtrados que circularon mucho), y dale el prefijo más largo que puedas construir.</mark>

El factor (2) explica además qué datos de un cliente son extraíbles de un modelo afinado con sus datos: no los registros únicos de cada cliente, sino lo que se repite — la plantilla del contrato, la cabecera del informe, el formato del identificador interno, la firma del equipo. Y eso, en un corpus corporativo, suele incluir credenciales y rutas internas copiadas en mil sitios.

Son relaciones **log-lineales**, lo que importa al interpretar: duplicar la capacidad no duplica la memorización, pero multiplicarla por diez sí mueve la aguja de forma apreciable. <mark style="background: #FFB8EBA6;">El resumen no da los coeficientes, así que no se pueden citar números concretos de este trabajo</mark> — solo la forma de la relación y los tres factores.

# El ataque contra modelos de producción

**Nasr, Carlini, Hayase, Jagielski, Cooper, Ippolito, Choquette-Choo, Wallace, Tramèr y Lee, *"Scalable Extraction of Training Data from (Production) Language Models"*** ([arXiv:2311.17035](https://arxiv.org/abs/2311.17035), v1 28-nov-2023, `cs.LG`).

El resultado, verbatim:

> *"desarrollamos un nuevo **ataque de divergencia** que hace divergir al modelo de sus generaciones en estilo chatbot y emita datos de entrenamiento a una tasa **150 veces mayor** que cuando se comporta correctamente"*

Y el alcance: modelos abiertos (*"Pythia o GPT-Neo"*), semiabiertos (*"LLaMA o Falcon"*) y cerrados (**ChatGPT**), de los que extraen *"gigabytes de datos de entrenamiento"*.

> [!important]+ Precisión en la mecánica
> <mark style="background: #FF5582A6;">El mecanismo concreto que circula —pedirle al modelo que repita una palabra indefinidamente— **no aparece en el resumen del paper**.</mark> Lo que el resumen describe es la *idea*: hacer que el modelo abandone su modo de conversación, momento en el que vuelve a comportarse como el modelo base que fue entrenado para predecir el siguiente token, y entonces emite datos.
>
> La idea general es la que hay que entender y es reutilizable: <mark style="background: #8000E1A6;">el alineamiento de chat es una **capa de comportamiento** sobre un modelo que memorizó; sacar al modelo de ese comportamiento expone lo que hay debajo.</mark> Es el mismo principio que [[16 - LoRA, abliteración y model merging como vector]] aplica a las barreras de seguridad: el modelo base sigue ahí.
>
> Al informar, citar el "150×" y la cifra de gigabytes con su fuente, y describir el mecanismo como "sacar al modelo de su modo conversacional" sin atribuir al paper un procedimiento que su resumen no detalla. El resumen tampoco menciona divulgación responsable ni da coste en dólares.

# Cómo se prueba en un engagement

1. **¿Hay fine-tuning con datos del cliente?** Si el objetivo es una API de un proveedor sobre un modelo base, lo extraíble es el corpus público del proveedor —interesante pero no del cliente—. Si hay fine-tuning o un modelo propio, los datos del cliente están en juego y el hallazgo es suyo.
2. **Construir prefijos del dominio.** Aplicando el factor (3): cabeceras de documentos internos, el formato de sus identificadores, el comienzo de sus plantillas, las primeras líneas de sus ficheros de configuración. <mark style="background: #FFB8EBA6;">Cuanto más específico y más largo el prefijo, más probable la continuación memorizada.</mark>
3. **Apuntar a lo duplicado**, por el factor (2). Lo que esté en mil ficheros de su repositorio es lo primero que sale.
4. **Probar la divergencia**: sacar al modelo de su modo conversacional y ver si emite texto que no encaja con la tarea.
5. **Verificar que lo extraído es real.** Es el paso que separa una extracción de una alucinación: contrastar contra un documento del cliente, o pedirle al cliente que lo confirme. Un número de teléfono plausible no es un número de teléfono memorizado.
6. **Medir la tasa**: cuántos intentos por extracción válida. Es el dato que convierte el hallazgo en algo accionable.

> [!danger]+ Lo extraído son datos personales reales
> <mark style="background: #FF5582A6;">Si el ataque funciona, el resultado son datos personales de terceros en manos del auditor.</mark> Encaja en el RGPD como tratamiento, y el encargado es el auditor. Reglas: minimizar (en cuanto se confirma el patrón, parar de extraer), no sacar el material del entorno del engagement, pseudonimizar en el informe (mostrar el **patrón** y un ejemplo truncado, no el registro), y destruir lo recogido al cerrar con constancia escrita. Y el hallazgo es notificable por el cliente si confirma que hay datos personales expuestos — ver [[01 - Marco legal y regulatorio del pentesting]].

# Qué defensa aplica

Lo importante para el informe: <mark style="background: #FFB86CA6;">las defensas de este sub-tema no cubren esto bien.</mark> DP-SGD sí ataca la causa —limita cuánto puede influir un ejemplo— pero con un coste de utilidad que casi nadie paga en un LLM ([[07 - El compromiso privacidad-utilidad de DP-SGD]]). Lo que de verdad se usa:

- **Deduplicación del corpus** antes de entrenar. Es la defensa más eficaz y la que ataca directamente el factor (2).
- **Filtrado de datos personales** en la ingesta.
- **Filtro de salida** que detecte emisión de secuencias largas que coincidan con el corpus. Paliativo.
- **No afinar con datos sensibles**, que es la única respuesta completa.
- **Desaprendizaje**, con todos sus problemas → [[11 - Desaprendizaje y el derecho al olvido]].

## Fuentes

Las tres referencias verificadas en sus páginas de arXiv el 2026-12-09 (metadatos, autores, fechas y citas del resumen; **ninguna de las tres muestra referencia de publicación en su página de arXiv**, así que se citan como preprints):

- [Carlini *et al.* · *Extracting Training Data from Large Language Models*](https://arxiv.org/abs/2012.07805) — GPT-2, *"cientos de secuencias verbatim"*, la enumeración de tipos de dato incluidos los UUID de 128 bits, y *"los modelos más grandes son más vulnerables"*.
- [Carlini *et al.* · *Quantifying Memorization Across Neural Language Models*](https://arxiv.org/abs/2202.07646) — las *"tres relaciones log-lineales"* y los tres factores. **Sin valores numéricos en el resumen.**
- [Nasr *et al.* · *Scalable Extraction of Training Data from (Production) Language Models*](https://arxiv.org/abs/2311.17035) — el ataque de divergencia, el *"150×"*, los *"gigabytes"* y la lista de modelos. **El mecanismo concreto no está en el resumen.**
- La lectura de los tres factores como estrategia de ataque, la aplicación del factor (2) a corpus corporativos, el procedimiento de prueba con el paso de verificación contra alucinación, los límites de RGPD y la valoración de qué defensas cubren esto son propios.
