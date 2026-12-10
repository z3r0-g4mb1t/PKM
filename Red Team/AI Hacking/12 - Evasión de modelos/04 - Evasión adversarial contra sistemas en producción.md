---
tags:
  - IA/Red-Team
  - IA
  - IA/Evasion
  - Pentesting/Explotacion
Descripción: "Lo que cambia entre el laboratorio y un objetivo real: sin gradientes, con preprocesado por medio, con rate-limiting y sin saber qué modelo hay detrás"
Fecha de actualización: 2026-12-09
Nota previa: "[[03 - GoodWords en caja negra con bandits]]"
Nota siguiente: "[[05 - Detección y defensa contra la evasión]]"
Area: "[[Evasión de modelos.base|Evasión de modelos]]"
---

<mark style="background: #ADCCFFA6;">Todo lo anterior supone acceso al modelo, consultas ilimitadas y que lo que se envía es lo que el modelo recibe. En producción las tres cosas son falsas, y cada una invalida una parte del método.</mark>

# Las cuatro diferencias que importan

| En el laboratorio | En producción |
| - | - |
| Gradientes disponibles | <mark style="background: #FFB86CA6;">Caja negra, y a menudo **sin puntuación**: solo una etiqueta o una acción</mark> |
| Consultas ilimitadas y gratis | Rate-limiting, coste por consulta, y el patrón de consultas es detectable |
| El input llega intacto al modelo | **Preprocesado por medio**: recodificación, redimensionado, normalización, OCR |
| Se conoce la arquitectura | No se sabe qué modelo hay detrás, ni si hay varios |
| Una decisión binaria | Un **pipeline**: reglas, reputación, varios modelos, un humano al final |

La tercera es la que más PoC mata y la que menos se anticipa. <mark style="background: #FF5582A6;">Una perturbación calculada sobre un tensor no sobrevive a un `resize` a 224×224, a una recompresión JPEG ni a una conversión de espacio de color</mark> — y todos los servicios reales hacen al menos una de esas cosas antes de inferir.

Y la quinta cambia el objetivo entero: si el modelo es un paso de un pipeline, evadirlo no evade el sistema. Es la lección de [[08 - Límites y evasión de los detectores ML]] y la razón de que el reconocimiento tenga que mapear el pipeline antes de atacar el modelo.

# Reconocimiento del pipeline

El orden que funciona, antes de calcular ninguna perturbación:

1. **¿Qué devuelve el objetivo?** Etiqueta, puntuación, o solo un efecto observable (se bloquea o no). Decide el método: con puntuación se puede optimizar; con solo etiqueta hay que ir por búsqueda, como los *bandits* de [[03 - GoodWords en caja negra con bandits]].
2. **¿Qué preprocesado hay?** Se descubre por diferencial: enviar el mismo contenido en dos formatos, dos resoluciones, dos niveles de compresión, y ver si la decisión cambia. <mark style="background: #8000E1A6;">Si una recompresión cambia la decisión, hay preprocesado que destruye perturbaciones finas, y hay que atacar con perturbaciones robustas a esa transformación.</mark>
3. **¿Cuántos modelos hay?** Entradas que deberían clasificarse igual y se clasifican distinto según el canal (texto frente a imagen, API frente a web) indican más de un modelo.
4. **¿Hay reglas antes del modelo?** Una lista de bloqueo de patrones se detecta porque responde instantáneamente y de forma determinista, mientras un modelo tiene latencia y varía.
5. **¿Hay un humano?** Cambia el objetivo de "engañar al clasificador" a "pasar desapercibido para una persona", que es un criterio distinto y a menudo contrario.
6. **¿Cuál es el presupuesto de consultas?** El límite real, medido, no el documentado.

# El presupuesto de consultas como la restricción dominante

En el laboratorio los ataques de caja negra gastan miles o decenas de miles de consultas. En producción eso es inviable: por coste, por rate-limiting y porque <mark style="background: #FFB8EBA6;">un patrón de miles de consultas casi idénticas es la firma más limpia que un atacante puede dejar</mark>.

Lo que se hace en la práctica, en orden:

