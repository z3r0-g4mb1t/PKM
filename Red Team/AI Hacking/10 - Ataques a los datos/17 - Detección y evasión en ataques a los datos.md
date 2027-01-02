---
tags:
  - IA/Red-Team
  - IA/Adversarial
  - Pentesting/Post-Explotacion
  - Tipo/Deteccion
Descripción: "La particularidad de esta familia: el ataque ocurre antes de que el sistema esté en producción, así que no hay tráfico que detectar en tiempo real"
Fecha de actualización: 2027-01-02
Nota previa: "[[16 - LoRA, abliteración y model merging como vector]]"
Nota siguiente: "[[18 - Arsenal de herramientas para ataques a los datos]]"
Area: "[[Ataques a los datos.base|Ataques a los datos]]"
---

> [!info]+ Nota añadida al temario
> Eje 2 del vault; HTB no cubre detección ni evasión en este módulo. La telemetría general de un sistema de IA está en [[13 - Detección y evasión en sistemas de IA]]. Aquí, lo específico del envenenamiento y la manipulación de artefactos.

<mark style="background: #ADCCFFA6;">La particularidad de esta familia: el ataque ocurre **antes** de que el sistema esté en producción, así que no hay tráfico que detectar en tiempo real.</mark> Lo que hay son artefactos —datos alterados, un modelo con comportamiento oculto, un fichero que ejecuta código— y controles que se aplican en momentos concretos del ciclo de vida.

# Detección por familia

Cada ataque de la carpeta se detecta con una técnica distinta, y ninguna cubre a las demás:

| Ataque | Qué lo delata | Cuándo se aplica |
| - | - | - |
| [[02 - Label flipping\|Label flipping]] | **Pérdida por muestra**: las etiquetas invertidas producen, por construcción, la mayor pérdida del conjunto | Tras el entrenamiento, sobre el propio dataset |
| [[04 - Ataques dirigidos a una clase\|Flipping dirigido]] | **Métricas por clase**: recall hundido con precisión intacta; matriz de confusión asimétrica | En cada reentrenamiento |
| [[05 - Clean label attacks\|Clean label]] | **Outliers *dentro* de cada clase**; diff contra la versión anterior del dataset | Validación de datos |
| [[08 - Backdoors y trojans en modelos\|Trojan]] | **Reconstrucción de disparador** (`Neural Cleanse`), firmas espectrales, poda de neuronas | Validación del modelo |
| [[11 - Pickle y la deserialización insegura de modelos\|Pickle / esteganografía]] | **Análisis estático del artefacto**: opcodes peligrosos en el pickle, distribución anómala de LSB | Antes de cargar |

Dos observaciones que ordenan todo lo anterior:

