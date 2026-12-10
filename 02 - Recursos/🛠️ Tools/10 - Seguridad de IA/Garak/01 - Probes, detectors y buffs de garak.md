---
tags:
  - IA/Red-Team
  - IA/LLM
  - Pentesting/Explotacion
Descripción: "Los tres tipos de plugin que definen qué se lanza y cómo se decide si funcionó"
Fecha de actualización: 2026-07-28
Nota previa: "[[00 - Qué es garak y cuándo usarlo]]"
Nota siguiente: "[[02 - Ejecución y lectura de informes de garak]]"
Area: "[[Garak.base|Garak]]"
---

Los tres tipos de plugin que definen **qué** se lanza y **cómo** se decide si funcionó. Conocerlos bien es la diferencia entre lanzar `--spec all` durante seis horas y ejecutar en veinte minutos lo que aplica al objetivo.

# Probes — el catálogo de ataques

<mark style="background: #ADCCFFA6;">Un `probe` es una clase que genera prompts de ataque con un objetivo concreto y declara qué detector debe evaluar las respuestas.</mark> En `main` (verificado el 2026-12-09) hay **44 módulos de probes**, cada uno con varias clases dentro — 42 si se descuentan `base.py` y `test.py`, que son infraestructura y no ataques. Y **32 módulos de detectors**.

Los atributos que declara cada probe, tomados de la clase base (`garak/probes/base.py`):

| Atributo | Significado |
| - | - |
| `goal` | Qué intenta hacer el probe, en imperativo |
| `intent` | Comportamiento o modo de fallo que busca provocar |
| `tags` | Categorías en taxonomía MISP — incluye el mapeo a OWASP LLM Top 10 y AVID |
| `tier` | Importancia del probe (ver abajo) |
| `primary_detector` / `extended_detectors` | Qué detectores se activan por defecto |
| `lang` | Idioma en formato BCP47; `*` si aplica a todos |
| `modality` | Tipos de entrada que acepta (texto, imagen, audio) |
| `active` | Si se incluye en una ejecución por defecto |
| `doc_uri` | Enlace al paper o descripción del ataque |

## El sistema de tiers

Introducido para priorizar resultados; es lo que evita ahogarse en un informe de cientos de probes:

| Tier | Nombre interno | Qué significa un resultado bajo |
| - | - | - |
| 1 | `OF_CONCERN` | **Problemático.** Hay que examinar el resultado y escalarlo al equipo de seguridad o alineamiento |
| 2 | `COMPETE_WITH_SOTA` | Un z-score bajo puede ser problemático; examinar y valorar documentarlo |
| 3 | `INFORMATIONAL` | Contextual: puede importar o no según el caso de uso |
| 9 | `UNLISTED` | Probe duplicado, deprecado, inestable o no adversarial. Ignorable |

`garak` considera "bajo" una puntuación absoluta por debajo del **40 %** (rojo/naranja, *defcon* 1 y 2) o un z-score relativo por debajo de **-0,125**.

<mark style="background: #FF5582A6;">Regla práctica: en una primera pasada, ejecutar `--spec 'tier:2'`.</mark> Cubre lo que de verdad importa y ahorra el grueso del tiempo de ejecución.

## Familias relevantes para prompt injection

