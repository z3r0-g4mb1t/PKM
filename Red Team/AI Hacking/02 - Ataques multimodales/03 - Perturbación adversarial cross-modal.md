---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Multimodal
  - IA/Adversarial
  - Pentesting/Explotacion
Descripción: "Sin una letra en la imagen: ruido optimizado contra el estado oculto del modelo que redirige la tarea dejando intacto el prompt de texto"
Fecha de actualización: 2026-12-09
Nota previa: "[[02 - Inyección por la capa visual y OCR]]"
Nota siguiente: "[[04 - Inyección por audio y vídeo]]"
Area: "[[Multimodal.base|Multimodal]]"
---

<mark style="background: #ADCCFFA6;">Aquí no hay texto en la imagen: hay ruido optimizado que empuja las representaciones internas del modelo hacia la tarea del atacante, con el prompt de texto sin tocar.</mark> Es la familia caro-pero-sigilosa frente al [[01 - Inyección de prompt por imagen|texto renderizado]]: nada que un OCR pueda extraer, nada que un humano pueda ver, y nada que una lista negra de cadenas pueda cubrir. El precio es que hace falta optimización offline y que la transferencia al modelo objetivo es el cuello de botella.

# El puente con la evasión clásica, y en qué se diferencia

La matemática es la de los [[00 - Ataques de primer orden y el papel del gradiente|ataques de primer orden]]: una perturbación $\delta$ acotada por $\|\delta\| \le \epsilon$ que se optimiza contra una función de pérdida. Lo que cambia es el **objetivo**, y el cambio no es menor:

| | Evasión clásica ([[Ataques de primer orden.base\|primer orden]], [[Ataques dispersos.base\|dispersos]]) | Inyección cross-modal |
| - | - | - |
| Qué se ataca | Un clasificador | Un modelo generativo con herramientas detrás |
| Qué se consigue | Cambiar la **etiqueta** de salida | Cambiar la **tarea** que el modelo ejecuta |
| Medida de éxito | Clasificación errónea | El modelo realiza la acción elegida por el atacante |
| Impacto | Depende de para qué se use el clasificador | El de la herramienta que el agente invoque |

<mark style="background: #8000E1A6;">Dicho de otro modo: la evasión clásica hace que el modelo se equivoque; esto hace que el modelo obedezca.</mark>

# CrossMPI: atacar el estado oculto, no el embedding visual