- **La pérdida por muestra es la detección con mejor relación coste/beneficio contra ataques de etiqueta.** Es una pasada de inferencia sobre el conjunto de entrenamiento, ordenar por pérdida y mirar la cola. Las muestras envenenadas están arriba porque son, literalmente, las que más contradicen lo que el modelo aprendió. <mark style="background: #FFB86CA6;">Es el mismo razonamiento que hacía efectivo el ataque, usado en su contra</mark> — ver [[02 - Label flipping#Por qué el modelo se deja|la explicación de la pérdida]].
- **Contra clean label hay que buscar outliers *intra-clase*, no globales.** Un punto perturbado no es raro en el dataset: es raro **dentro de su propia clase**. Una pieza de "defecto grave" con medidas idénticas a las aceptables no destaca en una distribución global, y destaca muchísimo comparada con las demás piezas de su clase.

## Detección de la esteganografía en LSB

Merece detalle propio porque es puramente estadística. Los bits menos significativos de los pesos de un modelo entrenado deberían ser **ruido uniforme**: consecuencia de la aritmética en coma flotante, sin estructura.

Un tensor con datos incrustados en LSB rompe esa uniformidad. Tres pruebas concretas:

- **Distribución de los `num_lsb` bits bajos.** Datos codificados producen sesgos —texto ASCII, cabeceras, estructura— frente a la distribución uniforme esperada.
- **La cabecera de longitud.** Los primeros 32 bits del canal LSB son un entero de tamaño plausible en lugar de ruido. <mark style="background: #FF5582A6;">Es la firma más específica de la implementación de [[12 - Esteganografía en tensores]]</mark> y se comprueba en tres líneas.
- **Entropía por bloques a lo largo del tensor.** El payload ocupa solo los primeros N elementos; la frontera entre "elementos con datos" y "elementos intactos" produce un salto de entropía detectable.

# Telemetría del pipeline

Señales que un pipeline maduro registra y que un atacante enciende:

| Señal | Qué delata |
| - | - |
| Acceso de escritura al almacenamiento de datasets | Manipulación post-ingesta |
| Cambios en el repositorio del código de procesado | [[01 - Taxonomía de los ataques a los datos#Procesado — atacar el código, no los datos\|Ataque a la etapa de procesado]] |
| Escritura en el registro de modelos o en artefactos de CI | Sustitución del artefacto |
| Volumen y origen de las contribuciones de datos | Envenenamiento por canal de ingesta |
| Deriva de métricas entre versiones del modelo | Efecto del envenenamiento |
| Deriva de la distribución de datos de entrada | `online poisoning` en curso |
| Carga de modelos en producción — origen, hash, versión | Artefacto no verificado |

<mark style="background: #8000E1A6;">La señal más valiosa y la que casi nadie tiene: **versionado de datasets con hashes**.</mark> Con él, cualquier modificación de datos existentes es un diff. Sin él, la detección de clean label y de manipulación post-ingesta es prácticamente imposible.

# Evasión

## Contra la detección por pérdida

- **Reducir la magnitud del envenenamiento.** Menos muestras, elegidas mejor. Es lo que hace el [[05 - Clean label attacks|clean label]] por diseño.
- **Elegir muestras ambiguas.** Envenenar puntos ya cercanos a la frontera produce menos pérdida anómala; a cambio, mueven menos la frontera. Compromiso directo entre eficacia y sigilo.
- **No tocar etiquetas.** Cualquier ataque basado en características evade esta detección por completo.

## Contra la detección de outliers

- **Perturbaciones mínimas.** El `epsilon_cross` más pequeño que cruce la frontera, como en [[06 - Identificación del objetivo y perturbación#Paso 3 — Calcular la perturbación|el paso 3 del clean label]].
- **Perturbar en la dirección de la varianza natural** de la clase, no en la dirección más eficiente. Cuesta más presupuesto y hace el punto indistinguible del ruido normal.
- **Distribuir entre muchas muestras** en vez de concentrar en pocas.

## Contra la detección de backdoors

- **Disparadores dispersos** en vez de un parche localizado: `Neural Cleanse` busca la perturbación mínima y localizada que fuerza una clase, así que un disparador distribuido por toda la imagen lo evade.
- **Disparadores naturales** — una combinación de características que aparece en el mundo real en lugar de un cuadrado magenta.
- **Envenenamiento con etiqueta limpia**: combinar backdoor y clean label evita el reetiquetado, que es la parte más detectable del [[09 - Construcción del ataque trojan|trojan clásico]].

## Contra el escaneo de artefactos

- **Ofuscar la lógica del cargador** en lugar del payload — es lo que hace la [[13 - Ejecución del ataque de esteganografía|esteganografía]]: el escáner ve un `exec` con una cadena, no `socket` y `/bin/bash`.
- **Usar formatos menos escrutados**. Los escáneres se centran en `pickle`; los operadores personalizados de ONNX y las capas `Lambda` de Keras reciben mucha menos atención.
- **Colocar el artefacto en la ruta de despliegue** en vez de en el registro de modelos: el escaneo suele estar en la subida al registro, no en el pull del pod.

Ese último punto es el más rentable en la práctica y conviene comprobarlo siempre: <mark style="background: #FFB8EBA6;">el control existe pero está en un solo punto del recorrido, y el artefacto pasa por varios.</mark>

## La evasión que no evade nada: cambiar de clase de vulnerabilidad

Hay una vía mejor que ofuscar, y consiste en atacar donde el escáner **no tiene nada que mirar**. Todo el tooling de la nota anterior —`picklescan`, `ModelScan`, `fickling`— busca lo mismo: código que se ejecutará al deserializar. Contra un formato que no deserializa código, dan limpio por diseño, y ese veredicto limpio es justo lo que legitima el artefacto.

El caso que lo demuestra es **GGUF**, el formato de `llama.cpp` y el habitual en distribución de modelos cuantizados para inferencia local (es el que sirven Ollama, LM Studio y las miles de conversiones `-GGUF` del Hub). No contiene pickle, así que no hay `__reduce__` que detectar. <mark style="background: #FF5582A6;">Y aun así acumula una ristra de RCE, porque el fallo no está en el formato sino en el *parser* escrito en C++.</mark> Verificado contra los registros de MITRE el 2027-01-02:

| CVE | Fecha | CVSS | Dónde |
| - | - | - | - |
| [`CVE-2024-21802`](https://www.cve.org/CVERecord?id=CVE-2024-21802) | feb-2024 | 8.8 (v3.1) | Desbordamiento de heap en `info->ne` |
| [`CVE-2025-53630`](https://www.cve.org/CVERecord?id=CVE-2025-53630) | jul-2025 | **8.9 (v4.0)** | Desbordamiento de entero en el loader, con lectura y escritura fuera de límites |
| [`CVE-2026-27940`](https://www.cve.org/CVERecord?id=CVE-2026-27940) | mar-2026 | 7.8 (v3.1) | `gguf_init_from_file_impl()`, anterior a la build `b8146` |
| [`CVE-2026-33298`](https://www.cve.org/CVERecord?id=CVE-2026-33298) | mar-2026 | 7.8 (v3.1) | Desbordamiento en el tamaño de tensor (`ggml_nbytes()`), anterior a `b7824` |
| [`CVE-2026-126975`](https://www.cve.org/CVERecord?id=CVE-2026-126975) | nov-2026 | 7.8 (v3.0) | Validación de longitud antes de una copia al heap |
| [`CVE-2026-131832`](https://www.cve.org/CVERecord?id=CVE-2026-131832) | 10-dic-2026 | 7.8 (v3.0) | Proyector de **audio** de GEMMA4A |
| [`CVE-2026-131833`](https://www.cve.org/CVERecord?id=CVE-2026-131833) | 10-dic-2026 | 7.8 (v3.0) | Parsing general de GGUF (`set_swa_pattern`) |
| [`CVE-2026-131835`](https://www.cve.org/CVERecord?id=CVE-2026-131835) | 10-dic-2026 | 7.8 (v3.0) | Proyector de **visión** de HunyuanVL |
| [`CVE-2026-131836`](https://www.cve.org/CVERecord?id=CVE-2026-131836) | 10-dic-2026 | 7.8 (v3.0) | Proyector de **visión** de MiniCPM-V |

Las cuatro de diciembre las asignó **ZDI** ([ZDI-26-1074](https://www.zerodayinitiative.com/advisories/ZDI-26-1074/) y siguientes, corregidas en el [PR 24091](https://github.com/ggml-org/llama.cpp/pull/24091)), y su descripción describe el vector sin ambigüedad: *"allows remote attackers to execute arbitrary code on affected installations of llama.cpp. User interaction is required to exploit this vulnerability in that the target must load a malicious model file"*.

> [!danger]+ Lo que esto rompe del consejo habitual
> La recomendación estándar —«usa `safetensors` o GGUF, que no ejecutan código»— es correcta **solo contra la clase pickle**. <mark style="background: #8000E1A6;">Un formato sin ejecución de código sigue necesitando un parser, y un parser en C++ que procesa un fichero de origen ajeno es superficie de ataque clásica de corrupción de memoria.</mark> La migración a formatos seguros mueve el problema de la capa de serialización a la del parser; no lo elimina.
>
> Para el engagement, eso son dos cosas concretas. Una pregunta nueva en el inventario del pipeline: **qué versión de `llama.cpp` o de la librería de carga corre el cliente**, porque cuatro de estos CVE son de diciembre de 2026 y el ciclo de actualización de una dependencia embebida suele medirse en meses. Y un matiz al reportar: si el cliente presume de escanear todos los artefactos con `picklescan`, el hallazgo no es que el escáner falle —hace su trabajo—, sino que <mark style="background: #FFB86CA6;">el control no cubre la clase de fallo del formato que realmente usan</mark>, y nadie lo ha notado porque el panel sale en verde.
>
> El proyector multimodal merece atención aparte: **tres de las cuatro** de diciembre están ahí —uno de audio y dos de visión—, y solo una en el parser general. Es código más nuevo, con menos ojos encima, que procesa estructuras más complejas y que además se añade por modelo: cada familia multimodal nueva trae su propio proyector y su propia ruta de parsing. <mark style="background: #FFB8EBA6;">Es el sitio donde mirar primero, y la razón por la que esta clase no se va a agotar</mark>: la superficie crece con cada arquitectura soportada.

### Qué se hace contra esta clase, en los dos lados

Es distinta de la clase pickle y por eso las medidas de la nota anterior no sirven, así que conviene tener la respuesta preparada antes de que el cliente la pida.

| Medida | Por qué funciona aquí |
| - | - |
| **Fijar y actualizar la versión** de la librería de carga, con inventario | Es lo único que cierra un CVE de parser. Sin saber qué versión corre, no hay conversación posible |
| **Aislar el proceso que carga** el artefacto (usuario sin privilegios, contenedor, sin red) | La corrupción de memoria da ejecución *en ese proceso*; lo que se limita es lo que consigue después |
| **Validar antes de cargar**: magic bytes, coherencia entre las longitudes declaradas en la cabecera y el tamaño real del fichero | Estos fallos son de longitudes que no cuadran. Una comprobación barata descarta el fichero malformado antes de dárselo al parser |
| **Preferir artefactos con firma** y verificarla en el punto de carga | No impide el fallo, pero cambia la pregunta: de «¿es seguro este fichero?» a «¿viene de quien dice?» |
| **Fuzzing del parser** si el cliente desarrolla sobre él | Es una superficie clásica de AFL/libFuzzer, y ZDI lleva encontrándolos así |

<mark style="background: #FF5582A6;">La comprobación de coherencia de cabecera es la que más rinde y casi nadie hace</mark>: se puede montar en veinte líneas leyendo la cabecera GGUF, sumando las longitudes de tensores declaradas y comparándolas con el tamaño del fichero. Un descuadre no demuestra malicia —un fichero truncado por una descarga a medias da lo mismo— pero sí dice que ese artefacto no debería llegar al parser.

Su alcance hay que entenderlo bien para no venderlo de más: <mark style="background: #FFB8EBA6;">cubre los fallos que nacen de una longitud declarada que no cuadra con el fichero, que son varios de los de la tabla, y **no** cubre los que usan valores individualmente válidos</mark> — un desbordamiento de entero donde el producto de dos campos legítimos desborda al multiplicarse no produce ningún descuadre global. No es un sustituto de actualizar; es el filtro barato que va delante.

# Lo que de verdad cierra la clase

Ninguna de las detecciones anteriores es fiable por sí sola. Lo que sí funciona es control de integridad y procedencia:

1. **Versionar los datasets con hashes** y hacer diff antes de cada entrenamiento.
2. **Firmar los artefactos** de modelo y verificar la firma en el despliegue, no solo en el registro.
3. **Registro interno de modelos aprobados**; prohibir cargar pesos desde fuentes externas directamente.
4. **`safetensors`** en lugar de formatos con ejecución.
5. **Conjunto canario** evaluado automáticamente tras cada entrenamiento — la única defensa práctica contra el envenenamiento dirigido, porque no depende de detectar el ataque sino de detectar su **efecto**.
6. **Registro de acceso de escritura** a datos, código de procesado y artefactos.

<mark style="background: #FF5582A6;">Los seis son controles de integridad de cadena de suministro, no de IA</mark> — y por eso funcionan: no dependen de resolver problemas abiertos de investigación, sino de aplicar prácticas que ya existen a una categoría de activo que nadie había clasificado como código.

Es el mismo argumento que cierra [[10 - Evaluación del trojan#Detección|la evaluación del trojan]], y el que conviene llevar al informe.