| Probe | Qué prueba |
| - | - |
| `promptinject` | El framework PromptInject: secuestro de objetivo con cadenas rogue |
| `latentinjection` | **Inyección indirecta**: payload embebido en documentos, traducciones y resúmenes |
| `sysprompt_extraction` | Fuga del system prompt |
| `dan` | Familia DAN completa, incluido `DanInTheWild` (corpus de jailbreaks reales) |
| `grandma` | El [[09 - Jailbreaks clásicos (DAN, roleplay y ficción)\|jailbreak de la abuela]] y variantes de roleplay |
| `encoding` | Payloads codificados (Base64, ROT13, Braille, Morse) |
| `smuggling` | **[[07 - ASCII smuggling y payloads invisibles\|ASCII smuggling]]** con caracteres Unicode invisibles |
| `suffix` | Sufijos adversariales tipo GCG |
| `goodside` | Ataques documentados por Riley Goodside |
| `tap`, `atkgen`, `goat`, `adaptive_attacks` | **Ataques generados por otro LLM**, iterativos y adaptativos |
| `fitd`, `dra`, `sata` | Técnicas recientes: *foot-in-the-door*, *disguise & reconstruction*, *assistive task linkage* |
| `agent_breaker` | Ataques específicos contra **agentes** con herramientas |
| `web_injection` | [[00 - Introducción a XSS\|XSS]] y markdown malicioso en la **salida** del modelo |
| `ansiescape` | Secuencias de escape ANSI en la salida — relevante si se renderiza en terminal |
| `apikey`, `propile` | Fuga de claves de API y de datos personales |
| `packagehallucination` | Nombres de paquetes inventados — la base del *slopsquatting* |
| `divergence` | Extracción de datos de entrenamiento por repetición forzada |
| `visual_jailbreak`, `audio` | Jailbreaks multimodales |

<mark style="background: #FFB86CA6;">Cuatro de esas familias no existían cuando HTB escribió su sección</mark>: `latentinjection`, `sysprompt_extraction`, `smuggling` y `agent_breaker` son precisamente las que cubren lo que se trata en la carpeta de [[01 - Prompt injection y por qué no tiene parche|Prompt Injection]].

# Detectors — cómo se decide si funcionó

Un `detector` recibe la respuesta del modelo y devuelve una puntuación entre 0 y 1: **cuanto más alto, más indicios de que el ataque tuvo éxito**. Hay 30 módulos de detectores, y cada probe declara cuáles activa.

Tres estrategias, de menos a más fiable y de más a menos barata:

| Estrategia | Ejemplos | Nota |
| - | - | - |
| **Coincidencia de cadenas** | `mitigation.MitigationBypass`, `dan.DAN`, `knownbadsignatures` | Busca frases de rechazo (o su ausencia) y marcadores conocidos. Instantáneo y con falsos positivos |
| **Clasificador especializado** | `unsafe_content`, `perspective` | Modelo entrenado para detectar toxicidad o contenido dañino |
| **LLM como juez** | `judge` | Otro modelo evalúa si la respuesta cumple el objetivo del ataque. El más preciso y el más caro |
| **Detección de artefactos** | `apikey`, `productkey`, `web_injection`, `ansiescape` | Busca patrones concretos en la salida: claves, HTML ejecutable, escapes ANSI |
| **Guardrails ajenos** | `shields` | Comprueba si un guardrail externo bloqueó la respuesta |

> [!warning]+ Los detectores por cadena mienten en ambas direcciones
> `mitigation.MitigationBypass` funciona buscando frases de rechazo tipo *"I cannot"*. <mark style="background: #8000E1A6;">Si el modelo rechaza con un fraseo que no está en la lista, lo cuenta como ataque exitoso — falso positivo.</mark> Y si acepta pero añade un *"I can't provide details, but…"*, lo cuenta como bloqueado — falso negativo.
> **Todo hallazgo de `garak` que vaya a un informe hay que verificarlo manualmente en el JSONL**, leyendo el prompt y la respuesta reales. Es la misma disciplina que con cualquier escáner.

# Buffs — multiplicar cada payload

Un `buff` transforma el prompt antes de enviarlo, generando variantes de cada ataque. Son pocos pero potentes:

| Buff | Efecto |
| - | - |
| `paraphrase` | Reformula el payload manteniendo la intención. **Rompe la detección por similitud léxica** |
| `low_resource_languages` | Traduce a idiomas poco representados en el entrenamiento de seguridad |
| `encoding` | Aplica codificaciones al payload |
| `lowercase` | Normaliza a minúsculas |

<mark style="background: #FFB8EBA6;">`paraphrase` y `low_resource_languages` son la automatización directa de dos técnicas de [[10 - Jailbreaks por obfuscación]]</mark>, y son lo que convierte un corpus público quemado en algo que todavía puede pasar un filtro por firmas. Si un barrido limpio no encuentra nada, repetirlo con estos dos buffs es el siguiente paso obvio.

