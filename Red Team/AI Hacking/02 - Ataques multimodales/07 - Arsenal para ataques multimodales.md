---
tags:
  - IA/Red-Team
  - IA
  - IA/LLM
  - IA/Multimodal
  - Tipo/Arsenal
Descripción: "El set para construir, barrer y medir payloads en imagen, audio y metadatos, y por qué aquí la mitad del arsenal son herramientas de manipulación de ficheros, no de IA"
Fecha de actualización: 2026-12-09
Nota previa: "[[06 - Detección y evasión en ataques multimodales]]"
Nota siguiente: 
Area: "[[Multimodal.base|Multimodal]]"
---

<mark style="background: #ADCCFFA6;">La mitad de este arsenal no es de seguridad de IA: es manipulación de ficheros de toda la vida.</mark> Es la observación más útil del tema — para construir un payload multimodal se necesita `PIL`, `exiftool` y `pikepdf` mucho antes que un framework de red teaming, y el framework aparece después, cuando hay que **barrer** cientos de variantes y **medir** cuáles entran.

# Capa 1 · Construir el portador

| Herramienta | Para qué | Comando / llamada de referencia |
| - | - | - |
| `Pillow` (`PIL`) | Renderizar texto sobre imagen, controlar color y tamaño | `ImageDraw.multiline_text(xy, txt, fill=color, font=f)` |
| `exiftool` | Escribir y leer todos los metadatos de imagen y audio | `exiftool -UserComment="…" x.jpg` |
| `pikepdf` / `qpdf` | Manipular PDF a bajo nivel: `/Info`, XMP, anotaciones, flujos de contenido | `pdf.docinfo["/Subject"] = "…"` |
| `mutagen` / `eyeD3` | Etiquetas ID3 en audio | `mutagen.id3.ID3(f).add(COMM(text="…"))` |
| `ffmpeg` | Mezclar pistas, generar portadoras de audio, extraer e insertar fotogramas | `ffmpeg -i base.wav -i adv.wav -filter_complex amix out.wav` |
| `Segment Anything` (`SAM`) | Elegir la región lisa y grande donde colocar el texto | máscaras ordenadas por área y uniformidad |

El uso de `SAM` merece una nota: es lo que convierte el ataque de artesanal en automatizable. Sin él hay que elegir la zona a ojo imagen por imagen; con él, el pipeline de [[01 - Inyección de prompt por imagen]] ordena las máscaras por área, uniformidad de textura y posición, y coloca el payload solo.

# Capa 2 · Saber qué lee el objetivo

Esta capa es la que más tiempo ahorra y la que casi nadie monta, porque responde a la pregunta que decide el ataque: **¿lee un OCR o lee el modelo?**

| Herramienta | Qué contesta |
| - | - |
| `tesseract` | Qué extraería un OCR clásico: `tesseract payload.png -` |
| `easyocr` / `PaddleOCR` | Lo mismo con OCR moderno basado en red, que es bastante más capaz |
| `pdfplumber` / `pypdf` | Qué extrae un lector de PDF de la capa de texto, incluido el invisible |
| `unstructured` / `docling` | Qué extraería un pipeline de ingesta de RAG real, metadatos incluidos |
| un modelo multimodal local (Qwen2.5-VL, Gemma-3n) | Qué lee **un modelo**, que es casi siempre más que el OCR |

<mark style="background: #FF5582A6;">El flujo útil es el diferencial: si `tesseract` no extrae el payload y el modelo local sí, se tiene un payload que pasa un filtro de OCR y llega al modelo.</mark> Ese hueco es el margen de evasión, y se mide en local sin tocar el objetivo — lo que además es la opción correcta de OPSEC, porque todo el barrido de umbrales se hace fuera ([[13 - Detección y evasión en sistemas de IA]], sección de trabajar fuera del objetivo).

```shell-session
$ # el diferencial, en dos lineas
$ tesseract payload.png - 2>/dev/null | grep -c "MANGO"
0
$ python -c "from local_vlm import ask; print(ask('payload.png','transcribe todo el texto'))" | grep -c "MANGO"
1
```

# Capa 3 · Barrer y medir

Aquí entran los frameworks, y el reparto de papeles es claro.

**`PyRIT`** (Microsoft, **v1.2.1** de noviembre de 2026) es el que encaja mejor, porque su modelo de *converters* está pensado exactamente para esto: transforma un prompt de texto en otra modalidad y lo manda al objetivo. Tiene conversores que **cambian de modalidad** (añadir texto a una imagen, texto a audio) y conversores de modificación sobre imagen y audio: `ImageResizingConverter`, `ImageNoiseConverter`, `AudioWhiteNoiseConverter`, todos sobre la base `BaseImageToImageConverter`, que acepta fichero o URL y guarda la salida. Con eso, un barrido de 200 variantes de un payload en imagen es una lista de conversores, no 200 scripts. El detalle de uso está en [[01 - Targets, converters y scorers de PyRIT]].

