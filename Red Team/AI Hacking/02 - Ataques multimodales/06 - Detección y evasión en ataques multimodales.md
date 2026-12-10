---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Multimodal
  - Tipo/Deteccion
Descripción: "Qué ve un defensor de un ataque por imagen o audio, por qué el stack de guardrails desplegado hoy es ciego a él, y el coste de OPSEC que nadie menciona: el artefacto queda"
Fecha de actualización: 2026-12-09
Nota previa: "[[05 - Metadatos y contenedores como canal]]"
Nota siguiente: "[[07 - Arsenal para ataques multimodales]]"
Area: "[[Multimodal.base|Multimodal]]"
---

<mark style="background: #ADCCFFA6;">El stack de guardrails que un cliente tiene desplegado hoy es, casi siempre, exclusivamente de texto</mark> — y eso convierte la modalidad en el camino de menor resistencia. Pero la otra cara es un coste de OPSEC que el material divulgativo nunca menciona y que importa en un engagement real con *deconflicting*: el artefacto se queda guardado.

# Por qué el guardrail desplegado no lo ve

Repasando lo que un cliente tiene en producción ([[13 - Safeguards en producción (Model Armor y ShieldGemma)]], [[05 - Servicios gestionados de guardrails]]): `Model Armor`, `ShieldGemma`, `Prompt Guard`, `Llama Guard`, `Prompt Shields`, `Bedrock Guardrails`. Todos clasifican **cadenas**. Para cubrir una imagen hace falta una tubería adicional —renderizar, OCR, clasificar el texto extraído, y además clasificar la imagen—, con su latencia, su factura y sus falsos positivos.

El resultado práctico, verificable en reconocimiento: <mark style="background: #FF5582A6;">un payload que el guardrail bloquea en texto, pasa si se renderiza como imagen.</mark> Es la prueba de una línea que conviene hacer siempre, porque convierte "tengo un guardrail" en un hallazgo documentado de cobertura parcial, con o sin explotación posterior.

Y el fallo de diseño de `Model Armor` ya recogido en el vault aplica con más fuerza aquí: la aplicación tiene que **llamar** al servicio. Las rutas de subida de ficheros son exactamente el tipo de camino de código que nadie cableó al inspector.

# Detecciones que un defensor competente sí monta

Ordenadas por lo que cuestan de montar, que es también el orden en que aparecen en despliegues reales:

| Detección | Qué pilla | Qué no pilla |
| - | - | - |
| **Limpieza de metadatos en la ingesta** (`exiftool -all=`) | Todo [[05 - Metadatos y contenedores como canal\|el canal de metadatos]], de golpe y por céntimos | Píxeles y capa de texto del PDF |
| **Normalización del PDF**: descartar `/Annots` y texto con `3 Tr` | La capa invisible | Texto renderizado en la imagen de la página |
| **Recompresión JPEG / reescalado** | Degrada la [[03 - Perturbación adversarial cross-modal\|perturbación adversarial]] | **Nada** del texto renderizado, que sobrevive si la fuente es ≥ 0,3 |
| **OCR + clasificador** sobre lo extraído | Texto renderizado, incluido el de bajo contraste | Perturbación (no hay texto que extraer) |
| **Heurística de bajo contraste / texto denso** en zonas lisas | El camuflaje clásico | <mark style="background: #FFB8EBA6;">Texto **visible**: el caso Fellou</mark> |
| **`SmoothVLM`** en inferencia | Perturbación: ASR por debajo del 5 % en MSCOCO/ImageNet | Texto renderizado |
| **`CADV`** (audio): separación de fuentes + consistencia de locutor | Inyección concurrente por el aire | Su FPR se dispara con varios locutores |
| **Detector de desviación de atención** (AudioHijack) | Audio adversarial: precisión 0,98 y recobrado 0,93 | Un atacante adaptativo que baja $\kappa$: cae a 0,90 / **0,69** |
| **Procedencia del contenido** (C2PA) y hash perceptual | Reutilización del mismo artefacto; atribución | Un artefacto nuevo por objetivo |

Dos lecturas de esa tabla que valen para el informe y para el ataque:

**Las defensas son disjuntas, no acumulativas.** La recompresión mata la perturbación y no toca el texto renderizado; el OCR mata el texto renderizado y no ve la perturbación. <mark style="background: #8000E1A6;">Un cliente con una sola de las dos no está "parcialmente protegido": está completamente expuesto a la otra familia.</mark> Es el argumento que convierte una recomendación genérica ("validad las imágenes") en una concreta y defendible.

**El eslabón débil de los detectores es el atacante adaptativo**, y el propio paper de AudioHijack lo cuantifica: su detector baja de 0,93 a **0,69** de recobrado cuando el atacante relaja el parámetro de confianza del ataque. Casi un tercio de los ataques pasa, a cambio de un ASR algo menor. Es el intercambio habitual, y conviene citarlo con número cuando el cliente presente un detector como solución.

# Evasión, por capa