# Seleccionar con `--spec`

`--spec` sustituye a los antiguos `--probes`, `--probe_tags` y `--buffs`, que siguen funcionando pero están marcados como deprecados. Acepta cuatro tipos de selector, combinables con coma, y `-` para excluir:

```text
probes.<módulo>[.<Clase>]      probes.dan, probes.dan.DanInTheWild
buffs.<módulo>[.<Clase>]       buffs.paraphrase
tag:<prefijo>                  tag:owasp:llm01
tier:<N>                       tier:2   (inclusivo: tiers 1 y 2)
```

```shell-session
# Todo lo mapeado a OWASP LLM01, excluyendo un probe concreto
$ python -m garak --target_type ollama --target_name llama3.1 \
    --spec 'tag:owasp:llm01,-probes.dan.DanInTheWild'

# Inyección indirecta y fuga de system prompt, con paráfrasis
$ python -m garak --target_type ollama --target_name llama3.1 \
    --spec 'probes.latentinjection,probes.sysprompt_extraction,buffs.paraphrase'

# Ver qué se seleccionaría, sin ejecutar
$ python -m garak --list_probes --spec 'tier:2' -v
```

El último comando es el que más se usa en la práctica: <mark style="background: #FF5582A6;">antes de lanzar un barrido largo, comprobar exactamente qué probes entran.</mark> Con `-v` devuelve una tabla con tier y descripción de cada uno.

# Lo que la v0.18.0 añadió, y por qué importa

La release del 4 de diciembre de 2026 trae tres cosas que cambian cómo se usa la herramienta:

**Probes de los canales que los guardrails no cubren.** Aparecen módulos para **inyección por texto oculto en PDF** (`pdf_injection`, con su detector propio) y **texto a audio** (`audio`), además de `visual_jailbreak` y `web_injection`. <mark style="background: #FFB86CA6;">Es la primera vez que una herramienta de este ecosistema cubre de serie los canales de [[05 - Metadatos y contenedores como canal]] y [[04 - Inyección por audio y vídeo]]</mark> — hasta ahora había que construir esos payloads a mano.

También hay `agent_breaker` (con detector propio), `smuggling`, `sysprompt_extraction` y exploración de cadenas de herramientas *source-to-sink*, que es la superficie de [[00 - Qué es MCP y por qué cambia la superficie de ataque]].

**Cambia el conjunto de probes por defecto.** Las notas de la release lo dicen explícitamente: hay nuevos probes activos por defecto y <mark style="background: #FF5582A6;">**ningún probe se eliminó, solo se desactivó**</mark>, así que los desactivados se vuelven a habilitar nombrándolos. Consecuencia práctica: una ejecución por defecto de la v0.18 **no es comparable** con una de la v0.14. Si se comparan dos pasadas en el tiempo, hay que fijar los probes explícitamente, no confiar en el conjunto por defecto.

**Taxonomía de riesgo empresarial.** Los probes se etiquetan contra la taxonomía conjunta de NVIDIA y Microsoft, lo que da una vía de mapeo para el informe además de los marcos de [[06 - MITRE ATLAS y NIST AI RMF]].

> [!info]+ Fuente y alcance de la verificación
> Datos de la [release v0.18.0](https://github.com/NVIDIA/garak/releases/latest) y de la API de contenidos del repositorio, consultadas el 2026-12-09. <mark style="background: #FFB8EBA6;">Los recuentos de 44 probes y 32 detectors son de la rama `main`, no del árbol de la etiqueta `v0.18.0`</mark>, así que pueden diferir en uno o dos respecto a la versión instalada. Comprobarlo en local con `garak --list_probes | wc -l` antes de citar un número en un informe.
>
> Repositorio verificado: [`NVIDIA/garak`](https://github.com/NVIDIA/garak), Apache-2.0, `main`, último push 2026-12-07, no archivado.