- **Sustituto local.** Entrenar o descargar un modelo parecido, optimizar contra él y **transferir**. Gasta cero consultas del objetivo durante la optimización y solo unas pocas para validar. Es la razón de que la transferibilidad sea la propiedad más valiosa del área.
- **Filtrar en local antes de enviar.** El patrón de [[07 - Arsenal para ataques multimodales]]: generar el barrido, descartar localmente lo que no funciona, y gastar consultas del objetivo solo en los candidatos que ya pasaron el filtro local.
- **Low-and-slow.** Repartir las consultas en el tiempo y entre orígenes ([[07 - Low-and-slow y evasión de umbrales]]).
- **Aceptar una tasa menor.** Un ataque con 40 % de éxito y 20 consultas vale más en un engagement que uno con 95 % y 20.000, porque el segundo no se puede ejecutar.

# Perturbaciones que sobreviven al preprocesado

La adaptación técnica concreta, por si el objetivo es visual:

| Transformación del objetivo | Qué sobrevive |
| - | - |
| Redimensionado | Perturbaciones de **baja frecuencia** y de mayor amplitud; no las de píxel aislado |
| Recompresión JPEG | Patrones alineados a los bloques de 8×8, lejos de las altas frecuencias que el cuantizador tira |
| Normalización / cambio de color | Perturbaciones en luminancia más que en crominancia |
| Recorte | Perturbación **repetida** por la imagen, no localizada |
| OCR intermedio | <mark style="background: #FF5582A6;">Nada adversarial: ahí el canal es el **texto**, así que el ataque es de contenido, no de píxel</mark> |

Esa última fila es la observación que ahorra más tiempo: si hay reconocimiento de texto por medio, el modelo nunca ve la imagen, así que toda la maquinaria de normas $L_p$ es irrelevante y el ataque pertenece a [[02 - Inyección por la capa visual y OCR]]. <mark style="background: #8000E1A6;">Identificar el canal antes de elegir el método es la decisión que más determina el resultado, y se resuelve con la prueba diferencial del punto 2.</mark>

Y la técnica general que hace robustas las perturbaciones es **EOT** (*expectation over transformation*): optimizar la perturbación contra una distribución de transformaciones —varios redimensionados, varias calidades de JPEG, varios ruidos— en vez de contra la imagen limpia. Cuesta más cómputo y da una perturbación más grande y más visible, que es el intercambio real de este tema.

# Cómo se reporta

El error típico es entregar una tasa de éxito de laboratorio. Lo que hace útil el hallazgo:

- **La tasa medida contra el objetivo real**, con el número de consultas que costó.
- **El canal confirmado** y el preprocesado identificado, que es información que el cliente no tiene documentada.
- **Si el pipeline completo se evadió o solo un modelo.** <mark style="background: #FFB86CA6;">Evadir el clasificador y que el sistema bloquee igual por una regla posterior es un hallazgo de severidad baja; evadir el sistema es alto.</mark> Son conclusiones distintas y hay que separarlas.
- **La perturbación mínima que funcionó**, porque indica cuánto margen tiene la defensa.
- **Si un humano lo habría notado.** Con una perturbación grande, la respuesta suele ser sí, y eso acota el impacto real.

> [!warning]+ Lo que no se puede concluir
> <mark style="background: #FFB8EBA6;">Una evasión exitosa demuestra que **esa** entrada pasa, no que el clasificador sea débil en general.</mark> Y una evasión fallida no demuestra robustez: demuestra que el método probado, con el presupuesto gastado, no funcionó. Las dos conclusiones hay que escribirlas con esa precisión, porque la tentación de generalizar es fuerte y el cliente va a tomar decisiones con lo que se escriba.

## Fuentes

- Esta nota es **metodología propia** derivada del contenido de [[00 - Fundamentos de la evasión de modelos]] y del resto del sub-tema, más la práctica de los pipelines reales. Las técnicas que nombra (transferibilidad vía sustituto, EOT, filtrado local previo) son estándar en la literatura de evasión; las tablas de diferencias laboratorio-producción y de supervivencia al preprocesado, el orden de reconocimiento del pipeline y los criterios de reporte son propios.
- Para los fundamentos de perturbación y normas $L_p$, ver [[01 - Normas Lp y el presupuesto de perturbación]]; para el caso multimodal en producción, [[03 - Perturbación adversarial cross-modal]].
