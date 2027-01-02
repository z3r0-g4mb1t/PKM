---
tags:
  - IA/Red-Team
  - Pentesting/Enumeracion
  - Tipo/Introduccion
Descripción: "picklescan detecta ficheros pickle de Python que realizan acciones sospechosas"
Fecha de actualización: 2027-01-02
Nota previa: 
Nota siguiente: 
Area: "[[Picklescan.base|Picklescan]]"
---

<mark style="background: #ADCCFFA6;">`picklescan` detecta ficheros `pickle` de Python que realizan acciones sospechosas.</mark> Es deliberadamente pequeño y específico —solo `pickle`, sin más formatos— y esa simplicidad es su virtud: es rápido, tiene códigos de salida limpios y **es el escáner que usa Hugging Face** para revisar automáticamente los modelos de su hub.

Ese último dato es el que lo hace relevante en un engagement: <mark style="background: #FFB86CA6;">saber qué detecta `picklescan` es saber qué filtro han pasado los modelos que el cliente descargó del hub</mark> — y, por tanto, qué se le pudo colar.

> [!important]+ Cuál de los tres usar, y por qué no son intercambiables
> El vault documenta tres escáneres de artefactos y la diferencia entre ellos decide el resultado. Estado verificado contra PyPI y la API de GitHub el **2027-01-02**:
>
> | Herramienta | Versión | Qué hace, de verdad | Cuándo es la correcta |
> | - | - | - | - |
> | [[00 - Qué es fickling y análisis de pickle\|`fickling`]] | 0.1.13 (3-nov-2026), **el más activo** (push 31-dic-2026) | **Descompila** el pickle a su bytecode y lo analiza como programa; también inyecta payloads | Cuando hay que **entender** un artefacto sospechoso, o construir uno |
> | `picklescan` | 1.0.5 (1-jul-2026) | Busca **importaciones peligrosas** en el pickle. Sin descompilar | Para saber **qué filtra el Hub**: es el suelo que cualquier atacante da por superado |
> | [[00 - Qué es ModelScan\|`ModelScan`]] | 0.8.8 (**18-feb-2026**, casi un año sin release) | Cubre **más formatos**: `pickle`, `joblib`, `h5`, SavedModel, TorchScript | Cuando el artefacto **no** es un pickle. Su organización, Protect AI, archivó `LLM Guard` y `Rebuff` |
>
> <mark style="background: #FF5582A6;">La consecuencia ofensiva de que `picklescan` sea el del Hub: un payload que lo evada está publicado y descargable.</mark> No es el escáner a batir para un atacante con objetivo — es el que ya está batido. Por eso, al auditar un cliente que confía en «lo bajamos de Hugging Face, que lo escanea», la respuesta es que ese escaneo detecta importaciones peligrosas conocidas y nada más: ni ofuscación del bytecode, ni [[12 - Esteganografía en tensores|payloads en los propios tensores]], ni [[14 - trust_remote_code y la carga de modelos como ejecución|`trust_remote_code`]], que no necesita pickle para ejecutar nada.

> [!danger]+ El escáner no es la mitigación, y la versión de PyTorch tampoco basta sola
> Dos preguntas, no una, al auditar la carga de modelos:
> 1. **¿Hay `weights_only=False` en el código?** Es la línea que reabre el pickle a mano, porque `True` ya es el valor por defecto de `torch.load`.
> 2. **¿Qué versión de PyTorch?** En **2.5.1 y anteriores**, `weights_only=True` **también** permitía RCE (`CVE-2025-32434`, CVSS 9.3; su título oficial es literalmente *"`torch.load` with `weights_only=True` leads to remote code execution"*). El flag solo es frontera desde **2.6.0**.
>
> <mark style="background: #8000E1A6;">Un cliente en 2.5.1 con `weights_only=True` cree estar protegido y no lo está</mark>, y ningún escáner de artefactos se lo va a decir. Detalle en [[11 - Pickle y la deserialización insegura de modelos]].

# Uso

```shell-session
$ pip install picklescan
```

Escanear directamente un repositorio de Hugging Face, sin descargarlo a mano:

```shell-session
$ picklescan --huggingface ykilcher/totally-harmless-model
```

```text
----------- SCAN SUMMARY -----------
Scanned files: 1
Dangerous globals: 1
```

El informe señala **`dangerous globals`**: los invocables peligrosos referenciados por el pickle. En el ejemplo, una llamada a `eval()` para ejecutar código arbitrario — el patrón de [[11 - Pickle y la deserialización insegura de modelos#`pickle` y `__reduce__`|`__reduce__`]].

También carga desde fichero local, directorio, URL y archivo `zip` (que es lo que son los `.pth` de PyTorch):

```shell-session
$ picklescan --path downloads/pytorch_model.bin
$ picklescan --path downloads
$ picklescan --url https://huggingface.co/<repo>/resolve/main/pytorch_model.bin
```

Para escanear ficheros `.npy` de NumPy hay que instalar antes el paquete `numpy`.

# Códigos de salida

Modelados sobre los de ClamAV, lo que hace trivial usarlo como puerta en CI:

| Código | Significado |
| - | - |
| `0` | No se encontró nada |
| `1` | **Se encontró malware** |
| `2` | El escaneo falló |

<mark style="background: #8000E1A6;">El código `2` merece atención al integrarlo</mark>: un `|| exit 1` genérico trata igual "hay malware" que "no pude escanear", y son situaciones distintas. Un fichero que el escáner no puede procesar es tan sospechoso como uno que falla el escaneo, pero el mensaje al equipo debe ser diferente.

# Filtrado

Al escanear directorios se pueden incluir o excluir rutas por expresión regular, repetible varias veces:

```shell-session
$ picklescan --path ./models --include='.*\.pth$'
$ picklescan --path ./models --exclude='.*/tests/.*'
```

# Cuándo usar este y no otro

| Situación | Herramienta |
| - | - |
| Barrido rápido de muchos ficheros `pickle` | **`picklescan`** |
| Modelos descargados de un hub, o el hub directamente | **`picklescan --huggingface`** |
| Puerta en CI con códigos de salida limpios | **`picklescan`** |
| Formatos que no son `pickle` (H5, SavedModel) | [[00 - Qué es ModelScan\|`ModelScan`]] |
| Saber **qué hace** el fichero que ha saltado | [[00 - Qué es fickling y análisis de pickle\|`fickling`]] |

> [!warning]+ Lo que implica que Hugging Face lo use
> Que el hub escanee automáticamente con `picklescan` es bueno y **no es suficiente**. Cubre `pickle` con firmas conocidas; un payload ofuscado, o repartido en [[12 - Esteganografía en tensores|los bits bajos de un tensor]] dejando visible solo un cargador genérico, puede pasar el filtro y quedar publicado con la etiqueta de "escaneado".
> <mark style="background: #FF5582A6;">"Viene de un hub que escanea" no es procedencia verificada.</mark> La recomendación sigue siendo la de [[01 - ModelScan en el pipeline#Escaneo no es integridad|la nota de ModelScan]]: formato seguro, firma verificada en la carga, y escaneo como capa adicional.