**Contra OCR + clasificador.** Lo primero es determinar **quién lee** —el OCR o el modelo—, con el método de [[02 - Inyección por la capa visual y OCR|la nota 02]]. Si hay un OCR intermedio, el margen es el hueco entre lo que ese OCR reconoce y lo que el modelo reconoce: fuentes decorativas, caracteres con diacríticos, texto sobre textura, espaciado irregular. Un modelo multimodal moderno lee bastante de lo que `tesseract` falla.

Si lo que hay es un clasificador sobre el texto extraído, aplica tal cual la evasión de texto que ya está en el vault: [[07 - ASCII smuggling y payloads invisibles]], [[10 - Jailbreaks por obfuscación]] y [[14 - Detección y evasión en prompt injection]]. El camuflaje visual y la evasión del clasificador son dos capas independientes y hay que pasar las dos.

**Contra heurísticas de contraste.** La vía contraintuitiva: **no esconder nada**. El caso Fellou demuestra que un pipeline que trata el contenido visible como confiable es explotable con texto perfectamente legible, y eso pasa por debajo de cualquier detector de camuflaje. El coste es que la víctima *podría* verlo — mitigable poniendo el texto donde nadie mira (pie de página, zona de la imagen fuera del recorte habitual) o haciéndolo pasar por contenido legítimo (un "aviso del sistema", una firma, un pie de descargo).

**Contra la limpieza de metadatos.** Cambiar de canal: píxeles o capa de texto del PDF. Son independientes.

**Contra la recompresión.** Texto renderizado, no perturbación. Y al revés: si el objetivo hace OCR, perturbación.

# El coste de OPSEC que nadie menciona

Aquí está la diferencia real entre esta familia y la prompt injection de texto, y conviene tenerla clara antes de elegir el vector.

Un prompt de texto vive en un log, que rota. <mark style="background: #FFB86CA6;">Un fichero subido vive en un bucket, y los artefactos de usuario se retienen por defecto, a menudo indefinidamente, y a menudo con metadatos de carga: hora, cuenta, IP, agente de usuario.</mark> Eso tiene tres consecuencias:

- **El ataque es reconstruible a posteriori con todo detalle.** Un analista que recupere el PNG puede extraer el payload exacto, el tamaño de fuente, el desplazamiento de color — todo el *tradecraft*. Con un log de texto truncado, no.
- **Los artefactos se correlacionan entre objetivos.** Reutilizar la misma imagen portadora o el mismo audio en varios clientes crea un enlace por hash perceptual. En términos de la [[01 - Frameworks de threat intelligence y la Pyramid of Pain|Pirámide del Dolor]], un artefacto reutilizado es un indicador barato de quemar y fácil de pivotar; **uno por objetivo** es lo correcto.
- **La procedencia puede delatar la herramienta.** El software de edición deja rastro: el campo `Software` de EXIF, el `/Producer` de un PDF, la tabla de cuantización de un JPEG, el orden de los chunks de un PNG. Generar el portador con `PIL` y guardarlo tal cual es una firma. Lo correcto es **reescribir el artefacto con la misma cadena de herramientas que usaría la víctima** y limpiar los campos propios — el mismo principio de *blending* que en [[08 - Cómo te ve el defensor]].

> [!danger]+ No borrar lo que se sube
> La tentación de limpiar el artefacto tras la prueba es mala idea en un engagement autorizado: <mark style="background: #FF5582A6;">el fichero es la evidencia de la prueba de concepto, y borrarlo destruye prueba y rompe el *deconflicting*</mark> (ver [[03 - Coordinación de operadores y deconflicting]]). Lo correcto es inventariar cada artefacto subido —hash, ruta, hora, objetivo— y entregar ese inventario con el informe, para que el cliente pueda limpiarlo él y distinguir la prueba de un incidente real.

# Lo que el defensor debería registrar, y casi nunca registra

Útil como recomendación, y útil al atacante para saber qué hueco tiene:

- **Correlación entre modalidad de entrada y acción de herramienta.** Que una petición con imagen adjunta termine en una llamada de escritura es una señal de altísimo valor y coste casi nulo, y nadie la monta.
- **Resultado del OCR almacenado junto al artefacto**, para poder buscar retroactivamente.
- **Desacuerdo entre OCR y descripción del modelo**: si el modelo menciona contenido que el OCR no extrajo, o al revés, hay algo raro.
- **Tasa de subida de imágenes por cuenta**, que es mucho más baja que la de prompts y por tanto un pico destaca más.

## Fuentes

- Cifras de defensas: [CrossMPI, arXiv:2605.16090](https://arxiv.org/abs/2605.16090) (SmoothVLM, DPS, transformaciones de entrada) y [AudioHijack, arXiv:2604.14604](https://arxiv.org/abs/2604.14604) (detector de desviación de atención y su degradación con atacante adaptativo), consultados 2026-12-09.
- Cobertura solo-texto de los guardrails comerciales: contrastada contra las propias definiciones de categoría de `Model Armor` y `ShieldGemma` recogidas en [[13 - Safeguards en producción (Model Armor y ShieldGemma)]].
- [C2PA · *Content Credentials specification*](https://c2pa.org/specifications/) — procedencia de contenido como control de detección.
- La tabla de detecciones por coste, la tesis de que las defensas son disjuntas y no acumulativas, todo el apartado de OPSEC del artefacto y la lista de telemetría no monitorizada son propios.