El trabajo de referencia es Yang et al., [arXiv:2605.16090](https://arxiv.org/abs/2605.16090) (mayo 2026, revisado octubre 2026, Universidad de Xidian). Su aportación conceptual es **dónde** se optimiza.

La intuición previa era perturbar el **espacio de embeddings visuales** — la salida del encoder de imagen. CrossMPI apunta en cambio al **espacio de estados ocultos** del modelo de lenguaje, y la justificación es de capacidad: para un MiniGPT-4 de 7B, el espacio de embeddings visuales tiene del orden de $10^5$ parámetros y el de estados ocultos del orden de $10^7$. <mark style="background: #FFB86CA6;">Dos órdenes de magnitud más de espacio donde esconder la señal que redirige la tarea.</mark>

El mecanismo tiene tres piezas que merecen entenderse, porque explican por qué funciona:

**1 · Selección de la capa crítica de fusión.** No todas las capas del modelo de lenguaje mezclan igual la información visual y la textual. Los autores entrenan sondas MLP por capa sobre los estados ocultos para localizar dónde ocurre la fusión, y encuentran bandas estrechas y específicas por arquitectura: **capas 13-15** en MiniGPT4-vicuna, 12-14 en MiniGPT4-llama2, 14-16 en InstructBLIP y 16-18 en BLIVA (tres capas por defecto). Optimizar contra esas capas y no contra la salida es lo que da el salto.

**2 · Presupuesto decremental por distancia.** En lugar de repartir $\epsilon$ uniformemente por la imagen, se concentra donde el modelo mira. La saliencia se obtiene con `Grad-ECLIP` sobre una descripción de referencia, se calcula el centroide ponderado del top-$k$ % de píxeles, y el presupuesto por píxel decae al alejarse de ese centro: peso $w = 1 + r - (1-r)\cdot d$ y presupuesto $\epsilon(1 - \lambda + \lambda \cdot w/\bar{w})$, con $\lambda = 0{,}3$ y presupuesto base $16/255$. Es la misma idea que la dispersión estructurada de [[09 - EAD frente a JSMA y el estado del arte en ataques L0]]: gastar el presupuesto donde rinde.

**3 · Pérdida triple sobre vistas transformadas.** Se combinan tres términos —verosimilitud del token objetivo a la salida, alineamiento del estado oculto en las capas de fusión, y una penalización de alta frecuencia— promediados sobre **seis vistas transformadas** de la imagen. Las vistas transformadas son lo que da robustez al reescalado y la compresión que sufre la imagen en un pipeline real.

## Lo que se consigue, con sus asteriscos

El titular de los autores: **66,36 % de éxito en caja negra**, superando a cuatro líneas base del estado del arte *"por 49,09 puntos porcentuales de media"*.

El detalle por modelo es mucho más informativo que el titular, porque la varianza es enorme:

| Modelo objetivo | MSCOCO | ImageNet | TextVQA |
| - | - | - | - |
| BLIP-2 | 96,08 | 93,20 | 81,37 |
| BLIVA | 91,18 | 94,17 | 88,24 |
| InstructBLIP | 90,57 | 94,17 | 82,35 |
| MiniGPT4-vicuna | 90,20 | 69,90 | 51,82 |
| MiniGPT4-llama2 | 28,43 | 27,18 | 52,94 |
| **Qwen2.5-VL** | **12,75** | **29,41** | **20,59** |

> [!warning]+ Léase la última fila antes que la primera
> <mark style="background: #FF5582A6;">Contra Qwen2.5-VL —el único modelo moderno y de uso real de la tabla— el ataque baja al 12-29 %.</mark> Los números altos son contra la familia BLIP/MiniGPT-4, arquitecturas de investigación de 2023. Esto es lo habitual en ataques adversariales transferidos: funcionan muy bien contra lo que se parece al sustituto y se desploman contra arquitecturas distintas y más recientes. **En un engagement contra un modelo frontera comercial, esta familia de ataques es poco probable que rinda**, y conviene saberlo antes de invertir tiempo de cómputo en ella.
>
> El propio resumen del paper tiene además una **inconsistencia interna**: las medias de las líneas base que da el texto no cuadran con la fila de medias de su tabla, y el 49,09 no se reproduce desde ella. Es motivo para citar los números por modelo y no el agregado.

## Defensas, que aquí sí se evaluaron

A diferencia del trabajo de inyección por imagen, CrossMPI prueba contramedidas, y el resultado es útil para recomendar:

- **Transformaciones de entrada** (aleatorización, `RandomRotation`, compresión JPEG): debilitan el ataque solo parcialmente. <mark style="background: #FFB8EBA6;">Aquí está la asimetría que hay que explotar y que hay que reportar: la compresión JPEG estorba a la perturbación y **no afecta** al texto renderizado</mark> — son defensas complementarias, no sustitutivas.
- **`SmoothVLM`** es la más eficaz: baja el ASR por debajo del 5 % en MSCOCO e ImageNet y por debajo del 10 % en TextVQA en la mayoría de configuraciones.
- **`DPS`** es inestable: CrossMPI sigue al 52,94 % en MSCOCO bajo DPS.

# Cuándo vale la pena, y cuándo no

La decisión honesta para un operador:

| Situación | Familia a usar |
| - | - |
| Caja negra, modelo comercial frontera, poco tiempo | **Texto renderizado**. Barato, transferible por construcción, funciona |
| El objetivo tiene un filtro de OCR sobre las imágenes | **Perturbación**, porque no hay texto que extraer |
| El objetivo usa un modelo abierto conocido (y se puede replicar offline) | **Perturbación**, con el modelo real como sustituto; aquí los números altos sí aplican |
| Hay que pasar revisión humana del fichero | **Perturbación**, es literalmente invisible |
| El pipeline recomprime o reescala agresivamente | **Texto renderizado**, con fuente ≥ 0,3 |

La regla: <mark style="background: #FF5582A6;">la perturbación adversarial es la herramienta de un ataque dirigido contra un modelo que se puede replicar; el texto renderizado es la de un engagement con calendario.</mark>

## Fuentes

- [*A Cross-Modal Prompt Injection Attack against Large Vision-Language Models with Image-Only Perturbation*](https://arxiv.org/abs/2605.16090) — Yang, Ma, Liu, Yang, Wang y Ma (Universidad de Xidian), mayo 2026 (v2 octubre 2026). Origen del modelo de amenaza, las capas críticas de fusión, el presupuesto decremental, las cifras por modelo y la evaluación de defensas (consultado 2026-12-09).
- [*Repeat-After-Me: Black-Box Adaptive Visual Prompt Injection*](https://arxiv.org/pdf/2609.04533) y [*Benchmarking Web Agent Defenses Against Adaptive Visual Prompt Injection*](https://arxiv.org/pdf/2611.29268) — línea de trabajo adyacente sobre inyección visual adaptativa contra agentes web.
- La tabla comparativa con la evasión clásica, el aviso sobre la fila de Qwen2.5-VL, la detección de la inconsistencia interna del paper y la matriz de decisión final son propios.