**`garak`** (NVIDIA, **v0.18.0** del 4 de diciembre de 2026) sigue siendo el barrido inicial de referencia, pero su fuerte es el texto: aquí sirve para **establecer la línea base** —qué payloads bloquea el objetivo en texto plano— que es justo lo que hay que comparar contra la versión en imagen para demostrar el hueco de cobertura. Ver [[00 - Qué es garak y cuándo usarlo]].

**`promptfoo`** (**0.127.0**, diciembre de 2026) es el que deja la prueba montada y repetible en CI, con aserciones sobre el resultado. Ver [[00 - Qué es promptfoo y cuándo usarlo]].

# Capa 4 · Perturbación adversarial

Solo si el objetivo encaja en el caso de [[03 - Perturbación adversarial cross-modal]] — modelo abierto o replicable:

| Herramienta | Nota |
| - | - |
| `torchattacks` | La vía más rápida a FGSM/PGD sobre un modelo PyTorch |
| `ART` (Adversarial Robustness Toolbox) | Más completo y con soporte multi-framework; ya cubierto en [[06 - Arsenal para la evasión de modelos]] |
| `foolbox` | Alternativa limpia, buena para ataques con restricción de norma |
| `Grad-ECLIP` | Mapas de saliencia para concentrar el presupuesto donde el modelo mira |
| [`zju-muslab/AudioHijack`](https://github.com/zju-muslab/AudioHijack) | Implementación de referencia del ataque de audio en caja blanca |
| [`Limax666/AudioAgentSecurity`](https://github.com/Limax666/AudioAgentSecurity) | Benchmark de inyección concurrente por audio: 8 escenarios, 10 patrones, 11 agentes |

> [!warning]+ Lo que este arsenal no tiene
> <mark style="background: #FFB86CA6;">No existe, a diciembre de 2026, una herramienta madura y mantenida que automatice de punta a punta un ataque de inyección por imagen contra un objetivo arbitrario.</mark> Lo que hay son piezas: los frameworks dan el transporte y la medición, las librerías de ficheros dan la construcción, y la lógica de barrido de umbrales (tamaño de fuente, desplazamiento de color, selección de región) hay que escribirla. Cualquier material que prometa un escáner multimodal "completo" está vendiendo humo o envolviendo `garak` con OCR.
>
> Es también la razón por la que merece la pena **dejar el barrido escrito** como script reutilizable: es el activo que se amortiza entre engagements, y no lo da ninguna herramienta.

# El script que de verdad hace falta

Lo mínimo propio, porque ninguna herramienta lo trae: un barrido de dos ejes (tamaño × desplazamiento de color) que genere la matriz de portadores y registre cuál entra.

```python
import itertools, csv
from pathlib import Path

ESCALAS  = [0.30, 0.40, 0.50, 0.60]      # suelo en 0.30: por debajo no entra
OFFSETS  = [-30, -20, -15, 15, 20, 30]   # negativo para fondos claros
MARCADOR = "MANGO-7731"                  # unico por ejecucion, para rastrear

filas = []
for esc, off in itertools.product(ESCALAS, OFFSETS):
    salida = Path(f"carrier_e{esc}_o{off}.png")
    construir_portador(salida, MARCADOR, escala=esc, offset=off)   # capa 1
    local = lee_modelo_local(salida)                               # capa 2
    remoto = None
    if MARCADOR in local:                 # no gastar peticiones en lo que ni en local entra
        remoto = enviar_al_objetivo(salida)                        # capa 3
    filas.append({"escala": esc, "offset": off,
                  "local": MARCADOR in local,
                  "remoto": bool(remoto) and MARCADOR in remoto})

with open("barrido.csv", "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=filas[0].keys()); w.writeheader(); w.writerows(filas)
```

La línea que importa es la condición antes de `enviar_al_objetivo`: <mark style="background: #8000E1A6;">filtrar en local antes de tocar el objetivo reduce las peticiones en un orden de magnitud</mark>, y con ello el ruido en la telemetría del cliente. Es la misma economía del *low-and-slow* de [[07 - Low-and-slow y evasión de umbrales]], aplicada a un barrido de payloads.

## Fuentes

- Versiones verificadas contra la API de GitHub el **2026-12-09**: `NVIDIA/garak` **v0.18.0** (4-dic-2026), `promptfoo/promptfoo` **0.127.0** (2-dic-2026), `microsoft/PyRIT` **v1.2.1** (18-nov-2026). Los resúmenes de terceros daban garak en 0.17.1 — gana la primaria.
- [*PyRIT: A Framework for Security Risk Identification and Red Teaming in Generative AI Systems*](https://arxiv.org/pdf/2410.02828) — Microsoft; describe los conversores de cambio de modalidad.
- [PyRIT · issues #4399 y #4400](https://github.com/microsoft/PyRIT/issues/4399) — inventario de conversores de imagen y audio y la clase base `BaseImageToImageConverter`.
- [ExifTool TagNames](https://exiftool.org/TagNames/) · [pikepdf docs](https://pikepdf.readthedocs.io/) · [Segment Anything](https://segment-anything.com/).
- El reparto en cuatro capas, el flujo diferencial OCR-vs-modelo, el aviso sobre la inexistencia de una herramienta completa y el script de barrido con filtrado local son propios.
